# Next (resume note)

- **2026-12-03:** jobs learned only by talking; world at 1:1 real scale (see CLAUDE.md "Real scale"); realistic Quaternius people (outfits + cut-out heads + hair + 43 animations) for everyone generated and the player; KayKit Ranger/Hooded Rogue added. Next: the developer picks between R2 (NPC techniques) and more packs; check how the new people look up close and their FPS on a real low-end PC; first names don't match the body's sex yet.

- **Done (2026-11-29):**
  - Phase 0 ✅, Phase 0.5 M0.5.1–M0.5.4 (sailing, physics, look, combat) — see `ROADMAP.md`.
  - **M0.5.6 character interaction v0** (tiny example of the big NPC system):
    - Sim: `memory.gd` (events + weights → opinion), `brain.gd` (utility AI from `data/ai/*.json`), `dialogue.gd` (data-driven, choices write memory).
    - One body for all characters: `src/view/npcs/character.gd`. The Brawler now uses it too (knocked out = lies down 4 s, then gets up).
    - New: **Mira** (orange, start island), **Harbor Isle** (east, x≈110) with **Captain Rook** (navy) and **Tess** (teal). E talks, keys 1-4 answer.
    - Stories (all verified by `tests/test_npcs.gd`):
      1. Promise Mira help → she *chooses* to throw stones at the Brawler during your fight → she saw you win → thanks you, walks up to you.
      2. Insult Rook → nobody scripts it, he *chooses* to attack (brave + aggressive + dislikes you) → timid Tess *chooses* to flee.
      3. Knock Rook out → he respects strength (+40) → offers the crew again; Tess saw it and talks about it.
  - **M0.5.7 AI talk v0** (local LLM, offline, in the repo via Git LFS):
    - In any conversation with Mira/Rook/Tess press **T**, type anything (EN or PT), Enter. The model (Qwen3.5-0.8B, 533 MB, via llama.cpp) first picks which of the character's allowed events you did (or none) → the game writes that memory (shown as "(Mira will remember that: promised help +10)"), then replies in character.
    - So typing "I'll beat the Brawler for you" = same effect as the scripted choice (Mira then helps in the fight); insulting Rook makes him remember it (his own AI then chooses to attack).
    - Orders: global rules + memory sentences in `data/llm/config.json`; each character's persona and allowed events in the `"talk"` block of `data/npcs/<id>.json`.
    - Speed on the 2017 MacBook: first line ~5-9 s, then ~3-5 s (slower when it's hot). FPS with the server idle: 88-120.
    - Scales per PC (`src/sim/llm_setup.gd`): median Steam PC → Qwen3.5-2B on the GPU (Vulkan, Windows), estimated ~1 s per line (not measured: no Windows PC yet); low-end gaming PC / the Mac → 0.8B. AI only runs while the world is paused in a conversation, so gameplay FPS is never affected. `"quality": "off"` = scripted dialogue only.
  - Tests: ~71 checks across 5 files, all pass (`test_llm.gd` uses the real model, ~30 s).
  - **M1.1 save/load v1** (started before M0.5.5 at your request): **F5 saves, F9 loads**. Saves player (position, health, on the boat or not), the boat (position, heading) and every character (position, health, all memories incl. AI-talk ones). Safe: written via a temp file, versioned, damaged/newer saves refused, hand-edited nonsense clamped. Data checker runs at startup. Tests: 106 checks across 6 files, all pass.
    - Shortcuts: one save slot; a knocked-out character loads as "back up at home"; current AI-talk conversation history isn't saved (memories are).
  - **Phase 1 code (built 2026-11-29, one pass, "make M1 entirely"):**
    - M1.2 sim core: clock (HUD), seeded daily routines (work/eat/chat/sleep) for Mira/Rook/Tess, hunger/rest, F3 debug overlay.
    - M1.3 memory v1: opinions fade (half-life 3 in-game days), real culprits (Mira's stones get the credit), rumors (Tess hears what Rook knows in the evening), AI reflection (bedtime goal from an allowed list; Simulation depth off/light/deep).
    - M1.4 dialogue v1: templates ({time_of_day}...), arrows/D-pad/(A)/(B) choices, quests that start/finish from memory ("The Brawler", "Rook's Respect") + quest log.
    - M1.5 island blockout: town, houses at each bed, docks on all 3 islands, paths, trees, lighthouse (data/islands/layout.json).
    - M1.7 combat v2: combo 15/18/30, block (C/LB) with guard meter, enemies block when you attack, finisher + Shockwave (R/RB) break guards.
    - M1.8 sailing v2: wind (drifts, seeded), trim Z/X, rowing into the wind, bobbing, crash damage + sinking, mooring at docks (repairs).
    - M1.9: main menu, pause menu (Esc), settings (language EN/PT-PT, mouse, volume, AI talk, simulation depth), HP/guard bars, everything translated.
    - Tests: 210 checks across 15 files, all pass. FPS 70-80 on the dev Mac with the town.
    - M1.6 (2026-11-30): KayKit CC0 models + 76 animations on everyone; Kenney CC0 sound effects (steps, hits, blocks, boat crashes, menu clicks).
- **Phase 1.5 S1-S7 built (2026-11-30), awaiting your review:** death + autosave, coins, characters talk first, grabs/knockdowns, friends who follow, sparring, world seed v0 (new game = new world).
- **M2.1 big islands v1 built (2026-11-30), awaiting review:** 5-8 islands 0.5-2.4 km across with hills, beaches, a town and a dock each; ground streams in around you. Probe: `tests/probe_island.gd`.
- **M2.1c map + fast travel built (2026-11-30), awaiting review:** M opens it; travel to places you've been; people you've met with where/when you last saw them.
- **M2.1d built (2026-11-30), awaiting review:** new games start on a small generated island (mentor + brute + first job), the real game is fully generated, a storm wall rings the sea, T = talk button (pick who), names/traits appear only once discovered.
- **Story decided (2026-11-30):** the storm wall is a curse; your purpose is to uncover the world's mysteries; the curse is fixed, ~99% of the rest is generated. Mechanics + simulation first.
- **M2.3 Living v1 built (2026-11-30), awaiting review:** islanders live on even far away (money, meals, debts, chats, gossip, arguments, fights) and tell you about their day. F3 shows coins/debts/last event.
- **Cheat console + navigation challenges built (2026-11-30):** press ` (backtick) in the game, type `help`. e.g. `tp next`, `reveal`, `coins 500`, `join navy`, `skip 10`, `hazards 0.9`. At sea: reefs and squalls; hire the navigator on the first island (they must like you, 60 coins) and sail more to see fewer.
- **M2.2 factions v1 built (2026-11-30), awaiting review:** government + navy, kingdoms, pirate crews, rebels run their own politics; some islanders serve them; your reputation and joining are earned (talk to a member: "I want to join..."). F3 shows every faction; the map colours islands by ruler.
- **M2.3 follow-ups built (2026-11-30):** jobs make goods, families (they learn you hurt one of them only when told), migration of numbers and people.
- **M2.3 Ledger v1 built (2026-11-30), awaiting review:** each island's population, food, trade, prices, mood and unrest live on; the map shows them for islands you've visited.
- **Next:** M2.2 factions (pirates, navy, world government, kingdoms, rebellions; you can become anything, every path hard). Rebellions can grow from Ledger unrest.
- **Next:** M2.1b island cultures, or the Phase 2 list (factions M2.2, Ledger/Living M2.3). Game title + currency name: waiting for the developer's pick. Translations: later, all languages together.
- **Waiting for you:** M1.10 fun test with 1-2 friends.
- **Awaiting developer (older):** play the 3 stories and say what *should* happen; try AI talk (T) and say what characters should understand / which events each one should have.
- **Next:** see "Next-up plan" in ROADMAP.md (M1.2 sim core is next if no review feedback). Apply that feedback; then M0.5.5 tuning + engine checkpoint; then Phase 1 (M1.1 data layer + save/load — memories must be saved!).
- **Known limits (Phase 1):** no trade yet (needs items/money); one save slot; primitive island shapes; fantasy (not pirate) stand-in models; no ocean/wind/music yet; first AI line can take ~8 s on the dev Mac; reflections on the Mac only run while paused.
- **Known limits (older):** Windows AI server is added but untested (needs a real Windows PC, M4.2); one forced-2B probe run on the Mac returned no reply once (rerun worked, not reproduced); replies are sometimes odd (0.8B model) and drift to Brazilian Portuguese; each event is remembered once; free talk history resets when you leave; memories never fade; witnesses assume the player caused events; "joined the crew" has no effect yet (M2.5); dialogue choices are keys 1-4 only (no controller yet); labels are small from far away; save/load doesn't exist, so memories reset when you quit.
- **M2.1e a full world built (2026-11-30), awaiting review:** towns of 9-16 houses with a market square, inland hamlets on bigger islands, ~4-6x the people, 7 biomes (own colours, heights, plants), forests, rocks, grass and flowers everywhere. Probe: `tests/probe_island.gd` (now prints every island's biome, settlements and people, and shoots a hamlet too). FPS in town on the hot dev Mac 30-38 (the old, emptier town measured 40 the same hour).
- **Bigger houses + islands, honest labels (2026-11-30), awaiting review:** walk-in houses (door, floor, ceiling), bigger islands and start island, labels learned only by really seeing (on screen, line of sight, 3 s of work for a job), fixed-size labels. **Review + rough plan to publishing: `REVIEW.md`** (biggest gap: little for the player to DO; next phase "Something to do").

- **Phase 1.6 "Something to do" built (2026-11-30), awaiting review:** D1 jobs, D2 shop + bag (I), D3 favours from the sim, D4 crew, D5 bounty + posters, D6 homes (buy, bed, chest). Glue: autoload `Errands` (src/view/errands.gd); rules: src/sim/trade.gd, src/sim/asks.gd; test: tests/test_errands.gd. **Next:** the developer plays it, then D7 Fun Test with 1-2 friends (`FUNTEST.md`). Known limits resolved the same day: jobs are saved, houses can be rented by the week, a navy ship hunts you at sea (navy bounty >= 100), indoors the roof hides and the camera looks down into the room, followers never blink out. Still: crew members on land aren't in any island's Living sim.
- **Start island fixed (2026-11-30):** villagers (6-9), square, notice board; the brute is on a named beach with a distance + map marker. Test runner no longer hangs (50-minute hang = leftover AI server holding the pipe). F1 = cheats.
- **C1 done (2026-11-30):** the Ledger runs in C# (exact match with the old GDScript one, then deleted). **Open the project with Godot_mono.app from now on** (the plain Godot.app can't load C#). Next: C2, port factions, Living, trade, asks, traits, memory, worldgen one at a time the same way.
- **C2 done (2026-11-30):** Living + factions run in C# (exact match, then the GDScript rules were deleted). Next: government officials + rebels you can join, and reputation from jobs/favours; then C3 (people as C# data, worldgen + trade/asks move then).
- **Info rule + factions + money x50 (2026-11-30):** see IDEAS. Next: C3 (people as C# data), then C4 (the bigger economy: many goods, businesses, ships with cargo).
- **C3 v1 built (2026-11-30):** ~14,000-20,000 people as C# data, ticked on a background thread; bodies only near you. FPS measured back to back vs the previous commit: sea same, hamlet same, busy town -8..12 FPS (bodies) -> Crowds setting (default 10). Map remembers met islanders. Next: C4 (the big economy: every good, businesses, ships with cargo, the many feeding the Ledger).
- **C4 v1 built (2026-11-30):** markets for timber/iron/cloth, jobs that switch to what pays, shops that open/close, merchant ships, shop prices from the market, raids take goods, map remembers prices. Next ideas: robbing cargo ships, recipes (tools from iron + timber), the many feeding the Ledger's food, bigger islands, the mysteries.
- **Piracy v1 (2026-11-30, ADR-001):** rob merchant ships from your boat (E alongside), hold + fencing, consequences through word + markets. Next: a real boarding fight, NPC pirates/escorts, or the mysteries.
- **Ship fights + boarding fights v1 (2026-12-01, ADR-002):** full suite run 2026-12-01: one failure (the navy test waited too little for real cannonballs to land) fixed and re-run; windowed: town 28, sea 79, hamlet 60, a sea fight 44 FPS (tests/probe_seafight.gd). Next ideas: ship upgrades, crews on the guns, escorts, or the mysteries.
- **Title decided: Dead Reckoning** (2026-12-01): main menu + project name updated. Check name clashes (a 2023 film, a 2022 pirate board game) before any store page. Currency name still open.
