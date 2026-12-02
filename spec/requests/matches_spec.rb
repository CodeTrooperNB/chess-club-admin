require "rails_helper"

RSpec.describe "Matches", type: :request do
  fixtures :clubs, :members, :member_data_keys, :users

  it "records a 10th vs 16th underdog win and shows the ranks before and after" do
    sign_in_as users(:secretary)
    extend_ladder_to(16)
    tenth = player_at(10)
    sixteenth = player_at(16)

    post_match(first: tenth, second: sixteenth, result: "second")

    match = Match.order(:id).last
    expect(response).to have_http_status(:see_other)
    expect(response).to redirect_to(match_path(match))
    expect(match.winner).to eq(sixteenth)
    expect(match.first_member_rank_before).to eq(10)
    expect(match.first_member_rank_after).to eq(11)
    expect(match.second_member_rank_before).to eq(16)
    expect(match.second_member_rank_after).to eq(13)
    expect(tenth.reload.rank).to eq(11)
    expect(sixteenth.reload.rank).to eq(13)
    expect(tenth.games_played).to eq(1)
    expect(sixteenth.games_played).to eq(1)
    expect(clubs(:netstock).ladder.pluck(:name)).to eq(%w[
      One Two Three Four Five Six Rank7 Rank8 Rank9 Rank11 Rank10 Rank12 Rank16 Rank13 Rank14 Rank15
    ])
    expect(clubs(:netstock).ladder.pluck(:rank)).to eq((1..16).to_a)

    follow_redirect!
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Rank16 Player beat Rank10 Player.")
    expect(response.body).to include("Moved from 10th to 11th")
    expect(response.body).to include("Moved from 16th to 13th")
    expect(response.body).not_to include("rank10@netstockcc.example")
    expect(response.body).not_to include("rank16@netstockcc.example")
  end

  it "does not name a player who only shifted" do
    sign_in_as users(:secretary)
    extend_ladder_to(16)

    post_match(first: player_at(10), second: player_at(16), result: "second")
    follow_redirect!

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Rank16 Player beat Rank10 Player.")
    expect(response.body).not_to include("Rank11 Player")
  end

  it "records a draw between neighbours and counts the game for both" do
    sign_in_as users(:secretary)

    post_match(first: members(:one), second: members(:two), result: "draw")

    match = Match.order(:id).last
    expect(response).to redirect_to(match_path(match))
    expect(match.winner).to be_nil
    expect(match.first_member_rank_before).to eq(1)
    expect(match.first_member_rank_after).to eq(1)
    expect(match.second_member_rank_before).to eq(2)
    expect(match.second_member_rank_after).to eq(2)
    expect(members(:one).reload.rank).to eq(1)
    expect(members(:two).reload.rank).to eq(2)
    expect(members(:one).games_played).to eq(1)
    expect(members(:two).games_played).to eq(1)
    expect(members(:three).reload.games_played).to eq(0)

    follow_redirect!
    expect(response.body).to include("One Player and Two Player drew.")
    expect(response.body).to include("Stayed at 1st")
    expect(response.body).to include("Stayed at 2nd")
    expect(response.body).not_to include("one@netstockcc.example")
    expect(response.body).not_to include("two@netstockcc.example")
  end

  it "counts a favourite win, leaves the ladder where it is, and ignores a posted rank or winner" do
    sign_in_as users(:secretary)

    post matches_path, params: {
      match: {
        first_member_id: members(:one).id,
        second_member_id: members(:six).id,
        result: "first",
        winner_id: members(:three).id,
        rank: 9,
        games_played: 40,
        first_member_rank_after: 4
      }
    }

    match = Match.order(:id).last
    expect(match&.winner).to eq(members(:one))
    expect(response).to redirect_to(match_path(match))
    expect(match.first_member_rank_before).to eq(1)
    expect(match.first_member_rank_after).to eq(1)
    expect(match.second_member_rank_before).to eq(6)
    expect(match.second_member_rank_after).to eq(6)
    expect(members(:one).reload.rank).to eq(1)
    expect(members(:six).reload.rank).to eq(6)
    expect(members(:one).games_played).to eq(1)
    expect(members(:six).games_played).to eq(1)
    expect(members(:three).reload.games_played).to eq(0)
    expect(clubs(:netstock).ladder.pluck(:rank)).to eq((1..6).to_a)

    follow_redirect!
    expect(response.body).to include("One Player beat Six Player.")
    expect(response.body).to include("Stayed at 1st")
    expect(response.body).to include("Stayed at 6th")
  end

  it "re-renders when the same member is chosen twice and writes nothing" do
    sign_in_as users(:secretary)
    before = ladder_snapshot

    expect {
      post_match(first: members(:one), second: members(:one), result: "draw")
    }.not_to change(Match, :count)

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Record a match")
    expect(response.body).to include("A member cannot play themselves")
    expect(ladder_snapshot).to eq(before)
  end

  it "re-renders when a removed member is chosen and writes nothing" do
    sign_in_as users(:secretary)
    members(:six).remove!
    before = ladder_snapshot

    expect {
      post_match(first: members(:one), second: members(:six), result: "first")
    }.not_to change(Match, :count)

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("A removed member cannot play")
    expect(ladder_snapshot).to eq(before)
    expect(members(:one).reload.games_played).to eq(0)
  end

  it "re-renders when a member from another club is chosen and writes nothing" do
    sign_in_as users(:secretary)
    before = ladder_snapshot
    guest = members(:guest)
    guest_before = guest.attributes.slice("rank", "games_played")

    expect {
      post_match(first: members(:one), second: guest, result: "first")
    }.not_to change(Match, :count)

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Choose two members who are on the ladder")
    expect(ladder_snapshot).to eq(before)
    expect(guest.reload.attributes.slice("rank", "games_played")).to eq(guest_before)
  end

  it "re-renders when the result is missing and writes nothing" do
    sign_in_as users(:secretary)
    before = ladder_snapshot

    expect {
      post matches_path, params: {
        match: {
          first_member_id: members(:one).id,
          second_member_id: members(:two).id,
          result: ""
        }
      }
    }.not_to change(Match, :count)

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Choose who won, or record a draw")
    expect(response.body).to include("One")
    expect(ladder_snapshot).to eq(before)
  end

  it "re-renders when a player is missing and writes nothing" do
    sign_in_as users(:secretary)
    before = ladder_snapshot

    expect {
      post matches_path, params: {
        match: { first_member_id: "", second_member_id: members(:two).id, result: "draw" }
      }
    }.not_to change(Match, :count)

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Choose two members who are on the ladder")
    expect(ladder_snapshot).to eq(before)
  end

  it "asks the secretary to submit again when a lock wait stops the result" do
    sign_in_as users(:secretary)
    before = ladder_snapshot
    allow(Match).to receive(:record!).and_raise(ActiveRecord::LockWaitTimeout)

    post_match(first: members(:one), second: members(:two), result: "draw")

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("The ladder was busy, so nothing was saved. Submit again.")
    expect(Match).to have_received(:record!)
    expect(Match.count).to eq(0)
    expect(ladder_snapshot).to eq(before)
  end

  it "does not change ranks when the result page is refreshed" do
    sign_in_as users(:secretary)
    extend_ladder_to(16)
    tenth = player_at(10)
    sixteenth = player_at(16)

    post_match(first: tenth, second: sixteenth, result: "second")
    match = Match.order(:id).last
    follow_redirect!

    get match_path(match)

    expect(response).to have_http_status(:ok)
    expect(Match.count).to eq(1)
    expect(tenth.reload.rank).to eq(11)
    expect(sixteenth.reload.rank).to eq(13)
    expect(tenth.games_played).to eq(1)
    expect(sixteenth.games_played).to eq(1)
    expect(response.body).to include("Moved from 16th to 13th")
  end

  it "records a second submission as a second result" do
    sign_in_as users(:secretary)
    extend_ladder_to(16)
    tenth = player_at(10)
    sixteenth = player_at(16)

    post_match(first: tenth, second: sixteenth, result: "second")
    first_match = Match.order(:id).last

    post_match(first: tenth, second: sixteenth, result: "second")

    second_match = Match.order(:id).last
    expect(Match.count).to eq(2)
    expect(second_match).not_to eq(first_match)
    expect(first_match.reload.first_member_rank_after).to eq(11)
    expect(first_match.second_member_rank_after).to eq(13)
    expect(second_match.first_member_rank_before).to eq(11)
    expect(second_match.second_member_rank_before).to eq(13)
    expect(second_match.first_member_rank_after).to eq(12)
    expect(second_match.second_member_rank_after).to eq(11)
    expect(tenth.reload.rank).to eq(12)
    expect(sixteenth.reload.rank).to eq(11)
    expect(tenth.games_played).to eq(2)
    expect(sixteenth.games_played).to eq(2)
    expect(player_at(13).name).to eq("Rank12")
  end

  it "still shows a player's name after they leave the ladder" do
    sign_in_as users(:secretary)
    post_match(first: members(:one), second: members(:two), result: "draw")
    match = Match.order(:id).last
    members(:two).remove!

    get match_path(match)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Two Player")
    expect(response.body).to include("One Player and Two Player drew.")
    expect(response.body).not_to include("two@netstockcc.example")
    expect { members(:two).reload.email }.to raise_error(Member::ShreddedAttribute)
  end

  it "does not show a result from another club" do
    sign_in_as users(:secretary)
    post_match(first: members(:one), second: members(:two), result: "draw")
    match = Match.order(:id).last
    reading_secretary = clubs(:reading).users.create!(
      email_address: "secretary@reading.example",
      password: "password",
      role: :secretary
    )

    sign_in_as reading_secretary
    get match_path(match)

    expect(response).to have_http_status(:not_found)
    expect(Match.count).to eq(1)
  end

  it "shows the form to a secretary and keeps email off the page" do
    sign_in_as users(:secretary)

    get new_match_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Record a match")
    expect(response.body).to include("some results leave both players where they are")
    expect(response.body).to include("First player wins")
    expect(response.body).to include("Second player wins")
    expect(response.body).to include("Draw")
    expect(response.body).to include("1. One Player")
    expect(response.body).to include("6. Six Player")
    expect(response.body).not_to include("one@netstockcc.example")
    expect(response.body).not_to include("six@netstockcc.example")
    expect(response.body).not_to include("match[winner_id]")
    expect(response.body).not_to include("match[rank]")
    expect(response.body).not_to include("match[games_played]")

    get root_path
    expect(response.body).to include(new_match_path)
    get members_path
    expect(response.body).to include(new_match_path)
  end

  it "leaves a removed player and a player from another club out of the dropdowns" do
    sign_in_as users(:secretary)
    members(:six).remove!

    get new_match_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("1. One Player")
    expect(response.body).to include("5. Five Player")
    expect(response.body).not_to include("Six Player")
    expect(response.body).not_to include("Guest Player")
  end

  %i[ viewer admin ].each do |role|
    it "refuses a #{role} who tries to record a match and hides the form" do
      match = Match.record!(
        club: clubs(:netstock),
        first_member: members(:one),
        second_member: members(:two),
        winner: nil
      )
      sign_in_as users(role)
      before = ladder_snapshot

      get new_match_path
      expect(response).to have_http_status(:forbidden)

      get match_path(match)
      expect(response).to have_http_status(:forbidden)

      expect {
        post_match(first: members(:one), second: members(:two), result: "draw")
      }.not_to change(Match, :count)

      expect(response).to have_http_status(:forbidden)
      expect(ladder_snapshot).to eq(before)
      expect(members(:one).reload.games_played).to eq(1)

      get root_path
      expect(response.body).not_to include("Record a match")
      expect(response.body).not_to include(new_match_path)
    end
  end

  def post_match(first:, second:, result:)
    post matches_path, params: {
      match: { first_member_id: first.id, second_member_id: second.id, result: result }
    }
  end

  def extend_ladder_to(count)
    club = clubs(:netstock)
    while club.members.active.maximum(:rank).to_i < count
      rank = club.members.active.maximum(:rank).to_i + 1
      club.members.create!(
        name: "Rank#{rank}",
        surname: "Player",
        email: "rank#{rank}@netstockcc.example",
        birthday: Date.new(1990, 1, rank)
      )
    end
  end

  def player_at(rank)
    clubs(:netstock).members.active.find_by!(rank: rank)
  end

  def ladder_snapshot
    clubs(:netstock).members.order(:id).pluck(:id, :rank, :games_played, :removed_at)
  end
end
