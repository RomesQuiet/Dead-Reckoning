# Stutter brief (2026-12-25, for Opus 5.6)

## The report
Developer: "another bug of extreme stutter". Looks like **long freezes** (seconds), then normal.
Seen **after sailing or a sea fight**, and also at random / unsure.

## Evidence (from the 24 Dec play session; nothing was run or fixed)
Log: `%APPDATA%\Godot\app_userdata\Dead Reckoning\logs\godot2026-12-24T10.25.36.log` (no timestamps).
Copy it early: Godot rotates old logs away.

1. **Confirmed bug: `src/view/ambient_ships.gd:43`, 8,433 script errors.**
   `var node: Node3D = _nodes.get(t.id)` fails on a freed ship, so the `is_instance_valid` check on line 44
   is never reached. The dead entry stays, the error repeats every physics frame with a backtrace, and the loop
   stops there (later traffic ships are no longer updated). Fits "after sailing / a sea fight".
   Not proven to cause the freezes: ~60 printed errors a second should cost something, maybe not whole seconds.
2. **Real freezes happened:** 865 `KEY_EVENT_BUFFER_SIZE` errors (key input piling up while a frame never ends).
   They come BEFORE the first error of item 1, so item 1 does not explain them.
3. Just before those: cheat `coins 9999999999999999999999` (`cheats.gd:149`, too big for 64 bits).
   Order in the log only; no link shown. Check what happens to HUD/shops/AI talk with a huge coin count.
4. Second log (`godot.log`, later the same day): 106 x `swap_chain_resize ERR_CANT_CREATE` (Vulkan could not
   rebuild the window image; minimise/resize, or video memory running out).

## Already done before (don't redo)
`docs/reports/2026-12-16_overhaul.md` sections 11 and 14: living-sim and order bridges, shader warm-up, route
planning budget, and a ~25 s freeze caused by video memory running out (AI now `gpu_layers` 16, starts after load).
Dev PC: RX 5700 XT 8 GB; preset high, water high.

## Tools
- `tests/probe_hitch.gd` (windowed, prints every frame > 60 ms; `WHERE=city`), `tests/probe_perf_who.gd`.
- Use `POPULATION_MAX=1000000`. The probe does not sail or sink a ship: extend it for this.
- Video memory: `Get-Counter "\GPU Process Memory(*)\Dedicated Usage"`.

## Done looks like
1. A test that frees a traffic ship and shows no error and the rest still updating (`tests/test_traffic_ships.gd`), then the fix.
2. The freezes reproduced or measured (sail + sink a ship, then a long run) before changing anything else.
3. Slow frames before/after reported; the developer play-tests.

## RESULT (2026-12-25, Opus 5.6): causes found and fixed, waiting for the developer's play-test
All measured headless at idle priority while another game ran, so the absolute times are high; compare before with after.

| What froze the game | Before | After |
|---|---|---|
| Fast travel or `tp` to an island not seen yet: ~50 ground chunks built on the game's thread | 17-30 s | 0.4-0.9 s, behind the arrival screen |
| Ship routes (`sea_route.gd`, A* in GDScript on the game's thread, forgotten every 3 game hours) | up to 5.2 s a route, 0.7-1.8 s on nearing an island | on a worker thread, in C# (~22x faster, the same route in 120 of 120) |
| Coming near land faster than the ground loads: 9 chunks at once, at sea too | 3-5.7 s | nothing waits at sea; one chunk on land |
| Pirates landing: 40 chunks at once | not timed | they land once the ground is there |
| Freed ship in `ambient_ships.gd` | 8,433 script errors | fixed; the same mistake also in `world_gen.gd` (x3) and `door_swing.gd` |

- Voyage past 8 islands, 1M people (`tests/probe_voyage.gd`): worst frame 5,662 ms -> 197-340 ms.
- The 865 key errors: a held key fills that buffer in ~23 s, which is what a fast travel or `tp` cost. Likely, not proven.
- The `coins` cheat now stops at 10^12 (more wrapped round 64 bits). No link to the freeze was found.
- NOT checked: a real window (the developer was playing), so graphics card stalls and the arrival screen's look are
  unverified. `swap_chain_resize` errors: Windows logged its lock screen hanging during that session; video memory was
  also nearly full on this PC (desktop + recorder ~6 GB), so close recorders if freezes remain.
- Still open: frames of 100-340 ms while a new island loads (chunks being added, water refill).
