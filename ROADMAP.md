# Roadmap & Milestones

The single plan of record. `PROJECT_SPEC.md` = *what* and *why*; this file = *in what order* and *when is it done*.
Claude works top to bottom, one milestone at a time, and updates the status here after each one.

**Status:** ✅ done · 🔨 built, awaiting your review · ⏳ next · ⬜ later

**Every milestone ends with the same gate (no exceptions):**
1. `tests/run_all.sh` passes, **including physics checks** (`tests/test_physics.gd`) for anything that moves or collides.
2. Visual probe on the 2017 MacBook: screenshot + FPS (`tests/probe_visual.gd`). Target: ≥ 45 FPS at 1280×720.
3. Developer review: you play it and say what feels wrong.
4. `.md` memory files updated (`CLAUDE.md`, `NEXT.md`, this file, `ASSETS.md` if assets were added) and a commit.

Hours are estimates of *your* time at ~450 h/year (≈ 7 h/week in school, more in breaks). Claude writes most of the code, so the bottleneck is review, playtesting, decisions and art sourcing.

---

## Phase 0 — Foundations ✅

| # | Milestone | Status | Done when |
|---|-----------|--------|-----------|
| M0.1 | Project, git, GitHub link, folder layout, memory files | ✅ | Repo pushes from GitHub Desktop |
| M0.2 | Third-person character + orbit camera + controller input | ✅ | Walk/run/jump test passes |

## Phase 0.5 — Practice toys (learn the workflow, throwaway quality) — target: Jan 2027

| # | Milestone | Status | Done when |
|---|-----------|--------|-----------|
| M0.5.1 | Sailing toy: sea, 2 islands, boardable boat | 🔨 | You can sail from island A to B |
| M0.5.2 | Physics hardening: collision layers, wading + climbing out of water, boat bumps & world edge | 🔨 | `test_physics.gd` passes |
| M0.5.3 | Stylized look v1: toon shading, waving water, fog; FPS probe | 🔨 | Screenshot looks "anime-ish", FPS ≥ 45 |
| M0.5.4 | Combat toy: punch, dodge, 1 enemy type with telegraphed attacks; health in `src/sim` | 🔨 | `test_combat.gd` passes and a fight feels fair |
| M0.5.6 | **Character interaction v0** (pulled forward from M1.3/M1.4): memory, utility-AI choices, data-driven dialogue, Harbor Isle + Mira/Rook/Tess tiny example | 🔨 | `test_npcs.gd` passes; you say what *should* happen in each story |
| M0.5.7 | **AI talk v0** (local LLM): press T in a conversation, type anything; the model picks one allowed event (→ memory) and replies in character. Runs offline, models in the repo (Git LFS). Scales per PC: 2B on median Steam PC (GPU via Vulkan), 0.8B on low-end PCs, off switch | 🔨 | `test_llm.gd` passes; you try it and say what characters *should* understand |
| M0.5.5 | Tuning pass from your review + **engine checkpoint** (spec §8.5: stay on Godot?) | ⏳ | You sign off on "fun at tiny scale" |

**Est. remaining:** 10–25 h (mostly your playtesting).

## Next-up plan (what Claude builds next, in order)
**Status 2026-11-29:** Phase 1 code is built (M1.1-M1.5, M1.7-M1.9 = 🔨, awaiting your review). Updated 2026-11-30: M1.6 models + animations and M1.9 sound effects built with CC0 packs. Left: **M1.10 fun test** (you + 1-2 friends), then M0.5.5-style tuning from what you report.

1. **M0.5.5 tuning + engine checkpoint** — waits on your review of the 3 stories + AI talk. Then fix what you report; decide "stay on Godot?" (spec §8.5).
2. **M1.1 save/load v1** 🔨 (built, awaiting your review) — steps: (a) `src/sim/save.gd`: one JSON with `save_version: 1`, player pos/health/boat, every character's memory + health + knocked-out state; (b) F5 save / F9 load (actions); (c) validation of every `data/*.json` at startup (missing keys = clear error); (d) `tests/test_save.gd`: save → change things → load → identical, incl. memories and the AI-talk events; physics check: loaded player stands on the floor, boat at water height.
3. **M1.2 sim core** — world clock (day/night numbers, no visuals yet), seeded RNG in `src/sim/rng.gd`, needs (hunger/rest) + daily routine for Mira/Rook/Tess, debug overlay (F3). Test: same seed → same day, headless.
4. **M1.3** — memory decay, culprit tracking, rumors, then AI reflection v0 (above).

## Phase 1.5 — Living sandbox (decided 2026-11-30, before Phase 2)

The game is now an open-world, seed-generated sandbox (spec §9). Small steps first, the world generator last.

| # | Step | Done when |
|---|------|-----------|
| S1 | **Death + autosave**: 0 HP = you die, "You died" screen, the last save loads. Autosave when you sleep, dock, and every few minutes — 🔨 built: 0 HP = "You died", newest save loads (none = back to start); autosave every 180 s, on docking, each new day, never mid-fight or under half HP | Dying never loses more than a few minutes; test: die → back at the autosave |
| S2 | **Currency**: one coin (name comes with the title), wallet in the save + HUD; earned from quests and fights, spent later in shops/trade — 🔨 built: coins for you + everyone (wages while working), half a purse when you knock someone out, quests pay (40 / 60), HUD, save | Coins survive save/load; quest rewards pay |
| S3 | **They talk to you first**: characters say lines as you pass (from personality + memory + time), and walk up to start a conversation when they have a reason; AI line when it's ready, template otherwise — 🔨 built: passing lines over their heads by how they feel about you; with news (a strong memory newer than your last talk) they walk over and open the conversation, never mid-fight | Walk through town and get greeted, warned or insulted without pressing anything |
| S4 | **Rough characters**: chase you, grab you (mash to break free), knock you down (you fall and get up) — 🔨 built: aggression ≥ 0.6 + data chances: grab (red glow warning; mash attack/jump ×6 or get thrown, double damage), knockdown (1.4 s down, can't be hit) | A rough character can catch and floor you; a kind one never does |
| S5 | **Friends**: friendship from memory/opinion; friends greet you, follow you when asked, help in fights — 🔨 built: opinion ≥ 30 = friend (message), "Come with me." / "Wait here.", friends follow you anywhere and still help in fights | Making a friend changes how they act around you |
| S6 | **Spar mode**: ask anyone for a friendly fight; stops before a knockout, no grudge, winner earns respect — 🔨 built: "Fancy a friendly fight?" to anyone (bold strangers and friends say yes), stops at 30% HP, nobody else joins, no grudge, winner earns respect, both healed | You can spar with a friend and stay friends |
| S7 | **World seed v0**: seed → island layout, towns, people with random names (known only after they introduce themselves); today's islands become templates — 🔨 built: `src/sim/worldgen.gd` + `data/worldgen.json`: 3-5 extra islands (village / wild / outpost) with houses, trees, a dock and people (random names, roles, traits, routines, AI persona), shown as "Stranger" until they introduce themselves; new game = new random seed; loading rebuilds the saved world. Islands are still small (see M2.1) | Same seed = same world (headless test); new seed = new world |

> Rough plan from now to publishing (2026-11-30): `REVIEW.md`. Next phase there: **"Something to do"** (jobs, shop/trade, crew, bounties, sim-made quests, furnished interiors, title + pitch, Fun Test #1).

## Phase 1.6 — Something to do (planned 2026-11-30; REVIEW.md step 1)

Goal: the player can *use* the systems already built. Each step reuses what exists (roles, routines, coins, Ledger, memory, rumors, friends).

| # | Step | Done when |
|---|------|-----------|
| D1 | **Work for people**: ask a worker (fisher, farmer, dock hand...) for a job, do a short task where they work (carry, fish, chop), get coins + their opinion — 🔨 built 2026-11-30: "Got any work for me?" (fisher, farmer, trader, soldier, navigator, pirate; `data/jobs.json`): glowing things to carry spawn on open ground near them, E picks one up, walking up to them hands it over; pay x island wage; they remember it | You earn your first coins by working, and the boss remembers you |
| D2 | **Items + shops**: a small inventory (food, tools, a weapon); market stalls sell; prices follow the island's Ledger (scarce food = dear) — 🔨 built: `data/items.json` (fish, meal, feast, bandages, club, cutlass), traders "Let's trade." (buy/sell), I = bag (eat/heal, best weapon adds punch damage); food price = Ledger meal price | You buy food on a hungry island and pay more than on a rich one |
| D3 | **Quests from the sim**: problems the world already has become asks (a hungry family, a debt, a thief, a bully); the outcome goes into memories and rumors — 🔨 built: "Anything I can help with?" -> their real problem (`src/sim/asks.gd`: a debt someone owes them, hunger/short island, a bully + they're timid); collect by talking or by beating them; diary line + "helped_me" memory (spreads as a rumor) | Two islands give different asks; the town talks about what you did |
| D4 | **Crew v1**: invite friends aboard; they sail and fight with you, and can leave if you treat them badly — 🔨 built: "Join my crew." for friends without a faction (boat holds 4), they follow, step aboard/ashore with you, fight with you (friends help), diary says why they joined; opinion < 0 = they walk off (on land) and say why | A crewmate remembers why they joined and why they left |
| D5 | **Bounty v0**: crimes seen by a faction raise your bounty there; posters; the navy comes after you — 🔨 built: losing reputation with the navy/government/a kingdom = 4 coins bounty per point; town notice boards show WANTED for the island's law; their soldiers dislike you on sight; pay it off to one of them; with a navy bounty >= 100 a navy ship chases you at sea, steers round land and fires at your hull (`src/view/navy_patrol.gd`, data/factions.json "patrol") | Your face is on a poster and soldiers react |
| D6 | **Homes inside**: bed (sleep + save), table, chest (your stash), lights; rent or buy a house — 🔨 built: every house has a bed + chest (+ table if roomy); one empty house per town is FOR SALE (sign, E); your bed = sleep to 07:00 + heal + autosave; your chest = stash; a warm light at home; or rent it by the week (a tenth of the price; it's lost when the week runs out). Indoors the roof hides and the camera looks down into the room | You have a home you go back to |
| D7 | **Fun Test #1** (M1.10) with 1–2 friends — kit ready: `FUNTEST.md` (needs the developer + 1-2 friends) | They want to keep playing |


## Phase 1.7 — The simulation moves to C# (decided 2026-11-30)

Developer: the simulation will keep growing, toward **Cities: Skylines 2-level** depth ("it will be difficult" in GDScript). Plan: the 3D side (scenes, player, camera, UI) stays GDScript; the **simulation becomes a pure C# library** (no Godot types inside: plain data in arrays, so it can hold tens of thousands of people), tested with its own fast `dotnet test` suite, called from GDScript through one thin bridge.

| # | Step | Done when |
|---|------|-----------|
| C0 | Install the .NET 8 SDK + Godot 4.6.3 .NET edition — ✅ done 2026-11-30 (SDK 8.0.428 in ~/.dotnet, no password needed; Godot_mono.app; a test C# script builds + runs) | `dotnet --version` works; the project opens in Godot .NET |
| C1 | C# project + bridge + test project; port the Ledger first (the economy core), side by side with the GDScript one until results match — ✅ done 2026-11-30: `GameSim.csproj` (game) + `csharp/Sim` (pure library) + `csharp/SimTests` (12 tests, 4 s); `csharp/Sim/Ledger.cs` matched the GDScript Ledger exactly over 400 steps (famine, trade, unrest, migration), then the GDScript rules were deleted; `src/sim/ledger.gd` forwards through `src/bridge/LedgerBridge.cs` | Same seed = same numbers in both; GDScript Ledger deleted |
| C2 | Port the per-tick simulation: Living (people) + factions (politics), with the rules they need (traits, the memory model) — ✅ done 2026-11-30: `csharp/Sim/Living.cs`, `Factions.cs`, `GodotRng.cs` (Godot's RandomNumberGenerator bit for bit, so the dice continue across the bridge), `GdString.cs` (Godot's capitalize). Matched the GDScript exactly (279 people x 300 steps; 200 days of raids, hunts, revolts), then the GDScript rules were deleted. Found on the way: the old faction step sorted mixed StringName/String keys unpredictably (navy before government); C# sorts by name. **Moved to C3 (decided):** worldgen (runs once per world; depends on Godot noise + float vectors) and the menu-side rules trade/asks/traits.gd (they move when people become C# data) | The tick rules live in C#; every test passes |
| C2b | **Information rule everywhere + factions you can join + money x50** (2026-11-30, developer) — 🔨 built: word travels (C#), line of sight, map memory, ship-delayed rumors; officials, secret rebels, reputation from jobs/favours, pirate bounties by rank; money x50 with rates rescaled | Nobody reacts to what nobody told them; every faction can be joined |
| C3 | People as C# data — 🔨 built v1 2026-11-30: `csharp/Sim/Population.cs` (everyone on every island: the Ledger's head counts scaled to 20,000, homes/work in their settlements, jobs, traits, money, families, memories, diaries; same seed = same people), ticked on a **background thread** every 10 game minutes (`StartStep`; 5.6 ms average for 20,400, noon worst ~95 ms, no frame waits); each person takes one turn per game hour, staggered; bodies for the nearest awake ones (up to 16 within 70 m, gone beyond 110 m, on open ground, state handed back); saving keeps whoever remembers you. FPS measured back to back with the previous commit: no cost at sea, hamlets about the same with 10 bodies, a busy town ~8-12 FPS down (each body costs ~0.6 FPS on the dev Mac): **"Crowds" setting** (few 6 / normal 10 / many 16). The map remembers the many you met (World.met_people). **Later:** an array layout (only if the population grows far past 20k), cheaper far characters (visual phase); the many feeding the Ledger = C4 | 20,000 people with no frame hitch |
| C4 | Dynamic economy v2 — 🔨 built v1 2026-11-30: island markets for timber, iron, cloth (`csharp/Sim/Market.cs`, data/goods.json; food stays the Ledger's): made from the population's real job mix (new jobs woodcutter, miner, weaver) x the island's biome, used per person, priced by scarcity; merchant ships carry the spare to where it pays most (visible, `src/view/merchant_ship.gd`, and news); producers switch to the trade that pays best (diary lines), broke traders close shop, shop-less islands get one; shop weapons/bandages are made of goods, so buying moves the price; raids carry off goods; the map remembers the prices you saw. **Robbing cargo ships ✅ (ADR-001):** shipments are real voyages; board from your boat, cargo to your hold, fence it at traders; the ship never arrives (overdue news); law bounty + pirate crew standing. **Ship + boarding fights ✅ (ADR-002):** cannons on your boat (attack while sailing: a 3-ball broadside, leads moving ships, 3 s reload), real cannonballs and hulls on every ship, merchants strike their colours at 40% (board without a fight) or sink with their cargo, boarding fights on a fixed deck against the ship's crew (1-5), pirate ships near their hideouts (fight you unless you're crew, crippled at 30% and boarded for plunder, rob passing merchant ships off-screen), the navy patrol has a hull and real cannonballs (sinking it: -40), fewer but bigger merchant voyages on the two best routes per good. **Not yet:** moving decks, your crew manning the guns, aiming by hand, buying/upgrading ships, navy escorts, the many's meals feeding the Ledger's food, businesses beyond shops, goods with recipes (tools from iron + timber) | Prices and jobs visibly react to a famine, a raid, or you buying out a market |

## Phase 1 — Vertical slice — target: late 2027 – mid 2028

Spec scope: **1 island, 1 boat, 1 melee style + 1 special ability, 3–5 autonomous NPCs.** Nothing more.

| # | Milestone | Est. hours | Done when |
|---|-----------|-----------|-----------|
| M1.1 | **Data layer + save/load v1**: all stats in `data/*.json` with validation; save = sim state only, `save_version: 1` — 🔨 built 2026-11-29 (F5/F9, `test_save.gd`) | 25–40 | Save, quit, load restores position/health/boat |
| M1.2 | **Sim core**: world clock, seeded RNG, NPC model (traits, needs, goals) in `src/sim`, debug overlay showing NPC state — 🔨 built (clock, seeded routine jitter, hunger/rest, routines for Mira/Rook/Tess, F3 overlay, `test_sim.gd`) | 40–70 | 3 NPCs run daily routines headless, deterministic per seed |
| M1.3 | **Utility AI + memory v1** (v0 exists): memory decay by age, real culprit tracking, rumors between NPCs, more actions (trade, work, travel); **AI reflection v0** (3 named characters reflect once per in-game day, pick a goal/opinion from allowed lists; setting "Simulation depth" Off/Light/Deep) | 35–60 | NPC chooses differently after you help vs. rob it, and others hear about it; a reflection changes a goal, Off changes nothing else — 🔨 built (fading, culprits, rumors, reflection; `test_memory.gd`). Not done: trade (needs items/money, see M2.2) |
| M1.4 | **Dialogue v1** (v0 + AI talk v0 exist): templates with memory/trait text, controller-friendly choice UI, quest hooks, AI cache save/restore, PT-PT tone — 🔨 built: templates, arrows/D-pad/(A)/(B), condition-driven quests + log (`test_dialogue.gd`). Not done: AI cache save/restore, PT-PT tone (→ M1.9) | 20–35 | NPC greets you differently based on what it remembers |
| M1.5 | **Starter island v2**: real shape (terrain/modular kit), small town, docks; CC0 assets logged in `ASSETS.md` — 🔨 blockout built from data (`data/islands/layout.json`: town, houses per bed, docks on all 3 islands, paths, trees, lighthouse; `test_island.gd`). Real shapes/art wait for asset approval (M1.6) | 30–60 | Island is fun to walk around for 5 min |
| M1.6 | **Character visuals**: VRoid/pack model + Mixamo animations (idle, run, jump, punch ×3, dodge, hit, swim) — 🔨 built with KayKit Adventurers (CC0): player = Rogue, Brawler/Rook = Barbarian, Mira = Knight, Tess = Mage; idle/walk/run/jump/punch ×3/dodge/block/hit/knockout/stand-up/sit on boat/sleep; windup warning = yellow tint (`src/view/rig.gd`, `test_visuals.gd`). Not done: swim pose, pirate-style models | 30–50 | Capsules are gone; animations blend without popping |
| M1.7 | **Combat v2**: 3-hit combo, block + guard break, 1 special power ("power school" #1), enemies use the Utility AI — 🔨 built (combo 15/18/30 finisher, block C/LB with guard meter, enemies block when you attack, finisher + Shockwave (R/RB) break guards; `test_combat_v2.gd`) | 40–70 | Fight vs 2 enemies feels skillful, not spammy |
| M1.8 | **Sailing v2**: wind + sail trim, boat bobbing on the wave shader, docking, boat damage — 🔨 built (seeded drifting wind, polar + trim Z/X or LB/RB, rowing fallback, bobbing model, crash damage + sinking, mooring at docks with repair; `test_sailing.gd`) | 25–45 | Sailing feels different upwind vs downwind |
| M1.9 | **Slice polish**: main menu, settings, HUD, CC0 audio, PT-PT/EN text tables — 🔨 built (main menu, Esc pause menu, settings saved + applied incl. AI quality/simulation depth, HP/guard bars (HUD redrawn 2026-12-04 from the developer's sketch, `hud_frame.gd`), all UI + dialogue + quests in PT-PT; `test_menu.gd`). Audio: Kenney CC0 sounds for steps, swings, hits, blocks, guard breaks, boat crashes, menu clicks (`src/view/sfx.gd`). Not done: ocean/wind ambience, music, the Kenney impact pack (site blocks scripts) | 30–50 | A stranger can play 20 min without help |
| M1.10 | **Fun Test gate #1** with 1–2 friends/family | 5–10 | They want to keep playing. If not: fix, don't expand |

**Est.:** 290–495 h ≈ 8–13 months.

## Phase 2 — Simulation & factions — target: 2028 – 2030 (expect slowdown in 11th–12th grade exams)

| # | Milestone | Done when |
|---|-----------|-----------|
| M2.1 | **Big islands** (developer, 2026-11-30: about **half** the size of One Piece's islands, in **various sizes**: 0.5-2.4 km across, not today's 20-40 m): heightmap terrain islands generated from the seed, chunk streaming (load near, unload far), cheap far-away versions (impostors), a much bigger sea, faster boats / travel tuning; then towns placed on the terrain — 🔨 built v1 (2026-11-30): `src/sim/terrain.gd` (seeded heights: warped coast, beaches, hills, peak by size, flat towns), `src/view/terrain_view.gd` (64 m chunks with collision streamed within 256 m, coarse far view per island), 5-8 islands 0.5-2.4 km in a 12 km sea, a town + 40 m dock per island, water/sea floor follow you, far sea to the horizon, far people frozen. Not done: the 3 hand-made starter islands are still small cylinders; cultures (M2.1b); travel takes minutes (14 m/s) until fast travel (M2.1c) | Sail between islands without frame drops |
| M2.1c | **Map + fast travel** (developer, 2026-11-30): a map of all the islands and the places on them, fast travel between places you've been, and the people you've met with where and when you last saw them | Open the map, find where you last saw Mira, travel to that island — 🔨 built (2026-11-30): M / controller Back; every island (named once visited, "?" before), you, your boat, people you've met at their last-seen spot + "Day 2 14:20, 2 h ago"; fast travel to visited places (time passes as if sailed at 14 m/s, boat moors at the dock, following friends come along, not mid-fight); zoom with E (`src/sim/atlas.gd`, `src/view/map_screen.gd`, `test_map.gd`). Not done: places inside islands (towns, caves...), drawn island shapes (circles for now). 2026-12-04: close zooms (40x, 120x) draw the towns of islands you've visited: houses, streets, walls, street names, settlement names |
| M2.1d | **Generated start + talk button + discovery** (developer, 2026-11-30): small generated start island (tutorial mentor, brute, first job, boat at a dock facing the first island); the real game fully generated (hand-made content = test world); storm-wall barrier; talk button lists who spoke to you + who's near; names/traits over heads only once discovered — 🔨 built v1 (`test_start.gd`) | A new player gets going without help, and every new game starts somewhere different |
| M2.1e | **A full world** (developer, 2026-11-30: "many more houses and people… I see empty islands… many more types of terrain and many more things") — 🔨 built v1 (2026-11-30): every island has a coastal town (9-16 houses in rings round a square with market stalls and a well) plus inland hamlets (one more per ~280 m of radius: big islands have 3-5 settlements); 6-10 people per town, 2-4 per hamlet (a world has ~60-90 people, was ~15); 7 biomes (tropical, temperate, autumn, snowy, desert, volcanic, swamp) with their own ground colours, height and plants; plants and rocks (13 kinds: palms, pines, snowy pines, dead trees, cacti, rocks, bushes, grass, flowers, reeds...) grow per ground chunk from the island's biome (`src/sim/flora.gd`, drawn as MultiMeshes by `src/view/flora_view.gd`, trunks and rocks solid). FPS: plants and generated people cast no shadows, people aren't drawn past 90 m. Not done: roads between settlements, fields, caves and ruins, settlements on the map | Walk across a big island and keep finding places, people and different ground |
| M2.1b | **Island identity** (later): each island has its own traits and culture (customs, food, laws, how people talk, what they value), from the seed + data | Two islands feel like different places to live |
| M2.2 | Factions (developer 2026-11-30: **pirates, navy, a world government, many kingdoms, rebellions**, merchants) — pirate + navy mechanics for the player too with resources/goals/diplomacy, all rules/math; **AI storyteller** picks fitting world events from a list and writes news/rumors/posters — 🔨 **v1 built (2026-11-30)** (`src/sim/factions.gd`, `data/factions.json`): world government (rules the biggest island) + its navy, 2-3 kingdoms (1-3 islands each), 2-3 pirate crews (hideout islands), a rebel movement; daily rules: taxes (islands grumble), recruiting/upkeep, pirate raids vs garrison + navy, the navy hunting the strongest crew, unrest building rebel support until revolt, kingdoms annexing free islands; all as island news. Islanders serve the ruler (navy sailors, soldiers, pirates), visible on sight; enemy factions clash in Living. Your reputation per faction follows the information rule (the victim reports; enemies credit you only if one of theirs saw it); joining is asked in conversation and refused until you have a name (25+), ranks by reputation; members like you, your faction's enemies come for you. Map colours islands by ruler. Not done: the AI storyteller picking events, bounties/posters (M2.4), founding your own crew/kingdom, faction quests | Factions change relations without the player; storyteller never sets numbers |
| M2.2b | **World order** (developer, 2026-12-05; ADR-005): pirate crews in 4 tiers + the Marines' chain of command as one C# simulation; ships drawn where their day puts them, wind-aware sea routes, Marine bases/fortresses/HQ from the seed, shipyards (buy ships, upgrades), power (own + crew), notice boards, joining the Marines or a crew, promotions by vacancy, battles and news — 🔨 built v1 (2026-12-05, `csharp/Sim/Order.cs`, `test_order.gd`, `test_sea_route.gd`). Second half built 2026-12-07: corsairs, corruption and bribes, salary, commanding a unit, squads in formation, crew officers, ruler wars (`test_order_extras.gd`) | Sail out, meet a pirate crew whose name the island's board told you, beat it, see the news reach the next island |
| M2.3 | **Ledger** (numbers per region: population, food, wealth, control, mood) + **Living** (player's island: real people with home/job/routine, talking/trading/friendships/fights, tick ~1 per in-game hour). People materialize from Ledger on arrival, fold back on leave — 🔨 **Living v1 built (2026-11-30)**: every generated islander lives on, near or far (`src/sim/living.gd`, stepped every 10 game min by `world_gen.gd live()`): meals cost 3 coins paid to the island's trader, broke people borrow from someone who likes them and pay back later (or go hungry), awake islanders meet: chat + gossip (rumors about you AND each other), argue, or fight (loser loses coins); opinions of each other live in memory; a 12-line diary per person feeds dialogue `{news}` and the AI (`day_text`). **Ledger v1 built (2026-11-30)**: every island is a region (`src/sim/ledger.gd`): population (start hamlet ~30, big villages thousands), food stock, wealth, mood, control, unrest; daily food made/eaten, traders ship surpluses to hungry islands, prices follow scarcity, famine shrinks + angers a region, plenty grows it; Living meal prices + wages come from it; people talk about their island, traders pass on news from elsewhere; map + F3 show it; saved. Follow-ups built (2026-11-30): fishers/farmers make goods and sell them to the trader (whose stock feeds meals and the island's stores) or at the market; families (partners/siblings: shared last name + home, love each other, share news over dinner, so they learn you beat one of them up only when told); migration (the Ledger moves people from famine/unrest to happier islands with food, and individuals the sim follows really move: new home + routine + diary line, saved). Not done: control (needs factions, M2.2), births/deaths, goods other than food | 100+ Living people, FPS holds on the low-end PC |
| M2.3c | **Lives that match the talk** (later): the people you meet (and the Living sim's people) have simulated money and social lives (jobs, debts, savings, friends, family, rivals), and what they tell you matches that life | Ask about their work or family and the answer fits what the sim says they did |
| M2.3b | ✅ built as ADR-003 (2026-12-01): strangers are crowd numbers, known people are themselves, cache clearing; names-until-introduced still to do. **Known people**: everyone you met keeps a cheap life tick off-island; importance score (talks, memories, story role, time) — low ones fold back into Ledger (tiny trace kept). **Random names** per island culture, shown as "Fisher"/"Stranger" until an "introduced" memory | Met people's lives move on while you're away; strangers stay nameless until introduced |
| M2.4 | Bounty & reputation (per faction, per island; posters, rumors) | Your bounty rises and NPCs react |
| M2.5 | Crew recruitment (v0 exists: a hired navigator, 2026-11-30): NPCs join the boat and fight with you | A recruited NPC remembers why it joined |
| M2.6 | Branching quests from data; outcomes stored in NPC memories | Same quest, 2+ different endings |
| M2.7 | Fun Test gate #2 | As M1.10 |

**Est.:** 450–800 h.

## Phase 3 — Content & story

**Decided 2026-11-30:** the storm wall around the sea is a **curse**; the player's purpose is to **uncover the world's mysteries**. Fixed story = the curse + its core lore; ~99% of what is left to discover is **generated from the seed** (mysteries, quests, people's stories), with many purposes and endless paths. Built only after the Phase 2 mechanics + simulation. — target: 2030 – 2033

| # | Milestone |
|---|-----------|
| M3.1 | Content templates/tools: island, ability, quest, NPC JSON + in-game validator (mod-friendly) |
| M3.2 | Light authored main arc + 3–5 boss fights |
| M3.3 | Power schools 2–5, ship types 2–3, islands to 6–10 total |
| M3.4 | Full PT-PT/EN localization, accessibility options (remapping, subtitles, colorblind) |

**Est.:** 1,000–2,000 h.

## Phase 4 — PC launch — target window: 2032 – 2035

| # | Milestone |
|---|-----------|
| M4.1 | Optimization pass. Targets: good on the median Steam PC; still runs well on a low-end gaming PC (≈ the 2017 MacBook) |
| M4.2 | Windows export + testing on a real Windows PC (incl. the untested Vulkan AI server and its speed on a median PC). **Gotchas:** add `*.json` to the export "include" filter; copy `llm/` next to the .exe; ship the MSVC++ runtime |
| M4.3 | Store page (guardian-owned account), demo, wishlists |
| M4.4 | Beta → bugfix → launch |
| Post | Online co-op → consoles → macOS → mobile evaluation (spec §3.E) |

---

## Change log
- 2026-12-05: M2.2b world order (ADR-005): pirate tiers, Marine posts, sea routes, bases/fortresses/HQ, shipyards + upgrades, power, notice boards, joining, fishing crews, prop-aware walking.
- 2026-11-30: Cheat console (backtick) + navigation challenges (reefs, squalls; fewer with your sailing experience and a hired navigator).
- 2026-11-30: M2.2 factions v1 (government + navy, kingdoms, pirate crews, rebels; daily politics; members; reputation by the information rule; joining earned, ranks).
- 2026-11-30: M2.3 follow-ups: goods from jobs, families (news reaches them only when told), migration of numbers and people.
- 2026-11-30: M2.3 Ledger v1 (region numbers: population, food, trade, prices, mood, unrest).
- 2026-11-30: M2.3 Living sim v1 (money, meals, debts, meetings, gossip, fights, diaries that people talk about). Factions recorded: pirates, navy, world government, kingdoms, rebellions; the player can become anything, every path hard.
- 2026-11-30: Story direction: the storm wall is a curse; uncover the world's mysteries; fixed curse + ~99% generated; mechanics + simulation first.
- 2026-11-30: M2.1d: generated start island, fully generated real game, storm-wall barrier, talk button, discovered names/traits.
- 2026-11-30: M2.1c map + fast travel + last-seen people built.
- 2026-12-04: islands of many sizes (islet to city island), settlements hamlet to city, street networks grown from the seed, walled + hill towns, walkable storeys, street names in directions and on the map.
- 2026-11-30: M2.1 big islands v1 (terrain + streaming). Map + fast travel added as M2.1c; island identity M2.1b and lives-that-match-the-talk M2.3c recorded. Test runner now fails any test that prints a SCRIPT ERROR.
- 2026-11-30: Phase 1.5 S1-S7 built (test_sandbox.gd, test_worldgen.gd). Translations paused: all languages get done together later (missing ones are listed, not failed, by test_menu.gd). Island size target: One Piece scale → M2.1.
- 2026-11-30: Direction: seed-generated open-world sandbox; added Phase 1.5 (death + autosave, currency, characters talk first, rough characters, friends, spar mode, world seed).
- 2026-11-30: M1.6 character models/animations (KayKit CC0) + sound effects (Kenney CC0). 16 test files pass.
- 2026-11-29: Phase 1 code milestones built in one pass (M1.2-M1.5, M1.7-M1.9): 210 checks across 15 test files. Waiting: M1.6 visuals + audio (asset approval), M1.10 fun test (you + friends).
- 2026-11-29: M1.1 save/load v1 built: F5/F9 quick slot, atomic writes, version check, hand-edit-safe loading, data checker at startup; 106 checks pass.
- 2026-11-29: Added brainstorm ideas: AI reflection + Simulation depth (M1.3), AI storyteller (M2.2), Ledger/Living sims (M2.3), known people/importance/random names (M2.3b).
- 2026-11-29: Targets set: median Steam PC = good, low-end gaming PC = must run. AI tiers: Qwen3.5-2B (12/12 events right, better replies; ~4 s/label + 11-20 s/reply on the dev Mac, est. ~1 s on an RTX 3060) for median+ PCs, 0.8B for low-end. Windows Vulkan llama-server added (untested).
- 2026-11-29: M0.5.7 AI talk v0. Bake-off on the 2017 MacBook (12 test lines, "which event did the player do?"): LFM2.5-350M 3/12, Qwen2.5-0.5B 7/12, LFM2.5-1.2B 6/12 (6 s), **Qwen3.5-0.8B 11/12 in ~1 s** → chosen (Apache-2.0, 533 MB).
- 2026-11-29: M0.5.6 character interaction v0 built (memory, brain, dialogue; 3 characters; Harbor Isle).
- 2026-11-29: Roadmap created. M0.1–M0.2 done; M0.5.1–M0.5.4 built in one pass, awaiting review.

## Odyssey mechanics, and more (developer, 2026-12-10: "All AC Odyssey mechanics plus even more")
Mechanics only, never that game's story, names or art. Built one whole step at a time; status checked 2026-12-10.

| Step | Mechanics | Have now | Missing |
|---|---|---|---|
| O1 Sea combat | cannons fired by people, crew on your order, boarding, sinking, plunder (developer 2026-12-10: no ramming, volleys, bracing or sprint) | walkable deck, manned cannons per side, order from the helm, boarding, crippling, cargo | crewmates who walk to a gun and load it |
| O2 Your crew and ship | recruit people you beat, lieutenants with bonuses, upgrade parts, cosmetic looks | navigator, crew, shipyard upgrades, ready boats | recruit-by-beating, lieutenants |
| O3 Stealth | crouch, hide, silent takedown, hide bodies, alarms and reinforcements | bodies are found and carried, witnesses | the whole stealth system |
| O4 Hunters and bounties | mercenaries who track you, a ladder of them, paying a bounty off | bounty, posters, Marine arrests | hunters who come for you |
| O5 Places to take | clear forts: captain, chest, supplies to burn; island control and sea battles for it | Marine forts and officers, island control in the sim | objectives, battles you can join |
| O6 Moving | climbing, horses or carts, diving for sunken loot, a scouting bird | swimming and diving, fast travel | climbing, riding, scout view |
| O7 Gear and skills | bow, spear, armour, loot rarity, crafting, skill trees | weapons, pistols, stats, mastery, two abilities | bow, armour, crafting, trees |
| O8 Things to find | treasure maps, riddles, tombs, animals to hunt, viewpoints | pirate treasure parties | the rest |
| O9 Story shape | branching quest choices, romance, a hidden society to unmask | dialogue choices, simple quests, memory | all three |
| O10 Talk anyone into anything (developer 2026-12-13) | NPCs do what the player can do if convinced; personality decides; great prizes tip the near-impossible | 🔶 1.0.7: come along, beat up, rob, kill (menu or own words), `src/sim/persuasion.gd` | steal an item, sail or fight for you at sea, carry a message, betray their faction; consequences when a hired hand is caught |

Suggested order: O1, O3, O4 first (they change how every day plays).

## Living sea, climbing, boarding, water (developer, 2026-12-10: "don't make these requests simple")
| Step | Done when | Status |
|---|---|---|
| S1 Water | foam on crests and shores, depth colours, ripples, sun glitter, wakes | done, needs review |
| S2 Climbing | climb walls, towers, cliffs, masts, hulls; ledges, leaps, stamina, mantle and ship masts | done, needs review |
| S3 Crews | every ship carries real named people who live, work, eat, talk aboard (near ships: up to 14 a ship, 6 ships, 40 people) | done, needs review |
| S4 Boarding | anyone boards any ship (you and NPCs); fights on the deck, held level while grappled, ships keep sailing during the fight | done, needs review |
| S2b Hitboxes + land cannons (added 2026-12-10) | props collide with their own shape; cannons ashore: E to man, aim, fire; balls hit ground and people | done, needs review |
| S5 Sea weather (1.0.3-1.0.4, 2026-12-12) | currents, winds by place, storms with a 10 m sea, liquid rivers and lakes, streets painted on the ground | done, needs review |
| S6 Real water (1.0.5, 2026-12-12) | a simulated water surface round you (bodies, ships, rain, falls and splashes make waves that spread, bounce and push); swimmers ride the swell and feel the water; floating barrels/crates/planks; ships sink as wrecks; waterfalls of real falling water; breakers on beaches; spray, wet people and decks, seas over the rail; underwater view; Water setting | done, needs review |
| S7 Finish + speed (1.0.6, 2026-12-12) | underwater/wet/deck wash checked in a window, sea-floor light, far waterfalls, river banks side by side; Jolt physics, shared-vertex ground, cheaper crowds and HUD (biggest town 11 -> ~90 fps, start town 84 -> ~105, loading 33 -> 19 s) | done, needs review |

## Later: quests and abilities (developer, 2026-12-13)
- Dynamic quest maker: the main source of growth and ability points. Not started.
- Special player abilities (strong enough to drop 100 level-1 people). Not started.

## Art pass (developer, 2026-12-14: "enhance the graphical art")
Chosen by the developer: CC0 PBR texture sets downloaded; realistic lighting (no more toon).
- A1 PBR textures in the repo (ambientCG / Poly Haven, listed in ASSETS.md) ✅
- A2 realistic lighting + more environment light (sky, biomes, time of day) ✅ (sky shader + clouds; per-biome light still the old data)
- A3 ground: PBR terrain shader (normal/roughness/height blend) + rocks of many kinds and pebbles lying on it ✅
- A4 grass remade + far foliage where the grass stops ✅
- A5 trees made in code: trunks, branches, leaf cards that move with the wind ✅
- A6 buildings generated piece by piece (doors, frames, shutters, roofs, PBR materials) ✅ kit + seeded grammar (facade.gd), wings, turrets, shops, RAM + disk cache
- A7 props remade ✅ prop_maker.gd (barrels, crates, carts, stalls, lanterns, benches), stone fountain
- A8 surf: beach run-up, backwash, water soaking into the sand, foam on rocks ✅
Done when: each is seen in screenshots (docs/screenshots/<date>/) and the start town still runs >= 60 fps on the dev PC. Status 2026-12-14: all A1-A8 built; start town ~60-70 fps on High (biggest town ~45-50); presets Low/Medium for more.

## Quests and mysteries (developer, 2026-12-14: "the quest system that gives sparkles and fun")
Developer's answers: no abilities for now; only about half of the O steps get built; quests come from people,
notice boards and finds (people and boards first); **you can almost always fail**: the person sets conditions;
**every quest a person gives is AI-made** (the AI picks the conditions from an allowed list and speaks the
request; the game picks the motive from the sim and sets every number: spec guardrail); the fun = rewards +
a clear objective. O2 skipped (crew joining exists), O6/O7/O9 dropped, O4 = One Piece-style bounties (not
an Odyssey mercenary ladder), O5 full and deeper, O8 deeper (a pirate game), O10 far wider.

| Step | Done when | Status |
|---|---|---|
| Q1 Quests from people | someone's real grudge/debt/hunger/bully becomes a request with conditions (time limit, don't kill, don't be seen) the AI picks; breaking one or running out of time fails it, and the giver remembers; reward grows with the conditions | 🔶 built 2026-12-14 (grudge kind, terms, failing, AI-made request), needs play-test |
| Q8 Stories (ADR-022) | a real event grows into a long mystery with real suspects, choices that change what comes next, many ends | ðŸ”¶ built 2026-12-30 (0.31.0), needs play-test |
| Q2 Notice-board quests | boards post work the island knows of (wanted pirates, missing cargo, escorts, deliveries) with a reward and a deadline | 🔶 built 2026-12-16 (lean), needs play-test |
| Q3 Quest card + sparkle | accept card, tracker with time left, a reward pop-up and sound on success/failure, map marker for the target | 🔶 built 2026-12-16 (lean), needs play-test |
| Q4 Treasure and wrecks (O8) | treasure maps from beaten captains, boards and rumours; riddles read from the seed; dig sites, sunken wrecks to dive for, rivals racing you | 🔶 built 2026-12-16 (lean), needs play-test |
| Q5 One Piece bounty (O4) | your bounty grows with deeds seen; posters with your face; Marines and strong pirate captains come for you, stronger the higher it is | 🔶 built 2026-12-16 (lean), needs play-test |
| Q6 Places to take (O5) | forts and bases with captain, chest, supplies, alarms; island control changes through battles you join or start | 🔶 built 2026-12-16 (lean), needs play-test |
| Q7 More deeds (O10) | people do almost anything you can: carry a message, steal an item, fight at sea for you, betray their faction, spy, smuggle | 🔶 built 2026-12-16 (lean), needs play-test |
| Q9 Trade contracts + quest chains (2026-12-16) | traders offer delivery contracts; people offer multi-step chains GROWN from their world (src/sim/chain_gen.gd: relative abroad, cargo lost to pirates, shortage, crews; words in data/chains.json); "!" over who has work | 🔶 built 2026-12-16 (4 motives), needs play-test |
| Q8 Mysteries | seed-made mysteries that hang on the sim and the curse (Phase 3) | waits on the developer: what the curse is |

## Realism pass (developer, 2026-12-25: "improve performance and graphic quality a lot, a realistic and coherent style, less lowpoly art, new dynamic animations, a character customisation, NPCs that look a lot less like NPCs")
- R1 People: own bodies, faces, clothes, hair and beards; 379 recorded motions; feet planted, eyes, lips and moods ✅
- R2 Character maker (New world screen, and Esc > Character > Change your looks), saved ✅
- R3 Behaviour: they work at things, sit, chat in circles, notice you, step aside, startle, go to bed ✅
- R4 World art: photo materials, scanned props, real grass, flowers and branches, new sky and clouds, furnished rooms, eye adaptation ✅
- R5 Speed: see the report (start town 62 -> 76 fps, biggest town 35 -> 45, dips a third shorter) ✅; next: fewer draw calls in big towns
- R6 Play-test by the developer ⏳
- Later: a floating origin (the far islands' 8 mm steps), distinct silhouettes per trade, children and animals, sitting at tables indoors.

## Baroque UI, reflections and feel (developer, 2026-12-26: "revise the performance, better reflections and clothing as well as animations, improve the mechanics, make the UI specialized baroque art, rework the menus")
- B1 Speed: far houses in one piece, one stack of tree pictures (big town 3,200 -> 1,760 draws) ✅
- B2 Reflections: sea, rivers, puddles, windows ✅
- B3 Clothes with woven patterns; weight in walking, landing and stopping ✅
- B4 Feel: early presses count, lock-on, a crew that trims the sails, a sail you can see past ✅
- B5 Baroque UI: frames, HUD, compass, wind rose; all menus reworked ✅
- B6 Play-test by the developer ⏳

## Wind, hair, fights, ships, light and water (developer, 2026-12-26, called "alpha 1.3" in the chat; version 1.5.0-alpha)
- W1 One wind for sails, flags, clothes, grass and trees; clothes with hems, seams and layers that don't mix ✅
- W2 Hair and beards from strands ✅
- W3 Combat: eight fighting styles, turns, no blow through a friend, readable blows, Q parry, Ctrl dodge ✅
- W4 Ships: a new shipwright; "Your ship" screen (looks and upgrades) ✅
- W5 Guided start, sailing lesson with a teacher aboard, letter quest, mail runs ✅
- W6 Light and water that answer to the world: lee of islands, swell on rocks and posts, cloud shadows, window light ✅
- W7 Play-test by the developer ⏳

## Play-test fixes (developer, 2026-12-26, after 1.5.0; version 1.5.2-alpha)
Built: long menus, boarding + solid ships, guide + boards + quests that answer, temperaments (people, captains), happenings, fight tuning, beards, clothes, street props, script speed. Done when the developer has played `docs/playtests/PLAYTEST_0.5.2.md` and says each is right.

## Nothing from nowhere (developer, 2026-12-26; version 1.6.0-alpha)
Built: ADR-009 (yards, materials, fleets, purses, treasury, finite people, ruins), ADR-010 (techniques, weapon families, levels), Marines and pirates fighting each other at sea, the leap, doors and houses, a longer tour. Done when the developer has played `docs/playtests/PLAYTEST_0.6.0.md`.
Later: a way into the wings of houses; other buildings where things are made (smithy, sawmill) drawing on the same stores; towns that burn; the player owning a yard.

## Stealth (developer, 2026-12-26: "after we will work on stealth")
- 🔶 Built in 1.9.0 and 1.10.0-alpha (ADR-012: hiding, luring, marking, leaps, uniforms, blending in, bells), waits for the play-test. Done when the developer has lifted a purse, emptied a chest at night and got away from a fort unseen, and says it feels fair. Next: what he wishes for after playing; disguises, locks, dogs, luring.

## The sea, again (developer, 2026-12-27)
- 🔶 Built in 1.13.0-alpha (ADR-019), waits for the play-test. Done when the developer has stood in the surf, sailed through a storm, and says the water looks real.

## Readable menus and chart (developer, 2026-12-28; version 0.22.0-alpha)
- 🔶 Built, waits for his look. Done when the developer says the chart and menus are easy to read, the art looks right and the loading bar behaves.

## Living boards, real counters, nothing from nothing (developer, 2026-12-29; version 0.26.0-alpha)
- 🔶 Built (ADR-020), waits for the play-test. Done when the developer has lost a job to somebody quicker, been walked to a trader's store, and says it feels right.

## Island money (developer, 2026-12-29; version 0.27.0-alpha)
- 🔶 Built (ADR-021), waits for the play-test. Done when the developer has seen an island ruined and back on its feet, and prices feel fair.

## The laws of the world, quiet menus, hills (developer, 2026-12-31; version 0.40.0-alpha)
- 🔶 Built (ADR-023), waits for the play-test. Done when the developer has fought, been carried goods, found somebody by asking, used every page of the Tab menu, and says it feels right.
