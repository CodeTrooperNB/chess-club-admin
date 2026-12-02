require "rails_helper"

RSpec.describe "Ladder export", type: :request do
  fixtures :clubs, :members, :member_data_keys, :users

  it "downloads the same ladder the secretary sees, without email or birthday" do
    sign_in_as users(:secretary)
    get leaderboard_path
    on_screen = ladder_rows

    expect_any_instance_of(Member).not_to receive(:email)
    expect_any_instance_of(Member).not_to receive(:birthday)
    get export_leaderboard_path

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("text/csv")
    expect(response.headers["Content-Disposition"]).to include("attachment")
    expect(response.headers["Content-Disposition"]).to include("ladder.csv")

    parsed = CSV.parse(response.body, headers: true)
    expect(parsed.headers).to eq([ "Rank", "Name", "Surname", "Games played" ])
    expect(parsed.map { |row| [ row["Rank"], row["Name"], row["Surname"] ] }).to eq(on_screen)
    expect(parsed.map { |row| row["Games played"].to_i }).to eq(clubs(:netstock).ladder.pluck(:games_played))
    expect(response.body).not_to include("one@netstockcc.example")
    expect(response.body).not_to include("1990-01-01")
    expect(response.body).not_to include("Email")
    expect(response.body).not_to include("Birthday")
    expect(response.body).not_to include("Guest")
  end

  it "writes a name a spreadsheet would treat as a formula as text" do
    sign_in_as users(:secretary)
    members(:four).update!(name: "=1+1", surname: " =cmd")
    members(:five).update!(name: "Anne-Marie", surname: "O'Brien")

    get export_leaderboard_path

    parsed = CSV.parse(response.body, headers: true)
    formula = parsed.find { |row| row["Rank"] == "4" }
    ordinary = parsed.find { |row| row["Rank"] == "5" }
    expect(formula["Name"]).to eq("'=1+1")
    expect(formula["Surname"]).to eq("' =cmd")
    expect(ordinary["Name"]).to eq("Anne-Marie")
    expect(ordinary["Surname"]).to eq("O'Brien")
    expect(formula["Games played"]).to eq("0")
  end

  it "leaves out a player who has left, and keeps the closed ladder" do
    sign_in_as users(:secretary)
    members(:six).remove!

    get export_leaderboard_path

    parsed = CSV.parse(response.body, headers: true)
    expect(parsed.map { |row| row["Name"] }).to eq(%w[One Two Three Four Five])
    expect(parsed.map { |row| row["Rank"] }).to eq(%w[1 2 3 4 5])
    expect(response.body).not_to include("Six")
    expect(response.body).not_to include("six@netstockcc.example")
  end

  it "refuses a viewer and an admin, and does not change the ladder" do
    [ users(:viewer), users(:admin) ].each do |user|
      sign_in_as user
      before = Member.order(:id).pluck(:id, :rank, :games_played, :removed_at)

      get export_leaderboard_path

      expect(response).to have_http_status(:forbidden)
      expect(response.body).not_to include("Rank")
      expect(Member.order(:id).pluck(:id, :rank, :games_played, :removed_at)).to eq(before)
    end
  end

  def ladder_rows
    document = Nokogiri::HTML(response.body)
    document.css("#club-leaderboard tbody tr").map { |row|
      cells = row.css("td").map { |cell| cell.text.strip }
      cells
    }
  end
end
