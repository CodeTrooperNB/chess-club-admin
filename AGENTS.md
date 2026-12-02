# Chess club admin

Standing context for work in this repo. Read this file first. Then read the current slice in `docs/plan.md`. Open `docs/chess_club_app_brainstorm.md` only for the section named below. Do not reread those documents end to end.

## Goal

A secretary signs in, adds members at the bottom of one club ladder, records a match, and sees ranks move by the rules below. A viewer can open the leaderboard and the last three results. An admin manages staff accounts and cannot touch members or matches. Two matches saved at once leave a contiguous board. The match row is the audit trail. Deleting a member keeps their name on old matches and, from slice 3, crypto-shreds their email and birthday.

Members do not log in. Staff do. The schema is multi-club. The UI is one seeded club. There is no public page in this rollout.

## Where things stand

Slice 6 (mail and the nightly ladder check) passed on 30 November 2026. After a result is saved, each player is emailed how their rank moved. The address is read when the message is sent. A player whose email can no longer be read is skipped. Once a night, at 2am UK time, the ladder is checked. A broken ladder is reported and left as it is. A secretary can download the ladder. The file has rank, name, surname, and games played, and does not include email or birthday.

Slice 7 (the security checklist) passed on 1 December 2026. A posted rank, club, or ciphertext does not move a player. Email and birthday stay ciphertext, and cannot be read after the key is removed. A member save with no authenticity token is rejected. Each page sends the Rails content security policy, and that policy was not opened. A visitor does not see a member or a match id. The Done checks and the evidence are in `docs/plan.md`.

Slice 8 (refactor and documentation) passed on 2 December 2026. A new person can set the app up from the README. The decisions already taken are in `docs/adr/`. The local seed creates Netstock Chess Club, the club you sign in to, and Reading, which has players and no staff. Staff addresses default to `viewer@netstockcc.example`, `secretary@netstockcc.example`, and `admin@netstockcc.example`. Passwords are not in the seed file. The ladder rules and who can change a member were not changed.

Bracknell Chess Club is the published ladder the rules were compared with. It is not a club in this app. The sample club is Netstock Chess Club, and staff email uses `@netstockcc.example`.

Still to build: nothing in this rollout. Do not start a deploy, Elo, or a public site until you are asked.

Out of this rollout: Kamal deploy, Elo, seasons, a club switcher, an anonymous public site, Pundit, Redis, Devise, FactoryBot, hand repair of a broken board, and an external key service.

## Stack

Rails 8.1, MySQL 8.0 via `mysql2` (do not move to 8.4), Hotwire (Turbo, Stimulus, Importmap), Tailwind, Solid Cache, Solid Queue, Solid Cable. No Redis. Tailwind stays even though the brainstorm does not name it.

Authentication is `bin/rails generate authentication`, with `bcrypt`. Not Devise.

System tests are on. Use fixtures, not factories.

## How we code

Write the simplest Rails that does the current job. DHH's defaults are the standard: models, controllers, jobs, and mailers, with the framework doing the work. A new idea goes on the model that already owns it. A controller, when one exists, stays thin and calls that model.

Room for a bigger club later is already in the shape of the data. `Club` is the tenant and the lock. `Match` is append-only history. The next feature calls those. It does not wrap them in a repository, an event bus, a form object, or a service class. An abstraction with one caller is debt. `Ranking::Board` is the exception already taken: the rules have to run with no database so a match can be replayed. Do not add a second one.

Leave a seam, not a framework. Do not add columns, jobs, or indirection for Elo, seasons, or a public site until that slice is the work in front of you.

The public API is small, and each entry point has one job:

- `Ranking::Board#apply` returns the next order.
- `Match.record!` is the only way to save a match and change ranks from a result.
- `Member` create appends to the ladder. `Member#remove!` is the only way off it.
- `Club#write_ranks!` is the only rank assignment. Callers already hold `club.with_lock`.

A second writer for `rank` is the debt this app cannot afford. So is a rank change outside the lock, a one-pass update against the unique index, or a copy of the rules in a controller or a job.

### Comments in the file

Put a short comment above each model, above `Ranking::Board`, and above each public writer (`record!`, `remove!`, `write_ranks!`, and the same kind of method when a later slice adds one). The words follow [How we describe the work](#how-we-describe-the-work). That comment is the context for the file. Do not narrate the method line by line.

Private methods stay uncommented unless a rule would be lost without the note. The lock held across the member insert is that kind of note. Say that rule in club words: two people adding a player at the same moment still leave one continuous ladder, with the new player last.

Comments describe the behavior in the file today. No slice numbers, no ticket ids, and no description of a later rollout. When the behavior changes, change the comment in the same edit.

Use a plain `#` comment. Do not add a documentation gem, YARD tags, or a `app/services` directory so there is somewhere to hang a comment.

## Ranking rules

The favourite is the higher-ranked player (rank 1 is the top). The gap is how many places apart they are: 10 and 11 is 1, 10 and 16 is 6. The reasoning is brainstorm section 5. Do not change the formula.

- Draw, gap 1: nobody moves.
- Draw, gap 2 or more: the underdog swaps with the player one place above. The favourite stays.
- Favourite wins: nobody moves.
- Underdog wins, gap 1 to 4: the underdog takes the favourite's rank. The favourite and everyone between them shift down one.
- Underdog wins, gap 5 or more: the favourite swaps with the player one below. The underdog then moves up `floor(gap / 2)` from their original rank. 10 vs 15 and 10 vs 16 both finish with the favourite at 11 and the underdog at 13.

A new member is always `n + 1`, or 1 on an empty ladder. Removing a member closes the gap. Rank changes only through a recorded match, create, or remove.

## Why the ladder is built this way

These are the choices that look easy to simplify and are not.

- **Unique `(club_id, rank)`, plus a lock, plus two writes.** Every rank change runs inside `club.with_lock`. InnoDB checks the unique index immediately, so `Club#write_ranks!` first parks the touched rows at `rank + 100_000`, then writes the final ranks. A single `UPDATE` will collide. Dropping the unique index would let a bug leave duplicate ranks until the nightly job. That job reports the broken ladder and does not repair it.
- **`Ranking::Board` does not touch the database.** It takes ids in rank order and a result, and returns the next order. `Match.record!` is the only match writer. Model specs hit the board. Persistence specs hit `record!`.
- **The match row is the audit trail.** It stores both players, an optional winner (`nil` is a draw), and each player's rank before and after. A saved match is immutable: `readonly?` once persisted, and `attr_readonly` on the snapshot columns. `attr_readonly` alone would still allow `destroy`.
- **`games_played` goes up for both players on every result**, including a draw and a favourite win.
- **Create ignores a supplied rank, games played, or `removed_at`.** The model appends the member. An update of `rank`, `games_played`, `club_id`, or `removed_at` fails validation. The writers use `update_columns` on purpose. On Rails 8.1, `attr_readonly` also blocks `update_columns`, which is why `Member` does not use it for those columns.
- **Delete is `Member#remove!`.** It sets `removed_at`, sets `rank` to `NULL`, deletes the `member_data_keys` row, clears `email_bindex`, and closes the gap in one transaction. It does not rewrite the ciphertext. MySQL allows many nulls in a unique index, which is what makes a null rank and a null blind index possible. Name and surname stay, so old matches still show the player. Hard `destroy` is refused when a match references the member (`dependent: :restrict_with_error`). Reading email or birthday after the key row is gone raises `Member::ShreddedAttribute`.
- **The club row is touched** inside the same transaction as a rank change, and when a player is added, renamed, or removed. An email or birthday change does not touch it. The leaderboard cache uses that timestamp. A name change waits for the club lock before the player row, same as a match.
- **An open board** updates after a match and after a player joins, is renamed, or leaves. Recent results stays open. An older refresh does not cover a newer ladder. If a refresh fails, it is tried again, the saved change still stands, and the secretary is told to reload the board. Signing out closes the open board on that device. Another signed-in device stays open.
- **Failure.** One transaction. Any error rolls the rank writes back. Nothing retries. A lock wait surfaces as the database error. The second of two concurrent results waits on the club row, then applies the rules to the board the first one committed. The result email is queued after that transaction commits. A failure to queue or send it does not roll the result back. If the email cannot be queued, the secretary is told the result is saved, including when the open board also failed to update. The nightly check reads the ladder and does not change it. It does not lock the club.

`record!` reloads the players before it returns, so the objects the caller still holds show the new ranks.

## Permissions

Brainstorm section 8 is the grid. Viewer, secretary, and admin can all read the leaderboard. Only a secretary creates or edits members, records matches, or deletes members. Only an admin manages users. An admin cannot do the secretary's job. Staff belong to one club. The default role is viewer.

`User#can_record_matches?`, `can_manage_members?`, and `can_manage_users?` are the checks. `Authorization` applies them as `before_action` guards and answers 403 without running the action. A visitor is redirected to sign in, except the session form, the password reset pages, and `/up`.

Session creation allows 10 attempts in 3 minutes per address, then redirects back to sign in and does not start a session. The count lives in the cache. A lock wait does not apply. Nothing retries.

The member screens are real. A secretary lists, adds, edits, and removes members in their own club. A secretary records a match from the form. The result page shows each player's rank before and after. Refreshing that page does not record the result again. The leaderboard shows rank, name, and surname, and the last three results. It does not show email or birthday. An admin lists, adds, edits, and removes the other staff accounts in their own club. A new account needs a password. Changing a password later uses Forgot password, or the admin sets a new one when asked. The signed-in admin can edit their own account and cannot remove it. The club keeps one admin.

## Personal data

Email and birthday are required and stored as ciphertext, with one wrapped data key per member. The application key in credentials wraps that data key. It does not encrypt the fields itself. An email or birthday write locks the club row until that save commits, then locking-reads the member and the key. If the key is already gone, the write is refused and the blind index stays null. Delete destroys the key row and clears the blind index. It does not rewrite the ciphertext. A backup taken before the delete can still restore the data. This rollout does not add a key service. The member list and the leaderboard never read email or birthday. The edit form does. A result email reads the address only when the message is sent. The queued work names the result and the player. If the key is already gone, that player is skipped and the send is not tried again. A send that fails while the address can still be read is tried again, then kept as a failed send. It does not undo the result. A removed member's edit, update, or delete is a 404. A duplicate blind index or a lock wait on these actions is an error on the form or the flash, and nothing retries. Details are plan decision 5.

## How to verify

From the repo root, run `bin/rspec` for the specs you touched, then `bin/ci` at the end of a slice. `bin/ci` runs setup, RuboCop, bundler-audit, importmap audit, Brakeman with `--exit-on-warn`, and RSpec.

Sign-in, password reset, the leaderboard, the secretary member screens, the match form, and the admin staff screens exist. A secretary can download the ladder. When a slice changes screens, verify that flow in the browser.

## How we describe the work

Comments, commit messages, and pull request descriptions are for a person who knows the club and has not read the code. Write them the way you would tell a secretary what changed. Use the words the club already uses: member, ladder, rank, match, result, draw, secretary, viewer, admin.

The first sentence is what a person can now do, or what is now true. Then say what they see, and what stays the same when that matters. A rule that is easy to break still belongs in the note. Phrase it as what the club relies on.

```
# A player on one club's ladder.
# Adding them puts them last. Removing them keeps their name on old results
# and makes their email and birthday unreadable.
```

Leave class names, method names, file names, gem names, and slice numbers out of the sentence that carries the meaning. A reviewer who has never opened the Rails app should still be able to say whether the change matches the club's rules.

### Comments

A comment is present tense and talks about the club, not the implementation. One to three short sentences. The first is the outcome. Another is the rule a later edit must keep, when the code does not make that rule obvious.

Skip a comment that only restates the name of the method. When the behavior changes, change the comment in the same edit.

### Commits

The subject is one sentence about the change a person at the club would notice. Write the whole sentence. A label such as "member form" or "encrypt email" is not a subject.

```
A secretary can add a member, and that member starts at the bottom of the ladder
```

Add a body when the subject cannot carry the whole change. Say what is now true, what the person sees, and what did not change. Name the person and the screen.

```
The secretary fills in a name, an email, and a birthday. The new player
appears last. The email and birthday stay private, including after the
player leaves. Old results still show the name.

Ranks still move only when a result is recorded, or when someone joins
or leaves.
```

The body is the story. It is not a list of files.

### Pull requests

Open with the same story, long enough that someone can review the change without opening the code. Use short paragraphs, in this order:

1. What a person can do now, or what is now true, that was not true before.
2. What they see, including anything that looks the same and has to stay the same.
3. How you checked it, as who signed in, what they did, and what the ladder looked like afterwards. Name the commands you ran after that account, not in place of it.

```
A secretary can add, correct, and remove players in their own club.
A new player starts last. Removing a player closes the gap above them,
keeps their name on old results, and makes their email and birthday
unreadable. A viewer and an admin still cannot change the list.

Checked by signing in as the secretary and adding a player, editing
their name, and removing them. The ladder stayed in one sequence.
Two adds at the same moment still left one sequence. `bin/rspec` and
`bin/ci` passed.
```

## One slice, one branch, one PR

Each slice is its own branch and its own pull request, so it can be reviewed on its own. Use a normal branch off `main`. Do not stack branches, and do not commit a slice straight to `main`.

Start the branch before writing the slice. Name it for the slice, for example `slice-2-authentication`. Keep the branch to that slice. Record what passed in `docs/plan.md` on the same branch. Keep this file current when a decision or a writer changes. Do not paste the brainstorm back into either file.

When the user is happy with the slice, push the branch and open the PR against `main`. The PR is the review. Write the description with [How we describe the work](#how-we-describe-the-work). Do not merge it until they ask. The next slice starts from `main` after this one has merged.

## Long form, by section

- Ranking rules and why: brainstorm section 5
- Concurrency: brainstorm section 6, and plan decision 1
- Permissions: brainstorm section 8
- Security checklist: brainstorm section 9, closed in slice 7
- Slice order, Done checks, and what has passed: `docs/plan.md`
