extends "res://tests/test_base.gd"
## NOT headless: how different the kinds of island look. One island of each biome: a street, a house front close by, the wild, the
## ground at your feet, the shore. tests/hidden.ps1 -Line "--path . --resolution 960x540 --script tests/probe_diversity.gd -- /abs/prefix"
## BIOMES=desert,snowy SHOTS=street,house,wild,feet,shore,roofs HOUR=15 WEATHER=clear; prefix_<biome>_<shot>.png

var gen: Node
var t: RefCounted


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func env(name: String, other: String) -> String:
	return OS.get_environment(name) if OS.get_environment(name) != "" else other


func find(isl: Dictionary, ok: Callable) -> Vector2:
	var c := Vector2(isl.pos[0], isl.pos[1])
	for n in range(40, 2600):
		var p := c + Vector2.from_angle(n * 2.39996) * float(isl.radius) * 1.15 * sqrt(n / 2600.0)
		var h: float = t.height(p.x, p.y)
		var lean := Vector2(t.height(p.x + 2.0, p.y) - t.height(p.x - 2.0, p.y), t.height(p.x, p.y + 2.0) - t.height(p.x, p.y - 2.0)).length() / 4.0
		var far := INF
		for town: Dictionary in isl.towns:
			far = minf(far, p.distance_to(Vector2(town.pos[0], town.pos[1])) - float(town.radius) * 1.4)
		if ok.call(p, h, lean, far):
			return p
	return c


func run() -> void:
	gen = main.get_node("Generated")
	t = gen.terrain.terrain
	var prefix: String = OS.get_cmdline_user_args()[0]
	var want := env("BIOMES", "").split(",", false)
	var shots := env("SHOTS", "street,house,wild,feet,shore").split(",", false)
	(main.get_node("HUD") as CanvasLayer).visible = false
	var cam := Camera3D.new()
	cam.far = 8000.0
	cam.fov = 65.0
	main.add_child(cam)
	cam.make_current()
	player.set_physics_process(false)
	player._model.visible = false
	var done := {}
	for i in gen.world.islands.size():
		var isl: Dictionary = gen.world.islands[i]
		var b: String = isl.get("biome", "?") if i > 0 else "start"
		if done.has(b) or i == 0 and not "start" in want or isl.towns.is_empty() and not b in ["jungle", "swamp"] or not want.is_empty() and not b in want:
			continue
		done[b] = isl.get("culture", "?")
		main.get_node("HUD/CheatConsole").run("time %s; weather %s" % [env("HOUR", "15"), env("WEATHER", "clear")])
		var town: Dictionary = isl.towns[0] if not isl.towns.is_empty() else {"pos": isl.pos}
		var tp := Vector2(town.pos[0], town.pos[1])
		var wild := find(isl, func(_p: Vector2, h: float, lean: float, far: float) -> bool: return h > (5.0 if b != "snowy" else 2.6) and lean < 0.2 and far > 40.0)
		var shore := find(isl, func(_p: Vector2, h: float, lean: float, far: float) -> bool: return h > 0.3 and h < 1.4 and lean < 0.15 and far > 10.0)
		for s: String in shots:
			if isl.towns.is_empty() and s in ["street", "house", "roofs"]:
				continue
			var at := tp if s in ["street", "house", "roofs"] else (shore if s == "shore" else wild)
			player.global_position = Vector3(at.x, maxf(t.height(at.x, at.y), -0.4) + 1.0, at.y)
			gen.terrain.stream_around(at, 999)
			gen.stream_props(at, 100000)
			var from := Vector3(at.x, maxf(t.height(at.x, at.y), 0.0) + 1.7, at.y)
			var to := from + Vector3(20, -1.5, 8)
			if s in ["street", "house", "roofs"]:
				await wait(60)
				var hs: Array = get_nodes_in_group("building").filter(func(h: Node3D) -> bool: return h.has_meta("half") and str(h.name).begins_with("GenHouse") and Vector2(h.global_position.x, h.global_position.z).distance_to(tp) < 400.0)
				hs.sort_custom(func(x: Node3D, y: Node3D) -> bool: return Vector2(x.global_position.x, x.global_position.z).distance_squared_to(tp) < Vector2(y.global_position.x, y.global_position.z).distance_squared_to(tp))
				var h: Node3D = hs[mini(int(env("NTH", "2")), hs.size() - 1)]
				var half: Vector3 = h.get_meta("half")
				if s == "house":
					from = h.global_transform * Vector3(half.x * 0.7, 1.7, half.z + 6.5)
					to = h.global_transform * Vector3(-half.x * 0.15, 2.3, half.z)
				elif s == "street":
					from = h.global_transform * Vector3(half.x + 7.0, 1.7, half.z + 3.5)
					to = h.global_transform * Vector3(-half.x - 6.0, 2.2, half.z + 2.0)
				else:
					from = h.global_transform * Vector3(half.x + 16.0, half.y * 2.0 + 7.0, half.z + 16.0)
					to = h.global_transform * Vector3(-6.0, 2.0, -6.0)
				from.y = maxf(from.y, t.height(from.x, from.z) + 1.7)
			elif s == "feet":
				to = from + Vector3(2.2, -1.7, 1.0)
			elif s == "shore":
				var out := (at - Vector2(isl.pos[0], isl.pos[1])).normalized()
				to = from + Vector3(out.x + out.y * 0.8, -0.22, out.y - out.x * 0.8) * 14.0
			cam.global_position = from
			cam.look_at(to)
			player.global_position = from - (to - from).normalized() * 2.0
			await wait(int(env("SETTLE", "110")) + (170 if s in ["wild", "feet", "shore"] else 0))
			cam.make_current()
			root.get_texture().get_image().save_png("%s_%s_%s.png" % [prefix, b, s])
			print("SHOT ", b, " ", isl.get("culture", "?"), " ", s, " ", from)
	print("DONE ", done)
