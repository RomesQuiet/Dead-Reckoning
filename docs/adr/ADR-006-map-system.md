# ADR-006: Map system with continuous zoom

Status: ALL FIVE MILESTONES BUILT (2026-12-06, developer: "build them all"): M-A camera, M-B labels + scale bar + grid, M-C flags + waypoint, M-D route + wind + layers, M-E relief (developer, 2026-12-06: "plan new map controls and dynamic zooming, more coherent, like a good map system, like Ubisoft's. Just plan.")

## Context
The sea is now 100 km across (radius 50 km: islands 1.5x bigger, 2.5x further apart, cities up to 375 houses).
Today's map (`src/view/map_screen.gd`) has 4 fixed zoom steps (E cycles them), a list on the side (up/down + Enter =
fast travel), and no panning: zoom 2+ is always centred on you. That cannot work for a world this size: you cannot look
at another island, plan a route, or place a mark.

## Decision (proposed)
**One camera, continuous zoom, levels of detail that fade in by zoom (like Ubisoft's Assassin's Creed maps).**

### Controls
| Action | Mouse + keyboard | Gamepad |
|---|---|---|
| Open / close | M, Esc closes | Back / B |
| Pan | drag with left button, or WASD (same pixels per second at any zoom) | left stick |
| Zoom | mouse wheel (towards the cursor) or Q / E | right stick up/down, or LT / RT |
| Centre on you | Space | R3 |
| Jump to the selected place | Enter on the list | A |
| Place / remove a mark | right click, or F | X |
| Cycle marks | Tab | Y |
| Layers menu | L | LB |
| Fast travel | confirm button on a visited place (as now) | A |
Arrow keys / D-pad still pick places in the list (the chart flies to the pick), so they do not pan. Edge scrolling is NOT used (the pause menu eats the mouse). Keys come from ACTIONS in `input_setup.gd` only.

### Zoom
- A single float `zoom` in log scale (`zoom = 2^k`), `k` smooth-lerped (0.15 s) to its target so wheel steps glide.
  Range: whole sea (fits 100 km in the window) to 1 m = ~3 px (house level).
- Zooming keeps the point under the cursor fixed (pan correction), so you can aim at an island from afar.
- Four **detail bands** pick what is drawn (fade 0.3 s across band edges, no popping); band edges expressed as
  *metres per screen pixel* so they do not depend on the window size:
  1. Sea (> 60 m/px): islands as silhouettes (grey until visited, coast only), the storm ring, big sea lanes, your ship.
  2. Archipelago (15-60): island names (visited), towns as dots, bases/fortresses/HQ icons (known), your marks.
  3. Island (3-15): coastline, rivers, lakes, hill shading, settlements with their names, docks, shipyards, notice boards you read.
  4. Street (< 3): streets + names, walls, houses, the places you have been inside (`World.visited`).
- Labels: priority list (HQ > cities > towns > villages > hamlets), collision test so none overlap, size by rank.

### Fog of war + information rule
Only what reached the player is drawn (spec info rule): unvisited islands are silhouettes with no name; sites (Marine
bases...) only once seen or told by someone (`order.KnownAt`); other ships only while in sight. "Last seen" markers fade
with age. Terrain relief is drawn only for visited ground, by sampling `terrain.height` into a cached texture per island
(rendered lazily on a worker thread, saved with the world seed, not the save).

### Layers (toggle in the L menu, remembered in Settings)
Places, Marine/pirate sites, Quests + notices, Your marks, Ships seen, Wind (arrows) and current route, Grid + scale bar.

### Routes and travel
- Click/confirm a place: shows the route line from `world_gen.router` (wind-aware, the same A* the ships use), distance,
  time at full speed with today's wind, and hazards known on the way. Fast travel needs a dock, as now.
- A waypoint (flag) you set also shows as a compass marker on the HUD and as an edge arrow.
- Auto-follow: the minimap-free HUD already has edge arrows; they point at the active waypoint.

### Architecture (small steps)
1. `map_view.gd` = pure camera maths (zoom, pan, screen<->world, detail band, label placement) with `tests/test_map_view.gd`
   (pure, headless): zoom-to-cursor keeps the point fixed; bands change at the right m/px; panning is clamped to the sea.
2. `map_screen.gd` keeps lists + fast travel, draws through the camera (replaces `ZOOMS`, `_zoom`, hard-coded 50700/50500).
3. Marks: saved in the save file (`player.marks`, bump `Save.VERSION`), max 40.
4. Relief cache + label placement (steps above need profiling: 30+ islands, up to ~375-house cities).
5. Probe `probe_map.gd`: screenshots at each band.

### Milestones
M-A camera + zoom + pan (mouse/keys/pad) and bands 1-3 | M-B street band, labels, scale bar | M-C marks + waypoint + HUD arrow |
M-D route line + wind layer + layers menu | M-E relief texture + polish.

## Options considered
- Keep 4 steps, add panning only: smallest, but zoom jumps by 2.5-3x are jarring at this scale. Rejected.
- A real 3D "map table" with a mesh: too much for the gain now; the 2D chart already matches the ship's-log look.

## Consequences
- The world is 100 km wide, so every band must stay cheap (draw only what is on screen: islands culled by rectangle).
- Needs `Save.VERSION` bump for marks. Interim (2026-12-06): `ZOOMS` rescaled to [1, 20, 100, 300] so the existing steps keep showing the same detail on the bigger sea.

## Built so far (M-A, 2026-12-06)
- `src/sim/map_view.gd` (pure camera: `snap/focus/zoom_at/drag/pan/step`, `band()`, `weight(edge)`), test `tests/test_map_view.gd`.
- `map_screen.gd`: the chart is a clipped child `Chart` (the page, frame and lists are drawn by the screen itself); opens on you at 25 m/px; wheel / Q / E / right stick / triggers zoom (wheel at the pointer), drag / WASD / left stick pan, Space centres, list picks fly there; islands drawn by rectangle (big ones stay when their middle is off screen); settlement dots, then names, then streets/walls/houses fade in by zoom; unvisited islands are silhouettes with "?" until the sea band is passed.
- Actions in `input_setup.gd`: `map_pan_*`, `map_zoom_in/out`, `map_wheel_in/out`, `map_drag`, `map_center`. Probe `tests/probe_map.gd -- /abs/prefix`; `map.show_zoom(m)` sets a zoom for probes.

## Built since (M-B..M-E, 2026-12-06)
- **M-B:** `MapView.place_labels` (highest priority wins, nothing overlaps, off-chart dropped), `nice_step`, `length_text`; scale bar (bottom-left), grid (nice steps >= 80 px, labelled in km E/W/N/S).
- **M-C:** `player.marks` (max 40, oldest goes) + `waypoint`, saved in the player's save (tolerant: older saves just have none, so no Save.VERSION bump was needed). Right click / F / X plants a flag (on an old flag = takes it away), Tab = next flag (flies there). The HUD (`hud_frame._markers`) shows the waypoint like a mission point, distance in m/km.
- **M-D:** route line from `world_gen.router` (wind-aware: tacks into the wind) to the waypoint, or to a visited place picked in the list; arrows along it, length + sailing time (route cost / 14 m/s, the same game-minute convention as fast travel). Layers menu (L): Marine places, Quests, People you met, Your flags, Ships in sight (only ships that exist = in sight), Route, Relief, Wind, Grid; the switched-off ones are `Settings.map_off` (default "wind,grid"). **Bug found on the way: `SeaRoute.EXTENT` was still 20.8 km: ships and routes beyond that were broken on the 100 km sea; now 51 km (`MAX_EXPAND` 45000); test_sea_route checks a 98 km route.**
- **M-E:** `src/sim/relief.gd` (heights -> shaded Image: low green, mid brown, high pale; light from the NW) drawn over visited islands; the ground is sampled 250 points a frame (a sample costs ~45 us), nearest the chart's middle first, cached per world.
- Probe: `tests/probe_map.gd -- /abs/prefix` (opening, whole sea with wind/grid/flags/route, island, streets).
- Not done (ideas): relief saved between sessions, route cost shown per leg, marks with names, mission-board waypoints.
