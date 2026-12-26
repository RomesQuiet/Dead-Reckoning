# ADR-014: what traders, Marines and pirates are at ashore

**Status:** built in 1.10.0-alpha (2026-12-26), waits for the play-test.

**Context.** Developer: "enhance pirates, merchants and marines activity, mind that they're all NPCs". ADR-009: nothing comes from nowhere.

**Decision.** The books already say what everybody is at; close to you it is shown by the people themselves.
- **Cargo** (`shore_life.gd`): what a ship landed is carried from the dock to the market by islanders with time on their hands, paid a few coins a load out of the island's money. Trading ships run from pirates they sight, unless Marines are nearer.
- **Marines:** squads walk a beat of real places, question people, and go to look where something was reported (whoever saw it tells them). Sentries at posts walk fixed rounds with stops: a watch you can learn.
- **Pirates** (`raids.gd task_of`) do what their crew is doing in the Ledger: `spending` = drink and dance, `lying low` = a camp with a fire by some landmark, `refitting` = buying stores (their coins to the island, goods to their hold), `treasure` = digging, `raiding` = a raid. What they bury is out of their own purse. Marines notice the peaceful ones only from close by.

**Not built:** Marines escorting convoys; captains haggling in person.
