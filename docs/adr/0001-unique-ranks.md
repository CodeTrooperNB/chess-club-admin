# Unique ranks, the club lock, and two writes

Accepted. Recorded 2 December 2026. This was already how the club works.

## Decision

Every rank change holds the club until it finishes. Players still on the ladder have unique ranks inside that club. A move is two writes: the players who are moving are set aside, then written onto their new ranks.

## If this is undone

One write can clash with a rank that is still taken, and the result fails. Dropping unique ranks would let two players sit on the same rung. The nightly check reports a broken ladder and does not repair it.
