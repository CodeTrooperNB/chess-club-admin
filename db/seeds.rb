# One club. The admin password is read from ADMIN_PASSWORD and is not stored here.
# Create that account from the console instead, when the variable is unset:
#   User.create!(club: Club.first!, email_address: "admin@bracknell.example", password: "...", role: :admin)
club = Club.find_or_create_by!(name: "Bracknell")

admin_email = ENV.fetch("ADMIN_EMAIL", "admin@example.com").strip.downcase
admin = User.find_by(email_address: admin_email)

if admin
  admin.update!(club: club, role: :admin)
elsif ENV["ADMIN_PASSWORD"].present?
  User.create!(
    club: club,
    email_address: admin_email,
    password: ENV["ADMIN_PASSWORD"],
    role: :admin
  )
else
  warn "No admin user for #{admin_email}. Set ADMIN_PASSWORD and run db:seed, or create the user in the console."
end
