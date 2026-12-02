require "csv"

# One ladder, and the row every rank change locks.
# A nightly check reports a broken ladder and does not move anyone.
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

  # The ladder is not one sequence, or it no longer matches the saved results.
  class BrokenLadder < StandardError; end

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

  # Reads one moment of the ladder, so a result being saved is not reported as half finished.
  # It does not lock the club, and it does not move anyone. Email and birthday are not read.
  def audit_ladder!
    transaction do
      audit_ranks!
      audit_games_played!
      audit_saved_results! if matches.exists?
    end
  end

  # The ladder as a file: rank, name, surname, and games played. Email and birthday stay off it.
  # A name a spreadsheet would treat as a formula is written as ordinary text.
  def ladder_csv
    CSV.generate do |csv|
      csv << [ "Rank", "Name", "Surname", "Games played" ]
      ladder.pluck(:rank, :name, :surname, :games_played).each do |rank, name, surname, games_played|
        csv << [ rank, as_file_text(name), as_file_text(surname), games_played ]
      end
    end
  end

  private
    def as_file_text(value)
      text = value.to_s
      return text unless text.match?(/\A[[:space:]]*[=+\-@]/)

      "'#{text}"
    end

    def replace_open_board(target, partial, version)
      broadcast_replace_to(self, target: target, partial: partial, locals: { club: self, version: version })
    end

    def audit_ranks!
      ranks = members.active.order(:rank).pluck(:rank)
      expected = (1..ranks.length).to_a
      return if ranks == expected

      shown = ranks.map { |rank| rank.nil? ? "none" : rank }.join(", ")
      through = expected.empty? ? "0" : expected.last.to_s
      raise BrokenLadder, "#{name} is not ranks 1 through #{through}. The ladder shows #{shown}."
    end

    def audit_games_played!
      counts = Hash.new(0)
      matches.pluck(:first_member_id, :second_member_id).each do |first_id, second_id|
        counts[first_id] += 1
        counts[second_id] += 1
      end

      members.pluck(:name, :surname, :games_played, :id).each do |player_name, surname, games_played, id|
        next if games_played == counts[id]

        raise BrokenLadder, "#{player_name} #{surname} at #{name} has #{games_played} games played and #{counts[id]} saved results."
      end
    end

    # A join, a result, and a player leaving can share one moment.
    # The check accepts an order that matches the saved results. Results from the same moment stay in the order they were saved.
    def audit_saved_results!
      failure = nil

      shared_moment_orders.each do |kind_order|
        begin
          return if replayed_ladder_matches?(kind_order)
        rescue BrokenLadder => error
          failure ||= error
          next
        end

        failure ||= BrokenLadder.new("#{name} ladder does not match the saved results")
      end

      raise failure
    end

    def shared_moment_orders
      [
        { join: 0, match: 1, leave: 2 },
        { match: 0, join: 1, leave: 2 },
        { match: 0, leave: 1, join: 2 },
        { join: 0, leave: 1, match: 2 },
        { leave: 0, match: 1, join: 2 },
        { leave: 0, join: 1, match: 2 }
      ]
    end

    def replayed_ladder_matches?(kind_order)
      board = []

      ladder_events(kind_order).each do |kind, _at, _id, payload|
        case kind
        when :join
          board << payload
        when :leave
          unless board.delete(payload)
            raise BrokenLadder, "#{name} has a player leaving who is not on the ladder"
          end
        when :match
          board = board_after_result!(board, payload)
        end
      end

      members.active.order(:rank).pluck(:id) == board
    end

    def ladder_events(kind_order)
      events = members.order(:created_at, :id).pluck(:id, :created_at).map { |id, at|
        [ :join, at, id, id ]
      }
      members.where.not(removed_at: nil).order(:removed_at, :id).pluck(:id, :removed_at).each do |id, at|
        events << [ :leave, at, id, id ]
      end
      matches.order(:created_at, :id).each do |match|
        events << [ :match, match.created_at, match.id, match ]
      end

      events.sort_by { |kind, at, id, _payload| [ at, kind_order.fetch(kind), id ] }
    end

    def board_after_result!(board, match)
      before = positions(board)
      unless before[match.first_member_id] == match.first_member_rank_before &&
          before[match.second_member_id] == match.second_member_rank_before
        raise BrokenLadder, "#{name} has a result that does not start from the ladder"
      end

      board = Ranking::Board.new(board).apply(
        first_id: match.first_member_id,
        second_id: match.second_member_id,
        winner_id: match.winner_id
      )
      after = positions(board)
      unless after[match.first_member_id] == match.first_member_rank_after &&
          after[match.second_member_id] == match.second_member_rank_after
        raise BrokenLadder, "#{name} has a result that does not match the ladder rules"
      end

      board
    rescue ArgumentError
      raise BrokenLadder, "#{name} has a result that does not match the ladder rules"
    end

    def positions(board)
      board.each_with_index.to_h { |id, index| [ id, index + 1 ] }
    end
end
