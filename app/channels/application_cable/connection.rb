module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_user, :session_id

    def connect
      set_current_user || reject_unauthorized_connection
    end

    private
      def set_current_user
        if found = Session.find_by(id: cookies.signed[:session_id])
          self.current_user = found.user
          self.session_id = found.id
        end
      end
  end
end
