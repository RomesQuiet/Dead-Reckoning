extends "res://tests/test_base.gd"
## NOT headless: a planned tour of the REAL generated world, one screenshot per mechanic / island / map zoom.
## Kept cool for a laptop: AI off, frame rate capped, one world, one process.
## nice -n 19 Godot --path . --script tests/probe_world.gd -- /abs/prefix   -> prefix_<nn>_<what>.png (+ prints a list)

var gen: Node
var cam: Camera3D
var t: RefCounted
var prefix := ""
var n := 0


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _snap(what: String) -> void:
	_close_menus()
	await wait(3)
	n += 1
	var path := "%s_%02d_%s.png" % [prefix, n, what]
	root.get_texture().get_image().save_png(path)
	print("SHOT ", path)


func _close_menus() -> void:
	for m: Node in root.find_children("*", "CanvasLayer", true, false):
		if m.has_method("is_open") and m.has_method("close") and m.is_open() and m.name == "Pause":
			m.close()


func _hud(on: bool) -> void:
	main.get_node("HUD").visible = on


## Puts you on the ground at x,z (looking along `yaw`), ground streamed in.
func _go(at: Vector2, yaw: float = NAN) -> void:
	gen.terrain.stream_around(at, 420.0)
	player.global_position = Vector3(at.x, maxf(t.height(at.x, at.y), 0.0) + 1.5, at.y)
	if not is_nan(yaw):
		player._yaw = yaw
		player._apply_camera_rotation()
	await wait(70)


## A free camera shot (no HUD); you stand near `to` so its ground is there.
func _scenic(what: String, from: Vector3, to: Vector3) -> void:
	gen.terrain.stream_around(Vector2(to.x, to.z), 500.0)
	player.global_position = Vector3(to.x, maxf(t.height(to.x, to.z), 0.0) + 3.0, to.z)
	cam.current = true
	cam.global_position = from
	cam.look_at(to)
	_hud(false)
	await wait(80)
	await _snap(what)
	_hud(true)
	cam.current = false
	for c3: Camera3D in player.find_children("*", "Camera3D", true, false):
		c3.current = true


## Island seen from the sea, 700 m out, from 90 m up.
func _aerial(what: String, isl: Dictionary, side: Vector2 = Vector2(0.0, 1.0)) -> void:
	var c := Vector2(isl.pos[0], isl.pos[1])
	var out := c + side.normalized() * (float(isl.radius) + 650.0)
	await _scenic(what, Vector3(out.x, 90.0, out.y), Vector3(c.x, float(isl.peak) * 0.35, c.y))


func run() -> void:
	root.get_node("Settings").set_value("ai_quality", "off")
	OS.execute("pkill", ["-x", "llama-server"])
	Engine.max_fps = 30  # cool Mac
	gen = main.get_node("Generated")
	t = gen.terrain.terrain
	prefix = OS.get_cmdline_user_args()[0]
	cam = Camera3D.new()
	cam.far = 8000.0
	main.add_child(cam)
	var islands: Array = gen.world.islands
	for isl: Dictionary in islands:
		print("ISLAND %s: %s / %s, radius %d, peak %d, %d settlements" % [isl.name, isl.template, isl.get("biome", "?"), isl.radius, isl.peak, isl.towns.size()])
	await wait(200)

	# ---- A. the start island: the people and the first job
	await _snap("arrival")
	var start: Dictionary = islands[0]
	var town: Dictionary = start.towns[0]
	await _go(Vector2(town.pos[0], town.pos[1]) + Vector2(14, 10), 0.8)
	await _snap("start_town")
	var mentor := gen.get_node_or_null("StartMentor")
	var brute := gen.get_node_or_null("StartBrute")
	if mentor:
		player.global_position = mentor.global_position + Vector3(2.0, 0.5, 2.0)
		await wait(40)
		main.get_node("HUD/DialogueBox").open(mentor)
		await wait(20)
		await _snap("talk_mentor")
		main.get_node("HUD/DialogueBox").close()
	root.get_node("Quests").state["start_trouble"] = "active"
	if brute:
		var hp: float = brute.global_position.y
		player.global_position = brute.global_position + Vector3(0, 0.5, 1.8)
		await wait(30)
		Input.action_press("attack")
		await wait(5)
		Input.action_release("attack")
		await wait(10)
		await _snap("combat_brute")
	for npc in get_nodes_in_group("npc"):
		if npc.role == "trader":
			player.global_position = npc.global_position + Vector3(2.0, 0.5, 1.0)
			await wait(30)
			root.get_node("Errands").open_shop(npc)
			await wait(10)
			await _snap("shop")
			main.get_node("HUD/DialogueBox").close()
			break
	var pause := root.get_node("Pause")
	pause.open()
	pause._page("journal")
	await wait(10)
	await _snap("game_menu_journal")
	pause.close()

	# ---- B. islands from the sea (each different)
	await _aerial("start_island_from_sea", start, Vector2(1, 1))
	var picks: Array = []
	var by_peak := islands.duplicate()
	by_peak.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.peak > b.peak)
	picks.append(["tallest_mountains", by_peak[0]])
	var seen_biomes := [start.get("biome", "")]
	for isl: Dictionary in islands:
		if isl.get("biome", "") != "" and not isl.biome in seen_biomes and picks.size() < 4:
			seen_biomes.append(isl.biome)
			picks.append(["biome_" + isl.biome, isl])
	for isl: Dictionary in islands:
		if isl.template == "deserted":
			picks.append(["deserted_islet", isl])
			break
	for p: Array in picks:
		await _aerial(p[0], p[1], Vector2(-1, 0.6))
	var city: Dictionary = islands[0]
	var most := 0
	for isl: Dictionary in islands:
		var houses := 0
		for tw: Dictionary in isl.towns:
			houses += int(tw.get("houses", []).size() if tw.get("houses") is Array else tw.get("houses", 0))
		if houses > most:
			most = houses
			city = isl
	print("CITY ISLAND ", city.name, " houses ", most)

	# ---- C. the biggest town, from above and on its streets
	var ct: Dictionary = city.towns[0]
	var cc := Vector2(ct.pos[0], ct.pos[1])
	await _scenic("city_from_above", Vector3(cc.x + 90, float(ct.height) + 150.0, cc.y + 110), Vector3(cc.x, float(ct.height), cc.y))
	await _go(cc + Vector2(8, 6), 2.3)
	await _snap("city_street")

	# ---- D. the revealed map, three zoom levels
	root.get_node("Settings")  # (keeps the autoload referenced)
	main.get_node("HUD/CheatConsole").run("reveal")
	var map := main.get_node("HUD/MapScreen")
	map.open()
	map.show_zoom(130.0)
	await wait(10)
	await _snap("map_revealed_world")
	map.show_zoom(6.3)
	await wait(10)
	await _snap("map_zoom_island")
	map.show_zoom(1.0)
	await wait(10)
	await _snap("map_zoom_streets")
	map.close()

	# ---- E. water: river, waterfall, bridge
	var river: Dictionary = {}
	var lake: Dictionary = {}
	for isl: Dictionary in islands:
		for r: Dictionary in isl.get("rivers", []):
			if river.is_empty() or r.pts.size() > river.pts.size():
				river = r
		for l: Dictionary in isl.get("lakes", []):
			if lake.is_empty() or float(l.r) > float(lake.r):
				lake = l
	if not river.is_empty():
		var mid: Array = river.pts[river.pts.size() / 2]
		var nxt: Array = river.pts[mini(river.pts.size() / 2 + 2, river.pts.size() - 1)]
		var along := (Vector2(nxt[0], nxt[1]) - Vector2(mid[0], mid[1])).normalized()
		var at := Vector2(mid[0], mid[1]) - along * 60.0 + along.orthogonal() * 25.0
		await _scenic("river", Vector3(at.x, t.height(at.x, at.y) + 14.0, at.y), Vector3(mid[0], float(mid[2]), mid[1]) + Vector3(along.x, 0, along.y) * 40.0)
	if not lake.is_empty():
		var lc := Vector2(lake.pos[0], lake.pos[1])
		var shore := lc + Vector2(1, 0.4).normalized() * float(lake.r) * 1.5
		await _scenic("lake", Vector3(shore.x, t.height(shore.x, shore.y) + 10.0, shore.y), Vector3(lc.x, float(lake.level), lc.y))
	var fall: Array = []
	for isl: Dictionary in islands:
		for r: Dictionary in isl.get("rivers", []):
			for k in r.pts.size() - 1:
				if t.is_fall(r.pts[k], r.pts[k + 1]) and (fall.is_empty() or float(r.pts[k][2]) - float(r.pts[k + 1][2]) > float(fall[0][2]) - float(fall[1][2])):
					fall = [r.pts[k], r.pts[k + 1], r.pts[mini(k + 3, r.pts.size() - 1)]]
	if not fall.is_empty():
		var foot := Vector2(fall[1][0], fall[1][1])
		var on := (Vector2(fall[2][0], fall[2][1]) - foot).normalized()
		var fe := foot + on * 45.0 + on.orthogonal() * 12.0
		await _scenic("waterfall", Vector3(fe.x, t.height(fe.x, fe.y) + 6.0, fe.y), Vector3(foot.x, (float(fall[0][2]) + float(fall[1][2])) / 2.0, foot.y))
	for b: Dictionary in gen.world.props:
		if b.type == "bridge":
			var bm := (Vector2(b.from[0], b.from[1]) + Vector2(b.to[0], b.to[1])) / 2.0
			var ba := (Vector2(b.to[0], b.to[1]) - Vector2(b.from[0], b.from[1])).normalized()
			var be := bm + ba.orthogonal() * 22.0 + ba * 6.0
			await _scenic("bridge_in_town", Vector3(be.x, float(b.y) + 5.0, be.y), Vector3(bm.x, float(b.y) - 0.5, bm.y))
			break

	# ---- F. swimming and diving off a beach of the start island
	var c := Vector2(start.pos[0], start.pos[1])
	var beach := c
	for k in 240:
		var q := c + Vector2.RIGHT * float(start.radius) * (0.4 + k * 0.004)
		if t.height(q.x, q.y) < -0.5:
			beach = q
			break
	gen.terrain.stream_around(beach, 300.0)
	player.global_position = Vector3(beach.x + 40, -1.7, beach.y)
	Input.action_press("move_forward")
	await wait(120)
	await _snap("swimming")
	Input.action_press("dive")
	await wait(70)
	Input.action_release("dive")
	await _snap("diving")
	Input.action_release("move_forward")

	# ---- G. sailing and a sea fight
	var sea := Vector2(start.pos[0], start.pos[1]) + Vector2(1, 0) * (float(start.radius) + 350.0)
	player.global_position = boat.global_position + Vector3(2.2, 1, 0)
	await wait(20)
	player._toggle_boat()
	boat.global_position = Vector3(sea.x, boat.global_position.y, sea.y)
	await wait(200)
	Input.action_press("move_forward")
	await wait(200)
	Input.action_release("move_forward")
	await _snap("sailing")
	var ship: Node3D = preload("res://src/view/pirate_ship.gd").new()
	ship.crew_id = "probe"
	ship.crew_name = "the probe crew"
	ship.home = sea + Vector2(300, 0)
	gen.add_child(ship)
	ship.global_position = boat.global_position + Vector3(25, 0, 12)
	player._yaw = atan2(-(ship.global_position.x - boat.global_position.x), -(ship.global_position.z - boat.global_position.z)) - boat.global_rotation.y
	player._apply_camera_rotation()
	var naval := root.get_node("Naval")
	naval._reload_left = 0.0
	naval.player_fire(player)
	await wait(30)
	await _snap("sea_fight")
