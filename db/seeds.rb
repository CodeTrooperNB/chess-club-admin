# Local clubs for signing in on this machine.
# A player already listed, including someone who has left, stays as they are.
# No results are recorded, so a new ladder is the order people joined.
# A password is never written here. A missing password skips that account.

netstock_players = [
  { name: "Ada", surname: "Fern", email: "ada.fern@netstockcc.example", birthday: "1978-04-12" },
  { name: "Ben", surname: "Croft", email: "ben.croft@netstockcc.example", birthday: "1982-11-03" },
  { name: "Cara", surname: "Singh", email: "cara.singh@netstockcc.example", birthday: "1990-01-19" },
  { name: "Dan", surname: "Okonkwo", email: "dan.okonkwo@netstockcc.example", birthday: "1986-07-30" },
  { name: "Eve", surname: "Lang", email: "eve.lang@netstockcc.example", birthday: "1975-09-08" },
  { name: "Farid", surname: "Costa", email: "farid.costa@netstockcc.example", birthday: "1994-02-21" }
]

reading_players = [
  { name: "Gina", surname: "Walsh", email: "gina.walsh@reading.example", birthday: "1988-05-16" },
  { name: "Hugo", surname: "Perez", email: "hugo.perez@reading.example", birthday: "1991-12-02" }
]

staff_accounts = [
  { label: "viewer", email_key: "VIEWER_EMAIL", email: "viewer@netstockcc.example", password_key: "VIEWER_PASSWORD", role: :viewer },
  { label: "secretary", email_key: "SECRETARY_EMAIL", email: "secretary@netstockcc.example", password_key: "SECRETARY_PASSWORD", role: :secretary },
  { label: "admin", email_key: "ADMIN_EMAIL", email: "admin@netstockcc.example", password_key: "ADMIN_PASSWORD", role: :admin }
]

[
  [ "Netstock Chess Club", netstock_players ],
  [ "Reading", reading_players ]
].each do |club_name, players|
  club = Club.find_or_create_by!(name: club_name)

  players.each do |player|
    next if club.members.exists?(name: player[:name], surname: player[:surname])

    club.members.create!(
      name: player[:name],
      surname: player[:surname],
      email: player[:email],
      birthday: player[:birthday]
    )
  end
end

netstock = Club.find_by!(name: "Netstock Chess Club")

staff_accounts.each do |account|
  email = ENV.fetch(account[:email_key], account[:email]).strip.downcase
  user = User.find_by(email_address: email)

  if user
    user.update!(club: netstock, role: account[:role])
    next
  end

  password = ENV[account[:password_key]]
  if password.present?
    User.create!(club: netstock, email_address: email, password: password, role: account[:role])
  else
    warn "No #{account[:label]} for #{email}. Set #{account[:password_key]} and run db:seed, or create the user in the console."
  end
end
