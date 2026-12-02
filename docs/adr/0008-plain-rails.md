# Plain Rails, on MySQL 8.0

Accepted. Recorded 2 December 2026. This was already how the club works.

## Decision

Behaviour sits on the club, the player, or the result that already owns it. There is no service layer, no form object, and no separate place whose only job is to hide those. Cache, jobs, and the live board use Solid Cache, Solid Queue, and Solid Cable. Redis is not part of this app. Staff sign in through the authentication that comes with the framework. Devise is not used. The database is MySQL 8.0. MySQL 8.4 is not used.

## If this is undone

A service with one caller is debt the club does not need. Redis, Devise, or MySQL 8.4 would be a different stack than the one this app runs.
