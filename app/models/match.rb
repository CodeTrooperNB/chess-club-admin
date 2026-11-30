# One result and the ranks before and after it. The saved row is the audit trail and cannot be changed or deleted.
# A nil winner is a draw. record! is the only way to create a match.
class Match < ApplicationRecord
  belongs_to :club
  belongs_to :first_member, class_name: "Member", inverse_of: :matches_as_first_member
  belongs_to :second_member, class_name: "Member", inverse_of: :matches_as_second_member
  belongs_to :winner, class_name: "Member", optional: true, inverse_of: :won_matches

  attr_readonly :club_id, :first_member_id, :second_member_id, :winner_id,
    :first_member_rank_before, :first_member_rank_after,
    :second_member_rank_before, :second_member_rank_after

  validate :players_can_play

  after_create_commit :refresh_open_leaderboard

  # Saves a result for two members of this club and applies the ladder rules under the club lock.
  # Both players' games played go up, including a draw or a favourite win.
  # Raises ActiveRecord::RecordInvalid, and writes nothing, when the players or the winner are not allowed.
  def self.record!(club:, first_member:, second_member:, winner: nil)
    club.with_lock do
      first_member.reload
      second_member.reload
      winner&.reload

      match = new(club:, first_member:, second_member:, winner:)
      match.validate!

      before_ranks = {
        first_member.id => first_member.rank,
        second_member.id => second_member.rank
      }
      order = club.ladder.pluck(:id)
      new_order = Ranking::Board.new(order).apply(
        first_id: first_member.id,
        second_id: second_member.id,
        winner_id: winner&.id
      )
      ranked = club.ladder.index_by(&:id)

      club.write_ranks!(new_order.each_with_index.map { |id, index| [ ranked.fetch(id), index + 1 ] })

      match.assign_attributes(
        first_member_rank_before: before_ranks[first_member.id],
        second_member_rank_before: before_ranks[second_member.id],
        first_member_rank_after: new_order.index(first_member.id) + 1,
        second_member_rank_after: new_order.index(second_member.id) + 1
      )

      [ first_member, second_member ].each do |member|
        member.update_columns(games_played: member.games_played + 1)
      end

      match.save!
      club.touch
      first_member.reload
      second_member.reload
      winner&.reload
      match
    end
  end

  def readonly?
    persisted?
  end

  private
    # An open leaderboard shows this result and the last three.
    # If that refresh fails, the result still stands and the next visit shows it.
    def refresh_open_leaderboard
      club.reload
      broadcast_replace_to(
        club,
        target: "club-leaderboard",
        partial: "leaderboard/board",
        locals: { club: club }
      )
    rescue StandardError => error
      Rails.logger.error("Leaderboard refresh failed: #{error.class}: #{error.message}")
    end

    def players_can_play
      return if first_member.nil? || second_member.nil? || club.nil?

      errors.add(:base, "A member cannot play themselves") if first_member_id == second_member_id

      if first_member.club_id != club_id || second_member.club_id != club_id
        errors.add(:base, "Members must belong to the same club")
      end

      if first_member.removed_at.present? || second_member.removed_at.present?
        errors.add(:base, "A removed member cannot play")
      end

      if first_member.rank.nil? || second_member.rank.nil?
        errors.add(:base, "Both members must be on the ladder")
      end

      if winner_id.present? && [ first_member_id, second_member_id ].exclude?(winner_id)
        errors.add(:base, "The winner must be one of the two players")
      end
    end
end
