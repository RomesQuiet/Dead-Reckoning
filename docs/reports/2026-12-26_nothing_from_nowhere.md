# 1.6.0-alpha: nothing from nowhere (2026-12-26)

## The world
Before, a sunk ship was made again days later, crews had no money, recruits and officers came out of nothing. Now (ADR-009) one step a game day keeps the books of
ships, yards, purses and people over the islands' own stores. A year of a test world (300,000 people), then its boats sunk and its timber taken:

| | start | after a year | boats sunk, no timber, 40 days | timber back, 200 days |
|---|---|---|---|---|
| boats | 2,428 | 3,954 | 1,160 -> 1,200 | 3,243 |
| timber price | 82 | 32 | 400 | 32 |

Empty the world and it stays empty. Cost: 7-9 ms once a game day (24 real minutes) for 6,700 crews; nothing per frame.

## What people carry
Raids, stolen ships, lost cargoes, shelled houses and sunk boats are remembered on their island for 40 days. Some of its people are the victims: they lost a thing or somebody, they say so,
and the quest they ask of you is about the very crew that did it (get it back, bring somebody home, make them pay, find out who; now and then the victim was not so innocent).
Beat that crew and the others hear of it. When it was you, they know that too, and there is a way to make it right.

## Bugs found on the way
- **Since 1.5.2 no ship of the world could hit anything**: each ball stopped in the solid side of the ship that fired it. Fixed here and in the 1.5.2 folder.
- A stone band ran across the bottom of every doorway; stone courses, rails and whole stone ground floors ran across the doors and windows of about half the houses.
- Floors and ceilings ended in the same plane as the walls' outer face and flickered. Flat roofs had two rows of beam ends. Wings were dressed in another style than their house. Corner stones cut through shutters.
- Doors forgot once a second that somebody stood there, opened too late for a runner, and swung through whoever came out.
- Just after take-off the knees folded to 167 degrees and the hip to 147: now 97 at most in the air, at a sprint, nearly straight at the push.

## Not seen in a game window
The graphics card was in use by another game all day. Shapes (yard, houses, leap) were drawn on the processor; everything else is tested without a picture. No frame rates were measured.
