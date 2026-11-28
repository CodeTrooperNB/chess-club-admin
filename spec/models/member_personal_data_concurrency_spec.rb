require "rails_helper"

RSpec.describe Member, "personal data under the club lock", type: :model do
  # The other connection has to see committed rows. A test transaction would hide them.
  self.use_transactional_tests = false

  after do
    next unless @club

    member_ids = Member.where(club_id: @club.id).pluck(:id)
    Match.where(club_id: @club.id).delete_all
    MemberDataKey.where(member_id: member_ids).delete_all
    Member.where(id: member_ids).delete_all
    user_ids = User.where(club_id: @club.id).pluck(:id)
    Session.where(user_id: user_ids).delete_all
    User.where(id: user_ids).delete_all
    Club.where(id: @club.id).delete_all
  end

  it "does not write email while another connection holds the club lock" do
    member = create_member
    original_email = member.email
    ciphertext = ciphertext_for(member)
    updater = nil

    hold_club do |release|
      updater = start_email_update(member, "moved@lock.test")
      expect(updater.join(0.4)).to be_nil
      expect(Member.find(member.id).email).to eq(original_email)
      expect(ciphertext_for(member)).to eq(ciphertext)

      release << :keep
    end

    expect(updater.value).to be true
    expect(Member.find(member.id).email).to eq("moved@lock.test")
  end

  it "refuses the email save when delete commits while that save is waiting" do
    member = create_member
    original_email = member.email
    ciphertext = ciphertext_for(member)
    birthday_ciphertext = Member.where(id: member.id).pick(:birthday_ciphertext).dup
    updater = nil

    hold_club do |release|
      updater = start_email_update(member, "after-delete@lock.test", name: "Renamed")
      expect(updater.join(0.4)).to be_nil
      expect(ciphertext_for(member)).to eq(ciphertext)

      release << :remove
    end

    expect(updater.value).to be false

    stored = Member.find(member.id)
    expect(stored.name).to eq("Ada")
    expect(stored.removed_at).to be_present
    expect(stored.rank).to be_nil
    expect(stored.email_bindex).to be_nil
    expect(ciphertext_for(stored)).to eq(ciphertext)
    expect(stored.birthday_ciphertext).to eq(birthday_ciphertext)
    expect(MemberDataKey.find_by(member_id: member.id)).to be_nil

    created = @club.members.create!(
      name: "Copy", surname: "Player", email: original_email, birthday: "1990-01-01"
    )
    expect(created.email).to eq(original_email)
  end

  it "rolls remove! back when the club lock wait times out" do
    member = create_member
    bindex = Member.where(id: member.id).pick(:email_bindex).dup

    hold_club do
      Member.connection.execute("SET SESSION innodb_lock_wait_timeout = 1")
      expect { Member.find(member.id).remove! }.to raise_error(ActiveRecord::LockWaitTimeout)
    ensure
      Member.connection.execute("SET SESSION innodb_lock_wait_timeout = DEFAULT")
    end

    stored = Member.find(member.id)
    expect(stored.removed_at).to be_nil
    expect(stored.rank).to eq(1)
    expect(stored.email_bindex).to eq(bindex)
    expect(MemberDataKey.find_by(member_id: member.id)).to be_present
  end

  def create_member
    @club = Club.create!(name: "Lock #{SecureRandom.hex(4)}")
    @club.members.create!(
      name: "Ada",
      surname: "Lovelace",
      email: "ada-#{SecureRandom.hex(4)}@lock.test",
      birthday: "1990-01-01"
    )
  end

  def hold_club
    release = Queue.new
    holding = Queue.new
    holder = Thread.new do
      ActiveRecord::Base.connection_pool.with_connection do
        Club.find(@club.id).with_lock do
          holding << true
          Member.find(@club.members.pick(:id)).remove! if release.pop == :remove
        end
      end
    end

    raise "club lock was not taken" if holding.pop(timeout: 5).nil?

    yield release
  ensure
    release << :keep if defined?(release) && release && holder&.alive?
    holder&.join(5)
    holder.value if holder&.status.nil?
  end

  def start_email_update(member, email, name: member.name)
    Thread.new do
      ActiveRecord::Base.connection_pool.with_connection do
        Member.find(member.id).update(name: name, email: email, birthday: "1991-02-03")
      end
    end
  end

  def ciphertext_for(member)
    Member.where(id: member.id).pick(:email_ciphertext).dup
  end
end
