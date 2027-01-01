extends "res://tests/test_base.gd"
## The REAL game scene (src/view/main.tscn), fully generated: a small start island (light tutorial) with a
## mentor and a brute, a first island in sight, your boat at the start dock, and the storm wall at the edge.

const WorldGen := preload("res://src/sim/worldgen.gd")
const Data := preload("res://src/sim/data.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var world: Node = root.get_node("World")
	var quests: Node = root.get_node("Quests")
	await wait(60)
	await settled()
	var start: Dictionary = gen.world.islands[0]
	check(start.get("id") == "start" and start.radius >= 260.0 and start.radius <= 330.0, "you start on a generated island a few minutes across (%.0f m across)" % (start.radius * 2.0))
	check(main.get_node_or_null("Mira") == null and main.get_node_or_null("StartIsland") == null, "no hand-made islands or cast in the real game")
	check(player.is_on_floor() and Vector2(player.global_position.x, player.global_position.z).length() < start.radius, "you stand on the start island (y=%.2f)" % player.global_position.y)
	var first: Dictionary = gen.world.islands[1]
	var gap: float = Vector2(first.pos[0], first.pos[1]).length() - first.radius - start.radius
	check(gap > 400.0 and gap < 1200.0, "the first island is in sight across the water (%.0f m of sea)" % gap)
	var mentor: Node = gen.get_node_or_null("StartMentor")
	var brute: Node = gen.get_node_or_null("StartBrute")
	check(mentor != null and brute != null, "the start island has a mentor and a brute")
	check(mentor.display_name == "Stranger" and brute.display_name == "Stranger", "you don't know their names yet")
	var ground_h: float = gen.terrain.terrain.height(brute._home.x, brute._home.z)
	check(ground_h > 0.3 and ground_h < 2.2, "the brute waits on a real beach, on the sand (ground %.1f m)" % ground_h)
	var where: String = mentor._stats.vars.brute_where
	var dist := int(Vector2(brute._home.x, brute._home.z).length())
	check(where.contains("beach") and where.contains("metres") and absi(int(where.split("about ")[1].split(" ")[0]) - dist) <= 10, "the mentor tells you where: \"%s\" (really %d m)" % [where, dist])
	var villagers: Array = get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.island == start.name and not n.id.begins_with("start_"))
	check(villagers.size() >= 6 and villagers.any(func(n: Node) -> bool: return n.role == "trader"), "the start village has people (%d), a trader among them" % villagers.size())
	check(mentor._stats.traits.kindness > 0.7 and brute._stats.traits.aggression > 0.8 and brute.dialogue.is_empty(), "the mentor is kind; the brute is rough and doesn't chat")
	var boat_dock := Vector2(boat.global_position.x, boat.global_position.z).distance_to(Vector2.ZERO)
	check(boat.moored and boat_dock < start.radius + 60.0, "your boat is tied up at the start dock (%.0f m out)" % boat_dock)
	check(world.visited == ["start"], "the map knows the start island")

	# Every dock sells boats: a ready one costs more than a built one and is moored clear of the planks.
	var errands: Node = root.get_node("Errands")
	var signs := get_nodes_in_group("interactable").filter(func(n: Node) -> bool: return n.get_meta("kind") == "boatshop" and n.get_meta("dock") == "StartDock")
	check(signs.size() == 1 and errands.ready_price("sloop") > int(preload("res://src/sim/order.gd").ship("sloop").price), "the start dock has a boat seller")
	var was: Array = [player.coins, player.ship_class, boat.global_transform]
	var old_boat: Node3D = boat
	player.coins = 100
	errands.buy_ready(signs[0], "sloop")
	check(player.coins == 100 and player.ship_class == was[1], "no coin, no ship")
	player.coins = 1000000
	errands.buy_ready(signs[0], "sloop")
	await wait(5)
	boat = load("res://src/view/fleet.gd").own(self)
	check(boat != old_boat and old_boat.ship_class == "boat" and old_boat.prize and old_boat.global_position.distance_to(was[2].origin) < 0.5, "your old boat lies where she lay, and is still yours")
	var dock: Node3D = signs[0].get_parent()
	var land: Vector3 = dock.get_meta("from")
	var head: Vector3 = dock.get_meta("to")
	var flat := Vector3(boat.global_position.x, 0, boat.global_position.z)
	var sloop_gap := flat.distance_to(Geometry3D.get_closest_point_to_segment(flat, land, head)) - float(dock.get_meta("width")) / 2.0 - float(preload("res://src/sim/order.gd").ship("sloop").length) * 0.125
	check(player.ship_class == "sloop" and player.coins == 1000000 - errands.ready_price("sloop") and boat.moored and sloop_gap > 0.0, "the sloop is yours, tied up %.1f m clear of the dock" % sloop_gap)
	root.get_node("Pause").get_tree().paused = false
	player.coins = was[0]
	load("res://src/view/fleet.gd").make_own(player, old_boat)
	boat.queue_free()
	boat = old_boat

	# Different seeds, different start islands.
	var config := Data.load_json("res://data/worldgen.json")
	var a := WorldGen.generate(11, config, true)
	var b := WorldGen.generate(12, config, true)
	check(a.islands[0].name != b.islands[0].name or a.islands[0].radius != b.islands[0].radius, "every new world starts on a different island")
	check(a.people[0].name != b.people[0].name or a.people[1].name != b.people[1].name, "...with different people")

	# Nothing over their heads until you find out: by talking (name) or by seeing what they do (traits).
	check(not mentor._label.text.contains(mentor.real_name) and not brute._label.text.contains(brute.real_name), "names don't show over people you haven't talked to (\"%s\" / \"%s\")" % [mentor._label.text, brute._label.text])
	brute.set_physics_process(false)
	brute.visible = true  # his beach is 200+ m from town on the real-scale island: the world had hidden him there
	brute.memory.now = maxf(brute.memory.now, 0.0)  # (frozen there, he never thought: no clock yet)
	var cam := player.get_viewport().get_camera_3d()
	var ahead := -cam.global_basis.z
	ahead = Vector3(ahead.x, 0, ahead.z).normalized()
	brute.global_position = Vector3(cam.global_position.x, player.global_position.y + 0.5, cam.global_position.z) - ahead * 4.0  # behind the camera: you don't see it
	brute._set_action("attack_player")
	brute._social_tick()
	check(not "rough" in brute.known, "what happens behind your back you don't see")
	brute.global_position = player.global_position + Vector3(0, 0.5, 0) + ahead * 6.0  # in front of the camera
	brute._social_tick()
	check("rough" in brute.known and not brute._label.text.contains("rough") and not brute._label.text.contains(brute.real_name), "seeing the brute attack tells you what he is like; nothing over his head does (\"%s\")" % brute._label.text)
	brute._stats["role"] = "fisher"
	brute.doing = "work"
	for i in 6:
		brute._social_tick()  # watching them work for a while...
	check(not "fisher" in brute.known, "...never tells you their job")
	brute.talked()
	check("fisher" in brute.known, "talking does: the job shows once they've told you")
	brute.known.erase("fisher")
	brute._set_action("idle")
	brute.global_position = Vector3(0, -50, 0)  # out of the way (frozen) until the fight below

	# The talk button: no walking up to press E. She says something; T lists her first; you pick her.
	var box: Node = get_first_node_in_group("dialogue_box")
	player.global_position = mentor.global_position + Vector3(7, 0.5, 0)
	for n: Node3D in get_nodes_in_group("npc"):  # (a villager strolling by in front of you is who T talks to, and rightly so)
		if n != mentor and n != brute and n.global_position.distance_to(player.global_position) < 14.0:
			n.global_position += Vector3(40, 1, 0)
	mentor.say_line("Feeling better? Come talk to me.")
	var press := InputEventAction.new()
	press.action = "type_message"
	press.pressed = true
	box._unhandled_input(press)
	check(box.is_open() and (box._npc == mentor or (not box._picker.is_empty() and box._picker[0] == mentor)), "T talks to the mentor: straight away (only one there or looked at) or first in 'who do you talk to?'")
	if not box._picker.is_empty():
		check(box.get_node("Box/Label").text.contains("Feeling better?"), "the list shows what they said")
		box._pick(0)
	check(mentor.display_name != "Stranger" and box.last_line.contains(mentor.real_name), "the mentor introduces themselves (%s)" % mentor.real_name)
	box.choose(0)  # "I'll get it back for you."
	box.close()
	quests.check_now()
	check(quests.state.get("start_trouble") == "active", "you promised: the first quest starts")
	var coins_before: int = player.coins
	brute.set_physics_process(true)
	brute.global_position = mentor.global_position + Vector3(4, 0.5, 0)  # in front of the mentor: she sees it
	for off: Vector3 in [Vector3(4, 0.5, 0), Vector3(-4, 0.5, 0), Vector3(0, 0.5, 4), Vector3(0, 0.5, -4), Vector3(3, 0.5, 3)]:  # (a house may stand in the way)
		brute.global_position = mentor.global_position + off
		if mentor.sees(brute.global_position):
			break
	brute.take_hit(9999, player.global_position, 0.0, "player")
	await wait(5)
	box.open(mentor)  # (you tell them)
	box.close()
	quests.check_now()
	check(quests.state.get("start_trouble") == "done" and player.coins >= coins_before + 30, "beating the brute finishes it and pays (%d coins)" % player.coins)

	# The storm wall: sail into it and it throws you back, battering the hull.
	var hull_before: float = boat.hull
	boat.global_position = Vector3(100450, boat.global_position.y, 0)
	boat.rotation.y = -PI / 2  # bow toward +X, into the storm
	boat.moored = false
	boat.driver = player
	Input.action_press("move_forward")
	await wait(300)
	Input.action_release("move_forward")
	boat.driver = null
	var r := Vector2(boat.global_position.x, boat.global_position.z).length()
	check(r < 100500.0 and boat.hull < hull_before, "the storm wall throws the boat back and damages it (r=%.0f, hull %d)" % [r, boat.hull])
