# Staff accounts. Only an admin may open these actions.
class UsersController < ApplicationController
  before_action :require_can_manage_users

  def index
    head :no_content
  end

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
