# A player on one club ladder.
# Create puts them last and ignores a supplied rank or games played.
# Email and birthday are encrypted with this member's data key.
# Changing either takes the club lock until the save commits, and does nothing if that key is gone.
# remove! drops them off the ladder, deletes that key, and clears the blind index.
# It leaves the ciphertext in place and keeps the row, so old matches still show their name.
# update! cannot change rank, games played, club, or removed_at. A removed member cannot be edited.
class Member < ApplicationRecord
  class ShreddedAttribute < StandardError; end

  belongs_to :club

  # One wrapped data key for this member. Deleting the row is what makes email and birthday unreadable.
  has_one :data_key, class_name: "MemberDataKey", dependent: :destroy, inverse_of: :member

  has_many :matches_as_first_member,
    class_name: "Match",
    foreign_key: :first_member_id,
    inverse_of: :first_member,
    dependent: :restrict_with_error
  has_many :matches_as_second_member,
    class_name: "Match",
    foreign_key: :second_member_id,
    inverse_of: :second_member,
    dependent: :restrict_with_error
  has_many :won_matches,
    class_name: "Match",
    foreign_key: :winner_id,
    inverse_of: :winner,
    dependent: :restrict_with_error

  scope :active, -> { where(removed_at: nil) }

  def full_name
    "#{name} #{surname}"
  end

  KEPT_ASSIGNMENTS = %w[name surname rank games_played club_id removed_at].freeze
  private_constant :KEPT_ASSIGNMENTS

  validates :name, :surname, presence: true
  validates :email, presence: true, format: { with: URI::MailTo::EMAIL_REGEXP }, if: :personal_data_required?
  validates :birthday, presence: true, if: :personal_data_required?
  validates :rank, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :games_played, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :birthday_is_real, if: :personal_data_required?
  validate :email_is_unique_in_club, if: :email_uniqueness_required?
  validate :ladder_columns_stay_put, on: :update
  validate :removed_member_cannot_be_edited, on: :update
  validate :personal_columns_come_from_writers, on: :update

  before_validation :append_to_ladder, on: :create
  before_validation :lock_club_for_visible_name, on: :update
  before_validation :lock_personal_write, on: :update
  before_save :write_personal_data
  after_create :touch_club
  after_update :touch_club, if: :visible_name_changed?
  after_create_commit :refresh_open_board
  after_update_commit :refresh_open_board_for_visible_name, if: :visible_name_changed?

  # Normalizes the address. The save encrypts it with this member's data key and refreshes the blind index.
  def email=(value)
    @email_from_writer = true
    @email_plaintext = nil
    @email = value.nil? ? nil : Member::Cipher.normalize_email(value)
  end

  def email
    raise ShreddedAttribute, "email is unreadable" if personal_data_shredded?

    return @email if @email_from_writer

    ciphertext = new_record? ? email_ciphertext : email_ciphertext_in_database
    return if ciphertext.nil?

    @email_plaintext ||= Member::Cipher.decrypt(current_data_key, ciphertext)
  end

  # Accepts a Date or an ISO date. The save encrypts YYYY-MM-DD with this member's data key.
  def birthday=(value)
    @birthday_from_writer = true
    @birthday_plaintext = nil
    @birthday = coerce_birthday(value)
  end

  def birthday
    raise ShreddedAttribute, "birthday is unreadable" if personal_data_shredded?

    return @birthday if @birthday_from_writer

    ciphertext = new_record? ? birthday_ciphertext : birthday_ciphertext_in_database
    return if ciphertext.nil?

    @birthday_plaintext ||= Date.iso8601(Member::Cipher.decrypt(current_data_key, ciphertext))
  end

  # Closes the gap below this player and sets removed_at, under the club lock.
  # Deletes the data key and clears the blind index before the club is touched. The ciphertext stays.
  # MySQL allows many null ranks, and many null blind indexes, on those unique indexes.
  def remove!
    club.with_lock do
      # Keep this object. reload drops the association, and club.touch has to be the locked row.
      locked_club = club
      reload

      if removed_at.present?
        errors.add(:base, "Member is already removed")
        raise ActiveRecord::RecordInvalid, self
      end

      closing = locked_club.ladder.where(rank: (rank + 1)..).to_a
      changes = closing.map { |member| [ member, member.rank - 1 ] }
      changes << [ self, nil ]
      locked_club.write_ranks!(changes)
      update_columns(removed_at: Time.current)
      shred_personal_data
      locked_club.touch
      self
    end
    club.refresh_open_boards!(self)
    self
  end

  def reload(...)
    reset_personal_readers
    super
  end

  private
    # The club lock is taken inside the create transaction, so it is held until the insert commits.
    def append_to_ladder
      return if club.nil?

      club.with_lock do
        self.rank = club.members.active.maximum(:rank).to_i + 1
        self.games_played = 0
        self.removed_at = nil
      end
    end

    # The cached ladder is keyed on the club row, so a new or renamed player refreshes that row.
    def touch_club
      club.touch
    end

    # A new name takes the club lock before this player is saved, same as a match.
    def lock_club_for_visible_name
      return if club_id.nil?
      return unless will_save_change_to_name? || will_save_change_to_surname?

      Club.lock.find(club_id)
    end

    def visible_name_changed?
      saved_change_to_name? || saved_change_to_surname?
    end

    # Adding a player and renaming a player both refresh an open board.
    # These stay separate callbacks, because one shared name would drop the add.
    def refresh_open_board
      club.refresh_open_boards!(self)
    end

    def refresh_open_board_for_visible_name
      refresh_open_board
    end

    # Joins the save transaction, so the club lock is held until that save commits.
    # The member and key reads are locking reads. A normal reload can keep a snapshot
    # from before this waited, and then write the blind index onto a row whose key is gone.
    def lock_personal_write
      return unless @email_from_writer || @birthday_from_writer
      return if club_id.nil?

      assigned = changes_to_save.slice(*KEPT_ASSIGNMENTS).transform_values(&:last)
      email_value = @email
      birthday_value = @birthday
      email_flag = @email_from_writer
      birthday_flag = @birthday_from_writer

      transaction do
        Club.lock.find(club_id)
        fresh = self.class.lock.find(id)
        key_gone = MemberDataKey.lock.find_by(member_id: id).nil?
        already_removed = fresh.removed_at.present?

        fresh.attributes.each { |name, value| self[name] = value }
        clear_changes_information
        association(:data_key).reset

        assigned.each { |attr, value| self[attr] = value }
        if email_flag
          @email_from_writer = true
          @email = email_value
          @email_plaintext = nil
        end
        if birthday_flag
          @birthday_from_writer = true
          @birthday = birthday_value
          @birthday_plaintext = nil
        end

        if already_removed || key_gone
          errors.add(:base, "A removed member cannot be edited")
          throw :abort
        end
      end
    end

    def ladder_columns_stay_put
      errors.add(:rank, "cannot be edited") if rank_changed?
      errors.add(:games_played, "cannot be edited") if games_played_changed?
      errors.add(:club_id, "cannot be changed") if club_id_changed?
      errors.add(:removed_at, "cannot be edited") if removed_at_changed?
    end

    def removed_member_cannot_be_edited
      return if removed_at_in_database.nil?

      errors.add(:base, "A removed member cannot be edited")
    end

    def personal_columns_come_from_writers
      if will_save_change_to_email_ciphertext? && !@email_from_writer
        errors.add(:email_ciphertext, "cannot be assigned")
      end
      if will_save_change_to_birthday_ciphertext? && !@birthday_from_writer
        errors.add(:birthday_ciphertext, "cannot be assigned")
      end
      if will_save_change_to_email_bindex? && !@email_from_writer
        errors.add(:email_bindex, "cannot be assigned")
      end
    end

    def personal_data_required?
      new_record? || !personal_data_shredded?
    end

    def personal_data_shredded?
      persisted? && data_key.nil?
    end

    def email_uniqueness_required?
      return false unless personal_data_required?
      return false unless new_record? || @email_from_writer

      email.present?
    end

    def email_is_unique_in_club
      return if club_id.nil?

      bindex = Member::Cipher.blind_index(email)
      scope = self.class.where(club_id: club_id, email_bindex: bindex)
      scope = scope.where.not(id: id) if persisted?
      errors.add(:email, "has already been taken") if scope.exists?
    end

    def birthday_is_real
      date = birthday
      return if date.nil?

      if date.year < 1900
        errors.add(:birthday, "must be on or after 1900")
      elsif date > Date.current
        errors.add(:birthday, "cannot be in the future")
      end
    end

    def coerce_birthday(value)
      case value
      when String
        text = value.strip
        return if text.empty?
        return unless /\A\d{4}-\d{2}-\d{2}\z/.match?(text)

        date = Date.iso8601(text)
        date if date.strftime("%Y-%m-%d") == text
      when Date
        value if value.instance_of?(Date)
      end
    rescue Date::Error
      nil
    end

    # A new member gets a new data key. A later edit reuses that key and only changes the nonce.
    def write_personal_data
      if new_record?
        key_bytes = Member::Cipher.generate_data_key
        build_data_key(wrapped_key: Member::Cipher.wrap(key_bytes))
        self.email_ciphertext = Member::Cipher.encrypt(key_bytes, email)
        self.birthday_ciphertext = Member::Cipher.encrypt(key_bytes, birthday.strftime("%Y-%m-%d"))
        self.email_bindex = Member::Cipher.blind_index(email)
      elsif @email_from_writer || @birthday_from_writer
        raise ShreddedAttribute, "email is unreadable" if data_key.nil?

        key_bytes = Member::Cipher.unwrap(data_key.wrapped_key)
        if @email_from_writer
          self.email_ciphertext = Member::Cipher.encrypt(key_bytes, email)
          self.email_bindex = Member::Cipher.blind_index(email)
        end
        if @birthday_from_writer
          self.birthday_ciphertext = Member::Cipher.encrypt(key_bytes, birthday.strftime("%Y-%m-%d"))
        end
      end
    end

    def shred_personal_data
      data_key&.destroy!
      association(:data_key).reset
      update_columns(email_bindex: nil)
      reset_personal_readers
    end

    def current_data_key
      Member::Cipher.unwrap(data_key.wrapped_key)
    end

    def reset_personal_readers
      @email_from_writer = false
      @birthday_from_writer = false
      @email = nil
      @birthday = nil
      @email_plaintext = nil
      @birthday_plaintext = nil
    end
end
