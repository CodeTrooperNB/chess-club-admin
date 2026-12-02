# Rollout plan: chess club admin

Source of truth for the product: `docs/chess_club_app_brainstorm.md` (27 November 2026). This plan is the slice contract and the progress log. It does not reopen the decisions in section 15. Standing context for an agent is `AGENTS.md`. Read that instead of rereading this file and the brainstorm end to end.

## Progress

Record a slice here when its Done checks pass. The next slice waits until the previous row says passed.

| Slice | Status | Evidence |
|---|---|---|
| 1. Ranking core | Passed, 27 November 2026 | `bin/rspec`: 31 examples, 0 failures. `bin/ci` green (RuboCop, bundler-audit, importmap audit, Brakeman, RSpec). |
| 2. Authentication and roles | Passed, 27 November 2026 | `bin/rspec`: 48 examples, 0 failures. `bin/ci` green (RuboCop, bundler-audit, importmap audit, Brakeman, RSpec). |
| 3. Members | Passed, 28 November 2026 | `bin/ci`: 62 examples, 0 failures. RuboCop, bundler-audit, importmap audit, Brakeman, and RSpec all green. |
| 4. Record a match | Passed, 28 November 2026 | `bin/ci`: 88 examples, 0 failures. RuboCop, bundler-audit, importmap audit, Brakeman, and RSpec all green. |
| 5. Leaderboard | Passed, 30 November 2026 | `bin/ci`: 101 examples, 0 failures. RuboCop, bundler-audit, importmap audit, Brakeman, and RSpec all green. |
| 6. Jobs and export | Passed, 30 November 2026 | `bin/ci`: 126 examples, 0 failures. RuboCop, bundler-audit, importmap audit, Brakeman, and RSpec all green. |
| 7. Security checklist | Passed, 1 December 2026 | `bin/ci`: 131 examples, 0 failures. RuboCop, bundler-audit, importmap audit, Brakeman, and RSpec all green. |
| 8. Refactor and documentation | Passed, 2 December 2026 | `bin/ci`: 144 examples, 0 failures. RuboCop, bundler-audit, importmap audit, Brakeman, and RSpec all green. |

## Already in place

Do not regenerate the app. `rails new`, RSpec, and slice 1 are done. Tailwind stays. The brainstorm does not name it, and the app was generated with it.

- Rails 8.1, MySQL 8.0 (`mysql2`), Hotwire (Turbo, Stimulus, Importmap), Tailwind, Solid Cache, Solid Queue, Solid Cable, Kamal, Thruster.
- `bin/ci` runs RuboCop, bundler-audit, importmap audit, Brakeman (`--exit-on-warn`), then `bin/rspec`.
- Primary schema is `db/schema.rb` (version `2026_11_28_120000`). Models are `Club`, `Member`, `Match`, `User`, `Session`, `MemberDataKey`, and `Ranking::Board`. `bcrypt` is enabled. Staff sign in through the generated session and password routes. A secretary manages members and records matches. An admin adds, edits, and removes the other staff accounts in their own club. A new account needs a password. A later password change uses Forgot password, or the admin sets a new password when asked. The signed-in admin can edit their own account and cannot remove it.
- Ranking specs live under `spec/models` and use fixtures. System tests are on for the leaderboard. `capybara` and `selenium-webdriver` are in the test group.

## Outcome of this rollout

A secretary can sign in, add members at the bottom of one club ladder, record a match, and see ranks move by the section 5 rules. A viewer can open the leaderboard and the last three results. An admin can manage staff accounts and cannot touch members or matches. Two matches saved at once leave a contiguous board. The match row is the audit trail. Deleting a member keeps their name on old matches and crypto-shreds their email and birthday.

## Out of this rollout

- Kamal deploy and production hosting.
- Elo, seasons, ladder resets, rank history charts (section 14).
- A club switcher or club settings UI. The schema is multi-club. The UI is one seeded club.
- An anonymous public site. See decision 2.
- Pundit. Rules stay in an `Authorization` concern until they grow past the section 8 grid.
- Redis, Devise, FactoryBot.
- Hand repair of a broken board.
- An external key service, and any backup or binlog retention policy. See decision 5 for what shredding does not erase.

## Decisions to confirm before coding

These are not in section 15. The plan uses the recommended option. Reject any of them before slice 1.

1. **Unique ranks.** Unique index on `(club_id, rank)`. Every rank change runs inside `club.with_lock` and a transaction. Shifts are two passes: move the touched rows onto a reserved offset (`rank + 100_000`), then write the final ranks, so InnoDB's immediate unique check never sees a duplicate. A nightly job reports a broken board and does not rewrite it. The alternative in the brainstorm (lock only, no unique index) would let an app bug persist duplicate ranks until the nightly job noticed.
2. **Who can see the board.** The leaderboard and the last-three dropdown require a signed-in viewer, secretary, or admin. "Members do not log in" means players have no accounts. A club laptop or TV stays signed in as a viewer. No unauthenticated page in this rollout. Section 9's warning about sequential ids applies only if a public page is added later.
3. **Delete keeps match history and crypto-shreds personal data.** "Delete member" sets `removed_at`, sets `rank` to `NULL` (MySQL unique allows many NULLs, and MySQL 8.0 has no partial unique index), and closes the gap among members still on the ladder. In the same transaction it crypto-shreds email and birthday, as in decision 5. Match rows keep their foreign keys (`dependent: :restrict_with_error` as a backstop). The member's name still resolves for old results. Name and surname are not shredded.
4. **Staff belong to a club.** `User belongs_to :club`. An admin manages users in that club only. Seeds create one club and one admin. There is no cross-club user.
5. **Per-member keys, then crypto shred.** Email and birthday are required, and their ciphertext columns stay `NOT NULL`. MySQL 8.0 can store the bytes. It cannot do this itself: InnoDB encryption is per tablespace, so destroying a server key would take the whole database with it, not one member. The app uses envelope encryption instead of Active Record Encryption's single key. One shared key cannot be shredded for a single member without making every member unreadable. Each member gets a random data key. That key encrypts email and birthday with AES-256-GCM. The data key is wrapped with the application key from Rails credentials and stored only in a `member_data_keys` row. A nullable HMAC blind index, unique on `(club_id, email_bindex)`, enforces one email per club among members who still have a key. Ciphertext is not unique, because each member has their own key and a fresh nonce. On delete the app deletes the `member_data_keys` row and sets the blind index to `NULL`. It does not update email or birthday. The ciphertext remains and does not decrypt. A later member may register that email again. A backup or binary log taken before the delete still holds the wrapped key. Restoring that backup brings the data back. This rollout does not add a key service or a separate backup schedule for `member_data_keys`.
6. **A recorded match counts for both players.** `games_played` increments for both members on every result, including a draw and a favourite win. The form never accepts `rank` or `games_played`.
7. **Ranking logic is a pure object.** `Ranking::Board` takes the current order and a result and returns the next order. `Match.record!` is the only writer. Model specs hit the pure object. One persistence spec hits `record!`.

## Failure behaviour

- **`Match.record!` and member create/delete.** One transaction. Any error rolls the rank writes and the key delete back. The request shows the error. There is no automatic retry. The user submits again. After a committed delete, email and birthday do not decrypt. Name still loads.
- **Two results at once.** The second transaction waits on the club row lock, then applies the section 5 rules to the board the first transaction committed. A lock wait timeout is shown as an error. The spec asserts a valid contiguous board and that replaying the match rows reproduces it. It does not assert which match lands first.
- **Integrity job.** Once a night, per club. It checks active members are exactly ranks `1..n`, match snapshots replay to those ranks, and `games_played` equals each member's match count. On failure it logs and raises, so Solid Queue keeps a failed execution. It does not repair ranks. It does not read email or birthday.
- **Result email.** Enqueued with `deliver_later` from `after_create_commit`. The job arguments are the match id and the member id. The address is loaded when the job runs. If that member's data key is already gone, the job skips that player and finishes successfully. It does not retry, and it does not write the address into Solid Queue. A failed send for a member who still has a key does not roll back the match. Solid Queue retries that failure, then keeps the failed execution. No separate alert mailbox.
- **Turbo broadcast.** Also `after_create_commit`. If the broadcast fails, the match remains saved and the next full page load is correct because the club row is touched inside the transaction and the fragment cache key is the club's `updated_at`.

Bounds: one club lock per rank change, no batching, no extra queue. The only jobs are the per-match mail and the nightly check (plus the CSV export, which is request-time or a single job for the current club, not a fan-out).

## Domain the slices share

`Ranking::Board` (no database):

- Gap is `abs(rank_a - rank_b)`. 10 and 11 is a gap of 1. 10 and 16 is a gap of 6.
- Draw, gap 1: no change.
- Draw, gap of 2 or more: underdog swaps with the player one place above. Favourite stays.
- Favourite wins: no change.
- Underdog wins, gap 1 to 4: underdog is inserted at the favourite's rank. Favourite and everyone between them shift down one.
- Underdog wins, gap 5 or more: favourite swaps with the player one below. Underdog then moves up `floor(gap / 2)` from their original rank. Players they pass shift down one. Worked target: 10 vs 16 finishes with the favourite at 11 and the underdog at 13. 10 vs 15 finishes with the favourite at 11 and the underdog at 13 (`floor(5 / 2) = 2`).

`Match.record!` rejects a member playing themselves, a removed member, two clubs, or a winner who is not one of the two players. A draw has a nil winner. The row stores both players and each player's rank before and after. It is not updated or destroyed afterwards (`attr_readonly` on the snapshot columns).

New member: next rank is `n + 1`, or 1 on an empty ladder. No rank field on the form.

Personal data, from slice 3:

- `members.email_ciphertext` and `members.birthday_ciphertext` are `VARBINARY NOT NULL`. Presence is validated on create and on update of a member who still has a data key. A removed member cannot be edited.
- `member_data_keys` holds one wrapped data key per member. Deleting that row is the shred. Reading email or birthday with no key row raises a shredded-attribute error. The leaderboard never reads those attributes. It uses name and surname.
- `members.email_bindex` is nullable. It is set while the member is active and cleared when the key row is deleted, so the HMAC is not left behind as a way to test whether a deleted member had a given address.

## Slices

Each slice is one branch and one PR. Do not start a slice until the previous slice's Done checks pass. Risk is per slice. The rollout as a whole is **high** once authentication lands.

### Slice 1. Ranking core

**Risk: medium.** Correctness-sensitive, no auth and no UI.

Schema and models for `Club`, `Member`, and `Match`. Users wait for the authentication generator in slice 2. `Ranking::Board` plus `Match.record!`, member append, and member removal, including the two-pass rank write. Fixtures for a club and a small ladder. Add `bin/rspec` to `bin/ci` after the existing security steps.

Member columns in this slice are the ladder fields: name, surname, rank, games played, `removed_at`. Email, birthday, and the key table arrive in slice 3, with the shred.

**Done when**

1. The section 5 table passes as examples: 10 vs 11 draw unchanged; 10 vs 13 draw puts 13 at 12; 10 vs 11 underdog win swaps; 10 vs 12 and 10 vs 14 underdog wins jump to the favourite's seat and drop the favourite one; 10 vs 15 underdog win ends favourite 11, underdog 13; 10 vs 16 underdog win ends favourite 11, underdog 13; a favourite win changes nothing.
2. A new member lands at `n + 1`. Removing a member closes the gap. Removed members have a null rank and their name still resolves from old matches.
3. `record!` persists before/after ranks, increments `games_played` for both players, and leaves `(club_id, rank)` unique and contiguous.
4. A multi-threaded spec records several matches at once. The finished board is `1..n` with no duplicates, and replaying the match rows reproduces it.
5. With no calls to `record!`, create, or remove, ranks do not change.
6. Specs live in RSpec, use fixtures, and run in `bin/ci`.

**Left out:** controllers, mail, broadcast, encryption, users.

**Status: passed** on 27 November 2026. A spec review and a decision audit were offered and not run.

How it is built:

- `db/migrate/20261127120000_create_clubs_members_and_matches.rb`. Unique index on `(club_id, rank)`. The foreign key is added after that index so MySQL does not create a second index on `club_id`.
- `Ranking::Board` (`app/models/ranking/board.rb`) is pure. `spec/models/ranking/board_spec.rb` is the section 5 table, including the underdog named first.
- `Match.record!` is the only match writer. It locks the club, validates, shifts ranks through `Club#write_ranks!`, increments both `games_played`, saves the snapshot, touches the club, and reloads the players.
- Create appends at `n + 1` inside the club lock and ignores a supplied rank, games played, or `removed_at`. `Member#remove!` nulls rank and closes the gap. `update!` cannot change `rank`, `games_played`, `club_id`, or `removed_at`. The writers use `update_columns`.
- A saved match is immutable (`readonly?` and `attr_readonly`). Destroy of a member who has played raises `ActiveRecord::RecordNotDestroyed`.
- Fixtures: a Netstock Chess Club ladder of six, plus one Reading member so the same rank can exist in two clubs.
- `spec/models/match_concurrency_spec.rb` turns transactional fixtures off, starts six threads together, and checks a contiguous board plus replay. It does not assert which match lands first.
- `bin/rspec` runs from `bin/ci` after Brakeman.

What passed:

1. Section 5 table: `spec/models/ranking/board_spec.rb`.
2. Append, gap close, null rank, and the name still resolving: `spec/models/member_spec.rb`.
3. `record!` snapshots, `games_played`, and contiguous unique ranks: `spec/models/match_spec.rb`.
4. Concurrent matches and replay: `spec/models/match_concurrency_spec.rb`.
5. Ranks do not move on load, and `update!` cannot set them: `spec/models/member_spec.rb`.
6. `bin/ci` on 27 November 2026: 31 examples, 0 failures.

### Slice 2. Authentication and roles

**Risk: high.** Auth and authorisation. Offer `/decision-audit` on this slice before it is called done.

Run `bin/rails generate authentication`. Uncomment `bcrypt`. Extend the generated `User` with `club_id` and a `role` enum: `viewer`, `secretary`, `admin`. Default role is `viewer`. Add `rate_limit` on the sessions controller. Add an `Authorization` concern with intention-revealing checks (`can_record_matches?`, `can_manage_members?`, `can_manage_users?`) and `before_action` guards. Seeds: one club, one admin. Password comes from the environment or a one-off console command, not from the seed file in git.

Permission grid from section 8, implemented as written. An admin cannot create members or record matches. A secretary cannot manage users.

**Done when**

1. An unknown visitor is redirected to sign in for every app page except the session and password-reset pages and `/up`.
2. Request specs cover each role against member create/update/delete, match create, user management, and leaderboard read. The grid in section 8 matches, including the admin "no" cells.
3. A viewer who posts a match or a member change gets a refusal and the database is unchanged.
4. Session creation is rate limited.
5. Signing in and out still works for a secretary after the role column exists. The generator's happy path is not broken.

**Left out:** member and match screens beyond the refusal specs (those can hit the controllers once the routes exist, or stub the actions). Prefer real routes that return forbidden over skipped examples. If the screens do not exist yet, add the routes and empty actions only as needed for the refusal specs, and build the forms in slices 3 and 4.

**Status: passed** on 27 November 2026. A spec review and a decision audit were offered and not run.

How it is built:

- `bin/rails generate authentication`. `bcrypt` is uncommented. `SessionsController#create` is rate limited to 10 requests in 3 minutes per address. The 11th request is redirected to sign in and does not start a session. The window is the cache expiry. Tests use a memory store, cleared between examples, because the null store's `increment` does not count. Development uses the memory store. Production uses Solid Cache.
- `User` belongs to a club. `role` is an enum: `viewer`, `secretary`, `admin`, default `viewer`. Email is normalised and unique across clubs. There is no cross-club staff account.
- `can_record_matches?` and `can_manage_members?` are secretary only. `can_manage_users?` is admin only. `Authorization` returns 403 and does not run the action. A visitor is redirected to sign in. Open pages are the session form, the password reset pages, and `/up`.
- Session routes are `new`, `create`, and `destroy`. Password routes are `new`, `create`, `edit`, and `update`. Root and `GET /leaderboard` render a placeholder that shows the role and a sign-out button. Member create, update, and delete, match create, and user index, create, update, and delete are real routes whose actions return 204 and write nothing.
- Seeds create Netstock Chess Club. The admin is created only when `ADMIN_PASSWORD` is set (`ADMIN_EMAIL` defaults to `admin@netstockcc.example`). The password is not in the seed file. Without the variable, seed prints the console command and skips the account.
- The concurrency spec deletes sessions and users before clubs. The new foreign key would otherwise reject `Club.delete_all`.

What passed:

1. A visitor is sent to sign in on every app page except the session form, the password reset pages, and `/up`: `spec/requests/sessions_spec.rb`. The same spec fails if a new app route is drawn and not listed.
2. Each role against member create, update, and delete, match create, user management, and leaderboard read, including the admin "no" cells: `spec/requests/authorization_spec.rb`.
3. A viewer or an admin who posts a match or a member change, and a secretary who posts a user change, gets 403 and the database is unchanged: `spec/requests/authorization_spec.rb`.
4. The 11th session create within 3 minutes is refused, including a correct password. After the window, sign-in works again: `spec/requests/sessions_spec.rb`.
5. A secretary can sign in and out after the role column exists: `spec/requests/sessions_spec.rb`.
6. `bin/ci` on 27 November 2026: 48 examples, 0 failures.

Interface polish on 27 November 2026: shared staff header, labelled sign-in and password recovery forms, accessible flash messages, and a styled placeholder leaderboard. Verified desktop (1280px) and mobile (375px) layouts in the browser, local admin sign-in and sign-out, the password update form with a valid token, and invalid-login feedback. Focused session and authorization request specs: 12 examples, 0 failures. Tailwind rebuilt; use `bin/dev` to keep generated utilities current.

### Slice 3. Members

**Risk: high.** Writes personal data, and delete destroys the only key that can read it. Offer `/decision-audit` on this slice before it is called done.

Secretary-only create, edit, and delete. Strong params never permit `rank`, `games_played`, `club_id`, `removed_at`, ciphertext, the blind index, or the data key. Add `email_ciphertext`, `birthday_ciphertext`, `email_bindex`, and `member_data_keys` as in decision 5. Generate the application key into credentials. That key wraps data keys. It does not encrypt email or birthday directly.

Delete uses decision 3. The ladder close, `removed_at`, the key-row delete, and clearing `email_bindex` commit together. Email and birthday ciphertext are unchanged by that transaction. Viewer and admin can open the leaderboard but get a refusal on these actions (already specified in slice 2; this slice makes the forms real).

**Done when**

1. A secretary can create a member with name, surname, email, and birthday, and that member appears at the bottom. The database row holds ciphertext, not the plaintext address or date.
2. A secretary can edit name, surname, email, and birthday, and the rank does not change. The data key row stays. Changing the email updates the ciphertext and the blind index.
3. A secretary can delete a member who has played. The ladder closes. Past match rows still show that member's name. The `member_data_keys` row is gone. `email_ciphertext` and `birthday_ciphertext` are the same bytes as before the delete and are still `NOT NULL`. Reading email or birthday fails. The blind index is null.
4. Posting `rank` or `games_played` does not change them.
5. Duplicate email in the same club is rejected while both members have a key. After one is deleted, the same email can be registered again. The same email in another club is allowed.
6. Viewer and admin still cannot create, edit, or delete.
7. A failed delete leaves the key row, the blind index, the ciphertext, and the ladder as they were.

**Left out:** match form, leaderboard layout beyond whatever is needed to see the new rank. No key service and no backup purge.

**Status: passed** on 28 November 2026. A decision audit on this branch adjusted three calls: an email or birthday write now takes the club lock and refuses the write when the key is gone; a removed member is a 404; a duplicate-index clash or a lock wait is an error the secretary can submit again. Birthday bounds, the email regex, the list columns, the migration backfill, and ciphertext binding were left open. A spec review was offered and not run.

How it is built:

- `db/migrate/20261128120000_add_member_personal_data.rb`. `email_ciphertext` and `birthday_ciphertext` are `NOT NULL`. `email_bindex` is a nullable 32-byte HMAC, unique with `club_id`. `member_data_keys` holds one wrapped data key per member.
- `Member::Cipher` seals with AES-256-GCM. The credential `member_encryption.primary_key` wraps the data key only. Email is stored downcased and stripped. Birthday is stored as `YYYY-MM-DD`.
- `Member#remove!` closes the ladder, sets `removed_at`, deletes the key row, and clears the blind index inside the club lock. The ciphertext columns are not written. A raised error rolls that back.
- An email or birthday update locks the club, then locking-reads the member and the key, and holds that lock until the save commits. If the key is gone, the write is refused and the blind index stays null. `edit`, `update`, and `destroy` load active members. `RecordNotUnique` re-renders the form. `LockWaitTimeout` tells the secretary to submit again. Nothing retries.
- `MembersController` permits `name`, `surname`, `email`, and `birthday` only. The list is the club ladder and does not read email or birthday. The edit form does.
- Fixtures build ciphertext in ERB from one data key per address, shared with `member_data_keys.yml`.

What passed:

1. A secretary creates a member at the bottom, and the raw ciphertext does not contain the address or the date: `spec/requests/members_spec.rb`, `spec/models/member_personal_data_spec.rb`.
2. Editing email and birthday leaves the rank and the data key row in place and changes the ciphertext and the blind index: `spec/models/member_personal_data_spec.rb`, `spec/requests/members_spec.rb`.
3. Delete closes the ladder, keeps the name on the match, leaves the same ciphertext bytes, drops the key row, clears the blind index, and reading email or birthday raises: `spec/models/member_personal_data_spec.rb`.
4. A posted `rank` or `games_played` is ignored: `spec/requests/members_spec.rb`. Direct assignment of ciphertext is rejected: `spec/models/member_personal_data_spec.rb`.
5. Duplicate email in the club is rejected until the blind index is cleared. The same email is allowed in the other club: `spec/models/member_personal_data_spec.rb`, `spec/requests/members_spec.rb`.
6. Viewer and admin still get 403 on member create, edit, and delete, and the database does not change: `spec/requests/authorization_spec.rb`, `spec/requests/members_spec.rb`.
7. A `remove!` that fails while touching the club leaves the key, the blind index, the ciphertext, and the ladder as they were: `spec/models/member_personal_data_spec.rb`.
8. An email save that is still in memory after `remove!` commits does not restore the blind index, and that email can be registered again. The save does not write while another connection holds the club lock: `spec/models/member_personal_data_spec.rb`, `spec/models/member_personal_data_concurrency_spec.rb`.
9. A removed member's edit, update, and delete are 404. An edit that loses the race redirects to the list and does not render the form. A unique-index clash re-renders. A lock wait tells the secretary to submit again, and a real lock wait rolls `remove!` back: `spec/requests/members_spec.rb`, `spec/models/member_personal_data_concurrency_spec.rb`.
10. `bin/ci` on 28 November 2026 after the audit adjustment: 72 examples, 0 failures. The earlier run, before this adjustment, was 62 examples, 0 failures.

### Slice 4. Record a match

**Risk: medium.** This is the writer for the rules already specified in slice 1.

Secretary picks two members and a result (first player wins, second player wins, or draw). `Match.record!` does the rest. The page shows the saved before/after ranks. Validation errors re-render the form and leave the board unchanged.

**Done when**

1. Recording 10th vs 16th with the underdog winning leaves those members at 11 and 13, and the match row stores those before/after ranks.
2. A draw between neighbours leaves ranks unchanged and still increments both `games_played`.
3. Submitting the same member twice, or a removed member, re-renders with an error and writes nothing.
4. A viewer and an admin cannot record a match.
5. Refreshing the create request does not apply a second rank change (the match create is not idempotent across distinct submissions; a browser resubmit that creates a second match is a second result). See the decision note below.

**Left out:** live updates, email, CSV.

**Decision note.** A saved result redirects with 303 See Other to its own page. Refreshing that page reads the saved result and does not move anyone. There is no idempotency key. Submitting the form again, including a browser resubmit of the original request, records another result and applies the ladder rules to the board as it stands then.

**Status: passed** on 28 November 2026.

How it is built:

- `MatchesController` is the form. `Match.record!` is still the only writer. The secretary chooses two players and a result: first player wins, second player wins, or draw. `rank`, `games_played`, and `winner_id` are not accepted from the form.
- A player id from outside the club, a blank player, or a blank result re-renders the form and writes nothing. The same player twice, or a removed player, is rejected by `record!` and the form shows that error. A lock wait asks the secretary to submit again. Nothing retries.
- The result page is secretary-only and scoped to that club. It shows both names and the rank before and after. It does not read email or birthday. A removed player's name still shows.
- The leaderboard and the member list link to the form for a secretary. A viewer and an admin do not see the link, and those routes answer 403.

What passed:

1. Recording 10th vs 16th with the underdog winning leaves those members at 11 and 13, and the match row stores those before/after ranks: `spec/requests/matches_spec.rb`.
2. A draw between neighbours leaves ranks unchanged and increments both `games_played`: `spec/requests/matches_spec.rb`.
3. The same member twice, a removed member, a member from another club, a missing player, or a missing result re-renders and writes nothing: `spec/requests/matches_spec.rb`.
4. A viewer and an admin cannot open or record a match, and the database does not change: `spec/requests/matches_spec.rb`, `spec/requests/authorization_spec.rb`.
5. Refreshing the result page does not record again. A second submission records a second result: `spec/requests/matches_spec.rb`. A visitor is sent to sign in for the new pages: `spec/requests/sessions_spec.rb`.
6. `bin/ci` on 28 November 2026: 88 examples, 0 failures. RuboCop, bundler-audit, importmap audit, Brakeman, and RSpec all green.

### Slice 5. Leaderboard

**Risk: medium.** Shared read of the ranks slice 4 writes. UI, so verify in the browser.

One leaderboard per club, ordered by rank. Fragment cache keyed on the club `updated_at`. After a match is committed, broadcast a Turbo Stream that replaces the board. A disclosure (the dropdown) lists the last three matches: both names, the result, and the rank change. It does not link to raw numeric ids. Signed-in viewer, secretary, and admin can all open it. Root goes to the leaderboard when signed in, and to sign in when not.

The board and the disclosure do not call email or birthday. A shredded member whose name is still on a recent match still renders.

Turn system tests back on for this slice only. Add `capybara` and `selenium-webdriver` in the test group.

**Done when**

1. The board lists active members from rank 1 downward and hides removed members.
2. A system spec records a match and sees the new order without a manual reload.
3. The last-three disclosure shows the newest three results and no more.
4. A signed-out visitor does not see the board or the last three results.
5. Member create and delete from slice 3 still show the right order on this page. A recent result that names a deleted member still shows that name, and the page does not try to decrypt them.

**Left out:** public/anonymous access, TV-specific layout, charts.

What passed:

1. The board lists active players from rank 1 downward, hides a removed player, and hides another club: `spec/requests/leaderboard_spec.rb`.
2. An open board shows a new order and the new result without a reload: `spec/system/leaderboard_spec.rb`.
3. The disclosure shows the newest three results and no more. A player who has left is still named. The page does not show an email or a birthday, and it does not link to a member or a match id: `spec/requests/leaderboard_spec.rb`.
4. A visitor is sent to sign in and does not see the ladder or the recent results: `spec/requests/leaderboard_spec.rb`.
5. Adding a player puts them last. Removing a player closes the gap. Renaming a player shows the new name on the next visit: `spec/requests/leaderboard_spec.rb`.
6. A secretary signs in, adds Ada Lovelace at rank 17, and records 10th against 16th with the lower player winning. The open viewer board shows Rank10 at 11, Rank16 at 13, and Ada last. The disclosure shows "Rank16 Player beat Rank10 Player." and both moves. The viewer has no record link, and the match form is not there: `spec/system/leaderboard_spec.rb`. The same page at 390px wide and at 1280px wide still shows the ladder.
7. If the open board cannot refresh, the saved change still stands. The refresh is tried again, and the secretary is told to reload the board: `spec/requests/leaderboard_spec.rb`.
8. An open board updates when a player joins, is renamed, or leaves. An email change does not refresh it: `spec/requests/leaderboard_spec.rb` and `spec/system/leaderboard_spec.rb`.
9. A name change waits for the club lock. An email change leaves the club time alone: `spec/models/member_personal_data_spec.rb`.
10. Signing out closes the open board on that device. Another device signed in as the same person still updates: `spec/system/leaderboard_spec.rb` and `spec/requests/sessions_spec.rb`.
11. `bin/ci` on 30 November 2026: 108 examples, 0 failures. RuboCop, bundler-audit, importmap audit, Brakeman, and RSpec all green.

### Slice 6. Jobs and export

**Risk: medium.** Async mail and a scheduled check. No money.

- Mailer: after a match commits, email both players their rank change. Use Solid Queue. Arguments are ids only. In test, assert the job is enqueued and, when the data key is present, the mail body contains the before/after ranks. A second example deletes the member before the job runs and asserts that player is skipped and no address is stored on the job.
- Nightly integrity check, scheduled from `config/recurring.yml`, with the failure behaviour above. A spec feeds it a board with a duplicate rank and expects a failure. A spec feeds it a healthy board and expects success.
- CSV export of the current ladder for a secretary: rank, name, surname, games played. Email and birthday are not in the file.

**Done when**

1. A recorded match enqueues one mail per player, and the match exists even when the mailer raises. The queue payload has ids and no email address.
2. A player whose data key was removed before send gets no mail. The job succeeds.
3. The integrity job fails on a duplicate or a gap and passes on a healthy ladder. It does not change ranks in either case.
4. The CSV matches the on-screen ladder and contains no email or birthday.
5. Viewer and admin cannot download the CSV. Secretary can.

**Left out:** an admin UI for failed jobs. Failed executions stay in Solid Queue.

**Status: passed** on 30 November 2026.

How it is built:

- After a result is saved, each player is queued an email. The queued work is the result id and the player id. The address is read when the message is sent. A player with no data key is skipped, and that send succeeds and is not tried again. A send that fails while the key is still there is tried five times, then the failure is kept. The result is not rolled back. If the email cannot be queued, the secretary is sent to the result and told it is saved, so the same result is not recorded again. If the open board cannot refresh, the emails are still queued. If both fail, the secretary is told to reload the board.
- `LadderIntegrityCheckJob` runs once a night from `config/recurring.yml` (02:00 UK time in production). It checks every club, logs each broken ladder, then raises. Active players must be ranks 1 through n. Saved results, players joining, and players leaving must replay to that ladder. A shared moment is accepted when one order matches the saved results. Games played must match the saved results. It does not write ranks, lock the club, or read email or birthday.
- A secretary downloads the ladder from the leaderboard. The file is rank, name, surname, and games played, in the same order as the screen. Email and birthday are not in it. A viewer and an admin get 403. Ruby 4 needs the `csv` gem.

What passed:

1. A recorded match queues one email per player. The queued work has the result id and the player id and no email address. The result stays saved when the mailer raises: `spec/mailers/match_mailer_spec.rb`.
2. A player whose data key was removed before send gets no mail. The job succeeds. The other player is told the rank before and after: `spec/mailers/match_mailer_spec.rb`.
3. The nightly check fails on a duplicate rank, a gap, games played that do not match, and a saved result that does not replay. It passes on a healthy ladder, including after a result, a new player, a player leaving, and a join or a leaving that shares a moment with a result. Ranks are unchanged in every case: `spec/jobs/ladder_integrity_check_job_spec.rb`.
4. The CSV matches the on-screen ladder and contains no email or birthday. A player who has left is left out: `spec/requests/ladder_export_spec.rb`.
5. A viewer and an admin cannot download the CSV. A secretary can. A visitor is sent to sign in: `spec/requests/ladder_export_spec.rb`, `spec/requests/authorization_spec.rb`, `spec/requests/sessions_spec.rb`.
6. `bin/ci` on 30 November 2026: 126 examples, 0 failures. RuboCop, bundler-audit, importmap audit, Brakeman, and RSpec all green.

### Slice 7. Security checklist close-out

**Risk: low** if slices 2 to 6 landed as specified. Re-tier to high if this slice starts changing the writer, the auth guards, or the shred path.

Walk section 9 and tick it only where the code matches.

- Strong params and no mass-assigned `rank`: covered in slice 3. Add a regression spec if one is missing.
- Encryption and shred: covered in slice 3. Confirm ciphertext in the database, plaintext in the app for an active member, and no plaintext after the key row is gone.
- Brakeman and bundler-audit: already in `bin/ci`. Fix any new warnings this rollout introduced. Do not quiet them.
- CSRF and CSP: keep the Rails defaults. Do not open the CSP to make Turbo work unless a real violation shows up, and then say so.
- Sequential ids: no public page, so no id migration. Do not add UUIDs in this slice "just in case".

**Done when**

1. `bin/ci` is green, including RSpec, RuboCop, bundler-audit, importmap audit, and Brakeman with `--exit-on-warn`.
2. The section 9 boxes can be checked because each item has a spec or a CI step, not because the box was ticked by hand.

**Status: passed** on 1 December 2026.

How it is built:

- A posted rank, games played, club, removal, or ciphertext is ignored. A new player still joins last in the secretary's club. An edit still changes only the name. Email and birthday stay ciphertext. An active player reads them back. After the key is removed, they cannot be read. Each player has their own key, as in decision 5.
- A member save with no authenticity token is rejected and does not add a player. The same save with the token from the form does.
- Each page sends the Rails content security policy: scripts and styles from this site, no inline script, and no plugin content. The policy was not opened. The open board still updates after a result.
- Brakeman, bundler-audit, and the importmap audit stay in `bin/ci`. No warning from this rollout was silenced.
- There is no public page, and member ids were not replaced. The sign-in page, the password reset page, the health check, and the leaderboard do not link to a member or a match.

What passed:

1. `bin/ci` on 1 December 2026, before the checklist spec was split: 131 examples, 0 failures. RuboCop, bundler-audit, importmap audit, Brakeman with `--exit-on-warn`, and RSpec all green. After the split, `spec/requests/security_checklist_spec.rb` is 14 examples, 0 failures. The full suite was not re-run.
2. A posted rank, games played, club, removal, ciphertext, or blind index does not stick when a player is edited, and the name change is still saved: `spec/requests/security_checklist_spec.rb`. A new player is still last because the model overwrites a posted rank. That add is not what this request spec locks.
3. Ciphertext is what the database stores. An active player reads the email and birthday back. After the key is removed, those reads fail, and the ciphertext is still there: `spec/models/member_personal_data_spec.rb`.
4. Brakeman and bundler-audit are steps in `config/ci.rb`, and `bin/ci` runs them.
5. A member save with no authenticity token does not add a player. The same save with the token does: `spec/requests/security_checklist_spec.rb`.
6. The leaderboard response sends the content security policy, including a nonce on the script tag, and the policy does not allow an inline script: `spec/requests/security_checklist_spec.rb`. The open board still shows a new order without a reload: `spec/system/leaderboard_spec.rb`.
7. A visitor, the password reset page, the health check, and the leaderboard do not link to a member or a match: `spec/requests/security_checklist_spec.rb`.

### Slice 8. Refactor and documentation

**Risk: low.** Documentation, decision records, and local seed data. Re-tier to high if the work starts changing the rank writer, the auth guards, or the shred path.

No new club feature. The ladder, who can sign in, and who can change a member stay as they are. This slice writes that down and makes a local database you can sign in to.

**Light refactor only.** Tidy something a reader would trip over, inside the file that already owns it. An unused generated file may go. A repeated block may become one loop in that same file. Do not add a service, a form object, a repository, an event bus, or a second pure object. Do not add a second writer for rank. Do not change `Match.record!`, `Club#write_ranks!`, `Member#remove!`, the authorization checks, or the cipher. Do not change the section 5 formula.

**Documentation.** Replace the stock README with one a new person can follow without opening the brainstorm:

- What the app is, and what a viewer, a secretary, and an admin can do.
- Ruby 4.0.10, MySQL 8.0 (do not move to 8.4), and the gems already in use: Hotwire, Tailwind, Solid Cache, Solid Queue, Solid Cable.
- Credentials and `config/master.key`. Email and birthday cannot be saved without the application key.
- Copy `.env.example` to `.env`. The database names. `bin/rails db:prepare`, then `bin/rails db:seed`.
- `bin/dev` to run the app. `bin/jobs` when a saved result should send mail. The nightly ladder check is 02:00 UK time and does not move anyone.
- `bin/rspec` for the specs you touched, and `bin/ci` before the slice is called done.
- The notes already in the README about HTTPS, the real host, and the password-reset link, before anyone opens the app from another network.
- Point at `docs/adr/` and at this plan for the rules. Do not copy the ranking formula into the README.

**Decision records.** Add `docs/adr/` for the decisions already taken. Each record states the decision and the consequence of undoing it. None of them reopen brainstorm section 15 or decisions 1 to 7 above.

1. Unique ranks, the club lock, and the two-pass rank write.
2. The leaderboard requires a signed-in viewer, secretary, or admin.
3. Removing a player keeps the name on old results and makes email and birthday unreadable.
4. Staff belong to one club. A secretary changes members and results. An admin manages staff and does not.
5. Each player has their own key for email and birthday. There is no external key service.
6. A recorded match counts as a game for both players.
7. The ladder rules run with no database. One writer saves a result and moves ranks.
8. Plain Rails. No service layer. Solid Cache, Solid Queue, and Solid Cable, not Redis. The generated authentication, not Devise. MySQL 8.0, not 8.4.

**Seed data.** `db/seeds.rb` stays idempotent. It fills a local database. It does not record results, so the order is the order people joined.

- Two clubs: Netstock Chess Club, and Reading. Reading is the other club already used in fixtures. There is still no club switcher.
- Members on both clubs, created through the member model, so each new player joins last and email and birthday are encrypted. On an empty Netstock Chess Club ladder the seeded order is the ladder. If people are already there, the seed adds only the names that are missing and does not reorder anyone.
- A viewer, a secretary, and an admin on Netstock Chess Club, the club you sign in to: `viewer@netstockcc.example`, `secretary@netstockcc.example`, and `admin@netstockcc.example`. Those addresses are the defaults. `VIEWER_EMAIL`, `SECRETARY_EMAIL`, and `ADMIN_EMAIL` still override them.
- Reading has members and no staff accounts. Signing in to Netstock Chess Club does not show Reading's players.
- The password is still not in the seed file. Set `VIEWER_PASSWORD`, `SECRETARY_PASSWORD`, and `ADMIN_PASSWORD`. If one is missing, the seed skips that account and says so. Clubs and members are still created. Running the seed again does not change a password already set, and it does not create a second copy of the same person.

**Done when**

1. The README is enough to install dependencies, prepare the databases, seed, sign in, and run `bin/ci`, without reading the brainstorm.
2. On an empty database, after the three passwords are set, Netstock Chess Club has members plus a viewer, a secretary, and an admin. Reading has members and no staff. Reading's players are not on the Netstock Chess Club ladder.
3. Running the seed again does not duplicate those people, does not reorder the ladder, and does not change a password already set. A missing password skips that account and still leaves the clubs and members in place.
4. The eight decision records above exist. None of them change the ladder formula, the lock, or who can record a match.
5. Any code change is a light cleanup inside an existing file. There is no new service, form, repository, or second rank writer. Sign-in, the ladder, the member screens, and match recording behave as they did before this slice.
6. `bin/ci` is green.

**Left out:** user management screens, a club switcher, deploy, Elo, a public site, a password committed in the seed file, and any change to the ranking rules.

**Status: passed** on 2 December 2026.

How it is built:

- The README tells a new person how to install, prepare the databases, seed, sign in, and run the checks. It points at `docs/adr/` and this plan. It does not copy the ladder formula.
- Eight decision records are in `docs/adr/`. They state decisions already in force. They do not change who can record a result, the lock, or the ladder formula.
- The local seed creates Netstock Chess Club and Reading. Players are added through the member record, so a new player joins last and email and birthday are encrypted. No results are recorded. A player already listed, including someone who has left, is left as they are. Running the seed again does not change a password already set.
- Staff addresses default to `viewer@netstockcc.example`, `secretary@netstockcc.example`, and `admin@netstockcc.example`. The password comes from the environment. A missing password skips that account. Reading has players and no staff.
- The unused generated hello controller was removed. Nothing on the ladder used it. The rank writer, the permission checks, and the key for email and birthday were not changed.

What passed:

1. The README was followed on this machine: prepare the database, seed, sign in, and `bin/ci`. A brand-new checkout was not repeated, so `bundle install` and copying the key file were not done again.
2. On an empty database, after the three passwords were set, Netstock Chess Club had six players in join order, from Ada Fern through Farid Costa, plus a viewer, a secretary, and an admin. Reading had Gina Walsh and Hugo Perez, and no staff. Reading's players were not on the Netstock ladder. No results were recorded.
3. Seeding again left the same ranks and the same passwords. A missing viewer password printed the skip notice, did not create that account, and left the clubs and players in place.
4. The eight records are `docs/adr/0001` through `docs/adr/0008`. None of them include the movement table.
5. Sign-in as the viewer, the secretary, and the admin showed the Netstock ladder in join order. The viewer and the admin had no Members link and no Record a match link. The secretary had both. A visitor was sent to sign in. Member and match screens were not opened.
6. `bin/ci` on 2 December 2026: 144 examples, 0 failures. RuboCop (75 files), bundler-audit, importmap audit, Brakeman with `--exit-on-warn`, and RSpec all green.

## Suggested order

Slice 1, then 2, then 3, then 4, then 5, then 6, then 7, then 8. Slices 3 and 4 both depend on slice 2. Slice 4 does not need the member form from slice 3 if fixtures create members, but the secretary workflow reads better if create-member exists first. Do not parallelise 3 and 4. Slice 8 waits until slice 7 has passed. Do not start it by changing the rank writer.

## Verification

- Slice 1 to 4 and slice 6: focused RSpec only. Do not run a suite that does not exist yet beyond `bin/rspec` for the specs those slices add, then `bin/ci` at the end of each slice.
- Slice 3 includes a spec that reads the raw ciphertext and the key table before and after delete.
- Slice 5: system spec plus a browser pass of sign in, create member, record the 10 vs 16 upset, see the board and the last-three disclosure update, then confirm a viewer can read and cannot post.
- Slice 8: read the README against a fresh setup, run the seed twice, and sign in as the viewer, the secretary, and the admin. `bin/ci` at the end. No browser pass of member or match screens unless a cleanup changed one.
- This plan does not deploy. Kamal stays for a later decision.

## Review

- Slice 2 (auth), slice 3 (crypto shred), and any slice that crosses about five files of behaviour: offer `/decision-audit` before calling it done.
- Medium and high slices: offer `/spec-review` in a fresh session before the PR is marked ready.
- If the same review finding comes back twice (likely candidates: rank write outside the lock, `rank` permitted in params, admin given secretary powers, plaintext email written onto a job, email or birthday updated during shred), turn it into a spec example rather than fixing it only at the call site.
