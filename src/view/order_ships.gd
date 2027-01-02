extends Node3D
## The world order you can see (ADR-005): the crews' and Marine units' ships near you, each where its day puts it
## (moored at a base / fortress / HQ pier or a town dock or a pirate cove, patrolling round its islands, or on a
## voyage along a wind-aware sea route), nearest first, at most data/order.json view.order_ships_max, and only
## view.per_island of those hanging round one island, view.apart metres from each other (a crowd read as nonsense). Also Marine
## squads walking a town on their "land" days and guards at the bases you come near. Node "Generated/OrderShips".

const Spans := preload("res://src/sim/spans.gd")
const OrderShip := preload("res://src/view/order_ship.gd")
const SeaRoute := preload("res://src/sim/sea_route.gd")
const Sailing := preload("res://src/sim/sailing.gd")
const Order := preload("res://src/sim/order.gd")
const Combat := preload("res://src/sim/combat.gd")
const Traits := preload("res://src/sim/traits.gd")
const CHARACTER := preload("res://src/view/npcs/character.tscn")
const LOOP_OUT := 380.0  ## patrols and roaming crews circle this far off an island's coast
const MARCH_RADIUS := 14.0
const Raids := preload("res://src/view/raids.gd")
var shore := preload("res://src/view/shore_life.gd").new()  ## porters, the Marines' beat, sentries
var raids := Raids.new()  ## pirates ashore
var meetings: Node = preload("res://src/view/meetings.gd").new()  ## whom you meet on the open sea
const COVE_OUT := 70.0  ## a pirate crew at anchor lies this far off its cove's shore

var _left := 0.0
var _squads: Dictionary = {}  ## {key: [characters]}
var placed := 0  ## how many ships are drawn (tests, F3)
var _march_left := 0.0
var _coming: Array[Node3D] = []  ## ships made but not on the sea yet: one a step (all in one step was a hitch)
var _squads_due := false
var _legs: Dictionary = {}  ## {squad key: [town centre, which corner the leader walks to]}


func _gen() -> Node:
	return get_parent()


func _ready() -> void:
	raids.name = "Raids"
	add_child(raids)
	shore.name = "Shore"
	add_child(shore)
	meetings.name = "Meetings"
	add_child(meetings)


func _physics_process(delta: float) -> void:
	_march_left -= delta
	if _march_left <= 0.0:
		_march_left = 0.2
		var t2 := Spans.start()
		march()
		Spans.add("march", t2)
	_left -= delta / maxf(Engine.time_scale, 1.0)
	if not _coming.is_empty():
		add_child(_coming.pop_front())
		return
	if _left > 0.0 and not _squads_due:
		return
	var gen := _gen()
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if _squads_due:  # (the step after the last ship)
		_squads_due = false
		if gen != null and gen.order != null and player != null and not gen.world.is_empty():
			var t := Spans.start()
			_squads_near(player.global_position, get_node("/root/World").clock.minutes)
			Spans.add("squads", t)
		return
	if gen == null or gen.order == null or player == null or gen.world.is_empty():
		_left = 1.0
		return
	var view: Dictionary = Order.cfg().view
	if not gen.order.DrawableReady(player.global_position.x, player.global_position.z, float(view.sight), get_node("/root/World").clock.minutes, int(view.order_ships_max) * 6, player.pirate_crew):
		return  # (the list is being made, a part a step)
	_left = 1.0
	refresh(player.global_position, true)


func _exit_tree() -> void:
	for s in _coming:
		s.free()
	_coming.clear()


const NO_POP := 450.0  ## metres: nearer than this no ship is put on the sea
var _looked_from := Vector3(INF, INF, INF)
const NEW_SHIP_DAYS := 1.0  ## (a fleet that lost one ship is seen again next day; a unit without any serves ashore)
var _lost := {}  ## key -> game minute they have a ship again


## This crew or unit has lost its ship (taken, sunk). taken = her shot is still in her.
func lose(key: String, taken := false) -> void:
	if key.begins_with("m") and _gen() and _gen().get("order"):
		_gen().order.UnitShipLost(int(key.substr(1)), not taken)  # (a yard has to build them another: ADR-009)
	_lost[key] = float(get_node("/root/World").clock.minutes) + NEW_SHIP_DAYS * 1440.0


## Which ships should be drawn round `at` now, and where each one is. sliced = the new ones come one a step, then the squads.
func refresh(at: Vector3, sliced := false) -> void:
	while not _coming.is_empty():
		add_child(_coming.pop_front())
	var gen := _gen()
	var view: Dictionary = Order.cfg().view
	var now: float = get_node("/root/World").clock.minutes
	var here := Vector2(at.x, at.z)
	var wanted: Array = []
	var me := get_tree().get_first_node_in_group("player")
	var t0 := Spans.start()
	var some: Array = gen.order.Drawable(at.x, at.z, float(view.sight), now, int(view.order_ships_max) * 6, me.pirate_crew if me else -1)
	Spans.add("drawable", t0)
	for e: Dictionary in some:
		if float(_lost.get(_key(e), -INF)) > now or meetings.on.has(_key(e)):
			continue
		var t1 := Spans.start()
		var plan := course(e, now)
		Spans.add("course", t1)
		if plan.is_empty():
			continue
		var pos: Vector2 = place(plan, now).pos
		var d := pos.distance_to(here)
		if d < float(view.sight):
			wanted.append([d, e, plan, pos])
	for key: String in meetings.on:
		var met: Dictionary = meetings.on[key]
		var pos: Vector2 = place(met.plan, now).pos
		if pos.distance_to(here) < float(view.sight) * 1.05:
			wanted.append([pos.distance_to(here) - 500.0, met.e, met.plan, pos])
	var shown := {}
	for n: Node in get_tree().get_nodes_in_group("order_ship"):
		shown[n.key] = true
	for w: Array in wanted:  # a ship you already see keeps its place: no swapping as they sail round
		if shown.has(_key(w[1])):
			w[0] -= 500.0
	wanted.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	wanted = thin(wanted, view)
	var mine := _my_unit(now)  # your own unit sailing with you is always there
	if not mine.is_empty():
		wanted = wanted.filter(func(w: Array) -> bool: return _key(w[1]) != _key(mine[1]))
		wanted.append(mine)
	var keep := {}
	for w: Array in wanted:
		keep[_key(w[1])] = w
	var drawn := {}
	for n: Node in get_tree().get_nodes_in_group("order_ship"):
		if not is_instance_valid(n) or n.is_queued_for_deletion():
			continue
		if not keep.has(n.key) and not n.busy() and not _watched(n.global_position):  # (never gone before your eyes)
			n.queue_free()
		else:
			drawn[n.key] = n
			if keep.has(n.key):
				n.entry = keep[n.key][1]
				n.plan = keep[n.key][2]
	var came := at.distance_to(_looked_from) > 250.0  # you have just come here: whoever lies here lies here
	_looked_from = at
	for key: String in keep:
		if not drawn.has(key):
			if not came and keep[key][0] > -400.0 and (here.distance_to(keep[key][3]) < NO_POP or _watched(Vector3(keep[key][3].x, 4.0, keep[key][3].y))) and keep[key][1].get("player", false) == false:
				continue  # (nobody appears out of nothing before your eyes: when one berth was free, the next ship stood in it at once)
			var s := OrderShip.new()
			s.key = key
			s.entry = keep[key][1]
			s.plan = keep[key][2]
			s.name = "OrderShip_" + key
			if sliced:
				_coming.append(s)
			else:
				add_child(s)
	placed = get_tree().get_nodes_in_group("order_ship").size() + _coming.size()
	_squads_due = sliced
	if not sliced:
		_squads_near(at, now)


const Sight := preload("res://src/view/sight.gd")
const HAZY := 1450.0  ## metres: beyond this a ship may come and go, she is a speck in the haze


## Are you looking at that spot, near enough to see a ship appear or vanish there?
func _watched(at: Vector3) -> bool:
	return Sight.watched(self, at, 9.0, HAZY)


## `wanted` = [distance, unit, course, pos], best first: the ones to draw.
func thin(wanted: Array, view: Dictionary) -> Array:
	var out: Array = []
	var at_island := {}
	for w: Array in wanted:
		var island := int(w[1].island)
		var hanging: bool = w[2].kind != "route"  # (a ship on a voyage is only passing)
		if hanging and at_island.get(island, 0) >= int(view.per_island):
			continue
		if out.any(func(o: Array) -> bool: return o[3].distance_to(w[3]) < float(view.apart)):
			continue
		if hanging:
			at_island[island] = at_island.get(island, 0) + 1
		out.append(w)
		if out.size() >= int(view.order_ships_max):
			break
	return out


## [0, unit, course, where] for your unit when it sails with you: off your boat's quarter, or at the nearest dock.
func _my_unit(now: float) -> Array:
	var gen := _gen()
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null or p.marine_order != "escort" or gen.order.PlayerUnit < 0:
		return []
	var e: Dictionary = gen.order.UnitInfo(gen.order.PlayerUnit)
	if e.is_empty():
		return []
	var island: int = gen.island_index(gen.island_near(p.global_position))
	if p._boat:
		var b: Node3D = p._boat
		var at := _beside(b)
		if at == Vector3.INF:  # (no water for her about you: she waits at the dock)
			if island < 0:
				return []
			var there := anchor(island, "dock", int(e.id))
			return [0.0, e, {"kind": "moor", "pos": there, "dir": _out(island)}, there]
		return [0.0, e, {"kind": "moor", "pos": Vector2(at.x, at.z), "dir": Vector2(-b.global_basis.z.x, -b.global_basis.z.z)}, Vector2(at.x, at.z)]
	if island < 0:
		return []
	var berth := anchor(island, "dock", int(e.id))
	return [0.0, e, {"kind": "moor", "pos": berth, "dir": _out(island)}, berth]


const BESIDE := [Vector2(35, 30), Vector2(-35, 30), Vector2(45, 0), Vector2(-45, 0), Vector2(0, 60), Vector2(0, -70)]
var _berth_by := 0  ## which of them she keeps, as long as there is water

## Open water off your boat for a ship of theirs (INF = none).
func _beside(b: Node3D) -> Vector3:
	var gen := _gen()
	for k in BESIDE.size():
		var o: Vector2 = BESIDE[(_berth_by + k) % BESIDE.size()]
		var at: Vector3 = b.global_position + b.global_basis.x * o.x + b.global_basis.z * o.y
		if gen.router == null or gen.terrain == null or gen.router.is_sea(Vector2(at.x, at.z)) and gen.terrain.terrain.height(at.x, at.z) < -3.0:
			_berth_by = (_berth_by + k) % BESIDE.size()
			return at
	return Vector3.INF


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


## Where its day takes this crew or unit: {kind: "route"|"loop"|"moor", ...}; {} = nowhere, or not known yet.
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
	var wind: Variant = get_node("/root/World").weather_for(depart)
	var way: Array = gen.router.plan_soon(a, b, wind) if gen.router else [PackedVector2Array([a, b]), PackedFloat32Array([0.0, a.distance_to(b)])]
	if way.is_empty():
		return {}  # (still being worked out on a worker thread: the ship is drawn at a later check)
	return {"kind": "route", "pts": way[0], "acc": way[1], "depart": depart, "arrive": maxf(arrive, depart + 1.0)}


## A patrol / a roaming crew circling an island, one lap in about two game hours per km of coast.
func _loop(island: int, id: int, now: float) -> Dictionary:
	var isl: Dictionary = _gen().world.islands[island]
	var r := float(isl.radius) + LOOP_OUT + float(posmod(id, 4)) * 60.0
	return {"kind": "loop", "c": Vector2(isl.pos[0], isl.pos[1]), "r": r, "phase": float(posmod(hash([id, "loop"]), 1000)) / 1000.0 * TAU,
		"dir": 1.0 if island % 2 == 0 else -1.0, "speed": 4.0}  # (all the same way round: they never meet head on)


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

## A lieutenant and his soldiers walk the town of an island on their "land" days, and two guards stand at every base,
## fortress or HQ you come near, with the officers who are there today in the yard, each with his soldiers behind him
## (ADR-005: a captain half his days, a vice-admiral nearly all of them, the admirals and the commander always at the
## HQ). Bodies only near you; gone when you leave.
func _squads_near(at: Vector3, now: float) -> void:
	var gen := _gen()
	var view: Dictionary = Order.cfg().view
	var want := {}
	var stands: Array = []  # (each squad its own corner: they all stood in the town's fountain, 2026-12-30)
	var here := Vector2(at.x, at.z)
	for e: Dictionary in gen.order.LandUnits(at.x, at.z, float(view.squad_range) + 400.0, now):
		var isl: Dictionary = gen.world.islands[int(e.island)]
		if isl.get("towns", []).is_empty():
			continue
		var t: Dictionary = isl.towns[0]
		var spot := Vector2(t.pos[0], t.pos[1])
		if spot.distance_to(here) < float(view.squad_range):
			var corners: Array = t.get("spots", [])
			for k in corners.size():
				var c: Array = corners[posmod(hash([int(e.id), "corner"]) + k, corners.size())]
				var corner := Vector2(c[0], c[1])
				if corner.distance_to(Vector2(t.pos[0], t.pos[1])) > 13.0 and not stands.any(func(o: Vector2) -> bool: return o.distance_to(corner) < 15.0):
					spot = corner
					break
			stands.append(spot)
			want["squad_%d" % e.id] = [spot, gen.terrain.terrain.height(spot.x, spot.y) if gen.terrain else float(t.height), team_size(e) + (0 if e.player else 1), e]
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p and p.marine_order == "escort" and gen.order.PlayerUnit >= 0 and p._boat == null and not p.swimming and (_squads.has("mine") or _mine_may_land(p)):  # your soldiers come ashore with you
		want["mine"] = [here + Vector2(0, 2.0), p.global_position.y, mini(int(view.squad_size), int(gen.order.UnitInfo(gen.order.PlayerUnit).get("crew", 0))), {}]
	for isl: Dictionary in gen.world.islands:
		for s: Dictionary in isl.get("sites", []):
			var spot := Vector2(s.pos[0], s.pos[1]) + Vector2(s.dir[0], s.dir[1]) * float(s.radius) * 0.8
			if s.kind != "shipyard" and spot.distance_to(here) < float(view.squad_range):
				want["guard_%s_%d" % [s.type, int(s.island)]] = [spot, float(s.y), 2, {}]
				var out := Vector2(s.dir[0], s.dir[1])
				var row := 0
				var there: Array = gen.order.Ashore(int(s.island), now).filter(func(e: Dictionary) -> bool: return e.mode == s.kind)
				var asked := 0
				for e: Dictionary in there:
					asked += team_size(e)
				var scale := minf(1.0, float(view.yard_max) / maxf(asked, 1.0))  # one yard, only so many bodies
				for e: Dictionary in there:
					var side := (float((row + 1) / 2) * (1.0 if row % 2 == 1 else -1.0)) * 8.0  # (apart: long names must not run together)
					var yard := Vector2(s.pos[0], s.pos[1]) + out * (float(s.radius) * 0.5 - float(row % 2) * 4.0) + out.orthogonal() * side
					want["officer_%d" % e.id] = [yard, float(s.y), 1 + team_size(e, scale), e, out]
					row += 1
	for key: String in _squads.keys():
		if not want.has(key) and not _leaderless(key, here):
			if key == "mine":
				_stand_by()
			var still: Array = []  # (whoever you can see stays until you can't)
			for n: Variant in _squads[key]:
				if is_instance_valid(n) and not n.knocked_out:
					if Transit.shown() and n.global_position.distance_to(at) < 95.0 and not gen._out_of_sight(Vector2(n.global_position.x, n.global_position.z), get_viewport().get_camera_3d()):
						still.append(n)
					else:
						n.queue_free()
			if not still.is_empty():
				_squads[key] = still
				continue
			_squads.erase(key)
			_legs.erase(key)
	for key: String in want:
		if _squads.has(key):
			continue
		var w: Array = want[key]
		if key != "mine" and Transit.shown() and not Sight.just_arrived(at) and not gen._out_of_sight(w[0], get_viewport().get_camera_3d()):
			continue  # (you would see them come out of nothing: once you look elsewhere)
		var bodies: Array = []
		var book := "sq_" + key  # (who of them is dead: nobody comes back, another man takes the place)
		var gone: Array = gen.lost_hands.get(book, [])
		var no := -1
		for k in int(w[2]):
			no += 1
			while no in gone and (k > 0 or w[3].is_empty() or w[3].player):
				no += 1
			if gen.has_node("Marine_%s_%d" % [key, no]):
				continue  # still lying where you left them
			var npc := CHARACTER.instantiate()
			npc.name = "Marine_%s_%d" % [key, no]
			npc.defer_model = true  # (their bodies one after the other: character.gd)
			npc.stats = soldier(key, no, w[0], float(w[1]), false)
			var unit: Dictionary = w[3]
			var officer: bool = k == 0 and not unit.is_empty() and not unit.player
			var stand: Vector2 = w[0] + Vector2((k - 1.5) * 1.2, 2.0)
			if w.size() > 4:  # in the yard: the officer in front, his soldiers four abreast behind him
				stand = w[0]
				if k > 0:
					stand += -w[4] * 1.8 * float((k - 1) / 4 + 1) + w[4].orthogonal() * (float((k - 1) % 4) - 1.5) * 1.2
				npc.stats.home = [stand.x, stand.y]
			if officer:  # an officer: known by rank and name, in the dark blue coat
				npc.stats.merge({"name": "%s %s" % [unit.label, unit.officer.name], "hidden_name": false, "faction_label": "Marine " + str(unit.label).to_lower(), "cloth": "#39508f", "color": "#f2c14e"}, true)
			elif not unit.is_empty():
				npc.stats.barks = {}  # ranks stand silent: a dozen speech bubbles bury the officer's name
			if key.begins_with("squad"):
				npc.stats.move_speed = march_speed(npc.stats.move_speed, k)
			npc.position = Vector3(stand.x, float(w[1]) + 0.4, stand.y)  # (before add_child: where they stand then is home)
			marine_talk(npc.stats, npc.position, str(unit.label) if officer else "")
			gen.add_child(npc)
			gen.lend(npc, "navy", 120.0)
			npc.faction = "navy"
			npc.following = key == "mine"
			if not officer and not unit.is_empty():
				npc.set_meta("soldier_of", int(unit.id))
			elif key == "mine":
				npc.set_meta("soldier_of", int(gen.order.PlayerUnit))
			if not officer:
				npc.set_meta("hand_of", [book, no])
			if officer:  # as strong as when you meet them on their own deck (order_ship.arm_fighter)
				npc.set_meta("unit", int(unit.id))
				npc.power = Order.leader_power(int(unit.crew), float(unit.power))
				npc._update_label()
			if unit.is_empty():
				gen.Arms.issue(gen, npc, "u%d" % int(gen.order.PlayerUnit) if key == "mine" else "p_" + key, "soldier", 6 if key != "mine" else int(w[2]))
			else:
				gen.Arms.issue(gen, npc, "u%d" % int(unit.id), "captain" if officer else "soldier", int(unit.crew))
			bodies.append(npc)
		_squads[key] = bodies
		if key == "mine" and not bodies.is_empty():
			_land_mine(p, bodies)
		if key.begins_with("squad"):
			_legs[key] = [w[0], 0]


const Transit := preload("res://src/view/transit.gd")


## Your soldiers can come ashore: their ship lies off here, so they are rowed in from her (or nobody sees where they come from).
func _mine_may_land(p: Node3D) -> bool:
	if not Transit.shown():
		return true
	var here := Vector2(p.global_position.x, p.global_position.z)
	var shore_: Array = raids.shore_off(here)
	return not shore_.is_empty() and raids._comes_from(shore_[0], shore_[1], -1) != Vector2.INF or raids._round_a_corner(here) != Vector2.INF


func _my_ship() -> Node3D:
	return get_node_or_null("OrderShip_m%d" % int(_gen().order.PlayerUnit)) as Node3D


## In the launch of their own ship, over the beach and up to you.
func _land_mine(p: Node3D, bodies: Array) -> void:
	if not Transit.shown():
		return
	var boat: Node3D = raids.row_ashore(Vector2(p.global_position.x, p.global_position.z), bodies)
	if boat == null:  # (no beach near: they come up from where you can't see them)
		var from: Vector2 = raids._round_a_corner(Vector2(p.global_position.x, p.global_position.z))
		for k in bodies.size():
			if from != Vector2.INF:
				var at := from + Vector2((k % 4 - 1.5) * 1.1, (k / 4) * 1.1)
				bodies[k].global_position = Vector3(at.x, _gen().terrain.terrain.height(at.x, at.y) + 0.4, at.y)
				bodies[k].reset_physics_interpolation()
	var ship := _my_ship()
	if boat and ship:
		var side: Vector3 = ship.global_basis.x * (ship.hit_radius() * 0.35 + 2.0)
		boat.global_position = Vector3(ship.global_position.x + side.x, -0.35, ship.global_position.z + side.z)
		boat.set_meta("sea", Vector2(boat.global_position.x, boat.global_position.z))
	_my_launch = boat


var _my_launch: Node3D


## You have gone aboard: they go back to their boat and are rowed off.
func _stand_by() -> void:
	for n: Variant in _squads.get("mine", []):
		if is_instance_valid(n) and not n.knocked_out:
			n.following = false
			if is_instance_valid(_my_launch) and not n.has_meta("transit"):
				var beach: Vector2 = _my_launch.get_meta("beach")
				n._home = Vector3(beach.x, n._home.y, beach.y)
	if is_instance_valid(_my_launch) and not Sight.watched(self, _my_launch.global_position, 1.5, 420.0):
		_my_launch.queue_free()
		_my_launch = null


## How many soldiers are drawn behind an officer: more for a higher post, fewer as the unit loses men. The unit's
## real count (20 / 40 / 200 / 1500) stays in the order: drawing them all would stop the game.
static func team_size(unit: Dictionary, scale: float = 1.0) -> int:
	var full := float(Order.cfg().marines.posts[unit.post].crew)
	if full <= 0.0:  # the commander leads admirals, not soldiers
		return 0
	return maxi(1, roundi(float(Order.cfg().view.teams[unit.post]) * scale * float(unit.crew) / full))


## You killed their officer: his soldiers stay while you are there (the order no longer lists him).
func _leaderless(key: String, here: Vector2) -> bool:
	var first: Variant = _squads[key][0] if not _squads[key].is_empty() else null
	return is_instance_valid(first) and first.dead and first.has_meta("unit") \
		and Vector2(first.global_position.x, first.global_position.z).distance_to(here) < float(Order.cfg().view.squad_range)


## Town squads march: the leader walks the corners of a square round the town's middle, the others walk in the
## leader's footsteps, two abreast (everyone just walks to their "home", which this keeps moving).
func march() -> void:
	for key: String in _squads:
		if not _legs.has(key):
			continue
		var bodies: Array = _squads[key].filter(func(n: Variant) -> bool: return is_instance_valid(n) and not n.out_of_it())
		if bodies.is_empty():
			continue
		var leg: Array = _legs[key]  # [town middle, corner, the leader's trail (newest first), calls spent not moving]
		if leg.size() == 2:
			leg.append_array([[], 0, 0])
		var lead: Node3D = bodies[0]
		var trail: Array = leg[2]
		if trail.is_empty() or lead.global_position.distance_to(trail[0]) > 0.4:
			trail.push_front(lead.global_position)
			trail.resize(mini(trail.size(), 24))
			leg[3] = 0
		else:
			leg[3] += 1
		var beat: Array = shore.beat(leg[0]) if shore else []  # real places of the town (shore_life.gd); a square where it has none
		var corner: Vector2 = beat[int(leg[1]) % beat.size()] if not beat.is_empty() else leg[0] + Vector2.from_angle(PI / 4.0 + int(leg[1]) * PI / 2.0) * MARCH_RADIUS
		var told: Array = shore.report(leg[0]) if shore and not beat.is_empty() else []
		if not told.is_empty():
			corner = Vector2(told[0].x, told[0].z)
		var there := Vector2(lead.global_position.x, lead.global_position.z).distance_to(corner) < (3.5 if not told.is_empty() else 2.0)
		if there or leg[3] > 15:  # there, or something is in the way
			if not told.is_empty():
				if there:
					shore.looked(told[0], lead)
				else:
					told[0].looked = true
			else:
				leg[1] = (int(leg[1]) + 1) % (beat.size() if not beat.is_empty() else 4)
			leg[3] = 0
		# Somebody held up in a crowd: the leader stands and waits for him, a few seconds at most.
		var behind := 0.0
		for k in range(1, bodies.size()):
			behind = maxf(behind, lead.global_position.distance_to(bodies[k].global_position))
		leg[4] = leg[4] + 1 if behind > 4.5 and leg[4] < 20 else (0 if behind < 3.5 else leg[4])
		if leg[4] > 0 and leg[4] < 20:
			corner = Vector2(lead.global_position.x, lead.global_position.z)
			leg[3] = 0
		lead._home = Vector3(corner.x, lead._home.y, corner.y)
		for b: Node in bodies:
			b.set_meta("marching", true)  # (on duty: no sitting down for a chat half way round)
		for k in range(1, bodies.size()):
			var slot := _back_along(trail, 1.6 * float((k + 1) / 2))
			var side := Vector3(lead.global_position.x - slot.x, 0, lead.global_position.z - slot.z).normalized().cross(Vector3.UP)
			slot += side * (0.5 if k % 2 == 1 else -0.5)
			bodies[k]._home = Vector3(slot.x, bodies[k]._home.y, slot.z)


## The point `distance` metres back along a trail (newest first).
static func _back_along(trail: Array, distance: float) -> Vector3:
	for i in range(1, trail.size()):
		var step: float = trail[i - 1].distance_to(trail[i])
		if step >= distance:
			return trail[i - 1].lerp(trail[i], distance / step)
		distance -= step
	return trail.back()


## The leader walks slower than the others, so they can keep their places.
static func march_speed(speed: float, k: int) -> float:
	return speed * (0.75 if k == 0 else 1.4)


## A Marine is somebody the World Government pays: they talk like anybody else (law 6). rank = an officer's. Only for
## real Marines: pirates borrow the soldier's build below and keep their shouts.
func marine_talk(stats: Dictionary, at: Vector3, rank := "") -> void:
	var gen := _gen()
	var words: Dictionary = Order.cfg().marines.talk
	var where: String = gen.island_on(at)
	var traits: Dictionary = Traits.complete(stats.traits, str(stats.name), "soldier")
	stats.dialogue = gen._config.person.dialogue
	stats.set_lines = true  # (in passing they keep to their own few words: ranks stand silent)
	stats.talk = {"persona": "%s in the age of sail (ships, swords, coins and lanterns; no phones, computers or machines). %s You are %s." % [words.officer % rank if rank != "" else words.soldier, words.pay, Traits.describe(traits)],
		"situation": words.situation % (where if where != "" else "a ship at sea"), "events": gen._config.talk_events.duplicate(true)}


## A Marine soldier's stats:the start brute's fighting, a white-and-blue uniform, on patrol (strolls) or on guard.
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
		"island": "", "role": "soldier", "faction": "navy", "faction_label": "Marine soldier", "stroll": walking,
		"traits": {"bravery": 0.7, "aggression": 0.4, "kindness": 0.5, "curiosity": 0.3, "honesty": 0.7, "loyalty": 0.8, "pride": 0.6, "greed": 0.2},
		"coins": 120, "home": [at.x + (k - 1.5) * 1.2, at.y + 2.0], "home_y": y, "color": "#e8e8f0", "cloth": "#dfe6f5",
		"barks": {"stranger": ["Move along, citizen.", "The Marines keep the peace here."], "trouble": ["Halt! In the name of the Marines!"], "friend": ["Fair winds."]}}, true)
	return stats
