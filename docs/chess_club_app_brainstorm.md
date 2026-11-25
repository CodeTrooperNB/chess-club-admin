# Chess Club Administration App: Brainstorm

_A personal Rails project for keeping Ruby and Rails skills sharp._

_Last updated: 25 November 2026._

---

## 1. Goals

- Build a small but well-engineered app: simple scope, senior-level execution.
- Follow DHH / vanilla Rails principles: majestic monolith, rich models, Hotwire, few dependencies.
- Practise security, authentication and role-based authorisation properly.
- Design so it _could_ scale later, without over-engineering now.

## 2. The brief (summary)

- **Members:** create, show, update and delete. Fields: name and surname, email, birthday, number of club games played, current rank.
- **Ranking:** ranks run from 1 (top) to n (bottom). New members start last.
- **Matches:** record a match between two members and update ranks by these rules:
  - Higher-ranked player wins: no change.
  - Draw: the lower-ranked player moves up one, unless the players are adjacent.
  - Lower-ranked player wins: the higher-ranked player drops one place, and the winner moves up by half the rank difference (10 vs 16 gives 11 and 13).
- **Leaderboard:** a view for the club.

## 3. Stack

| Area | Choice | Notes |
|---|---|---|
| Framework | Latest Rails 8 | `rails new chess_club_administration -d mysql -T` |
| Database | MySQL | Docker image currently `mysql:8.0`; consider moving to `mysql:8.4` (LTS) since 8.0 is end of life |
| Frontend | Hotwire (Turbo and Stimulus) with Importmap | Server-rendered HTML, no SPA |
| Background jobs | Solid Queue, or Sidekiq with Redis | Solid stack works on MySQL 8+; Redis is optional, mainly for learning |
| Real-time | Turbo Streams over Action Cable | Solid Cable or Redis |
| Testing | RSpec | Added after `rails new` with `rspec-rails` |
| Deployment | Kamal (later) | Ships with Rails 8 |

## 4. Domain model ideas

- **Club:** a container for everything. Gives multi-tenancy for free and acts as the ranking lock.
- **Member:** a chess player in the club, with a rank.
- **User:** someone who logs in. Kept separate from Member, with an optional link later.
- **Match:** an immutable record holding both players, the result, and each player's rank before and after.
  - Gives an audit trail ("why did I drop?")
  - Allows replaying or recomputing rankings
  - `games_played` can be derived from matches, for example as a counter cache

### Ranking as list operations

Treat the leaderboard as an ordered list: remove a player at position X, insert at position Y, and shift everyone in between.

| Event | Operation |
|---|---|
| Draw | Lower player swaps with the player directly above |
| Upset | Winner reinserted at `lower - (diff / 2)`, loser shifted down one |
| New member | Appended at `n + 1` |
| Deleted member | Gap closed, everyone below moves up one |

## 5. Open questions on the ranking rules

- [ ] Odd differences: for 10 vs 15, does the winner move 2 or 3 places (floor or round)?
- [ ] Displaced players: confirm the exact final board for the 10 vs 16 example.
- [ ] Small gaps: how do the loser's and winner's moves interact for 10 vs 12?
- [ ] Should admins be able to set a rank manually? If so, how do others shift?

## 6. Concurrency

- Two results entered at once could produce duplicate or missing ranks.
- Wrap every rank change in a transaction and take one lock, for example `club.with_lock { ... }`.
- MySQL has no deferrable unique constraints, so a unique index on `(club_id, rank)` clashes with shifting. Options:
  - Rely on the lock, plus a periodic integrity check job.
  - Shift in two passes using temporary values.
- Write a spec that records matches from several threads and checks the board stays valid.

## 7. Authentication

- Use Rails 8's built-in generator: `bin/rails generate authentication`.
- Gives sessions, `has_secure_password` and password resets, with no Devise.
- Add `rate_limit` on the sessions controller.

## 8. Authorisation

- A `role` enum on User, for example `viewer`, `secretary` and `admin`.
- Intention-revealing methods such as `user.can_record_matches?`.
- Controller `before_action` guards in an `Authorization` concern.
- Extract Pundit only if the rules get complicated.

### Possible permissions (to decide)

| Action | Viewer | Secretary | Admin |
|---|---|---|---|
| View leaderboard | ? | ? | ? |
| Create or edit members | ? | ? | ? |
| Record matches | ? | ? | ? |
| Delete members | ? | ? | ? |
| Manage users and roles | ? | ? | ? |

## 9. Security checklist

- [ ] Strong params; `rank` never mass-assignable
- [ ] Active Record Encryption for email and birthday
- [ ] Brakeman and bundler-audit in CI
- [ ] CSRF protection and Content Security Policy (mostly Rails defaults)
- [ ] Avoid exposing sequential IDs if a public view is added

## 10. Background job ideas

- Email both players after a match with their rank changes.
- Nightly ranking integrity check.
- Leaderboard export, for example CSV.

## 11. Leaderboard

- Live updates with Turbo Streams broadcast from Match (`after_create_commit`), which would suit a club TV screen.
- Fragment caching keyed on the club's `updated_at`.

## 12. Testing plan (RSpec)

- **Model specs:** the ranking rules, written as table-driven examples.
- **Request specs:** each role against each action.
- **System specs:** recording a match and seeing the leaderboard update (needs Capybara and Selenium).
- **Fixtures or factories:** try fixtures, DHH's preference, to form your own opinion.

## 13. Designing for scale later

1. A Club model from day one.
2. Immutable match history, which opens the door to Elo, seasons or statistics.
3. Ranking logic isolated and heavily specced.
4. Kamal for deployment when ready.

## 14. Future feature ideas

- Members logging in to see their own match history
- Rank history chart per member
- Seasons or ladder resets
- Elo rating alongside the positional rank
- Multiple clubs

## 15. Decisions still to make

- [ ] Rounding rule for odd rank differences
- [ ] Can members log in, or is the app admin-only?
- [ ] Redis for learning, or Solid stack only?
- [ ] One club or multi-club from the start?
- [ ] Final list of roles and permissions
- [ ] Stay on MySQL 8.0 or move to 8.4

## 16. Next steps

1. Run `rails new` with the chosen flags and add RSpec.
2. Generate authentication.
3. Sketch the schema: Club, Member, User, Match.
4. Write the ranking specs first, then implement `Match#record!`.
