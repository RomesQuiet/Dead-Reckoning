# ADR-001: Robbing cargo ships (piracy at sea)

**Status:** Accepted (built the same day)
**Date:** 2026-11-30
**Deciders:** the developer (asked for "robbing cargo ships and all that"); Claude proposed

## Context

C4 added island markets and merchant ships. But a shipment changed hands **the moment it was sent**: the seller lost the goods and the buyer gained them in the same tick. The ship you saw sailing was decoration. So robbing it couldn't mean anything: the goods had already arrived.

What the developer wants: pirate life on top of the economy. Find a cargo ship, take its cargo, sell it, and live with the consequences.

What the project's rules require:
- **Information rule:** nobody knows what nobody told them. A robbery at sea is known only once survivors reach a port, and the news then spreads at ship speed (src/sim/word.gd).
- **Simulation first:** what you do should ripple through the economy (prices, news, bounties), not just add coins.
- **Physics checked:** anything that moves is tested.
- **Dev-Mac FPS:** about 27 FPS in a busy town. Nothing heavy at sea.
- **Ponytail:** the smallest version that's complete.

## Decision

**Shipments become simulation objects that travel (Option B).** A shipment leaves the seller at departure and arrives at the buyer only when its voyage time is over (distance ÷ ship speed). The ship you see is the view of that in-transit shipment, placed along its route by game time.

**Robbing is one boarding action resolved by rules (v1).** Sail your boat alongside (within 15 m) and press E to board. Your strength (crew, best weapon, your fighting name) against the guards (more on richer cargo) decides it.
- **Success:** the cargo goes into your boat's hold, and the ship never arrives.
- **Failure:** the guards fight you off, your hull takes damage, and the ship sails on.

## Options considered

### Option A: keep instant trade, make the visible ship "robbable" on its own
| Dimension | Assessment |
|---|---|
| Complexity | Low |
| Correctness | Poor: the cargo already arrived; robbing would create goods from nothing |
| Simulation | Nothing reacts (no price stays high, no "the ship never came") |
| Information rule | Weak |

**Pros:** tiny change. **Cons:** robbing is fake; the economy doesn't feel it.

### Option B: shipments travel in the simulation; the ship is their view (chosen)
| Dimension | Assessment |
|---|---|
| Complexity | Medium (in-transit list, save, arrival, the view follows sim time) |
| Correctness | Good: goods exist in exactly one place (seller, ship, your hold, buyer) |
| Simulation | The buyer's price stays high when a ship is lost; news at arrival time; works off-screen too (later: pirate crews robbing ships without you) |
| Information rule | Good: the destination learns when the ship is overdue; the deed spreads from where it happened |
| FPS | Fine: few ships, positions are a lerp, no physics |

**Pros:** real consequences, reusable for NPC piracy, navy escorts and blockades later. **Cons:** more code. Ships follow straight routes, nudged off land, rather than true pathfinding.

### Option C: full ship combat (cannons, boarding fights with crews on deck)
| Dimension | Assessment |
|---|---|
| Complexity | High (characters on moving decks, ship physics, AI gunnery) |
| FPS | Risky on the dev Mac |
| Fun | Highest, eventually |

**Pros:** the dream version. **Cons:** weeks of work. The combat system isn't ready for it (one fighting style, no ship weapons).

## Trade-off analysis

B is where the simulation's value is: a lost ship *means* something to an island. C is about how robbing *feels*, and it can be layered on B later. Make the boarding a real fight instead of a roll, add cannons. A doesn't hold up to the "simulation first" rule. So **B now, C's fight later on top of it.**

## Consequences

**Easier:**
- NPC pirate crews robbing ships off-screen.
- Navy escorts, blockades, and "the ship is overdue" stories.
- Cargo insurance and merchants' grudges later.

**Harder:**
- Shipments must be saved, and they're another thing to keep consistent (goods conservation is tested).

**The rules of robbing:**
- **Crime:** the law of the ship's home island (navy for the government) loses 20 reputation with you, which means a bounty.
- **Pirate standing:** a pirate crew you're in gains 10, which raises your pirate fame.
- **Word:** the deed starts at sea where you did it (word travels). The destination island gets news only when the ship is overdue.
- **Selling the cargo:** at any trader, as stolen goods ("fenced") for 60% of the market price. It goes into that island's stock, so prices move.
- **Hold:** the sloop holds 40 units; the hold is saved with the boat.

**To revisit:** a real boarding fight (Option C), routes that steer around islands, escorts.

## Action items
1. [x] C#: shipments in transit (depart, arrive, robbed, news when overdue), saved; goods conserved.
2. [x] View: ships placed along their route by game time, nudged off land, within sight only.
3. [x] Boarding/robbing rules + the boat's hold + fencing at traders.
4. [x] Consequences: law reputation/bounty deed at sea, pirate crew standing, overdue news.
5. [x] Tests: C# (transit, arrival, robbery conservation), Godot (rob a ship, hold, sell, bounty, physics: ships on the water).
6. [ ] Later: real boarding fight, NPC pirates robbing ships off-screen, escorts.
