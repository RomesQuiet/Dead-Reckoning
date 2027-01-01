extends RefCounted
## What grows on a patch of an island (M2.6): trees, bushes, grass, rocks, from its biome (data/worldgen.json
## "biomes"). Pure + deterministic: the same island and patch always grow the same plants, so a ground chunk
## that is freed and built again looks the same. Drawn by src/view/flora_view.gd.

const BEACH_TOP := 2.0  ## nothing grows on the sand
const ROCK_LEAN := 0.6  ## rise per metre (about 31 degrees): a wide rock on more hangs over nothing
const PLANT_LEAN := 1.1
const TOWN_CLEAR := 1.35  ## share of a town's radius kept clear (streets, the square)
const DOCK_CLEAR := 14.0  ## metres kept clear round the dock's land end
## Felled trees and split rocks: key() -> anything. Never changed, only replaced (src/view/breakage.gd): ground is worked out on other threads.
static var gone := {}


## What a plant or a stone is called: its place, to a decimetre.
static func key(x: float, z: float, stone := false) -> String:
	return "%s%d_%d" % ["r" if stone else "", floori(x * 10.0), floori(z * 10.0)]


const STONE_VARIANTS := {"boulder": 5, "slab": 4, "shard": 4, "pebble": 5}  ## must match src/view/rock_maker.gd KINDS


const FULLER := 1.5  ## (developer, 2026-12-31: "the world needs to be fuller")


## Plants on the square patch [origin, origin + size] of `island` (index `i` in terrain.islands):
## [{"kind", "x", "z", "y", "scale", "yaw"}] in world coordinates.
static func scatter(terrain: RefCounted, i: int, biome: Dictionary, origin: Vector2, size: float) -> Array:
	var island: Dictionary = terrain.islands[i]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(island.seed), int(origin.x), int(origin.y)])
	var kinds: Dictionary = biome.flora
	var felled := gone
	var count := int(size * size / 1000.0 * float(biome.density) * FULLER)  # (the first ones stand where they always stood)
	var out: Array = []
	for k in count:
		var p := origin + Vector2(rng.randf(), rng.randf()) * size
		var kind := _pick(rng, kinds)
		var scale := rng.randf_range(0.7, 1.35)
		var yaw := rng.randf() * TAU
		if terrain.island_at(p.x, p.y) != i:
			continue
		var h: float = terrain.height(p.x, p.y)
		if h < BEACH_TOP or not _clear(island, p) or (island.has("rivers") and terrain.water_at(p.x, p.y) > h - 0.3):
			continue  # (nor in a river or a lake)
		var lean := Vector2(terrain.height(p.x + 1.5, p.y) - terrain.height(p.x - 1.5, p.y), terrain.height(p.x, p.y + 1.5) - terrain.height(p.x, p.y - 1.5)).length() / 3.0
		if lean > (ROCK_LEAN if kind == "rock" else PLANT_LEAN):
			continue  # on a cliff face they stick out into the air
		if not felled.is_empty() and felled.has(key(p.x, p.y)):
			continue
		out.append({"kind": kind, "x": p.x, "z": p.y, "y": h, "scale": scale, "yaw": yaw})
	return out


static func _clear(island: Dictionary, p: Vector2) -> bool:
	for town: Dictionary in island.get("towns", []):
		if p.distance_to(Vector2(town.pos[0], town.pos[1])) < float(town.radius) * TOWN_CLEAR:
			return false
	for pad: Dictionary in island.get("pads", []):  # nothing grows inside a fort or a shipyard
		if p.distance_to(Vector2(pad.pos[0], pad.pos[1])) < float(pad.radius) * 1.15:
			return false
	if island.has("dock") and p.distance_to(Vector2(island.dock[0], island.dock[1])) < DOCK_CLEAR:
		return false
	return true


static func _pick(rng: RandomNumberGenerator, table: Dictionary) -> String:
	var keys: Array = table.keys()
	keys.sort()  # dictionary order must not change the result
	var total := 0.0
	for k: String in keys:
		total += float(table[k])
	var roll := rng.randf() * total
	for k: String in keys:
		roll -= float(table[k])
		if roll <= 0.0:
			return k
	return keys[-1]


## Stones on the patch (art pass, 2026-12-14; developer: "real rocks on the ground, different rocks"): big shards and
## slabs stuck out of steep slopes (they break the smooth hill into crags), boulders on hillsides and rocky stretches of
## coast, pebbles everywhere. Its own random stream, so the plants above stay as they were.
## [{"kind", "v", "x", "z", "y", "scale", "yaw", "up": Vector3, "layer"}] in world coordinates.
static func stones(terrain: RefCounted, i: int, biome: Dictionary, origin: Vector2, size: float) -> Array:
	var island: Dictionary = terrain.islands[i]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(island.seed), "stones", int(origin.x), int(origin.y)])
	var rich := float(biome.get("stones", 1.0))
	var split := gone
	var dark := Color(biome.colors.rock if biome.colors.rock is Color else Color(String(biome.colors.rock))).get_luminance() < 0.2
	var out: Array = []
	for k in int(size * size / 1000.0 * 60.0 * rich):
		var p := origin + Vector2(rng.randf(), rng.randf()) * size
		var roll := rng.randf()
		var v := rng.randi()
		var yaw := rng.randf() * TAU
		var jit := rng.randf()
		if terrain.island_at(p.x, p.y) != i or not _clear(island, p):
			continue
		var h: float = terrain.height(p.x, p.y)
		var gx: float = terrain.height(p.x + 1.0, p.y) - terrain.height(p.x - 1.0, p.y)
		var gz: float = terrain.height(p.x, p.y + 1.0) - terrain.height(p.x, p.y - 1.0)
		var lean := Vector2(gx, gz).length() / 2.0
		var up := Vector3(-gx, 2.0, -gz).normalized()
		var coast := hash([int(island.seed), int(p.x / 90.0), int(p.y / 90.0)]) % 3 == 0  # rocky stretches of shore
		var s := {}
		if h < -2.5 or (h < 0.6 and not coast):
			continue
		if lean > 0.85:  # a crag: big pieces of the cliff
			if roll < 0.22:  # mostly ledges lying in the slope, now and then a half-buried shard
				# (2026-12-16) ledges up to 3x, not 5x: a 5x slab lying in a cliff read as a dark panel from the valley
				s = {"kind": "slab" if roll < 0.12 else "shard", "scale": lerpf(1.4, 3.0, jit), "sink": 0.55, "tilt": 0.85}
		elif lean > 0.38:  # a steep hillside: boulders and slabs, partly buried
			if roll < 0.22:
				s = {"kind": "boulder" if roll < 0.14 else "slab", "scale": lerpf(0.7, 2.6, jit * jit), "sink": 0.3, "tilt": 0.8}
			elif roll < 0.55:
				s = {"kind": "pebble", "scale": lerpf(0.12, 0.4, jit), "sink": 0.25, "tilt": 1.0}
		elif h < 2.0 and coast:  # a rocky shore: boulders down into the surf
			if roll < 0.18:
				s = {"kind": "boulder", "scale": lerpf(0.8, 3.2, jit * jit), "sink": 0.25, "tilt": 0.3}
			elif roll < 0.6:
				s = {"kind": "pebble", "scale": lerpf(0.15, 0.55, jit), "sink": 0.2, "tilt": 1.0}
		elif h >= 0.6:  # level ground: now and then a boulder, pebbles in the grass
			if roll < 0.012:
				s = {"kind": "boulder", "scale": lerpf(0.6, 2.0, jit * jit), "sink": 0.3, "tilt": 0.5}
			elif roll < 0.2:
				s = {"kind": "pebble", "scale": lerpf(0.08, 0.3, jit), "sink": 0.2, "tilt": 1.0}
		if s.is_empty() or not split.is_empty() and split.has(key(p.x, p.y, true)):
			continue
		if lean > 0.38 and s.kind != "pebble":  # (deeper on a steep place: their low side hung in the air)
			s.sink = minf(float(s.sink) + (lean - 0.38) * 0.35 + 0.1, 0.8)
		if island.has("rivers") and s.kind != "pebble" and terrain.water_at(p.x, p.y) > h + 0.3 and lean < 0.38:
			continue  # (no boulder in a calm lake)
		var layer := 10 if dark else (7 if s.kind == "shard" or s.kind == "slab" and lean > 0.85 else (6 if v % 3 == 0 else 5))
		out.append({"kind": s.kind, "v": v % int(STONE_VARIANTS[s.kind]), "x": p.x, "z": p.y, "y": h, "scale": s.scale, "sink": s.sink,
			"yaw": yaw, "up": Vector3.UP.lerp(up, s.tilt).normalized(), "layer": layer})
	return out
