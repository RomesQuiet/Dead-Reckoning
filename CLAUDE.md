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
- **Performance targets (developer, 2026-11-29):** the Mac is only for development. "Good" = the **median Steam PC** (Nov 2026 survey: 8 cores, 16 GB RAM, 8 GB VRAM, RTX 3060/4060 class, 1080p). "Must still run well" = a **low-end gaming PC** (Fortnite-class: 4 cores, 8 GB RAM, 2-4 GB VRAM). Nothing (AI included) may lock that PC out. The dev Mac ≈ low-end PC, so "runs on the Mac" is the low-end proxy.
- Run game:     `/Applications/Godot.app/Contents/MacOS/Godot --path .`
- Run tests:    `tests/run_all.sh` (headless, every `tests/test_*.gd`, 120 s timeout each)
- Visual probe: `Godot --path . --script tests/probe_visual.gd -- /abs/start.png [/abs/harbor.png]` (windowed: prints FPS, saves screenshots; view with Read)
- Talk probe: `Godot --path . --script tests/probe_talk.gd -- /abs/talk.png "what you type" [seconds before typing]` (windowed: types to Mira via the real box, prints reply + time, screenshot)
- Tests extend `tests/test_base.gd`: override `run()`, use `await wait(frames)`, `check(ok, msg)`, `await remove_npcs(["KeepThisOne"])`.
- Layout: `src/sim` = pure logic (no nodes; preload with `const X := preload(...)`, no `class_name`); `src/view` = scenes/UI/VFX; `src/net` = later; `data/` = JSON (load with `src/sim/data.gd`); `tests/`.
- Characters: ONE script for every NPC, `src/view/npcs/character.gd` (+ `character.tscn`), configured by `data/npcs/<id>.json` (traits, stats, `reactions`, `dialogue`, `actions`). Decisions: `src/sim/brain.gd` scores `data/ai/*.json` actions against `sense()`. Memory: `src/sim/memory.gd` (opinion = sum of weights). Dialogue: `src/sim/dialogue.gd` + `data/dialogue/*.json`; UI `src/view/dialogue_box.gd` (pauses world, keys 1-4).
- **AI talk (local LLM)**: autoload `Llm` (`src/view/llm.gd`) starts llama-server (`llm/bin/mac-x64/` CPU build, `llm/bin/win-x64/` Vulkan GPU build) on 127.0.0.1:8089 (not in headless runs; tests call `start()`). Tiers (`src/sim/llm_setup.gd`): "high" = Qwen3.5-2B (≥12 GB RAM and ≥8 threads, e.g. median Steam PC), "low" = Qwen3.5-0.8B (low-end PCs, the Mac); `"quality"` auto|low|high|off. Threads = half the logical cores (2..8); `--fit-target 2048` keeps 2 GB VRAM free for the game. The AI only computes while a conversation is open (world paused) → never costs gameplay FPS. Settings + global orders (rules, memory sentences): `data/llm/config.json`. Per character: `"talk"` block in `data/npcs/<id>.json` (persona, situation, allowed `events` with `means`/`example`/`remember`). Pipeline in `src/sim/npc_talk.gd`: (1) label = model picks ONE allowed event via JSON-schema enum (slot 0), game writes the data's fixed weights into memory; (2) reply in character (slot 1). The LLM never sets numbers or actions (spec §2 guardrail). UI: dialogue box, T = type, Enter = send.
- AI speed gotchas (2017 MacBook, 2 cores): `-t 2` is fastest; this model can't reuse a cache that changes mid-prompt, so keep fixed text first and memories in the LAST message; one slot per request kind; cap FPS to 10 while a conversation is open; warm up on open (warming while walking was tried: AI gets 1/3 speed, FPS dips to 42). Expect first line ~5-9 s, then ~3-5 s.
- Windows server needs the MSVC++ 2015-2022 runtime (msvcp140/vcruntime140); ship it via Steam redistributables at M4.2. Windows build is UNTESTED until a real Windows PC run (M4.2).
- Git LFS: `*.gguf` is LFS (`.gitattributes`). GitHub Free: 10 GiB storage + 10 GiB download per billing cycle; models total ~1.8 GB, so ~5 fresh clones/month. Single LFS file limit (free): 2 GB, as far as known → 4B models (2.7 GB) don't fit. Terminal git needs `git-lfs` on PATH: GitHub Desktop ships one at `/Applications/GitHub Desktop.app/Contents/Resources/app/git/libexec/git-core/git-lfs` (symlink it into a PATH dir for commits). `llm/.gdignore` keeps Godot from scanning the folder.
- **Save/load** (M1.1): autoload `SaveGame` (`src/view/save_game.gd`, F5/F9, slot `user://save_1.json`; not during conversations). Format + safe reading in `src/sim/save.gd` (`save_version`, atomic temp-file write, every value checked). Each saved node has `save_state()`/`load_state(d)`: player, boats, characters (keyed by NODE NAME, since ids repeat). Load order: boats, characters, player (player may re-board). Anything new that must survive a reload: add it to its node's save_state/load_state + a check in `tests/test_save.gd`. Bump `Save.VERSION` and add an upgrade step in `Save.read` when the format changes.
- **Sim core** (M1.2): autoload `World` (`src/view/world.gd`, clock `src/sim/world_clock.gd`, `data/world.json` seed/start/rate; pauses with the game). Routines + needs: `src/sim/routine.gd`, data `"routine"` in `data/npcs/<id>.json` (`from`/`to` hours, `place` [x,z], `doing`); first matching slot wins (meals first). Randomness = `hash([world_seed, day, id])` per character, so order-independent and replayable. A character's `_home` follows its routine slot. F3 = debug overlay (hud.gd). Start hour 9:00 keeps all three at their work spots for tests.
- **Data checker**: `src/sim/validate.gd` runs at startup (HUD shows "DATA ERRORS: n"); extend its key lists when data files get new required fields.
- `--script` test files can't use autoload names (`Llm`): use `root.get_node("Llm")`.
- Groups: `player`, `boat`, `npc` (all characters, punchable), `enemy` (= hostile RIGHT NOW, i.e. action attack_player), `dialogue_box`. Characters are leashed 15 units to home; world events reach characters within 25 via `call_group("npc", "witness", ...)`.
- Physics layers: 1 world · 2 player · 3 boats · 4 characters (enemies/NPCs). Masks: player 13 (world, boats, characters), boat 11 (world, player, characters), enemy 15 (all), camera spring arm 1.
- Water: visual wave shader `src/view/water.gdshader`; physics uses flat `WATER_LEVEL = -0.4` (player.gd); sea floor top at -1.2; boats locked to y = -0.3, world radius 190.
- Input: only use ACTIONS (see `src/view/input_setup.gd`), never raw keys.
- Lighting gotchas (Compatibility + toon): keep `specular_mode = 2` on matte materials, sun energy 0.7, sky ambient 0.25, no filmic tonemap (it washes out at default white).
- Export gotcha (M4.2): add `*.json` to export include filter or data files won't ship; `llm/` must be copied next to the exported game (it's outside res:// packing; server path uses `globalize_path`).
- Rules: data-driven (stats in `data/`), small steps, one system at a time, commit per milestone, no custom 3D modeling (spec Section 4).

## Current state
- Phase 0 done. Phase 0.5: M0.5.1–M0.5.4, M0.5.6 (character interaction v0) and M0.5.7 (AI talk v0) built, awaiting developer review. M1.1 save/load built (started early at developer's request). Next: M0.5.5 tuning after review, else M1.2 sim core. See `NEXT.md`.
