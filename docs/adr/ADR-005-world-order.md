# ADR-005: The world order — pirate crews, the Marines, ships and shipyards

Status: accepted (developer, 2026-12-05). Built v1 the same day; the missing pieces built 2026-12-07 (see the end).

## Context

The developer's brief (2026-12-05), kept here in full so nothing is lost:

- **Ship construction on the islands**: shipyards where ships are built; more complex boats; boat upgrades.
- **Every boat has a ruling man/woman** (a named captain), fishing boats have a very small crew.
- **Pirates**, four tiers:
  - *Small pirates*: crews of 5-10, bounty 1,000,000-10,000,000 (the captain's), known around 1-2 islands, weak (~20 player points for the whole crew). Of 100 people, 15 are small pirates (members, not captains).
  - *Medium pirates*: crews of 10-25, bounty 10M-100M, medium ships, ~100 points. Everyone knows medium pirates exist; only 10% of people know a given crew. Of 100 people, 7.5.
  - *Great pirates*: crews of 20-75, bounty 100M-800M, big ships, ~500 points. Everyone knows them, half of them are on every notice board. Of 100 people, 2.
  - *Sea rulers*: crews of 20-150, bounty 800M-6,000M, the biggest ships, ~1500 points. Everyone knows them, on every notice board. They may control whole islands (a protector like Whitebeard or a conqueror like Kaido).
  - Small pirates sail their region; the others sail the world. Every pirate has a personality, and not all are bad (some are like Luffy).
  - Pirates rise a tier as their bounty grows, or die (battle, illness, age).
- **The Marines** (on the sea only the word "patrolling" shows):
  - *Lieutenant*: small ship, 20 marine soldiers, ~20 points. 80% patrolling at sea, 15% patrolling on land, 5% at their captain's base; if the island is a kingdom's, sea and land swap (80% land, 15% sea).
  - *Captain*: medium ship, 40 crew, ~40 points, commands 4-6 lieutenants and 0.5-1 island. 50% at the base, 40% patrolling, 10% at the fortress.
  - *Vice-admiral*: big ship (One Piece warship size), 200 crew, ~400 points, commands 2-4 captains and 3 islands. 90% at the fortress, 10% patrolling, unless hunting a medium/great pirate or a rebellion against the Marines.
  - *Admiral*: 5 big ships + the biggest one in war formation, 1500 crew, ~1450 points, commands 4 vice-admirals and shares the world with the other admirals. Always at Marine HQ unless hunting a sea ruler.
  - *The Great Marine Commander (GMC)*: commands the admirals and their fleets, ~2300 points, rules the world under the World Government. Always at HQ unless there is a great pirate-Marine war.
  - Ranks/posts like One Piece. Officers rise when someone of the post above dies: the **most honoured** of the post below takes it (honour = the Marines' bounty). Exception: an officer who captures a great pirate (or above) may take a post that is already filled, from its least honoured holder.
- Marine soldiers and pirates return home very, very rarely.
- **Notables**: everyone from Marine captain and medium-pirate captain up is a notable (named, tracked, with a life).
- Battles between these happen from time to time.
- Marine bases, fortresses and HQ come from the seed: 7-8 kinds of base, 3 kinds of fortress, the HQ always the same.
- Every ship plans its route like a map app, following the wind. NPCs count props when they plan a walk.
- The player can join every one of these factions.
- Later (recorded, not built): corsairs (privateers), corruption in the Marines, a Marine salary.

Developer answers (2026-12-05):
1. "Of 100 people 15 become pirates" = 15 of every 100 PEOPLE are members (not captains) of small crews; 7.5 medium; 2 great. So a full world (~556,000 people) has ~83,000 small pirates in ~11,000 crews, ~2,400 medium crews, ~230 great crews.
2. Power ("player points"): **a mix**: your crew counts, but beating them alone must be possible.

## Decision

1. **One pure simulation, C#: `csharp/Sim/Order.cs`** (bridge `src/bridge/OrderBridge.cs`, forwarder `src/sim/order.gd`, data `data/order.json`). It holds every crew and every Marine unit as data: thousands of crews, cheap. Rank-and-file members are *counts*; captains and officers are *named people* (`Officer`: name, age, honour or bounty, personality, diary). Steps once per game day (deaths, recruiting, bounty growth, ascension, battles, promotions, hunts, wars, rare homecomings) and answers "who is near this point now?" from the clock.
2. **Where a ship is = f(game minute)**. Each unit has a daily *mode* (drawn from its post's time split by `hash(seed, unit, day)`): moored at a base/fortress/HQ/dock/cove, patrolling a loop round its islands, or on a voyage (hunts, roaming pirates). The view (`src/view/order_ships.gd`) draws the ones within sight as real ships (`src/view/order_ship.gd`), on wind-aware **sea routes** (`src/sim/sea_route.gd`: A* over a 160 m sea grid, cost = distance / the boat's speed at that angle to the wind, so ships tack round headwinds and round islands). Traffic lanes use the same routes.
3. **Power** is one number for everyone: an ordinary person is ~1, a crew's power is the data's tier power x how full it is x how famous its captain is. The player's power = **own + crew**: own = 1 + stat points spent + *training* (beating a foe of power P adds up to 15% of P), so a long road lets you beat even the GMC alone, and your crew's power adds on top. In fights, damage is scaled by (attacker power / target power)^0.6 (clamped 0.1-10), so a 500-power crew's fighters hurt; off-screen battles are decided by power.
4. **Marine places from the seed**: `src/sim/sites.gd` puts the HQ on the World Government's island, a fortress on each vice-admiral's main island (3 kinds), a base on each captain's island (8 kinds, picked by island size and seed), a shipyard on every town-sized coastal town, each on flattened ground (`island.pads`, flattened by `terrain.gd` like towns), away from houses. They are props built by `island_builder.gd`.
5. **Ships and shipyards**: ship classes (dinghy, sloop, cutter, brig, frigate, warship, galleon, man-of-war) in `data/order.json` "ships". Shipyards build the world's new ships (hulls on the slipway grow with progress) and sell the player a new ship or upgrades (hull plating, sails, cannons, hold). Your boat's class and upgrades are saved.
6. **The information rule**: small pirates are known on their 1-2 islands; medium ones on islands they visited in the last 60 days; great ones everywhere, but each board shows only half of them (`hash(board, crew)`); sea rulers everywhere. A person knows a medium crew with 10% chance (`hash(person, crew)`). Marine officers are known where they serve. Notice boards list only what the board's island knows.
7. **Joining**: the Marines (talk to a marine; ranks One Piece-style from honour = your reputation with them; from Lieutenant up a post needs a vacancy and you must be the most honoured candidate, exactly like the NPCs), any pirate crew (talk to its captain where it is moored; personality decides), the sea rulers' crews (existing pirate factions).
8. The existing 2-3 pirate factions **are the sea rulers' crews** (they already hold islands). When a sea ruler dies, the great pirate with the highest bounty takes the seat and the faction.

## Options considered

- GDScript sim: easy to wire, too slow for ~14,000 crews and against the "simulation in C#" rule (Phase 1.7).
- Every pirate as a population row: true to the information rule, but 136,000 rows would change jobs and towns everywhere; crews keep counts, and boarding still draws real people from the crew's home island (as today).
- Exact routes for every ship every day: too slow; the sim times voyages from straight distance x 1.3, the exact wind route is planned only for ships you can see.

## Consequences

- Full worlds hold ~14,000 crews and ~200 Marine units as data; the view draws at most `order_ships_max` of them (nearest first).
- Saves carry the whole order (compact arrays); `WorldGen.BUILDER` is 3 (pads flatten new ground: old saves keep only the player).
- Also part of this step: every ship has someone in charge (merchant captains, fishing skippers lead their crew on deck); fishing boats carry 1-2 people and can be crippled and boarded (their catch + purse, a smaller crime); traffic lanes sail the same wind routes (planned when a lane comes within ~2.5 km of you); walkers treat the tops of props and anything taller than a step (0.45 m) as solid when they plan a route (`character._is_blocked`: groups `prop`, `walkable`, `building`).
- Your power, ship, Marine post and pirate crew are on the game menu's Character/Fame pages, with the famous at sea (vice-admirals and up, the pirates known where you are).
- The seven pieces v1 left out are built (below).

## The second half (2026-12-07)

Developer: "implement better what isn't implemented" of this ADR. All numbers are in `data/order.json`; every choice here is Claude's, change any of them.

| Piece | What was built |
|---|---|
| Corsairs | 5 medium/great crews (never cruel or conquering) hold a World Government letter: Marines don't hunt or fight them, they have no wanted poster, they go after other pirates. You can ask a Marine captain or higher for a letter if you fly your own flag and have power 30: your navy price is forgiven. Marines leave you be once word of it reached those waters. Crossing the navy, lowering your flag or joining anyone ends it. |
| Corruption | About 1 officer in 10 takes money. Nobody is told which; they don't hunt, they let crews pass, and some are exposed and dismissed (news). Chased by Marines, you can shout across and offer coins: a corrupt one looks away for a day, an honest one adds to your bounty. As a Marine, pirates pay you to be let go; each bribe raises the chance of being thrown out on pay day. |
| Salary | Marines are paid every 7 days, by rank (2,000 to 900,000 coins). |
| Your own command | From Lieutenant up you command a real unit. Character page orders: sail with me (your ship stays by you and shoots at pirates coming for you; your soldiers follow ashore), patrol your islands, hunt a crew known where you are. |
| Formation | A squad ashore marches round the town: one leads, the others walk in the leader's footsteps. |
| Crew officers | Navigator, sniper, cook... (1 small, 2 medium, 4 great, 7 ruler), always the same people for the same crew. They fight on deck by name. |
| Ruler wars | Now and then two sea rulers fight over an island; the winner takes it and its flag changes; the loser's captain may fall. |

Left simple on purpose: the escort is one ship (no formation of escorts), a bribe lasts one day, crew officers don't age or die, the old navy patrol boat (`navy_patrol.gd`) takes no bribes.

### Officers ashore, buildings, ship looks (developer, 2026-12-08)

- The buildings are base, fortress, HQ and shipyard, nothing else: the 8 base layouts are all called "Marine base".
- Officers stand in their building's yard on the days the time split puts them there; one killed there is dead in the order and the post is filled like any vacancy.
- Each of the 7 sea-going classes looks different (data/assets.json: other model, `stretch`, `gun_decks`).

### The audit (developer, 2026-12-08: "does simulation respect the adr?")

Checked rule by rule against `Order.cs`, `data/order.json` and what the view draws. Fixed:

- Officers now have their own soldiers behind them (yard) or with them (a lieutenant leads the town squad). Drawn numbers are small on purpose (`view.teams`, at most `yard_max` per yard): the real 20 / 40 / 200 / 1500 stay in the order. A killed soldier is one fewer in the unit.
- A sea ruler who fell of age, in a fight, to an admiral or to you got no successor (only the two kinds of war gave one). Now any fall does.
- Some captains held 2 islands: a vice-admiral now has 3-4 captains (inside "2-4"), so each keeps 0.5-1 island. `WorldGen.BUILDER` 6: older saves keep only the player.
- Sea rulers stayed in their own waters; they now sail the world like medium and great crews.

Still not built:

- Vice-admirals don't leave to put down a rebellion (nothing in the world makes one against the Marines).
- "10% of people know a given medium crew" is in the sim (`PersonKnows`), but no conversation brings up crews yet.

### Honour and posts for the player (developer, 2026-12-07)

- The great-capture rule works for you too: capture a great pirate or a sea ruler yourself (board and beat them; sinking is not a capture), or your unit captures one, and you take the post above from its least honoured holder. Another officer's great capture can push you down the same way. It needs a post, so it starts at Lieutenant. As for everyone, it needs the holder to have less than twice your honour and never reaches Great Marine Commander.
- Developer: your unit's victories count "way less" than fights with your unit, and fights alone count "way more"; alone means no unit around at all, not you fighting while it watches. Once you command a unit (numbers are Claude's, `marines.honour_share`): alone x2, with your unit there x1, your unit without you x0.2.


### Ships show their real crew (2026-12-12)
- The people drawn on deck are the crew's real count (small pirates 5-10 on a 20 m sloop, medium 10-25 on a 30 m brig, great 20-75 on a 45 m frigate, sea rulers on the 69 m man-of-war; Marines: lieutenant cutter 20, captain brig 40, vice-admiral warship 200, commander man-of-war 800), up to 14 a ship on show. Merchants 2-5, traffic merchants 1-3, fishers 1-2, patrol boat 4. Only ighters_max (6) fight you at once.
