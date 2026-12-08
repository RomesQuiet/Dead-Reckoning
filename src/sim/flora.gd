extends RefCounted
## What grows on a patch of an island (M2.6): trees, bushes, grass, rocks, from its biome (data/worldgen.json
## "biomes"). Pure + deterministic: the same island and patch always grow the same plants, so a ground chunk
## that is freed and built again looks the same. Drawn by src/view/flora_view.gd.

const BEACH_TOP := 2.0  ## nothing grows on the sand
const ROCK_LEAN := 0.6  ## rise per metre (about 31 degrees): a wide rock on more hangs over nothing
const PLANT_LEAN := 1.1
const TOWN_CLEAR := 1.35  ## share of a town's radius kept clear (streets, the square)
const DOCK_CLEAR := 14.0  ## metres kept clear round the dock's land end


## Plants on the square patch [origin, origin + size] of `island` (index `i` in terrain.islands):
## [{"kind", "x", "z", "y", "scale", "yaw"}] in world coordinates.
static func scatter(terrain: RefCounted, i: int, biome: Dictionary, origin: Vector2, size: float) -> Array:
	var island: Dictionary = terrain.islands[i]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(island.seed), int(origin.x), int(origin.y)])
	var kinds: Dictionary = biome.flora
	var count := int(size * size / 1000.0 * float(biome.density))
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
