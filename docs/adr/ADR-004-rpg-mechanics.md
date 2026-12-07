# ADR-004: RPG mechanics (progression, techniques, ships, combat, powers)

**Status:** Accepted as a plan (the developer, 2026-12-01). **Deciders:** the developer.

## Context
The developer asked for RPG mechanics: upgrades, more combat, more ships that are more dynamic, NPCs who teach
techniques and lessons, and later magic powers "similar to fruits, but not fruits". The simulation (ADR-003) already
gives every person a memory, traits and money, so progression should come from the world, not from menus.

## Decision: build in this order, each one playable on its own
1. **R1 Progression** (✅ built 2026-12-01: data/progression.json, src/sim/progression.gd, Esc > Character). You gain experience from what you really do (fights won, jobs done, voyages, trades, favours).
   Levels give points for five stats: Strength (hit damage), Toughness (health), Agility (dodge, guard), Seamanship
   (boat speed, handling, dangers), Charisma (prices, persuasion, crew loyalty). All numbers in
   `data/progression.json` so they can be tuned later.
2. **R2 Techniques from people.** Known people with the right job and traits can teach (a fighter teaches a sweep or
   a counter, a navigator a storm trick, a trader haggling). You need their good opinion and coins, and lessons take
   game days. Notables can become teachers, or rivals who learned the same move.
3. **R3 Ships and upgrades.** A shipwright in every town: hull, cannons, hold, sails, crew berths; new ship classes
   (sloop, brig, frigate) in `data/ships.json`. More and livelier ships at sea: fishing boats, convoys with escorts,
   pirate hunters, navy frigates that chase.
4. **R4 More combat** (mostly built 2026-12-07, see ADR-008; bosses and group tactics are not). Weapon moves (cutlass, club, pistol), enemy styles from traits, notable bosses, crews that fight
   as a group on deck.
5. **R5 Powers (later).** An original system tied to the storm wall's curse, not a copy of Devil Fruits: the name,
   look and rules are the developer's to decide first.

## Consequences
- Every source of experience is something the simulation already tracks, so nothing is a separate grind.
- Stats touch combat, sailing and prices: each phase needs its numbers checked (physics and the economy).
- R5 waits for the developer's story decisions.
