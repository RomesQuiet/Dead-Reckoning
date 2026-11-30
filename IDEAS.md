# Ideas ("not now" backlog)

## AI talk (from M0.5.7)
- Save/restore each character's AI cache to disk (llama-server `--slot-save-path`) so the first typed line is ~3 s instead of ~6-9 s.
- Stream the reply word by word (feels faster).
- Windows llama-server build for the PC launch (M4.2); Linux/macOS-arm builds later.
- Rumors: AI-written gossip from memories (Tess telling others what she saw).
- PT-PT tone: the model drifts to Brazilian Portuguese; add a PT-PT example line per character.
- Bigger optional model for strong PCs (Settings: "AI quality").


## Brainstorm 2026-11-29 (developer ideas + Claude's verdict)
- **"Simulation depth" setting: the 2B model does characters' own thinking.** YES, as *reflection*, not every decision. The LLM thinks rarely (end of an in-game day, after big events, while sleeping/sailing/loading), only for important nearby characters, and picks from allowed lists (new goal, opinion of a faction, a rumor to spread). The Utility AI still executes. Setting = Off / Light / Deep (how many characters reflect, how often). Never during combat/gameplay frames. Fits M1.3 / M2.x.
- **A light AI that decides faction moves and world events instead of calculations.** PARTLY. LLMs are *worse* than math at numbers and consistency (armies, gold, population) and aren't deterministic (saves, bugs, co-op). Keep rules/math for the simulation; use the LLM as a "storyteller/director" that picks which event from a list fits the current drama and writes the news, rumors, bounty posters. A cloud "AI from us" would cost money per player and need internet (spec: offline core). A custom-trained small model = Phase 3+ at the earliest. Fits M2.2 (factions) + M2.6.
- **Population: numbers per region (city-state, metropolis), detailed citizens on the player's island (Cities: Skylines 2 style).** YES, this is simulation LOD (already M2.3). Far islands = statistics (population, food, wealth, control, mood) per world tick. Current island = a few hundred real agents (home, job, routine), the rest still statistics; people are "materialized" from the numbers when you arrive and folded back when you leave; named/important characters always persist. Cap agents for the low-end PC (CS2-level per-citizen sim is too heavy).
- **Names for the two simulations:** **Ledger** = numbers-only sim of far regions (city-states, metropolises: population, food, wealth, control, mood). **Living** = detailed people sim on the player's island (home, job, routine, relations).
- **Everyone you met stays simulated in Living detail.** VIABLE WITH A CHANGE: people you met become *known persons* forever, but off-island they get a cheap "life summary" tick (moved, new job, married, died, joined a faction); full Living detail only when they're on your island. Otherwise thousands of met people = too heavy for the low-end PC.
- **"Cache clearing" of unimportant people** (e.g. answered "where is the cave?" once). YES. Importance score = interactions + memory weights + story role + time since last seen; below a threshold they fold back into Ledger numbers. Keep a tiny trace (name/face seed) so a returning player isn't confused.
- **Random names, known only after they tell you.** YES, cheap. Generated from a seed per island culture; shown as "Fisher"/"Stranger" until an "introduced" memory event; the AI is only allowed to say the name once that event exists.
- **People interact with each other in Living** (talk, trade, friendships, fights, rumors). YES, rule-based with the same memory + Utility AI (no LLM except text near the player); tick slowly (e.g. once per in-game hour) to stay cheap. Fits M2.3 + rumors (M1.3).

## Every developer idea so far, with status (kept up to date; newest first)
Status: ✅ built (awaiting review) · 🔨 being built · 📋 planned (ROADMAP) · 💭 later / not scheduled.

- **Information has to reach people** (developer, 2026-11-30: "they only turn against you if they get the info"): nobody knows what they weren't told. Families learn you hurt one of them only from the victim (over dinner, same island), a witness, or gossip. ✅ Rule for everything the sim does: knowledge travels through people.
- **You can become anything** (2026-11-30): a pirate, the navy, the world government, a king, a rebel, anything; but **every path is difficult**: you rise by fighting and by dealing with people (interaction), never by picking it from a menu. 📋 M2.2 factions + M2.4 reputation (ranks, joining, betraying, founding your own).
- **Everything below is part of the simulation** (2026-11-30): the Living sim, **pirate mechanics**, **navy (marine) mechanics**, a **world government**, **many kingdoms**, **rebellions**. ✅ Living sim v1 (M2.3: money, meals, debts, chats, gossip, arguments, fights, diaries); the rest = M2.2 factions (pirates, navy, world government, kingdoms, rebels, merchants) on top of it.
- **Story: a few fixed pieces + ~99% seed-generated mysteries** (2026-11-30): the curse (and its core lore) is fixed; almost everything else you discover is generated from the seed. **Many purposes, endless paths.** First the mechanics and the simulation, then the story. 📋 Phase 3 (story) after Phase 2 (simulation); the generated mysteries need the Ledger/Living sims and factions to hang on.
- **No "walk up and press talk"** (2026-11-30): characters talk to you on their own and can turn to face you while they speak. At ANY moment you press one talk button (T for now; a proper UI later) and it lists **the people who just said something to you** and **the people you can talk to within a certain radius**; you pick who to answer. "That's what current games do; I want to be different." ✅ v1: T (or right-stick click) opens "Who do you talk to?" (people who spoke to you in the last 30 s within 25 m first, then everyone within 10 m), E no longer talks; people turn to face you when they speak. The final UI is designed with the UI pass.
- **Names and traits are discovered, not shown** (2026-11-30): what's written above a person (name, traits) appears only once you've **talked to them**, or **seen them do something** or **seen them react to something**; it fills in dynamically. ✅ v1 for generated people: nothing over their head at first; name after they introduce themselves; seeing them attack = "rough", flee = "timid", help = "helpful", watch = "curious", block = "a fighter", come to talk = "friendly", work = their job; health only while hurt. (The test world's hand-made cast keeps full labels.)
- **You start on a SMALL island, a light tutorial** ("just so the player understands roughly how it works"), and it is **generated too** (2026-11-30). ✅ 140-190 m island, a mentor who explains things + gives the first job, a brute who grabs, your boat at a dock facing the first island (450-1100 m away).
- **Every playthrough different, a completely dynamic world** (2026-11-30): the hand-made starter islands and cast leave the real game (kept only as the test world). ✅ the real game (src/view/main.tscn) is fully generated; tests use tests/fixtures/handmade_world.tscn.
- **The world is infinite (it's seeds), but has a barrier that means something in the game** (2026-11-30). ✅ the barrier: a storm wall 5.8-6 km out (pushes your boat back, batters the hull, on the map); what it means: ❓ the developer's call. Claude's options: (a) the Edge: beyond it lies the endless unknown, crossable later with a better ship / crew / reputation; (b) a curse or a power holds it, and finding out why is the main story; (c) each crossing leads to a new seeded sea (new world, same character). Endless generation past the barrier is planned for when it can be crossed (generate sea areas on demand as you approach; needs floating-origin shifting beyond ~10 km).
- **Generated quests and story beats** (follows from a fully generated world, 2026-11-30): the hand-made quests (The Brawler, Rook's Respect) only exist in the test world; the start island gets a generated version. 📋 more generated quests later.
- **Only run the tests a change touches** (2026-11-30). Workflow (CLAUDE.md).
- **The terrain and the characters are generated too** (2026-11-30, the developer checking that Claude knows): yes for the big islands (terrain, town, houses, trees, dock) and all their people (name, job, traits, coins, routine, model, AI persona). NOT generated yet: the 3 small starter islands near the start and the hand-made cast (Mira, Rook, Tess, the 2 Brawlers) with their stories and quests. ❓ Open question for the developer: should those become generated too (e.g. a generated start island with the same story beats)?
- **Map** (2026-11-30): a map with the different places, all the islands, **fast travel**, and **the people you've met: where and when you last saw each one**. ✅ M2.1c (map, fast travel to places you've been, last-seen people); places inside islands later.
- **Islands about half the size of One Piece's islands**, in **various sizes** (2026-11-30; earlier the same day: "the size or 3/4 the size"). ✅ M2.1 v1 (0.5-2.4 km across, terrain + streaming); the hand-made starter islands are still small.
- **Islands with different traits and cultures** (2026-11-30). 💭 ROADMAP M2.1b.
- **The people you meet (and the specific people the sim follows) live simulated money and social lives, and what they say matches it** (2026-11-30). ✅ v1 (M2.3 Living: coins, meals, debts, friendships/feuds, a diary they talk about); more (jobs that make goods, families) in M2.3c.
- **Translations later**: no Portuguese or other languages while building; all done together later (2026-11-30). Decision (spec §9).
- **The world should be much more dynamic** (2026-11-30). ✅ Phase 1.5 (talk first, rough moves, friends, spar, world seed); more in Phase 2.
- **Open-world, seed-generated sandbox** (2026-11-30). ✅ S7 v0 (generated islands + people, new game = new seed).
- **Characters talk to you without you starting it** (2026-11-30). ✅ S3 (passing lines; they come over when they have news).
- **Rough characters try to catch you or knock you down** (2026-11-30). ✅ S4 (grab + mash to escape, knockdown).
- **Death is real: you go back to your last save** (2026-11-30). ✅ S1 (plus autosave).
- **Currency** (2026-11-30). ✅ S2 (coins). Its name comes with the title.
- **An epic game title, like "Sea of Thieves"** (which is taken) (2026-11-30). 💭 Waiting for the developer's pick; ideas so far: Saltborne, Tidebound, Wake of Legends, Brine & Glory, Driftcrown (not yet checked against Steam/trademarks).
- **A friendly-fight mode, battles for fun** (2026-11-30). ✅ S6 (spar).
- **Characters can become your friends** (2026-11-30). ✅ S5 (friends follow you and help).
- **Write in Portuguese, Claude answers in English** (2026-11-30). ✅ skill `portuguese-in-english-out` (workflow, not the game).
- **Real character models, animations and sound from free CC0 packs** (2026-11-30). ✅ M1.6 (KayKit models, Kenney sounds).
- **Everyone you met is always simulated, with "cache clearing" of unimportant people** (2026-11-29). 📋 M2.3b (verdict above).
- **Random names, known only once they introduce themselves** (2026-11-29). ✅ for generated people (S7); 💭 for the hand-made cast.
- **People interact with each other** (talk, trade, friendships, fights) (2026-11-29). 📋 M2.3 Living; rumors already ✅.
- **Names for the two simulations** (2026-11-29). ✅ **Ledger** (far regions, numbers) and **Living** (your island, real people).
- **Population numbers per region + a Cities: Skylines 2 style simulation on your island** (2026-11-29). ✅ Living v1 (every island's people live on); ✅ Ledger v1 (every island's population, food, trade, prices, mood, unrest).
- **A light AI that decides faction moves and world events** (2026-11-29). 📋 M2.2 (AI storyteller picks from allowed events; math owns numbers).
- **A simulation depth setting; the 2B model does characters' own thinking** (2026-11-29). ✅ setting + nightly reflection (M1.3/M1.9).
- **Good performance on the median Steam PC; a low-end gaming PC that plays Fortnite must still play ours** (2026-11-29). Decision (spec §9); AI tiers ✅.
- **A really light local AI with orders, and a text box to really talk to characters**, shipped in the repo (2026-11-29). ✅ M0.5.7.
- **Claude builds everything, the developer only reviews; the .md files are the memory; always check the physics; plan with milestones** (2026-11-29). Workflow (CLAUDE.md).
