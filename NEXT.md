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
  - Tests: 52 checks across 4 files, all pass. FPS 82–117.
- **Awaiting developer:** play the 3 stories and say what *should* happen (that becomes the design for M1.3/M1.4).
- **Next:** apply that feedback; then M0.5.5 tuning + engine checkpoint; then Phase 1 (M1.1 data layer + save/load — memories must be saved!).
- **Known limits:** memories never fade; witnesses assume the player caused events; "joined the crew" has no effect yet (M2.5); dialogue choices are keys 1-4 only (no controller yet); labels are small from far away; save/load doesn't exist, so memories reset when you quit.
