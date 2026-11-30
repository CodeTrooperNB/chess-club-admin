# One ladder, and the row every rank change locks.
class Club < ApplicationRecord
  # InnoDB checks the unique index immediately, so a shift parks rows above any real rank first.
  RANK_OFFSET = 100_000
  REFRESH_ATTEMPTS = 3

  # The saved change stands. The secretary is told the open board did not update.
  class BoardRefreshFailed < StandardError
    attr_reader :record

    def initialize(record)
      @record = record
      super("Open board did not update")
    end
  end

  has_many :members, dependent: :restrict_with_error
  has_many :matches, dependent: :restrict_with_error
  has_many :users, dependent: :restrict_with_error

  validates :name, presence: true

  def ladder
    members.active.order(:rank)
  end

  # The last three results, newest first. Older results stay saved and are not listed.
  def recent_results
    matches.includes(:first_member, :second_member).order(created_at: :desc, id: :desc).limit(3)
  end

  # An open board shows the current ladder and the last three results.
  # The results list itself stays put, so it remains open.
  # The version is the club row's time, so a late older refresh can be ignored.
  # A failed refresh is tried again. The saved change still stands.
  def refresh_open_boards!(record = nil)
    attempts = 0

    begin
      attempts += 1
      reload
      version = board_version
      replace_open_board("club-ladder", "leaderboard/ladder", version)
      replace_open_board("recent-results-body", "leaderboard/recent_results", version)
    rescue StandardError => error
      Rails.logger.error("Leaderboard refresh failed: #{error.class}: #{error.message}")
      retry if attempts < REFRESH_ATTEMPTS

      raise BoardRefreshFailed.new(record)
    end
  end

  def board_version
    updated_at.utc.strftime("%Y%m%d%H%M%S%6N")
  end

  # Assigns [member, new_rank] pairs inside the caller's transaction.
  # Changed rows move to rank + RANK_OFFSET, then to the final rank, so two rows never share a rank mid-shift.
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

  private
    def replace_open_board(target, partial, version)
      broadcast_replace_to(self, target: target, partial: partial, locals: { club: self, version: version })
    end
end
