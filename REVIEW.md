# Review, development plan and predictions

Review v3, 2026-11-30 (night), by Claude at the developer's request ("your usual review with dev plan and predictions"). v1 and v2 were the same day. This is an AI review, not a user decision: decisions go in PROJECT_SPEC.md §9, detailed milestones in ROADMAP.md.

## Where the game is

**Status: everything works.** The full test run passes (all 29 Godot test files + 28 C# checks, ~9 minutes), and the real game runs in Godot .NET with no errors at the same frame rates (town 38, sea 87, hamlet 60 FPS on the dev Mac).

Two days of work, 49 commits: about 7,600 lines of GDScript (the game, scenes, UI) plus 2,000 lines of C# (the simulation), 29 Godot test files plus 28 fast C# checks.

**Since v2 (the same evening):**
- **The simulation moved to C#** (C1, C2). The economy (Ledger), daily life (Living) and politics (factions) now run as a pure C# library. Each was proven identical to the old GDScript, then the GDScript was deleted. That included a copy of Godot's random number generator, bit for bit, so the dice continue across the bridge. It also found and fixed an old ordering bug in politics.
- **"Nobody knows what nobody told them", everywhere:**
  - Word of what you do travels from island to island at ship speed, and everything reacts only to what's known *there*: posters, soldiers, joining a faction, the navy ship, paying off a bounty.
  - Witnesses need a clear line of sight.
  - Traders only pass on news a ship could have brought.
  - The map shows what you saw on your last visit.
- **Every faction can be joined:**
  - A World Government official on the capital.
  - A secret rebel on each crown or government island. They wear no uniform and only tell a friend.
  - Jobs and favours for a faction's people raise your standing with it.
- **Pirates get famous:** joining a crew puts 1,000,000 on your head, rising to 80,000,000 for a captain, once word gets out.
- **Pirate-world money (×50):** a meal 150, a job 600–2,500, a cutlass 6,000, a house about 7,500, a crime the law sees about 75,000. All rates were rescaled so the world behaves exactly the same (golden numbers prove it). Crime is no longer cheap.
- **Also:** households in every house, four more personality traits, cheats on F1, and a test runner that no longer hangs.

## Your vision (spec §2), now

| Spec says | v1 | v2 | Now | Still missing |
|---|---|---|---|---|
| Massive, story-rich world | 🟡 | 🟡 | 🟡 | **The mysteries** (the curse, the storm wall's lore, ruins, clues) still don't exist, and they're the main goal. Bigger islands (you asked for them, later), roads, landmarks, caves. |
| Freedom, many choices | 🔴 | 🟡 | 🟢/🟡 | Work, trade, favours, crew, homes, every faction joinable, pirate or navy or rebel. Missing: rising *within* a faction beyond titles (orders, missions, commanding people), buying ships, becoming a captain of your own crew-faction. |
| Deep combat | 🟡 | 🟡 | 🟡 | Unchanged: one style, one power, two weapons. Weapon moves, power schools, enemy types, bosses, hit sound and effects. |
| NPCs with real choices | 🟡 | 🟢/🟡 | 🟢 | Strong: memory, rumors, routines, money, debts, families, eight traits, politics, information that travels. Missing: long personal goals (revenge, ambition, starting a business); AI talk still reads badly. |
| Visually rich | 🔴 | 🔴 | 🔴 | Unchanged: boxes and cones, no music. Now the biggest gap. |
| Multiplayer later | 🟢 | 🟢 | 🟢 | The pure C# simulation keeps it clean. |

## Risks (ranked)

1. **Looks and sound.** Nobody else will play long enough to find the deep systems if it looks like a blockout. The fix is known (CC0 kits, music, animations) but it takes real time.
2. **The mysteries don't exist.** They're the stated reason to play. Systems without a reason to explore = a toy.
3. **Windows has never been tested, and now there's C# too.** A Windows build needs the .NET export templates. Every week this waits, the surprise could get bigger.
4. **Scope is running ahead of play-testing.** Two days of building and nobody else has played. The Fun Test kit is ready: it's the cheapest, most valuable next hour.
5. **Performance on the dev Mac:** the busiest town is 30–38 FPS (target ≥ 45 on a low-end PC). It's held by drawing fewer people. C3 must keep the 3D cost flat while the simulated population grows a lot.
6. **C# on consoles:** check what console porting supports for Godot C# before that phase (spec §8.4). It's not a PC problem.
7. **Undecided basics:** the title, the currency name, the pitch, the pillars, Q1/Q11/Q12/Q16. The longer they wait, the more text gets written around placeholders.

## Development plan to publishing

The order is chosen so each phase makes the next one cheaper. Dates assume school first, with slow 11th–12th grade exam years (≈2028–2029).

| Phase | What | Done when |
|---|---|---|
| **Now: test it** | Fun Test #1 with 1–2 friends (FUNTEST.md); the title, pitch and pillars | Their top 3 complaints are written down and fixed |
| **C3: a living population** | Everyone on every island becomes C# data (home, job, money, needs, family); 3D bodies only for the people near you | 20,000+ simulated people at < 2 ms per tick, FPS unchanged |
| **C4: the big economy** | Many goods with stock and price per island, wages from labour demand, businesses that open and close, ships carrying cargo, migration for work and food | Prices and jobs visibly react to a famine, a raid, or you buying out a market |
| **The reason to explore** | The curse and the storm wall's lore, ruins, clues and secrets (99% seed-generated, a few fixed story pieces); bigger islands, island cultures, landmarks | A friend sails off on their own to find out what's out there |
| **Look, sound, feel** | CC0 kits, music, animations, weather, combat effects; **a tested Windows build** | A screenshot makes a stranger ask "what game is that?" |
| **Depth and a demo** | Power schools, bosses, ship types; rising inside factions; a free itch.io demo, a devlog, Fun Test #2 | Strangers play the demo for 30+ minutes |
| **Launch** | Polish, translations, accessibility, a Steam page (on a guardian's account), wishlists, beta | v1.0 on Steam |
| **After launch** | Online co-op, then consoles, then macOS | — |

## Predictions

*Honest estimates, not promises. They assume the current pace: Claude builds, the developer reviews, a few sessions a week, school first.*

| Phase | Effort with Claude building | Calendar (at the current pace) | Confidence |
|---|---|---|---|
| Fun Test #1 + fixes | 1–2 sessions + the test itself | 1–3 weeks | High |
| C3: a living population | 3–6 sessions | 2–6 weeks | Medium |
| C4: the big economy | 6–12 sessions | 1–3 months | Medium |
| The reason to explore (mysteries v1) | 8–15 sessions (plus your story decisions) | 2–4 months | Low–Medium |
| Look, sound, feel v1 | 6–12 sessions (asset hunting is slow) | 1–3 months | Medium |
| Depth + a public demo | 15–30 sessions | 6–12 months | Low |
| Launch-ready v1.0 | — | **≈ 2028–2030** | Low |

What the predictions say:
- **Claude-built code moves much faster than the spec's 2026 estimates** (which assumed you writing the code; it said 2032–2035). What doesn't speed up is **your decisions, the art and sound, and testing with real players.** Those will set the pace from now on.
- **The likeliest delay is not code:** exam years, finding a consistent art style, and the mysteries' design. They need you, not Claude.
- **The likeliest cut, if time runs short:** online co-op at launch (already post-launch), console ports, and the number of power schools. Not the simulation. That's the game's identity now.
- **The most likely surprise:** the first Windows build or the first friend playing will show problems nobody saw on this Mac. Do both early.

## Honest verdict

The simulation is now the strongest thing about the game. Information that travels, factions, money, people with lives: few games this size have that. The game around it is still a blockout without a story reason to sail. Next: **one Fun Test, then C3/C4, then the mysteries and the looks**, testing on Windows along the way.
