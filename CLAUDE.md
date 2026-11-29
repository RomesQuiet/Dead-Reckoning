# Project memory for Claude (READ FIRST, UPDATE LAST)

These .md files are the project's memory across sessions and devices. At the end of every work session update: this file (if rules/state changed), `NEXT.md`, `ROADMAP.md` statuses, `PROJECT_SPEC.md` Decision Log, `ASSETS.md`, `IDEAS.md`. Then commit.

- Vision/constraints: `PROJECT_SPEC.md` (Sections 1-2 = confirmed facts; the rest = proposals).
- Plan of record: `ROADMAP.md` (milestones, "done when", the gate every milestone must pass).
- Resume point: `NEXT.md`.

## How we work (confirmed by the developer)
- **Claude builds everything** (scenes, scripts, data). The developer only reviews: Claude says what should be visible/how to test it, then the developer checks.
- Work milestone by milestone from `ROADMAP.md`, always checking what's next. Track progress in the app's task list.
- The developer does NOT open/edit Godot unless unavoidable. Claude edits `.tscn`/`.gd` as text and verifies via headless Godot + the visual probe.
- **Always check the physics**: any change to movement, collision or anything that moves gets a check in `tests/test_physics.gd` (or the relevant test). Checks must prove the rule (e.g. exact contact gap), not pass trivially.
- Developer pushes to GitHub via the GitHub Desktop app. Never ask for, type, or store credentials/tokens. Claude only makes local commits.
- Developer is a 9th-grade solo student, beginner, school first. Explain new concepts briefly in plain language.
- Ponytail mode (smallest complete change) is the default working style.

## Tech
- Engine: Godot 4.6.3 (`/Applications/Godot.app`), GDScript, renderer **Compatibility** (dev laptop: 2017 MacBook Pro, Intel i5, Iris Plus 640, macOS 13). FPS target ≥ 45 at 1280×720; currently ~100–138 (it throttles when hot).
- Run game:     `/Applications/Godot.app/Contents/MacOS/Godot --path .`
- Run tests:    `tests/run_all.sh` (headless, every `tests/test_*.gd`, 120 s timeout each)
- Visual probe: `Godot --path . --script tests/probe_visual.gd -- /abs/start.png [/abs/harbor.png]` (windowed: prints FPS, saves screenshots; view with Read)
- Tests extend `tests/test_base.gd`: override `run()`, use `await wait(frames)`, `check(ok, msg)`, `await remove_npcs(["KeepThisOne"])`.
- Layout: `src/sim` = pure logic (no nodes; preload with `const X := preload(...)`, no `class_name`); `src/view` = scenes/UI/VFX; `src/net` = later; `data/` = JSON (load with `src/sim/data.gd`); `tests/`.
- Characters: ONE script for every NPC, `src/view/npcs/character.gd` (+ `character.tscn`), configured by `data/npcs/<id>.json` (traits, stats, `reactions`, `dialogue`, `actions`). Decisions: `src/sim/brain.gd` scores `data/ai/*.json` actions against `sense()`. Memory: `src/sim/memory.gd` (opinion = sum of weights). Dialogue: `src/sim/dialogue.gd` + `data/dialogue/*.json`; UI `src/view/dialogue_box.gd` (pauses world, keys 1-4).
- Groups: `player`, `boat`, `npc` (all characters, punchable), `enemy` (= hostile RIGHT NOW, i.e. action attack_player), `dialogue_box`. Characters are leashed 15 units to home; world events reach characters within 25 via `call_group("npc", "witness", ...)`.
- Physics layers: 1 world · 2 player · 3 boats · 4 characters (enemies/NPCs). Masks: player 13 (world, boats, characters), boat 11 (world, player, characters), enemy 15 (all), camera spring arm 1.
- Water: visual wave shader `src/view/water.gdshader`; physics uses flat `WATER_LEVEL = -0.4` (player.gd); sea floor top at -1.2; boats locked to y = -0.3, world radius 190.
- Input: only use ACTIONS (see `src/view/input_setup.gd`), never raw keys.
- Lighting gotchas (Compatibility + toon): keep `specular_mode = 2` on matte materials, sun energy 0.7, sky ambient 0.25, no filmic tonemap (it washes out at default white).
- Export gotcha (M4.2): add `*.json` to export include filter or data files won't ship.
- Rules: data-driven (stats in `data/`), small steps, one system at a time, commit per milestone, no custom 3D modeling (spec Section 4).

## Current state
- Phase 0 done. Phase 0.5: M0.5.1–M0.5.4 and M0.5.6 (character interaction v0) built, awaiting developer review of what *should* happen in the character stories. Next: M0.5.5 tuning + engine checkpoint. See `NEXT.md`.
