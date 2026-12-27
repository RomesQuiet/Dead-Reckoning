# ADR-018: the map is a chart drawn from the real ground, only while it is open

**Status:** built 2026-12-27 (1.13.0-alpha), waits for the developer's play-test. Replaces the drawing part of
ADR-006 (its camera, `map_view.gd`, is kept).

## Context
Developer: "rebuild the map completely, so it has high resolution, fidelity, is easy to use, and many more.
don't want performance decrease at all on the game." The old map drew coastlines from 72 rays and a coarse
relief built during play.

## Decision
- **Ground as tiles** (`src/sim/chart_tiles.gd`): each island is a square that splits into four for twice the
  detail, down to about 1 m a sample. A sample is the real terrain height plus tree cover, so the chart's coast,
  hills and woods are the world's own.
- **Worked out on worker threads at low priority, only while the chart is open**, the coarse picture first.
  On closing, only each island's whole picture is kept (also in the terrain cache).
- **Painted by two 2D shaders** (`src/view/map/`): hill shading, height lines, coast, shallows, forest, sea.
- **The 3D world is not drawn** while the chart is open (`disable_3d`).
- **Information rule unchanged:** only visited islands are charted; search finds only known names.

## Consequences
- Nothing of the map runs while you play (the old one pre-worked relief in the background).
- The first look at an island after starting the game is rough for a moment, then sharpens.
- `src/sim/relief.gd` is gone.
