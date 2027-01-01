extends "res://tests/test_base.gd"
## What fills yards, walls and wild land, and the real paving stones (src/view/dressing_view.gd).


func _init() -> void:
	OS.set_environment("SMALL_WORLD", "7")
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var dress: Node = gen.get_node("Dressing")
	await wait(120)
	var things := 0
	var inside := 0
	var at_door := 0
	var plants := 0
	var in_sea := 0
	var kinds := {}
	for isl: Dictionary in gen.world.islands.slice(0, 4):
		for town: Dictionary in isl.towns.slice(0, 2):
			var c := Vector2i(floori(float(town.pos[0]) / 32.0), floori(float(town.pos[1]) / 32.0))
			for n in 81:
				var plan: Dictionary = dress.plan(c + Vector2i(n % 9 - 4, n / 9 - 4))
				plants += plan.get("plants", []).size()
				for k: String in plan:
					if k in ["plants", "v"]:
						continue
					kinds[k.get_slice("#", 0)] = true
					for t: Transform3D in plan[k]:
						things += 1
						var p := Vector2(t.origin.x, t.origin.z)
						in_sea += int(gen.terrain.terrain.height(p.x, p.y) < 0.8)
						for x in range(-1, 2):
							for z in range(-1, 2):
								for h: Dictionary in dress._houses.get(Vector2i(floori(p.x / 32.0) + x, floori(p.y / 32.0) + z), []):
									var l: Vector3 = Basis(Vector3.UP, deg_to_rad(float(h.get("rot", 0.0)))).inverse() * Vector3(p.x - float(h.pos[0]), 0, p.y - float(h.pos[1]))
									var half := Vector2(h.size[0], h.size[2]) / 2.0
									if absf(l.x) < half.x and absf(l.z) < half.y:
										inside += 1
									elif absf(l.x) < 1.1 and l.z > 0.0 and l.z < half.y + 2.4:
										at_door += 1
	check(things > 400 and plants > 200, "the land is full: %d things of %d kinds, %d bushes round 8 towns" % [things, kinds.size(), plants])
	check(inside == 0, "nothing stands in a house's walls (%d)" % inside)
	check(at_door == 0, "nobody's door is blocked (%d)" % at_door)
	check(in_sea == 0, "nothing stands in the sea (%d)" % in_sea)
	var t0: Dictionary = gen.world.islands[0].towns[0]
	var key := Vector2i(floori(float(t0.pos[0]) / 32.0), floori(float(t0.pos[1]) / 32.0))
	check(str(dress.plan(key)) == str(dress.plan(key)), "the same place always looks the same")
	var stones: Dictionary = {}
	for n in 25:
		stones = dress.stones(Vector2i(floori(float(t0.pos[0]) / 16.0) + n % 5 - 2, floori(float(t0.pos[1]) / 16.0) + n / 5 - 2))
		if not stones.is_empty():
			break
	check(not stones.is_empty() and stones.stones[Mesh.ARRAY_INDEX].size() > 3000, "the square is paved with real stones (%d triangles in 16 m)" % (stones.stones[Mesh.ARRAY_INDEX].size() / 3 if not stones.is_empty() else 0))
	check(not stones.is_empty() and stones.far[Mesh.ARRAY_INDEX].size() * 3 < stones.stones[Mesh.ARRAY_INDEX].size() * 2, "stones farther off are the light ones (%d of %d)" % [stones.far[Mesh.ARRAY_INDEX].size() / 3, stones.stones[Mesh.ARRAY_INDEX].size() / 3])
	var yards: Array = []
	for isl: Dictionary in gen.world.islands.slice(0, 4):
		var c := Vector2i(floori(float(isl.towns[0].pos[0]) / 32.0), floori(float(isl.towns[0].pos[1]) / 32.0)) if not isl.towns.is_empty() else key
		for n in 81:
			var plan: Dictionary = dress.plan(c + Vector2i(n % 9 - 4, n / 9 - 4))
			for k: String in plan:
				if k.get_slice("#", 0) in ["cabbages", "leeks", "beans", "hen_house"]:
					for t: Transform3D in plan[k]:
						yards.append(t.origin)
	var close := INF
	for a: int in yards.size():
		for b: int in a:
			close = minf(close, (yards[a] as Vector3).distance_to(yards[b]))
	check(yards.size() > 8 and close > 5.0, "%d gardens and hen yards, no two across each other (nearest %.1f m apart)" % [yards.size(), close])
	var from := Time.get_ticks_usec()
	dress.stones(Vector2i(floori(float(t0.pos[0]) / 16.0), floori(float(t0.pos[1]) / 16.0)))
	print("  a square of stones takes %.0f ms on a worker" % ((Time.get_ticks_usec() - from) / 1000.0))
	from = Time.get_ticks_usec()
	dress.plan(key)
	print("  a square of things %.0f ms" % ((Time.get_ticks_usec() - from) / 1000.0))
	# what you see stops you
	for n in 81:
		var at := key + Vector2i(n % 9 - 4, n / 9 - 4)
		var plan: Dictionary = dress.plan(at)
		if not plan.has("barrel_a#0"):
			continue
		if dress._cells.get(at) == null:
			dress._cells.erase(at)
			dress._set_out(at, plan)
		await wait(4)
		var b: Transform3D = plan["barrel_a#0"][0]
		var hit := player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(b.origin + Vector3(0, 2.0, 0), b.origin + Vector3(0, 0.1, 0), 1))
		check(not hit.is_empty() and absf(hit.position.y - b.origin.y - 0.92 * b.basis.x.length()) < 0.12, "a barrel is as solid as it looks (its top at %.2f m)" % ((hit.position.y - b.origin.y) if hit else -1.0))
		check(not hit.is_empty() and hit.collider.is_in_group("prop"), "and people walk round it")
		break
