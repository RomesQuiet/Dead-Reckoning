extends "res://tests/test_base.gd"
## Headless: exact script time per frame for every node that runs each frame (its _process / _physics_process
## is called by this probe, with a stopwatch round it). WHERE=city puts you in the biggest settlement first.
## Godot --headless --path . --script tests/probe_perf_who.gd

var _p := {}
var _f := {}
var _t := {}
var _a := {}  ## bytes .NET had to make for it (its rubbish stops the game later: probe_gc.gd)
var gc: RefCounted = load("res://src/bridge/LivingBridge.cs").new()
var _m := {}  ## the slowest single call per script (2026-12-17: hunting the 10 s stutter)


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	await wait(int(OS.get_environment("SETTLE")) if OS.get_environment("SETTLE") != "" else 120)
	if OS.get_environment("WHERE") == "city":
		var gen: Node = main.get_node("Generated")
		var best: Dictionary = {}
		for isl: Dictionary in gen.world.islands:
			for t: Dictionary in isl.get("towns", []):
				if best.is_empty() or int(t.get("houses", 0)) > int(best.houses):
					best = t
		var p := Vector3(best.pos[0], 0.0, best.pos[1])
		gen.terrain.stream_around(Vector2(p.x, p.z), 999)
		player.global_position = Vector3(p.x, gen.terrain.terrain.height(p.x, p.z) + 1.5, p.z)
		await wait(400)
	var frames := int(OS.get_environment("FRAMES")) if OS.get_environment("FRAMES") != "" else 300
	for i in frames:
		await physics_frame
		for n: Node in get_nodes_in_group("__x"):
			pass
		_tick(root)
	var keys := _t.keys()
	keys.sort_custom(func(a, b): return _t[a] > _t[b])
	var mk := _m.keys()
	mk.sort_custom(func(a, b): return _m[a] > _m[b])
	for k in mk.slice(0, 12):
		print("MAX %-50s %.1f ms" % [k, _m[k] / 1000.0])
	for k in keys.slice(0, 25):
		print("WHO %-50s %.3f ms/frame" % [k, _t[k] / 1000.0 / frames])
	var ak := _a.keys()
	ak.sort_custom(func(x, y): return _a[x] > _a[y])
	for k in ak.slice(0, 12):
		print("MAKES %-48s %.1f KB/frame" % [k, _a[k] / 1024.0 / frames])


func _tick(n: Node) -> void:
	for c in n.get_children():
		_tick(c)
	var s: Script = n.get_script()
	if s == null or n == self:
		return
	var key := s.resource_path.get_file()
	if n.is_physics_processing() and n.has_method("_physics_process"):
		n.set_physics_process(false)
		_f[n] = true
	if n.is_processing() and n.has_method("_process"):
		n.set_process(false)
		_p[n] = true
	var a: float = gc.Allocated()
	var t := Time.get_ticks_usec()
	if _f.has(n) and is_instance_valid(n) and n.is_inside_tree():
		n._physics_process(1.0 / 60.0)
		_t[key + " physics"] = _t.get(key + " physics", 0) + Time.get_ticks_usec() - t
		_a[key + " physics"] = _a.get(key + " physics", 0.0) + gc.Allocated() - a
		_m[key + " physics"] = maxi(_m.get(key + " physics", 0), Time.get_ticks_usec() - t)
	a = gc.Allocated()
	t = Time.get_ticks_usec()
	if _p.has(n) and is_instance_valid(n) and n.is_inside_tree():
		n._process(1.0 / 60.0)
		_t[key + " process"] = _t.get(key + " process", 0) + Time.get_ticks_usec() - t
		_a[key + " process"] = _a.get(key + " process", 0.0) + gc.Allocated() - a
		_m[key + " process"] = maxi(_m.get(key + " process", 0), Time.get_ticks_usec() - t)
