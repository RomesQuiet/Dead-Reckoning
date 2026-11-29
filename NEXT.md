# Next (resume note)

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
- **Awaiting developer:** play the 3 stories and say what *should* happen; try AI talk (T) and say what characters should understand / which events each one should have.
- **Next:** see "Next-up plan" in ROADMAP.md (M1.2 sim core is next if no review feedback). Apply that feedback; then M0.5.5 tuning + engine checkpoint; then Phase 1 (M1.1 data layer + save/load — memories must be saved!).
- **Known limits:** Windows AI server is added but untested (needs a real Windows PC, M4.2); one forced-2B probe run on the Mac returned no reply once (rerun worked, not reproduced); replies are sometimes odd (0.8B model) and drift to Brazilian Portuguese; each event is remembered once; free talk history resets when you leave; memories never fade; witnesses assume the player caused events; "joined the crew" has no effect yet (M2.5); dialogue choices are keys 1-4 only (no controller yet); labels are small from far away; save/load doesn't exist, so memories reset when you quit.
