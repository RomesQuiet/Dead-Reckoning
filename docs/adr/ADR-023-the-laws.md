# ADR-023: The laws of the world

Status: accepted (developer, 2026-12-31). Every feature, old or new, follows these. They stand above every other ADR; where an
older ADR or note says something else, this one wins.

## The laws (the developer's words, tidied)
0. Nothing exists unless it really exists in space and time in the world. No made-up object or material (extreme power aside).
1. Lavoisier: nothing comes from nothing, nothing is gone for good (ADR-009, ADR-020, ADR-021).
2. Nothing and nobody goes through a solid thing.
3. Nothing changes its place unless somebody or something carries it. At once only in fast travel; otherwise always by its normal
   movements: no special movement or animation for a special case.
4. The player may visit any building, person, town, landmark or place they have been in, and knows exactly where it is (bare
   ground and ordinary buildings aside).
5. Every blow or force strong enough changes or breaks the material it touches, as physics has it.
6. NPCs can do every single thing the player can.
7. The ledger simulation follows the other laws, without the detail.
8. The close-up simulation follows them in full detail; it is the ledger simulation where the player is, with detail added.
9. People the player has met are always simulated close up, wherever they are, with just the detail that needs.
10. People the player has met wear out of the player's memory with time, so that the data never overflows.
11. There are no knockouts. Whoever's health runs out is dead.
12. Movement and animation follow real physics and the place and moment they happen in (extreme power aside).

"Extreme power" = the techniques of masters and legends (combat.json ranks Master and up). Nothing else is an exception.

## What that means in the code (the contract between the parts)
- **Death.** `character._die(by)` at health 0, by anybody or anything, at once. `kill(by)` is its public name. There is no
  `_knock_out`, no getting up, no "out cold". `dead` and `knocked_out` are true together; `knocked_out` stays as the word all
  old code asks for "helpless", and is also true for somebody BOUND (tied up and gagged, awake, untied by a friend or by
  themselves after a time, health untouched).
- **Giving up.** `given_up` (health above 0): kneels, drops the weapon as a thing, is no target (`out_of_it()` =
  knocked_out or given_up), can be robbed, bound, let go, taken along. NPCs give up to you and to each other; you can too.
  "Beat them, nobody dies" = make them give up. `Errands.on_beaten(npc)` is called then; `Errands.on_killed(npc, by)` at death
  (and a death also ends every job that only wanted them beaten, by its own terms).
- **The dead stay.** A body falls by its own weight, can be searched and carried, and is carried to a grave that is really
  there. What they had on them is on them.
- **Force.** `src/sim/strength.gd` (pure: what each material stands, by blow, shot, ball, blast, ram, fire) and
  `src/view/force.gd` (`Force.hit(collider, at, way, energy, by)`): the ONE door every blow, shot, blast and crash goes through
  when it meets something that is not a person. What breaks falls apart into pieces of the same material, which can be taken
  (timber, iron, cloth, stone); what is broken is kept in the save (`world_gen.broken`).
- **Reach.** Nothing hits, takes, sees or hands over through a solid thing: a ray first.
- **Moving.** People cross gaps with `transit.gd`, by a way that is free; ships are sailed, rowed, warped or towed to where
  they must be; loads are carried by somebody. A thing or person that must be elsewhere and is out of the player's sight goes
  by the clock: it is on its way for as long as the way takes, and turns up where it would be.
- **In sight nothing appears or vanishes.** Whoever comes in from the ledger comes round a corner, out of a door, over the
  horizon or up through a hatch; whoever goes back leaves the same way.
- **Known.** `Errands.known` (`src/view/known.gd`, child of Errands) = what the player has been in and whom they have met.
  `all() -> Array` of `{id, kind, name, sub, pos: Vector2, island, visited}`, kinds: island town square dock shipyard board base
  fortress hq shop home house landmark ship person grave; `travel(id) -> String` ("" = went; else why not). A person's `pos` is
  where they are now (law 4). Kept in the save; wears out by law 10.
- **Quests.** `Errands.log` (`src/view/quest_log.gd`, child of Errands) = every quest, job, favour, story, map, letter as one
  list: `all() -> Array` of `{id, kind, title, text, goal, pay, left, marks, can_drop, tracked}` (`text` = the whole matter,
  `goal` = the one next step, `marks` = [{name, pos: Vector3, radius}] where radius > 0 = an area to search);
  `tracked() -> Dictionary` ({} = none), `track(id)` ("" = none), `give_up(id) -> String`. Only the tracked one is on the HUD, the
  compass and in the world; the map shows all, quietly, and the tracked one clearly.
- **Asking the way.** People know what they could know (their island, their neighbours, their trade) and no more; many are vague
  or wrong about it, by their own nature, always in the same way.

## Consequences
Fights are dangerous for everybody: people give up early. Towns can lose people for good. Older notes about knockouts, bodies
carried off, cargo at a click, boats towed back and sunk crews are history.
