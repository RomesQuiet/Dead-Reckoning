# ADR-012: Stealth

**Status:** built in 1.9.0-alpha (2026-12-26). The rules are Claude's choice: the developer asked to start without a wish list. Not play-tested.

## Context
Developer, 2026-12-26: "continue working on the performance and start with stealth". The world runs on one rule already: nobody
knows what they did not see, hear or get told. But whoever stood within 25 m "saw" you, behind their back and in the dark, so
nothing could be done unseen.

## Decision
1. **Eyes** (`src/sim/stealth.gd`, pure). What somebody makes of you, 0..1: how far, in front of them or at the edge of their eye (nothing
   behind), how light it is where you are (day, night, a lamp), whether you crouch, stand in high grass, or run. Walls block. Every "did
   anyone see that?" in the game asks this now: thefts, killings, raids on Marine posts, deeds.
2. **Ears.** Your steps carry 2 m crouched, 6 m walking, 13 m running, more on boards and stone, less on grass and in rain.
3. **Only wrong things matter.** You are free to walk about. Wrong is: in somebody's house, inside a Marine post, at somebody's purse, chest
   or counter, carrying somebody. Then whoever makes you out grows sure of it: *hm?* (looks), *who's there?* (comes to look), *caught*.
   Out of sight again, they search where they last saw you, then give up.
4. **Caught** is not a game over: the owner tells you to get out and gives you a moment; a thief is shouted after; Marines who hear it come,
   and it goes on as any quarrel (ADR-011: pay, come quietly, run, fight).
5. **Who was it?** Seen in the dark from far off you are "somebody": an alarm, but no bounty.
6. **What you can do:** crouch (C); from behind, E lifts a purse and a blow puts them to sleep without a sound (not somebody far stronger);
   carry the sleeping or dead out of sight; open a chest that isn't yours; take something from a counter while nobody looks.
7. **Nothing from nowhere** (ADR-009): a purse holds what that person has, a chest what the household has, a counter what the island has in store.
8. **An eye on the screen** says how well you are made out by whoever sees you best; a mark over a head says who is suspicious. It shows only
   what you could see yourself: people in view.

## Consequences
- Somebody put to sleep from behind does not know it was you.
- A new crime asks `errands._seen_doing` or `character.sees_you()`, never `sees(player position)`.
- Not built: disguises, picking locks, dogs, throwing a stone to lure somebody.

## Second half (1.10.0-alpha, 2026-12-26; developer: "I want horizon and AC depth stealth")
Built in `src/view/tricks.gd` and `hideouts.gd`: hay heaps to hide in and pull people into, bushes and long grass; a thrown stone and a whistle to bring somebody over (fooled too often, they get wary); marking people (you see where you last SAW them, not through walls); leaping on somebody from above; a blade kills, bare hands put to sleep; a second one beside them too, once you have practice; bodies hidden in hay or growth; a Marine uniform taken off a sleeper (officers and close looks see through it); standing among people; the alarm bell a soldier runs to, whose rope you can cut; lamps you can put out; listening in on talk. Caught: soldiers who see you come for you with words first; out of sight they lose you, go to where they last had you, and search from place to place, hay first.
Still not built: picking locks, dogs, takedowns while hanging from a ledge, traps.
