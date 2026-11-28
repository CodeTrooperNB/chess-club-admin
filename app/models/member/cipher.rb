require "base64"
require "openssl"
require "securerandom"

# Wraps each member's data key with the application key and encrypts that member's email and birthday.
# The application key never encrypts those fields directly.
class Member::Cipher
  class MissingKey < StandardError; end

  VERSION = 0x01
  NONCE_BYTES = 12
  TAG_BYTES = 16
  KEY_BYTES = 32
  HEADER_BYTES = 1 + NONCE_BYTES + TAG_BYTES

  def self.generate_data_key
    SecureRandom.bytes(KEY_BYTES)
  end

  def self.normalize_email(email)
    email.to_s.strip.downcase
  end

  def self.wrap(data_key)
    seal(application_key, data_key)
  end

  def self.unwrap(wrapped_key)
    open_sealed(application_key, wrapped_key)
  end

  def self.encrypt(data_key, plaintext)
    seal(data_key, plaintext.to_s)
  end

  def self.decrypt(data_key, blob)
    open_sealed(data_key, blob).force_encoding(Encoding::UTF_8)
  end

  def self.blind_index(email)
    OpenSSL::HMAC.digest("SHA256", application_key, "email\0#{normalize_email(email)}".b)
  end

  # The 32 byte application key. Raises when the credential is missing or not 32 bytes.
  def self.application_key
    encoded = Rails.application.credentials.dig(:member_encryption, :primary_key)
    if !encoded.is_a?(String) || encoded.empty?
      raise MissingKey, "member_encryption.primary_key is missing from Rails credentials"
    end

    key = Base64.strict_decode64(encoded)
    unless key.bytesize == KEY_BYTES
      raise MissingKey, "member_encryption.primary_key must decode to 32 bytes"
    end

    key
  rescue ArgumentError
    raise MissingKey, "member_encryption.primary_key must be Base64"
  end

  # Version byte, 12 byte nonce, 16 byte tag, then ciphertext. No additional authenticated data.
  def self.seal(key, plaintext)
    raise ArgumentError, "key must be 32 bytes" unless key.is_a?(String) && key.bytesize == KEY_BYTES

    cipher = OpenSSL::Cipher.new("aes-256-gcm")
    cipher.encrypt
    cipher.key = key
    nonce = SecureRandom.bytes(NONCE_BYTES)
    cipher.iv_len = NONCE_BYTES
    cipher.iv = nonce
    encrypted = cipher.update(plaintext) + cipher.final
    tag = cipher.auth_tag(TAG_BYTES)
    ([ VERSION ].pack("C") + nonce + tag + encrypted).b
  end
  private_class_method :seal

  def self.open_sealed(key, blob)
    raise ArgumentError, "key must be 32 bytes" unless key.is_a?(String) && key.bytesize == KEY_BYTES

    bytes = blob.to_s.b
    unless bytes.bytesize >= HEADER_BYTES && bytes.getbyte(0) == VERSION
      raise ArgumentError, "ciphertext is not a version 1 envelope"
    end

    nonce = bytes.byteslice(1, NONCE_BYTES)
    tag = bytes.byteslice(1 + NONCE_BYTES, TAG_BYTES)
    encrypted = bytes.byteslice(HEADER_BYTES..)
    cipher = OpenSSL::Cipher.new("aes-256-gcm")
    cipher.decrypt
    cipher.key = key
    cipher.iv_len = NONCE_BYTES
    cipher.iv = nonce
    cipher.auth_tag = tag
    cipher.update(encrypted) + cipher.final
  end
  private_class_method :open_sealed
end
