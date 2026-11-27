# A staff account for one club. Players are members and do not sign in.
# A secretary records matches and manages members. An admin manages staff. A viewer does neither.
class User < ApplicationRecord
  belongs_to :club

  has_secure_password
  has_many :sessions, dependent: :destroy

  enum :role, { viewer: 0, secretary: 1, admin: 2 }, default: :viewer

  normalizes :email_address, with: ->(e) { e.strip.downcase }

  validates :email_address, presence: true, uniqueness: true

  def can_record_matches?
    secretary?
  end

  def can_manage_members?
    secretary?
  end

  def can_manage_users?
    admin?
  end
end
