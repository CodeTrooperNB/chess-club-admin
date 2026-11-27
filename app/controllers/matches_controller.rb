# Recording a result. Only a secretary may open this action.
class MatchesController < ApplicationController
  before_action :require_can_record_matches

  def create
    head :no_content
  end
end
