# Local AI benchmark (2026-12-13)

Developer: "benchmark those models... test them in a real conversation in the game with the thinking of a player
that doesn't know what the game can do... almost all questions must be answerable like in the real world... and the
person should be able to negotiate."

**Test:** `tests/probe_talk_player.gd` (real game, real talk box, headless). 24 lines a newcomer would try (where am I,
biggest island, a map, buy a ship, feared pirates, the Marines, sleep at yours, lend me coins, join me, 50 then 300
coins, beat up those guys, rob him for 1000 then 2000, teach me to fight, what year, keep a secret, what did I say),
to a fisher and a trader on the start island. Run: `TALK_MODEL=/abs/file.gguf TALK_PEOPLE=2 Godot --headless --path . --script tests/probe_talk_player.gd`.

**PC:** i9-9900K (16 threads), 32 GB, RX 5700 XT, Windows, Ollama's signed llama-server (v0.40.21).
Model files under test live in `llm/bench/` (git-ignored).

## Round 1: same prompts for all

| Model | File | Median reply | AI RAM peak | Verdict |
|---|---|---|---|---|
| Qwen3.5-4B Q4_K_M (game's "best" tier) | 2.7 GB | 2.2 s | 10.2 GB | Good voice, deals worked; invented the world (a "main continent", "Captain Blackbeard", ships floating in the air) |
| Qwen3.5-2B Q4_K_M ("high" tier) | 1.3 GB | 1.6 s | 7.5 GB | Poor: rambles, breaks character ("I cannot generate content..."), read its hidden notes aloud |
| LFM2.5-2.6B Q4_K_M (LiquidAI) | 1.6 GB | 2.0 s | 7.7 GB | Poor: its hidden thinking leaks into replies, real-world facts ("New Guinea"), misreads requests. Needed `--reasoning-budget 0` (it ignores enable_thinking) |
| LFM2.5-8B-A1B Q4_K_M (LiquidAI) | 4.8 GB | 7.6 s | 8.0 GB | Unusable: narrates instead of speaking, `<think>` tags, slow on this server |
| Gemma 4 E4B Q4_K_M (unsloth) | 4.6 GB | 6.3 s | 9.9 GB | Nicest voice, always in character, never invented names; but never recognised a deal request, 3x slower |

## The game-side fixes (the real cause)

Every model invented places and people because the game never told them any. Fixes (1.0.7):
- `dialogue_box._world_note`: what the person really knows (information rule): their island and its ruler, the date,
  the dock (boats sold there) and shipyard with directions, nearby islands by name/distance/direction (sailors and
  traders know further: `KNOWS_KM`), the biggest island they've heard of, the pirates on their island's notice board,
  "nobody here sells sea charts, there are no inns".
- Deal reading sees the conversation: the deed extraction gets the last two exchanges; the label step gets the line
  before; several worked examples for "asks_deed"; and a plain game rule: a sum named right after a deal = haggling.
- `--reasoning-budget 0` on the AI server (no hidden thinking for any model).

## Round 2: with the fixes

| Model | Median | Deals recognised | Verdict |
|---|---|---|---|
| **Qwen3.5-4B** | **2.7 s** | **12 of 12** | Real island names, real dock directions, real pirates from the notice board, the date; the fisher took 300 coins to come along (the game decided); honest people refused to rob for any price. Quirk: says numbers wrong sometimes ("thirty" for 300). |
| Gemma 4 E4B | 11.5 s (44 s first line) | 0 of 12 | Still lovely prose, still no deals; too slow |

## Decision (recommendation)

Keep **Qwen3.5-4B**. No candidate was both faster and better. The 2B is clearly worse, but the developer chose to
keep it for weaker PCs (under 16 GB RAM / 12 threads) rather than give them the 4B or no AI (2026-12-13).
Open: the AI server peaks at ~10 GB RAM on this PC with 3 slots x 6144 context: worth measuring a smaller context.
