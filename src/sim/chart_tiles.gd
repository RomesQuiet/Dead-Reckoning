extends RefCounted
## The chart's ground as tiles (2026-12-27, the rebuilt map), the way web maps do it. Pure maths + sampling.
## Each island has one root square round it; every tile splits into 4 for twice the detail. A tile is SIDE x SIDE
## samples: RES intervals plus one sample beyond each edge, so the shading meets its neighbour without a seam.
## A key is Vector3i(depth, x, y), x and y counting from the root's north-west corner.
## A sample is two numbers: ground height (m) and how much of it lies under trees (0..1).

const Terrain := preload("res://src/sim/terrain.gd")
const Flora := preload("res://src/sim/flora.gd")

const RES := 128  ## intervals across a tile
const SIDE := RES + 3  ## samples: -1 .. RES + 1
const FINEST := 1.0  ## m between samples at the closest zoom
const TREES_FROM := 4.0  ## m between samples: at this and finer, the real trees are stamped in
const CHUNK := 64.0  ## the patch plants grow by (terrain_view.CHUNK): the chart's trees stand where the real ones do
const CROWNS := {"round": 3.0, "autumn": 3.0, "pine": 2.4, "snowpine": 2.4, "palm": 2.6, "jungle": 3.6, "blossom": 2.6,
	"acacia": 3.4, "dead": 1.2, "cactus": 1.0, "bush": 1.1}  ## crown radius (m) at scale 1


static func half(radius: float) -> float:
	return radius * (Terrain.BOUND + 0.01)


## Width of a tile at this depth, in metres.
static func span(radius: float, depth: int) -> float:
	return 2.0 * half(radius) / float(1 << depth)


## Metres between samples at this depth.
static func texel(radius: float, depth: int) -> float:
	return span(radius, depth) / RES


static func deepest(radius: float) -> int:
	return maxi(ceili(log(2.0 * half(radius) / (RES * FINEST)) / log(2.0)), 0)


## The coarsest depth whose samples are no farther apart than `wanted` metres.
static func depth_for(radius: float, wanted: float) -> int:
	return clampi(ceili(log(2.0 * half(radius) / (RES * maxf(wanted, 0.01))) / log(2.0)), 0, deepest(radius))


## The tile's square, in metres from the island's middle.
static func rect(radius: float, key: Vector3i) -> Rect2:
	var s := span(radius, key.x)
	return Rect2(Vector2(key.y, key.z) * s - Vector2.ONE * half(radius), Vector2.ONE * s)


## Is any of the island (or its shallows) in this tile?
static func touches(radius: float, key: Vector3i) -> bool:
	var r := rect(radius, key)
	return Vector2.ZERO.clamp(r.position, r.end).length() < radius * Terrain.BOUND


## The tiles at `depth` that the view (metres from the island's middle) can see.
static func visible(radius: float, depth: int, view: Rect2) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var h := half(radius)
	var s := span(radius, depth)
	var last := (1 << depth) - 1
	var from := ((view.position + Vector2.ONE * h) / s).floor()
	var to := ((view.end + Vector2.ONE * h) / s).floor()
	for y in range(maxi(int(from.y), 0), mini(int(to.y), last) + 1):
		for x in range(maxi(int(from.x), 0), mini(int(to.x), last) + 1):
			var key := Vector3i(depth, x, y)
			if touches(radius, key):
				out.append(key)
	return out


## The tile `up` levels above this one.
static func ancestor(key: Vector3i, up: int) -> Vector3i:
	return Vector3i(key.x - up, key.y >> up, key.z >> up)


## Where this tile lies in the picture of its ancestor `up` levels above (in picture pixels; up = 0 is the tile itself).
static func region(key: Vector3i, up: int) -> Rect2:
	var part := 1 << up
	var s := float(RES) / part
	return Rect2(Vector2(1.5, 1.5) + Vector2(key.y & (part - 1), key.z & (part - 1)) * s, Vector2.ONE * s)


## The tile's samples, row by row (height, trees interleaved): empty if `stop.now` turned true meanwhile.
## Safe on a worker thread (only reads the terrain). `biome` {} = no trees.
static func sample(terrain: RefCounted, i: int, key: Vector3i, biome: Dictionary, stop: Dictionary = {}) -> PackedFloat32Array:
	var isl: Dictionary = terrain.islands[i]
	var rad := float(isl.radius)
	var center := Vector2(isl.pos[0], isl.pos[1])
	var r := rect(rad, key)
	var step := r.size.x / RES
	var out := PackedFloat32Array()
	out.resize(SIDE * SIDE * 2)
	for y in SIDE:
		if stop.get("now", false):
			return PackedFloat32Array()
		for x in SIDE:
			var local := r.position + Vector2(x - 1, y - 1) * step
			var d := local.length()
			out[(y * SIDE + x) * 2] = terrain._island_height(i, isl, center.x + local.x, center.y + local.y, d) if d < rad * Terrain.BOUND else Terrain.OPEN_SEA
	if step <= TREES_FROM and not biome.is_empty() and not biome.get("flora", {}).is_empty():
		_plant(out, terrain, i, biome, Rect2(center + r.position, r.size), stop)
	return PackedFloat32Array() if stop.get("now", false) else out


## Stamps every tree crown that reaches into the tile (`world` = the tile in world metres).
static func _plant(out: PackedFloat32Array, terrain: RefCounted, i: int, biome: Dictionary, world: Rect2, stop: Dictionary) -> void:
	var step := world.size.x / RES
	var reach := world.grow(step + 5.0)
	var from := (reach.position / CHUNK).floor()
	var to := (reach.end / CHUNK).floor()
	for cz in range(int(from.y), int(to.y) + 1):
		for cx in range(int(from.x), int(to.x) + 1):
			if stop.get("now", false):
				return
			for p: Dictionary in Flora.scatter(terrain, i, biome, Vector2(cx, cz) * CHUNK, CHUNK):
				var crown: float = CROWNS.get(p.kind, 0.0) * p.scale
				if crown <= 0.0:
					continue
				var at := (Vector2(p.x, p.z) - world.position) / step + Vector2.ONE  # in samples
				var rr := maxf(crown / step, 0.6)
				for y in range(maxi(ceili(at.y - rr), 0), mini(floori(at.y + rr), SIDE - 1) + 1):
					for x in range(maxi(ceili(at.x - rr), 0), mini(floori(at.x + rr), SIDE - 1) + 1):
						var k := (y * SIDE + x) * 2 + 1
						var cover := clampf(1.4 - Vector2(x, y).distance_to(at) / rr, 0.0, 1.0)
						out[k] = maxf(out[k], cover)


## The samples as a picture the chart's shader reads (red = height, green = trees).
static func image(samples: PackedFloat32Array) -> Image:
	var img := Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RGF, samples.to_byte_array())
	img.convert(Image.FORMAT_RGH)
	return img
