# A result email that cannot be sent is tried again, then kept as a failed send.
# A player whose email can no longer be read is not tried again. The result stays saved.
class ResultMailJob < ActionMailer::MailDeliveryJob
  retry_on Net::SMTPError, Net::OpenTimeout, Net::ReadTimeout, Timeout::Error, SocketError,
    Errno::ECONNRESET, Errno::ECONNREFUSED,
    attempts: 5, wait: :polynomially_longer

  discard_on Member::ShreddedAttribute
end
