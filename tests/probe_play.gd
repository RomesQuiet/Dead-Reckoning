extends "res://tests/test_base.gd"
## NOT headless: what YOU see, through the game's own camera, in the real start world: ashore, on the dock, at the helm,
## on deck, swimming, by a big ship, indoors; "city" = the square and a street of the biggest town (only when named). (Run it hidden: tests/hidden.ps1; SMALL_WORLD=2 loads in seconds.)
## Godot --path . --script tests/probe_play.gd -- /abs/prefix [shot,shot]      (PLAY_HOUR=15)

var out := ""
var only := ""


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _shot(name: String, frames := 40) -> void:
	await wait(frames)
	for ui: Node in [root.get_node_or_null("Pause")]:
		if ui and paused:
			paused = false
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png("%s_%s.png" % [out, name])
	print("shot ", name)


func _wants(name: String) -> bool:
	return only == "" or name in only.split(",")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	only = args[1] if args.size() > 1 else ""
	var gen: Node = main.get_node("Generated")
	var hour := OS.get_environment("PLAY_HOUR") if OS.get_environment("PLAY_HOUR") != "" else "15"
	main.get_node("HUD/CheatConsole").run("time " + hour + "; weather clear")
	await wait(240)
	if _wants("ashore"):
		await _shot("ashore")
	if _wants("indoors"):
		var homes: Array = get_nodes_in_group("building").filter(func(b: Node3D) -> bool: return b.has_meta("half"))
		homes.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position))
		if not homes.is_empty():
			var was: Vector3 = player.global_position
			player.global_position = homes[0].global_transform * Vector3(0, 0.3, 1.2)
			await _shot("indoors", 90)
			player.global_position = was
			await wait(30)
	if "city" in only.split(","):
		var big: Dictionary = {}
		for isl: Dictionary in gen.world.islands:
			for t: Dictionary in isl.towns:
				if big.is_empty() or int(t.get("houses", 0)) > int(big.get("houses", 0)):
					big = t
		var at := Vector2(big.pos[0], big.pos[1])
		player.global_position = Vector3(at.x, float(big.height) + 1.0, at.y)
		gen.terrain.stand_on(at)
		print("city: ", big.name, ", ", big.houses, " houses")
		await _shot("city", 900)
		var streets: Array = gen.world.props.filter(func(p: Dictionary) -> bool: return p.type == "path" and p.has("from") and Vector2(p.from[0], p.from[1]).distance_to(at) < 70.0 and Vector2(p.from[0], p.from[1]).distance_to(Vector2(p.to[0], p.to[1])) > 12.0)
		for k in mini(3, streets.size()):
			var st: Dictionary = streets[k * maxi(streets.size() / 3, 1) % streets.size()]
			var f := Vector2(st.from[0], st.from[1])
			var t := Vector2(st.to[0], st.to[1])
			if f.distance_to(at) > t.distance_to(at):  # outward from the square
				var o := f
				f = t
				t = o
			player.global_position = Vector3(f.x, gen.terrain.terrain.height(f.x, f.y) + 0.6, f.y)
			player.look_toward(Vector3(t.x, player.global_position.y, t.y))
			await _shot("city_%d" % k, 420)
		return
	var dock: Node3D = get_nodes_in_group("dock")[0]
	var a: Vector3 = dock.get_meta("from")
	var b: Vector3 = dock.get_meta("to")
	if _wants("dock"):
		player.global_position = a.lerp(b, 0.35) + Vector3.UP * 0.6
		player._yaw = atan2(-(b - a).x, -(b - a).z)
		player._apply_camera_rotation()
		await _shot("dock", 90)
	player.global_position = boat.global_position + Vector3(2.2, 1, 0)
	player._toggle_boat()
	boat.moored = false
	boat.global_position += (b - a).normalized() * 60.0
	await wait(60)
	Input.action_press("move_forward")
	if _wants("helm"):
		await _shot("helm", 240)
	Input.action_release("move_forward")
	if _wants("deck"):
		player.leave_helm()
		var gun: Dictionary = boat.deck.guns[0]
		player.position = boat.deck.clamp_to_deck(gun.at + Vector3(0.5, 0, 0.2))
		await _shot("deck", 40)
		player.take_helm()
	if _wants("ship"):
		var ships: Array = get_nodes_in_group("boardable").filter(func(s: Node3D) -> bool: return s.is_inside_tree())
		ships.sort_custom(func(p: Node3D, q: Node3D) -> bool: return p.global_position.distance_to(boat.global_position) < q.global_position.distance_to(boat.global_position))
		print("ships about: ", ships.size())
		if not ships.is_empty():
			var s: Node3D = ships[0]
			var cam := Camera3D.new()
			main.add_child(cam)
			cam.fov = 60.0
			cam.far = 8000.0
			cam.look_at_from_position(s.global_position + s.global_basis * Vector3(26, 9, -22), s.global_position + Vector3(0, 5, 0))
			cam.current = true
			await _shot("ship", 20)
			cam.look_at_from_position(s.global_position + s.global_basis * Vector3(7, 7, 12), s.global_position + s.global_basis * Vector3(0, 3, -4))
			await _shot("ship_deck", 10)
			cam.queue_free()
	if _wants("swim"):
		player._toggle_boat()
		player.global_position = boat.global_position + boat.global_basis.x * 9.0 + Vector3.UP
		Input.action_press("move_forward")
		await _shot("swim", 200)
		Input.action_release("move_forward")
