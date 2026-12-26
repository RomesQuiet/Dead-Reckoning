extends "res://tests/test_base.gd"
## Marines and pirates who meet near you fight (2026-12-26): both turn on each other, balls fly, and what sinks is gone from
## the world's books while its crew swims ashore.




func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var world := root.get_node("World")
	await wait(20)
	var pirate := {}
	var marine := {}
	for e: Dictionary in gen.order.Nearby(0.0, 0.0, 400000.0, world.clock.minutes):
		if e.kind == "pirate" and pirate.is_empty() and not e.corsair and e.tier == "small":
			pirate = e
		elif e.kind == "marine" and marine.is_empty() and e.post == "lieutenant" and not e.corrupt:
			marine = e
	marine.mode = "patrol"
	var fleet: Node = gen.get_node("OrderShips")
	fleet.set_physics_process(false)
	for n: Node in get_nodes_in_group("order_ship"):
		n.queue_free()
	await wait(2)
	var far := Vector2(60000.0, 60000.0)
	var ships := []
	for e: Dictionary in [marine, pirate]:
		var s: Node3D = load("res://src/view/order_ship.gd").new()  # (not preloaded: it would compile before the autoloads exist)
		s.key = ("m" if e.kind == "marine" else "p") + str(e.id)
		s.entry = e
		s.plan = {"kind": "moor", "pos": far + Vector2(ships.size() * 160.0, 0.0), "dir": Vector2.UP}
		fleet.add_child(s)
		ships.append(s)
	await wait(200)
	check(ships[0]._foe == ships[1] and ships[1]._foe == ships[0] and ships[0].busy(), "a Marine ship and a pirate in sight of each other fight")
	var m0: float = ships[0].hull
	var p0: float = ships[1].hull
	var landed := 0
	for s: Node3D in ships:
		s.set_physics_process(false)
		s.set_meta("way", Vector3.ZERO)  # (they lie still: gunners aim where a ship will be)
	for k in 5:  # (a gunner's aim is not perfect: some of these miss)
		var was: float = ships[1].hull
		root.get_node("Naval").fire(ships[0], ships[1], 5, false, 3)
		await wait(120)
		landed += int(ships[1].hull < was)
	check(landed >= 2, "a ship's balls leave her own side and reach the other (%d of 5 broadsides)" % landed)
	for s: Node3D in ships:
		s.set_physics_process(true)
	await wait(900)
	var alive: Array = ships.filter(func(s: Variant) -> bool: return is_instance_valid(s) and not s.is_queued_for_deletion())
	check(alive.size() < 2 or ships[0].hull < m0 or ships[1].hull < p0, "their guns hit each other")
	if is_instance_valid(ships[1]) and not ships[1].is_queued_for_deletion():
		ships[1].hit(100000, false)
		await wait(3)
	var info: Dictionary = gen.order.CrewInfo(int(pirate.id))
	check(not info.is_empty() and info.ship == "" and int(info.members) > 0, "sunk by the Marines: the crew lives, without a ship (%d of them)" % int(info.get("members", 0)))
