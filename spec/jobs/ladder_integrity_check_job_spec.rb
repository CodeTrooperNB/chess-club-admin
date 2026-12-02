require "rails_helper"
require "fugit"

RSpec.describe LadderIntegrityCheckJob, type: :job do
  fixtures :clubs, :members, :member_data_keys

  def add_player(club, name, email)
    club.members.create!(name: name, surname: "Player", email: email, birthday: "1990-01-01")
  end

  def ranks_and_games
    Member.order(:id).pluck(:id, :rank, :games_played)
  end

  it "passes a healthy ladder and does not move anyone" do
    before = ranks_and_games

    expect_any_instance_of(Member).not_to receive(:email)
    expect_any_instance_of(Member).not_to receive(:birthday)
    expect { described_class.perform_now }.not_to raise_error

    expect(ranks_and_games).to eq(before)
  end

  it "passes after results, a new player, and a player leaving, and does not move anyone" do
    club = Club.create!(name: "Replay")
    ada = add_player(club, "Ada", "ada@replay.test")
    grace = add_player(club, "Grace", "grace@replay.test")
    ken = add_player(club, "Ken", "ken@replay.test")
    Match.record!(club: club, first_member: ada, second_member: grace, winner: grace)
    donald = add_player(club, "Donald", "donald@replay.test")
    ken.remove!

    before = ranks_and_games
    expect(club.ladder.pluck(:name)).to eq(%w[Grace Ada Donald])

    expect { described_class.perform_now }.not_to raise_error
    expect(ranks_and_games).to eq(before)
    expect(donald.reload.rank).to eq(3)
    expect(ken.reload.rank).to be_nil
  end

  it "accepts a join or a player leaving that shares a moment with a result, and does not move anyone" do
    club = Club.create!(name: "Tied")
    ada = add_player(club, "Ada", "ada@tied.test")
    grace = add_player(club, "Grace", "grace@tied.test")
    ken = add_player(club, "Ken", "ken@tied.test")
    ken.remove!
    match = Match.record!(club: club, first_member: ada, second_member: grace, winner: grace)
    donald = add_player(club, "Donald", "donald@tied.test")
    earlier = Time.zone.local(2020, 1, 1, 12, 0, 0)
    moment = earlier + 1.hour
    ada.update_columns(created_at: earlier)
    grace.update_columns(created_at: earlier + 1.minute)
    ken.update_columns(created_at: earlier + 2.minutes)
    Member.where(id: ken.id).update_all(removed_at: moment)
    Match.where(id: match.id).update_all(created_at: moment)
    donald.update_columns(created_at: moment)
    before = ranks_and_games

    expect { described_class.perform_now }.not_to raise_error

    expect(ranks_and_games).to eq(before)
    expect(club.ladder.pluck(:name)).to eq(%w[Grace Ada Donald])
  end

  it "fails on a gap and does not repair it" do
    members(:six).update_columns(rank: 8)
    before = ranks_and_games
    logged = []
    allow(Rails.logger).to receive(:error) { |message| logged << message }

    expect { described_class.perform_now }.to raise_error(Club::BrokenLadder, /not ranks 1 through/)

    expect(ranks_and_games).to eq(before)
    expect(members(:six).reload.rank).to eq(8)
    expect(logged.join).to include("Ladder check failed for Netstock Chess Club")
    expect(logged.join).not_to include("@")
  end

  it "fails when games played do not match the saved results, and does not change them" do
    members(:two).update_columns(games_played: 4)
    before = ranks_and_games

    expect { described_class.perform_now }.to raise_error(Club::BrokenLadder, /games played/)

    expect(ranks_and_games).to eq(before)
    expect(members(:two).reload.games_played).to eq(4)
  end

  it "fails when a saved result does not replay to the ladder, and does not change ranks" do
    club = Club.create!(name: "Snapshot")
    ada = add_player(club, "Ada", "ada@snapshot.test")
    grace = add_player(club, "Grace", "grace@snapshot.test")
    match = Match.record!(club: club, first_member: ada, second_member: grace, winner: nil)
    Match.where(id: match.id).update_all(first_member_rank_after: match.first_member_rank_after + 9)
    before = ranks_and_games

    expect { described_class.perform_now }.to raise_error(Club::BrokenLadder)

    expect(ranks_and_games).to eq(before)
  end

  it "is scheduled once a night" do
    schedule = YAML.load_file(Rails.root.join("config/recurring.yml"))
    task = schedule.fetch("production").fetch("ladder_integrity_check")

    expect(task).to include("class" => "LadderIntegrityCheckJob", "schedule" => "0 2 * * * Europe/London")
    expect(task).not_to have_key("args")
    expect(Fugit.parse(task.fetch("schedule")).zone).to eq("Europe/London")
  end

  describe "a duplicate rank" do
    self.use_transactional_tests = false

    after do
      if @club
        member_ids = Member.where(club_id: @club.id).pluck(:id)
        Match.where(club_id: @club.id).delete_all
        MemberDataKey.where(member_id: member_ids).delete_all
        Member.where(id: member_ids).delete_all
        Club.where(id: @club.id).delete_all
      end
      restore_rank_index
    end

    it "fails and does not repair the ladder" do
      @club = Club.create!(name: "Duplicate")
      first = add_player(@club, "Ada", "ada@duplicate.test")
      second = add_player(@club, "Grace", "grace@duplicate.test")
      Member.connection.remove_index :members, name: "index_members_on_club_id_and_rank"
      second.update_columns(rank: first.rank)
      before = ranks_and_games

      expect { described_class.perform_now }.to raise_error(Club::BrokenLadder, /not ranks 1 through/)

      expect(ranks_and_games).to eq(before)
      expect(second.reload.rank).to eq(first.rank)
    end

    def restore_rank_index
      connection = Member.connection
      name = "index_members_on_club_id_and_rank"
      return if connection.index_exists?(:members, [ :club_id, :rank ], name: name, unique: true)

      connection.add_index :members, [ :club_id, :rank ], unique: true, name: name
    end
  end
end
