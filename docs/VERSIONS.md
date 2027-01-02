# Versions

Every version of Dead Reckoning, with its name today and the name it had before (renamed 2026-12-28).

## The rule from now on

The way most software is numbered: `MAJOR.MINOR.PATCH`.

- **0.x.y = not released yet.** Everything until the Steam release is `0.`, with `-alpha`, later `-beta`.
- **MINOR** (0.**15**.0): new features or a big rework.
- **PATCH** (0.15.**1**): fixes only.
- **1.0.0 = the Steam release.** After it: 1.0.1 for fixes, 1.1.0 for new content, 2.0.0 only if old saves or the game itself change completely.
- A number is used once and never goes back.

The number lives in one place: `config/version` in `project.godot` (the game shows it on screen). Each release gets one row here and one git tag `v<number>`.

**Old to new:** from 1.1 on, the `1.` became `0.` (1.14.0 is now 0.14.0). Older builds are numbered 0.0.x.

## All versions

| Version | Old name | Date | Main changes |
|---|---|---|---|
| 0.40.4 | - | 2027-01-02 | New weapon pictures; flags repainted in high resolution with richer emblems; a broken position is put right instead of breaking the screen |
| 0.40.5 | - | 2027-01-02 | Hotfix: props beside hill houses stand on the ground; people leave their houses when they walk; "take me there" means the place just named; the whole crew fast travels with you (setting) |
| 0.40.6 | - | 2027-01-02 | The title screen is a real video with a still camera |
| 0.40.7 | - | 2027-01-02 | Hotfix: new smoke, dust, blast, splinters and sparks; no more white balls on the ground far off |
| 0.40.3 | - | 2027-01-02 | Hotfix: nothing is saved once you are dead; Marines can be spoken to (also AI); the followed quest shows while you talk; the search ring is on the map only; night windows should no longer flicker |
| 0.40.2 | - | 2027-01-02 | Hotfix: choosing a quality preset updates the rows under it at once (and a changed row shows Custom) |
| 0.40.1 | - | 2027-01-02 | Hotfix: FSR 2 or a bigger window no longer crashes on a full graphics card (the AI talk makes room; a crashed game's AI server is closed at start) |
| 0.0.1 | (no number: Phase 0, 0.5 and 1 builds) | 2026-11-29 | Movement, sea, boat, combat toy, first AI talk, saves |
| 0.0.2 | 0.5.0-alpha | 2026-12-01 | First numbered build: biomes, island cultures, UI theme, slots for 3D models |
| 0.0.3 | 1.0.0-alpha ("Alpha 1.0") | 2026-12-10 | Walkable deck, aimed cannons, raids, AI talk on Windows |
| 0.0.4 | 1.0.1-alpha ("Patch 1.0.1") | 2026-12-12 | Choose a save after death, no autosave, smoother simulation |
| 0.0.5 | 1.0.2-alpha ("Patch 1.0.2") | 2026-12-12 | Faster saves, more detailed ships, wind-driven sails |
| 0.0.6 | 1.0.3-alpha | 2026-12-12 | Sea weather, currents, river flow, splashes |
| 0.0.7 | 1.0.4-alpha | 2026-12-12 | Painted streets, storm seas, liquid rivers, finer ground |
| 0.0.8 | 1.0.5-alpha | 2026-12-12 | Simulated water, floating things, wrecks, waterfalls |
| 0.0.9 | 1.0.6-alpha | 2026-12-12 | Jolt physics and a speed pass |
| 0.0.10 | 1.0.7-alpha | 2026-12-13 | Steady wind, deeds by persuasion, more traits and names |
| 0.0.11 | 1.0.8-alpha | 2026-12-13 | Steal, threaten, apologise and sail deeds |
| 0.0.12 | 1.0.9-alpha | 2026-12-13 | Ships sink only when destroyed, empty ships can be taken |
| 0.0.13 | 1.0.10-alpha | 2026-12-13 | Levels and health bars, XP by level |
| 0.1.0 | 1.1-alpha | 2026-12-13 | First tested Windows export |
| 0.2.0 | 1.2-alpha | 2026-12-16 | Screenshot tour of the overhaul |
| 0.2.1 | 1.2.1-alpha | 2026-12-17 | Beach surf rebuilt, building trim |
| 0.2.2 | 1.2.2-alpha (the first one) | 2026-12-17 | Stutter fix, tiled roofs, stone arches |
| 0.2.3 | 1.2.3-alpha | 2026-12-17 | Real bricks and stones on walls |
| 0.2.4 | 1.2.4-alpha, then also called "1.2.1-alpha final" | 2026-12-17 | Plaster skin, lapped boards |
| 0.2.5 | 1.2.2-alpha (the second one) | 2026-12-17 | Real glass, fountain water, ships fight broadside on, freeze fix |
| 0.3.0 | 1.3.0-alpha | 2026-12-26 | Realism pass: people, character creator, towns, night, sea |
| 0.4.0 | 1.4.0-alpha | 2026-12-26 | New menus, reflections, lock-on |
| 0.5.0 | 1.5.0-alpha | 2026-12-26 | One wind, hair, fighting styles, new ships |
| 0.5.2 | 1.5.2-alpha | 2026-12-26 | Play-test fixes (0.5.1 was only ever a branch name) |
| 0.6.0 | 1.6.0-alpha | 2026-12-26 | Finite world resources, people remember wrongs |
| 0.6.1 | 1.6.1-alpha | 2026-12-26 | No more load freezes |
| 0.7.0 | 1.7.0-alpha | 2026-12-26 | Own sound system, 150 sounds |
| 0.8.0 | 1.8.0-alpha | 2026-12-26 | Every fight has a reason, landmarks, town trades |
| 0.8.1 | 1.8.1-alpha | 2026-12-26 | Frame rates measured |
| 0.9.0 | 1.9.0-alpha | 2026-12-26 | Stealth, first version |
| 0.10.0 | 1.10.0-alpha | 2026-12-26 | Deeper stealth, people who know local history |
| 0.11.0 | 1.11.0-alpha | 2026-12-27 | Ships that steer, weapons, thefts found out |
| 0.11.1 | 1.11.1-alpha | 2026-12-27 | Talk seven times faster, load crash fixed |
| 0.12.0 | 1.12.0-alpha | 2026-12-27 | Island customs and feasts, midnight freeze fixed |
| 0.13.0 | 1.13.0-alpha | 2026-12-27 | Sea that follows the wind, surf, rebuilt map, vaulting |
| 0.14.0 | 1.14.0-alpha | 2026-12-27 | Weather that builds up, ship fixes, clearer sailing guide |
| 0.15.0 | 1.15.0-alpha | 2026-12-28 | A first morning in the start town, background autosave |
| 0.16.0 | - | 2026-12-28 | Ships can be given to you, any ship of yours can become your own |
| 0.17.0 | - | 2026-12-28 | Ships meet you on the open sea, sea fights that can be read, the guide covers every basic control |
| 0.18.0 | - | 2026-12-28 | No odd poses in odd key combinations, hands on the wheel, bow spray by real physics, waves on level beaches, crew reviewed and repaired |
| 0.19.0 | - | 2026-12-28 | Your crew live aboard: you talk to them at sea and give each a post, they want wages and food, and may take the ship; people fight properly on decks; quick pause (P), time x3 at the helm (Shift) |
| 0.20.0 | - | 2026-12-28 | Anybody can be talked into anything: six ways to argue, nine new things to ask, plain commands understood without the AI; real bets, loans, begging, messages and calling a deal off |
| 0.21.0 | - | 2026-12-28 | Orders to your crew: a key, a wheel, or your own words with groups, plans and signs; the crew fights at your side |

## Where old names still appear

Kept on purpose, so the history stays as it happened:

- Commit messages (rewriting them would rewrite the project's history).
- Notes, reports and decisions written at the time (`CLAUDE.md`, `NEXT.md`, `ROADMAP.md`, `IDEAS.md`, `docs/reports/`, `docs/adr/`), and the text inside the old tours.
- Screenshot file names such as `v1110_weapons.jpg`.
- Branch names such as `alpha/1.6`.

The play-test lists and tour folders were renamed: `docs/PLAYTEST_1.x.y.md` is now `docs/playtests/PLAYTEST_0.x.y.md`, and `tour_1.x` folders are now `tour_0.x.y`.
| 0.22.0 | - | 2026-12-28 | Menus and chart easier to read, sharper baroque art, a 4K title picture, blurred menu backdrop, a loading bar that only goes forward |
| 0.22.1 | - | 2026-12-28 | Continue makes the people once; crew orders (0.21.0) and the new menus together in one game |
| 0.22.2 | - | 2026-12-28 | Fewer stutters: no shaders compiled in the middle of a fight, waterfalls only where you are, crowd and autosave in smaller steps |
| 0.22.3 | - | 2026-12-28 | Much faster towns (a third fewer things to draw), waterfalls that run from top to bottom |
| 0.22.4 | - | 2026-12-28 | Hitches in big towns: from 37 slow frames in 35 seconds to 5 |
| 0.23.0 | - | 2026-12-29 | Hair of real strands, clothes with folds, thickness and true pattern sizes |
| 0.23.1 | - | 2026-12-29 | The rare town hitch and the one when stepping off the boat; people made with a third of the memory |
| 0.24.0 | - | 2026-12-29 | Fast-forward at the helm, 3 to 100 times; fights and storms only advise |
| 0.24.1 | - | 2026-12-29 | Fast-forward much smoother, wider loading at speed, no sailing up beaches |
| 0.24.2 | - | 2026-12-29 | Fast-forward: one speed, 25x; two causes of stutter at speed removed |
| 0.25.0 | - | 2026-12-29 | Click menus, trader counter with specification box and returns, a box for every deal, talk balloons, interaction panel (type what you like) |
| 0.25.1 | - | 2026-12-29 | Screen hierarchy: one news column, hints apart, few balloons, faint background chatter |
| 0.26.0 | - | 2026-12-29 | Notice boards that live (people take and finish the jobs too), four new kinds of job, every trader with a bench and a store of real stock, nothing made from nothing |
| 0.27.0 | - | 2026-12-29 | Money is a closed circle: wages, cargo, food and taxes are paid out of real purses; the World Government taxes the rich islands and helps the poor; ruined islands grow back |
| 0.27.1 | - | 2026-12-29 | People know and show how their island stands and shop at the benches; a clearer notice board; last money leaks closed |
| 0.28.0 | - | 2026-12-29 | Climb any rock face; a takedown no longer freezes you; 3x, 8x, 25x; graphics settings retuned; people quote true prices and jobs |
| 0.29.0 | - | 2026-12-29 | Dodging rebuilt (step, roll, slide, roll up, last-moment counter); warning lights flash on time; people turn and stop like people; boarding, stepping ashore and pirate landings are seen, not popped |
| 0.39.0 | - | 2027-01-01 | A fuller world of real models: every paving stone, gardens, fences, hen houses, stacks against the walls, goods round the squares, bushes, logs and mossy boulders; woods on the start island; the ground no longer mirrors and goes pale in the light |
| 0.40.0 | - | 2027-01-01 | The 13 laws: health 0 is death, people give in and can be tied up, things break and stay broken, goods are carried by hand, ships are hauled and crewed by real people, NPCs can do what you can; quests you search for and one followed at a time; Tab menu, map, loadout, skill tree and crew page in a quiet look; towns on rolling hills, each with its own monument, crooked houses, rough stones and single roof tiles |
| 0.38.0 | - | 2026-12-30 | Sand, gravel, rock and bare earth have real depth near you, hollows of props stay dark in the sun |
| 0.37.0 | - | 2026-12-30 | NPCs climb walls, houses and cliffs to get at you, to follow you or to get away, and climb down again |
| 0.36.0 | - | 2026-12-30 | Item holding: things lie in the palm (they lay on the back of the hand), fingers close round them, poles stand, muskets take both hands, axes go over the shoulder, pistols point down |
| 0.35.2 | - | 2026-12-30 | Walls, boards and roofs with real depth near you; everybody leans into a hill and lifts the knees, and sits back going down |
| 0.35.1 | - | 2026-12-30 | Boarding and stepping ashore move with every drawn picture (no stutter against the ship); the deep ground costs less |
| 0.35.0 | - | 2026-12-30 | Ground with real depth near you, stronger shade and relief; boarding on ropes; beaten pirates no longer hang in the air beside your ship; drop things and pick them up, order your slots |
| 0.34.0 | - | 2026-12-30 | Feet that stand still when they stand (soles slide 7 cm/s in a walk instead of 20); weapon slots that stay put, more weapons than slots, no food wasted, whole stacks into the chest |
| 0.33.1 | - | 2026-12-30 | Air that fits each island: chimney smoke in the wind, petals, ash, sand, butterflies, moths round lamps, morning mist; fountain no longer glows at night |
| 0.33.0 | - | 2026-12-30 | 15% more islands, settlements 25-100% bigger, run on steep land, legs that match the deck, Ultra light (bounced light, full reflections), FSR choice |
| 0.32.0 | - | 2026-12-30 | Stories where one scene leads to the next, with real deeds (break in, chase, free a captive, dive, burn, trap), people who know you again, one hand behind it all; fast travel to every town you stepped in |
| 0.31.1 | - | 2026-12-30 | Fast-forward at the helm also 50 and 75 times; from 25 up it stops by itself for dangers and ships |
| 0.31.0 | - | 2026-12-30 | Stories: long mysteries grown from what really happened on an island, with suspects you can work out or get wrong, scenes that follow what you did, 28 ends |
| 0.30.0 | - | 2026-12-29 | Every kind of island has its own ground, small things and weather; houses by culture with many doors, roof tops, colours, climbing plants, flower boxes |
