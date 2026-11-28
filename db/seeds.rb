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

secretary_email = ENV.fetch("SECRETARY_EMAIL", "secretary@example.com").strip.downcase
secretary = User.find_by(email_address: secretary_email)

if secretary
  secretary.update!(club: club, role: :secretary)
elsif ENV["SECRETARY_PASSWORD"].present?
  User.create!(
    club: club,
    email_address: secretary_email,
    password: ENV["SECRETARY_PASSWORD"],
    role: :secretary
  )
else
  warn "No secretary user for #{secretary_email}. Set SECRETARY_PASSWORD and run db:seed, or create the user in the console."
end

viewer_email = ENV.fetch("VIEWER_EMAIL", "viewer@example.com").strip.downcase
viewer = User.find_by(email_address: viewer_email)

if viewer
  viewer.update!(club: club, role: :viewer)
elsif ENV["VIEWER_PASSWORD"].present?
  User.create!(
    club: club,
    email_address: viewer_email,
    password: ENV["VIEWER_PASSWORD"],
    role: :viewer
  )
else
  warn "No viewer user for #{viewer_email}. Set VIEWER_PASSWORD and run db:seed, or create the user in the console."
end
