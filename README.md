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
