extends RefCounted
## Hill shading for the map (ADR-006 M-E): an island's heights (a square grid sampled from the terrain) become a
## picture: land tinted by height (low green, up through brown to pale rock), lit from the north-west so hills have a
## bright and a dark side; sea stays clear. Pure: heights in, Image out.

const LOW := Color("#6f9a4e")
const MID := Color("#9a8a52")
const HIGH := Color("#d8d2c4")


## Colour of land at height `h` (m) with light `lit` (0 dark .. 1 bright, 0.5 flat ground).
static func color(h: float, peak: float, lit: float) -> Color:
	var t := clampf(h / maxf(peak, 1.0), 0.0, 1.0)
	var base := LOW.lerp(MID, clampf(t * 2.0, 0.0, 1.0)).lerp(HIGH, clampf(t * 2.0 - 1.0, 0.0, 1.0))
	var shade := 0.62 + 0.76 * lit
	return Color(clampf(base.r * shade, 0.0, 1.0), clampf(base.g * shade, 0.0, 1.0), clampf(base.b * shade, 0.0, 1.0), 0.85)


## `heights`: n x n metres, row by row (row 0 = the smallest z); `cell`: metres per pixel; `peak`: the island's high point.
static func build(heights: PackedFloat32Array, n: int, cell: float, peak: float) -> Image:
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var h := heights[y * n + x]
			if h <= 0.0:
				img.set_pixel(x, y, Color(LOW, 0.0))  # (clear, but green: a stretched picture would show a dark fringe on the shore)
				continue
			var dx := heights[y * n + mini(x + 1, n - 1)] - heights[y * n + maxi(x - 1, 0)]  # slope east
			var dz := heights[mini(y + 1, n - 1) * n + x] - heights[maxi(y - 1, 0) * n + x]  # slope south
			var lit := clampf(0.5 + (dx + dz) / (2.0 * cell) * 0.9, 0.0, 1.0)  # light from the NW: a face rising to the east/south looks west/north, so it is bright
			img.set_pixel(x, y, color(h, peak, lit))
	return img
