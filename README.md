# Chess club admin

A secretary signs in, adds players at the bottom of one club ladder, and records a match. A viewer opens the ladder and the last three results, and cannot change them. An admin can read the ladder, and cannot add a player or record a result. An admin can add, edit, and remove the other staff accounts in their club. A new account needs a password, which the admin chooses. A later password change uses Forgot password on the sign-in page, or the admin sets a new password when that person asks. The admin can edit their own account and cannot remove it.

Players do not sign in. Each staff account belongs to one club. There is no club switcher.

The ladder rules, and the decisions already taken, are in [docs/adr/](docs/adr/) and [docs/plan.md](docs/plan.md).

## What you need

- Ruby 4.0.10, the version in `.ruby-version`
- MySQL 8.0, running locally. Do not move this app to MySQL 8.4.
- Bundler

The app uses Hotwire (Turbo, Stimulus, and Importmap), Tailwind, Solid Cache, Solid Queue, and Solid Cable. Redis is not used.

## Credentials

`config/master.key` decrypts `config/credentials.yml.enc`. The key is not in git. Copy it from someone who already has it, and put it at `config/master.key`.

Email and birthday cannot be saved without the application key inside those credentials. Seeding players fails if that key file is missing.

## Setup

Local MySQL is `127.0.0.1`, user `root`, with no password. The databases are `chess_club_admin_development` and `chess_club_admin_test`. Production uses `chess_club_admin_production`, plus cache, queue, and cable databases.

```sh
bundle install
cp .env.example .env
```

Set `VIEWER_PASSWORD`, `SECRETARY_PASSWORD`, and `ADMIN_PASSWORD` in `.env`. The passwords are not stored in the seed file. If one password is missing, that account is skipped. The clubs and players are still created.

The staff addresses default to `viewer@netstockcc.example`, `secretary@netstockcc.example`, and `admin@netstockcc.example`. `VIEWER_EMAIL`, `SECRETARY_EMAIL`, and `ADMIN_EMAIL` override them. A value already set in the shell wins over `.env`.

```sh
bin/rails db:prepare
bin/rails db:seed
```

The seed creates two clubs. Netstock Chess Club is the one you sign in to. Reading has players and no staff. Signing in to Netstock Chess Club does not show Reading's players.

The seed does not record results, so a new ladder is the order people joined. If players are already there, it adds only a missing name and does not reorder anyone. Running it again does not duplicate people, and it does not change a password already set.

## Run the app

```sh
bin/dev
```

`bin/dev` starts the app and the Tailwind watcher together. Open [http://localhost:3000](http://localhost:3000) and sign in. If you start the app with `bin/rails server` on its own, run `bin/rails tailwindcss:build` after changing Tailwind classes.

A saved result queues a message to each player. In development that job runs in the web process, and the message opens in the browser instead of being sent. The same happens for a password reset. The preview files are in `tmp/letter_opener`. `bin/jobs` runs the Solid Queue worker that production uses. The nightly ladder check is 02:00 UK time. It reports a broken ladder and does not move anyone.

## Checks

Run `bin/rspec` for the specs you touched. Run `bin/ci` before the work is called done. `bin/ci` runs RuboCop, bundler-audit, the importmap audit, Brakeman, and RSpec.

## Before the club goes live

Leave these off while the app is only on this machine. Set them before anyone can open it from another network.

Use HTTPS. In `config/environments/production.rb`, turn on `config.assume_ssl` and `config.force_ssl`. People are then sent to HTTPS, and the sign-in cookie is not sent over plain HTTP. If a load balancer calls `/up` over HTTP, keep that path out of the redirect. The commented `ssl_options` line in that file does that.

If Kamal is the thing that obtains the certificate, also turn on the proxy block in `config/deploy.yml` and set the real host. That file already says the proxy needs the two settings above.

Name the real host. In the same production file, set `config.hosts` to the hostname the club will use. An empty list answers on any name that points at the server. After sign-in, the app sends the browser back to the address it was opened on, so a wrong name can be given the sign-in cookie.

The password reset email is built for `example.com` until `config.action_mailer.default_url_options` names the real host. Set that in the same edit, or the link in the email will not open this app.
