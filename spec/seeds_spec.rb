require "rails_helper"

RSpec.describe "Local seed data", type: :model do
  fixtures :clubs, :members, :member_data_keys, :users
  NETSTOCK_JOIN = [
    %w[Ada Fern],
    %w[Ben Croft],
    %w[Cara Singh],
    %w[Dan Okonkwo],
    %w[Eve Lang],
    %w[Farid Costa]
  ].freeze

  def seed
    load Rails.root.join("db/seeds.rb")
  end

  def with_staff_env(viewer_email: "viewer@netstockcc.example",
    secretary_email: "secretary@netstockcc.example",
    admin_email: "admin@netstockcc.example",
    viewer: "viewer-secret",
    secretary: "secretary-secret",
    admin: "admin-secret")
    keys = %w[VIEWER_EMAIL VIEWER_PASSWORD SECRETARY_EMAIL SECRETARY_PASSWORD ADMIN_EMAIL ADMIN_PASSWORD]
    saved = keys.to_h { |key| [ key, ENV[key] ] }
    {
      "VIEWER_EMAIL" => viewer_email,
      "VIEWER_PASSWORD" => viewer,
      "SECRETARY_EMAIL" => secretary_email,
      "SECRETARY_PASSWORD" => secretary,
      "ADMIN_EMAIL" => admin_email,
      "ADMIN_PASSWORD" => admin
    }.each do |key, value|
      value.nil? ? ENV.delete(key) : ENV[key] = value
    end

    yield
  ensure
    keys.each do |key|
      saved[key].nil? ? ENV.delete(key) : ENV[key] = saved[key]
    end
  end

  it "adds the missing players at the bottom and leaves a second run alone" do
    netstock = clubs(:netstock)
    reading = clubs(:reading)
    before = netstock.ladder.pluck(:id, :rank, :name, :surname)
    digests = {
      viewer: users(:viewer).password_digest,
      secretary: users(:secretary).password_digest,
      admin: users(:admin).password_digest
    }
    match_count = Match.count

    with_staff_env { seed }

    after = netstock.reload.ladder.pluck(:id, :rank, :name, :surname)
    expect(after.first(before.length)).to eq(before)
    expect(after.drop(before.length).map { |_, _, name, surname| [ name, surname ] }).to eq(NETSTOCK_JOIN)
    expect(netstock.ladder.pluck(:rank)).to eq((1..after.length).to_a)

    ada = netstock.members.find_by!(name: "Ada", surname: "Fern")
    expect(ada.rank).to eq(before.length + 1)
    expect(ada.email).to eq("ada.fern@netstockcc.example")
    expect(ada.games_played).to eq(0)

    expect(reading.reload.ladder.map(&:full_name)).to eq([ "Guest Player", "Gina Walsh", "Hugo Perez" ])
    expect(netstock.ladder.map(&:full_name)).not_to include("Gina Walsh", "Hugo Perez")
    expect(reading.users).to be_empty
    expect(Match.count).to eq(match_count)

    ranks = netstock.ladder.pluck(:id, :rank)
    member_count = Member.count
    user_count = User.count

    with_staff_env { seed }

    expect(netstock.reload.ladder.pluck(:id, :rank)).to eq(ranks)
    expect(Member.count).to eq(member_count)
    expect(User.count).to eq(user_count)
    expect(Match.count).to eq(match_count)
    expect(users(:viewer).reload.password_digest).to eq(digests[:viewer])
    expect(users(:secretary).reload.password_digest).to eq(digests[:secretary])
    expect(users(:admin).reload.password_digest).to eq(digests[:admin])
    expect(User.where(email_address: "viewer@netstockcc.example").count).to eq(1)
    expect(User.where(email_address: "secretary@netstockcc.example").count).to eq(1)
    expect(User.where(email_address: "admin@netstockcc.example").count).to eq(1)
  end

  it "skips a staff account when its password is missing and still leaves the clubs" do
    expect {
      with_staff_env(viewer_email: "absent-viewer@netstockcc.example", viewer: nil) { seed }
    }.to output(/No viewer for absent-viewer@netstockcc.example/).to_stderr

    expect(User.find_by(email_address: "absent-viewer@netstockcc.example")).to be_nil
    expect(clubs(:netstock).members.find_by(name: "Ada", surname: "Fern")).to be_present
    expect(clubs(:reading).members.find_by(name: "Gina", surname: "Walsh")).to be_present
    expect(users(:viewer).reload).to be_viewer
    expect(users(:secretary).reload).to be_secretary
    expect(users(:admin).reload).to be_admin
  end

  it "does not put a player who has left back on the ladder" do
    with_staff_env { seed }

    player = clubs(:netstock).members.find_by!(name: "Ada", surname: "Fern")
    player.remove!

    with_staff_env { seed }

    expect(clubs(:netstock).members.where(name: "Ada", surname: "Fern").count).to eq(1)
    expect(player.reload.removed_at).to be_present
    expect(player.rank).to be_nil
    expect(clubs(:netstock).ladder.map(&:full_name)).not_to include("Ada Fern")
  end
end
