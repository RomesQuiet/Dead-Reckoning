extends RefCounted
## What makes one island unlike the next (developer, 2026-12-26: "add way more details to the world, so it feels unique
## everywhere"): every island lived through something (whalers, an old kingdom, smugglers, a plague...), and what is left of it
## stands about its wild parts, each thing with a name and something to read. Pure, from the island's own seed: old worlds get
## them too, nothing else shifts. Safe on a worker thread (`ground.height`). Words: data/places.json.

const Data := preload("res://src/sim/data.gd")
const APART := 170.0
const OFF_TOWN := 45.0


static func cfg() -> Dictionary:
	return Data.shared("res://data/places.json")


static func history(isl: Dictionary, seed: int) -> String:
	var all: Dictionary = cfg().histories
	var fit := all.keys().filter(func(h: String) -> bool: return str(isl.get("biome", "temperate")) in all[h].biomes)
	return str(fit[posmod(hash([seed, int(isl.get("seed", 0)), "history"]), fit.size())]) if not fit.is_empty() else "castaways"


## The landmarks of one island: [{id, kind, pos: Vector3, yaw, seed, name, text}]. names: family names of its people.
static func make(seed: int, i: int, isl: Dictionary, ground: RefCounted, names: Array) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed, int(isl.get("seed", i)), "places"])
	var tale := history(isl, seed)
	var kinds: Dictionary = cfg().histories[tale].kinds
	var many := clampi(3 + int(float(isl.radius) / 330.0), 3, 14)
	var middle := Vector2(isl.pos[0], isl.pos[1])
	var out: Array = []
	var used := {}
	for n in many:
		var kind := _pick(rng, kinds, used) if n < many * 0.7 else _pick(rng, _any(), used)  # (most tell the island's own story, a few another)
		var at := _spot(rng, str(cfg().kinds[kind].where), middle, float(isl.radius), isl, ground, out)
		if not at.is_finite():
			continue
		used[kind] = int(used.get(kind, 0)) + 1
		var words: Dictionary = cfg().kinds[kind]
		var fill := {"name": _name(names, rng.randi()), "name2": _name(names, rng.randi()), "island": str(isl.name), "town": str(isl.towns[0].get("name", isl.name)) if not isl.get("towns", []).is_empty() else str(isl.name), "years": str(rng.randi_range(12, 90))}
		out.append({"id": "%d_%d" % [i, n], "kind": kind, "pos": at, "yaw": rng.randf() * TAU, "seed": rng.randi(), "history": tale,
			"name": str(words.names[rng.randi() % words.names.size()]).format(fill), "text": str(words.texts[rng.randi() % words.texts.size()]).format(fill)})
	return out


static func _any() -> Dictionary:
	var out := {}
	for k: String in cfg().kinds:
		out[k] = 1
	return out


static func _pick(rng: RandomNumberGenerator, kinds: Dictionary, used: Dictionary) -> String:
	var sum := 0.0
	for k: String in kinds:
		sum += float(kinds[k]) / (1.0 + 2.5 * int(used.get(k, 0)))
	var roll := rng.randf() * sum
	for k: String in kinds:
		roll -= float(kinds[k]) / (1.0 + 2.5 * int(used.get(k, 0)))
		if roll <= 0.0:
			return k
	return str(kinds.keys()[-1])


static func _name(names: Array, roll: int) -> String:
	return "Marlow" if names.is_empty() else str(names[posmod(roll, names.size())])


## Somewhere it fits: on the shore, on a height, on level ground; clear of towns, forts, water and the other places.
static func _spot(rng: RandomNumberGenerator, where: String, middle: Vector2, radius: float, isl: Dictionary, ground: RefCounted, others: Array) -> Vector3:
	var best := Vector3.INF
	for k in 46:
		var a := rng.randf() * TAU
		var p := middle + Vector2.from_angle(a) * radius * sqrt(rng.randf()) * 0.95
		if where == "shore":  # walk outward to where the land ends
			var r := radius * 0.2
			while r < radius * 1.25 and ground.height(middle.x + cos(a) * r, middle.y + sin(a) * r) > 1.1:
				r += 14.0
			p = middle + Vector2.from_angle(a) * maxf(r - 9.0, 0.0)
		var h: float = ground.height(p.x, p.y)
		if h < (0.7 if where == "shore" else 2.4) or (where == "shore" and h > 5.0) or ground.water_at(p.x, p.y) > h - 0.3 and h < 200.0 and ground.water_at(p.x, p.y) > -0.3:
			continue
		if isl.get("towns", []).any(func(t: Dictionary) -> bool: return p.distance_to(Vector2(t.pos[0], t.pos[1])) < float(t.radius) + OFF_TOWN) \
				or isl.get("pads", []).any(func(t: Dictionary) -> bool: return p.distance_to(Vector2(t.pos[0], t.pos[1])) < float(t.get("radius", t.get("r", 40.0))) + 30.0) \
				or others.any(func(o: Dictionary) -> bool: return p.distance_to(Vector2(o.pos.x, o.pos.z)) < APART):
			continue
		var worst := 0.0
		for q: Vector2 in [Vector2(5, 0), Vector2(-5, 0), Vector2(0, 5), Vector2(0, -5)]:
			worst = maxf(worst, absf(ground.height(p.x + q.x, p.y + q.y) - h))
		if worst > (2.6 if where == "high" else 1.7):
			continue
		var at := Vector3(p.x, h, p.y)
		if where != "high":
			return at
		if best == Vector3.INF or h > best.y:
			best = at
	return best
