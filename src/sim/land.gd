extends RefCounted
## What there is on an island that people know by name (ADR-013): its landmarks (places.gd), rivers, lakes, heights, bays, and the trees
## and rocks that stand out; and which of it one person knows, is fond of, or was there for. Pure, from the island's own seed and its
## real ground and growth: every named thing is there to be walked to. Safe on a worker thread. Words: data/land.json.

const Data := preload("res://src/sim/data.gd")
const Flora := preload("res://src/sim/flora.gd")
const HAUNT := 240.0  ## metres they walk for the pleasure of it
const TREES := {"round": "Oak", "autumn": "Maple", "blossom": "Cherry", "jungle": "Fig", "dead": "Dead Tree", "acacia": "Acacia", "pine": "Pine", "snowpine": "Fir", "palm": "Palm", "cactus": "Cactus"}


static func cfg() -> Dictionary:
	return Data.shared("res://data/land.json")


## [{id, kind, name, pos: Vector3}] of one island. ground = terrain.gd (only height(), water_at()); biome = its flora table.
static func make(seed: int, i: int, isl: Dictionary, ground: RefCounted, biome: Dictionary, places: Array, names: Array) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed, int(isl.get("seed", i)), "land"])
	var out: Array = []
	for p: Dictionary in places:
		out.append({"id": "p" + str(p.id), "kind": str(p.kind), "name": str(p.name), "pos": p.pos, "place": true})
	var middle := Vector2(isl.pos[0], isl.pos[1])
	var towns: Array = isl.get("towns", [])
	for k in isl.get("rivers", []).size():
		var pts: Array = isl.rivers[k].pts
		var best: Array = pts[pts.size() / 2]
		for q: Array in pts:  # the reach of it nearest to people
			if not towns.is_empty() and Vector2(q[0], q[1]).distance_to(Vector2(towns[0].pos[0], towns[0].pos[1])) < Vector2(best[0], best[1]).distance_to(Vector2(towns[0].pos[0], towns[0].pos[1])) - 0.1 \
					and Vector2(q[0], q[1]).distance_to(Vector2(towns[0].pos[0], towns[0].pos[1])) > float(towns[0].radius) + 8.0:
				best = q
		var bank := Vector2(best[0], best[1]) + Vector2(1, 0) * (float(best[3]) * 0.5 + 3.0)
		out.append(_thing(rng, names, "r%d_%d" % [i, k], "river", bank, ground))
	for k in isl.get("lakes", []).size():
		var l: Dictionary = isl.lakes[k]
		var bank := Vector2(l.pos[0], l.pos[1]) + Vector2.from_angle(rng.randf() * TAU) * (float(l.r) * 1.15 + 3.0)
		out.append(_thing(rng, names, "l%d_%d" % [i, k], "lake", bank, ground))
	# the height over it all
	var top := Vector2.INF
	var high := 24.0
	for ix in range(-9, 10):
		for iz in range(-9, 10):
			var p := middle + Vector2(ix, iz) / 9.0 * float(isl.radius) * 0.85
			var h: float = ground.height(p.x, p.y)
			if h > high:
				high = h
				top = p
	if top.is_finite():
		out.append(_thing(rng, names, "h%d" % i, "height", top, ground))
	# by each settlement: a tree and a rock that stand out, and the nearest bay
	for t in towns.size():
		var town: Dictionary = towns[t]
		var c := Vector2(town.pos[0], town.pos[1])
		var tree := {}
		var rock := {}
		for k in 7:
			var q := c + Vector2.from_angle(rng.randf() * TAU) * (float(town.radius) * 1.4 + 34.0 + 22.0 * (k % 3))
			var origin := Vector2(floorf(q.x / 64.0), floorf(q.y / 64.0)) * 64.0
			for p: Dictionary in Flora.scatter(ground, i, biome, origin, 64.0):
				if TREES.has(p.kind) and (tree.is_empty() or p.scale > tree.scale):
					tree = p
			if k < 3:
				for p: Dictionary in Flora.stones(ground, i, biome, origin, 64.0):
					if str(p.get("kind", "")) != "pebble" and (rock.is_empty() or p.scale > rock.scale):
						rock = p
		if not tree.is_empty() and float(tree.scale) > 0.9:
			var f := _thing(rng, names, "t%d_%d" % [i, t], "tree", Vector2(tree.x, tree.z) + (c - Vector2(tree.x, tree.z)).normalized() * 1.9, ground)
			f.name = str(f.name).replace("{tree}", str(TREES[tree.kind]))
			f.at = Vector3(tree.x, tree.y, tree.z)
			out.append(f)
		if not rock.is_empty() and float(rock.scale) > 0.8:
			var f := _thing(rng, names, "s%d_%d" % [i, t], "rock", Vector2(rock.x, rock.z) + (c - Vector2(rock.x, rock.z)).normalized() * (1.6 + float(rock.scale)), ground)
			f.at = Vector3(rock.x, rock.y, rock.z)
			out.append(f)
		var shore := Vector2.INF
		for k in 20:
			var way := Vector2.from_angle(TAU * k / 20.0)
			for step in range(4, 34):
				var p := c + way * step * 12.0
				if ground.height(p.x, p.y) < 1.3:
					var q := p - way * 9.0
					if ground.height(q.x, q.y) > 0.6 and (not shore.is_finite() or c.distance_to(q) < c.distance_to(shore)) and (not isl.has("dock") or q.distance_to(Vector2(isl.dock[0], isl.dock[1])) > 40.0) and q.distance_to(c) > float(town.radius) * 0.9:
						shore = q
					break
		if shore.is_finite():
			out.append(_thing(rng, names, "b%d_%d" % [i, t], "bay", shore, ground))
	return out


static func _thing(rng: RandomNumberGenerator, names: Array, id: String, kind: String, p: Vector2, ground: RefCounted) -> Dictionary:
	var pool: Array = cfg().names[kind]
	var who := "Marlow" if names.is_empty() else str(names[rng.randi() % names.size()])
	return {"id": id, "kind": kind, "name": str(pool[rng.randi() % pool.size()]).replace("{name}", who), "pos": Vector3(p.x, ground.height(p.x, p.y), p.y)}


## How far from their door somebody knows the land.
static func reach(role: String, traits: Dictionary) -> float:
	return float(cfg().reach.get(role, 620.0)) * (0.7 + 0.8 * float(traits.get("curiosity", 0.5)))


## What this person knows of it: near home nearly everything, further off less and less (always the same things).
static func known(all: Array, who: String, home: Vector2, role: String, traits: Dictionary) -> Array:
	var far := reach(role, traits)
	return all.filter(func(f: Dictionary) -> bool:
		var d := home.distance_to(Vector2(f.pos.x, f.pos.z))
		return d < 160.0 or d < far * (0.45 + 0.75 * posmod(hash([who, f.id]), 100) / 100.0))


## The spot they are fond of (or {}), near enough to go to, by what they do: {f, why (index)}.
static func haunt(some: Array, who: String, home: Vector2, role: String) -> Dictionary:
	var best := {}
	var most := 0.0
	var likes: Dictionary = cfg().likes.get(role, cfg().likes[""])
	for f: Dictionary in some:
		var d := home.distance_to(Vector2(f.pos.x, f.pos.z))
		if d > HAUNT or d < 14.0:
			continue
		var w := float(likes.get(f.kind, 1.0)) * (0.4 + posmod(hash([who, f.id, "fond"]), 100) / 100.0)
		if w > most:
			most = w
			best = f
	return best


## Why it is dear to them: always the same story.
static func why(who: String, f: Dictionary) -> String:
	var pool: Array = cfg().why.get(f.kind, cfg().why[""])
	return str(pool[posmod(hash([who, f.id, "why"]), pool.size())]).replace("{place}", str(f.name))


## The named thing nearest to a point within `far`, for directions: "by the Crooked Oak".
static func by(all: Array, at: Vector2, far: float) -> Dictionary:
	var best := {}
	var near := far
	for f: Dictionary in all:
		var d := at.distance_to(Vector2(f.pos.x, f.pos.z))
		if d < near:
			near = d
			best = f
	return best
