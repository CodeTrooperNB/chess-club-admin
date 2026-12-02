require "rails_helper"

RSpec.describe "Leaderboard", type: :request do
  fixtures :clubs, :members, :member_data_keys, :users

  it "lists active players from rank 1 downward and hides another club" do
    sign_in_as users(:viewer)

    get root_path

    expect(response).to have_http_status(:ok)
    expect(ladder_names).to eq(%w[One Two Three Four Five Six])
    expect(ladder_ranks).to eq((1..6).to_a)
    expect(response.body).to include("turbo-cable-stream-source")
    expect(response.body).to include("No results yet.")
    document = Nokogiri::HTML(response.body)
    expect(document.at_css(".eyebrow").text.strip).to eq("Netstock Chess Club")
    expect(document.css("h1").map { |heading| heading.text.strip }).to eq([ "Club ladder" ])
    expect(document.css("h2").map { |heading| heading.text.strip }).to eq([ "Recent results" ])
    expect(document.at_css("summary").text).to include("viewer@netstockcc.example")
    expect(document.at_css(".account-panel").text).to include("Signed in as viewer.")
    expect(response.body).not_to include("Guest")
    expect(response.body).not_to include("one@netstockcc.example")
    expect(response.body).not_to include("1990-01-01")
    expect(response.body).not_to include("Record a match")
    expect(response.body).not_to include("Download the ladder")
    expect(response.body).not_to include(%(href="#{users_path}"))
  end

  it "shows the record link to a secretary and the same ladder to an admin" do
    sign_in_as users(:secretary)
    get leaderboard_path
    expect(ladder_names).to eq(%w[One Two Three Four Five Six])
    expect(response.body).to include(%(href="#{members_path}"))
    expect(response.body).to include(%(href="#{export_leaderboard_path}"))
    expect(response.body).to include(%(href="#{new_match_path}"))
    expect(response.body).not_to include(%(href="#{users_path}"))

    sign_in_as users(:admin)
    get leaderboard_path
    expect(ladder_names).to eq(%w[One Two Three Four Five Six])
    expect(response.body).not_to include(%(href="#{members_path}"))
    expect(response.body).not_to include(%(href="#{export_leaderboard_path}"))
    expect(response.body).not_to include(%(href="#{new_match_path}"))
    expect(response.body).to include(%(href="#{users_path}"))
  end

  it "tells an open board when a player joins, is renamed, or leaves" do
    sign_in_as users(:secretary)

    expect {
      post members_path, params: {
        member: { name: "Ada", surname: "Lovelace", email: "ada@netstockcc.example", birthday: "1990-12-03" }
      }
    }.to have_broadcasted_to(clubs(:netstock).to_gid_param).twice

    expect {
      patch member_path(members(:one)), params: {
        member: { name: "One", surname: "Player", email: "one-new@netstockcc.example", birthday: "1990-01-01" }
      }
    }.not_to have_broadcasted_to(clubs(:netstock).to_gid_param)

    expect {
      patch member_path(members(:two)), params: {
        member: { name: "Renamed", surname: "Player", email: "two@netstockcc.example", birthday: "1990-01-01" }
      }
    }.to have_broadcasted_to(clubs(:netstock).to_gid_param).twice

    expect {
      delete member_path(members(:four))
    }.to have_broadcasted_to(clubs(:netstock).to_gid_param).twice
  end

  it "shows a new player at the bottom and closes the gap when a player leaves" do
    sign_in_as users(:secretary)

    post members_path, params: {
      member: { name: "Ada", surname: "Lovelace", email: "ada@netstockcc.example", birthday: "1990-12-03" }
    }
    get leaderboard_path
    expect(ladder_names).to eq(%w[One Two Three Four Five Six Ada])
    expect(ladder_ranks).to eq((1..7).to_a)

    delete member_path(members(:three))
    get leaderboard_path

    expect(response).to have_http_status(:ok)
    expect(ladder_names).to eq(%w[One Two Four Five Six Ada])
    expect(ladder_ranks).to eq((1..6).to_a)
    expect(board_text).not_to include("Three")
    expect(response.body).not_to include("three@netstockcc.example")
    expect(response.body).not_to include("1990-01-01")
  end

  it "lists only the newest three results and still names a player who has left" do
    sign_in_as users(:secretary)
    record_draw(members(:one), members(:two))
    record_draw(members(:two), members(:three))
    record_draw(members(:three), members(:four))
    record_draw(members(:four), members(:five))
    members(:two).remove!

    get leaderboard_path

    expect(response).to have_http_status(:ok)
    expect(ladder_names).to eq(%w[One Three Four Five Six])
    expect(result_pairings).to eq([
      "Four Player (4) vs Five Player (5)",
      "Three Player (3) vs Four Player (4)",
      "Two Player (2) vs Three Player (3)"
    ])
    expect(result_sentences).to eq([
      "Four Player (4) and Five Player (5) drew",
      "Three Player (3) and Four Player (4) drew",
      "Two Player (2) and Three Player (3) drew"
    ])
    expect(response.body).to include("Two Player")
    expect(response.body).not_to include("One Player (1)")
    expect(response.body).not_to include("Stayed at")
    expect(response.body).not_to include("Moved from")
    expect(response.body).not_to include("two@netstockcc.example")
    expect(response.body).not_to include("1990-01-01")
    expect(linked_paths.grep(%r{/members/\d|/matches/\d})).to be_empty
  end

  it "shows who played, who won, and how many places each player moved" do
    sign_in_as users(:viewer)
    club = clubs(:netstock)
    Match.record!(club: club, first_member: members(:one), second_member: members(:six), winner: members(:one))
    Match.record!(club: club, first_member: members(:two), second_member: members(:five), winner: nil)

    get leaderboard_path

    expect(result_pairings.first(2)).to eq([
      "Two Player (2) vs Five Player (5)",
      "One Player (1) vs Six Player (6)"
    ])
    expect(result_sentences.first(2)).to eq([
      "Two Player (2) and Five Player (4 ▲1) drew",
      "One Player (1) beats Six Player (6)"
    ])
    document = Nokogiri::HTML(response.body)
    expect(document.css(".move-up").map { |pill| pill.text }).to eq([ "▲1" ])
    expect(document.css(".move-up").first["aria-label"]).to eq("up 1 place")
    expect(document.css(".move-down")).to be_empty
    expect(document.css(".recent-results time").size).to eq(2)
  end

  it "still saves the result when the open leaderboard cannot refresh" do
    sign_in_as users(:secretary)
    expect(Turbo::StreamsChannel).to receive(:broadcast_replace_to).exactly(3).times.and_raise(IOError, "cable down")

    expect {
      post_match(first: members(:two), second: members(:one), result: "first")
    }.to change(Match, :count).by(1)

    expect(response).to redirect_to(match_path(Match.order(:id).last))
    expect(members(:two).reload.rank).to eq(1)
    expect(members(:one).reload.rank).to eq(2)

    follow_redirect!
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("The result is saved, but the open board did not update. Reload it.")
    expect(response.body).to include("Two Player beat One Player.")
  end

  it "tells the secretary the result is saved when the players cannot be emailed" do
    sign_in_as users(:secretary)
    allow(MatchMailer).to receive(:rank_change).and_raise(RuntimeError, "mail failed")

    expect {
      post_match(first: members(:two), second: members(:one), result: "first")
    }.to change(Match, :count).by(1)

    expect(response).to redirect_to(match_path(Match.order(:id).last))
    follow_redirect!
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("The result is saved, but the players were not emailed.")
    expect(response.body).to include("Two Player beat One Player.")
  end

  it "still says the result is saved when the open board and the email both fail" do
    sign_in_as users(:secretary)
    expect(Turbo::StreamsChannel).to receive(:broadcast_replace_to).exactly(3).times.and_raise(IOError, "cable down")
    allow(MatchMailer).to receive(:rank_change).and_raise(RuntimeError, "mail failed")

    expect {
      post_match(first: members(:two), second: members(:one), result: "first")
    }.to change(Match, :count).by(1)

    expect(response).to redirect_to(match_path(Match.order(:id).last))
    follow_redirect!
    expect(response.body).to include("The result is saved, but the open board did not update. Reload it.")
    expect(response.body).not_to include("The result is saved, but the players were not emailed.")
  end

  it "tells the secretary a new player was saved when the open board cannot refresh" do
    sign_in_as users(:secretary)
    expect(Turbo::StreamsChannel).to receive(:broadcast_replace_to).exactly(3).times.and_raise(IOError, "cable down")

    expect {
      post members_path, params: {
        member: { name: "Ada", surname: "Lovelace", email: "ada@netstockcc.example", birthday: "1990-12-03" }
      }
    }.to change(Member, :count).by(1)

    expect(response).to redirect_to(members_path)
    follow_redirect!
    expect(response.body).to include("The change is saved, but the open board did not update. Reload it.")
    expect(response.body).to include("Ada")
  end

  it "shows a renamed player on the next visit" do
    caching = ActionController::Base.perform_caching
    ActionController::Base.perform_caching = true
    Rails.cache.clear
    sign_in_as users(:secretary)

    get leaderboard_path
    expect(ladder_names).to eq(%w[One Two Three Four Five Six])

    patch member_path(members(:one)), params: {
      member: { name: "Renamed", surname: "Player", email: "one@netstockcc.example", birthday: "1990-01-01" }
    }

    get leaderboard_path
    expect(ladder_names).to eq(%w[Renamed Two Three Four Five Six])
    expect(response.body).not_to include("one@netstockcc.example")
    expect(response.body).not_to include("1990-01-01")
  ensure
    ActionController::Base.perform_caching = caching
    Rails.cache.clear
  end

  it "serves the saved ladder until the club timestamp changes" do
    caching = ActionController::Base.perform_caching
    ActionController::Base.perform_caching = true
    Rails.cache.clear
    sign_in_as users(:secretary)

    get leaderboard_path
    expect(ladder_names).to eq(%w[One Two Three Four Five Six])

    members(:one).update_columns(name: "Renamed")
    get leaderboard_path
    expect(ladder_names).to eq(%w[One Two Three Four Five Six])

    members(:one).touch
    get leaderboard_path
    expect(ladder_names).to eq(%w[One Two Three Four Five Six])

    clubs(:netstock).touch
    get leaderboard_path
    expect(ladder_names).to eq(%w[Renamed Two Three Four Five Six])
  ensure
    ActionController::Base.perform_caching = caching
    Rails.cache.clear
  end

  it "does not show the ladder or the recent results to a visitor" do
    Match.record!(
      club: clubs(:netstock),
      first_member: members(:one),
      second_member: members(:two),
      winner: nil
    )

    get leaderboard_path

    expect(response).to redirect_to(new_session_path)
    expect(response.body).not_to include("One Player")
    expect(response.body).not_to include("Recent results")

    follow_redirect!
    expect(response.body).not_to include("One Player")
    expect(response.body).not_to include("drew")
    expect(response.body).not_to include("Recent results")
  end

  def board_text
    Nokogiri::HTML(response.body).at_css("#club-leaderboard").text
  end

  def ladder_names
    ladder_cells(2)
  end

  def ladder_ranks
    ladder_cells(1).map(&:to_i)
  end

  def ladder_cells(column)
    Nokogiri::HTML(response.body).css("#club-leaderboard tbody tr td:nth-child(#{column})").map { |cell| cell.text.strip }
  end

  def result_pairings
    result_lines(".recent-pairing")
  end

  def result_sentences
    result_lines(".recent-score")
  end

  def result_lines(selector)
    Nokogiri::HTML(response.body).css(selector).map { |node| node.text.gsub(/\s+/, " ").strip }
  end

  def linked_paths
    Nokogiri::HTML(response.body).css("a").map { |link| link["href"].to_s }
  end

  def record_draw(first, second)
    Match.record!(club: clubs(:netstock), first_member: first, second_member: second, winner: nil)
  end

  def post_match(first:, second:, result:)
    post matches_path, params: {
      match: { first_member_id: first.id, second_member_id: second.id, result: result }
    }
  end
end
