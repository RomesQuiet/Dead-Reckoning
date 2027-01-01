extends "res://tests/test_base.gd"
## Ships (developer, 2026-12-13): the solid fits the hull; a destroyed ship sinks slowly with you still at her helm
## until the water takes you; a ship without a crew stays afloat and anyone can take her; names and bars sit high.

const Progression := preload("res://src/sim/progression.gd")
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

	# --- levels and bars over people and ships ---
	var who: Node3D = main.get_node("/root/Naval").hand(3, Vector3(5, 0, 5))
	await wait(5)
	who.power = 1.0
	check(who.level() == 1 and who.get_node_or_null("Tag") == null, "an ordinary person is level 1, nothing over them until you deal with them")
	player.xp = 100000
	check(who.level() == 1, "and stays level 1 however strong you grow")
	var before: int = player.xp
	who.take_hit(1, who.global_position + Vector3.RIGHT, 0.0, "player")
	await wait(2)
	check(who.get_node("Tag").visible, "hit them and their level and bar show")
	who.power = 240.0
	who.take_hit(100000, who.global_position + Vector3.RIGHT, 0.0, "player")
	await wait(5)
	check(who.knocked_out and player.xp - before == int(round(14 * Progression.worth(who.level(), Progression.level_for(before)))), "beating a level %d gives %d XP" % [who.level(), player.xp - before])
	who.queue_free()
	player.xp = 0
	await wait(2)

	# --- a destroyed ship sinks under you ---
	boat.global_position = Vector3(0, -0.3, -60)
	boat.reset_physics_interpolation()
	player.global_position = boat.global_position + Vector3(2.0, 1.0, 0)
	player._toggle_boat()
	check(player._boat == boat, "aboard")
	boat.take_damage(100000)
	await wait(60)
	check(boat.sinking > 0.5 and player._boat == boat, "destroyed: she starts down and you still hold the helm")
	var t := 0
	while player._boat != null and t < 60 * 60:
		await wait(30)
		t += 30
	check(player._boat == null and boat.sinking >= 0.0 and player.global_position.y < 0.0, "the water takes you off before she is gone (%.1f s)" % (t / 60.0))
	t = 0
	var there := boat.global_position
	while is_instance_valid(boat) and t < 60 * 60:
		await wait(30)
		t += 30
	var wrecks: Node = main.get_node("Generated/Wrecks")
	check(not is_instance_valid(boat) and get_nodes_in_group("boat").is_empty(), "she is gone for good: nobody tows her back")
	check(wrecks.list.size() == 1 and Vector2(wrecks.list[0].x - there.x, wrecks.list[0].z - there.z).length() < 12.0, "and lies on the floor where she went down")
	var saves: Node = root.get_node("SaveGame")
	saves.save_game(saves.slot_dir + "save_5.json")
	wrecks.list = []
	saves.load_game(saves.slot_dir + "save_5.json")
	await wait(5)
	check(get_nodes_in_group("boat").is_empty() and wrecks.list.size() == 1, "a save remembers both")
	boat = load("res://src/view/fleet.gd").make(self, "boat")  # (somebody sells you another)
	boat.global_position = Vector3(0, -0.3, -40)
	load("res://src/view/fleet.gd").make_own(player, boat)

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

	# --- anyone may take a drifting ship, and her people are saved with her ---
	player._toggle_boat()
	player.global_position = Vector3.ZERO
	var sailor: Node3D = Naval.hand(1, prize.global_position + Vector3.UP)
	var sleeper: Node3D = Naval.hand(2, prize.global_position + Vector3.UP)
	await wait(5)
	sleeper._knock_out()
	prize.souls = [[sleeper, Vector3(0, 2.0, 0)]]
	sleeper.set_meta("on_ship", true)
	sleeper.set_physics_process(false)
	sailor.global_position = prize.global_position + Vector3(1.0, 1.0, 0)
	prize.moored = false
	for i in 5:
		prize.look_for_hand(2.0)
	check(prize.hand == sailor, "a character beside a drifting ship takes her helm")
	var from: Vector3 = prize.global_position
	await wait(120)
	check(prize.global_position.distance_to(from) > 2.0 or prize.moored, "and sails her (%.1f m)" % prize.global_position.distance_to(from))
	var saved: Dictionary = prize.save_state()
	check(saved.get("souls", []).size() >= 1, "her people are in the save")
	sailor.queue_free()
	sleeper.queue_free()
	await wait(3)
	prize.load_state(JSON.parse_string(JSON.stringify(saved)))
	await wait(3)
	check(prize.souls.size() == saved.souls.size() and prize.souls.all(func(r: Array) -> bool: return is_instance_valid(r[0]) and r[0].global_position.distance_to(prize.global_position) < 20.0), "and they are back on her deck (%d)" % prize.souls.size())
	check(prize.souls.any(func(r: Array) -> bool: return r[0].knocked_out), "the senseless one still senseless")
	player.global_position = prize.global_position + Vector3(2.0, 1.0, 0)
	player._toggle_boat()
	check(player._boat == prize and prize.hand == null, "you can still take the helm from them")

	# --- a sunk prize is gone for good ---
	prize.take_damage(100000)
	t = 0
	while is_instance_valid(prize) and t < 60 * 80:
		await wait(30)
		t += 30
	check(not is_instance_valid(prize) and player._boat == null, "a sunk prize is gone, and you are in the water")
