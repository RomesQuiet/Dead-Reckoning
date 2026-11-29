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
