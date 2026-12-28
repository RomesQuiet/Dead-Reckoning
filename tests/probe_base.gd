extends "res://tests/test_base.gd"
## NOT headless: what the standing cost of a frame is made of in the biggest town (2026-12-28): the phases of a frame (steps, process, draw)
## with one thing after the other switched off, and who is worked on by the engine itself (internal processing).
## MINE=1 POPULATION_MAX=1000000 Godot --path . --script tests/probe_base.gd   (hidden.ps1)

var _ph := {}
var _t := 0
var _in := "rest"


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _phase(name: String) -> void:
	var t := Time.get_ticks_usec()
	_ph[_in] = float(_ph.get(_in, 0.0)) + (t - _t) / 1000.0
	_t = t
	_in = name


func _look(what: String, frames := 120) -> void:
	for k in 12:
		await process_frame
	_ph.clear()
	var a: Array = []
	var gpu := 0.0
	var steps := Engine.get_physics_frames()
	var last := Time.get_ticks_usec()
	for k in frames:
		await process_frame
		a.append((Time.get_ticks_usec() - last) / 1000.0)
		last = Time.get_ticks_usec()
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
	a.sort()
	steps = Engine.get_physics_frames() - steps
	print("BASE %-26s median %5.2f ms | a step %5.2f | process %5.2f | draw %5.2f (viewport %.2f) | gpu %5.2f | %d draws %dk" % [what, a[a.size() / 2], float(_ph.get("steps", 0.0)) / maxf(steps, 1), float(_ph.get("process", 0.0)) / frames, float(_ph.get("draw", 0.0)) / frames,
		RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()), gpu / frames, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000])


func _count(n: Node, into: Dictionary, test: Callable) -> void:
	if test.call(n):
		var s: Script = n.get_script()
		var key := n.get_class() + (" " + s.resource_path.get_file() if s else "")
		into[key] = int(into.get(key, 0)) + 1
	for c in n.get_children(true):
		_count(c, into, test)


func _top(d: Dictionary) -> String:
	var k := d.keys()
	k.sort_custom(func(a: String, b: String) -> bool: return d[a] > d[b])
	return ", ".join(k.slice(0, 14).map(func(x: String) -> String: return "%s %d" % [x, d[x]]))


func run() -> void:
	var settings: Node = root.get_node("Settings")
	var mine: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://settings.json"))
	settings.path = "user://probe_settings.json"
	for k: String in mine:
		if settings.values.has(k):
			settings.values[k] = mine[k]
	settings.values.vsync = "off"
	settings.apply()
	settings.apply_scene()
	var gen: Node = main.get_node("Generated")
	await wait(60)
	player.god = true
	var best: Dictionary = {}
	for isl: Dictionary in gen.world.islands:
		for t: Dictionary in isl.get("towns", []):
			if best.is_empty() or int(t.get("houses", 0)) > int(best.houses):
				best = t
	var p := Vector2(best.pos[0], best.pos[1])
	gen.terrain.stream_around(p, 999)
	player.global_position = Vector3(p.x, gen.terrain.terrain.height(p.x, p.y) + 1.0, p.y)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 30000:
		await process_frame
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	physics_frame.connect(_phase.bind("steps"))
	process_frame.connect(_phase.bind("process"))
	RenderingServer.frame_pre_draw.connect(_phase.bind("draw"))
	RenderingServer.frame_post_draw.connect(_phase.bind("rest"))
	for q: Array in [["engine works on (frame)", func(n: Node) -> bool: return n.is_processing_internal()], ["engine works on (step)", func(n: Node) -> bool: return n.is_physics_processing_internal()],
			["scripts (frame)", func(n: Node) -> bool: return n.is_processing()], ["scripts (step)", func(n: Node) -> bool: return n.is_physics_processing()], ["seen things", func(n: Node) -> bool: return n is VisualInstance3D and n.is_visible_in_tree()],
			["skeletons", func(n: Node) -> bool: return n is Skeleton3D and n.is_visible_in_tree()], ["viewports", func(n: Node) -> bool: return n is SubViewport]]:
		var d := {}
		_count(root, d, q[1])
		print("COUNT %s: %s" % [q[0], _top(d)])
	# whose are the things in the world? (by the nearest named part, and whether they are within their own range)
	var eye := root.get_camera_3d().global_position
	var by := {}
	var beyond := {}
	for n: Node in root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree():
			continue
		var up: Node = g
		while up.get_parent() and up.get_parent() != gen and up.get_parent() != main:
			up = up.get_parent()
		var key := str(up.name).rstrip("0123456789_@").left(14) + "/" + str(g.name).rstrip("0123456789_@").left(14)
		by[key] = int(by.get(key, 0)) + 1
		if g.visibility_range_end > 0.0 and g.global_position.distance_to(eye) > g.visibility_range_end + 15.0:
			beyond[key] = int(beyond.get(key, 0)) + 1
	print("COUNT owners: ", _top(by))
	print("COUNT beyond their range: ", beyond.values().reduce(func(a: int, b: int) -> int: return a + b, 0), " ", _top(beyond))
	await _look("as it is")
	await _look("as it is 2")
	var hide := func(what: String, list: Array) -> void:
		var was: Array = list.filter(func(n: Variant) -> bool: return is_instance_valid(n) and n.visible)
		for n: Node in was:
			n.visible = false
		await _look("no %s (%d)" % [what, was.size()])
		for n: Variant in was:
			if is_instance_valid(n):
				n.visible = true
	var far_ones: Array = root.find_children("*", "GeometryInstance3D", true, false).filter(func(g: GeometryInstance3D) -> bool: return g.is_visible_in_tree() and g.visibility_range_end > 0.0 and g.global_position.distance_to(eye) > g.visibility_range_end + 15.0)
	await hide.call("things beyond their range", far_ones)
	await hide.call("people", get_nodes_in_group("npc"))
	await hide.call("HUD", [main.get_node("HUD")])
	await hide.call("trees etc", root.find_children("*", "MultiMeshInstance3D", true, false))
	await hide.call("labels", root.find_children("*", "Label3D", true, false))
	var built: Array = []
	for c: Array in gen._built_cells.values():
		built.append_array(c)
	await hide.call("buildings", built)
	await _look("as it is 3")
	var sun: Light3D = gen.get_node("Sky").get("_sun")
	sun.shadow_enabled = false
	await _look("no sun shadow")
	sun.shadow_enabled = true
	await hide.call("lamps", root.find_children("*", "OmniLight3D", true, false) + root.find_children("*", "SpotLight3D", true, false))
	await hide.call("mirrors", root.find_children("*", "ReflectionProbe", true, false))
	var env: Environment = gen.get_node("Sky").get("_env")
	for fx: String in ["ssao_enabled", "volumetric_fog_enabled", "glow_enabled", "ssr_enabled"]:
		if env.get(fx):
			env.set(fx, false)
			await _look("no " + fx)
			env.set(fx, true)
	await _look("as it is 4")
	paused = true
	await _look("all paused")
	paused = false
