# Own pirate flag, nickname and name: build plan

**Spec:** `docs/adr/ADR-007-pirate-flag-and-name.md` (approved 2026-12-07; the developer said "build it": built in one session).
**Test:** `tests/test_own_flag.gd` (written first), plus test_save, test_flags, test_menu, test_factions, test_order, test_errands, test_naval, test_newgame.

1. `src/sim/pirate_name.gd` + `data/nicknames.json`: `clean(v)`, `flag(v)`, `nickname(design, kind, seed)`.
2. `player.gd`: `player_name, own_flag, flag_up, nickname`; `title(), serving(), leave_service(), join_block(faction), raise_flag(design), strike_flag(), flag_key(), deed_of_note(kind)`; save/load.
3. Name field on the New world screen (`SaveGame.pending_name`).
4. One allegiance: land join (`dialogue_box.gd`), sea join (`errands.gd`).
5. Flag page + Character page buttons (`pause_menu.gd`); boat flag (`world_gen.gd`); HUD circle (`hud_frame.gd`).
6. Nickname hooks (rob/beat in `naval.gd`, sink in each ship's `hit`), posters, Marines (`order_ship.gd`).

## Review focus
- Names with only symbols or spaces become "Sailor"; long names are cut at 10.
- A hand-edited save with a nonsense flag loads without a flag, not with a crash.
- Esc on the flag page changes nothing.
- An island that hasn't heard shows no nickname.
- Changing ship class keeps the flag on the new hull.
