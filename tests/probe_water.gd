extends "res://tests/test_base.gd"
## NOT headless: a river, a lake, the shallows' sea floor, you swimming, and the loading screen.
## Godot --path . --script tests/probe_water.gd -- /abs/prefix   (saves prefix_<what>.png)


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var t: RefCounted = gen.terrain.terrain
	var prefix: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://water"
	var cam := Camera3D.new()
	cam.far = 6000.0
	main.add_child(cam)
	var river: Dictionary = {}
	var lake: Dictionary = {}
	for isl: Dictionary in gen.world.islands:
		for r: Dictionary in isl.get("rivers", []):
			if river.is_empty() or r.pts.size() > river.pts.size():
				river = r
		for l: Dictionary in isl.get("lakes", []):
			if lake.is_empty() or float(l.r) > float(lake.r):
				lake = l
	# A river from a hillside above it.
	var mid: Array = river.pts[river.pts.size() / 2]
	var nxt: Array = river.pts[river.pts.size() / 2 + 2]
	var along := (Vector2(nxt[0], nxt[1]) - Vector2(mid[0], mid[1])).normalized()
	var at := Vector2(mid[0], mid[1]) - along * 60.0 + along.orthogonal() * 25.0
	await _shot(gen, cam, Vector3(at.x, t.height(at.x, at.y) + 14.0, at.y), Vector3(mid[0], float(mid[2]), mid[1]) + Vector3(along.x, 0, along.y) * 40.0, prefix + "_river.png")
	# A lake from its shore.
	var lc := Vector2(lake.pos[0], lake.pos[1])
	var shore := lc + Vector2(1, 0.4).normalized() * float(lake.r) * 1.5
	await _shot(gen, cam, Vector3(shore.x, t.height(shore.x, shore.y) + 10.0, shore.y), Vector3(lc.x, float(lake.level), lc.y), prefix + "_lake.png")
	# A waterfall (the tallest), from below; a bridge in a town.
	var fall: Array = []
	for isl: Dictionary in gen.world.islands:
		for r: Dictionary in isl.get("rivers", []):
			for k in r.pts.size() - 1:
				if t.is_fall(r.pts[k], r.pts[k + 1]) and (fall.is_empty() or float(r.pts[k][2]) - float(r.pts[k + 1][2]) > float(fall[0][2]) - float(fall[1][2])):
					fall = [r.pts[k], r.pts[k + 1], r.pts[mini(k + 3, r.pts.size() - 1)]]
	if not fall.is_empty():
		var foot := Vector2(fall[1][0], fall[1][1])
		var on := (Vector2(fall[2][0], fall[2][1]) - foot).normalized()
		var fe := foot + on * 45.0 + on.orthogonal() * 12.0
		await _shot(gen, cam, Vector3(fe.x, t.height(fe.x, fe.y) + 6.0, fe.y), Vector3(foot.x, (float(fall[0][2]) + float(fall[1][2])) / 2.0, foot.y), prefix + "_fall.png")
	for b: Dictionary in gen.world.props:
		if b.type == "bridge":
			var bm := (Vector2(b.from[0], b.from[1]) + Vector2(b.to[0], b.to[1])) / 2.0
			var ba := (Vector2(b.to[0], b.to[1]) - Vector2(b.from[0], b.from[1])).normalized()
			var be := bm + ba.orthogonal() * 22.0 + ba * 6.0
			await _shot(gen, cam, Vector3(be.x, float(b.y) + 5.0, be.y), Vector3(bm.x, float(b.y) - 0.5, bm.y), prefix + "_bridge.png")
			break
	# The shallows off a beach, looking down through the water.
	var isl0: Dictionary = gen.world.islands[1]
	var c := Vector2(isl0.pos[0], isl0.pos[1])
	var beach := c
	for k in 200:
		var q := c + Vector2.RIGHT * float(isl0.radius) * (0.5 + k * 0.005)
		if t.height(q.x, q.y) < -0.5:
			beach = q
			break
	await _shot(gen, cam, Vector3(beach.x + 40, 9.0, beach.y + 20), Vector3(beach.x + 70, -3.0, beach.y), prefix + "_shallows.png")
	# You, swimming, with the game's own camera.
	cam.current = false
	player.global_position = Vector3(beach.x + 60, -1.7, beach.y)
	for c3: Camera3D in player.find_children("*", "Camera3D", true, false):
		c3.current = true
	Input.action_press("move_forward")
	await wait(120)
	_close_menus()
	await wait(10)
	print("swimming: %s, y %.2f" % [player.swimming, player.global_position.y])
	root.get_texture().get_image().save_png(prefix + "_swim.png")
	Input.action_press("dive")
	await wait(70)
	Input.action_release("dive")
	_close_menus()
	await wait(2)
	root.get_texture().get_image().save_png(prefix + "_dive.png")
	Input.action_release("move_forward")
	# The loading screen.
	root.get_node("Loading").step("Raising the mountains and digging the rivers", 0.55)
	await wait(3)
	root.get_texture().get_image().save_png(prefix + "_loading.png")
	root.get_node("Loading").done()


func _shot(gen: Node, cam: Camera3D, from: Vector3, to: Vector3, path: String) -> void:
	gen.terrain.stream_around(Vector2(to.x, to.z), 999)
	player.global_position = Vector3(to.x, gen.terrain.terrain.height(to.x, to.z) + 3.0, to.z) if gen.terrain.terrain.height(to.x, to.z) > 0.0 else Vector3(from.x, from.y, from.z)
	cam.current = true
	cam.global_position = from
	cam.look_at(to)
	await wait(50)
	_close_menus()
	await wait(10)
	root.get_texture().get_image().save_png(path)


func _close_menus() -> void:
	for m: Node in root.find_children("*", "CanvasLayer", true, false):
		if m.has_method("is_open") and m.has_method("close") and m.is_open():
			m.close()
	root.get_tree().paused = false
