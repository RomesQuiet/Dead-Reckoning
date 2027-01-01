extends Node
## Pirates ashore (developer, 2026-12-10): a crew lying at an island puts a party on land that digs for treasure,
## robs, or raids the town, and it and the Marines fight each other. Only near you; which crew is where is the
## world order's. Whoever dies here is one fewer in their crew's books (mortal.gd).

const Order := preload("res://src/sim/order.gd")
const CHARACTER := preload("res://src/view/npcs/character.tscn")
const PARTY := 4
const NEAR := 260.0  ## a party is landed when its spot is this close to you
const NOT_ON_TOP := 60.0  ## and never appears closer than this: you see them coming
const SIGHT := 30.0  ## how far a pirate or a soldier looks for a fight
const PREY := 22.0  ## how far a raider looks for someone to rob
const LESS := ["mentor", "trader", "navigator"]  ## a raider goes for these only when there is nobody else about
const BOUNTY_SHOUT := ["Your purse. Now.", "Hand it over!", "Nobody has to die. Probably."]

var parties: Dictionary = {}  ## key -> {task, spot, bodies: Array, chest: Node3D or null, nature, robs}
var _left := 0.0
var _look := 0.0
var _day := -1


func _ready() -> void:
	add_to_group("raids")


func _gen() -> Node:
	return get_parent().get_parent()


func _physics_process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var gen := _gen()
	if player == null or gen.get("order") == null or gen.world.is_empty():
		return
	var day := int(get_node("/root/World").clock.minutes / 1440.0)
	if _day >= 0 and day > _day:
		away(day, player.global_position)
	_day = day
	_look -= delta
	if _look <= 0.0:
		_look = 2.0
		land(player.global_position)
	_left -= delta
	if _left <= 0.0:
		_left = 0.5
		fight(player)


## Raids you are not there for: the island loses goods (and now and then a life), and hears of it. A Marine post
## drives them off. Returns what happened, for tests.
# ponytail: once a day when the clock turns; days jumped over with a cheat count as one.
func away(day: int, here: Vector3) -> Array:
	var gen := _gen()
	var out: Array = []
	for e: Dictionary in moored(Vector3.ZERO, 400000.0):
		var i := int(e.island)
		var roll := posmod(hash([int(e.id), day, "away"]), 100)
		if task_of(e, day) != "raid" or roll >= 35 or spot_for(e, "raid").distance_to(Vector2(here.x, here.z)) < NEAR:
			continue
		var isl: Dictionary = gen.world.islands[i]
		var region: Dictionary = gen.ledger.get(isl.get("id", "gen_%d" % i), {})
		if region.is_empty():
			continue
		var guarded: bool = isl.get("sites", []).any(func(s: Dictionary) -> bool: return s.kind != "shipyard")
		var text := "The Marines drove %s off the town." % e.name
		if guarded:
			gen.order.PirateKilled(int(e.id))
		else:
			var killed: bool = String(e.nature) == "cruel" and roll < 15
			if killed:
				gen.Books.people(region, int(region.population) - 1)
			Wrongs.note(gen, str(isl.name), _wrong(int(e.id)))
			text = "%s raided the town: purses were taken%s." % [str(e.name).capitalize(), " and someone was killed" if killed else ""]
		region.news.append({"minutes": float(day) * 1440.0, "kind": "battle", "text": text})
		out.append({"island": i, "crew": int(e.id), "guarded": guarded, "text": text})
	return out


## What a crew does ashore today.
static func task_of(e: Dictionary, day: int) -> String:
	var turn := posmod(hash([int(e.id), day, "round"]), 100)
	match String(e.get("doing", "")):  # (the books say: csharp/Sim/Harbour.cs Purse)
		"spending":
			return "revel"
		"lying low", "stranded":
			return "camp"
		"refitting", "waiting for a ship", "running goods":
			return "supply" if turn < 60 else "camp"
		"treasure":
			return "dig"
		"raiding":
			return "raid" if turn < 80 else "supply"
		"robbing":  # (they take ships, not towns: ashore they rest, buy, and hide what they have)
			return "raid" if turn < 25 and String(e.nature) in ["cruel", "conqueror"] else ("camp" if turn < 55 else ("supply" if turn < 80 else "dig"))
	var roll := posmod(hash([int(e.id), day, "ashore"]), 100)
	match String(e.nature):
		"cruel", "conqueror":
			return "raid" if roll < 70 else "dig"
		"greedy":
			return "raid" if roll < 45 else "dig"
	return "dig"


## Crews lying at an island near `at`, one per island.
func moored(at: Vector3, reach: float) -> Array:
	var gen := _gen()
	var now: float = get_node("/root/World").clock.minutes
	var seen := {}
	var out: Array = []
	for e: Dictionary in gen.order.Moored(at.x, at.z, reach, now):
		var i := int(e.island)
		if e.kind != "pirate" or int(e.to) >= 0 or e.at_sea or seen.has(i) or i < 0 or i >= gen.world.islands.size() or gen.world.islands[i].get("towns", []).is_empty() \
				or gen.world.islands[i].get("id") == "start":  # (the island you learn on is left alone)
			continue
		var me := get_tree().get_first_node_in_group("player")
		if me and str(me.truces.get("%d" % int(e.id), "")) == str(gen.world.islands[i].name):
			continue  # (they gave you their word about this island: stories.gd)
		seen[i] = true
		out.append(e)
	return out


## Where a party goes: raiders to the town, diggers to open ground outside it.
func spot_for(e: Dictionary, task: String) -> Vector2:
	var gen := _gen()
	var isl: Dictionary = gen.world.islands[int(e.island)]
	var town: Dictionary = isl.towns[0]
	var middle := Vector2(town.pos[0], town.pos[1])
	if task == "raid":
		return middle
	if task in ["supply", "revel"]:  # to the market, to the square: the nearest open side of it
		return middle + Vector2.from_angle(float(posmod(hash([int(e.id), task]), 628)) / 100.0) * minf(float(town.radius) * 0.5, 13.0)
	if task == "camp":  # by something that hides a fire from the town
		var land: Node = gen.get_node_or_null("Land")
		var some: Array = land.of.get(int(e.island), []).filter(func(f: Dictionary) -> bool:
			var d := middle.distance_to(Vector2(f.pos.x, f.pos.z))
			return d > float(town.radius) + 60.0 and d < 900.0 and f.kind != "height") if land else []
		if not some.is_empty():
			var f: Dictionary = some[posmod(hash([int(e.id), "camp"]), some.size())]
			var out: Vector2 = (Vector2(f.pos.x, f.pos.z) - middle).normalized() * 7.0
			for k in 8:
				var q := Vector2(f.pos.x, f.pos.z) + out.rotated(k * PI / 4.0)
				if gen.terrain.terrain.height(q.x, q.y) > 1.2 and gen.terrain.terrain.water_at(q.x, q.y) < gen.terrain.terrain.height(q.x, q.y) - 0.3:
					return q
	var start := float(posmod(hash([int(e.id), "dig"]), 628)) / 100.0
	for k in 12:
		var p: Vector2 = middle + Vector2.from_angle(start + k * TAU / 12.0) * (float(town.radius) + 35.0)
		if gen.terrain == null or (gen.terrain.terrain.height(p.x, p.y) > 1.0 and gen.terrain.terrain.water_at(p.x, p.y) < gen.terrain.terrain.height(p.x, p.y)):
			return p
	return middle


var _moored_cache: Array = []
var _moored_at := -100000
var _moored_from := Vector3(INF, 0, INF)
var _moored_day := -1


func land(at: Vector3) -> void:
	var day := int(get_node("/root/World").clock.minutes / 1440.0)
	var here := Vector2(at.x, at.z)
	var want := {}
	# (2026-12-17) moored crews barely move: ask the order again only every 20 s or after 300 m. Asked every 2 s, the
	# question cost up to 174 ms right after each sim step: the stutter "from seconds to seconds".
	if Time.get_ticks_msec() > _moored_at + 20000 or at.distance_to(_moored_from) > 300.0 or day != _moored_day:
		_moored_cache = moored(at, 1700.0)
		_moored_at = Time.get_ticks_msec()
		_moored_from = at
		_moored_day = day
	for e: Dictionary in _moored_cache:
		var task := task_of(e, day)
		var spot := spot_for(e, task)
		if parties.get("%d_%d" % [int(e.id), day], {}).get("done", false):
			continue  # (their business here is done: back to the boat)
		if spot.distance_to(here) < NEAR:
			want["%d_%d" % [int(e.id), day]] = [e, task, spot]
	for key: String in parties.keys():
		var p: Dictionary = parties[key]
		if not want.has(key) and p.has("sent") and not p.get("paid", false) and get_node("/root/World").clock.minutes < float(p.sent) and (p.spot as Vector2).distance_to(here) < NEAR * 1.5 and not _up(p.bodies).is_empty():
			continue  # (they came for something of their own: you, or what they watch over)
		if not want.has(key) and not p.has("off") and row_home(p):
			if float(p.get("held", 0.0)) < 150.0 and (p.spot as Vector2).distance_to(here) < NEAR * 1.5:
				continue
		if not want.has(key) and ((p.spot as Vector2).distance_to(here) > NEAR or p.has("off")) and not _in_sight(p):  # (never vanishes in front of you)
			for n: Variant in p.bodies:
				if is_instance_valid(n) and n.has_meta("led"):
					n.add_to_group("ships_hand")  # (somebody's prisoner now: ship_life.gd _strays)
				elif is_instance_valid(n) and not n.knocked_out:
					n.queue_free()
				elif is_instance_valid(n) and not n.dead:
					n.add_to_group("ships_hand")  # (tied up: once he is loose he goes his way, and back into the books out of sight)
			if is_instance_valid(p.get("fire")):
				p.fire.queue_free()
			if is_instance_valid(p.get("launch")):
				p.launch.queue_free()
			parties.erase(key)
	for key: String in want:
		var where: Vector2 = want[key][2]
		if not parties.has(key) and where.distance_to(here) > NOT_ON_TOP and _may_land(want[key][0], where) and (_gen().terrain == null or _gen().terrain.ground_ready(where.x, where.y)):  # (no ground there yet: next check)
			spawn(key, want[key][0], want[key][1], want[key][2])


## Is any of them, or their boat, where you would see it go?
func _in_sight(p: Dictionary) -> bool:
	if is_instance_valid(p.get("launch")) and Sight.watched(self, p.launch.global_position, 1.5, 420.0):
		return true
	return p.bodies.any(func(n: Variant) -> bool: return is_instance_valid(n) and not n.knocked_out and not n.has_meta("led") and _seen_at(Vector2(n.global_position.x, n.global_position.z)))


func _seen_at(at: Vector2) -> bool:
	return not _gen()._out_of_sight(at, get_viewport().get_camera_3d())


## They can come now: rowed in from somewhere you don't see them start, or be there already because you aren't looking.
func _may_land(e: Dictionary, spot: Vector2) -> bool:
	if not Transit.shown() or _gen().terrain == null or not _seen_at(spot):
		return true
	var shore := shore_off(spot)
	return not shore.is_empty() and _comes_from(shore[0], shore[1], int(e.id)) != Vector2.INF


func spawn(key: String, e: Dictionary, task: String, spot: Vector2) -> Dictionary:
	var gen := _gen()
	if gen.terrain:
		gen.terrain.stand_on(spot)  # (normally there already: land() waits for it)
	var y: float = gen.terrain.terrain.height(spot.x, spot.y) if gen.terrain else 0.0
	var bodies: Array = []
	for b: String in gen.lost_hands.keys():  # (landings of other days are over)
		if b.begins_with("shore_") and not b.ends_with("_%d" % get_node("/root/World").clock.day()):
			gen.lost_hands.erase(b)
	var gone: Array = gen.lost_hands.get("shore_" + key, [])
	for k in mini(PARTY, maxi(int(gen.order.CrewMembers(int(e.id))), 1)):
		if k in gone:
			continue  # (dead: nobody comes back)
		var node := "Shore_%s_%d" % [key, k]
		if gen.has_node(node):
			continue
		var npc := CHARACTER.instantiate()
		npc.name = node
		npc.defer_model = true  # (their bodies one after the other: character.gd)
		npc.stats = get_parent().soldier(node, k, spot, y, task == "raid")  # (a soldier's build and fighting, in a pirate's clothes)
		npc.stats.merge({"id": node.to_lower(), "role": "pirate", "faction": "", "faction_label": "Pirate of " + str(e.name), "cloth": "#4a2a24", "color": "#2b2b2b",
			"barks": {"stranger": ["Keep walking.", "Seen nothing, you hear?"], "trouble": ["Cut them down!"], "friend": ["Hah!"]}}, true)
		npc.position = Vector3(spot.x + (k - 1.5) * 1.6, y + 0.4, spot.y)  # (before add_child: where they stand then is home)
		if task == "camp":  # round where the fire will be
			var seat := spot + Vector2.from_angle(TAU * k / PARTY + 0.4) * 1.85
			npc.position = Vector3(seat.x, (gen.terrain.terrain.height(seat.x, seat.y) if gen.terrain else y) + 0.3, seat.y)
		gen.add_child(npc)
		npc.faction = ""
		gen.lend(npc, int(e.id), 120.0)
		npc.task = task if task in ["raid", "dig", "hunt"] else ""
		if npc.task == "":
			npc.doing = "stroll"  # (nothing presses: pastime.gd)
		npc.set_meta("pirate_of", int(e.id))
		npc.set_meta("hand_of", ["shore_" + key, k])
		gen.Arms.issue(gen, npc, "c%d" % int(e.id), "pirate", int(e.get("members", gen.order.CrewMembers(int(e.id)))))
		npc.set_meta("wants", _wants(e, task))
		if task in ["supply", "revel", "camp"]:
			npc.stats.stroll = true  # (they look about for themselves)
		bodies.append(npc)
	var chest: Node3D = null
	var hides := false
	var there := false
	var player := get_tree().get_first_node_in_group("player")
	if task == "dig" and not (player and key in player.dug):
		var deep := float(Bag.cfg().dig.deep)
		if Hoards.find(gen, key).is_empty():
			var hid := _hide_purse(e)
			hides = hid > 0
			if hid <= 0:  # (nothing to hide: then it is an old hoard they have got wind of)
				hid = int(gen.order.RaiseSunk(400.0 + posmod(hash([key, "gold"]), 20) * 100.0))
			Hoards.bury(gen, key, Vector3(spot.x, y - (0.0 if hides else deep), spot.y + 1.6), hid, int(e.id))
		else:  # (theirs, and in the ground already)
			hides = true
			there = true
		if Hoards.node(key) == null:
			var h := Hoards.find(gen, key)
			Hoards._nodes[key] = _chest(Vector3(h.x, h.y, h.z), key)
		chest = Hoards.node(key)
	if task == "raid":
		load("res://src/view/happenings.gd").tell("pirates", Vector3(spot.x, y, spot.y), str(e.name), false, bodies)
	parties[key] = {"task": task, "spot": spot, "bodies": bodies, "chest": chest, "nature": String(e.nature), "crew": int(e.id), "island": int(e.get("island", 0)), "name": str(e.name), "hides": hides, "dug": float(Bag.cfg().dig.seconds) if there else 0.0}
	if task == "hunt" or key.contains("story"):
		parties[key].sent = get_node("/root/World").clock.minutes + 1440.0
	if Transit.shown():
		parties[key].launch = row_ashore(spot, bodies, int(e.id))
		if parties[key].launch == null and _seen_at(spot):  # (no beach near: they come up from where you can't see them)
			var from := _round_a_corner(spot)
			for k in bodies.size():
				if from != Vector2.INF:
					var at := from + Vector2((k - 1.5) * 1.1, 0.0)
					bodies[k].global_position = Vector3(at.x, gen.terrain.terrain.height(at.x, at.y) + 0.4, at.y)
					bodies[k].reset_physics_interpolation()
	if task == "camp" and not bodies.is_empty():
		parties[key].fire = get_parent().shore.fire(bodies[0], Vector3(spot.x, y, spot.y)) if get_parent().get("shore") else null
	return parties[key]


const Hoards := preload("res://src/view/hoards.gd")
const Traits := preload("res://src/sim/traits.gd")
const Transit := preload("res://src/view/transit.gd")
const Assets := preload("res://src/view/assets.gd")
const ROW := 2.4  ## m/s: under her little sail


## The nearest water off a spot ashore: [where the launch grounds, a way out to sea], or [] well inland.
func shore_off(spot: Vector2) -> Array:
	var ground: RefCounted = _gen().terrain.terrain if _gen().terrain else null
	if ground == null:
		return []
	for r in range(12, 132, 6):
		for k in 16:
			var out := Vector2.from_angle(k * TAU / 16.0)
			var p := spot + out * float(r)
			var far := p + out * 18.0
			if ground.height(p.x, p.y) < -0.55 and ground.water_at(p.x, p.y) < -0.2 and ground.height(far.x, far.y) < -0.9:  # (the sea, not a pond)
				return [p, out]
	return []


## A party comes in from the sea in the ship's boat (developer, 2026-12-29: not out of thin air), steps out and walks up.
## Returns the launch: it lies on the beach while they are ashore. null = too far inland, they were already there.
## A party comes in from the sea in the ship's boat (developer, 2026-12-29: not out of thin air), under oars, from their own ship if she lies
## there for you to see, else from out of your sight; steps out and walks up. Returns the launch: it lies on the beach while they are ashore.
## null = too far inland, or you would see them begin: they were already there, or come another time.
func row_ashore(spot: Vector2, bodies: Array, crew := -1) -> Node3D:
	var shore := shore_off(spot)
	if shore.is_empty() or bodies.is_empty():
		return null
	var at: Vector2 = shore[0]
	var out: Vector2 = shore[1]
	var sea := _comes_from(at, out, crew)
	if sea == Vector2.INF:
		return null
	var launch := Launch.make(_gen(), sea, int(absf(spot.x)))
	launch.rotation.y = atan2(-(at - sea).x, -(at - sea).y)
	launch.set_meta("sea", sea)
	launch.set_meta("beach", at)
	launch.row_to(at)
	for k in bodies.size():
		var npc: CharacterBody3D = bodies[k]
		var up := Vector3(at.x - out.x * (3.4 + 0.5 * k) + out.y * (k - 1.5) * 1.1, 0.0, at.y - out.y * (3.4 + 0.5 * k) - out.x * (k - 1.5) * 1.1)
		up.y = maxf(_gen().terrain.terrain.height(up.x, up.z), -0.3) + 0.1
		npc.global_position = launch.to_global(launch.seat(k))
		npc.reset_physics_interpolation()
		Transit.go(npc, [{"on": launch, "at": launch.seat(k), "how": "ride", "until": func() -> bool: return not is_instance_valid(launch) or launch.going == Vector2.INF},
			Transit.leg(up, "jump")], 0.0)
	return launch


## The nearest place to walk in from that you don't see.
func _round_a_corner(spot: Vector2) -> Vector2:
	var g: RefCounted = _gen().terrain.terrain
	for r: float in [12.0, 20.0, 30.0, 45.0, 65.0, 90.0]:
		for k in 12:
			var p := spot + Vector2.from_angle(k * TAU / 12.0) * r
			if g.height(p.x, p.y) > 0.8 and not _seen_at(p) and _gen().ground_ready(p.x, p.y):
				return p
	return Vector2.INF


const Launch := preload("res://src/view/launch.gd")
const Sight := preload("res://src/view/sight.gd")


## Can a boat be rowed straight from there to the beach: no land, dock, rock or hull between? (700 m at most.)
func _open_water(from: Vector2, beach: Vector2, ship: Node3D = null) -> bool:
	var far := from.distance_to(beach)
	if far > 700.0:
		return false
	var ground: RefCounted = _gen().terrain.terrain
	for k in range(1, int(far / 10.0)):
		var at := from.move_toward(beach, k * 10.0)
		if at.distance_to(beach) > 8.0 and ground.height(at.x, at.y) > -0.5:
			return false
	var till := from.move_toward(beach, far - 8.0)
	var ray := PhysicsRayQueryParameters3D.create(Vector3(from.x, 0.15, from.y), Vector3(till.x, 0.15, till.y), 1 | 4)
	if ship:
		var out: Array[RID] = []
		for b: Node in [ship] + ship.find_children("*", "CollisionObject3D", true, false):
			if b is CollisionObject3D:
				out.append(b.get_rid())
		ray.exclude = out
	return get_viewport().find_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## Where a landing party sets off: the rail of their ship, or the nearest water straight out that you can't see.
func _comes_from(beach: Vector2, out: Vector2, crew: int) -> Vector2:
	var ship: Node3D = get_parent().get_node_or_null("OrderShip_p%d" % crew) if crew >= 0 else get_parent()._my_ship()
	if ship and _open_water(Vector2(ship.global_position.x, ship.global_position.z), beach, ship):
		var side: Vector3 = ship.global_basis.x * (ship.hit_radius() * 0.35 + 2.0) * (1.0 if ship.to_local(Vector3(beach.x, 0.0, beach.y)).x > 0.0 else -1.0)
		return Vector2(ship.global_position.x + side.x, ship.global_position.z + side.z)
	var ground: RefCounted = _gen().terrain.terrain
	for r: float in [26.0, 45.0, 70.0, 100.0, 140.0, 190.0, 260.0, 340.0]:
		for turn: float in [0.0, 0.35, -0.35, 0.7, -0.7]:
			var p := beach + out.rotated(turn) * r
			if ground.height(p.x, p.y) < -0.9 and _open_water(p, beach) and not Sight.watched(self, Vector3(p.x, 0.0, p.y), 2.0, 420.0):
				return p
	return Vector2.INF


## Their day ashore is over: back to the boat, in, and off to sea. True = they are at it (or have gone).
func row_home(party: Dictionary) -> bool:
	var launch: Variant = party.get("launch")
	var up := _up(party.bodies)
	if not is_instance_valid(launch) or up.is_empty() or not Transit.shown():
		return false
	if party.has("leaving"):
		return true
	party.leaving = true
	party.aboard = []
	var beach: Vector2 = launch.get_meta("beach")
	for n: Node3D in up:
		n.task = ""
		n.foe = null
		n.hunts = false
		n.pastime.stop(n)
	party.goes = [beach, up.size()]
	return true


## Once a round while they leave: whoever has reached the boat gets in; the last one in pushes her off.
func _leave(key: String, party: Dictionary) -> void:
	var launch: Variant = party.get("launch")
	var up := _up(party.bodies)
	if not is_instance_valid(launch) or up.is_empty():
		return
	var at := Vector2(launch.global_position.x, launch.global_position.z)
	party.held = float(party.get("held", 0.0)) + 0.5
	for n: Node3D in up:
		if n in party.aboard or Transit.moving(n):
			continue
		var d := Vector2(n.global_position.x, n.global_position.z).distance_to(at)
		if d < 7.5:
			var k: int = party.aboard.size()
			party.aboard.append(n)
			Transit.go(n, [Transit.leg(launch.to_global(launch.seat(k)), "jump" if d < Transit.LEAP else "walk", launch),
				{"on": launch, "at": launch.seat(k), "how": "ride", "until": func() -> bool: return not is_instance_valid(launch)}])
		else:
			var g: RefCounted = _gen().terrain.terrain
			var to := at + (Vector2(n.global_position.x, n.global_position.z) - at).normalized() * 3.6
			n.set_meta("order_at", Vector3(to.x, g.height(to.x, to.y), to.y))
	if not party.has("off") and up.all(func(n: Node3D) -> bool: return n in party.aboard and not _jumping(n)):
		party.off = true
		launch.row_to(launch.get_meta("sea"))


func _jumping(n: Node3D) -> bool:
	var t: Variant = n.get_meta("transit") if n.has_meta("transit") else null
	return is_instance_valid(t) and t.legs[maxi(t._i, 0)].how != "ride"


## What they bury is their own: half of what the crew has, out of the books, into the ground (ADR-009).
func _hide_purse(e: Dictionary) -> int:
	var part := mini(int(float(e.get("coins", 0)) * 0.5), 1200 + mini(int(e.get("members", 10)) * 40, 5000))  # (four men carry only so much)
	if part > 0:
		_gen().order.GivePurse(int(e.id), -float(part), "", 0.0)
	return part


## Crews camping on this island now: [{place, x, z, crew, crew_id}].
func camps(island: String) -> Array:
	var gen := _gen()
	var out: Array = []
	var land: Node = gen.get_node_or_null("Land")
	for p: Dictionary in parties.values():
		if p.task == "camp" and p.has("crew") and gen.world.islands[int(p.island)].name == island and _up(p.bodies).size() > 0:
			var f: Dictionary = land.Land.by(land.of.get(int(p.island), []), p.spot, 40.0) if land else {}
			if not f.is_empty():
				out.append({"place": f.name, "x": p.spot.x, "z": p.spot.y, "crew": p.name, "crew_id": p.crew})
	return out


## What a party ashore does with itself between fights, twice a second.
func _busy_ashore(party: Dictionary) -> void:
	var up := _up(party.bodies)
	if up.is_empty() or not party.has("crew"):
		return
	party.beat = int(party.get("beat", 0)) + 1
	var words: Dictionary = preload("res://src/sim/land.gd").cfg().pirates
	if party.beat % 34 == 5 and up[party.beat % up.size()]._bubble_left <= 0.0 and up[0].action == "idle":
		var pool: Array = words.get({"dig": "bury"}.get(party.task, party.task), [])
		if not pool.is_empty():
			up[party.beat % up.size()].say_line(str(pool[randi() % pool.size()]), 3.6, false)
	match str(party.task):
		"dig":
			_dig(party, up)
		"supply":
			if party.beat == 24:
				_buy(party)
			for k in up.size():
				if up[k].action == "idle" and up[k].pastime.kind == "":
					up[k].pastime.start(up[k], "haggle", {"clips": ["idle_foldarms", "look_1", "talk_2", "confused", "look_3"], "weight": 1, "secs": [20, 40]}, null, 18.0 + 5.0 * k)
		"revel":
			for k in up.size():
				if up[k].action == "idle" and up[k].pastime.kind == "":
					var does: Dictionary = [{"clips": ["drink", "laugh_loud", "drink", "drunk_talk"], "held": "goblet"}, {"clips": ["dance_1", "dance_2", "dance_simple"]}, {"clips": ["singing", "cheer", "singing"]}, {"clips": ["clapping", "drink", "laugh"], "held": "goblet"}][k % 4].duplicate()
					does.merge({"weight": 1, "secs": [20, 40]})
					up[k].pastime.start(up[k], "revel", does, null, 25.0 + 4.0 * k)
		"camp":
			for k in up.size():
				if up[k].action == "idle" and up[k].pastime.kind == "":
					if k == 0:  # one keeps watch, and walks about it
						up[k].pastime.start(up[k], "watch", {"clips": ["look_1", "look_3", "idle_foldarms", "look_2"], "weight": 1, "secs": [20, 40]}, null, 16.0)
						up[k]._home = Vector3(party.spot.x, up[k]._home.y, party.spot.y) + Vector3(9, 0, 0).rotated(Vector3.UP, party.beat * 0.09)
					else:
						up[k].pastime.start(up[k], "fire", {"clips": ["sit_ground_idle"], "weight": 1, "secs": [40, 90]}, null, 60.0)
						up[k].pastime.yaw = atan2(-(party.spot.x - up[k].global_position.x), -(party.spot.y - up[k].global_position.z))


## They pay for what they carry off: the crew's coins to the island, food and cloth from its stores into their hold.
func _buy(party: Dictionary) -> void:
	var gen := _gen()
	var isl: Dictionary = gen.world.islands[int(party.island)]
	var region: Dictionary = gen.ledger.get(isl.get("id", "gen_%d" % int(party.island)), {})
	var info: Dictionary = gen.order.CrewInfo(int(party.crew))
	if region.is_empty() or info.is_empty():
		return
	var Market := preload("res://src/sim/market.gd")
	for good: String in ["cloth", "timber", "iron"]:
		var price: float = Market.price(region, good) * 6.0 if region.get("market", {}).has(good) else 0.0
		if price > 0.0 and float(region.market[good]) > 12.0 and float(info.coins) > price * 2.0:
			region.market[good] = float(region.market[good]) - 6.0
			gen.Books.give(region, price)
			gen.order.GivePurse(int(party.crew), -price, good, 6.0)
			party.bought = good
			return


## What this party would say to you, and what it would cost to be let go (quarrels.gd).
static func _wants(e: Dictionary, task: String) -> Dictionary:
	match task:
		"hunt":
			return {"why": "bounty", "coins": int(e.get("price", 200)), "nature": str(e.nature)}
		"raid":
			return {"why": "purse", "coins": 150 + 50 * posmod(hash([int(e.id), "purse"]), 12), "nature": str(e.nature)}
	return {"why": "digging", "coins": 0, "nature": str(e.nature)}


## What they are digging up: yours if the diggers are down (E).
func _chest(at: Vector3, key: String) -> Node3D:
	var chest := Node3D.new()
	chest.name = "Treasure"
	chest.add_child(preload("res://src/view/props.gd").goods("chest"))
	chest.add_to_group("interactable")
	chest.set_meta("kind", "treasure")
	chest.set_meta("party", key)
	_gen().add_child(chest)
	chest.global_position = at
	return chest


## You open it: only once nobody is guarding it.
func take(chest: Node3D) -> void:
	var key: String = chest.get_meta("party")
	var player := get_tree().get_first_node_in_group("player")
	if parties.has(key) and _up(parties[key].bodies).any(func(n: Node3D) -> bool: return n.global_position.distance_to(chest.global_position) < 20.0):
		SaveGame.say("The diggers aren't going to let you have that.")
		return
	var coins: int = Hoards.take(_gen(), key) if _gen().get("hoards") != null else int(chest.get_meta("coins", 0))
	player.coins += coins
	player.dug.append(key)
	preload("res://src/view/sfx.gd").play(chest, "door_open", -4.0, 1.3)
	SaveGame.say("The pirates' treasure: %d coins." % coins if coins > 0 else "An empty chest.")


static func _up(list: Array) -> Array:
	return list.filter(func(n: Variant) -> bool: return is_instance_valid(n) and not n.out_of_it())


static func _nearest(from: Node3D, list: Array, reach: float) -> Node3D:
	var best: Node3D = null
	for n: Node3D in list:
		var d := from.global_position.distance_to(n.global_position)
		if d < reach and (best == null or d < from.global_position.distance_to(best.global_position)):
			best = n
	return best


## Who fights whom, who runs, and what happens to those who go down.
func fight(player: Node3D) -> void:
	if parties.is_empty():
		return  # (nobody ashore: leave everyone's quarrels alone)
	var pirates: Array = []
	var task := {}
	for key: String in parties:
		if parties[key].has("leaving"):
			_leave(key, parties[key])
			continue
		_busy_ashore(parties[key])
		for n: Variant in parties[key].bodies:
			if not is_instance_valid(n):
				continue
			if not n.out_of_it():
				pirates.append(n)
			task[n] = parties[key]
	var marines: Array = []
	var people: Array = []
	for n: Node3D in get_tree().get_nodes_in_group("npc"):
		if n.out_of_it() or task.has(n) or not n.is_physics_processing():
			continue
		if n.role == "soldier" and n.faction == "navy":
			marines.append(n)
		else:
			people.append(n)
	for p: Node3D in pirates:
		var party: Dictionary = task[p]
		if party.task == "hunt":  # Q5 bounty hunters: they came for you and nobody else (src/view/quest_world.gd)
			p.foe = null
			p.hunts = player.get("_boat") == null and not party.get("paid", false)
			continue
		var was: Variant = p.foe
		if is_instance_valid(was) and was.out_of_it() and (was.dead or p.global_position.distance_to(was.global_position) < 6.0):
			_beaten(p, was, party)
			if was.given_up and p._no_quarter(was):
				continue  # (this one goes on)
			p.foe = null
			if p.has_meta("spoils") and party.task == "raid" and _nearest(p, marines, 12.0) == null:
				p._home = was.global_position
				p._think_left = 0.0
				continue  # (first what is in those pockets: character._think_)
		if p.chore.get("kind") == "loot" and _nearest(p, marines, 9.0) == null:
			continue

		var foe := _nearest(p, marines, SIGHT if party.task in ["raid", "dig"] else 13.0)  # (with other things in mind they see them late)
		if foe == null and party.task == "raid":
			foe = _nearest(p, people.filter(func(v: Node3D) -> bool: return not v.has_meta("robbed") and v.hidden == null and not v.role in LESS), PREY)
			if foe == null:
				foe = _nearest(p, people.filter(func(v: Node3D) -> bool: return not v.has_meta("robbed") and v.hidden == null), PREY)
		p.foe = foe
		# (raiders with a taste for purses come up to you; diggers only if you walk in on them)
		p.hunts = not party.get("paid", false) and (party.task == "dig" or party.nature in ["cruel", "conqueror", "greedy"]) and player.get("_boat") == null and p.global_position.distance_to(player.global_position) < 10.0
		if foe and party.task == "raid":
			p._home = foe.global_position  # (the raid goes where its victim runs)
	for key: String in parties:  # (each party by its own leader's word: npcs/leader.gd)
		var party: Dictionary = parties[key]
		if party.task in ["raid", "dig"] and not party.has("leaving"):
			if not party.has("plan"):
				party.plan = {}
			Leader.lead(party.bodies.filter(func(n: Variant) -> bool: return is_instance_valid(n) and not (not n.out_of_it() and (n.chore.get("kind") == "loot" or n.has_meta("carries")))), marines.filter(func(m: Node3D) -> bool: return m.global_position.distance_to(Vector3(party.spot.x, m.global_position.y, party.spot.y)) < SIGHT * 1.5), party.plan)
	for m: Node3D in marines:
		var after := _nearest(m, pirates.filter(func(p: Node3D) -> bool: return task[p].task in ["raid", "dig", "hunt"] or p.global_position.distance_to(m.global_position) < 13.0), SIGHT)
		if after != null or not is_instance_valid(m.foe) or task.has(m.foe):  # (whoever else they are after is their own business)
			m.foe = after
	for lead: Node3D in marines:
		if lead.has_meta("unit") and lead.foe != null:  # an officer and the men about him
			var men: Array = [lead] + marines.filter(func(m: Node3D) -> bool: return m != lead and m.global_position.distance_to(lead.global_position) < 16.0 and not m.has_meta("order_at") or m.has_meta("led_there"))
			if not _plans.has(lead):
				_plans[lead] = {}
			Leader.lead(men, pirates.filter(func(p: Node3D) -> bool: return p.global_position.distance_to(lead.global_position) < SIGHT), _plans[lead])
		elif _plans.has(lead):
			Leader.lead([lead], [], _plans[lead])
			_plans.erase(lead)
			for m: Node3D in marines:
				Leader._free(m)
	for v: Node3D in people:
		# four men with steel in their hands: most give up their purse before a blow falls
		var on: Array = pirates.filter(func(p: Node3D) -> bool: return is_same(p.foe, v) and p.global_position.distance_to(v.global_position) < 3.2)
		if not on.is_empty() and Traits.of(v.traits, "bravery") <= 0.75 and not v.has_meta("robbed") and v.fright == null:
			v.Mortal.give_up(v, on[0])
			continue
		var threat := _nearest(v, pirates.filter(func(p: Node3D) -> bool: return p.foe != null), 16.0)
		var brave: bool = float(v._stats.traits.get("bravery", 0.5)) > 0.75
		if v.following or v.has_meta("deed") or v.id in player.crew:
			continue  # (yours, or on an errand of yours: command.gd, deeds.gd)
		if threat != null:
			v.foe = threat if brave else null
			v.fright = null if brave else threat
			continue
		if not is_instance_valid(v.foe) or task.has(v.foe):  # (only the quarrel with these pirates is over, not any other)
			v.foe = null
		if not is_instance_valid(v.fright) or task.has(v.fright):
			v.fright = null


const Leader := preload("res://src/view/npcs/leader.gd")
const Wrongs := preload("res://src/view/wrongs.gd")
const Bag := preload("res://src/view/npcs/bag.gd")
const Load := preload("res://src/view/load.gd")
var _plans := {}  ## officer -> what he called last


## Digging for real (ADR-023): what they hide goes down into the hole as they dig, what they have got wind of comes up out of it; then one
## of them carries it to their boat, and it is their crew's.
func _dig(party: Dictionary, up: Array) -> void:
	var c: Dictionary = Bag.cfg().dig
	var chest: Variant = party.chest
	if party.has("loaded") or not is_instance_valid(chest):
		return
	var at := Vector3(party.spot.x, 0.0, party.spot.y + 1.6)
	var ground: float = _gen().terrain.terrain.height(at.x, at.z) if _gen().terrain else chest.global_position.y
	if not party.get("out", false):
		var diggers := up.filter(func(n: Node3D) -> bool: return n.task == "dig" and n.action == "idle" and n.global_position.distance_to(chest.global_position) < 7.0).size()
		party.dug = minf(float(party.get("dug", 0.0)) + 0.5 * diggers / 4.0, float(c.seconds))
		var share: float = party.dug / float(c.seconds)
		var deep := float(c.deep) * (share if party.get("hides", false) else 1.0 - share)
		chest.global_position.y = ground - deep
		if share < 1.0:
			return
		party.out = true
		if party.get("hides", false):  # it lies there now, under the earth, till they (or you) dig it up again
			_lies_at(chest)
			for n: Node3D in up:
				n.task = ""
				n.doing = "stroll"
			party.done = true
			return
	# up it comes: on somebody's shoulder, and off to the boat
	var launch: Variant = party.get("launch")
	if not is_instance_valid(launch):
		return
	var who: Variant = party.get("carrier")
	if not is_instance_valid(who) or who.out_of_it():
		if who != null and is_instance_valid(who) and chest.get_parent() != _gen():  # (he fell with it)
			Load.put(who, chest, _gen(), who.global_position + Vector3(0.6, 0.0, 0.0))
			_lies_at(chest)
		for n: Node3D in up:
			if n.foe == null and n.action in ["idle", "obey"]:
				n.task = ""
				if n.global_position.distance_to(chest.global_position) > 2.0:
					n.set_meta("order_at", chest.global_position)
					return
				party.carrier = n
				Load.take(n, chest)
				return
		return
	if who.foe != null:  # (no fighting with a chest on your shoulder)
		who.remove_meta("order_at")
		Load.put(who, chest, _gen(), who.global_position - who.global_basis.z * 0.8)
		_lies_at(chest)
		party.carrier = null
		return
	var beach: Vector2 = launch.get_meta("beach")
	var g: RefCounted = _gen().terrain.terrain
	var stand := beach + (Vector2(who.global_position.x, who.global_position.z) - beach).normalized() * 3.4
	who.set_meta("order_at", Vector3(stand.x, g.height(stand.x, stand.y), stand.y))
	if Vector2(who.global_position.x, who.global_position.z).distance_to(stand) < 2.2:
		stow(party, who, launch)


## The book of hidden things (hoards.gd) knows where it is now.
func _lies_at(chest: Node3D) -> void:
	var h := Hoards.find(_gen(), str(chest.get_meta("party")))
	if not h.is_empty():
		h.x = chest.global_position.x
		h.y = chest.global_position.y
		h.z = chest.global_position.z


## Into the boat with it: from here it is the crew's, in their books.
func stow(party: Dictionary, who: Node3D, launch: Node3D) -> void:
	var chest: Node3D = party.chest
	who.remove_meta("order_at")
	Load.put(who, chest, launch, launch.to_global(Vector3(0.0, 0.3, 1.5)))
	_gen().order.GivePurse(int(party.crew), float(Hoards.take(_gen(), str(chest.get_meta("party")))), "", 0.0)
	chest.remove_from_group("interactable")
	party.loaded = true
	party.done = true


## This crew's raid, as its victims remember it.
func _wrong(crew: int) -> Dictionary:
	var c: Dictionary = _gen().order.CrewInfo(crew) if crew >= 0 else {}
	return {} if c.is_empty() else {"kind": "raid", "crew": crew, "name": str(c.name), "captain": str(c.captain.name), "minutes": get_node("/root/World").clock.minutes}


func _beaten(pirate: Node3D, victim: Node3D, party: Dictionary) -> void:
	if victim.role != "soldier" and not victim.has_meta("robbed"):
		victim.set_meta("robbed", true)
		pirate.set_meta("spoils", victim)  # (out of their pockets, by hand: chore.gd)
		var w := _wrong(int(pirate.get_meta("pirate_of", -1)))
		if not w.is_empty():  # (they will not forget whose hands those were)
			victim.set_meta("wrong", w)
			Wrongs.note(_gen(), victim.island, w)
			Wrongs.carry(victim, w)
		pirate.say_line(BOUNTY_SHOUT[posmod(hash(str(victim.name)), BOUNTY_SHOUT.size())], 3.0)
	if party.nature == "cruel" and victim.given_up and not victim.has_meta("no_quarter") and not pirate.Mortal.Mercy.spares(pirate.traits, "cruel", str(pirate.name) + str(victim.name)):
		victim.set_meta("no_quarter", true)
		pirate.Mortal._say(pirate, "no_quarter")  # (then he strikes on, blow by blow: character._no_quarter)
