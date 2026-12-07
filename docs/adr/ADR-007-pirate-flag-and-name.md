# ADR-007: Your own pirate flag, nickname and name

**Status:** Proposed (2026-12-07), waiting for the developer's approval. Nothing built.

## Context
Developer: think better about how the player joins a faction; a pirate designs their flag in a pop-up, it then flies on their ship and shows top right, and a nickname comes from the flag and what they did; the player has a name capped at about 10 letters.

Today: the Marines are joined on land (`dialogue_box.gd` "join") or at sea (`errands.gd hail`); pirates either through a sea-ruler faction (`player.member_of`, reputation) or a world-order crew (`player.pirate_crew`, power + captain's nature). You can't lead your own crew, you have no name, and the land "join" never looks at `pirate_crew` (so a crew pirate can enlist in the Marines).

## Decided by the developer
- Your own flag only as a **captain of your own crew or a solo pirate**. Under another captain you fly theirs.
- Becoming a pirate captain or a solo pirate is **easy**.
- A pop-up makes the flag; on OK it flies on your ship and shows in the top-right circle.
- A nickname is made from the flag and what you have done.
- A player name, capped at 10.
- The flag is built from parts (not painted).

## Goals / not goals
- Goals: raise your flag any time, no requirements; one allegiance at a time; name; nickname; all saved.
- Not now: recruiting more kinds of crew, a painting grid, NPC AI talk using your name, waving cloth, flags on the map.
- It would be a failure if: raising the flag felt gated, or people knew your flag or nickname before word reached them.

## Decision
Items marked *(call)* are Claude's choices; change any of them.

**Name.** A text field on the New world screen, 1-10 characters (letters, spaces, `'` `-`) *(call)*; empty = "Sailor" *(call)*. Saved with the player; older saves get "Sailor".

**Raise your flag.** A button on the Character page of the game menu. Opens the pop-up: pattern, three colours, emblem (the lists in `flags.gd`), Random, Cancel, OK, with a live preview; works with mouse, keys and gamepad.
- Alone = solo pirate. With anyone in your crew (hired navigator, followers) = their captain. Same state, only the title differs.
- If you serve a crew or faction (Marines, kingdom, government, rebels, pirates), a warning says you'll leave it *(call: all of them)*. Leaving the Marines is desertion: -50 reputation with them *(call)*.
- Raising the flag alone gives no bounty; deeds do *(call)*.
- Joining any crew or faction later strikes your flag (warned first). The design and nickname are kept; "Raise your flag" opens with them *(call)*.

**One allegiance.** One shared check used by the land dialogue, the sea hail and the flag button, so the Marine-while-pirate hole closes.

**Where it shows.** Your boat (any class) flies it through `world_gen.fly_flag` with key `player`; the HUD circle paints your flag (or your crew's / the Marines' when you serve them). The key is in `flags_known`.

**Nickname.** None at first *(call)*. Given the first time, under your own flag, you rob a ship, sink a ship or beat a captain *(call)*. Two words: one from the flag (its main colour or emblem), one from that deed, from lists in `data/nicknames.json` (e.g. "Red Reaper"). Fixed once given *(call)*. Shown like other captains: `"Red Reaper" Name`.

**Information rule.** Your flag and nickname travel as deeds (`src/sim/word.gd`): an island's people, posters and patrols use them only once word has arrived. A Marine who has heard that your flag is a pirate's, and sees it, treats you as a pirate *(call)*; one who hasn't, doesn't.

## Options considered
- **Flag only as own captain / solo** (picked) vs. on turning pirate at all (odd under another captain) vs. personal mark + ship flag (more to build).
- **Build from parts** (picked) vs. paint grid (much more work, bad on a gamepad, the game couldn't describe it).

## Consequences
- Save gets: name, own flag design, flying or not, nickname. All validated on load, old saves still work.
- A second pirate state exists beside `pirate_crew` and `member_of`; the shared check keeps them from overlapping.
- Tests: a new `tests/test_own_flag.gd` (name cap, raise/strike, one allegiance on all three routes, boat and HUD flag, nickname only after a deed, word not arrived = unknown, save/load), plus `test_save`, `test_flags`, `test_menu` (new texts need PT-PT lines while the checker requires them).

## Left to the builder
Pop-up layout in the ship's-log look, flag height on small boats, nickname word lists.
