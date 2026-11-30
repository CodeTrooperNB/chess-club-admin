# The club ladder and the last three results, for anyone signed in.
# It shows names and ranks. It does not show email or birthday.
class LeaderboardController < ApplicationController
  def show
    @club = Current.user.club
  end
end
