# ADR-011: Why fights start, and how they end

**Status:** built in 1.8.0-alpha (2026-12-26). Not play-tested.

## Context
Developer: "review combat on land and on sea....specially the reasons why they start."
What the review found:
- A pirate ship attacked because its captain's nature said so: an empty rowing boat or a warship, all the same. They shouted "your cargo or your life" and there was no way to answer.
- A wanted captain got a navy ship made out of nothing 320 m behind them; bounty hunters with made-up names appeared 45 m away (against ADR-009).
- Whoever disliked you enough hit you without a word. Soldiers never said "you are under arrest". Nobody could give in.
- Neighbours who hated each other never did anything about it.

## Decision
1. **Nobody is "hostile": somebody wants something or has something against you.** `src/sim/quarrel.gd` (pure) says why, from what they can SEE or have HEARD.
   - Sea: cruel = only prey that cannot hit back; greedy = a laden hold and no great risk; conqueror = a toll in his own waters, or your flag; honourable and free spirits only answer; Marines = the price on your head.
   - Land: arrest, bounty, purse, digging, and what they remember of you (beaten, robbed, killed, insulted, threatened, heard, wrong flag).
2. **They say it and wait** (seconds in `data/quarrels.json`; at sea counted from hailing distance, 130 m). You can pay, hand over half the cargo, strike your flag, turn about, say sorry (who forgives depends on who they are), make amends, come quietly, walk off, or refuse.
3. **In a fight T gives in.** They take a share and leave you be for two minutes. A killer is rarely forgiven; the cruel often don't stop.
4. **Nobody from nowhere:** hunters are a real crew within 30 km (letters of marque first); Marine ships that sight you come from further off instead of the patrol ship, which is gone. What you pay goes into the crew's real purse and hold.
5. **Bad blood between neighbours** comes out near you: fists until one has had enough, 40 seconds, or a soldier steps in.

## Consequences
- An empty small boat is mostly left alone: a gentler start, and a full hold is worth guarding.
- A new kind of attacker must set meta `wants` {why, coins, nature}, or remember why.
- A brute (`data/ai/brute.json`) still says nothing.
