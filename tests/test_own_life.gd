extends "res://tests/test_base.gd"
## Law 6 (ADR-023), the larger things: leaders lead, treasure is dug and carried, others follow your map, somebody signs on or quits in
## front of you, a real leap, a dive, the Marines at their batteries, ships that board each other, guns that need hands, the lookout on
## the mast. Every head and every coin is there before and after.

const Leader := preload("res://src/view/npcs/leader.gd")
const Chore := preload("res://src/view/npcs/chore.gd")
const Bag := preload("res://src/view/npcs/bag.gd")
var gen: Node
var errands: Node


func _init() -> void:
	OS.set_environment("SMALL_WORLD", "7")
	scene_path = "res://src/view/main.tscn"


func _until(what: Callable, frames := 600) -> bool:
	for k in frames:
		if what.call():
			return true
		await wait(1)
		paused = false
	return what.call()


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, gen.terrain.terrain.height(x, z) + 0.1, z)


func _rules() -> void:
	check(Leader.call_of(10.0, 3.0, 4, 1) == "surround" and Leader.call_of(10.0, 10.0, 4, 4) == "charge" and Leader.call_of(4.0, 10.0, 4, 4) == "stand" and Leader.call_of(10.0, 3.0, 2, 1) == "", "many round few, even at them, too many back to back; two need no orders")


func _still(n: Node3D, at: Vector3) -> void:
	n.set_physics_process(true)
	n.global_position = at
	n._home = at
	n._routine = []
	n.doing = "work"
	n.velocity = Vector3.ZERO
	n.errands = []
	n.pastime.stop(n)
	n._set_action("idle")


func run() -> void:
	_rules()
	gen = main.get_node("Generated")
	errands = root.get_node("Errands")
	var world: Node = root.get_node("World")
	await settled()
	player.god = true
	player.guide.over = true
	player.xp = 100000
	var own: Node = gen.get_node("OwnWill")
	own.set_process(false)
	var raids: Node = gen.get_node("OrderShips/Raids")
	raids.set_physics_process(false)
	gen.finish_live()
	gen.population.Finish()
	var here: Vector3 = player.global_position
	var crews: Array = gen.order.Drawable(here.x, here.z, 400000.0, world.clock.minutes, 60, -1).filter(func(e: Dictionary) -> bool: return e.kind == "pirate" and int(e.get("members", 0)) >= 4)
	check(not crews.is_empty(), "a pirate crew somewhere (%d)" % crews.size())
	var e: Dictionary = crews[0]
	e.island = 0
	e.nature = "greedy"
	var coins: float = gen.all_coins()

	# --- a leader's call: four round one
	var spot := Vector2(here.x + 16.0, here.z + 4.0)
	var party: Dictionary = raids.spawn("t_1", e, "raid", spot)
	var marine: Node3D = null
	var folk: Array = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n._stats.has("home") and n.can_talk() and not str(n.name) in ["StartMentor", "StartBrute"] and not n.role in ["trader", "navigator"] and not n in party.bodies)
	marine = folk[0]
	marine.role = "soldier"
	marine.faction = "navy"
	marine.power = 3.0
	marine.health.maximum = 600
	marine.health.current = 600
	_still(marine, _ground(spot.x + 7.0, spot.y))
	for n: Node3D in party.bodies:
		n.power = 4.0
		n.set_physics_process(true)
	for n: Node3D in folk.slice(1):
		n.set_physics_process(false)
	await wait(20)
	raids.fight(player)
	check(party.plan.get("call", "") == "surround", "four pirates and one Marine: \"%s\"" % party.bodies[0]._bubble.text)
	var spread := 0.0
	for k in 40:
		await wait(10)
		raids.fight(player)
		var angles: Array = party.bodies.map(func(n: Node3D) -> float: return atan2(n.global_position.z - marine.global_position.z, n.global_position.x - marine.global_position.x))
		angles.sort()
		var gap: float = angles[0] + TAU - angles[-1]
		for i in range(1, angles.size()):
			gap = maxf(gap, angles[i] - angles[i - 1])
		spread = maxf(spread, TAU - gap)
	check(spread > PI * 0.65, "they come at him from every side (%.0f degrees of the ring)" % rad_to_deg(spread))
	check(party.bodies.any(func(n: Node3D) -> bool: return n.foe == marine), "...and then in")
	party.bodies[0].kill("someone")
	raids.fight(player)
	check(party.plan.get("call", "") == "", "their leader dead: nobody calls anything")
	marine.foe = null
	marine.role = "farmer"
	marine.faction = ""
	for n: Variant in party.bodies:
		if is_instance_valid(n):
			n.queue_free()
	raids.parties.erase("t_1")
	await wait(3)
	check(absf(gen.all_coins() - coins) < 1.0, "every coin still there (%+.1f)" % (gen.all_coins() - coins))

	# --- digging: down into the hole, or up out of it
	spot = Vector2(here.x - 14.0, here.z + 9.0)
	var purse: int = int(gen.order.CrewInfo(int(e.id)).get("coins", 0))
	if purse < 600:
		gen.order.GivePurse(int(e.id), 4000.0, "", 0.0)
	coins = gen.all_coins()
	var Hoards: GDScript = load("res://src/view/hoards.gd")
	var dig: Dictionary = raids.spawn("t_2", e, "dig", spot)
	check(dig.hides and int(Hoards.find(gen, "t_2").coins) > 0, "they have something to hide (%d coins)" % int(Hoards.find(gen, "t_2").coins))
	var top: float = dig.chest.global_position.y
	for n: Node3D in dig.bodies:
		n.action = "idle"
	dig.dug = float(Bag.cfg().dig.seconds) - 0.1
	raids._dig(dig, raids._up(dig.bodies))
	check(dig.get("done", false) and dig.chest.global_position.y < top - 0.8, "dug in: it lies %.1f m under" % (top - dig.chest.global_position.y))
	for n: Node3D in dig.bodies:
		n.queue_free()
	check(absf(Hoards.find(gen, "t_2").y - dig.chest.global_position.y) < 0.01, "and the book of hoards knows it")
	raids.parties.erase("t_2")
	await wait(3)
	check(absf(gen.all_coins() - coins) < 1.0, "every coin still there (%+.1f)" % (gen.all_coins() - coins))

	# --- your map, and somebody quicker
	var QuestWorld: GDScript = load("res://src/view/quest_world.gd")
	var m := {}
	for k in 60:
		m = QuestWorld.make_map(gen, "r%d" % k)
		if not m.is_empty() and not m.wreck and posmod(hash([m.key, "rival"]), 100) < int(Bag.cfg().rivals.chance) and gen.order.Moored(float(m.x), float(m.z), 400000.0, world.clock.minutes).any(func(x: Dictionary) -> bool: return x.kind == "pirate" and gen.world.islands[int(x.island)].name == m.island) and Vector2(here.x - m.x, here.z - m.z).length() > 950.0:
			break
		m = {}
	if m.is_empty():
		print("(no map in this world that a crew could follow)")
	else:
		player.maps = [m]
		m.since = world.clock.minutes
		coins = gen.all_coins()
		QuestWorld._rivals(errands, player, m, world.clock.minutes)
		check(not m.has("gone"), "a fresh map: nobody was there yet")
		m.since = world.clock.minutes - 10000.0
		QuestWorld._rivals(errands, player, m, world.clock.minutes)
		check(m.has("gone") and Hoards.find(gen, m.key).is_empty() and absf(gen.all_coins() - coins) < 1.0, "a week later %s have dug it up: their coins now, not one lost" % m.get("gone", "?"))
		player.maps = []

	# --- signing on
	gen.population.Finish()
	var row := -1
	for i: Dictionary in gen.world.islands:
		var some: Array = gen.population.Pick(i.name, 1, 3)
		if row < 0 and not some.is_empty():
			row = some[0]
	var man: Node3D = gen._spawn(row, _ground(here.x + 9.0, here.z - 6.0))
	var id: int = int(e.id)
	var members: int = gen.order.CrewMembers(id)
	party = raids.spawn("t_3", e, "camp", Vector2(here.x + 12.0, here.z - 8.0))
	_still(man, _ground(here.x + 9.0, here.z - 6.0))
	man.faction = ""
	man.role = "farmer"
	man.family = []
	man.traits.merge({"bravery": 0.3, "honesty": 0.1, "greed": 0.9, "aggression": 0.8}, true)
	var home: Dictionary = gen.region_of(man)
	var heads: int = int(home.population)
	coins = gen.all_coins()
	check(own.joins(man, player), "somebody has had enough of the land: \"%s\"" % man._bubble.text)
	check(await _until(func() -> bool: return man.has_meta("pirate_of"), 900), "...walks up to the crew, and is one of them")
	check(gen.order.CrewMembers(id) == members + 1 and int(home.population) == heads - 1, "one more aboard (%d), one fewer on the island (%d)" % [members + 1, heads - 1])
	check(man in party.bodies and not man in gen._people and absf(gen.all_coins() - coins) < 1.0, "the same person, with their coins")
	man.give_up(player)
	for k in 200:  # (by their own nature: another name, another mind)
		if float(posmod(hash(str(man.name) + "/life"), 100)) / 100.0 < float(Bag.cfg().join.quits):
			break
		man.name = "Shore_quit_%d" % k
	home = errands._region_named(gen.island_near(man.global_position))
	heads = int(home.population) + 1
	man.Mortal.let_go(man)
	check(not man.has_meta("pirate_of") and gen.order.CrewMembers(id) == members and int(home.population) == heads, "spared, they are done with it: back in the island's count")
	check(absf(gen.all_coins() - coins) < 1.0, "not a coin more or less")
	for n: Variant in party.bodies:
		if is_instance_valid(n):
			n.queue_free()
	if is_instance_valid(party.get("fire")):
		party.fire.queue_free()
	raids.parties.erase("t_3")

	# --- a leap over a gap
	var n: Node3D = folk[1]
	for k in 2:
		var slab := StaticBody3D.new()
		var col := CollisionShape3D.new()
		col.shape = BoxShape3D.new()
		col.shape.size = Vector3(6, 1, 6)
		slab.add_child(col)
		slab.collision_layer = 1
		gen.add_child(slab)
		slab.global_position = Vector3(here.x + k * 9.0, 90.0, here.z)
	_still(n, Vector3(here.x + 2.2, 90.55, here.z))
	n.set_physics_process(false)
	await wait(3)
	for k in 4:
		n.velocity = Vector3.DOWN
		n.move_and_slide()
		await wait(1)
	n.global_position.x = here.x + 2.4
	await wait(1)
	var over: Vector3 = n._over_the_gap(Vector3.RIGHT)
	check(over.is_finite() and over.x > here.x + 5.9, "they see the other side of a gap of three metres")
	check(n.leap(over), "...and leap")
	n.set_physics_process(true)
	n.sparring = false
	check(await _until(func() -> bool: return n.is_on_floor() and n.global_position.x > here.x + 5.8, 120) and n.global_position.y > 90.0, "...and stand on it (%.1f, %.1f)" % [n.global_position.x - here.x, n.global_position.y])
	check(not n.leap(n.global_position + Vector3(9, 0, 0)), "nobody leaps nine metres")
	n.set_physics_process(false)
	n.global_position = _ground(here.x + 30.0, here.z)

	# --- down to a wreck
	var shore := Vector2.ZERO
	var isl: Dictionary = gen.world.islands[gen.island_index(gen.island_near(here))]
	for k in 64:
		for r in range(int(float(isl.radius) * 0.6), int(float(isl.radius) * 1.4), 6):
			var p := Vector2(isl.pos[0], isl.pos[1]) + Vector2.from_angle(k * TAU / 64.0) * r
			var h: float = gen.terrain.terrain.height(p.x, p.y)
			if shore == Vector2.ZERO and h < -3.5 and h > -7.0 and gen.terrain.terrain.water_at(p.x, p.y) < -0.3:
				shore = p
	var deep: float = -0.4 - gen.terrain.terrain.height(shore.x, shore.y)
	player.global_position = Vector3(shore.x + 20.0, 1.0, shore.y)
	gen.terrain.stand_on(shore)
	gen.get_node("Wrecks").list = [{"kind": "sloop", "long": 20.0, "livery": "pirate", "x": shore.x, "z": shore.y, "yaw": 0.0, "lean": 0.1, "trim": 0.0}]
	n.set_physics_process(true)
	n.global_position = Vector3(shore.x + 3.0, -1.6, shore.y)
	n.velocity = Vector3.ZERO
	n.breath = 100.0
	n.traits.bravery = 0.9
	n.coins = 10.0
	world.clock.minutes = floorf(world.clock.minutes / 1440.0) * 1440.0 + 720.0
	gen.order.Sink(5000.0)
	coins = gen.all_coins()
	check(own._dives(n), "a wreck %.1f m down, near their shore: they go for it" % deep)
	var low := 0.0
	for k in 1500:
		await wait(1)
		paused = false
		low = minf(low, n.global_position.y)
		if n.chore.is_empty():
			break
	check(low < -2.3, "down to her (%.1f m)" % -low)
	check(n.chore.is_empty() and n.coins > 10.0 and n.global_position.y > -2.4, "and up again with %d coins" % int(n.coins - 10.0))
	check(absf(gen.all_coins() - coins) < 1.0, "off the sea floor, out of nowhere not one")
	n.set_physics_process(false)
