# Next (resume note)

## 0.40.0-alpha: in work on branch laws/v039, NOT in the game folder yet
- Built and joined: the 13 laws (ADR-023), new menus and map, quest log, asking the way. 152 of 159 tests pass.
- DONE: 82 of the 83 breaks of the second law check (docs/reports/2027-01-01_law_check.md). All tests pass (test_orders sometimes not).
- NEXT, in this order: speed against 0.39.0 (PRESET=low, 1M people, back to back), a look on screen (tests/probe_menus.gd, a fight and a surrender, boarding, loads at the dock, a balcony), version 0.40.0-alpha (project.godot, docs/VERSIONS.md, tag), merge into main and the game folder, build there, tests/test_built.gd there.
- Smaller gaps for later: docs/notes/open_gaps.md.

## 0.39.0-alpha (2027-01-01): try this
- Walk the start village: paving stones, gardens behind houses, barrels and crates at the walls, the wood round it. Then a city, a desert, a jungle.
- Rain: the ground only gets a little darker, no mirror.
- OPEN: boats on foot (parked, see CLAUDE.md), walls of houses could still be richer, about 3 ms a frame dearer in the start village.

## 2026-12-30, 0.36 to 0.38 + the tour: try this
- Hold a sabre, a musket, a pike, an axe: each has its own grip. Look at soldiers too.
- Get on a roof while somebody is after you: they climb up. Go down: they climb down.
- Look at sand, gravel and rock at your feet, low sun.
- Open `docs/tour_0.38.0/index.html`.
- OPEN: new clips (starts, stops, stairs), giving things away, depth on grass, `test_orders` fails half the time (0.36 too), speed while a big town loads.

## 0.35.0-alpha (2026-12-30): try this
- Board a ship, be boarded, win: who swings, who goes over the side. NOT seen in a film; the lag he feels is NOT measured yet (probe_smooth ASHORE=1, boarding: spans).
- Bag page: Drop, Drop all, One slot forward. Drops lie there (player.dropped, src/view/drops.gd); nobody else picks them up yet.
- Ground parallax within 20 m (terrain.gdshader), local contrast (post.gdshader). Walls still have none.

## 0.34.0-alpha (2026-12-30): try this
- Walk, stop, turn round, go round corners: do soles still slide? (ONLY=feet dotnet run --project csharp/SimTests: a walk 20 -> 7 cm/s, a stroll 33 -> 21, a run 62 -> 23, starts and stops 40 -> 29.)
- NEXT: starts and stops and the stroll are the weakest; the lock is off in fights, sideways steps and crouching (knees popped); no slope or stair clips. Not seen in a film yet.
- His list of inventory and movement bugs is not known: ask.

## 0.33.1-alpha (2026-12-30): try this
- Air per kind of island (`ambience_view.gd` AIR), smoke that leans with the wind, mist 4:30-8:24 (still faint in pictures: judge it), butterflies, moths.
- Movement measured (tests/probe_wrong_moves.gd): 0.3% of steps in the street don't match the legs, 0.07% on deck. Sailors on OTHER ships and fights were not measured: do that next.
- Correction: the biggest town runs at 92-96 fps on High once it has loaded (54-60 while it still loads); the "59 settled" below was a noisy run.
- NEXT: new animation clips are what AAA movement needs (starts, stops, turns on slopes, stairs); then the loading phase of big towns.

## 0.33.0-alpha (2026-12-30): try this
- The world is made anew (BUILDER 16): an older save brings only YOU, back at the start.
- Settings > Graphics: preset Ultra (post_fx ultra: SSIL, SSR full size, finer fog), "Upscaling (AMD FSR)".
- Measured 1080p, 1M people, his card: High start 118-130 fps, biggest town 59; Ultra 57-85 and 43. The biggest town was ~85 before it grew.
- NEXT: that town's cost (process 22 ms); the rest of the animation hunt (only deck walking, crew posts, sailors on other ships and squads in the fountain were done); ambience.

Older: docs/reports/next_history.md
