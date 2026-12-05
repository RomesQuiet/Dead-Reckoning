extends "res://tests/test_base.gd"
## NOT headless (ADR-005 world order): a Marine base, a fortress, a shipyard, the order's ships at sea, the Fame page.
## Godot --path . --script tests/probe_order.gd -- /abs/prefix
var prefix := ""
var n := 0
var cam: Camera3D


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _snap(what: String) -> void:
	await wait(4)
	for _k in 3:  # (macOS barely draws a window that is hidden behind others: draw it ourselves)
		RenderingServer.force_draw()
	n += 1
	root.get_texture().get_image().save_png("%s_%02d_%s.png" % [prefix, n, what])
	print("SHOT ", what)


## Puts you and a camera near `at` (ground streamed), the camera `back` metres off along `dir`, `up` high, looking at it.
func _look(gen: Node, at: Vector3, dir: Vector2, back: float, up: float) -> void:
	player.global_position = at + Vector3(dir.x, 0, dir.y) * 25.0 + Vector3.UP * 3.0
	gen.terrain.stream_around(Vector2(at.x, at.z), 999)
	await wait(30)
	cam.global_position = at + Vector3(dir.x, 0, dir.y) * back + Vector3.UP * up
	cam.look_at(at + Vector3.UP * 4.0, Vector3.UP)
	cam.make_current()
	await wait(20)


func run() -> void:
	root.get_node("Settings").set_value("ai_quality", "off")
	OS.execute("pkill", ["-x", "llama-server"])
	Engine.max_fps = 30
	prefix = OS.get_cmdline_user_args()[0]
	var gen := main.get_node("Generated")
	await wait(120)
	cam = Camera3D.new()
	cam.far = 4000.0
	main.add_child(cam)
	var shown := {}
	for isl: Dictionary in gen.world.islands:
		for s: Dictionary in isl.get("sites", []):
			if shown.has(s.kind) or not s.kind in ["base", "fortress", "hq", "shipyard"]:
				continue
			shown[s.kind] = true
			var dir := Vector2(s.dir[0], s.dir[1]) if s.has("dir") else Vector2(1, 0)
			var at := Vector3(s.pos[0], float(s.y), s.pos[1])
			await _look(gen, at, dir.rotated(0.6), float(s.radius) * 2.2 + 30.0, float(s.radius) * 1.1 + 12.0)
			await _snap("%s_%s" % [s.kind, s.type])
	# the order's ships at sea, near a base island
	var spot := Vector3.ZERO
	for isl: Dictionary in gen.world.islands:
		if isl.get("sites", []).any(func(x: Dictionary) -> bool: return x.kind == "base"):
			spot = Vector3(isl.pos[0] + float(isl.radius) + 400.0, 0.0, isl.pos[1])
			break
	player.global_position = spot + Vector3.UP * 2.0
	gen.order_view.refresh(spot)
	await wait(30)
	var ships := get_nodes_in_group("order_ship")
	ships.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(spot) < b.global_position.distance_to(spot))
	for k in mini(2, ships.size()):
		var s: Node3D = ships[k]
		player.global_position = s.global_position + Vector3(60, 2, 60)
		cam.global_position = s.global_position + Vector3(70, 18, 55)
		cam.look_at(s.global_position + Vector3.UP * 5.0, Vector3.UP)
		cam.make_current()
		await wait(20)
		await _snap("ship_%s_%s" % [s.entry.kind, s.entry.ship])
	# the Fame page
	cam.current = false
	var pause: Node = root.get_node("Pause")
	pause.open()
	await wait(5)
	pause._page("reputation")
	await _snap("fame")
	pause._page("character")
	await _snap("character")
	pause.close()
