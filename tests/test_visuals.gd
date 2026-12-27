extends "res://tests/test_base.gd"
## People (src/bridge/PersonBridge.cs) on screen and in motion, and sound effects (Kenney, CC0).


func _anim(n: Node) -> String:
	return n._rig.playing()


## On their feet and going nowhere: one of the many ways of standing.
func _standing(n: Node) -> bool:
	var a := _anim(n)
	return a != "move" and not a.contains("jump") and not a.contains("punch") and n._rig.body.BoneAt("Head").y - n.global_position.y > 1.3


func run() -> void:
	await wait(5)
	check(player._rig != null, "player has a model")
	var awake_bare: Array = []
	var asleep_dressed: Array = []
	for npc in get_nodes_in_group("npc"):
		if npc.is_physics_processing() and npc._rig == null:
			awake_bare.append(npc.name)
		elif not npc.is_physics_processing() and npc.far_people_range > 0.0 and npc._rig != null and not npc.knocked_out:
			asleep_dressed.append(npc.name)  # world people frozen far away drop their 3D model (RAM: 2026-12-06)
	check(awake_bare.is_empty(), "everyone awake has a model %s" % str(awake_bare.slice(0, 4)))
	check(asleep_dressed.is_empty(), "world people frozen far away carry no model %s" % str(asleep_dressed.slice(0, 4)))
	var mira: Node = main.get_node("Mira")
	check(mira._rig != null and mira._rig.body.is_visible_in_tree() and not mira.get_node("Model/Body").visible, "Mira: a person shows, the old capsule is hidden")

	await remove_npcs(["Brawler"])
	var b: CharacterBody3D = main.get_node("Brawler")
	b.set_physics_process(false)
	b.global_position = Vector3(30, 0, 30)
	player.global_position = Vector3.ZERO
	await wait(20)
	check(_standing(player), "standing still = idle (%s)" % _anim(player))
	Input.action_press("move_forward")
	await wait(30)
	check(_anim(player) == "move", "moving = walk/run (%s)" % _anim(player))
	Input.action_release("move_forward")
	await wait(30)
	Input.action_press("attack")
	await wait(2)
	Input.action_release("attack")
	check(_anim(player) in ["punch_jab", "punch_cross", "melee_hook"], "attack = punch animation (%s)" % _anim(player))
	await wait(40)
	check(_standing(player), "after the punch, back to standing (%s)" % _anim(player))

	# Speed (2026-12-07): the tint is a second drawing of the whole body, so it is worn only while a flash shows.
	b.set_physics_process(true)
	b._set_action("idle")
	await wait(40)
	var worn := func() -> bool: return b._tinted
	player.global_position = b.global_position + Vector3(4, 0, 0)
	await wait(2)
	check(not worn.call(), "at rest nobody wears the tint layer")
	b._material.albedo_color = Color.RED
	b._wear_tint()
	check(worn.call(), "a flash puts it on")
	b.set_physics_process(false)
	b._material.albedo_color = b._color
	b._wear_tint()
	check(not worn.call(), "and it comes off again")
	# Speed: plain boxes of one material become one mesh; named pieces and lamps stay.
	var house := Node3D.new()
	root.add_child(house)
	var wood := StandardMaterial3D.new()
	for x in 3:
		var m := MeshInstance3D.new()
		m.mesh = BoxMesh.new()
		m.material_override = wood
		m.position.x = x * 2.0
		house.add_child(m)
	var lamp := preload("res://src/view/sky.gd").pane(house, Vector3.ONE, Vector3.ZERO, true)
	var builder: Node = load("res://src/view/island_builder.gd").new()
	builder.merge_boxes(house)
	builder.free()
	var boxes: Array = house.get_children().filter(func(m: Node) -> bool: return m != lamp)
	check(boxes.size() == 1 and is_instance_valid(lamp) and lamp.get_parent() == house, "3 wooden boxes become 1 mesh, the lamp stays (%d)" % boxes.size())
	if boxes.size() == 1:
		var box: AABB = boxes[0].mesh.get_aabb()
		check(box.position.is_equal_approx(Vector3(-0.5, -0.5, -0.5)) and box.size.is_equal_approx(Vector3(5, 1, 1)), "the merged mesh is where the boxes were %s" % str(box))
	house.free()

	# Knockout plays the fall; it stays down; getting up works.
	b.take_hit(999, Vector3.ZERO, 0.0)
	await wait(2)
	check(_anim(b).begins_with("death") and absf(b._model.rotation.z) < 0.1, "knocked out = fall animation, no capsule tip-over")
	b._get_up(Vector3(30, 0, 30))
	check(_anim(b) == "laytoidle", "getting up = stand-up animation")

	# Sounds: every file the game asks for exists, and playing one doesn't crash.
	var missing := []
	for s in ["footstep00", "footstep01", "footstep02", "footstep03", "chop", "dropLeather", "knifeSlice", "cloth1", "metalPot1", "creak1", "click_001"]:
		if not ResourceLoader.exists("res://assets/audio/kenney/%s.ogg" % s):
			missing.append(s)
	check(missing.is_empty(), "all sound files exist %s" % str(missing))
	var before := root.get_child_count()
	preload("res://src/view/sfx.gd").play(player, "punch")
	check(root.get_child_count() == before + 1, "a sound effect plays as its own node")
