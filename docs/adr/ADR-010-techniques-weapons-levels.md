# ADR-010: Techniques you put together, weapons that differ, one scale of levels

Status: accepted (developer, 2026-12-26: "rework the ability and weapon system. And people's levels, it is a bit strange").
Replaces the ready-made abilities of ADR-008; everything else in ADR-008 stands (parries that run out, one stamina, mastery, warnings).

## Context
ADR-008 called its six abilities placeholders until the player could make their own. Weapons differed only in numbers nobody
felt. Levels did not compare: a soldier was "level 5" though a player of level 2 was as strong; every citizen was exactly alike.

## Decision
1. **Techniques.** Two for each kind of weapon (fists, blades, guns), one on each ability key. A technique = a **base move** +
   **twists**; it is named after them ("Heavy Long Kick") and costs their stamina. Base moves open at mastery 0, 2 and 5; room for
   twists at 1, 4 and 8. Changing them is free, at any time (Esc, Combat). No new resource, no new keys. Data: `bases`, `twists`, `twist_room` in
   `data/combat.json`; pure rules in `src/sim/combat.gd` (`build`, `clean_made`).
2. **Mastery points** buy only the passive skills now.
3. **Weapons have a character** (`weapons` in `data/combat.json`, `family` of an item): a knife is deadly from behind, clubs and mallets wear
   guards down and leave people reeling, an axe is slow and wide with a terrible third blow, a cutlass is even, a sabre sweeps two at once, an
   estoc is a needle that goes through a guard. New: boarding axe, iron-bound mallet, estoc. Soldiers, pirates and captains carry more kinds.
4. **Levels mean strength, for everybody.** The table `npc_levels` is set so that somebody of your level is about as strong as you with your
   points and mastery. Common people differ: by trade (a miner is no weaver) and by who they are; soldiers and pirates run from green to
   old hand. The number over a head is coloured against yours: grey, white, amber, red.
5. **Experience for beating somebody** = 14 x their level x how they compare to you (0.2 for the far weaker .. 2 for the far stronger).

## Options considered
- A skill tree of ready-made moves: more content to make, less of the player's own.
- Free numbers (sliders) for abilities: balance falls apart, and nobody reads sliders.

## Consequences
- Old saves keep mastery and passives; techniques start from the first moves.
- The Shockwave (R) is still a leftover of its own: to be decided with the developer (R5 powers).
