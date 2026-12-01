# Chess Club Administration App: Brainstorm

_A personal Rails project for keeping Ruby and Rails skills sharp._

_Last updated: 27 November 2026._

---

## 1. Goals

- Build a small but well-engineered app: simple scope, senior-level execution.
- Follow DHH / vanilla Rails principles: majestic monolith, rich models, Hotwire, few dependencies.
- Practise security, authentication and role-based authorisation properly.
- Design so it _could_ scale later, without over-engineering now.

## 2. The brief (summary)

- **Members:** create, show, update and delete. Fields: name and surname, email, birthday, number of club games played, current rank.
- **Ranking:** ranks run from 1 (top) to n (bottom). New members start last.
- **Matches:** record a match between two members and update ranks by the rules in section 5. The original upset example is kept: 10th vs 16th, underdog wins, finishes at 11th and 13th.
- **Leaderboard:** a view for the club.

## 3. Stack

| Area | Choice | Notes |
|---|---|---|
| Framework | Latest Rails 8 | `rails new chess_club_administration -d mysql -T` |
| Database | MySQL 8.0 | Stay on 8.0. Do not move to 8.4 for this project |
| Frontend | Hotwire (Turbo and Stimulus) with Importmap | Server-rendered HTML, no SPA |
| Cache | Solid Cache | Solid stack only. No Redis |
| Background jobs | Solid Queue | Solid stack only. No Redis |
| Real-time | Turbo Streams over Action Cable | Solid Cable |
| Testing | RSpec | Added after `rails new` with `rspec-rails` |
| Deployment | Kamal (later) | Ships with Rails 8 |

## 4. Domain model ideas

- **Club:** a container for everything. Gives multi-tenancy for free and acts as the ranking lock.
- **Member:** a chess player in the club, with a rank.
- **User:** a staff account that logs in. Kept separate from Member. Members do not log in.
- **Match:** an immutable record holding both players, the result, and each player's rank before and after.
  - Gives an audit trail ("why did I drop?")
  - Allows replaying or recomputing rankings
  - `games_played` can be derived from matches, for example as a counter cache

### Ranking as list operations

Treat the leaderboard as an ordered list: remove a player at position X, insert at position Y, and shift everyone in between.

| Event | Operation |
|---|---|
| Draw, gap of 1 | No change |
| Draw, gap greater than 1 | Underdog moves up one. The player they pass moves down one. The favourite stays, unless they were the player passed |
| Underdog wins, gap of 1 to 4 | Underdog is inserted at the favourite's rank. The favourite drops one, and everyone who was between them shifts down one |
| Underdog wins, gap of 5 or more | Favourite moves down one. Underdog then moves up `floor(gap / 2)` places from their original rank. Each player they pass moves down one. The favourite stays above them |
| Favourite wins | No change |
| New member | Appended at `n + 1`, however strong they are |
| Deleted member | Gap closed, everyone below moves up one |

## 5. Ranking rules (decided)

The favourite is the higher-ranked player. The underdog is the lower-ranked one. The gap is how many places apart they are: 10th and 11th is a gap of 1, 10th and 16th is a gap of 6.

The original upset rule is unchanged for a wide gap. If the lower-ranked player beats a higher-ranked player, the higher-ranked player moves one rank down, and the lower-ranked player moves up by half the difference between their original ranks. Half of an odd gap rounds down with `floor`. The given example: 10th and 16th, underdog wins, the first player moves to 11th and the other moves up `(16 - 10) / 2 = 3` places, to 13th.

That sentence does not say what a draw does, what a favourite win does, or what happens when half a place would round down to zero. Two published ladders cover those cases. Both are adjusted to this club.

**GameKnot ladder.** An underdog win moves the winner up half the distance between the two ranks, and the loser moves down one. Neighbours swap, because half of one place rounds down to zero and a win still has to change the order. A draw moves the lower player up one, and an adjacent draw changes nothing. [GameKnot ladder rules](https://gameknot.com/ladder.pl).

This ladder keeps that half-gap close for a gap of 5 or more, and rounds the half down with `floor`. The favourite still drops one, as in the original example. GameKnot also moves both players when the favourite wins. Here a favourite win leaves the board unchanged, which matches the original brief and the Bracknell ladder.

**Bracknell Chess Club ladder.** A player may challenge one, two, three, or four places above them. If the lower player wins, they take the higher player's seat and the higher player drops one. If the higher player wins, nobody moves. [Bracknell Chess Club ladder rules](https://bracknellchessclub.co.uk/2025/08/30/chess-ladder-rules/).

This ladder uses that jump for a gap of 1, 2, 3, or 4, whether or not a formal challenge was issued. A gap of 5 or more stays on the half-gap rule, so one win from far below cannot take the favourite's seat. Bracknell's draw places the lower player on the rung directly under the favourite. Here a draw moves the underdog up one place only, and an adjacent draw changes nothing.

The jump is there for fairness. Neighbours already swap, so the favourite drops exactly one. Apply the half-gap rule to a gap of 2 and the favourite drops two: 10th and 12th finish with the old 11th at 10th, the underdog at 11th, and the favourite at 12th. The player who sat just below the favourite gains a rank. That promotion makes sense only when the favourite loses to someone low enough to show they were weaker than the players directly under them. An underdog within four places is close, so they take the favourite's rank, the favourite drops one, and the players between them shift down. Those players shift down because someone near their own rank has shown they are better. From a gap of 5 upward the half-gap rule stands, and the player just below the favourite does gain that rank.

| Result | How far apart | What happens |
|---|---|---|
| Draw | Gap of 1 | Nobody moves |
| Draw | Gap of 2 or more | The underdog moves up one place. The favourite stays |
| Favourite wins | Any gap | Nobody moves |
| Underdog wins | Gap of 1, 2, 3, or 4 | The underdog jumps to the favourite's rank. The favourite drops one. Everyone between them shifts down one |
| Underdog wins | Gap of 5 or more | The favourite drops one. The underdog moves up `floor(gap / 2)` places from their original rank. Players they pass shift down one |

Worked boards. Players are named by their starting rank.

| Match | Result | Board afterwards |
|---|---|---|
| 10 vs 11 | Draw | Unchanged |
| 10 vs 13 | Draw | 13 moves to 12. The player who was 12 moves to 13. 10 stays |
| 10 vs 11 | Underdog wins | Swap. Underdog 10, favourite 11 |
| 10 vs 12 | Underdog wins | Underdog 10, favourite 11. The player who was 11 moves to 12 |
| 10 vs 14 | Underdog wins | Jump. Underdog 10, favourite 11. The players who were 11, 12, and 13 move to 12, 13, and 14 |
| 10 vs 15 | Underdog wins | `floor(5 / 2) = 2`. Favourite 11, underdog 13 |
| 10 vs 16 | Underdog wins | `(16 - 10) / 2 = 3`. Favourite 11, underdog 13 |

The 10 vs 16 row is the original example. The player who was 11th finishes 10th, which is the promotion that a loss to someone that low justifies. The 10 vs 12 and 10 vs 14 rows are close jumps: the favourite drops one, and the players between them shift down. The 10 vs 15 row is the first gap that only closes, and it rounds down.

New members always start at the bottom of the ladder, however strong they really are. Admins cannot set a rank. Rank changes only when a match is recorded, or when adding or removing a member closes a gap. Two results entered at once are ordered inside the app. See section 6.

## 6. Concurrency

- Two results entered at once could produce duplicate or missing ranks.
- The app sorts those races itself. Admins do not repair the board by hand.
- Wrap every rank change in a transaction and take one lock, for example `club.with_lock { ... }`.
- MySQL has no deferrable unique constraints, so a unique index on `(club_id, rank)` clashes with shifting. Options:
  - Rely on the lock, plus a periodic integrity check job.
  - Shift in two passes using temporary values.
- Write a spec that records matches from several threads and checks the board stays valid.

## 7. Authentication

- Use Rails 8's built-in generator: `bin/rails generate authentication`.
- Gives sessions, `has_secure_password` and password resets, with no Devise.
- Add `rate_limit` on the sessions controller.
- Members do not get accounts. Recent results are public via the dropdown in section 11.

## 8. Authorisation

- A `role` enum on User, for example `viewer`, `secretary` and `admin`.
- Intention-revealing methods such as `user.can_record_matches?`.
- Controller `before_action` guards in an `Authorization` concern.
- Extract Pundit only if the rules get complicated.

### Permissions

| Action | Viewer | Secretary | Admin |
|---|---|---|---|
| View leaderboard | Y | Y | Y |
| Create or edit members | N | Y | N |
| Record matches | N | Y | N |
| Delete members | N | Y | N |
| Manage users and roles | N | N | Y |

## 9. Security checklist

- [x] Strong params; `rank` never mass-assignable
- [x] Email and birthday are stored as ciphertext. An active member can be read back. After the key is removed, they cannot.
- [x] Brakeman and bundler-audit in CI
- [x] CSRF protection and the Rails content security policy
- [x] No public page. A visitor and the leaderboard do not link to a member or a match id.

## 10. Background job ideas

- Email both players after a match with their rank changes.
- Nightly ranking integrity check.
- Leaderboard export, for example CSV.

## 11. Leaderboard

- Live updates with Turbo Streams broadcast from Match (`after_create_commit`), which would suit a club TV screen.
- Fragment caching keyed on the club's `updated_at`.
- A dropdown shows the last three match results. Members do not log in to see them.

## 12. Testing plan (RSpec)

- **Model specs:** the ranking rules in section 5, written as table-driven examples. Include 10 vs 16 ending at 11 and 13, a gap of 4 jumping to the favourite's seat, a gap of 5 using `floor(5 / 2) = 2`, an adjacent swap, an adjacent draw with no movement, and a favourite win with no movement.
- **Request specs:** each role against each action.
- **System specs:** recording a match and seeing the leaderboard update (needs Capybara and Selenium).
- **Fixtures or factories:** try fixtures, DHH's preference, to form your own opinion.

## 13. Designing for scale later

1. A Club model from day one.
2. Immutable match history, which opens the door to Elo, seasons or statistics.
3. Ranking logic isolated and heavily specced.
4. Kamal for deployment when ready.

## 14. Future feature ideas

- Rank history chart per member
- Seasons or ladder resets
- Elo rating alongside the positional rank

## 15. Decisions

- **Ranking:** section 5. Wide upsets follow the original half-gap rule, the same close used by the GameKnot ladder, with `floor`. A gap of 4 or less uses the Bracknell jump: the underdog takes the favourite's seat and the favourite drops one. Draws and favourite wins are adjusted for this club. 10th vs 16th still finishes at 11th and 13th.
- **Member login:** members do not log in. A dropdown shows the last three match results.
- **Jobs and Cable:** Solid stack only. No Redis.
- **Tenancy:** multi-club from the start.
- **Roles and permissions:** the grid in section 8.
- **MySQL:** stay on 8.0.

## 16. Next steps

1. Run `rails new` with the chosen flags and add RSpec.
2. Generate authentication.
3. Sketch the schema: Club, Member, User, Match.
4. Write the ranking specs first, then implement `Match#record!`.
