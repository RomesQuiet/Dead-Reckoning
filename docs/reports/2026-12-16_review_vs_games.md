# Dead Reckoning vs other games (review, 2026-12-16)

Judged from screenshots taken today (docs/screenshots/2026-12-16/), the talk test (tests/probe_talk_player.gd) and
the code. Not from playing in a window. "AA" here means games like Assassin's Creed IV: Black Flag, Sea of Thieves,
Skull and Bones (pirate open worlds), Red Dead Redemption 2 (people), Kenshi / Mount & Blade (living sandbox).
Each line: where we stand, the gap, the next step. Ordered by how much a player would notice it.

## Where Dead Reckoning is already ahead
- **Talk**: free typed talk with people who only know what reached them (information rule), haggling deeds, quests
  made by the AI with the giver's own terms. Black Flag and Sea of Thieves have fixed lines only. First words in
  ~1.1 s on a mid PC (after today's streaming) is playable; AI-NPC demos often take 2-5 s.
- **Simulation**: a million people with jobs, food, money, migration, rumours at ship speed, a world order of pirate
  crews and Marine units. Closer to Kenshi / Mount & Blade than to any AA pirate game.
- **Sea**: real wind field, currents, a simulated ripple field, boats that heel and drift. Deeper than Black Flag's sea.

## Gaps, biggest first
1. **People (look)**: low-poly Quaternius bodies, stiff faces, few outfits. Black Flag/RDR2 are a generation ahead;
   this is the first thing a player sees up close. Next: better CC0/CC-BY character models (needs the developer's OK
   to download and a style decision), facial blend shapes; meanwhile skin shading (subsurface) and more outfits.
2. **Light and air**: was flat and grey (fixed in part today: sun/ambient balance, contrast, SMAA). AA games use
   global illumination and strong colour grading. Next: SDFGI or SSIL on "ultra" only, a per-hour colour grade (LUT),
   god rays already exist; a warmer sky gradient.
3. **First minutes / goals**: AA games open with a guided scene. Here: a mentor and a brute, then open sandbox.
   Added today: "What now?" hints. Next: a short scripted first hour (wake on the beach, first job, first sail),
   objective markers in the world for every hint.
4. **Menus**: parchment book is on-theme, but pages were mostly empty, the title was a gradient. Fixed today:
   title backdrop from the game itself, Settings opens on useful rows, the talk box fits its text. Next: journal with
   quest details and a map pin per quest (like Black Flag's), controller-first focus everywhere.
5. **Trade**: Black Flag/Port Royale let you buy cheap and sell dear between ports. Added today (pass 3): cargo by the load, prices that move with stock, prices you remember. Next: more goods, price rumours, a chart page.
6. **Towns**: code-built houses are varied; squares were meadows (fixed). Next: people doing visible work at
   stalls and docks, carts, laundry, crates: AA towns are dense with small props.
7. **Ships and sea up close**: good shapes; docks were orange boxes (fixed: planks). Next: sea foam trails and
   whitecaps near ships, rope rigging, crew on deck animations (Sea of Thieves' strong point).
8. **Combat feel**: parries, mastery, guns, hit-stop, camera shake and damage numbers exist. AA games add sparks,
   dust and layered sounds on every contact. Next: sparks on blocks and parries, dust on knockdowns.
9. **Sound**: CC0 music + ambience. AA games have voiced lines. Next: none soon (text-to-speech locally would cost
   RAM the AI already uses).

## What NOT to chase
- Photoreal faces or hand-made cutscenes: no team for it. The simulation + talk is the game's edge; spend there.
- More systems before the first hour feels guided: the sandbox is already wide.
