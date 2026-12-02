module MatchesHelper
  def match_result_sentence(match)
    first = match.first_member.full_name
    second = match.second_member.full_name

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

  # The place held when the game started, or the place now with a pill
  # for how far the player moved. A smaller rank is a climb.
  def recent_player(member, rank, before_rank: nil)
    climbed = before_rank.nil? ? 0 : places_climbed(before_rank, rank)
    place = climbed.zero? ? "(#{rank})" : safe_join([ "(", rank.to_s, " ", rank_pill(climbed), ")" ])

    tag.span(class: "recent-player") do
      safe_join([ member.full_name, " ", tag.span(place, class: "recent-standing") ])
    end
  end

  def recent_score(match)
    if match.winner_id.nil?
      safe_join([
        recent_player(match.first_member, match.first_member_rank_after, before_rank: match.first_member_rank_before),
        " and ",
        recent_player(match.second_member, match.second_member_rank_after, before_rank: match.second_member_rank_before),
        " drew"
      ])
    elsif match.winner_id == match.first_member_id
      recent_win(match.first_member, match.first_member_rank_before, match.first_member_rank_after,
        match.second_member, match.second_member_rank_before, match.second_member_rank_after)
    else
      recent_win(match.second_member, match.second_member_rank_before, match.second_member_rank_after,
        match.first_member, match.first_member_rank_before, match.first_member_rank_after)
    end
  end

  # The day the result was saved, in Pretoria (SAST, UTC+2).
  def recent_result_time(match)
    match.created_at.in_time_zone("Pretoria")
  end

  def recent_result_day(match)
    time = recent_result_time(match)
    "#{time.day} #{time.strftime("%b")}"
  end

  private

  def places_climbed(before_rank, after_rank)
    before_rank - after_rank
  end

  def recent_win(winner, winner_before, winner_after, loser, loser_before, loser_after)
    safe_join([
      recent_player(winner, winner_after, before_rank: winner_before),
      " beats ",
      recent_player(loser, loser_after, before_rank: loser_before)
    ])
  end

  def rank_pill(climbed)
    if climbed.positive?
      tag.span("▲#{climbed}", class: "move-pill move-up", aria: { label: places_label("up", climbed) })
    else
      dropped = climbed.abs
      tag.span("▼#{dropped}", class: "move-pill move-down", aria: { label: places_label("down", dropped) })
    end
  end

  def places_label(direction, count)
    "#{direction} #{count} #{'place'.pluralize(count)}"
  end
end
