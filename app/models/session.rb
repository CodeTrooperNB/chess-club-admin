# One signed-in browser. The cookie stores this row's id.
class Session < ApplicationRecord
  belongs_to :user
end
