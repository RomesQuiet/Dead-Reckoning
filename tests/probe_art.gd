extends "res://tests/test_base.gd"
## NOT headless: the art pass (2026-12-14) seen from the ground: a street, a house, a beach, a meadow, a rocky slope,
## trees, a far island. Godot --path . --script tests/probe_art.gd -- /abs/prefix [hour] [only-shot-name]
## Saves prefix_<shot>.png. ART_ISLAND=n picks another island (default: the first generated one with a town).

var gen: Node
var t: RefCounted


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	gen = main.get_node("Generated")
	t = gen.terrain.terrain
	var args := OS.get_cmdline_user_args()
	var prefix: String = args[0] if args.size() > 0 else "user://art"
	var hour: String = args[1] if args.size() > 1 else "15"
	var only: String = args[2] if args.size() > 2 else ""
	main.get_node("HUD/CheatConsole").run("time " + hour + "; weather clear")
	var i := int(OS.get_environment("ART_ISLAND")) if OS.get_environment("ART_ISLAND") != "" else _town_island()
	var isl: Dictionary = gen.world.islands[i]
	var c := Vector2(isl.pos[0], isl.pos[1])
	var town: Dictionary = isl.towns[0]
	var tp := Vector2(town.pos[0], town.pos[1])
	var cam := Camera3D.new()
	cam.far = 8000.0
	cam.fov = 70.0
	main.add_child(cam)
	cam.current = true
	(main.get_node("HUD") as CanvasLayer).visible = false
	var shots := []
	# street: from the square toward the dock
	var dock_dir := (tp - c).normalized()
	shots.append(["street", tp + dock_dir * 6.0, tp - dock_dir * 30.0, 1.7])
	shots.append(["house", tp + dock_dir.orthogonal() * 22.0, tp + dock_dir.orthogonal() * 40.0, 1.7])
	var beach := _find(c, float(isl.radius), func(x: float, z: float, h: float, s: float) -> bool: return h > 0.3 and h < 1.6 and s < 0.15)
	var sea_dir := (beach - c).normalized()
	shots.append(["beach", beach - sea_dir * 6.0, beach + sea_dir * 30.0 + sea_dir.orthogonal() * 12.0, 1.6])
	var edge := _find(c, float(isl.radius) * 1.2, func(x: float, z: float, h: float, s: float) -> bool: return h > -0.15 and h < 0.25 and s < 0.12)
	var along := (edge - c).normalized().orthogonal()
	shots.append(["surf", edge - (edge - c).normalized() * 4.0, edge + along * 25.0 + (edge - c).normalized() * 6.0, 1.7])
	var meadow := _find(c, float(isl.radius) * 0.7, func(x: float, z: float, h: float, s: float) -> bool: return h > 6.0 and s < 0.12 and tp.distance_to(Vector2(x, z)) > 120.0)
	shots.append(["meadow", meadow, meadow + Vector2(40, 15), 1.7])
	var rocky := _find(c, float(isl.radius) * 0.8, func(x: float, z: float, h: float, s: float) -> bool: return h > 10.0 and s > 0.5 and s < 0.9)
	shots.append(["rocky", rocky + Vector2(-14, -10), rocky + Vector2(6, 4), 2.5])
	shots.append(["house2", tp, tp, 1.7])
	shots.append(["market", tp, tp, 1.7])
	shots.append(["rooftops", tp + dock_dir * 45.0 + dock_dir.orthogonal() * 20.0, tp - dock_dir * 10.0, 22.0])
	shots.append(["fountain", tp + dock_dir * 7.0 + dock_dir.orthogonal() * 3.0, tp, 1.7])
	var peak := c
	var top := -INF
	for n in 900:  # the highest ground on the island
		var a := float(n) * 2.399
		var p := c + Vector2(cos(a), sin(a)) * float(isl.radius) * sqrt(float(n) / 900.0)
		var hh: float = t.height(p.x, p.y)
		if hh > top:
			top = hh
			peak = p
	var away := (c - peak).normalized() if c.distance_to(peak) > 10.0 else Vector2(1, 0)
	shots.append(["mountain", peak + away * 500.0, peak, 2.0])
	shots.append(["mountain_near", peak + away * 250.0, peak, 2.0])
	shots.append(["vista", c + dock_dir * float(isl.radius) * 0.55, c - dock_dir * float(isl.radius) * 0.6, 45.0])
	shots.append(["far", c + dock_dir * (float(isl.radius) + 900.0), c, 30.0])
	shots.append(["low_sun", meadow + Vector2(-10, 5), meadow + Vector2(60, -10), 1.7])
	for s: Array in shots:
		if only != "" and not only.split(",").has(s[0]):
			continue
		var at: Vector2 = s[1]
		var look: Vector2 = s[2]
		if s[0] == "house" or s[0] == "house2":  # the front of the house nearest the square (or the 8th nearest)
			gen.stream_props(tp, 100000)
			await wait(30)
			var hs: Array = root.get_tree().get_nodes_in_group("building").filter(func(b: Node3D) -> bool: return b.has_meta("half"))
			hs.sort_custom(func(a: Node3D, b: Node3D) -> bool: return Vector2(a.global_position.x, a.global_position.z).distance_to(tp) < Vector2(b.global_position.x, b.global_position.z).distance_to(tp))
			if not hs.is_empty():
				var h: Node3D = hs[mini(0 if s[0] == "house" else 8, hs.size() - 1)]
				var front: Vector3 = h.global_transform * Vector3(-3.5, 1.7, 9.5)
				var aim: Vector3 = h.global_transform * Vector3(0, 2.5, 0)
				at = Vector2(front.x, front.z)
				look = Vector2(aim.x, aim.z)
		if s[0] == "market":  # in front of the stall nearest the square
			gen.stream_props(tp, 100000)
			await wait(30)
			var st: Array = gen.find_children("*Stall*", "Node3D", true, false).filter(func(b: Node3D) -> bool: return b.is_inside_tree())
			st.sort_custom(func(a: Node3D, b: Node3D) -> bool: return Vector2(a.global_position.x, a.global_position.z).distance_to(tp) < Vector2(b.global_position.x, b.global_position.z).distance_to(tp))
			if not st.is_empty():
				var sn: Node3D = st[0]
				var fr: Vector3 = sn.global_transform * Vector3(1.5, 1.6, 5.5)
				var am: Vector3 = sn.global_transform * Vector3(0, 1.0, 0)
				at = Vector2(fr.x, fr.z)
				look = Vector2(am.x, am.z)
		if s[0] == "low_sun":
			main.get_node("HUD/CheatConsole").run("time 18.6")
		var gy := maxf(t.height(at.x, at.y), -0.4)
		player.global_position = Vector3(at.x, gy + 1.0, at.y)
		gen.terrain.stream_around(at, 999)
		gen.stream_props(at, 100000)
		await wait(240)
		cam.global_position = Vector3(at.x, gy + float(s[3]), at.y)
		var ly := maxf(t.height(look.x, look.y), -0.4) + (1.2 if s[0] != "far" else 40.0)
		if String(s[0]).begins_with("mountain"):
			ly = maxf(t.height(look.x, look.y), -0.4) * 0.6
		cam.look_at(Vector3(look.x, ly, look.y))
		player.global_position = cam.global_position + (cam.global_position - Vector3(look.x, ly, look.y)).normalized() * 3.0
		await wait(60)
		_close_menus()
		await wait(4)
		RenderingServer.force_draw()
		root.get_texture().get_image().save_png(prefix + "_" + str(s[0]) + ".png")
		print("shot ", s[0], " at ", at)


func _town_island() -> int:
	for k in gen.world.islands.size():
		var isl: Dictionary = gen.world.islands[k]
		if k > 0 and isl.get("towns", []).size() > 0 and int(isl.towns[0].get("houses", 0)) > 12:
			return k
	return 0


## A spot on the island within `r` of `c` that `ok(x, z, height, slope)` accepts (slope = 1 - normal.y-ish).
func _find(c: Vector2, r: float, ok: Callable) -> Vector2:
	for n in 4000:
		var a := float(n) * 2.399
		var d := r * sqrt(float(n) / 4000.0)
		var p := c + Vector2(cos(a), sin(a)) * d
		var h: float = t.height(p.x, p.y)
		var dx: float = t.height(p.x + 2.0, p.y) - t.height(p.x - 2.0, p.y)
		var dz: float = t.height(p.x, p.y + 2.0) - t.height(p.x, p.y - 2.0)
		var s := Vector2(dx, dz).length() / 4.0
		if ok.call(p.x, p.y, h, s):
			return p
	return c


func _close_menus() -> void:
	for m: Node in root.find_children("*", "CanvasLayer", true, false):
		if m.has_method("is_open") and m.has_method("close") and m.is_open():
			m.close()
	root.get_tree().paused = false
