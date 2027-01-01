extends "res://tests/test_base.gd"
## Law 6 (ADR-023) at sea: the Marines fire their own batteries with a man at the gun, ships of different sides board each other, no
## gun goes off without a hand at it, the lookout stands at the masthead, a trader shoots back.

var gen: Node


func _init() -> void:
	OS.set_environment("SMALL_WORLD", "7")
	scene_path = "res://src/view/main.tscn"


func _balls() -> int:
	var n := 0
	for c: Node in gen.get_children() + main.get_children():
		if c.get_script() == load("res://src/view/cannonball.gd"):
			n += 1
	return n


func run() -> void:
	gen = main.get_node("Generated")
	var world: Node = root.get_node("World")
	var naval: Node = root.get_node("Naval")
	var life: Node = gen.get_node("ShipLife")
	await wait(60)
	player.god = true
	player.xp = 100000
	var pirate := {}
	var marine := {}
	for e: Dictionary in gen.order.Nearby(0.0, 0.0, 400000.0, world.clock.minutes):
		if e.kind == "pirate" and pirate.is_empty() and not e.corsair and int(e.members) >= 5:
			pirate = e
		elif e.kind == "marine" and marine.is_empty() and not e.corrupt and int(e.crew) >= 10:
			marine = e
	marine.mode = "patrol"
	var fleet: Node = gen.get_node("OrderShips")
	fleet.set_physics_process(false)
	for n: Node in get_nodes_in_group("order_ship") + get_nodes_in_group("boardable"):
		n.remove_from_group("boardable")
		n.remove_from_group("order_ship")
	var isl: Dictionary = gen.world.islands[0]
	var sea := Vector3(float(isl.pos[0]) + float(isl.radius) + 1100.0, -0.3, float(isl.pos[1]))
	player.global_position = boat.global_position + Vector3(2.2, 1, 0)
	player._toggle_boat()
	boat.moored = false
	boat.global_position = sea + Vector3(0, 0, 60)
	var ships := []
	for e: Dictionary in [marine, pirate]:
		var s: Node3D = load("res://src/view/order_ship.gd").new()
		s.key = ("m" if e.kind == "marine" else "p") + str(e.id)
		s.entry = e
		s.plan = {"kind": "moor", "pos": Vector2(sea.x + ships.size() * 34.0, sea.z), "dir": Vector2.UP}
		fleet.add_child(s)
		s._had_enough = true
		ships.append(s)
	player.bribed = {ships[0].key: 1e12, ships[1].key: 1e12}  # (neither wants anything of you)
	await wait(30)
	for s: Node3D in ships:
		life._crew(s)
	check(life.aboard(ships[0]).size() >= 3 and life.aboard(ships[1]).size() >= 3, "two ships with their crews (%d, %d)" % [life.aboard(ships[0]).size(), life.aboard(ships[1]).size()])

	# --- hands at the guns
	ships[0].set_physics_process(false)
	ships[1].set_physics_process(false)
	var all: int = life.hands_for_guns(ships[1])
	check(all > 0, "hands for %d guns" % all)
	var down: Array = life.crews[ships[1]].map(func(c: Dictionary) -> Node: return c.npc)
	for n: Node3D in down:
		n.given_up = true
	check(life.hands_for_guns(ships[1]) == 0, "nobody on his feet: no hands")
	var before := _balls()
	naval.fire(ships[1], ships[0], 5, false, 3)
	await wait(5)
	check(_balls() == before, "...and no gun goes off")
	for n: Node3D in down:
		n.given_up = false
	naval.fire(ships[1], ships[0], 5, false, 2)
	await wait(4)
	check(_balls() > before and life.crews[ships[1]].any(func(c: Dictionary) -> bool: return c.has("gun")), "with hands at them they do, and there are men at that side")
	await wait(120)

	# --- the lookout
	var c: Dictionary = life.crews[ships[0]][1]
	c.erase("on")
	c.high = 30.0
	world.clock.minutes = floorf(world.clock.minutes / 1440.0) * 1440.0 + 720.0
	ships[0]._foe = null
	await wait(3)
	check(c.npc.global_position.y > ships[0].global_position.y + 7.0, "the lookout is up the mast (%.1f m above the sea)" % (c.npc.global_position.y - ships[0].global_position.y))

	check(c.npc.has_meta("aloft"), "...and whoever calls him has him down it first")
	c.npc.kill("cannon")
	for k in 200:
		await wait(1)
		if not c.npc.has_meta("aloft"):
			break
	check(c.npc.global_position.y < ships[0].global_position.y + 7.0, "shot off it, he falls to the deck (%.1f m above the sea)" % (c.npc.global_position.y - ships[0].global_position.y))

	# --- over the rail: Marines and pirates
	var heads: int = gen.order.CrewMembers(int(pirate.id))
	var coins: float = gen.all_coins()
	ships[1].hull = ships[1].max_hull * 0.1
	ships[0]._foe = ships[1]
	check(life.boards(ships[0]) and not life.boards(ships[1]), "crippled under her lee: the Marines mean to board")
	life._raid_tick()
	check(not life.raid.is_empty() and life.raid.pirate == ships[0], "over the rail they go")
	await wait(60)
	check(life.raid.raiders.any(func(n: Node) -> bool: return is_instance_valid(n.foe) and n.foe in life.raid.defenders), "two crews on one deck")
	var key: String = ships[1].key
	var fell: Array = life.raid.defenders.duplicate()
	fell[-1].kill(str(life.raid.raiders[0].name))
	for n: Variant in fell:
		if is_instance_valid(n) and not n.out_of_it():
			n.give_up(life.raid.raiders[0])
	for k in 20:
		await wait(10)
		if life.raid.is_empty():
			break
	check(life.raid.is_empty() and not is_instance_valid(ships[1]), "the pirates have lost their ship (%s)" % key)
	var info: Dictionary = gen.order.CrewInfo(int(pirate.id))
	check(info.is_empty() or info.get("gone", true), "their crew is no more (%d men before)" % heads)
	check(get_nodes_in_group("boat").any(func(b: Node) -> bool: return b.prize and b.captor == ships[0]), "...and the Marines have a prize")
	check(absf(gen.all_coins() - coins) < 2.0, "every coin still there (%+.1f)" % (gen.all_coins() - coins))

	# --- the Marines' own battery
	player._toggle_boat()
	var cannon: Node3D = null
	var builder: Node3D = load("res://src/view/island_builder.gd").new()
	gen.add_child(builder)
	var floor_ := StaticBody3D.new()
	var col := CollisionShape3D.new()
	col.shape = BoxShape3D.new()
	col.shape.size = Vector3(40, 1, 40)
	floor_.add_child(col)
	floor_.collision_layer = 1
	gen.add_child(floor_)
	var at := sea + Vector3(400, 5.0, 0)
	floor_.global_position = at - Vector3.UP * 0.5
	builder.build([{"type": "cannon", "name": "OwnGun", "pos": [at.x, at.z], "y": at.y, "rot": 0.0}])
	await wait(3)
	cannon = builder.get_node("OwnGun")
	player.global_position = at + Vector3(5, 0.2, -5)
	var target: Node3D = load("res://src/view/pirate_ship.gd").new()
	target.crew_id = "x"
	target.crew_name = "the Test Gulls"
	gen.add_child(target)
	target.global_position = at + Vector3(4, -5.3, 80)
	target.hold_still(true)
	target.set_physics_process(false)
	var guns: Node = gen.get_node("Batteries")
	guns.set_process(false)
	guns.look_out(player)
	check(guns.crews.is_empty(), "no soldier there: the gun is silent")
	var man: Node3D = null
	man = load("res://src/view/npcs/character.tscn").instantiate()
	man.name = "Marine_own"
	man.stats = fleet.soldier("own", 0, Vector2(at.x - 6.0, at.z - 6.0), at.y, false)
	man.position = at + Vector3(-6, 0.2, -6)
	gen.add_child(man)
	man.faction = "navy"
	before = _balls()
	var fired := 0
	for k in 40:
		guns.look_out(player)
		await wait(15)
		if float(cannon.get_meta("ready_at", 0.0)) > 0.0:
			fired += 1
			break
	check(guns.crews.has(cannon) and guns.crews[cannon].npc == man, "a soldier runs to the gun")
	check(fired > 0 and man.global_position.distance_to(guns.breech(cannon)) < 2.2, "...stands at its breech, and fires it")
	var hull0: float = target.hull
	for k in 60:
		guns.look_out(player)
		await wait(15)
		cannon.set_meta("ready_at", 0.0)
		if not is_instance_valid(target) or target.hull < hull0:
			break
	check(not is_instance_valid(target) or target.hull < hull0, "the pirates are hit from the shore")
	man.kill("cannon")
	guns.look_out(player)
	check(not guns.crews.has(cannon), "the gunner dead: no man, no shot")
