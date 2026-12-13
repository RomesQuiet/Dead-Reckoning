extends "res://tests/test_base.gd"
## Ships (developer, 2026-12-13): the solid fits the hull; a destroyed ship sinks slowly with you still at her helm
## until the water takes you; a ship without a crew stays afloat and anyone can take her; names and bars sit high.

const ShipModel := preload("res://src/view/ship_model.gd")


func run() -> void:
	await remove_npcs([])
	var boat: Node3D = main.get_tree().get_first_node_in_group("boat")
	var shape: Shape3D = boat.get_node("CollisionShape3D").shape
	check(shape is ConvexPolygonShape3D, "your boat's solid is her hull's outline")

	var kind := "brig"
	var length := 30.0
	var bow := 0.0
	var mid := 0.0
	for p: Vector3 in ShipModel.hull_shape(kind, length).points:
		if p.z < -length * 0.49:
			bow = maxf(bow, absf(p.x))
		mid = maxf(mid, absf(p.x))
	check(bow < mid * 0.2 and absf(mid - length * 0.27 * 0.5) < 0.3, "sharp bow (%.2f m), full middle (%.2f m half beam)" % [bow, mid])

	var tag: Node3D = boat.get_node("Tag")
	check(tag.position.y > ShipModel.top(boat) + 1.0, "the name and bar stand above the masts (%.1f over %.1f)" % [tag.position.y, ShipModel.top(boat)])

	# --- a destroyed ship sinks under you ---
	boat.global_position = Vector3(0, -0.3, -60)
	boat.reset_physics_interpolation()
	player.global_position = boat.global_position + Vector3(2.0, 1.0, 0)
	player._toggle_boat()
	check(player._boat == boat, "aboard")
	var home: Transform3D = boat._start_transform
	boat.take_damage(100000)
	await wait(60)
	check(boat.sinking > 0.5 and player._boat == boat, "destroyed: she starts down and you still hold the helm")
	var t := 0
	while player._boat != null and t < 60 * 60:
		await wait(30)
		t += 30
	check(player._boat == null and boat.sinking >= 0.0 and player.global_position.y < 0.0, "the water takes you off before she is gone (%.1f s)" % (t / 60.0))
	t = 0
	while boat.sinking >= 0.0 and t < 60 * 60:
		await wait(30)
		t += 30
	check(boat.sinking < 0.0 and boat.global_position.distance_to(home.origin) < 1.0 and boat.hull == float(boat.stats.hull), "then she is salvaged back at the start")

	# --- a ship whose crew is gone stays, and is yours to take ---
	var Ship: GDScript = load("res://src/view/pirate_ship.gd")
	var ship: Node3D = Ship.new()
	ship.crew_id = "none"
	ship.home = Vector2(400, 400)
	boat.get_parent().add_child(ship)
	ship.global_position = Vector3(40, -0.3, -60)
	ship.set_physics_process(false)
	ship.hit(50, false)
	var Naval: Node = main.get_node("/root/Naval")
	var prize: Node3D = Naval.abandon(ship)
	await wait(10)
	check(prize != null and prize.prize and not is_instance_valid(ship), "the crewless ship stays on the water as a boat")
	check(prize.hull > 0.0 and prize.hull < float(prize.stats.hull) and prize.ship_class == "sloop", "with her class and her damage (%d of %d)" % [int(prize.hull), int(prize.stats.hull)])
	check(ShipModel.model_of(prize) != null and prize.get_node("CollisionShape3D").shape is ConvexPolygonShape3D, "her own hull and solid")
	boat.global_position = prize.global_position + Vector3(12, 0, 0)
	player.global_position = boat.global_position + Vector3(2.0, 1.0, 0)
	player._toggle_boat()
	check(Naval.take_over(player) and player._boat == prize, "E beside her and you take her helm")

	# --- a sunk prize is gone for good ---
	prize.take_damage(100000)
	t = 0
	while is_instance_valid(prize) and t < 60 * 80:
		await wait(30)
		t += 30
	check(not is_instance_valid(prize) and player._boat == null, "a sunk prize is gone, and you are in the water")
