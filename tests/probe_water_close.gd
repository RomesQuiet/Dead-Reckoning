extends "res://tests/test_base.gd"
## NOT headless: the water things that need a close look: under the sea, a wet person dripping, a sea over your rail.
## Godot --path . --script tests/probe_water_close.gd -- /abs/prefix   (saves prefix_<what>.png)

const Waves := preload("res://src/sim/waves.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var t: RefCounted = gen.terrain.terrain
	var prefix: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://close"
	var isl: Dictionary = gen.world.islands[1]
	var c := Vector2(isl.pos[0], isl.pos[1])
	var beach := c
	for k in 300:
		var q := c + Vector2.RIGHT * float(isl.radius) * (0.5 + k * 0.005)
		if t.height(q.x, q.y) < -0.5:
			beach = q
			break
	var cam := Camera3D.new()
	cam.far = 3000.0
	main.add_child(cam)
	# 1. Under the sea, 6 m down off the beach, looking along the sea floor.
	Waves.locked_state = 0.6
	var sea := Vector3(beach.x + 90.0, -1.7, beach.y)
	for k in 60:  # somewhere 7-12 m deep
		var floor_y: float = t.height(beach.x + 20.0 + k * 10.0, beach.y)
		if floor_y < -7.0:
			sea = Vector3(beach.x + 20.0 + k * 10.0, -1.7, beach.y)
			break
	var bottom: float = t.height(sea.x, sea.z)
	print("under the sea: floor %.1f m" % bottom)
	player.global_position = sea
	await wait(30)
	cam.current = true
	cam.global_position = Vector3(sea.x, lerpf(-0.4, bottom, 0.45), sea.z)
	cam.look_at(Vector3(sea.x - 14.0, bottom, sea.z + 4.0))
	await wait(40)
	_close_menus()
	await wait(4)
	var fx := root.find_children("*", "CanvasLayer", true, false).filter(func(n): return n.is_in_group("post_fx"))
	print("under: %s" % (fx[0].under if fx.size() > 0 else "no post_fx"))
	root.get_texture().get_image().save_png(prefix + "_under.png")
	# Looking up at the surface from below.
	cam.look_at(cam.global_position + Vector3(4, 10, 0))
	await wait(6)
	root.get_texture().get_image().save_png(prefix + "_under_up.png")
	# 2. A wet person on the sand, dripping.
	var sand := beach - Vector2(10.0, 0.0)
	var ground: float = t.height(sand.x, sand.y)
	player.global_position = Vector3(sand.x, ground + 0.3, sand.y)
	player.velocity = Vector3.ZERO
	player.set_meta("wet", 1.0)
	await wait(40)
	var p: Vector3 = player.global_position
	var face: Vector3 = player._model.global_basis.z
	face = Vector3(face.x, 0, face.z).normalized()
	cam.global_position = p + face * 2.6 + Vector3(0, 1.4, 0)
	cam.look_at(p + Vector3(0, 1.0, 0))
	await wait(30)
	_close_menus()
	await wait(4)
	print("wet: %.2f drips: %s" % [float(player.get_meta("wet", 0.0)), player.get_node_or_null("Drips") != null])
	root.get_texture().get_image().save_png(prefix + "_wet.png")
	# 3. Your boat in a storm, you on deck: a sea comes over the rail.
	var boat: Node3D = root.get_tree().get_first_node_in_group("boat")
	var life: Node = gen.get_node_or_null("WaterLife")
	if boat and life:
		Waves.locked_state = 6.0
		var out := Vector3(beach.x + 800.0, boat.global_position.y, beach.y)
		boat.moored = false
		boat.global_position = out
		player.global_position = out + Vector3(0, 1.5, 0)
		player._toggle_boat()
		await wait(60)
		var start: int = life.washes
		var shot := false
		for k in 900:
			await wait(1)
			if life.washes > start and not shot:
				await wait(6)
				cam.global_position = boat.global_position + boat.global_basis.x * 9.0 + Vector3(0, 5.0, 0)
				cam.look_at(boat.global_position)
				_close_menus()
				await wait(2)
				root.get_texture().get_image().save_png(prefix + "_wash.png")
				shot = true
				break
		print("washes: %d deck_wet %.2f" % [life.washes - start, life.deck_wet])
		if not shot:
			cam.global_position = boat.global_position + boat.global_basis.x * 9.0 + Vector3(0, 5.0, 0)
			cam.look_at(boat.global_position)
			await wait(4)
			root.get_texture().get_image().save_png(prefix + "_wash.png")
	Waves.locked_state = -1.0


func _close_menus() -> void:
	for m: Node in root.find_children("*", "CanvasLayer", true, false):
		if m.has_method("is_open") and m.has_method("close") and m.is_open():
			m.close()
	root.get_tree().paused = false
