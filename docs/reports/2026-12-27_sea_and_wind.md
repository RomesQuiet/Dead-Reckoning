# 1.13.0-alpha: a sea that follows the wind (2026-12-27)

**What changed**
- **Sea:** eight waves whose length and height follow the wind (ADR-019). Near land they are simulated: they slow down, break white, run up the sand and drain back, leaving it wet. Small waves come from a real wind spectrum; gusts run over the water as dark patches; foam is a lace that drifts with the water.
- **People in it:** surf pushes whoever stands in it (0.8 m deep: up to 1.7 m/s measured), a big breaker takes their legs. Somebody who falls in swims to the nearest land (they used to float on the spot).
- **Spray:** one set of particles for waves on rocks, crests in a wind, bows, feet, swimmers, falls and cannonballs.
- **Light:** warmer sun, bluer shade, clearer air, less dark corners; rain clouds have a body.
- **Moving:** at a run you go over fences, barrels and low walls, and so do people who flee or chase. A patrol waits for a man who is held up.
- **Speed:** people you can't see take longer, rarer steps.

**Measured** (a million people, RX 5700 XT, 1.12.0 and 1.13.0 in turns, the PC busier than on earlier days, so only compare within the table)

| Frames a second | 1.12.0 | 1.13.0 |
|---|---|---|
| Low 1280x720, start, standing (1 run / 3 runs) | 87 | 91, 99, 102 |
| Low, start, walking | 103 | 118, 120, 118 |
| Low, biggest town, standing | 87 | 95, 79, 101 |
| Low, biggest town, settled | 99 | 100, 100, 114 |
| High 1920x1080, start, standing / walking | 64 / 82 | 65 / 86 |
| High, biggest town, settled | 64 | 66 |

People's scripts, headless: 3.3 -> 2.3 ms a step in the biggest town, 2.8 -> 1.7 ms at the start (about 30 to 40% less). The start town on Low gained about 15%; the biggest town and High barely more than the noise.

**Tried and dropped:** Godot's separate drawing thread (freezes of 2 s), foam streaks along the wind (looked like scratches).

**Tests:** every test was run; new: test_surf and SimTests `Beach`. test_order_extras "walks its round together" still fails now and then (1 run in 5 at the end; 2 in 4 before the leader waited). test_worldgen needs 270 s.

**Not checked:** the vault and being knocked over by a wave were tested in numbers, not looked at; night and rain on the new water were not looked at.
