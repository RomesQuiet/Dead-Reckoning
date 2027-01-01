# Dead Reckoning: rules for Claude

Godot 4.6.3 **.NET** sailing RPG. GDScript for the game, C# (`csharp/Sim`) for the simulation. Developer: 9th-grade solo student, beginner, school first.

**Keep this file under 200 lines** (it is read by every session and every helper; at 86,000 tokens it ate the developer's plan). Only rules and the index live here. What you learn goes into the topic file in `docs/notes/`; a note that a change made untrue is corrected or deleted there, not answered with a second one.

## How to talk
- **Ponytail skill, every session** (developer, 2027-01-01; the caveman skill is out). Replies stay short, progress updates too: plain words, nothing that is not needed.
- Explain new ideas in plain language. Portuguese from him: translate, think and answer in English. In-game text is English only; no Portuguese texts any more.

## Spend little (developer, 2027-01-01)
- No helpers, no workflows, unless he asks for them in that message. One job per session.
- Read only the notes the job needs. Run only the tests a change touches; the full suite only before a version, or when shared code changed (say why).
- Smallest complete change; name what was skipped. A step he names is done whole, not a slice.

## The laws (docs/adr/ADR-023-the-laws.md: read it before any feature)
0 nothing exists unless it is really in the world. 1 nothing from nothing, nothing gone for good. 2 nothing goes through solids. 3 nothing changes place unless carried or by normal movement (at once only in fast travel). 4 the player can go back to any place or person known, and knows where it is. 5 enough force breaks things. 6 NPCs can do all the player can. 7 the ledger follows the laws in less detail. 8 close up they hold in full, made from the ledger. 9 people you met are always simulated. 10 they wear out of memory with time. 11 no knockouts: health 0 = dead. 12 movement follows real physics.

**Information rule:** nobody knows what nobody told them (seen, told, or carried by word at ship speed). NPCs, posters, map, UI, AI.

## How we work
- Claude builds everything; the developer only reviews and never opens Godot. Say what to look at.
- **A finished version always goes into the game folder `C:\Dead-Reckoning` and `main`, without asking.** Then `dotnet build GameSim.csproj` THERE and `tests/test_built.gd` there.
- Local commits only; he pushes with GitHub Desktop. Never ask for, type or store credentials.
- Everything that matters lives in the repo, never only in Claude's memory or the scratchpad.
- Every idea he gives goes into `IDEAS.md` (with status), plus `ROADMAP.md` if it gets a milestone.
- Screenshots of probes: `tests/save_shots.ps1 <folder>` -> `docs/screenshots/<date>/`, committed.
- At the end of a job: the topic note, `NEXT.md`, and what changed of ROADMAP / PROJECT_SPEC Decision Log / ASSETS / IDEAS. These files are long: read the head, never the whole.
- Versions: `docs/VERSIONS.md` (0.x.y until Steam), number in `project.godot` `config/version`, one row and one tag each.
- **The game will be sold:** only CC0 / MIT / Apache / OFL or our own work, nothing to pay, each in ASSETS.md with its licence. Ask before downloading from a new source.
- Changes must not cost speed. Target: median Steam PC; must run on a low-end one. He plays on the LOW preset: look with it too.
- Ask first before anything that makes every world new (`WorldGen.BUILDER`).

## What he does not want
Ramming, bracing, a sprint at sea, arrow volleys. A second resource bar (stamina pays for all). A ground that mirrors. The full baroque look (one dark see-through colour, gradients, few decorations: docs/STYLE.md). Ready-made small talk as buttons. Quests that look like side quests. Deals without a box. Capes. Lower quality offered as a fix.

## Build and test
- C# first, always: `dotnet build GameSim.csproj` (headless runs don't build it). C# tests: `dotnet run --project csharp/SimTests` (`ONLY=<part>`).
- One test: `Godot_..._console.exe --headless --path . --script tests/test_x.gd`, each with its own `APPDATA` folder, at most 4 at once. `tests/parse.gd` = does every script compile (10 s): after each batch of edits.
- **A test that prints SCRIPT ERROR can still say PASS:** search the log for it.
- Tests extend `tests/test_base.gd` (`run()`, `wait(frames)`, `check(ok, msg)`). 20,000 people in tests, a million in the game (`POPULATION_MAX=1000000`).
- Known: test_orders fails about half the time; test_menu's "AI talk off" line fails where the AI is switched off.
- **Before any windowed or AI run, in a separate step: is a game (any game) or another Godot running? Then wait.** Runs go through `tests/hidden.ps1`.
- New assets: `--headless --import` once, then `git checkout` unrelated `.import` files.
- Another session may work in another worktree: own worktree, no `git stash`, merge `main` before a version.

## Code rules that always hold
- `src/sim` = pure rules (no nodes), `src/view` = scenes and UI, `data/` = numbers and words (JSON), `csharp/Sim` + `src/bridge` = simulation.
- Input only by ACTIONS (`src/view/input_setup.gd`). UI texts through `tr()`.
- Coins: only `Books.give / take / pay`, `Region.Put / Pay`. Goods: `Books.draw / store`. A new holder of coins or goods joins `gen.all_coins()` / `gen.all_goods()`.
- New state goes into save_state / load_state, checked on load, with a test.
- Blows on things: `Force.hit`. Before hitting, taking, handing over: `Reach`. Across gaps: `Transit`. Loads: `Load`, `Errands.quay`.
- Never per frame for the whole world; never block the game's thread; never read a mesh back from the graphics card; never make a new kind of material in play.
- A node that may be freed is read into an untyped variable. C# default arguments don't exist for GDScript: pass them all.
- People are drawn by seed or hash of their name, never from a shared rng (worlds must stay the same).

## Where the notes are (docs/notes/, search them, don't read them whole)
| File | About |
|---|---|
| `core.md` | setup, tests, probes, filming, saves, C# bridges, physics layers, groups, cheats |
| `speed.md` | frames, stutter, draws, memory, how to measure |
| `world.md` | islands, ground, towns, houses, plants, light, weather, sound |
| `sea.md` | water, ships, sailing, sea fights, crew, orders, fast-forward |
| `people.md` | bodies, clothes, movement, behaviour, population |
| `combat.md` | fights, weapons, levels, stealth |
| `talk.md` | talk, the AI, persuasion |
| `quests.md` | quests, stories, guide |
| `economy.md` | money, goods, ledger, world order, factions |
| `ui.md` | menus, HUD, map, settings, and the newest systems of the laws |

Also: `NEXT.md` (resume here), `ROADMAP.md`, `PROJECT_SPEC.md` (1-2 = facts), `docs/STYLE.md` (before anything you can see), `docs/adr/`, `docs/reports/`.
