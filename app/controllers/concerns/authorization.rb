# Refuses a signed-in staff member whose role cannot do the action.
# A visitor does not reach these checks. Authentication sends them to sign in first.
module Authorization
  extend ActiveSupport::Concern

  private
    def require_can_manage_members
      head :forbidden unless Current.user&.can_manage_members?
    end

    def require_can_record_matches
      head :forbidden unless Current.user&.can_record_matches?
    end

    def require_can_manage_users
      head :forbidden unless Current.user&.can_manage_users?
    end
end
