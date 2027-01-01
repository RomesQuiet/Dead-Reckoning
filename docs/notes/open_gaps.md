# Known gaps of the laws (2027-01-01)

Left open by the builders; the breaks found by the second check are in docs/reports/2027-01-01_law_check.md.

- L1-27: story clues are not put in your bag as evidence to show or return later; they lie there until you leave. It needs new scenes in the stories.
- L1-29: anvils, nets and other worksites still are set up near you out of your sight and are not fixed town props; tools were already carried on people.
- L0-11: a treasure map is still an entry in player.maps, not an item you can drop, sell or have stolen.
- L1-18: household chests hold coins only, no goods. Coins of a robbed chest in a collapsed house do not lie in the rubble; the living owners have them again the next day, else the island.
- L1-20: other people do not pick up things lying about.
- L1-07: a Marine post's guard stock has no buying officer of its own; it buys from its island with the World Government's coins.
- gen.all_goods() not written (the sea colleague's). Arms.holds(gen), order.SeaFloor(), gen.posts and story stock are ready for it.
- No windowed check: the stripped soldier, the old hulls at wreck maps, charred stacks and hunters rowing ashore have not been seen in a picture.
- L1-06 (part): no separate stock for round, chain and grape (one count; the kind is only how the guns are loaded); powder is counted in the ball; a ball that hits land is booked into the island's iron and no ball is left lying there.
- L1-13 (part): planks and spars of a broken hull have no units and can't be hauled in, because a hull's own timber is not in the goods sum.
- L1-14 (part): a hired hand who sails off with your cargo still empties the hold at once. Giving a pirate half your cargo as a toll, and taking a beaten ship's hold into yours, are still instant.
- L1-14 (part): if nobody is free to carry, loads move by the clock when you look away; if you keep watching they go after a longer wait without a carrier being seen.
- L1-15 (part): fittings and dock repairs use goods but are finished at the click; no yard time and nobody seen working.
- L1-16 (part): boats for sale are not yet hulls lying at the dock; only the one you buy becomes real.
- L1-22 (part): food is not drawn as barrels and is not counted in the hold's room.
- Deck crews (part): islanders who crew merchants and fishing boats are not marked 'at sea', so one could be seen ashore while his ship is not drawn. I skipped it because it needs every ship's crew list while the streets fill.
- Pirate and Marine deckhands forget you once out of sight (before, they were islanders with a memory); only the crew's own quarrel remains.
- all_goods() leaves out weapons in NPCs' hands, goods already built into hulls and houses, loose pieces of broken things, and things lying about for a running job. Arms lent to spawned bodies (L1-07) were not in my part.
- tests/test_law_live.gd itself was not extended; the goods sum is proven in the new test_law_sea.gd with the world's day stopped.
- Not checked in a window, with the full million people, or for frame rate: no graphics run was allowed. Carrying and wading were checked headless only.
- L6-04 rest: nobody empties YOUR chest (player.stash), and NPCs don't rob chests or counters by themselves. Needs a break-in routine.
- L6-06 rest: pirates who cleared a battery don't use its guns. Batteries fire only at ships, not at landing parties.
- L6-16 rest: no NPC takedown from behind (only a back-stab blow), no lures, disguises, putting out lamps or cutting bell ropes. Bushes are not used as hiding places, only hay.
- L6-18 rest: nobody signs on or quits while you are elsewhere, other than as numbers in the books (as before).
- L6-19: NPCs still don't buy or rent houses for sale (rated low).
- L6-20 rest: nobody climbs a wall or cliff for their own pleasure, only for a reason.
- L6-22 rest: supply and mail taken by 'a ship from X' still have no ship at sea. Adding one to world_gen.shipments would deliver the goods twice, because the market books them in on arrival.
- Treasure rivals only take land spots, not wrecks, and it happens out of your sight; you find the empty chest.
- The weapon somebody is born with still comes from nowhere (arms stock is a colleague's part). Put back into a store it counts as iron, so a little iron can appear that way.
- Not seen in a window: creeping, rolls, digging, the masthead and men going to the guns were only checked headless. Fight balance (shots now miss, people tire) was not play-tested.
- Not run with a million people, and not the full suite: only the tests my changes touch.
