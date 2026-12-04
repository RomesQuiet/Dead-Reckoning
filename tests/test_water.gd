extends "res://tests/test_base.gd"
## Rivers, lakes, the sea floor, swimming and the loading screen (developer 2026-12-04, one step).
## The real generated world (main.tscn).

const WorldGen := preload("res://src/sim/worldgen.gd")
const Terrain := preload("res://src/sim/terrain.gd")
const Flora := preload("res://src/sim/flora.gd")
const Data := preload("res://src/sim/data.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var t: RefCounted = gen.terrain.terrain
	var loading: Node = root.get_node("Loading")
	check(not loading.visible, "the loading screen is gone once the world is built")
	loading.step("Testing", 0.5)
	check(loading.visible and loading._label.text == "Testing" and is_equal_approx(loading._bar.value, 0.5), "a loading step shows its text and how far along it is")
	loading.done()

	# 1. Rivers and lakes: in the data, downhill, carved, out of towns.
	var rivers := 0
	var lakes := 0
	var uphill: Array[String] = []
	var to_sea := 0
	var in_town: Array[String] = []
	var dry_bed: Array[String] = []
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
					if Vector2(pt[0], pt[1]).distance_to(Vector2(town.pos[0], town.pos[1])) < float(town.radius) * 1.6:
						in_town.append("%s in %s" % [isl.name, town.name])
		lakes += isl.get("lakes", []).size()
	check(rivers >= 8 and lakes >= 4, "the islands have rivers and lakes (%d rivers, %d lakes)" % [rivers, lakes])
	check(uphill.is_empty(), "rivers only flow downhill %s" % str(uphill.slice(0, 3)))
	check(to_sea >= 3, "rivers reach the sea (%d of %d; the rest end in lakes or other rivers)" % [to_sea, rivers])
	check(dry_bed.is_empty(), "each river's bed is cut under its water %s" % str(dry_bed.slice(0, 3)))
	check(in_town.is_empty(), "no river runs through a town %s" % str(in_town.slice(0, 3)))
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
		var x := rng.randf_range(-15000, 15000)
		var z := rng.randf_range(-15000, 15000)
		var h: float = t.height(x, z)
		var isl: int = t.island_at(x, z)
		if h < 0.0 and (isl == -1 or t._shape_r(t._form[isl], (Vector2(x, z) - Vector2(gen.world.islands[isl].pos[0], gen.world.islands[isl].pos[1])) / float(gen.world.islands[isl].radius)) > 1.3):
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

	# 4. Swimming in a lake floats you at the LAKE's surface, not the sea's.
	gen.terrain.stream_around(lc, 999)
	player.global_position = Vector3(lc.x, float(lake.level) - 1.6, lc.y)
	player.velocity = Vector3.ZERO
	await wait(120)
	check(player.swimming and absf(player.global_position.y - (float(lake.level) - player.SWIM_DEPTH)) < 0.1,
		"in a lake you swim at its surface (feet %.2f, lake level %.2f)" % [player.global_position.y, float(lake.level)])

	# 5. Characters float too (nobody walks along the bottom).
	var npc: Node3D = null
	for n: Node in get_nodes_in_group("npc"):
		if n.is_physics_processing() or n.name.begins_with("Gen_"):
			npc = n
			break
	if npc:
		gen._set_active(npc, true)
		npc.global_position = sea_spot + Vector3(4, 0, 0)
		npc.velocity = Vector3.ZERO
		await wait(150)
		check(absf(npc.global_position.y - (Terrain.WATER_LEVEL - 1.3)) < 0.15, "a character in deep water floats too (feet %.2f)" % npc.global_position.y)

	# 6. The map draws a visited island's real coastline (not a circle), with its rivers and lakes.
	var map: Control = root.find_child("MapScreen", true, false)
	map._built_seed = -2  # (rebuild its per-world caches)
	map.open()
	map.close()
	var isl_d: Dictionary = gen.world.islands[lake_isl]
	var coast: PackedVector2Array = map._coast_of(isl_d.name)
	var c := Vector2(isl_d.pos[0], isl_d.pos[1])
	var dists := Array(coast).map(func(p: Vector2) -> float: return p.distance_to(c))
	check(coast.size() == 72 and dists.max() <= float(isl_d.radius) * 1.26 and dists.max() - dists.min() > float(isl_d.radius) * 0.05,
		"the map traces %s's coastline (%d points, %.0f-%.0f m from its middle)" % [isl_d.name, coast.size(), dists.min(), dists.max()])
