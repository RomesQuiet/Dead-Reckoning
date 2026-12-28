extends "res://tests/test_base.gd"
## NOT headless: what one side of the mirrors' picture (src/view/mirrors.gd) costs in the biggest town, with one group after the other left
## out of it. POPULATION_MAX=1000000 Godot --path . --script tests/probe_mirror.gd   (hidden.ps1)


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var settings: Node = root.get_node("Settings")
	settings.path = "user://probe_settings.json"
	settings.values.vsync = "off"
	settings.apply()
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
	while Time.get_ticks_msec() - t0 < 25000:
		await process_frame
	var mir: Node = null
	for c: Node in gen.get_node("Sky").get_children():
		if "_probes" in c:
			mir = c
	print("MIRROR node ", mir, gen.get_node("Sky").get_children())
	if mir == null:
		mir = load("res://src/view/mirrors.gd").new()
		gen.get_node("Sky").add_child(mir)
	mir.set_process(false)
	var all := root.find_children("*", "GeometryInstance3D", true, false)
	var ways := {"nothing": func(_g: Node) -> bool: return false,
		"ground": func(g: Node) -> bool: return (g.layers & 4) != 0 and _under(g, "Terrain") and g is MeshInstance3D,
		"far trees": func(g: Node) -> bool: return str(g.name).begins_with("Impostors"),
		"near trees": func(g: Node) -> bool: return g is MultiMeshInstance3D and not str(g.name).begins_with("Impostors"),
		"sea": func(g: Node) -> bool: return g.name in ["Water", "FarSea"],
		"houses": func(g: Node) -> bool: return g.name == "Mirrored",
		"all of them": func(g: Node) -> bool: return (g.layers & 4) != 0 or g.name == "Mirrored"}
	var got := {}
	for turn in 8:  # all ways in turns
		for name: String in ways:
			var was := {}
			for g: Variant in all:
				if is_instance_valid(g) and ways[name].call(g):
					was[g] = g.layers
					g.layers = g.layers | 512
			for k in 10:
				await process_frame
			var pr: ReflectionProbe = mir._probes[0]
			pr.cull_mask = 512
			pr.visible = true
			pr.global_position = player.global_position + Vector3.UP * (1.6 + 0.01 * (turn % 2))
			var worst := 0.0
			var sum := 0.0
			var last := Time.get_ticks_usec()
			for k in 10:
				await process_frame
				var ms := (Time.get_ticks_usec() - last) / 1000.0
				last = Time.get_ticks_usec()
				worst = maxf(worst, ms)
				sum += ms
			got.get_or_add(name, []).append([worst, sum])
			for g: Variant in was:
				if is_instance_valid(g):
					g.layers = was[g]
	for name: String in got:
		var a: Array = got[name].map(func(x: Array) -> float: return x[0])
		var b: Array = got[name].map(func(x: Array) -> float: return x[1])
		a.sort()
		b.sort()
		print("MIRROR %-16s worst frame: middle %.1f, all %s | ten frames together: middle %.0f ms" % [name, a[a.size() / 2], a.map(func(x: float) -> float: return snappedf(x, 0.1)), b[b.size() / 2]])


func _under(n: Node, what: String) -> bool:
	while n:
		if str(n.name).begins_with(what):
			return true
		n = n.get_parent()
	return false
