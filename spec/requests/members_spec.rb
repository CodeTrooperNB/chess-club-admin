require "rails_helper"

RSpec.describe "Members", type: :request do
  fixtures :clubs, :members, :member_data_keys, :users

  it "adds a member at the bottom of the club ladder without storing plaintext" do
    sign_in_as users(:secretary)
    email = "ada@netstockcc.example"
    birthday = "1990-12-03"

    expect {
      post members_path, params: {
        member: { name: "Ada", surname: "Lovelace", email: email, birthday: birthday }
      }
    }.to change { clubs(:netstock).members.count }.by(1)

    created = clubs(:netstock).ladder.last
    expect(response).to redirect_to(members_path)
    expect(flash[:notice]).to include("rank #{created.rank}")
    expect(created.name).to eq("Ada")
    expect(created.surname).to eq("Lovelace")
    expect(created.rank).to eq(7)
    expect(created.email).to eq(email)
    expect(created.birthday).to eq(Date.new(1990, 12, 3))
    expect(clubs(:netstock).ladder.pluck(:name, :rank).last).to eq([ "Ada", 7 ])

    row = Member.connection.select_one(Member.sanitize_sql_array([
      "SELECT email_ciphertext, birthday_ciphertext FROM members WHERE id = ?",
      created.id
    ]))
    email_ciphertext = row.fetch("email_ciphertext")
    birthday_ciphertext = row.fetch("birthday_ciphertext")
    expect(email_ciphertext).to be_present
    expect(birthday_ciphertext).to be_present
    expect(email_ciphertext.b).not_to include(email.b)
    expect(birthday_ciphertext.b).not_to include(birthday.b)
  end

  it "updates name, surname, email, and birthday without changing rank" do
    sign_in_as users(:secretary)
    member = members(:one)
    rank = member.rank

    get edit_member_path(member)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Rank #{rank}")
    expect(response.body).not_to include("name=\"member[rank]\"")

    patch member_path(member), params: {
      member: {
        name: "Renamed",
        surname: "Person",
        email: "renamed@netstockcc.example",
        birthday: "1988-03-04"
      }
    }

    expect(response).to redirect_to(members_path)
    expect(member.reload.rank).to eq(rank)
    expect(member.name).to eq("Renamed")
    expect(member.surname).to eq("Person")
    expect(member.email).to eq("renamed@netstockcc.example")
    expect(member.birthday).to eq(Date.new(1988, 3, 4))

    follow_redirect!
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Renamed")
    expect(response.body).not_to include("renamed@netstockcc.example")
    expect(response.body).not_to include("1988-03-04")
  end

  it "removes a member who has played, closes the ladder, and clears the blind index" do
    sign_in_as users(:secretary)
    member = members(:three)
    match = Match.record!(
      club: clubs(:netstock),
      first_member: member,
      second_member: members(:four),
      winner: nil
    )

    delete member_path(member)

    expect(response).to redirect_to(members_path)
    expect(member.reload.rank).to be_nil
    expect(member.removed_at).to be_present
    expect(member.email_bindex).to be_nil
    expect(clubs(:netstock).ladder.pluck(:name, :rank)).to eq([
      [ "One", 1 ], [ "Two", 2 ], [ "Four", 3 ], [ "Five", 4 ], [ "Six", 5 ]
    ])
    expect(match.reload.first_member.name).to eq("Three")
    expect(match.first_member.surname).to eq("Player")
  end

  it "does not apply a posted rank or games played" do
    sign_in_as users(:secretary)
    member = members(:four)

    patch member_path(member), params: {
      member: {
        name: "Four",
        surname: "Player",
        email: "four@netstockcc.example",
        birthday: "1994-04-04",
        rank: 1,
        games_played: 8
      }
    }

    expect(response).to redirect_to(members_path)
    expect(member.reload.rank).to eq(4)
    expect(member.games_played).to eq(0)
    expect(members(:one).reload.rank).to eq(1)
  end

  it "re-renders a duplicate email in the club and accepts that email in the other club" do
    sign_in_as users(:secretary)
    email = "ada@netstockcc.example"
    birthday = "1990-12-03"

    post members_path, params: {
      member: { name: "Ada", surname: "Lovelace", email: email, birthday: birthday }
    }
    expect(response).to redirect_to(members_path)

    expect {
      post members_path, params: {
        member: { name: "Augusta", surname: "King", email: email, birthday: birthday }
      }
    }.not_to change(Member, :count)

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Add a member")
    expect(response.body).to include("Augusta")
    expect(response.body).to include(email)
    expect(clubs(:netstock).members.where(name: "Ada").count).to eq(1)

    reading_secretary = clubs(:reading).users.create!(
      email_address: "secretary@reading.example",
      password: "password",
      role: :secretary
    )
    sign_in_as reading_secretary

    expect {
      post members_path, params: {
        member: { name: "Ada", surname: "Lovelace", email: email, birthday: birthday }
      }
    }.to change { clubs(:reading).members.count }.by(1)

    expect(response).to redirect_to(members_path)
    expect(clubs(:reading).ladder.last.email).to eq(email)
  end

  %i[ viewer admin ].each do |role|
    it "refuses a #{role} who opens the member list or adds a member" do
      sign_in_as users(role)
      before = Member.order(:id).map(&:attributes)

      get members_path
      expect(response).to have_http_status(:forbidden)
      expect(Member.order(:id).map(&:attributes)).to eq(before)

      expect {
        post members_path, params: {
          member: { name: "New", surname: "Player", email: "new@netstockcc.example", birthday: "1999-09-09" }
        }
      }.not_to change(Member, :count)

      expect(response).to have_http_status(:forbidden)
      expect(Member.order(:id).map(&:attributes)).to eq(before)
    end
  end

  it "redirects an edit that loses the race to delete instead of rendering the form" do
    sign_in_as users(:secretary)
    member = members(:one)
    ciphertext = Member.where(id: member.id).pick(:email_ciphertext).dup

    allow_any_instance_of(Member).to receive(:update) do |receiver, _attrs|
      receiver.errors.add(:base, "A removed member cannot be edited")
      Member.find(receiver.id).remove!
      false
    end

    patch member_path(member), params: {
      member: { name: "Renamed", surname: "Person", email: "after@netstockcc.example", birthday: "1992-02-02" }
    }

    expect(response).to redirect_to(members_path)
    expect(flash[:alert]).to eq("A removed member cannot be edited")
    follow_redirect!
    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("after@netstockcc.example")

    stored = Member.find(member.id)
    expect(stored.name).to eq("One")
    expect(stored.email_bindex).to be_nil
    expect(stored.email_ciphertext).to eq(ciphertext)
  end

  it "returns not found when the member is already removed" do
    sign_in_as users(:secretary)
    member = members(:six)
    member.remove!
    ciphertext = Member.where(id: member.id).pick(:email_ciphertext).dup

    get edit_member_path(member)
    expect(response).to have_http_status(:not_found)

    patch member_path(member), params: {
      member: { name: "No", surname: "Edit", email: "no@netstockcc.example", birthday: "1991-01-01" }
    }
    expect(response).to have_http_status(:not_found)

    delete member_path(member)
    expect(response).to have_http_status(:not_found)

    stored = Member.find(member.id)
    expect(stored.name).to eq("Six")
    expect(stored.email_bindex).to be_nil
    expect(stored.email_ciphertext).to eq(ciphertext)
    expect(MemberDataKey.find_by(member_id: member.id)).to be_nil
  end

  it "re-renders when the unique index rejects a duplicate email" do
    sign_in_as users(:secretary)
    allow_any_instance_of(Member).to receive(:email_is_unique_in_club)

    expect {
      post members_path, params: {
        member: { name: "Copy", surname: "Player", email: "one@netstockcc.example", birthday: "1990-01-01" }
      }
    }.not_to change(Member, :count)

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Email has already been taken")
    expect(response.body).to include("Copy")
  end

  it "re-renders when an edit loses the unique index" do
    sign_in_as users(:secretary)
    member = members(:two)
    allow_any_instance_of(Member).to receive(:email_is_unique_in_club)

    patch member_path(member), params: {
      member: { name: "Two", surname: "Player", email: "one@netstockcc.example", birthday: "1992-02-02" }
    }

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Email has already been taken")
    expect(member.reload.email).to eq("two@netstockcc.example")
  end

  it "asks the secretary to submit again when a lock wait stops the write" do
    sign_in_as users(:secretary)
    member = members(:one)
    timeout = ActiveRecord::LockWaitTimeout.new("Lock wait timeout exceeded")

    allow_any_instance_of(Member).to receive(:save).and_raise(timeout)
    post members_path, params: {
      member: { name: "Ada", surname: "Lovelace", email: "ada@netstockcc.example", birthday: "1990-12-03" }
    }
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("The ladder was busy, so nothing was saved. Submit again.")

    allow_any_instance_of(Member).to receive(:update).and_raise(timeout)
    patch member_path(member), params: {
      member: { name: "One", surname: "Player", email: "one-new@netstockcc.example", birthday: "1991-01-01" }
    }
    expect(response).to redirect_to(members_path)
    expect(flash[:alert]).to eq("The ladder was busy, so nothing was saved. Submit again.")
    expect(member.reload.email).to eq("one@netstockcc.example")

    allow_any_instance_of(Member).to receive(:remove!).and_raise(timeout)
    delete member_path(member)
    expect(response).to redirect_to(members_path)
    expect(flash[:alert]).to eq("The ladder was busy, so nothing was saved. Submit again.")
    expect(member.reload.removed_at).to be_nil
    expect(member.email_bindex).to be_present
  end

  it "does not update a member from another club" do
    sign_in_as users(:secretary)
    guest = members(:guest)
    before = guest.attributes.dup

    patch member_path(guest), params: {
      member: { name: "Changed", surname: "Name", email: "changed@reading.example", birthday: "1980-01-01" }
    }

    expect(response).to have_http_status(:not_found)
    expect(guest.reload.attributes).to eq(before)
  end
end
