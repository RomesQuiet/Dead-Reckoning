# Next (resume note)

- **Done (2026-11-29):**
  - Phase 0 ✅ and Phase 0.5 milestones M0.5.1–M0.5.4 built (see `ROADMAP.md`).
  - Physics: named layers, player↔boat↔enemy collisions, wading (half speed), swim-kick to climb out of water, boat loses speed on impact, boat locked to water height and world radius 190, fall-off respawn.
  - Look: toon materials, waving water shader with lighter crests, fog. FPS 100–138 on the 2017 MacBook.
  - Combat: punch (click/F, 20 dmg, hit-stop), dodge (right-click/Q, 0.25 s invulnerable dash), Brawler enemy (chases, turns yellow 0.5 s before punching, 100 hp, respawns after 4 s). One near the start, one on the far island. Stats in `data/abilities/punch.json`, `data/npcs/brawler.json`.
  - Tests: 28 checks across `test_movement`, `test_physics`, `test_combat` — all pass.
- **Awaiting developer review:** movement feel, camera, boat handling, whether fights feel fair (can you see the yellow warning in time and dodge it?), colours.
- **Next: M0.5.5** — tune from that feedback, then the engine checkpoint (stay on Godot?). Then Phase 1 starts with M1.1 (data layer + save/load).
- **Known limits:** capsules/boxes instead of models (M1.6); the punch "animation" is the yellow box poking forward; brawler AI is a hard-coded chase (Utility AI at M1.3); boat stats are exports; islands are cylinders; enemies can wade after you into the sea.
