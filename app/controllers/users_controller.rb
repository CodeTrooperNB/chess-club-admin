# Listing, adding, editing, and removing staff accounts. Only an admin may open these actions.
# The signed-in admin can edit their own account and cannot remove it.
# A password is chosen when the account is added, and again only when someone sets a new one.
class UsersController < ApplicationController
  before_action :require_can_manage_users
  before_action :set_user, only: %i[ edit update destroy ]
  before_action :reject_own_removal, only: :destroy

  def index
    @users = current_club.users.order(:email_address)
  end

  def new
    @user = current_club.users.build
  end

  def create
    @user = current_club.users.build
    assign_account(@user)

    if @user.errors.empty? && @user.save
      redirect_to users_path, notice: "#{@user.email_address} can sign in."
    else
      render :new, status: :unprocessable_content
    end
  rescue ActiveRecord::RecordNotUnique
    @user.errors.add(:email_address, "has already been taken")
    render :new, status: :unprocessable_content
  end

  def edit
  end

  def update
    editing_self = @user == Current.user
    @user.update_account!(**account_attributes, keep_session: (Current.session if editing_self))
    redirect_to (editing_self && !@user.can_manage_users? ? root_path : users_path), notice: update_notice
  rescue ActiveRecord::RecordInvalid
    render :edit, status: :unprocessable_content
  rescue ActiveRecord::RecordNotUnique
    @user.errors.add(:email_address, "has already been taken")
    render :edit, status: :unprocessable_content
  end

  def destroy
    email = @user.email_address
    @user.remove!
    redirect_to users_path, notice: "#{email} can no longer sign in."
  rescue ActiveRecord::RecordInvalid
    redirect_to users_path, alert: @user.errors.full_messages.to_sentence.presence || "This account could not be removed."
  end

  private
    def set_user
      @user = current_club.users.find(params[:id])
    end

    def reject_own_removal
      return unless @user == Current.user

      redirect_to users_path, alert: "You can't remove your own account."
    end

    def assign_account(user)
      user.email_address = account_email
      assign_role(user)
      assign_password(user)
    end

    def assign_role(user)
      role = params.dig(:user, :role).to_s
      if role.blank?
        user.role = nil
      elsif User.roles.key?(role)
        user.role = role
      else
        user.errors.add(:role, "is not a role this club uses")
      end
    end

    def assign_password(user)
      password = params.dig(:user, :password)
      confirmation = params.dig(:user, :password_confirmation)
      return if password.blank? && confirmation.blank?

      user.password = password if password.present?
      user.password_confirmation = confirmation
    end

    def account_attributes
      {
        email_address: account_email,
        role: params.dig(:user, :role),
        password: params.dig(:user, :password).presence,
        password_confirmation: params.dig(:user, :password_confirmation)
      }
    end

    def account_email
      params.dig(:user, :email_address).to_s
    end

    def update_notice
      if account_attributes[:password].present? && @user == Current.user
        "Your password was updated. Other sign-ins for this account were closed."
      elsif account_attributes[:password].present?
        "#{@user.email_address} was updated. They need the new password to sign in."
      else
        "#{@user.email_address} was updated."
      end
    end
end
