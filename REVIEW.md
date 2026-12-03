# Dead Reckoning: review, development plan and predictions

Review v4, 2026-12-01, by Claude at the developer's request. v1–v3 were on 2026-11-30. This is an AI review, not a user decision: decisions go in PROJECT_SPEC.md §9, detailed milestones in ROADMAP.md, design decisions in docs/adr/.

**Status: everything works.** The full suite passes after the crew change (2026-12-01, 10 minutes: 33 Godot test files plus the C# checks). In the real window: town 28, sea 79, hamlet 60, a sea fight 44 FPS on the hot 2017 dev Mac.

Size: 58 commits, about 12,000 lines of code (GDScript for the game, C# for the simulation), 33 Godot test files plus 45 fast C# checks.

## v5 (2026-12-03): since v4

- **People:** realistic Quaternius people (outfits, heads, hair, 43 animations) at 1:1 real scale; names follow the body's sex; matte skin and cloth; natural hair colours; each island culture dresses its people differently (cloth tint). A "People detail" setting (low = simple KayKit people) and a more aggressive mesh LOD (-35% triangles in town: 485k).
- **Size:** about 17,400 lines of GDScript + C#, 79 commits, 37 Godot test files + the C# checks.
- **Still true from v4:** the biggest gaps are the mysteries (no hook), music, a unified art look, a real Windows run, and a stranger playing. Nothing in this round changed that order; looks improved the most.
- **Business view: see `FINANCE.md`** (market data, 19,99 EUR price, scenarios, Portugal legal checklist). Short version: legal with a guardian-owned Steam account and an accountant; the typical result for a Steam game is a few thousand euros, a good launch needs ~15,000+ wishlists, so hook + looks + a demo come first.
- **Code review notes:** this round's changes are small and tested. Risks I see: (1) the Rig now relies on texture file names (`T_Peasant_`, `T_Ranger_`, `T_Hair`) to find fabric and hair: a new pack must follow or add the names; (2) the name/body rule depends on the model file starting with "Female": keep that naming for new bodies; (3) FPS on the hot Mac is still not a reliable number: use "Frame cost"; (4) the full suite takes ~25 minutes now (target was 10) and `test_ai_talk.gd` (real 2B model) passes every check but runs past the 120 s limit on this Mac, so `run_all.sh` reports it as failed: raise its limit or move it out of the default run. The full run also found one bug of mine (empty cloth tint printed "Invalid color name"), fixed.

## What changed since v3 (one day)

- **A living population (C3).** Everyone on every island is simulated in C#, about 14,000 people in a normal world (up to 20,000), on a background thread that never stalls a frame. The nearest awake ones get bodies. Their memories and money are kept when the body goes, and the map remembers the ones you met. A "Crowds" setting trades people near you against FPS.
- **A real economy (C4).** Island markets for timber, iron and cloth, made from the real job mix and the land.
  - Prices follow scarcity, and merchant ships carry spare goods to where they pay most.
  - People switch jobs to what pays, and shops open and close.
  - You move prices by buying, and raids take goods.
- **Piracy (ADR-001) and sea fights (ADR-002).**
  - Shipments are real voyages: cargo is at sea until it arrives, and robbed ships never do.
  - Cannons on your boat, real cannonballs, hulls on every ship. Merchants strike their colours or sink.
  - Boarding fights on deck. Pirate ships fight you, rob passing merchants on their own, and can be plundered. The navy can be fought off and even boarded.
- **Crews are people now.**
  - Deck crews are real islanders from the ship's home port (pirates from their hideout, navy sailors from the capital). They remember being boarded and go home to talk about it.
  - Their traits decide whether they fight or give up.
  - Your own crew fights beside you, wants a share of every prize (and remembers if you don't pay), and reacts by personality: the honest dislike robbing honest ships, the greedy love a fat prize.
- **The game has a name: Dead Reckoning.**

## Your vision (spec §2), now

| Spec says | v3 | Now | Still missing |
|---|---|---|---|
| Massive, story-rich world | 🟡 | 🟡 | **The mysteries** (the curse, the storm wall's lore, ruins, clues): still none, and they're the stated main goal. Bigger islands (you asked), roads, landmarks, caves. |
| Freedom, many choices | 🟢/🟡 | 🟢 | Work, trade, favours, crew, homes, every faction, piracy, fighting the navy. Missing: buying and upgrading ships, rising *within* a faction (orders, missions), founding your own crew-faction. |
| Deep combat | 🟡 | 🟡/🟢 | On foot unchanged; at sea, broadsides and boarding. Missing: weapon moves, power schools 2–5, bosses, aiming by hand, moving decks. |
| NPCs with real choices | 🟢 | 🟢 | 20,000 people with jobs, money, families, memories, gossip, information that travels, traits that change behaviour, crews with their own minds. Missing: long personal goals (revenge, ambition, love); the AI talk still reads badly. |
| Visually rich | 🔴 | 🔴 | Unchanged: boxes and cones, no music. Now clearly the biggest gap. |
| Multiplayer later | 🟢 | 🟢 | Sim and view stay apart (C# library, bridges). |

## Risks (ranked)

1. **Looks and sound.** The game's depth is invisible behind a blockout, and no stranger will play long enough to find it. This is now the gap that matters most.
2. **The mysteries don't exist.** There are plenty of systems but no reason to explore.
3. **Windows is still never tested, and the C# and background threads raise the stakes.** It needs the .NET export templates; thread timing can differ by OS.
4. **Nobody else has played.** FUNTEST.md has been ready for a day, and every new feature makes the first test more valuable and more overdue.
5. **Performance:** a busy town is 28 FPS on the dev Mac (target ≥ 45 on a low-end PC). It's held by the Crowds setting. The real fix is cheaper characters (visual phase).
6. **The name clashes:** a 2023 film and a 2022 pirate board game are both called *Dead Reckoning*. Check before a store page (guardian).
7. **Complexity:** five ADRs' worth of systems built in two days. Every one is tested, but the number of ways they interact grows fast. Keep the "test what it touches" rule, and keep the full suite under about 10 minutes.

## Development plan to publishing

| Phase | What | Done when |
|---|---|---|
| **Now** | Fun Test #1 with 1–2 friends. A Windows build on a real PC. The currency name. | Top 3 complaints fixed; the game runs on Windows |
| **The reason to explore** | The curse and the storm wall's lore; ruins, clues and secrets (seed-generated, a few fixed story pieces); bigger islands, island cultures, landmarks | A friend sails off on their own to find out what's out there |
| **Ships and ranks** | Buy and upgrade ships (cannons, hull, hold, crew size); rising within factions (orders, missions); your own crew as a faction | You can go from a rowboat to a feared captain, or an admiral |
| **Look, sound, feel** | CC0 kits (ships, towns, people), music, animations, weather, combat effects, cheaper far characters | A screenshot makes a stranger ask "what game is that?" |
| **Depth and a demo** | Power schools, bosses, long personal NPC goals, the AI talk improved; a free itch.io demo, a devlog, Fun Test #2 | Strangers play the demo for 30+ minutes |
| **Launch** | Polish, translations, accessibility, a Steam page (on a guardian's account), wishlists, beta | v1.0 on Steam |
| **After launch** | Online co-op, then consoles, then macOS | — |

## Predictions

*Honest estimates at the current pace (Claude builds, you review, a few sessions a week, school first).*

| Phase | Effort | Calendar | Confidence |
|---|---|---|---|
| Fun Test + Windows build + fixes | 2–3 sessions + the test | 1–3 weeks | High (the Windows part: Medium) |
| The reason to explore (mysteries v1) | 8–15 sessions + your story decisions | 1–3 months | Medium |
| Ships and ranks | 4–8 sessions | 2–6 weeks | Medium–High |
| Look, sound, feel v1 | 6–12 sessions (asset hunting is slow) | 1–3 months | Medium |
| Depth + a public demo | 15–30 sessions | 4–9 months | Low–Medium |
| Launch-ready v1.0 | — | **≈ 2028–2029** | Low |

What the predictions say:
- **Code has stopped being the bottleneck.** Two days built C3, C4, piracy, sea fights and crews. The pace from here is set by **your decisions (story, art direction), finding assets, and real players.**
- **The likeliest delay:** the art style. Mixing asset packs into one look takes judgement and iterations, not code.
- **The likeliest surprise:** the first Windows build, or the first friend playing. Something works on this Mac that doesn't elsewhere, or a system nobody notices without a hint.
- **The likeliest cut, if time runs short:** online co-op at launch (already post-launch), consoles, and the number of power schools. Not the simulation: it's what makes Dead Reckoning different.

## Honest verdict

The simulation is now deep enough to be the game's identity. Twenty thousand people who remember, trade, gossip and switch jobs. News that sails at ship speed. Crews with their own minds. The danger is building more of it before anyone else plays and before it looks like anything. Next: **a Fun Test and a Windows build (cheap, high value), then the mysteries and the looks**, the two things a new player needs in their first ten minutes.
