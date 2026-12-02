# A staff account for one club. Players are members and do not sign in.
# A secretary records matches and manages members. An admin manages staff accounts. A viewer does neither.
# The club keeps at least one admin, including when two admins change staff at the same moment.
class User < ApplicationRecord
  belongs_to :club

  has_secure_password
  has_many :sessions, dependent: :destroy

  enum :role, { viewer: 0, secretary: 1, admin: 2 }, default: :viewer

  normalizes :email_address, with: ->(email) { email.strip.downcase }

  validates :email_address, presence: true, uniqueness: true
  validates :role, presence: true
  validate :club_keeps_an_admin, on: :update

  before_destroy :club_keeps_an_admin_on_destroy

  def can_record_matches?
    secretary?
  end

  def can_manage_members?
    secretary?
  end

  def can_manage_users?
    admin?
  end

  # Changes this person's email, role, or password. A new password signs them out.
  # The sign-in used to make the change can stay open. Demoting the last admin is refused.
  def update_account!(email_address:, role:, password: nil, password_confirmation: nil, keep_session: nil)
    if admin? && role.to_s != "admin"
      club.with_lock { save_account!(email_address:, role:, password:, password_confirmation:, keep_session:) }
    else
      save_account!(email_address:, role:, password:, password_confirmation:, keep_session:)
    end
  end

  # Removes this staff account so they cannot sign in. Removing the last admin is refused.
  def remove!
    if admin?
      club.with_lock { destroy! }
    else
      destroy!
    end
  rescue ActiveRecord::RecordNotDestroyed
    raise ActiveRecord::RecordInvalid, self
  end

  private
    def save_account!(email_address:, role:, password: nil, password_confirmation: nil, keep_session: nil)
      self.email_address = email_address.to_s

      if role.blank?
        errors.add(:role, :blank)
        raise ActiveRecord::RecordInvalid, self
      elsif !self.class.roles.key?(role.to_s)
        errors.add(:role, "is not a role this club uses")
        raise ActiveRecord::RecordInvalid, self
      end

      self.role = role

      if password.present?
        self.password = password
      end
      if password.present? || password_confirmation.present?
        self.password_confirmation = password_confirmation
      end

      save!
      return unless password.present?

      ended = sessions
      ended = ended.where.not(id: keep_session.id) if keep_session
      ended.destroy_all
    end

    def club_keeps_an_admin
      return unless will_save_change_to_role?
      return if admin?
      return unless was_admin?
      return if other_admin_exists?

      errors.add(:base, "The club needs an admin.")
    end

    def club_keeps_an_admin_on_destroy
      return unless admin?
      return if other_admin_exists?

      errors.add(:base, "The club needs an admin.")
      throw :abort
    end

    def was_admin?
      previous = attribute_in_database("role")
      previous == "admin" || previous == self.class.roles["admin"]
    end

    def other_admin_exists?
      club.users.where(role: :admin).where.not(id: id).exists?
    end
end
