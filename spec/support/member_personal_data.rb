require "base64"

# One data key per fixture email, shared by members.yml and member_data_keys.yml.
class MemberPersonalData
  BIRTHDAY = "1990-01-01"

  Record = Struct.new(
    :email_ciphertext,
    :birthday_ciphertext,
    :email_bindex,
    :wrapped_key,
    keyword_init: true
  )

  def self.for(email)
    @records ||= {}
    @records[email] ||= build(email)
  end

  def self.build(email)
    data_key = Member::Cipher.generate_data_key
    Record.new(
      email_ciphertext: Member::Cipher.encrypt(data_key, email),
      birthday_ciphertext: Member::Cipher.encrypt(data_key, BIRTHDAY),
      email_bindex: Member::Cipher.blind_index(email),
      wrapped_key: Member::Cipher.wrap(data_key)
    )
  end
  private_class_method :build
end
