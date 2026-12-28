# Dead Reckoning: review brief

State on 2026-12-28, version 0.14.0-alpha. This page is complete on its own: you need no other file.

## Your task, reviewer

Comment on this project. Be blunt and specific. You cannot see the game or the code, so say when you are guessing and do not invent features.

Answer in this form, under 500 words:

1. **Strongest thing** (1-2 lines).
2. **Three biggest risks**, worst first, each with one fix.
3. **Cut or pause:** what would you drop, and why?
4. **Missing:** what would a player expect that is not here?
5. **Next three steps**, in order, small enough for a part-time solo developer.
6. **Scores 1-10:** idea, scope, chance of finishing, chance of selling.

If you can only read part of this page, read "In one paragraph", "Aims", "Weak points" and "Questions", and say which parts you read.

## In one paragraph

An open-world pirate sandbox for PC (Windows), third person, single player. You sail between generated islands, fight, trade, take quests, join pirates or the Marines or fly your own flag, and talk to people by typing. A small AI model running on your own computer words their answers. The world goes on without you, and people only know what they saw or were told. Built by one part-time beginner developer, with an AI (Claude) writing the code.

## Aims (long term)

- A large, living open world inspired by One Piece-style adventure, with original names and characters.
- Freedom: choose your own path, several ways to solve a problem, decisions that matter.
- Deep combat with different styles and powers.
- People who decide for themselves, remember, change, and help or oppose you.
- Good looking without a big-studio budget.
- Single player first, multiplayer later. PC first, then consoles, then macOS.
- To be sold: 14.99 USD on Steam.

## Objectives (next)

| Objective | When |
|---|---|
| Strangers play it and say what is boring | now, not done yet |
| Settle the game's name and rename "World Government" and the Marine ranks | before a store page |
| An adult opens the Steam account | before a store page |
| Steam store page | May 2027 (proposed) |
| Free demo in Steam Next Fest | October 2027 (proposed) |
| Release | March 2028 (proposed) |

## Rules the project keeps

- Nobody knows what nobody told them: news travels at ship speed, for people, posters, maps and menus.
- The AI never changes game numbers. It only words replies and picks from actions the game allows.
- Nothing comes from nowhere: ships, crews, food and money are taken from the world's stores.
- Only free assets whose licence allows selling.
- Runs offline. No server costs.

## Features built

Built and covered by automated tests, many of them little played by a person.

- **World:** seeded generation of 26-34 islands in a sea 100 km across, towns that grow their own streets, mountains, rivers, lakes, day and night, currents, surf. Weather that builds up: drizzle, thunderstorms with lightning, snow, mist, rainbows. A new seed makes a new world.
- **Sailing:** wind and sail trim, waves that follow the wind, bow waves, a step-by-step sailing guide, reefs, sinking, taking over ships, broadsides with crewed cannons, boarding, shipyards, ship upgrades and looks.
- **Combat:** combos, block, parry, dodge, lock-on, blades, guns, thrown weapons, fighting styles, knockouts, techniques you assemble.
- **Stealth:** sight, light and noise, takedowns, pickpocketing, searches.
- **Moving:** vaulting over fences and low walls at a run, climbing, swimming; surf can knock you off your feet.
- **People:** up to about a million simulated (near you in detail, far away as numbers), daily routines, jobs, families, temperaments, memory, rumours, local customs and feasts.
- **Factions and economy:** pirate crews and Marine units with named officers, markets and prices, cargo trade, bounties, ranks, your own name and flag.
- **Quests:** requests from people's real problems, notice-board jobs, chains of steps, treasure maps, delivery contracts.
- **Talk:** type anything; a local model (Qwen 3.5, 2B or 4B) reads it and answers. Menus work with the AI off.
- **Menus and help:** character creator, a detailed map (search, named flags, ruler, legend) that shows only what you know, journal, saves, settings with quality presets, first-time guide and hints.

## Technology

Godot 4.6 (.NET), GDScript for the game and C# for the simulation, Forward+ renderer, Jolt physics. Automated headless tests. Frame rates on a mid-range PC (RX 5700 XT), a million people, measured at 0.13.0: about 80-120 fps on Low at 720p, 64-86 on High at 1080p (not measured again for 0.14).

## Version history

Work started 2026-11-29. About 300 commits in one month.

| Version | Date | Main changes |
|---|---|---|
| 0.0.1 | 11-29 to 11-30 | Movement, sea, boat, combat toy, first AI talk, saves, sandbox, big islands, map |
| 0.0.2-0.0.3 | 12-01 to 12-11 | Generated towns, economy, factions, sea fights, world order of crews and Marines, weather and time |
| 0.0.4-0.0.9 | 12-12 | New renderer, real water, sea weather, Jolt physics (biggest town 11 to 90 fps) |
| 0.0.10-0.1.0 | 12-13 | Persuading people to do deeds, levels, sinking and prize ships, first tested Windows export |
| 0.2.0-0.2.5 | 12-16 to 12-17 | Art and building detail, grown quests, cargo trade, freeze and stutter fixes |
| 0.3.0 | 12-26 | Realism pass: new people, character creator, faces, towns, night, sea |
| 0.4.0 | 12-26 | New menus, reflections, lock-on |
| 0.5.0-0.5.2 | 12-26 | One wind, hair, fighting styles, new ships, play-test fixes |
| 0.6-0.7 | 12-26 | Finite world resources, people remember wrongs, no load freezes, own sound system |
| 0.8-0.10 | 12-26 | Every fight has a reason and a way out, landmarks, stealth, people know local history |
| 0.11 | 12-27 | Ships that steer, weapons arsenal, thefts found out, talk seven times faster |
| 0.12.0 | 12-27 | Island customs and feasts, plain requests acted on, midnight freeze fixed |
| 0.13.0 | 12-27 | Sea that follows the wind, simulated surf, one spray for all water, map rebuilt, vaulting, cheaper crowds |
| 0.14.0 | 12-27 to 12-28 | Weather that builds up, no water inside ships, solid deck objects, clearer sailing guide, cheaper on-screen display, sea reflection fixes |

All dates are 2026. Version 1.0.0 is reserved for the Steam release.

## Weak points (as we see them)

- No outside person has played it, so nobody knows if it is fun.
- Very wide: many systems, little depth or polish in several.
- One beginner, part time, depending on an AI for the code and on a paid subscription.
- The name is already used by another game on Steam ("Dead Reckoning: The Long Drift") and by a board game.
- Generative AI is disliked by part of Steam's buyers, and Steam requires it to be disclosed.
- Characters, animation and faces are below what paid games show.
- The AI's small talk is limited.
- Stealth is new and its fun is untested.

## Money forecast (guesses, not data)

About 5 EUR reaches the developer per copy at 14.99 USD. Over three years: middle outcome about 4,300 EUR, average about 23,000 EUR, 54% chance of covering about 3,500 EUR of costs. About 9,000 wishlists at launch would mean about 24,000 EUR.

## Questions

1. Which one feature should be the reason to buy it?
2. Is typing to people a selling point or a risk?
3. What should be cut to make a polished demo by October 2027?
4. Is 14.99 right for a first game of this kind?
5. Early Access or full release?
