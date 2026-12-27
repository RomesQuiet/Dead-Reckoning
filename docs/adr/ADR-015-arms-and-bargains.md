# ADR-015: arms, aim, bargains and thefts that are found out
Status: accepted (2026-12-27, developer's play-test of 1.10.0)

**Context.** Guns hit whoever stood roughly in line, whatever the player aimed at. There were eight weapons. Strong people were only
tougher. The AI answered bargains in its own words, so a "fine" could lead to nothing. Nobody noticed a theft.

**Decision.**
- A ball leaves inside the ring on the screen and hits the first thing on that line. Steadiness, pace and the gun decide the ring.
- Every weapon is one row in data/items.json; four makes multiply it. Traders show a changing part of it. The fallen can be relieved of theirs.
- From Veteran up people know one to four techniques, each announced by its name and a red glint, each with a way to escape it.
- In a bargain the game reads plain words itself. The AI may still say WHAT was asked, never what was agreed.
- A theft is a record (whom, where, who saw). The owner learns of it when they could, reports it, and only a witness gives a name.

**Options left out.** Weapon wear and repair (one more bar to watch), random loot stats (no real maker behind them).

**Consequences.** Shooting takes skill and is weaker from the hip. Bargain lines are less varied than the AI's, but true.
