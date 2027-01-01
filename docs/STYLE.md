# The look of Dead Reckoning

(Developer, 2026-12-25: "Define a realistic and coherent style. Give less lowpoly art." This page is the yardstick: a new
model, colour, texture, animation or effect fits it, or it doesn't go in.)

## In one line
**Weathered realism, age of sail (about 1700-1750), natural light.** The world looks lived in, used and mended: salt,
sun, mud, tar, linen. If a thing could not have stood on a quay in 1720, it does not stand on ours.

## The five rules
1. **Photo-real surfaces, honest shapes.** Every surface is a photo-scanned material (colour, relief, roughness). No flat
   colours, no toon light, no box standing in for a thing you can walk up to. Curves are curved: nothing you can touch
   shows an octagon at arm's length.
2. **Natural pigments only.** Limewash, ochre, madder red, faded indigo, umber, lamp black, raw linen, tarred wood. The
   dyes are listed in `data/looks.json`; walls, roofs and land in `data/worldgen.json`. Nothing brighter than a madder
   coat in the sun. Neon green, pure blue, pure white and pure black do not exist here.
3. **Everything has been used.** Edges are worn, plaster has stains, cloth has folds, faces have weather in them. Two of
   the same thing never look like twins (tone, turn and dirt vary by place or by name, never by a random draw).
4. **Light does the drama, not colour.** One sun, a real sky, soft shadows, lamps that are warm and few. The grade is
   gentle (AgX). A scene reads by light and dark first.
5. **People are the best thing on the screen.** If time or frames are short, the people near you keep their detail and
   the wall behind them gives way.

## Where each thing comes from
| Thing | How it is made | Files |
|---|---|---|
| People | our own bodies and clothes from MakeHuman's free (CC0) base, sewn and draped by our tools | `tools/people/`, `assets/people/`, `src/view/people/` |
| Motions | recorded by real performers (Microsoft Rocketbox, MIT) and Mesh2Motion (CC0), moved onto our skeleton | `tools/people/bake_motion.py`, `csharp/Sim/Motion.cs` |
| Ground, walls, roofs, wood | photo materials (Poly Haven, CC0) | `tools/surfaces.json`, `tools/surfaces.py` |
| Barrels, tools, weapons, rocks... | photo-scanned models (Poly Haven, CC0), slimmed down | `tools/props/`, `data/props.json`, `src/view/props.gd` |
| Trees and bushes | grown in code, wearing pictures of real branches | `tools/props/branches.py`, `src/view/tree_maker.gd` |
| Houses | built in code from a kit of parts, each culture with its own materials | `src/view/facade.gd`, `house_style.gd` (`WALLS_OF`) |
| Ships | built in code, plank by plank, each class with its own rig and carving | `csharp/Sim/Shipwright.cs`, `src/view/ship_model.gd` |

Every free asset in the game may be used in a game that is **sold**, with nothing to pay: CC0 or MIT only
(`ASSETS.md` lists each one). Nothing that asks for credit in a way we could forget, nothing "free for
non-commercial use", nothing AI-generated of unknown origin, nothing that looks like another game's design.

## The islands' cultures
| Culture | Walls | Roofs |
|---|---|---|
| Harbour folk | limewash in earth colours, red and yellow brick, plaster falling off brick, some rubble, painted boards | clay tiles, mossy pantiles, slate, shingles |
| Whitewashed coast | white and pale blue limewash, coral slabs, warm blocks | flat with a balustrade, a dome, a curved front or a vine terrace; low clay roofs |
| Thatch villages | limewash over daub, painted planks, earth plaster | thatch a foot thick |
| Northern timber | boards in red, ochre and grey-blue, tarred or silver-grey boards, layered stone | wooden shingles, slate, turf; crossed bargeboards |
| Adobe towns | earth plaster in reds and ochres, warm blocks | flat with stepped corners; some clay |
| Blackstone folk | dark rubble, layered stone, dressed blocks, old brick | slate, dark red and mossy clay |

## The kinds of land (what lies underfoot, what the weather does)
Every kind has its own ground photos (`terrain.gdshader` LAND), small things (`litter_maker.gd` HERE), climbers and weeds
(`house_growth.gd` GROWS) and weather on walls and roofs (`world_gen.CLIMATES`: snow, moss, dust). A new kind of land needs a row in each.

## Movement
- Feet match the ground; nobody slides. A start, a stop and a turn take a moment.
- People look with their eyes, then their head, then their chest. They glance and go back to their own business.
- Hands and lips go with words. Whoever listens, listens.
- Work is done **at** something: an anvil, a net, a stall. Nobody mimes in thin air.
- Two people never do the same thing at the same moment.

## Wind, water and light
- **One wind.** Everything that moves in the air reads `air.gdshaderinc`: gusts are patches that travel. Nothing sways by itself, and no two edges move alike.
- **Water answers.** It lies calm behind an island, breaks white on what stands in it, darkens where a gust lies on it, clears over sand and takes red away first.
- **Light answers.** A cloud over the sun dims the place under it. Sand lights a chin from below, the sea does it blue. In a room the day comes in at the windows. With a low sun the warm colour lies on the sun's side only.

## The interface: quiet, with a trace of the baroque (developer, 2026-12-31: "way too baroque, everything too full")
- **One dark colour, see-through.** Fields thin out across themselves (gradients), the world shows softly behind. No boxes in boxes: space and a heading part things, not frames.
- **One gold, for what matters:** titles, what is chosen, hairlines that fade toward their ends. Text is ivory, small words a duller ivory. Red only for harm.
- **Few decorations:** the small leaf divider under a big title, corner strokes on a page, a diamond as the sign for quests and marks, the wind rose. Nothing else is carved.
- **Things are shown, not only named:** weapons photographed from their own model, people standing on a small stage, flags, meters, one icon family (a dark coin, a pale sign: `chart_marks.gd icon`).
- **Everything answers:** rows light up under the pointer, pages slide in from the side they lie on, parts come in one after another (`MenuUI.arrive`), open branches carry light. Short (0.1 to 0.3 s), never in the way.
- Parts: `src/view/gilt.gd` (the one StyleBox), `src/view/ui_theme.gd` (page, slim, strip), `src/view/menu/`.
## Checking a change
Photograph it in the game's own light before and after (`tests/hidden.ps1` runs the probes without a window):
`probe_look` (people), `probe_life` (what they do), `probe_art` (streets, houses, land), `probe_gallery` (single things).
