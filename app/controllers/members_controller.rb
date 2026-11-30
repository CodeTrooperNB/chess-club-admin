# Listing, adding, editing, and removing club members. Only a secretary may open these actions.
# The list shows rank, name, and surname. Email and birthday are read on the edit form.
# Edit, update, and delete load active members. A lock wait asks the secretary to submit again.
class MembersController < ApplicationController
  before_action :require_can_manage_members
  before_action :set_member, only: %i[ edit update destroy ]

  def index
    @members = Current.user.club.ladder
  end

  def new
    @member = Current.user.club.members.build
  end

  def create
    @member = Current.user.club.members.build(member_params)

    if @member.save
      redirect_to members_path, notice: "#{@member.full_name} joined the ladder at rank #{@member.rank}."
    else
      render :new, status: :unprocessable_content
    end
  rescue ActiveRecord::RecordNotUnique
    @member.errors.add(:email, "has already been taken")
    render :new, status: :unprocessable_content
  rescue ActiveRecord::LockWaitTimeout
    @member.errors.add(:base, ladder_busy_alert)
    render :new, status: :unprocessable_content
  rescue Club::BoardRefreshFailed
    redirect_to members_path, alert: board_refresh_alert
  end

  def edit
  end

  def update
    if @member.update(member_params)
      redirect_to members_path, notice: "#{@member.full_name} was updated."
    elsif removed_member_edit?
      redirect_to members_path, alert: removed_member_alert
    else
      render :edit, status: :unprocessable_content
    end
  rescue ActiveRecord::RecordNotUnique
    @member.errors.add(:email, "has already been taken")
    if removed_member_edit?
      redirect_to members_path, alert: removed_member_alert
    else
      render :edit, status: :unprocessable_content
    end
  rescue ActiveRecord::LockWaitTimeout
    redirect_to members_path, alert: ladder_busy_alert
  rescue Club::BoardRefreshFailed
    redirect_to members_path, alert: board_refresh_alert
  end

  def destroy
    @member.remove!
    redirect_to members_path, notice: "#{@member.full_name} was removed from the ladder."
  rescue ActiveRecord::RecordInvalid => error
    alert = error.record.errors.full_messages.to_sentence.presence || "This member could not be removed."
    redirect_to members_path, alert: alert
  rescue ActiveRecord::LockWaitTimeout
    redirect_to members_path, alert: ladder_busy_alert
  rescue Club::BoardRefreshFailed
    redirect_to members_path, alert: board_refresh_alert
  end

  private
    def set_member
      @member = Current.user.club.members.active.find(params[:id])
    end

    def removed_member_edit?
      @member.errors[:base].include?("A removed member cannot be edited") ||
        @member.removed_at.present? ||
        !MemberDataKey.exists?(member_id: @member.id)
    end

    def removed_member_alert
      @member.errors.full_messages.to_sentence.presence || "A removed member cannot be edited."
    end

    def ladder_busy_alert
      "The ladder was busy, so nothing was saved. Submit again."
    end

    def board_refresh_alert
      "The change is saved, but the open board did not update. Reload it."
    end

    # No member key is an empty member. require would raise ParameterMissing instead.
    def member_params
      permitted = params.fetch(:member, ActionController::Parameters.new).permit(:name, :surname, :email, :birthday)
      return permitted if permitted.present?

      ActionController::Parameters.new(
        name: nil,
        surname: nil,
        email: nil,
        birthday: nil
      ).permit(:name, :surname, :email, :birthday)
    end
end
