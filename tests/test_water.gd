extends "res://tests/test_base.gd"
## Rivers, lakes, the sea floor, swimming and the loading screen (developer 2026-12-04, one step).
## The real generated world (main.tscn).

const WorldGen := preload("res://src/sim/worldgen.gd")
const Terrain := preload("res://src/sim/terrain.gd")
const Flora := preload("res://src/sim/flora.gd")
const Data := preload("res://src/sim/data.gd")
const Waves := preload("res://src/sim/waves.gd")
const Cache := preload("res://src/view/terrain_cache.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var t: RefCounted = gen.terrain.terrain
	var loading: Node = root.get_node("Loading")
	check(not loading.visible, "the loading screen is gone once the world is built")
	loading.step("Testing", 0.5)
	check(loading.visible and loading._label.text == "Testing" and is_equal_approx(loading.at(), 0.5), "a loading step shows its text and how far along it is")
	loading.done()

	# 1. Rivers and lakes: in the data, downhill, carved, out of towns.
	var rivers := 0
	var lakes := 0
	var uphill: Array[String] = []
	var to_sea := 0
	var in_town: Array[String] = []
	var dry_bed: Array[String] = []
	var falls := 0
	for i in gen.world.islands.size():
		var isl: Dictionary = gen.world.islands[i]
		for river: Dictionary in isl.get("rivers", []):
			rivers += 1
			for k in river.pts.size() - 1:
				if float(river.pts[k + 1][2]) > float(river.pts[k][2]) + 0.01:
					uphill.append(isl.name)
			if is_equal_approx(float(river.pts[-1][2]), Terrain.WATER_LEVEL):
				to_sea += 1
			var mid: Array = river.pts[river.pts.size() / 2]
			if t.height(mid[0], mid[1]) > float(mid[2]) - 0.8:
				dry_bed.append("%s (bed %.1f, water %.1f)" % [isl.name, t.height(mid[0], mid[1]), float(mid[2])])
			for pt: Array in river.pts:
				for town: Dictionary in isl.towns:
					if not town.get("river", false) and Vector2(pt[0], pt[1]).distance_to(Vector2(town.pos[0], town.pos[1])) < float(town.radius) * 1.6:
						in_town.append("%s in %s" % [isl.name, town.name])
			for k in river.pts.size() - 1:  # (a run of steep pieces is one cascade)
				pass
			var kk := 0
			while kk < river.pts.size() - 1:  # the same grouping as terrain_view._water_view
				if Terrain.is_fall(river.pts[kk], river.pts[kk + 1]):
					var e := kk + 1
					while e < river.pts.size() - 1 and Terrain.is_fall(river.pts[e], river.pts[e + 1]) and float(river.pts[kk][2]) - float(river.pts[e + 1][2]) < 40.0:
						e += 1
					falls += 1
					kk = e
				else:
					kk += 1
		lakes += isl.get("lakes", []).size()
	check(rivers >= 8 and lakes >= 4, "the islands have rivers and lakes (%d rivers, %d lakes)" % [rivers, lakes])
	check(uphill.is_empty(), "rivers only flow downhill %s" % str(uphill.slice(0, 3)))
	check(to_sea >= 3, "rivers reach the sea (%d of %d; the rest end in lakes or other rivers)" % [to_sea, rivers])
	check(dry_bed.is_empty(), "each river's bed is cut under its water %s" % str(dry_bed.slice(0, 3)))
	check(in_town.is_empty(), "rivers stop at a town's edge unless they run through it (bridged) %s" % str(in_town.slice(0, 3)))
	check(falls >= 1 and gen.terrain.find_children("Fall_*", "MeshInstance3D", false, false).size() == falls, "where a river drops steeply it's a waterfall (one per cascade), its falling water drawn (%d)" % falls)
	# The water of a fall lies on its course: over its bed (it ran inside the rock, 2026-12-28), from the lip to the foot.
	var tv: Node = gen.terrain
	var buried := 0
	var seen := 0
	var short: Array[String] = []
	for f: Dictionary in tv.falls.slice(0, 12):
		var water: PackedVector3Array = tv._run_sheet(f).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var top := -INF
		var low := INF
		for n in water.size():
			var v := water[n]
			top = maxf(top, v.y)
			low = minf(low, v.y)
			if n % 11 >= 3 and n % 11 <= 7:  # (11 points across: the middle ones; the edges lie on the banks)
				seen += 1
				buried += 1 if t.height(v.x, v.z) > v.y + 0.1 else 0
		if top < float(f.lip.y) - 0.1 or low > float(f.foot.y) + 0.6 or (f.drops as PackedVector3Array).is_empty():
			short.append("%.0f..%.0f of %.0f..%.0f" % [top, low, float(f.lip.y), float(f.foot.y)])
	check(seen > 0 and buried * 20 <= seen, "the water of a fall lies over its rock (%d of %d points under it)" % [buried, seen])
	check(short.is_empty(), "and reaches from the lip to the foot %s" % str(short.slice(0, 3)))
	# The river you see is at the level you swim at (on big islands it was drawn metres down in its trench).
	var level := 0
	var sunk := 0
	for isl: Dictionary in gen.world.islands:
		for river: Dictionary in isl.get("rivers", []).slice(0, 2):
			var line: PackedVector3Array = tv._river_surface(river.pts, float(river.depth)).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var row := 0
			for k in river.pts.size() - 1:
				level += 1
				sunk += 1 if absf(line[row * 9 + 4].y - float(river.pts[k][2])) > 0.2 else 0
				row += 1 if Terrain.is_fall(river.pts[k], river.pts[k + 1]) else clampi(ceili(Vector2(river.pts[k][0], river.pts[k][1]).distance_to(Vector2(river.pts[k + 1][0], river.pts[k + 1][1])) / 2.0), 1, 60)
	check(level > 0 and sunk * 20 <= level, "rivers are drawn at their water's level (%d of %d places lower)" % [sunk, level])
	# Flow: a river carries things downstream (along its course, never up it); the open sea has the current instead.
	var flowing := 0
	var wrong_way := 0
	var fall_fast := 0.0
	var calm_max := 0.0
	for isl: Dictionary in gen.world.islands:
		for river: Dictionary in isl.get("rivers", []):
			var pts: Array = river.pts
			for k in range(0, pts.size() - 1):
				var mid := Vector2((float(pts[k][0]) + float(pts[k + 1][0])) * 0.5, (float(pts[k][1]) + float(pts[k + 1][1])) * 0.5)
				var f: Vector2 = t.flow_at(mid.x, mid.y)
				if f == Vector2.ZERO:
					continue
				flowing += 1
				var course := Vector2(float(pts[k + 1][0]) - float(pts[k][0]), float(pts[k + 1][1]) - float(pts[k][1]))
				if f.dot(course) <= 0.0:
					wrong_way += 1
				if Terrain.is_fall(pts[k], pts[k + 1]):
					fall_fast = maxf(fall_fast, f.length())
				else:
					calm_max = maxf(calm_max, f.length())
	check(flowing >= 20 and wrong_way <= flowing / 20, "rivers carry the water downstream (%d spots, %d against the course)" % [flowing, wrong_way])
	check(calm_max <= 3.6 and (fall_fast == 0.0 or fall_fast > calm_max * 0.8), "a river runs at a swimmable pace, a waterfall faster (%.1f vs %.1f m/s)" % [calm_max, fall_fast])
	check(t.flow_at(1.0e7, 1.0e7) == Vector2.ZERO, "no river flow in the open sea (the sea's own current is World.current_at)")
	# Rivers through towns: under the streets, no house in them, a bridge where a street crosses.
	var river_towns := 0
	var bridges: Array = gen.world.props.filter(func(q: Dictionary) -> bool: return q.type == "bridge")
	var wet_houses: Array[String] = []
	var bad_bridges: Array[String] = []
	for isl: Dictionary in gen.world.islands:
		for town: Dictionary in isl.towns:
			river_towns += 1 if town.get("river", false) else 0
	for q: Dictionary in gen.world.props:
		if q.type == "house" and t.water_at(q.pos[0], q.pos[1]) > Terrain.WATER_LEVEL + 0.01:
			wet_houses.append(q.name)
	for b: Dictionary in bridges:
		var mid := (Vector2(b.from[0], b.from[1]) + Vector2(b.to[0], b.to[1])) / 2.0
		var water: float = t.water_at(mid.x, mid.y)
		if water > float(b.y) - 0.8 or t.height(mid.x, mid.y) > water:
			bad_bridges.append("%s (deck %.1f, water %.1f, bed %.1f)" % [b.name, float(b.y), water, t.height(mid.x, mid.y)])
	check(river_towns >= 1 and bridges.size() >= 1, "rivers run through %d towns, crossed by %d bridges" % [river_towns, bridges.size()])
	check(bad_bridges.is_empty() and wet_houses.is_empty(), "each bridge spans water a metre or more under its deck, no house stands in a river or lake %s %s" % [str(bad_bridges.slice(0, 2)), str(wet_houses.slice(0, 2))])
	if not bridges.is_empty():
		var b: Dictionary = bridges[0]
		var mid := (Vector2(b.from[0], b.from[1]) + Vector2(b.to[0], b.to[1])) / 2.0
		gen.terrain.stream_around(mid, 999)
		player.global_position = Vector3(mid.x, float(b.y) + 1.0, mid.y)
		player.velocity = Vector3.ZERO
		await wait(60)
		check(player.is_on_floor() and absf(player.global_position.y - float(b.y)) < 0.25 and not player.swimming, "you stand on a bridge's deck, dry, over the river (%.2f m, deck %.2f)" % [player.global_position.y, float(b.y)])
	var lake: Dictionary = {}
	var lake_isl := -1
	for i in gen.world.islands.size():
		for l: Dictionary in gen.world.islands[i].get("lakes", []):
			if lake.is_empty() or float(l.r) > float(lake.r):
				lake = l
				lake_isl = i
	var lc := Vector2(lake.pos[0], lake.pos[1])
	check(t.height(lc.x, lc.y) < float(lake.level) - 1.5 and is_equal_approx(t.water_at(lc.x, lc.y), float(lake.level)),
		"a lake: its bed lies %.1f m under its surface, and the water there is the lake's (%.1f m above the sea)" % [float(lake.level) - t.height(lc.x, lc.y), float(lake.level)])
	var shore_dry := 0
	for k in 16:
		var q := lc + Vector2.from_angle(TAU * k / 16.0) * float(lake.r) * 1.35
		if t.height(q.x, q.y) >= float(lake.level) - 0.3:
			shore_dry += 1
	check(shore_dry >= 14, "the ground round a lake holds its water (%d of 16 shore points at or above its level)" % shore_dry)
	var biome: Dictionary = Data.load_json("res://data/worldgen.json").biomes.get(gen.world.islands[lake_isl].biome, {})
	var wet_plants := 0
	for p: Dictionary in Flora.scatter(t, lake_isl, biome, lc - Vector2(64, 64), 128.0):
		if t.water_at(p.x, p.z) > float(p.y):
			wet_plants += 1
	check(wet_plants == 0, "nothing grows under a lake's or a river's water (%d)" % wet_plants)

	# 2. The sea floor: shelves, sandbars and deep water, never shallow enough to catch a boat away from land.
	var deepest := 0.0
	var shallowest := -99.0
	var sea_pts := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for k in 3000:
		var near: Dictionary = gen.world.islands[rng.randi() % gen.world.islands.size()]  # (the sea is huge: sample round the islands)
		var ang := rng.randf() * TAU
		var rr: float = float(near.radius) * rng.randf_range(1.1, 1.6)
		var x: float = near.pos[0] + cos(ang) * rr
		var z: float = near.pos[1] + sin(ang) * rr
		var h: float = t.height(x, z)
		var isl: int = t.island_at(x, z)
		if h < 0.0 and (isl == -1 or t._shape_r(t._form[isl], (Vector2(x, z) - Vector2(gen.world.islands[isl].pos[0], gen.world.islands[isl].pos[1])) / float(gen.world.islands[isl].radius)) > 1.12):  # past the beach
			sea_pts += 1
			deepest = minf(deepest, h)
			shallowest = maxf(shallowest, h)
	check(deepest < -25.0 and shallowest > -12.0 and shallowest <= Terrain.SHOAL_TOP + 0.01,
		"the sea floor varies: from %.1f m (sandbars, never above %.1f m) to %.1f m (deep water) over %d points" % [shallowest, Terrain.SHOAL_TOP, deepest, sea_pts])
	check(gen.terrain.find_children("River_*", "MeshInstance3D", false, false).size() == rivers and gen.terrain.find_children("Lake_*", "MeshInstance3D", false, false).size() == lakes,
		"every river and lake has its water drawn")

	# 3. Swimming in the open sea: floating at chest depth, swim speed, no fighting, a kick out.
	var sea_spot := Vector3(14500, -1.7, 300)
	for k in 40:  # a spot with no island near
		if t.island_at(sea_spot.x, sea_spot.z) == -1:
			break
		sea_spot.x -= 700.0
	Waves.locked_state = 0.0  # (a still sea for the measuring: swimmers ride the swell, test_fluid checks that)
	player.global_position = sea_spot
	player.velocity = Vector3.ZERO
	await wait(90)
	var feet: float = player.global_position.y
	check(player.swimming and absf(feet - (Terrain.WATER_LEVEL - player.SWIM_DEPTH)) < 0.08,
		"deep water: you swim, floating at chest depth (feet at %.2f, the rule says %.2f)" % [feet, Terrain.WATER_LEVEL - player.SWIM_DEPTH])
	await wait(60)
	check(absf(player.global_position.y - feet) < 0.05, "...and you don't sink (%.2f -> %.2f after a second)" % [feet, player.global_position.y])
	Input.action_press("move_forward")
	await wait(70)
	var v := Vector2(player.velocity.x, player.velocity.z).length()
	Input.action_press("sprint")
	await wait(50)
	var v_fast := Vector2(player.velocity.x, player.velocity.z).length()
	Input.action_release("sprint")
	Input.action_release("move_forward")
	check(absf(v - player.swim_speed) < 0.15 and absf(v_fast - player.swim_sprint_speed) < 0.15,
		"swimming speed %.2f (rule %.1f), front crawl %.2f (rule %.1f): slower than walking" % [v, player.swim_speed, v_fast, player.swim_sprint_speed])
	var step_before: int = player.combo_step
	Input.action_press("attack")
	await wait(2)
	Input.action_release("attack")
	await wait(5)
	check(player.combo_step == step_before and not player.is_attacking(), "no punching while you swim")
	Input.action_press("jump")
	await wait(2)
	Input.action_release("jump")
	await wait(8)
	var up: float = player.global_position.y - feet
	await wait(120)
	check(up > 0.3 and player.swimming and absf(player.global_position.y - feet) < 0.1, "jump = a kick up out of the water (%.2f m), then you float again" % up)

	# 3b. Stamina, diving, breath, drowning (developer 2026-12-04).
	player.global_position = sea_spot
	player.velocity = Vector3.ZERO
	player.stamina = player.STAMINA_MAX
	player.breath = 1.0
	await wait(30)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await wait(120)
	Input.action_release("sprint")
	Input.action_release("move_forward")
	var used: float = player.STAMINA_MAX - player.stamina
	check(used > player.STAMINA_USE.crawl * 1.6 and used < player.STAMINA_USE.crawl * 2.4, "a front crawl tires you: %.1f stamina in 2 s (rule %.0f a second)" % [used, player.STAMINA_USE.crawl])
	var top: float = player.global_position.y
	Input.action_press("dive")
	await wait(60)
	var down: float = top - player.global_position.y
	var hud: Node = get_first_node_in_group("hud")
	check(player.diving and down > player.DIVE_SPEED * 0.8 and player.breath < 1.0 and (hud == null or hud.frame.breath_visible),
		"hold dive: you swim down (%.2f m in 1 s) and hold your breath (%.0f%% left, the breath bar shows)" % [down, player.breath * 100.0])
	Input.action_release("dive")
	Input.action_press("jump")
	await wait(90)
	Input.action_release("jump")
	await wait(60)
	check(absf(player.global_position.y - feet) < 0.15 and player.breath > 0.9, "let go and swim up: back at the surface, breathing (feet %.2f, breath %.0f%%)" % [player.global_position.y, player.breath * 100.0])
	player.stamina = 0.0
	player.breath = 0.05
	var hp: int = player.health.current
	await wait(400)
	check(player.global_position.y < feet - 0.5 and player.health.current < hp, "worn out you slip under; out of breath you drown (feet %.2f, health %d -> %d)" % [player.global_position.y, hp, player.health.current])
	player.health.heal_full()
	var home := Vector2(gen.world.islands[0].pos[0], gen.world.islands[0].pos[1])
	gen.terrain.stream_around(home, 999)
	player.global_position = Vector3(home.x, t.height(home.x, home.y) + 1.0, home.y)
	player.breath = 1.0
	await wait(90)
	check(player.stamina > 20.0 and not player.swimming, "on your feet again, your strength comes back (%.0f)" % player.stamina)

	# 4. Swimming in a lake floats you at the LAKE's surface, not the sea's.
	gen.terrain.stream_around(lc, 999)
	player.global_position = Vector3(lc.x, float(lake.level) - 1.6, lc.y)
	player.velocity = Vector3.ZERO
	await wait(120)
	var lake_top: float = player.water_surface(player.global_position)  # (the lake's level, less the hollow your own body makes in it)
	check(player.swimming and absf(lake_top - float(lake.level)) < 0.2 and absf(player.global_position.y - (lake_top - player.SWIM_DEPTH)) < 0.06,
		"in a lake you swim at its surface (feet %.2f, lake level %.2f, water at you %.2f)" % [player.global_position.y, float(lake.level), lake_top])

	# 5. Characters float too (nobody walks along the bottom).
	var npc: Node3D = null
	for n: Node in get_nodes_in_group("npc"):
		if n.is_physics_processing() or n.name.begins_with("Gen_"):
			npc = n
			break
	if npc:
		gen._set_active(npc, true)
		player.global_position = sea_spot  # (characters far from you aren't animated)
		npc.global_position = sea_spot + Vector3(4, 0, 0)
		npc.velocity = Vector3.ZERO
		await wait(150)
		Waves.locked_state = -1.0
		check(absf(npc.global_position.y - (Terrain.WATER_LEVEL - 1.3)) < 0.15 and npc.swimming and npc._rig != null and npc._rig.playing().contains("swim"), "a character in deep water floats too, swimming (feet %.2f, %s)" % [npc.global_position.y, npc._rig.playing() if npc._rig else "no body"])

	# 6. The chart draws a visited island's real ground (coast, rivers, lakes), worked out on a worker thread.
	var map: Control = root.find_child("MapScreen", true, false)
	map._built_seed = -2  # (rebuild its per-world caches)
	var isl_d: Dictionary = gen.world.islands[lake_isl]
	map._refresh_places()
	for place: Dictionary in map.places:
		if place.name == isl_d.name:
			root.get_node("World").visited.append(place.id)
	map.open()
	for i in 1200:
		if map.chart.has_island(lake_isl) and map.chart.pending() == 0:
			break
		await process_frame
	map.close()
	var samples: Variant = Cache.fetch(Cache.Kind.CHART, lake_isl)
	var land := 0
	var sea := 0
	if samples is PackedFloat32Array:
		for k in range(0, samples.size(), 2):
			if samples[k] > Terrain.WATER_LEVEL:
				land += 1
			else:
				sea += 1
	check(map.chart.has_island(lake_isl) and land > 500 and sea > 500,
		"the chart draws %s's real ground (%d samples of land, %d of sea)" % [isl_d.name, land, sea])

	# 7. The Ledger's head counts are real rows (two-way): more people on an island = more rows there after a tick.
	var pop: RefCounted = gen.population
	var region: Dictionary = {}
	for id: String in gen.ledger:
		if gen.ledger[id].population > 0 and id != "start":
			region = gen.ledger[id]
			break
	var scale: float = gen._born.scale
	var rows_before: int = pop.CountOn(region.name)
	region.population = int(region.population * 1.2)
	pop.Finish()  # (the rows follow only when the people's tick isn't running)
	root.get_node("World").clock.minutes += 10.0
	gen.live()
	pop.Finish()
	var want := int(float(region.population) * scale)
	check(pop.CountOn(region.name) == want and want > rows_before, "the Ledger grows %s: its rows grow with it (%d -> %d, the Ledger says %d)" % [region.name, rows_before, pop.CountOn(region.name), want])
	var crowd: Dictionary = pop.CrowdState()
	check(crowd.born.size() >= want - rows_before, "...and a save keeps who was born where (%d)" % crowd.born.size())

	# 8. A save from an older world builder: the world is rebuilt, you keep yourself, back at the start.
	var saves: Node = root.get_node("SaveGame")
	player.coins = 777
	saves.save_game()
	var Save := preload("res://src/sim/save.gd")
	var data := Save.read(saves.quick_slot())
	data.world_builder = 1
	data.erase("save_version")
	Save.write(saves.quick_slot(), data)
	player.coins = 0
	player.global_position = Vector3(5000, 50, 5000)
	var said: String = saves.load_game()
	check(said.contains("older") and player.coins == 777 and player.global_position.distance_to(player.respawn_point) < 1.0,
		"an older save: \"%s\" (coins kept: %d)" % [said, player.coins])
