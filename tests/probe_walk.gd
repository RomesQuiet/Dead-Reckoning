extends "res://tests/test_base.gd"
## Headless: a walk across the biggest town (5 m/s), every script's every call timed: which ones are slow, how often, and
## what everything costs a frame. Godot --headless --path . --script tests/probe_walk.gd   (OVER=ms, default 4)

var _p := {}
var _f := {}
var _sum := {}
var _slow := {}
var _over := 4000


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	if OS.get_environment("OVER") != "":
		_over = int(float(OS.get_environment("OVER")) * 1000.0)
	await wait(60)
	var gen: Node = main.get_node("Generated")
	var best: Dictionary = {}
	for isl: Dictionary in gen.world.islands:
		for t: Dictionary in isl.get("towns", []):
			if best.is_empty() or int(t.get("houses", 0)) > int(best.houses):
				best = t
	var mid := Vector2(best.pos[0], best.pos[1])
	var from := mid - Vector2(70.0, 0.0)
	gen.terrain.stream_around(from, 999)
	gen.stream_props(from, 100000)
	player.god = true
	player.global_position = Vector3(from.x, gen.terrain.terrain.height(from.x, from.y) + 1.5, from.y)
	await wait(120)
	_sum.clear()
	_slow.clear()
	var frames := 900
	for i in frames:
		var at := from + Vector2(i * 5.0 / 60.0, 0.0)
		player.global_position = Vector3(at.x, gen.terrain.terrain.height(at.x, at.y) + 0.1, at.y)
		await physics_frame
		_tick(root)
	var keys := _sum.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return _sum[a] > _sum[b])
	var total := 0.0
	for k: String in keys:
		total += _sum[k]
	print("WALK everything %.2f ms a frame" % (total / 1000.0 / frames))
	for k: String in keys.slice(0, 14):
		print("WALK %-34s %.3f ms a frame" % [k, _sum[k] / 1000.0 / frames])
	var s := _slow.keys()
	s.sort_custom(func(a: String, b: String) -> bool: return _slow[a][1] > _slow[b][1])
	for k: String in s:
		print("WALK slow %-34s %3d times, worst %.1f ms" % [k, _slow[k][0], _slow[k][1] / 1000.0])


func _tick(n: Node) -> void:
	for c in n.get_children():
		_tick(c)
	var s: Script = n.get_script()
	if s == null or n == self:
		return
	if n.is_physics_processing() and n.has_method("_physics_process"):
		n.set_physics_process(false)
		_f[n] = true
	if n.is_processing() and n.has_method("_process"):
		n.set_process(false)
		_p[n] = true
	for kind: Array in [[_f, "_physics_process"], [_p, "_process"]]:
		if kind[0].has(n) and is_instance_valid(n) and n.is_inside_tree():
			var t := Time.get_ticks_usec()
			n.call(kind[1], 1.0 / 60.0)
			var d := Time.get_ticks_usec() - t
			var key: String = s.resource_path.get_file() + (" physics" if kind[1] == "_physics_process" else "")
			_sum[key] = int(_sum.get(key, 0)) + d
			if d > _over:
				var was: Array = _slow.get(key, [0, 0])
				_slow[key] = [was[0] + 1, maxi(was[1], d)]
