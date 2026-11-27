require "rails_helper"

RSpec.describe Match, type: :model do
  fixtures :clubs, :members

  def ladder
    clubs(:bracknell).ladder.pluck(:name, :rank, :games_played)
  end

  it "persists an underdog win, increments both games played, and keeps the ladder contiguous" do
    initial = clubs(:bracknell).ladder.pluck(:id)

    match = Match.record!(
      club: clubs(:bracknell),
      first_member: members(:six),
      second_member: members(:one),
      winner: members(:six)
    )

    expect(match.first_member_rank_before).to eq(6)
    expect(match.first_member_rank_after).to eq(4)
    expect(match.second_member_rank_before).to eq(1)
    expect(match.second_member_rank_after).to eq(2)
    expect(match.winner).to eq(members(:six))
    expect(members(:six).rank).to eq(4)
    expect(members(:six).games_played).to eq(1)
    expect(members(:one).rank).to eq(2)
    expect(ladder).to eq([
      [ "Two", 1, 0 ],
      [ "One", 2, 1 ],
      [ "Three", 3, 0 ],
      [ "Six", 4, 1 ],
      [ "Four", 5, 0 ],
      [ "Five", 6, 0 ]
    ])
    expect(clubs(:bracknell).ladder.pluck(:rank)).to eq((1..6).to_a)

    replayed = Ranking::Board.new(initial).apply(
      first_id: match.first_member_id,
      second_id: match.second_member_id,
      winner_id: match.winner_id
    )
    expect(clubs(:bracknell).ladder.pluck(:id)).to eq(replayed)
    expect(members(:guest).reload.attributes.slice("rank", "games_played")).to eq(
      "rank" => 1, "games_played" => 0
    )
  end

  it "increments both games played when a favourite win changes nothing" do
    match = Match.record!(
      club: clubs(:bracknell),
      first_member: members(:one),
      second_member: members(:six),
      winner: members(:one)
    )

    expect(match.first_member_rank_before).to eq(match.first_member_rank_after)
    expect(match.second_member_rank_before).to eq(match.second_member_rank_after)
    expect(ladder.map { |name, rank, games| [ name, rank ] }).to eq([
      [ "One", 1 ], [ "Two", 2 ], [ "Three", 3 ], [ "Four", 4 ], [ "Five", 5 ], [ "Six", 6 ]
    ])
    expect(members(:one).reload.games_played).to eq(1)
    expect(members(:six).reload.games_played).to eq(1)
    expect(members(:two).reload.games_played).to eq(0)
  end

  it "increments both games played when neighbours draw" do
    match = Match.record!(
      club: clubs(:bracknell),
      first_member: members(:one),
      second_member: members(:two),
      winner: nil
    )

    expect(match.winner).to be_nil
    expect(match.first_member_rank_before).to eq(1)
    expect(match.first_member_rank_after).to eq(1)
    expect(match.second_member_rank_before).to eq(2)
    expect(match.second_member_rank_after).to eq(2)
    expect(members(:one).reload.games_played).to eq(1)
    expect(members(:two).reload.games_played).to eq(1)
    expect(clubs(:bracknell).ladder.pluck(:rank)).to eq((1..6).to_a)
  end

  it "is not updated or destroyed after it is recorded" do
    match = Match.record!(
      club: clubs(:bracknell),
      first_member: members(:one),
      second_member: members(:two),
      winner: nil
    )

    expect { match.update!(first_member_rank_after: 9) }.to raise_error(ActiveRecord::ReadonlyAttributeError)
    expect { match.destroy! }.to raise_error(ActiveRecord::ReadOnlyRecord)
    expect(match.reload.first_member_rank_after).to eq(1)
    expect(Match.count).to eq(1)
  end

  it "rejects a member playing themselves and writes nothing" do
    expect {
      Match.record!(
        club: clubs(:bracknell),
        first_member: members(:one),
        second_member: members(:one),
        winner: members(:one)
      )
    }.to raise_error(ActiveRecord::RecordInvalid, /cannot play themselves/)

    expect(Match.count).to eq(0)
    expect(ladder).to eq([
      [ "One", 1, 0 ], [ "Two", 2, 0 ], [ "Three", 3, 0 ],
      [ "Four", 4, 0 ], [ "Five", 5, 0 ], [ "Six", 6, 0 ]
    ])
  end

  it "rejects a removed member and writes nothing" do
    members(:six).remove!
    after_removal = ladder

    expect {
      Match.record!(
        club: clubs(:bracknell),
        first_member: members(:one),
        second_member: members(:six),
        winner: members(:one)
      )
    }.to raise_error(ActiveRecord::RecordInvalid, /removed member/)

    expect(Match.count).to eq(0)
    expect(ladder).to eq(after_removal)
  end

  it "rejects members from two clubs and writes nothing" do
    expect {
      Match.record!(
        club: clubs(:bracknell),
        first_member: members(:one),
        second_member: members(:guest),
        winner: members(:one)
      )
    }.to raise_error(ActiveRecord::RecordInvalid, /same club/)

    expect(Match.count).to eq(0)
    expect(members(:one).reload.rank).to eq(1)
    expect(members(:guest).reload.rank).to eq(1)
    expect(members(:one).games_played).to eq(0)
    expect(members(:guest).games_played).to eq(0)
  end

  it "rejects a winner who is not one of the two players and writes nothing" do
    expect {
      Match.record!(
        club: clubs(:bracknell),
        first_member: members(:one),
        second_member: members(:two),
        winner: members(:three)
      )
    }.to raise_error(ActiveRecord::RecordInvalid, /winner must be one of the two players/)

    expect(Match.count).to eq(0)
    expect(members(:one).reload.rank).to eq(1)
    expect(members(:two).reload.rank).to eq(2)
    expect(members(:three).reload.games_played).to eq(0)
  end
end
