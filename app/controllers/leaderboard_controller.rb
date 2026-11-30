# The club ladder and the last three results, for anyone signed in.
# It shows names and ranks. It does not show email or birthday.
# A secretary can download that ladder. The file adds games played, and still leaves out email and birthday.
class LeaderboardController < ApplicationController
  before_action :require_can_manage_members, only: :export

  def show
    @club = Current.user.club
  end

  def export
    club = Current.user.club
    send_data club.ladder_csv, filename: "ladder.csv", type: "text/csv", disposition: "attachment"
  end
end
