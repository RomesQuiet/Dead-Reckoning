# ADR-013: people know the land they live on

**Status:** built in 1.10.0-alpha (2026-12-26), waits for the play-test.

**Context.** Developer: "make sure NPCs know the world they live in and the world around them... Make them remember places, and all that connected to quests and simulation... This includes props and trees and terrain and everything"; "respect the simulation depth according to the distance to the player and to the player's interaction with the world (people it has talked with or battles with), recurring to the overtime erasing of this data"; "data the player doesn't know may be created for the closeup simulation. So there is story."

**Decision.**
1. **Named land** (`src/sim/land.gd`, pure, on a worker thread): each island's landmarks, rivers, lakes, height, bays, and a tree and a rock by every settlement that really grow and lie there. Stored nowhere: it follows from the seed.
2. **What a person knows** follows from who they are, where they live, their trade and curiosity. Nothing is stored for a stranger.
3. **What happened** (killings, fights, landings, ruins, sinkings) is written down with its place and who was there. Near you: names, passed on by talking. An island you leave: only how far word has got, except for people you have to do with (met, crew, quests).
4. **Forgetting:** each event lasts some days, 2.5 times as long if it was yours or befell somebody you know; at most 14 an island. People's own memories are struck out too (`Memory.tidy`): trifles after weeks, great things after months, what they had with you last, family never.
5. **The past is told when you come:** for days you were not there (at most ten), events are made up from the seed and the books: only crews that really lie there, more trouble where people are poor, dead who belonged to a family that lives there. They change no number in the Ledger, are told once, and are facts from then on.
6. **Used by:** directions ("by the Crooked Oak"), talk ("Anything worth seeing?", "What happened here lately?"), remarks in passing, walks to a favourite spot, mourning, keeping off a place of death, woodcutters at real trees, the AI's notes, quests (`keepsake`, `lights`, `mourn`), the Marines' beat, what you overhear.

**Not built:** people do not know the land of islands they have never lived on; no names for single streets' props.
