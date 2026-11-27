# A player on one club ladder.
# Create puts them last and ignores a supplied rank or games played.
# remove! drops them off the ladder and keeps the row, so old matches still show their name.
# update! cannot change rank, games played, club, or removed_at.
class Member < ApplicationRecord
  belongs_to :club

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

  validates :name, :surname, presence: true
  validates :rank, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :games_played, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :ladder_columns_stay_put, on: :update

  before_validation :append_to_ladder, on: :create
  after_create :touch_club

  # Closes the gap below this player, sets rank to nil, and sets removed_at.
  # MySQL allows many null ranks on the unique (club_id, rank) index.
  def remove!
    club.with_lock do
      reload

      if removed_at.present?
        errors.add(:base, "Member is already removed")
        raise ActiveRecord::RecordInvalid, self
      end

      closing = club.ladder.where(rank: (rank + 1)..).to_a
      changes = closing.map { |member| [ member, member.rank - 1 ] }
      changes << [ self, nil ]
      club.write_ranks!(changes)
      update_columns(removed_at: Time.current)
      club.touch
      self
    end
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

    def touch_club
      club.touch
    end

    def ladder_columns_stay_put
      errors.add(:rank, "cannot be edited") if rank_changed?
      errors.add(:games_played, "cannot be edited") if games_played_changed?
      errors.add(:club_id, "cannot be changed") if club_id_changed?
      errors.add(:removed_at, "cannot be edited") if removed_at_changed?
    end
end
