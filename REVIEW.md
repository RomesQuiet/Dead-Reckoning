# Review: the game vs. PROJECT_SPEC.md, and a rough plan to publishing

Written 2026-11-30 by Claude at the developer's request ("make a review about the game and what is missing of the first md; a plan until publishing, very vague"). This is an AI review, not a user decision. Decisions go in PROJECT_SPEC.md §9. The detailed milestones stay in ROADMAP.md.

## Where the game is (Phase 1.5 / early Phase 2)

Built, playable and tested (one Godot project, ~40 commits, headless test suite plus physics probes):

- **A world from a seed.** 5–8 islands 0.8–3.2 km across, a generated start island, terrain that streams in, 7 biomes with their own plants and rocks, towns plus inland hamlets, and houses you can walk into. There's a map with fast travel, and a storm-wall edge.
- **People who live.** Names you only learn by talking, routines (work, eat, sleep), memory that fades, rumors, opinions, friends, families, rough characters, sparring, and a hired navigator. There's a per-island Ledger (food, wealth, mood, who rules) and an optional local AI for talk and bedtime reflection.
- **Fighting.** A 3-hit combo, block and guard break, dodge, one power (shockwave), grabs and knockdowns, and enemies that use the same AI as everyone.
- **Sailing.** Wind, sail trim, rowing, docking, boat damage.
- **Plumbing.** Save/load with versions, death plus autosave, coins, a menu and settings, controller input, cheats, data in JSON.

## What the first spec asks for that is still missing

### Your vision (spec §2)

| Spec says | Status | What's missing |
|---|---|---|
| Massive, story-rich open world | 🟡 The size is there | Things *in* it: roads, fields, ruins, caves, landmarks, interiors with furniture, secrets to find. The world's **mysteries** (the curse, the storm wall's lore) don't exist yet, and that's the stated main goal. |
| Complete freedom, many meaningful choices | 🔴 The biggest gap | You can walk, talk, fight and sail, but there's little to *do*: no jobs for you, no shops or trade, no joining a faction, no bounty, no crew beyond one navigator. This is your own complaint ("only a tiny bit we can do"). |
| Deep combat (styles, powers, tactics) | 🟡 A good base | Weapons, more power schools, enemy types, bosses, and hit feel (sound, effects). |
| NPCs make real choices and change the world | 🟡 Inside one island | Factions don't act yet (raids, wars, rebellions), people don't travel between islands, and what they do rarely changes something you can see. AI talk works but reads badly. |
| Visually rich, not AAA | 🔴 Still a blockout | Houses, plants and props are primitive shapes. It needs real CC0 kits (houses, ships, props), more animations, weather and sky, music (none yet), and more sounds (only footsteps, hits and menu clicks now). |
| Single-player first, multiplayer later | 🟢 On track | The sim and view are kept apart, as planned. |

### Constraints and process (spec §1, §5–§7)

- **Windows is the launch platform, but no Windows build has ever run.** This is the biggest technical risk. Test a Windows export early, not in Phase 4.
- **Not decided yet:**
  - The title, the currency name, and the one-sentence pitch (§7.1).
  - The 3–4 design pillars (§7.2).
  - A short world bible: factions, power schools, the curse (§6.9).
  - Q1 (hours per week), Q11 (what wins when time is short), Q12 (playthrough length) and Q16 (sell or free).
- **No Fun Test yet** (M1.10): nobody besides you has played it. The spec's rule is "if it isn't fun small, don't expand", and we've expanded anyway.
- **The Phase 0.5 sign-off** (M0.5.5: "fun at tiny scale", stay on Godot?) is still open.
- **Publishing needs a parent or guardian** for store accounts and payouts (Q4, Q17). Mention it to them early.

## Honest verdict

The systems are ahead of the game. There's a lot of simulation, but the player can't yet *use* most of it: no clear loop of "I want X, so I go do Y, and the world reacts". So the next big step isn't more systems. It's **giving the player things to do that use the systems we already have.** After that comes looks and sound, so other people enjoy playing it.

## Rough plan to publishing (vague on purpose)

Dates assume school comes first, and that the 11th–12th grade exam years (≈2028–2029) are slow.

1. **Something to do** (now → early 2027)
   - Jobs, a shop and trading, a few crew members, bounties.
   - Quests that come from the sim: someone's hungry, a debt, a fight.
   - Furnished interiors.
   - Pick the title, pitch and pillars.
   - First Fun Test with 1–2 friends.
2. **A world that moves** (2027)
   - Factions act: pirates raid, the navy hunts, kingdoms argue.
   - People sail between islands, and island cultures differ.
   - The first mysteries: ruins, clues, the curse.
3. **Look, sound, feel** (2027–2028)
   - Real CC0 asset kits, music and sounds, more animations, weather.
   - Combat juice.
   - **The first Windows build, tested on a real PC.**
4. **Content and a demo** (2028–2030, slow in exam years)
   - More powers, bosses, ship types, story arcs and biomes.
   - A free demo on itch.io, and a small devlog or community.
   - A second Fun Test.
5. **Launch** (≈2030+, the spec's realistic window is 2032–2035)
   - Polish and optimization (median Steam PC, a low-end PC still OK).
   - Translations, accessibility.
   - A Steam page (guardian-owned), wishlists, beta, launch.
6. **After launch:** online co-op, then consoles, then macOS. Mobile maybe never.
