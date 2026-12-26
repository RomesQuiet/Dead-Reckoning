# 1.8.0-alpha: reasons, hitboxes, places (2026-12-26)

## Fights
See ADR-011. In short: they say what they want, you can answer, and in a fight you can give in.

## Hitboxes (tests/probe_hitboxes.gd: rays at knee, hip and head height; share of rays that were wrong)
| | Before | After |
|---|---|---|
| Watch towers | 70% | 0% |
| Fort walls | 23% | 0% |
| Cannonball bursting before it touches a small boat | 71% of shots | gone (it follows the planks) |
| Fountains: walked through | 28% | 0% |
| Benches: walked through the back | 21% | 0% |

Also solid now: lamp posts, flagpoles, the "boats for sale" sign, barrels, timber and the ship on the slip in shipyards.
Left: small posts on piers. Scanned props can only be checked with the graphics card (their shapes come from their measured sizes).

## The world
- Ten histories (whalers, an old kingdom, smugglers, a battlefield, pilgrims, miners, castaways, farmers, woodland, plague); each island has one, and 3 to 14 landmarks that tell it: 29 kinds, each built from its own seed, 95 names, 58 stories with the names of families who live there.
- Coming upon one names it (15 XP), marks it on the map; E tells its story.
- Each town lives from something (fishers, woodcutters, herders, beekeepers, potters, weavers, smiths, gardeners, chandlers, healers) and shows it by its houses.
- Birds by place: gulls, doves, crows, kites, parrots, swallows, eagles, egrets.

## Speed (nothing else running, so not comparable with the numbers of the afternoon)
A walk through the biggest town: 6.5 ms of the game's own thread a frame, 4 calls over 4 ms in 900 frames. Coming up to it by boat: worst stop 27 ms.

## Not checked
Nothing was seen in the game's window. Pictures `docs/screenshots/2026-12-26/v180_cpu_*` were drawn by Blender.
