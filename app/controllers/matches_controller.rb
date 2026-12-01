# A secretary records a result between two players on this club's ladder.
# The next page shows each player's rank before and after.
# Refreshing that page does not record the result again.
# If the players cannot be emailed, that page says the result is saved.
# A viewer or an admin is turned away before anything is saved.
class MatchesController < ApplicationController
  before_action :require_can_record_matches
  before_action :set_members, only: %i[ new create ]

  def new
    @match = Match.new
    @result = nil
  end

  def create
    @result = match_params[:result]
    first_member = player(match_params[:first_member_id])
    second_member = player(match_params[:second_member_id])
    @match = Match.new(club: Current.user.club, first_member:, second_member:)

    messages = []
    messages << "Choose two members who are on the ladder" if first_member.nil? || second_member.nil?
    messages << "Choose who won, or record a draw" unless known_result?
    if messages.any?
      reject_form(*messages)
    else
      recorded = Match.record!(
        club: Current.user.club,
        first_member:,
        second_member:,
        winner: chosen_winner(first_member, second_member)
      )
      redirect_to match_path(recorded), status: :see_other
    end
  rescue ActiveRecord::RecordInvalid => error
    @match = error.record
    render :new, status: :unprocessable_content
  rescue ActiveRecord::LockWaitTimeout
    @match.errors.add(:base, "The ladder was busy, so nothing was saved. Submit again.")
    render :new, status: :unprocessable_content
  rescue Club::BoardRefreshFailed => error
    redirect_to match_path(error.record), status: :see_other,
      alert: "The result is saved, but the open board did not update. Reload it."
  rescue Match::ResultMailFailed => error
    redirect_to match_path(error.record), status: :see_other,
      alert: "The result is saved, but the players were not emailed."
  end

  def show
    @match = Current.user.club.matches.find(params[:id])
  end

  private
    def set_members
      @members = Current.user.club.ladder
    end

    def player(id)
      return if id.blank?

      Current.user.club.members.find_by(id: id)
    end

    def known_result?
      %w[first second draw].include?(@result)
    end

    def chosen_winner(first_member, second_member)
      case @result
      when "first" then first_member
      when "second" then second_member
      end
    end

    def reject_form(*messages)
      messages.each { |message| @match.errors.add(:base, message) }
      render :new, status: :unprocessable_content
    end

    def match_params
      params.fetch(:match, ActionController::Parameters.new).permit(
        :first_member_id, :second_member_id, :result
      )
    end
end
