# Next (resume note)
- Done (2026-11-29):
  - Phase 0: Godot project, git, GitHub linked; third-person player (WASD, Shift run, Space jump, mouse orbit camera, controller).
  - Phase 0.5 toy #1 (first cut): sea (water plane + shallow sea floor you can wade on), StartIsland (green, r=30) + FarIsland (sand, r=20, 110 units north), boat on the north shore. E = board/leave; aboard W/S throttle, A/D steer.
  - Headless test `tests/smoke_movement.gd`: walk, jump, board, sail, leave — all pass.
- Awaiting: developer's visual review (movement feel, camera, boat handling, FPS on the 2017 MacBook).
- Next candidates, in order:
  1. Tune feel from review feedback.
  2. Stylized look: toon shading, waving water shader, fog/horizon (watch FPS).
  3. Phase 0.5 toy #2: tiny arena fight (1 enemy, attack/dodge) — first combat feel test.
  4. Then Phase 1 vertical slice planning (spec Section 3.E).
- Known limits: boat stats are exports (move to data/ when >1 boat); leaving the boat in open sea drops you in shallow water (wade/jump back onto island); islands are plain cylinders.
