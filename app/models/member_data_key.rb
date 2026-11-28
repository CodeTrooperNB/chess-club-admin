# The wrapped data key for one member. The application key unwraps it.
class MemberDataKey < ApplicationRecord
  belongs_to :member, inverse_of: :data_key
end
