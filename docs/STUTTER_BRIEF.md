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
