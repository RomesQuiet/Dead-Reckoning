extends "res://tests/test_base.gd"
## NPCs climbing real houses and cliffs: how many can be climbed, does it work, and (windowed) pictures.
## Godot --path . --script tests/probe_scaling.gd [-- /abs/prefix]   (SMALL_WORLD=7)


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	await wait(200)
	root.get_node("Pause").close()
	player.god = true
	var who: CharacterBody3D = null
	for n: Node in root.get_tree().get_nodes_in_group("npc"):
		if n is CharacterBody3D and n.is_physics_processing() and not n.pastime.seated and n.global_position.distance_to(player.global_position) < 60.0:
			who = n
			break
	if who == null:
		print("nobody here")
		return
	var ways := []
	var ok := 0
	var all := 0
	for b: Node3D in root.get_tree().get_nodes_in_group("building"):
		if b.global_position.distance_to(player.global_position) > 90.0:
			continue
		all += 1
		var found := false
		for k in 8:
			var d := Vector3.FORWARD.rotated(Vector3.UP, k * PI / 4.0 + b.global_rotation.y)
			var from := b.global_position - d * 14.0
			var foot := Vector3(from.x, gen.terrain.terrain.height(from.x, from.z), from.z)
			var hit: Dictionary = who.scaling._ray(foot + Vector3.UP, foot + Vector3.UP + d * 14.0)
			if hit.is_empty():
				continue
			foot = hit.position - d * 0.7
			foot.y = gen.terrain.terrain.height(foot.x, foot.z)
			var way: Array = who.scaling.plan(foot, d, 1.2, 14.0)
			if not way.is_empty():
				found = true
				ways.append([way, foot, d])
		ok += int(found)
	print("HOUSES %d of %d can be climbed" % [ok, all])
	ways.sort_custom(func(a: Array, b: Array) -> bool: return a[0].size() > b[0].size())
	var done := 0
	var worst := 0.0
	var tries: int = mini(8, ways.size())
	for i in tries:
		var w: Array = ways[i * ways.size() / tries]
		who.set_physics_process(true)
		who.global_position = w[1]
		player.global_position = w[1] + (w[2] as Vector3).cross(Vector3.UP) * 6.0 - w[2] * 2.0 + Vector3.UP * 0.3
		who._stagger_left = 0.0
		who.scaling._begin(w[0], false)
		var last := who.global_position
		var shot := false
		for k in 900:
			who._stagger_left = 0.0
			await physics_frame
			worst = maxf(worst, who.global_position.distance_to(last))
			last = who.global_position
			if not shot and OS.get_cmdline_user_args().size() > 0 and who.scaling._i == w[0].size() / 2:
				shot = true
				var cam := Camera3D.new()
				main.add_child(cam)
				var side: Vector3 = (w[2] as Vector3).cross(Vector3.UP)
				cam.global_position = who.global_position - w[2] * 3.0 + side * 2.4 + Vector3.UP * 1.0
				cam.look_at(who.global_position + Vector3.UP * 0.9)
				cam.current = true
				await wait(6)
				RenderingServer.force_draw()
				root.get_texture().get_image().save_png("%s_%d.png" % [OS.get_cmdline_user_args()[0], i])
				cam.queue_free()
			if not who.scaling.active:
				break
		await wait(20)
		var up: float = (w[0][-1][0] as Vector3).y
		var there := absf(who.global_position.y - up) < 0.6
		done += int(there)
		print("  climb %d: %d holds, %.1f m, %s" % [i, w[0].size(), up - w[1].y, "on top" if there else "ended %.1f m below" % (up - who.global_position.y)])
	print("CLIMBED %d of %d, at most %.2f m a step" % [done, tries, worst])
