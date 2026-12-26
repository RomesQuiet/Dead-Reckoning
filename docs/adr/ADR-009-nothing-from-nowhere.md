# ADR-009: Nothing comes from nowhere (ships, people, materials and money are finite)

Status: accepted (developer, 2026-12-26). Adds to ADR-001, 002, 003 and 005; where they differ, this one wins.

## Context
The developer (2026-12-26): "create buildings where boats are indeed created. Like real life. And it must be possible for
the player to kill everyone in the world and blow it away, and material crisis and boat crisis... I don't want something
very complex that costs frame rate, I just don't want it to be like things are spawned because they are spawned. And on
the ledger simulation the pirates' wealth and main activity and ships should be simulated, in detail on the close-up
simulation. Those two simulations should communicate with each other very well. Enhance pirate and Marine activity."

Before: a sunk ship was simply made again five days later; crews had no money; recruits, officers and new crews came out of
nothing; fishing boats and lane traders were scenery; the island head counts the order used never changed after the start.

## Decision
One daily step (`csharp/Sim/Harbour.cs`, part of `Order`) over the Ledger's own islands. No second set of books: people, food,
wealth and goods stay in the Ledger's regions; ships, crews and yards stay in the order.

1. **Ships.** Every island owns a number of fishing boats and traders. Every crew and Marine unit has its ship, or none. A new
   one exists only when a **shipyard** has built it, out of timber, iron and cloth taken from that island's market, day by
   day, paid for by whoever ordered it. No materials = the work stands still and the town talks about it.
2. **Food and trade need boats.** Three tenths of an island's food is caught at sea: no boats, less food. A cargo sails only if
   its island has a trader in port.
3. **People.** Recruits and new crews leave an island's head count; crews that break up go back into one. No people = no
   recruits, no crews, no officers, no builders. The world can be emptied, and stays empty.
4. **Pirates** have a purse, a hold, a hull and something they are doing: robbing traders (real cargoes), raiding, running
   goods, looking for treasure, taking tribute (sea rulers), refitting, lying low, stranded. They eat every day. Broke crews
   lose men and break up. Without a ship they buy one, steal one, or give up.
5. **The Marines** live off a treasury filled by a tax on every island that is not a pirate's. It pays soldiers, recruits and
   ships. An empty treasury means fewer patrols and no new ships. A unit without a ship serves ashore.
6. **Houses can be shot to ruins** (cannon). Part of those who live there die; the town rebuilds, with timber, while it has any.
7. **Close up = the same things.** What you see near you is drawn from these numbers, and what you do to it is written
   back at once: a fishing boat you sink is one fewer, a trader never comes back, a pirate's purse is what you loot, a crew
   you shipwreck is stranded, a dead soldier is one fewer.

## Options considered
- Every ship as an object with a daily plan (fishing boats too): ~5,000 more objects for nothing you would notice. Counts do.
- A full market for labour and ships with prices: more complex than the developer asked for.

## Consequences
- Cost: one pass a game day over the crews, islands and yards, no work per frame.
- Saves carry the new numbers inside the order's text; older saves get sensible starting ones.
- Balance is new: numbers are in `data/order.json` "harbour", and a long run is checked in SimTests (`Harbour`).
