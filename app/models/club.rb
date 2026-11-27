class Club < ApplicationRecord
  # InnoDB checks the unique index immediately, so a shift parks rows above any real rank first.
  RANK_OFFSET = 100_000

  has_many :members, dependent: :restrict_with_error
  has_many :matches, dependent: :restrict_with_error

  validates :name, presence: true

  def ladder
    members.active.order(:rank)
  end

  def write_ranks!(changes)
    changing = changes.reject { |member, new_rank| member.rank == new_rank }
    return if changing.empty?

    changing.each do |member, _new_rank|
      if member.rank.nil? || member.rank >= RANK_OFFSET
        raise ArgumentError, "rank is outside the ladder range"
      end
    end

    transaction do
      changing.sort_by { |member, _new_rank| member.id }.each do |member, _new_rank|
        member.update_columns(rank: member.rank + RANK_OFFSET)
      end

      changing.sort_by { |member, _new_rank| member.id }.each do |member, new_rank|
        member.update_columns(rank: new_rank)
      end
    end
  end
end
