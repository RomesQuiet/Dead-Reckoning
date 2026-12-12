extends "res://tests/test_base.gd"
## People move with variety, hands talk while they speak, cloth gets the wind.

const BodyLife := preload("res://src/view/body_life.gd")
const Cloth := preload("res://src/view/cloth.gd")


func run() -> void:
	var life := BodyLife.new("Gen_1")
	var other := BodyLife.new("Gen_2")
	check(life.gait(1.5, false)[0] == "Walking_A" and life.gait(4.0, false)[0] == "Running_A" and life.gait(9.0, false)[0] == "Sprint", "walking, running and sprinting each have their own move")
	check(life.gait(2.0, false)[1] > life.gait(1.0, false)[1] and life.tempo() != other.tempo(), "feet keep pace with the ground, and no two people share a tempo")
	var seen: Array[String] = []
	for i in 400:
		var act := life.fidget(1.0, "work", "")
		if act != "":
			seen.append(act)
	var repeats := 0
	for i in range(1, seen.size()):
		repeats += 1 if seen[i] == seen[i - 1] else 0
	check(seen.size() > 10 and "Interact" in seen and "Fixing_Kneeling" in seen and repeats <= seen.size() / 8, "someone at work does different things (%d, %d in a row twice)" % [seen.size(), repeats])
	var model := Node3D.new()
	life.settle(model, 0.0, 0.0, 0.016)
	life.settle(model, PI / 2.0, 0.0, 0.016)
	check(model.rotation.y < -1.0, "they turn smoothly, not in one frame (%.2f rad behind)" % model.rotation.y)
	model.free()
	await wait(30)
	var npc: Node3D = get_first_node_in_group("npc")
	npc.set_physics_process(true)
	player.global_position = npc.global_position + Vector3(2.5, 0, 0)
	await wait(20)
	npc.say_line("A fair wind today.", 5.0)
	npc._animate()
	var rig: RefCounted = npc._rig
	if rig and npc.velocity.length() < 0.3:
		check(rig.player.current_animation == "Idle_Talking", "their hands move while they speak (%s)" % rig.player.current_animation)
		check(rig.look != null and rig.look.at.is_finite(), "and their head turns to you")
		rig.gesture("Interact")
		rig.loop("Walking_A")
		check(rig.player.current_animation == "Walk", "a small gesture is dropped the moment they set off")
		rig.once("Hit_A", 1.0)
		rig.loop("Walking_A")
		check(rig.player.current_animation == "Hit_Chest", "a blow still plays out")
	# pastimes: a seat taken is nobody else's, a chat is two who face each other, and their pose follows
	var people := get_nodes_in_group("npc")
	var one: Node3D = people[0]
	var two: Node3D = people[1]
	var bench := Node3D.new()
	main.add_child(bench)
	bench.global_position = one.global_position
	one.pastime.start_sit(one, bench, 20.0)
	check(one.pastime.there(one) and one.pastime.pose(one).begins_with("Sit") and not two.pastime._free_seat(bench), "they sit on a bench, and the place is taken")
	one.pastime.stop()
	check(two.pastime._free_seat(bench), "getting up frees it")
	one.pastime.start_chat(one, two, 10.0)
	check(two.pastime.partner == one and one.pastime.spot.distance_to(two.pastime.spot) > 1.0 and one.pastime.spot.distance_to(two.pastime.spot) < 1.6, "two stop for a chat, a pace apart")
	check(one.pastime.pose(one) != two.pastime.pose(two), "one talks while the other listens")
	one.pastime.think(one, 0.5, false, 12.0)
	check(one.pastime.kind == "", "something more pressing ends it")
	two.pastime.stop()
	bench.queue_free()
	one.produces = "timber"
	one.doing = "work"
	one._set_action("idle")
	check(one._in_hand() == "axe", "at work they carry the tool of their trade")
	one.doing = "stroll"
	check(one._in_hand() == "", "and put it away after")

	var flag := Cloth.material(Cloth.FLAG)
	var banner := Cloth.striped(Color.BLUE, Color.WHITE)
	Cloth.blow(Vector2(0.3, -0.7))
	check(flag.get_shader_parameter("wind") == Vector2(0.3, -0.7) and banner.get_shader_parameter("wind") == Vector2(0.3, -0.7), "every piece of cloth gets the wind")
	check(player._model.find_child("Cape", true, false) == null, "no capes (developer, 2026-12-12)")
