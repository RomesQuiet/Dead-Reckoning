# ADR-002: Ship fights, boarding fights, more ships

**Status:** Accepted (built the same day)
**Date:** 2026-11-30
**Deciders:** the developer ("make more ships and boarding fights, and ship fights also!"); Claude proposed

## Context

ADR-001 made shipments real voyages and let you rob one by boarding. But that boarding was a single dice roll, and nothing at sea could fight. The navy patrol "fired" by subtracting hull points directly, and only merchant ships sailed. The player's boat (the starter sloop) sails well but has no weapons.

Constraints:
- The 2017 dev Mac (a busy town is about 27 FPS; the sea is fine).
- "Always check the physics."
- One combat system on foot already exists (combo, block, guard break, shockwave, grabs).
- Characters can't stand on a deck that moves.

## Decision

1. **Cannonballs are real projectiles.** A ballistic arc under gravity, hit-checked against ship hulls; they splash into the sea when they miss. Every ship (yours, merchant, pirate, navy) has a hull and takes hits the same way.
2. **Your boat gets cannons.** On the boat, attack fires a 3-ball broadside from the side facing the nearest ship (within 80 m), aimed by solving the arc for the distance. It reloads in 3 s.
3. **Merchant ships strike their colours** at 40% hull or less: they stop and surrender, and you board them without a fight. Sink one and its cargo goes down with it: a robbed voyage, and a bigger crime.
4. **Boarding fights happen on a fixed deck.** Boarding a ship that hasn't surrendered *grapples* it:
   - it stops (its voyage pauses),
   - a deck you can stand on appears,
   - its crew (1–5 by cargo value) spawns there as hostile fighters using the existing brute brain,
   - and you fight them with the normal combat.
   Knock them all out and the cargo is yours. Walk back to your boat to give up. **Ships stand still while grappled**, which sidesteps characters on moving decks.
5. **Pirate ships:** each pirate crew sails a ship near its hideout. It robs merchant ships passing nearby, off-screen too ("pirates, they say"), and attacks you with cannons unless you're one of them. Beat it to 30% and you can board it for its plunder.
6. **The navy patrol** gets a hull and fires real cannonballs. Sinking it is a serious crime (−40 with the navy).
7. **More, bigger merchant voyages:** at most one ship per route every 6 game hours, carrying a real load, on the two best routes per good. That's fewer, worthwhile ships instead of a swarm of tiny ones.

## Options considered

| Option | Complexity | Physics risk | Fun |
|---|---|---|---|
| A: dice rolls for everything (extend ADR-001) | Low | None | Low |
| **B: projectiles + hulls + boarding on a fixed deck (chosen)** | Medium | Low (decks don't move while you fight) | High |
| C: full moving-deck physics, crews manning guns, ship AI broadsides | High | High (characters on moving bodies) | Highest |

B gives real ship fights and real deck fights now. C's moving decks can come later, once characters can ride moving platforms.

## Consequences

**Easier:**
- Navy escorts, pirate raids on you, bounty hunters at sea.
- Ship upgrades (more cannons, a bigger hull, a bigger hold) are just numbers in data/boats.

**Harder:**
- More nodes at sea (cannonballs are short-lived; at most a handful of armed ships near you).

**Crimes:**
- Firing on a lawful ship or boarding it: −20 with the law of its home island, as before.
- Sinking a merchant ship: −30.
- Sinking a navy ship: −40.
- A pirate crew you sail for likes it (+10).

**To revisit:** moving decks, your crew manning the guns, aiming by hand, ship upgrades and buying ships.

## Action items
1. [x] Cannonballs (arc, hits, splash) + hulls on every ship.
2. [x] Your broadside (attack on the boat), with a reload.
3. [x] Merchants strike their colours; sinking = cargo lost.
4. [x] Boarding fight on a fixed deck with the ship's crew; win = cargo, retreat = give up.
5. [x] Pirate ships: patrol, rob merchants (also off-screen), fight you.
6. [x] Navy patrol: hull + cannonballs.
7. [x] Fewer, bigger, more varied merchant voyages.
8. [x] Tests: ballistics, hits, surrender, boarding fight, pirates rob ships, physics (balls fall and splash, ships on the water, you stand on the deck).

## Amendment (2026-12-10, developer)
Replaces decision 2 (the automatic broadside at the nearest ship) and the "aiming by hand / crew manning the guns" items under "To revisit".
- Cannons need a person. You walk the deck (leaving the wheel: nobody steers) and fire one gun, or your crew fires a side on your order from the helm.
- You aim where you look: no target is picked for you and there is no "nothing in range" message. The shot's arc is drawn; guns swing about 57 degrees either side of straight out, and reach 140 m.
- Not wanted: ramming, bracing, a sprint, arrow volleys.
- Computer ships still aim themselves.
