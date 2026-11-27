# Member create, update, and delete. Only a secretary may open these actions.
class MembersController < ApplicationController
  before_action :require_can_manage_members

  def create
    head :no_content
  end

  def update
    head :no_content
  end

  def destroy
    head :no_content
  end
end
