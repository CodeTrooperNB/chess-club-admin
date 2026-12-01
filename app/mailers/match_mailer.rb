# Tells one player how their rank moved after a saved result.
# The address is read when the message is sent. A player whose email can no longer be read is skipped.
class MatchMailer < ApplicationMailer
  self.delivery_job = ResultMailJob
  helper MatchesHelper

  def rank_change(match_id, member_id)
    @match = Match.find(match_id)
    @member = Member.find(member_id)
    return if @member.data_key.nil?

    @before_rank, @after_rank = ranks_for(@member)
    return if @before_rank.nil?

    @opponent = opponent
    mail to: @member.email, subject: "Your rank at #{@match.club.name}"
  rescue Member::ShreddedAttribute
    # The key was removed before the address could be read, so this player is skipped.
  end

  private
    def ranks_for(member)
      if member.id == @match.first_member_id
        [ @match.first_member_rank_before, @match.first_member_rank_after ]
      elsif member.id == @match.second_member_id
        [ @match.second_member_rank_before, @match.second_member_rank_after ]
      end
    end

    def opponent
      if @member.id == @match.first_member_id
        @match.second_member
      else
        @match.first_member
      end
    end
end
