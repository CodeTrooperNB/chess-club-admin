require "rails_helper"

RSpec.describe Member, type: :model do
  fixtures :clubs, :members

  it "joins the name and the surname" do
    expect(members(:one).full_name).to eq("One Player")
  end

  it "does not change ranks when no match is recorded and no member is added or removed" do
    before = clubs(:bracknell).members.order(:id).pluck(:id, :rank)

    clubs(:bracknell).members.load

    expect(clubs(:bracknell).members.order(:id).pluck(:id, :rank)).to eq(before)
  end

  it "appends a new member at n + 1" do
    member = clubs(:bracknell).members.create!(
      name: "New", surname: "Player", email: "new@bracknell.test", birthday: "1990-01-01"
    )

    expect(member.rank).to eq(7)
    expect(member.games_played).to eq(0)
    expect(clubs(:bracknell).ladder.pluck(:name, :rank)).to eq([
      [ "One", 1 ], [ "Two", 2 ], [ "Three", 3 ], [ "Four", 4 ],
      [ "Five", 5 ], [ "Six", 6 ], [ "New", 7 ]
    ])
  end

  it "starts the first member of an empty club at rank 1" do
    club = Club.create!(name: "Empty")

    member = club.members.create!(
      name: "First", surname: "Player", email: "first@empty.test", birthday: "1990-01-01"
    )

    expect(member.rank).to eq(1)
  end

  it "ignores a rank and games played supplied on create" do
    member = clubs(:bracknell).members.create!(
      name: "New", surname: "Player", rank: 1, games_played: 4, removed_at: Time.current,
      email: "supplied@bracknell.test", birthday: "1990-01-01"
    )

    expect(member.reload.rank).to eq(7)
    expect(member.games_played).to eq(0)
    expect(member.removed_at).to be_nil
    expect(members(:one).reload.rank).to eq(1)
  end

  it "rejects an edited rank, games played, club, or removed_at" do
    member = members(:one)

    expect { member.update!(name: "Renamed", rank: 4) }.to raise_error(ActiveRecord::RecordInvalid)
    expect(member.reload.name).to eq("One")
    expect(member.rank).to eq(1)

    expect { member.update!(games_played: 3) }.to raise_error(ActiveRecord::RecordInvalid)
    expect { member.update!(club: clubs(:reading)) }.to raise_error(ActiveRecord::RecordInvalid)
    expect { member.update!(removed_at: Time.current) }.to raise_error(ActiveRecord::RecordInvalid)
    expect(member.reload.games_played).to eq(0)
    expect(member.club).to eq(clubs(:bracknell))
    expect(member.removed_at).to be_nil
  end

  it "closes the gap when a member is removed" do
    members(:three).remove!

    expect(members(:three).reload.rank).to be_nil
    expect(members(:three).removed_at).to be_present
    expect(clubs(:bracknell).ladder.pluck(:name, :rank)).to eq([
      [ "One", 1 ], [ "Two", 2 ], [ "Four", 3 ], [ "Five", 4 ], [ "Six", 5 ]
    ])
  end

  it "allows several removed members to have a null rank" do
    members(:five).remove!
    members(:six).reload.remove!

    expect(members(:five).reload.rank).to be_nil
    expect(members(:six).rank).to be_nil
    expect(clubs(:bracknell).ladder.pluck(:rank)).to eq((1..4).to_a)
  end

  it "still resolves a removed member's name from an old match" do
    match = Match.record!(
      club: clubs(:bracknell),
      first_member: members(:one),
      second_member: members(:two),
      winner: nil
    )

    members(:one).remove!

    expect(match.reload.first_member.name).to eq("One")
    expect(match.first_member.surname).to eq("Player")
    expect(members(:one).reload.rank).to be_nil
  end

  it "refuses to destroy a member who has played" do
    Match.record!(
      club: clubs(:bracknell),
      first_member: members(:one),
      second_member: members(:two),
      winner: members(:two)
    )

    expect { members(:one).reload.destroy! }.to raise_error(ActiveRecord::RecordNotDestroyed)
    expect(members(:one).reload.name).to eq("One")
    expect(Match.count).to eq(1)
  end

  it "allows the same rank in another club and rejects a duplicate in one club" do
    expect(members(:one).rank).to eq(members(:guest).rank)

    now = Time.current
    expect {
      Member.insert_all!([ {
        club_id: clubs(:bracknell).id,
        name: "Extra",
        surname: "Player",
        rank: 1,
        games_played: 0,
        email_ciphertext: "x",
        birthday_ciphertext: "y",
        created_at: now,
        updated_at: now
      } ])
    }.to raise_error(ActiveRecord::RecordNotUnique)
  end
end
