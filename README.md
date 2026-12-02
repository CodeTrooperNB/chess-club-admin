# README

## Local environment variables

Development and test use `dotenv-rails` to load environment variables from `.env`.
Set up your local file with:

```sh
cp .env.example .env
```

Set `ADMIN_EMAIL` and `ADMIN_PASSWORD` in `.env`, then run `bin/rails db:seed`
to create the initial admin. Seeding does not reset an existing admin's password.
The `.env` file is ignored by Git; keep real credentials out of `.env.example`.
Variables already set in your shell take precedence over the file.

## Local development

Run `bin/dev` to start Rails and the Tailwind watcher together. If you run
`bin/rails server` on its own, run `bin/rails tailwindcss:build` after changing
Tailwind classes so the generated stylesheet includes them.

## Before the club goes live

Leave these off while the app is only on this machine. Set them before anyone
can open it from another network.

Use HTTPS. In `config/environments/production.rb`, turn on `config.assume_ssl`
and `config.force_ssl`. People are then sent to HTTPS, and the sign-in cookie
is not sent over plain HTTP. If a load balancer calls `/up` over HTTP, keep
that path out of the redirect. The commented `ssl_options` line in that file
does that.

If Kamal is the thing that obtains the certificate, also turn on the proxy
block in `config/deploy.yml` and set the real host. That file already says the
proxy needs the two settings above.

Name the real host. In the same production file, set `config.hosts` to the
hostname the club will use. An empty list answers on any name that points at
the server. After sign-in, the app sends the browser back to the address it
was opened on, so a wrong name can be given the sign-in cookie.

The password reset email is built for `example.com` until
`config.action_mailer.default_url_options` names the real host. Set that in
the same edit, or the link in the email will not open this app.

This README would normally document whatever steps are necessary to get the
application up and running.

Things you may want to cover:

* Ruby version

* System dependencies

* Configuration

* Database creation

* Database initialization

* How to run the test suite

* Services (job queues, cache servers, search engines, etc.)

* Deployment instructions

* ...
