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
	await _look("as it is")
	var env: Environment = gen.get_node("Sky").get("_env")
	var offs: Array = [
		["HUD", main.get_node("HUD")], ["Mirrors", gen.get_node_or_null("Mirrors")], ["Grass", gen.get_node_or_null("Grass")], ["Terrain", gen.get_node_or_null("Terrain")], ["Birds", gen.get_node_or_null("Birds")], ["Impostors", gen.get_node_or_null("Impostors")], ["Ambience", gen.get_node_or_null("Ambience")], ["Places", gen.get_node_or_null("Places")], ["Traffic", gen.get_node_or_null("Traffic")]]
	for o: Array in offs:
		if o[1] != null and "visible" in o[1]:
			o[1].visible = false
			await _look("no " + o[0])
			o[1].visible = true
	for n: Node in root.find_children("*", "ReflectionProbe", true, false):
		n.visible = false
	await _look("no reflection probes")
	var sun: Light3D = gen.get_node("Sky").get("sun")
	if sun:
		sun.shadow_enabled = false
		await _look("no sun shadow")
		sun.shadow_enabled = true
	for fx: String in ["ssao_enabled", "volumetric_fog_enabled", "glow_enabled", "ssr_enabled"]:
		if env and env.get(fx):
			env.set(fx, false)
			await _look("no " + fx)
			env.set(fx, true)
	var folk := get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.visible)
	for n: Node in folk:
		n.visible = false
	await _look("people unseen (%d)" % folk.size())
	for n: Node in folk:
		n.visible = true
	await _look("as it is, again")
	var held: Array = []
	for n: Node in folk:
		if n.is_physics_processing():
			n.set_physics_process(false)
			held.append(n)
	await _look("people held still (%d)" % held.size())
	for n: Node in held:
		n.set_physics_process(true)
	for name: String in ["PeopleStage"]:
		for n: Node in root.find_children("*", name, true, false):
			n.set_process(false)
			await _look("no " + name)
			n.set_process(true)
	paused = true
	await _look("all paused")
	paused = false
	await _look("as it is, at the end")
