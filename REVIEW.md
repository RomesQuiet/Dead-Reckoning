# Review: the game vs. PROJECT_SPEC.md, and a rough plan to publishing

Review v2, 2026-11-30 (evening), by Claude at the developer's request ("make the review again"). v1 was the same morning. This is an AI review, not a user decision: decisions go in PROJECT_SPEC.md §9, detailed milestones in ROADMAP.md.

**A correction to v1:** v1 said "factions don't act yet" and "people don't travel between islands". Both were wrong. Factions already raid, hunt pirates, annex islands and rise up every game day (src/sim/factions.gd), and people already migrate away from famine and unrest (the Ledger, and Living follows some of them).

## What changed since v1 (one day)

v1's biggest gap was **"there's little to do"**. Phase 1.6 filled it:

- **Work:** ask fishers, farmers, traders, soldiers or navigators for a job, then carry their things to them for pay.
- **Shopping:** shops whose food prices follow the island's hunger, and a bag (I) with food, bandages and weapons.
- **Favours from the world:** someone's real problem right now, such as a debt owed to them, hunger, or a bully next door.
- **Crew:** friends join you, sail and fight beside you, and leave if you turn on them.
- **Bounty:** crimes the law sees put a price on you, with WANTED posters, soldiers who come after you, a navy ship that hunts you at sea, and a way to pay it off.
- **Homes:** buy or rent a house, sleep in your bed to save, keep things in your chest, and an indoor camera that sees into the room.

Also: four more personality traits that change behaviour (greed, honesty, loyalty, pride); households in every house; a start village with people and a brute you can actually find; working cheats (F1); a test runner that no longer hangs; and **the simulation started moving to C#** (the Ledger is done, an exact match with the old GDScript version).

Size now: 47 commits, 29 Godot test files plus a C# test suite, about 8,200 lines of game code (src + csharp).

## Your vision (spec §2), now

| Spec says | v1 | Now | What's still missing |
|---|---|---|---|
| Massive, story-rich open world | 🟡 | 🟡 | Size and towns are there. Missing: **the mysteries** (the curse, the storm wall's lore, ruins, clues: the stated main goal still doesn't exist), roads, fields, caves, landmarks, and islands as big as you want them (you said: bigger, later). |
| Complete freedom, many choices | 🔴 | 🟡 | Things to do now exist. Missing: **two factions can't be joined** (government, rebels: nobody to ask); helping a faction's people doesn't raise your standing with it; no way to rise in a faction beyond rank titles; no own ship upgrades or a second ship. |
| Deep combat | 🟡 | 🟡 | Unchanged: one fighting style + one power + two weapons (club, cutlass) that only add damage. Missing: weapon moves, power schools 2–5, enemy types, bosses, hit sounds and effects. |
| NPCs make real choices, change the world | 🟡 | 🟢/🟡 | Memory, rumors, routines, money, debts, families, migration, eight traits, faction politics all run. Missing: the **AI talk still reads badly** (waiting for your concrete bad examples); people don't pursue long goals (start a business, take revenge, seek power); island cultures (M2.1b). |
| Visually rich | 🔴 | 🔴 | Unchanged: boxes and cones. Real CC0 kits, more animations, weather, sky, **music (none)**. The biggest gap now, together with the mysteries. |
| Single-player first, multiplayer later | 🟢 | 🟢 | Sim and view stay apart; the C# library makes it cleaner still. |

## Constraints and process (spec §1, §5–§7)

- **Windows still never tested**, and C# adds to it: exports now need the Godot .NET export templates and a .NET runtime. **Test a Windows build soon.** This risk grew today.
- **C# on consoles:** verify what console porting supports for Godot C# before the console phase (spec §8.4). It's not a problem for PC.
- **Performance:** the busiest town is 30–38 FPS on the hot dev Mac (target ≥ 45 on a low-end PC). It's held by drawing fewer, cheaper people. The real fix is lighter character models and lower-detail models for far-away people (visual phase).
- **Still undecided:** the title, the currency name, the pitch, the design pillars, the world bible, Q1/Q11/Q12/Q16 (spec §5).
- **No Fun Test yet.** The kit is ready (FUNTEST.md). This is now the most valuable next hour: it's the first time someone else plays.
- **Guardian:** still needed for store accounts later (Q4, Q17).

## Honest verdict

The game now has a loop: work, earn, buy, help, fight, get wanted, sail away, come home. The two biggest gaps are the **reason to explore** (the mysteries, the story's core) and **how it looks and sounds**. The C# move is the right base for the deep simulation you want (Cities: Skylines 2 depth). But it's plumbing: players won't see it until C3/C4 (thousands of people, a real economy). Keep C2 moving without letting it eat all the time that should go to the first two.

## Rough plan to publishing (updated, still vague)

1. **Now → early 2027: finish the base**
   - C2: the rest of the simulation into C#.
   - Fun Test #1 with friends.
   - Factions you can join and rise in (government, rebels, reputation from jobs and favours).
   - The title, the pitch and the pillars.
2. **2027: a world worth exploring**
   - The curse and the storm wall's lore, ruins, clues, the first mysteries.
   - Bigger islands, island cultures, roads and landmarks.
   - C3: thousands of simulated people.
3. **2027–2028: look, sound, feel**
   - CC0 kits, music, animations, weather, combat effects.
   - **A tested Windows build.**
4. **2028–2030: depth and a demo** (slow in exam years)
   - C4: the full economy (every good, jobs, businesses, shipping).
   - More powers, bosses and ships.
   - A free itch.io demo, a devlog, Fun Test #2.
5. **≈2030+: launch** (the spec's realistic window is 2032–2035)
   - Polish, translations, accessibility.
   - A Steam page (on a guardian's account), wishlists, beta.
6. **After launch:** online co-op, then consoles, then macOS.
