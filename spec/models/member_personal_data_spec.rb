require "rails_helper"

RSpec.describe Member, "personal data", type: :model do
  fixtures :clubs, :members, :member_data_keys

  it "stores ciphertext and reads the email and birthday back" do
    member = clubs(:netstock).members.create!(
      name: "New", surname: "Player", email: "New.Person@Example.test", birthday: "1991-05-04"
    )

    email_ciphertext = Member.where(id: member.id).pick(:email_ciphertext)
    birthday_ciphertext = Member.where(id: member.id).pick(:birthday_ciphertext)

    expect(email_ciphertext.b).not_to include("New.Person@Example.test".b)
    expect(email_ciphertext.b).not_to include("new.person@example.test".b)
    expect(birthday_ciphertext.b).not_to include("1991-05-04".b)
    expect(member.reload.email).to eq("new.person@example.test")
    expect(member.birthday).to eq(Date.new(1991, 5, 4))
    expect(member.data_key).to be_present
    expect(member.data_key.wrapped_key).to be_present
  end

  it "re-encrypts email and birthday without replacing the data key" do
    member = members(:one)
    rank = member.rank
    key_id = member.data_key.id
    wrapped_key = member.data_key.wrapped_key.dup
    email_ciphertext = Member.where(id: member.id).pick(:email_ciphertext).dup
    birthday_ciphertext = Member.where(id: member.id).pick(:birthday_ciphertext).dup
    email_bindex = Member.where(id: member.id).pick(:email_bindex).dup

    member.update!(name: "Renamed")

    expect(Member.where(id: member.id).pick(:email_ciphertext)).to eq(email_ciphertext)
    expect(Member.where(id: member.id).pick(:birthday_ciphertext)).to eq(birthday_ciphertext)
    expect(Member.where(id: member.id).pick(:email_bindex)).to eq(email_bindex)

    member.update!(email: "Changed.Address@netstockcc.example", birthday: Date.new(1992, 3, 4))

    expect(member.reload.rank).to eq(rank)
    expect(member.data_key.id).to eq(key_id)
    expect(member.data_key.wrapped_key).to eq(wrapped_key)
    expect(Member.where(id: member.id).pick(:email_ciphertext)).not_to eq(email_ciphertext)
    expect(Member.where(id: member.id).pick(:birthday_ciphertext)).not_to eq(birthday_ciphertext)
    expect(Member.where(id: member.id).pick(:email_bindex)).not_to eq(email_bindex)
    expect(member.email).to eq("changed.address@netstockcc.example")
    expect(member.birthday).to eq(Date.new(1992, 3, 4))
  end

  it "shreds a member who has played and leaves the ciphertext in place" do
    member = members(:one)
    email_ciphertext = Member.where(id: member.id).pick(:email_ciphertext).dup
    birthday_ciphertext = Member.where(id: member.id).pick(:birthday_ciphertext).dup
    match = Match.record!(
      club: clubs(:netstock),
      first_member: member,
      second_member: members(:two),
      winner: nil
    )

    member.remove!

    expect(member.reload.rank).to be_nil
    expect(member.removed_at).to be_present
    expect(clubs(:netstock).ladder.pluck(:name, :rank)).to eq([
      [ "Two", 1 ], [ "Three", 2 ], [ "Four", 3 ], [ "Five", 4 ], [ "Six", 5 ]
    ])
    expect(match.reload.first_member.name).to eq("One")
    expect(MemberDataKey.find_by(member_id: member.id)).to be_nil
    expect(Member.where(id: member.id).pick(:email_ciphertext)).to eq(email_ciphertext)
    expect(Member.where(id: member.id).pick(:birthday_ciphertext)).to eq(birthday_ciphertext)
    expect(member.email_ciphertext).to be_present
    expect(member.birthday_ciphertext).to be_present
    expect(member.email_bindex).to be_nil
    expect { member.email }.to raise_error(Member::ShreddedAttribute)
    expect { member.birthday }.to raise_error(Member::ShreddedAttribute)
  end

  it "rejects a duplicate email in the club until the blind index is cleared" do
    expect {
      clubs(:netstock).members.create!(
        name: "Copy", surname: "Player", email: "one@netstockcc.example", birthday: "1990-01-01"
      )
    }.to raise_error(ActiveRecord::RecordInvalid)

    other = clubs(:reading).members.create!(
      name: "Copy", surname: "Player", email: "one@netstockcc.example", birthday: "1990-01-01"
    )
    expect(other.email).to eq("one@netstockcc.example")
    expect(other.club).to eq(clubs(:reading))

    members(:one).remove!

    created = clubs(:netstock).members.create!(
      name: "Copy", surname: "Player", email: "one@netstockcc.example", birthday: "1990-01-01"
    )
    expect(created.email).to eq("one@netstockcc.example")
    expect(created.rank).to eq(6)
  end

  it "rolls back a remove that fails while touching the club" do
    member = members(:three)
    rank = member.rank
    key_id = member.data_key.id
    wrapped_key = member.data_key.wrapped_key.dup
    email_ciphertext = Member.where(id: member.id).pick(:email_ciphertext).dup
    birthday_ciphertext = Member.where(id: member.id).pick(:birthday_ciphertext).dup
    email_bindex = Member.where(id: member.id).pick(:email_bindex).dup

    allow(member.club).to receive(:touch).and_raise(RuntimeError, "club touch failed")

    expect { member.remove! }.to raise_error(RuntimeError, "club touch failed")

    member.reload
    expect(member.data_key.id).to eq(key_id)
    expect(member.data_key.wrapped_key).to eq(wrapped_key)
    expect(Member.where(id: member.id).pick(:email_bindex)).to eq(email_bindex)
    expect(Member.where(id: member.id).pick(:email_ciphertext)).to eq(email_ciphertext)
    expect(Member.where(id: member.id).pick(:birthday_ciphertext)).to eq(birthday_ciphertext)
    expect(member.rank).to eq(rank)
    expect(member.removed_at).to be_nil
  end

  it "does not restore the blind index when an email save follows a committed delete" do
    member = members(:one)
    email_ciphertext = Member.where(id: member.id).pick(:email_ciphertext).dup
    birthday_ciphertext = Member.where(id: member.id).pick(:birthday_ciphertext).dup
    stale = Member.find(member.id)

    member.remove!

    saved = stale.update(
      name: "Renamed",
      surname: "Person",
      email: "after-delete@netstockcc.example",
      birthday: "1992-02-02"
    )

    expect(saved).to be false
    expect(stale.errors[:base]).to include("A removed member cannot be edited")

    stored = Member.find(member.id)
    expect(stored.name).to eq("One")
    expect(stored.removed_at).to be_present
    expect(stored.rank).to be_nil
    expect(stored.email_bindex).to be_nil
    expect(stored.email_ciphertext).to eq(email_ciphertext)
    expect(stored.birthday_ciphertext).to eq(birthday_ciphertext)
    expect(MemberDataKey.find_by(member_id: member.id)).to be_nil

    created = clubs(:netstock).members.create!(
      name: "Copy", surname: "Player", email: "one@netstockcc.example", birthday: "1990-01-01"
    )
    expect(created.email).to eq("one@netstockcc.example")
  end

  it "still rejects rank when an email change reloads under the club lock" do
    member = members(:two)

    expect {
      member.update!(rank: 1, email: "two-moved@netstockcc.example", birthday: member.birthday)
    }.to raise_error(ActiveRecord::RecordInvalid)

    expect(member.reload.rank).to eq(2)
    expect(member.email).to eq("two@netstockcc.example")
  end

  it "rejects edits to rank, games played, and ciphertext" do
    member = members(:two)
    email_ciphertext = Member.where(id: member.id).pick(:email_ciphertext).dup

    expect { member.update!(rank: 4) }.to raise_error(ActiveRecord::RecordInvalid)
    expect(member.reload.rank).to eq(2)

    expect { member.update!(games_played: 3) }.to raise_error(ActiveRecord::RecordInvalid)
    expect(member.reload.games_played).to eq(0)

    expect { member.update!(email_ciphertext: "direct") }.to raise_error(ActiveRecord::RecordInvalid)
    expect(Member.where(id: member.id).pick(:email_ciphertext)).to eq(email_ciphertext)
  end

  it "locks the club before a new name is saved, and an email change leaves the club time alone" do
    member = members(:one)
    club = member.club
    stamp = club.reload.updated_at

    member.update!(email: "one-new@netstockcc.example")
    expect(club.reload.updated_at).to eq(stamp)

    statements = []
    subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |_name, _start, _finish, _id, payload|
      statements << payload[:sql]
    end
    Member.find(member.id).update!(name: "Renamed")
    ActiveSupport::Notifications.unsubscribe(subscriber)

    club_lock = statements.index { |sql| sql.include?("FOR UPDATE") && sql.include?("clubs") }
    member_update = statements.index { |sql| sql.include?("UPDATE") && sql.include?("members") }
    expect(club_lock).not_to be_nil
    expect(member_update).not_to be_nil
    expect(club_lock).to be < member_update
    expect(club.reload.updated_at).to be > stamp

    stamp = club.reload.updated_at
    Member.find(member.id).update!(surname: "Person")
    expect(club.reload.updated_at).to be > stamp
  end
end
