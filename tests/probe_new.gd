extends "res://tests/test_base.gd"
## NOT headless: pictures of what makes places differ (1.8.0): landmarks, a town's trade things, a shipyard, people close by, birds,
## a room. Run it hidden: tests/hidden.ps1. Godot --path . --script tests/probe_new.gd -- /abs/prefix [shot,shot]

var out := ""
var only := ""
var cam := Camera3D.new()


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _wants(n: String) -> bool:
	return only == "" or n in only.split(",")


func _from(name: String, eye: Vector3, at: Vector3, frames := 90) -> void:
	cam.global_position = eye
	cam.look_at(at)
	cam.make_current()
	await wait(frames)
	paused = false
	RenderingServer.force_draw()
	root.get_texture().get_image().save_jpg("%s_%s.jpg" % [out, name], 0.85)
	print("shot ", name)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	only = args[1] if args.size() > 1 else ""
	var gen: Node = main.get_node("Generated")
	var g: RefCounted = gen.terrain.terrain
	main.add_child(cam)
	cam.fov = 60
	root.get_node("World").clock.minutes = 1440.0 + 10 * 60.0
	player.god = true
	player.set_physics_process(false)
	await wait(200)
	main.get_node("HUD").visible = false
	var town: Dictionary = gen.world.islands[0].towns[0]
	var mid := Vector2(town.pos[0], town.pos[1])
	player.global_position = Vector3(mid.x, g.height(mid.x, mid.y) + 1.0, mid.y)
	await wait(300)
	if _wants("town"):
		var racks: Array = get_nodes_in_group("prop").filter(func(n: Node3D) -> bool: return str(n.name).begins_with("Deco_") and not str(n.name).begins_with("Deco_deco") and n.is_inside_tree())
		racks.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position))
		print("trade things ", racks.slice(0, 6).map(func(n: Node3D) -> String: return str(n.name)))
		for k in mini(racks.size(), 2):
			var r: Node3D = racks[k * 3 if racks.size() > 3 else k]
			var side: Vector3 = r.get_parent().global_basis.z
			await _from("town%d" % k, r.global_position + side * 5.5 + r.global_basis.x * 2.2 + Vector3.UP * 2.0, r.global_position + Vector3.UP * 0.9)
	if _wants("square"):
		await _from("square", player.global_position + Vector3(13, 4.0, 13), player.global_position + Vector3.UP * 1.5)
	if _wants("people"):
		var folk: Array = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.is_physics_processing() and n.visible and n.has_model())
		folk.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position))
		for k in mini(folk.size(), 3):
			var n: Node3D = folk[k]
			await _from("person%d" % k, n.global_position - n.global_basis.z * 2.1 + Vector3.UP * 1.55 + n.global_basis.x * 0.5, n.global_position + Vector3.UP * 1.1, 30)
	if _wants("yard"):
		var yards := get_nodes_in_group("shipyard")
		if not yards.is_empty():
			var y: Node3D = yards[0]
			gen.terrain.stream_around(Vector2(y.global_position.x, y.global_position.z), 999)
			player.global_position = y.global_position + Vector3(0, 2, 0) - y.global_basis.z * 14.0
			await wait(240)
			await _from("yard", y.global_position + y.global_basis * Vector3(24, 9, -20), y.global_position + Vector3.UP * 3.0)
	var view: Node = gen.get_node("Places")
	var seen := {}
	for i in [0, 1, 2, 3, 4, 5]:
		if not _wants("places"):
			break
		var isl: Dictionary = gen.world.islands[i]
		player.global_position = Vector3(isl.pos[0], g.height(isl.pos[0], isl.pos[1]) + 30.0, isl.pos[1])
		for k in 300:
			await wait(1)
			if view.of.has(i) and not view.of[i].is_empty():
				break
		for p: Dictionary in view.of.get(i, []):
			if seen.has(p.kind) or seen.size() >= 9:
				continue
			seen[p.kind] = true
			gen.terrain.stream_around(Vector2(p.pos.x, p.pos.z), 30)
			player.global_position = p.pos + Vector3(-16, 1.0, 0)
			for k in 400:
				await wait(1)
				if view.up.has(p.id) and view.up[p.id].body != null:
					break
			var far: float = maxf(float(view.up[p.id].reach), 2.5) * 1.5 + 4.0 if view.up.has(p.id) else 10.0
			var eye: Vector3 = p.pos + Vector3(0.75, 0, 0.66) * far
			eye.y = maxf(g.height(eye.x, eye.z), p.pos.y) + 2.2 + far * 0.12
			await _from("place_%s" % p.kind, eye, p.pos + Vector3.UP * 1.6, 120)
