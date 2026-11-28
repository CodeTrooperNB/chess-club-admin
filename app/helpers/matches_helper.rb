module MatchesHelper
  def match_result_sentence(match)
    first = member_name(match.first_member)
    second = member_name(match.second_member)

    if match.winner_id.nil?
      "#{first} and #{second} drew."
    elsif match.winner_id == match.first_member_id
      "#{first} beat #{second}."
    else
      "#{second} beat #{first}."
    end
  end

  def rank_movement(before_rank, after_rank)
    if before_rank == after_rank
      "Stayed at #{before_rank.ordinalize}"
    else
      "Moved from #{before_rank.ordinalize} to #{after_rank.ordinalize}"
    end
  end

  def member_name(member)
    "#{member.name} #{member.surname}"
  end
end
