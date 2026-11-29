# Project memory for Claude (READ FIRST, UPDATE LAST)

These .md files are the project's memory across sessions and devices. At the end of every work session update: this file (if rules/state changed), `NEXT.md`, `PROJECT_SPEC.md` Decision Log, `ASSETS.md`, `IDEAS.md`. Then commit.

Full vision/constraints: `PROJECT_SPEC.md` (Sections 1-2 = confirmed facts; the rest = proposals).

## How we work (confirmed by the developer)
- **Claude builds everything** (scenes, scripts, data). The developer only reviews: Claude says what should be visible/how to test it, then the developer checks.
- The developer does NOT open/edit Godot unless unavoidable. Claude edits `.tscn`/`.gd` as text and verifies via headless Godot.
- Developer pushes to GitHub via the GitHub Desktop app (no tokens in terminal; never ask for or store credentials). Claude only makes local commits.
- Developer is a 9th-grade solo student, beginner, school first. Explain new concepts briefly in plain language.

## Tech
- Engine: Godot 4.6.3 (`/Applications/Godot.app`), GDScript, renderer **Compatibility** (dev laptop: 2017 MacBook Pro, Intel i5, integrated graphics, macOS 13).
- Run game:  `/Applications/Godot.app/Contents/MacOS/Godot --path .`
- Run test:  `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script tests/smoke_movement.gd`
- Layout: `src/sim` = pure logic (no scene nodes, testable); `src/view` = scenes/UI/VFX; `src/net` = later; `data/` = JSON for abilities, factions, NPCs, dialogue, quests; `tests/` = headless tests.
- Input: only use ACTIONS (see `src/view/input_setup.gd`), never raw keys.
- Rules: data-driven (no hardcoded stats), small steps, one system at a time, commit often, no custom 3D modeling (see spec Section 4).

## Current state
- Phase 0 (setup). Done: project + git + GitHub link, third-person player (walk/run/jump, orbit camera), test arena, smoke test. See `NEXT.md`.
