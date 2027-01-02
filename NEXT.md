# Next (resume note)

## 0.40.7-alpha (2027-01-02): hotfix
- Fire a gun, break something, block a blow: smoke is ragged and dark at night, splinters are solid, sparks are streaks. The white balls far off (4x smoothing) are gone.

## 0.40.6-alpha (2027-01-02)
- The title screen: a video of the evening sea, the view stays still. Look at it for half a minute.

## 0.40.5-alpha (2027-01-02): hotfix
- Look at the things beside houses on a hill street: they stand on the ground. Talk to somebody at home, then ask them to take you somewhere: they come out. "Where is X?" then "take me there" works.
- Fast travel brings the whole crew on the island (Settings > Game to turn off). The hours are lived: wages, food, markets, people. Ships move on too: out of your sight they are placed where those hours put them, in your sight they hurry there.
- Open: tests/test_known fails "there they lie, in their bed" with an error in world_gen._despawn (without these changes too).

## 0.40.4-alpha (2027-01-02)
- Look at the weapon slots (bottom of the screen) and the flags on ships. Icons were never seen in a window.

## 0.40.3-alpha (2027-01-02): hotfix
- Die: red screen, then your saves. Talk to a Marine. Look at windows at night (not seen in a window yet). The quest ring is on the map (Tab).
- Open: "people become not-a-number" in a game log, cause unknown; they are now put back home and logged ("became not-a-number"). The same log shows the graphics card running out of memory on a picture setting. test_order_extras "squad walks together" fails (without the Marine change too).

## 0.40.2-alpha (2027-01-02): hotfix
- Settings > Graphics: change the preset, the rows below follow at once.

## 0.40.1-alpha (2027-01-02): hotfix
- Close the game and the Godot window, open again, play with FSR 2 in a big window. Not tried on the graphics card yet.

## 0.40.0-alpha (2027-01-01): try this
- Old saves bring only YOU, back at the start (world builder 17).
- Tab = the game menu (map, quests, bag, character, crew, prices, fame), Esc = settings. On the map hold the right button on a sign for 1.5 s to travel.
- Fight somebody: they give in on their knees (E). Keep hitting and they die, for good. So can you.
- Hit things with a warhammer, throw a grenade at a stall. It stays broken.
- Buy cargo from a trader: people carry it down to your ship.
- Ask anybody "where is ...?" and "who is ...?". Quests show an area to search.
- Walk a big town: it climbs to a monument nobody else has.
- Speed on LOW, 1080p, a million people, against 0.39.0: start 144 to 170 fps (117 to 162), biggest town 151 to 165 once loaded (117), but only 46 in the first seconds after you arrive there (95).
- NEXT: those first seconds in a big town; gamepad buttons (crew orders, map layers, search, ruler, quick pause: ask which); docs/notes/open_gaps.md; boats on foot (parked, see the note in 0.39).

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
