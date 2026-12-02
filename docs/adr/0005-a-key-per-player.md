# Each player has their own key

Accepted. Recorded 2 December 2026. This was already how the club works.

## Decision

Each player has their own key for email and birthday. The application key only wraps that key. It does not encrypt the email or the birthday itself. There is no external key service. Removing a player deletes their key. A backup taken before that delete can still restore the email and birthday.

## If this is undone

One shared key cannot be destroyed for a single player without making every player's email and birthday unreadable.
