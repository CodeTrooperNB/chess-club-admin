require "rails_helper"

RSpec.describe User, type: :model do
  fixtures :clubs, :users

  it "defaults a new staff account to viewer" do
    user = User.new(club: clubs(:netstock), email_address: "new@netstockcc.example", password: "password")

    expect(user.role).to eq("viewer")
    expect(user).to be_viewer
    expect(user).not_to be_can_manage_members
    expect(user).not_to be_can_record_matches
    expect(user).not_to be_can_manage_users
  end

  it "lets a secretary manage members and record matches, and not staff" do
    user = users(:secretary)

    expect(user).to be_can_manage_members
    expect(user).to be_can_record_matches
    expect(user).not_to be_can_manage_users
  end

  it "lets an admin manage staff, and not members or matches" do
    user = users(:admin)

    expect(user).to be_can_manage_users
    expect(user).not_to be_can_manage_members
    expect(user).not_to be_can_record_matches
  end

  it "keeps one admin when a role changes or an account is removed" do
    admin = users(:admin)

    expect { admin.remove! }.to raise_error(ActiveRecord::RecordInvalid)
    expect(admin.reload).to be_admin

    expect {
      admin.update_account!(email_address: admin.email_address, role: "secretary")
    }.to raise_error(ActiveRecord::RecordInvalid)
    expect(admin.reload).to be_admin

    other = User.create!(club: clubs(:netstock), email_address: "second@netstockcc.example", password: "password", role: :admin)
    other.update_account!(email_address: other.email_address, role: "viewer")
    expect(other.reload).to be_viewer
    expect(admin.reload).to be_admin

    other.update_account!(email_address: other.email_address, role: "admin")
    admin.remove!
    expect(User.exists?(admin.id)).to be false
    expect(other.reload).to be_admin
    expect { other.remove! }.to raise_error(ActiveRecord::RecordInvalid)
  end

  it "requires a club" do
    user = User.new(email_address: "new@netstockcc.example", password: "password")

    expect(user).not_to be_valid
    expect(user.errors[:club]).to be_present
  end

  it "stores the email address in lower case and rejects a duplicate" do
    created = User.create!(club: clubs(:reading), email_address: "  New.Person@Example.com ", password: "password")

    expect(created.email_address).to eq("new.person@example.com")

    duplicate = User.new(club: clubs(:netstock), email_address: "new.person@example.com", password: "password")

    expect(duplicate).not_to be_valid
    expect(duplicate.errors[:email_address]).to be_present
  end
end
