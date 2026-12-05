extends Node3D
## The world order you can see (ADR-005): the crews' and Marine units' ships near you, each where its day puts it
## (moored at a base / fortress / HQ pier or a town dock or a pirate cove, patrolling round its islands, or on a
## voyage along a wind-aware sea route), nearest first, at most data/order.json view.order_ships_max. Also Marine
## squads walking a town on their "land" days and guards at the bases you come near. Node "Generated/OrderShips".

const OrderShip := preload("res://src/view/order_ship.gd")
const SeaRoute := preload("res://src/sim/sea_route.gd")
const Sailing := preload("res://src/sim/sailing.gd")
const Order := preload("res://src/sim/order.gd")
const CHARACTER := preload("res://src/view/npcs/character.tscn")
const LOOP_OUT := 380.0  ## patrols and roaming crews circle this far off an island's coast
const COVE_OUT := 70.0  ## a pirate crew at anchor lies this far off its cove's shore

var _left := 0.0
var _squads: Dictionary = {}  ## {key: [characters]}
var placed := 0  ## how many ships are drawn (tests, F3)


func _gen() -> Node:
	return get_parent()


func _physics_process(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	_left = 0.5
	var gen := _gen()
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if gen == null or gen.order == null or player == null or gen.world.is_empty():
		return
	refresh(player.global_position)


## Which ships should be drawn round `at` now, and where each one is.
func refresh(at: Vector3) -> void:
	var gen := _gen()
	var view: Dictionary = Order.cfg().view
	var now: float = get_node("/root/World").clock.minutes
	var here := Vector2(at.x, at.z)
	var wanted: Array = []
	for e: Dictionary in gen.order.Nearby(at.x, at.z, float(view.sight), now):
		var plan := course(e, now)
		if plan.is_empty():
			continue
		var pos: Vector2 = place(plan, now).pos
		var d := pos.distance_to(here)
		if d < float(view.sight):
			wanted.append([d, e, plan])
	wanted.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	wanted = wanted.slice(0, int(view.order_ships_max))
	var keep := {}
	for w: Array in wanted:
		keep[_key(w[1])] = w
	var drawn := {}
	for n: Node in get_tree().get_nodes_in_group("order_ship"):
		if not is_instance_valid(n) or n.is_queued_for_deletion():
			continue
		if not keep.has(n.key) and not n.busy():
			n.queue_free()
		else:
			drawn[n.key] = n
			if keep.has(n.key):
				n.entry = keep[n.key][1]
				n.plan = keep[n.key][2]
	for key: String in keep:
		if not drawn.has(key):
			var s := OrderShip.new()
			s.key = key
			s.entry = keep[key][1]
			s.plan = keep[key][2]
			s.name = "OrderShip_" + key
			add_child(s)
	placed = get_tree().get_nodes_in_group("order_ship").size()
	_squads_near(at, now)


static func _key(e: Dictionary) -> String:
	return ("p" if e.kind == "pirate" else "m") + str(e.id)


## Where an island's ships come and go: a pier of the site of that kind, else the town dock's end, else offshore.
func anchor(island: int, kind: String, id: int) -> Vector2:
	var gen := _gen()
	var isl: Dictionary = gen.world.islands[island]
	var c := Vector2(isl.pos[0], isl.pos[1])
	var slot := float(posmod(id, 5)) - 2.0
	for s: Dictionary in isl.get("sites", []):
		if s.kind == kind:
			var dir := Vector2(s.dir[0], s.dir[1])
			return Vector2(s.pier[0], s.pier[1]) + dir.orthogonal() * slot * 26.0 + dir * 40.0
	if kind == "cove":  # pirates at anchor: off a stretch of coast away from the town, by the crew's own hash
		var a := float(posmod(hash([id, "cove"]), 360)) * 0.01745
		var town := Vector2(isl.towns[0].pos[0], isl.towns[0].pos[1]) if not isl.get("towns", []).is_empty() else c
		var dir := (town - c).normalized().rotated(PI * 0.5 + a * 0.5) if town != c else Vector2.from_angle(a)
		var coast := _coast(c, dir, float(isl.radius))
		return coast + dir * COVE_OUT
	if isl.has("dock"):
		var dock := Vector2(isl.dock[0], isl.dock[1])
		var out := (dock - c).normalized()
		return dock + out * 60.0 + out.orthogonal() * slot * 24.0
	return c + Vector2(1, 0) * (float(isl.radius) + LOOP_OUT)


func _coast(c: Vector2, dir: Vector2, r: float) -> Vector2:
	var gen := _gen()
	if gen.router == null:
		return c + dir * r
	var p := c + dir * r * 1.3
	for k in 40:  # walk in from beyond the island until there is land, then step back out
		var q := c + dir * r * (1.3 - k * 0.03)
		if not gen.router.is_sea(q):
			return p
		p = q
	return c + dir * r


## Where its day takes this crew or unit: {kind: "route"|"loop"|"moor", ...}.
func course(e: Dictionary, now: float) -> Dictionary:
	var gen := _gen()
	var n: int = gen.world.islands.size()
	var island := int(e.island)
	if island < 0 or island >= n:
		return {}
	if int(e.to) >= 0 and int(e.to) < n:
		var a_kind := "cove" if e.kind == "pirate" else _port_kind(e, island)
		var b_kind := "cove" if e.kind == "pirate" else _port_kind(e, int(e.to))
		return _route(anchor(island, a_kind, e.id), anchor(int(e.to), b_kind, e.id), float(e.depart), float(e.arrive))
	if e.kind == "pirate":
		if e.at_sea:
			return _loop(island, e.id, now)
		return {"kind": "moor", "pos": anchor(island, "cove", e.id), "dir": Vector2.from_angle(float(posmod(e.id, 360)))}
	match String(e.mode):
		"patrol", "hunt", "war":
			return _loop(island, e.id, now)
		"land":
			return {"kind": "moor", "pos": anchor(island, "dock", e.id), "dir": _out(island)}
		_:
			return {"kind": "moor", "pos": anchor(island, _port_kind(e, island), e.id), "dir": _out(island)}


func _port_kind(e: Dictionary, island: int) -> String:
	if e.kind != "marine":
		return "cove"
	var gen := _gen()
	for k: String in ["hq", "fortress", "base"]:
		for s: Dictionary in gen.world.islands[island].get("sites", []):
			if s.kind == k:
				return k
	return "dock"


func _out(island: int) -> Vector2:
	var isl: Dictionary = _gen().world.islands[island]
	if isl.has("dock"):
		return (Vector2(isl.dock[0], isl.dock[1]) - Vector2(isl.pos[0], isl.pos[1])).normalized()
	return Vector2.UP


func _route(a: Vector2, b: Vector2, depart: float, arrive: float) -> Dictionary:
	var gen := _gen()
	var wind := Sailing.wind_at(get_node("/root/World").world_seed, depart)
	var pts: PackedVector2Array = gen.router.plan(a, b, wind) if gen.router else PackedVector2Array([a, b])
	var tm: Array = gen.router.timing(pts, wind) if gen.router else [PackedFloat32Array([0.0, a.distance_to(b)]), a.distance_to(b)]
	return {"kind": "route", "pts": pts, "acc": tm[0], "depart": depart, "arrive": maxf(arrive, depart + 1.0)}


## A patrol / a roaming crew circling an island, one lap in about two game hours per km of coast.
func _loop(island: int, id: int, now: float) -> Dictionary:
	var isl: Dictionary = _gen().world.islands[island]
	var r := float(isl.radius) + LOOP_OUT + float(posmod(id, 4)) * 60.0
	return {"kind": "loop", "c": Vector2(isl.pos[0], isl.pos[1]), "r": r, "phase": float(posmod(hash([id, "loop"]), 1000)) / 1000.0 * TAU,
		"dir": 1.0 if posmod(id, 2) == 0 else -1.0, "speed": 4.0}


## {pos, dir} on a course at this minute.
static func place(plan: Dictionary, now: float) -> Dictionary:
	match String(plan.kind):
		"route":
			var t := clampf((now - float(plan.depart)) / (float(plan.arrive) - float(plan.depart)), 0.0, 1.0)
			return SeaRoute.along(plan.pts, plan.acc, t)
		"loop":
			var ang: float = plan.phase + now * float(plan.speed) / float(plan.r) * float(plan.dir)
			var pos: Vector2 = plan.c + Vector2.from_angle(ang) * float(plan.r)
			return {"pos": pos, "dir": Vector2.from_angle(ang + PI / 2.0 * float(plan.dir))}
		_:
			return {"pos": plan.pos, "dir": plan.dir}


# ---------------------------------------------------------------- Marines ashore

## A squad of Marine soldiers walks the town of an island whose unit is ashore today ("land" days), and two guards
## stand at every base, fortress or HQ you come near. Bodies only near you; gone when you leave.
func _squads_near(at: Vector3, now: float) -> void:
	var gen := _gen()
	var view: Dictionary = Order.cfg().view
	var want := {}
	var here := Vector2(at.x, at.z)
	for e: Dictionary in gen.order.Nearby(at.x, at.z, float(view.squad_range) + 400.0, now):
		if e.kind == "marine" and e.mode == "land" and int(e.to) < 0:
			var isl: Dictionary = gen.world.islands[int(e.island)]
			if isl.get("towns", []).is_empty():
				continue
			var t: Dictionary = isl.towns[0]
			var spot := Vector2(t.pos[0], t.pos[1])
			if spot.distance_to(here) < float(view.squad_range):
				want["squad_%d" % e.id] = [spot, float(t.height), int(view.squad_size), e.officer.get("name", "")]
	for isl: Dictionary in gen.world.islands:
		for s: Dictionary in isl.get("sites", []):
			var spot := Vector2(s.pos[0], s.pos[1]) + Vector2(s.dir[0], s.dir[1]) * float(s.radius) * 0.8
			if s.kind != "shipyard" and spot.distance_to(here) < float(view.squad_range):
				want["guard_%s_%d" % [s.type, int(s.island)]] = [spot, float(s.y), 2, ""]
	for key: String in _squads.keys():
		if not want.has(key):
			for n: Variant in _squads[key]:
				if is_instance_valid(n) and not n.knocked_out:
					n.queue_free()
			_squads.erase(key)
	for key: String in want:
		if _squads.has(key):
			continue
		var w: Array = want[key]
		var bodies: Array = []
		for k in int(w[2]):
			var npc := CHARACTER.instantiate()
			npc.name = "Marine_%s_%d" % [key, k]
			npc.stats = soldier(key, k, w[0], float(w[1]), key.begins_with("squad"))
			gen.add_child(npc)
			npc.global_position = Vector3(w[0].x + (k - 1.5) * 1.2, float(w[1]) + 0.4, w[0].y + 2.0)
			npc.faction = "navy"
			bodies.append(npc)
		_squads[key] = bodies


## A Marine soldier's stats: the start brute's fighting, a white-and-blue uniform, on patrol (strolls) or on guard.
func soldier(key: String, k: int, at: Vector2, y: float, walking: bool) -> Dictionary:
	var gen := _gen()
	var cfg: Dictionary = gen._config
	var stats: Dictionary = cfg.person.duplicate(true)
	for f: String in cfg.start.brute:
		if not f in ["node", "id", "traits", "coins", "barks", "dialogue", "actions", "reactions", "talkable"]:  # (its fighting, not its brute brain: soldiers only fight trouble)
			stats[f] = cfg.start.brute[f]
	stats.erase("dialogue")
	var names: Array = cfg.first_names
	var last: Array = cfg.last_names
	var h := absi(hash([key, k]))
	stats.merge({"id": "marine_%s_%d" % [key, k], "name": "%s %s" % [names[h % names.size()], last[(h / 7) % last.size()]], "hidden_name": true,
		"island": "", "role": "soldier", "faction": "navy", "faction_label": "Marine soldier", "stroll": walking, "power": 1.0,
		"traits": {"bravery": 0.7, "aggression": 0.4, "kindness": 0.5, "curiosity": 0.3, "honesty": 0.7, "loyalty": 0.8, "pride": 0.6, "greed": 0.2},
		"coins": 120, "home": [at.x + (k - 1.5) * 1.2, at.y + 2.0], "home_y": y, "color": "#e8e8f0", "cloth": "#dfe6f5",
		"barks": {"stranger": ["Move along, citizen.", "The Marines keep the peace here."], "trouble": ["Halt! In the name of the Marines!"], "friend": ["Fair winds."]}}, true)
	return stats
