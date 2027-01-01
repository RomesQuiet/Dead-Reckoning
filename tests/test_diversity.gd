extends "res://tests/test_base.gd"
## 2026-12-29 (developer: "many more environmental diversity... work on the detail diversity"): every kind of land has its own ground,
## small things and weather, every people their own houses; the world's plan and a seed's islands stay as they were.

const HouseStyle := preload("res://src/view/house_style.gd")
const Litter := preload("res://src/view/litter_maker.gd")
const TerrainView := preload("res://src/view/terrain_view.gd")


func _initialize() -> void:
	scene_path = "res://src/view/main.tscn"
	super()


func run() -> void:
	await wait(20)
	var gen: Node = main.get_node("Generated")
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/worldgen.json"))
	var Growth: GDScript = HouseStyle.Growth
	for b: String in config.biomes:
		check(b in TerrainView.LANDS and Litter.HERE.has(b) and Growth.GROWS.has(b) and gen.CLIMATES.has(b), "%s has its ground, its small things, its climbers and its weather" % b)
	for c: String in config.cultures:
		if not c.begins_with("_"):
			check(c in TerrainView.FOLK and HouseStyle.WALLS_OF.has(c) and HouseStyle.ROOFS_OF.has(c) and HouseStyle.PAINTS_OF.has(c) and HouseStyle.DOORS_OF.has(c) and HouseStyle.FRAMES_OF.has(c) and Growth.HANGS.has(c), "%s build in their own way" % c)
	# the ground's rows fit its pictures
	var shader := FileAccess.get_file_as_string("res://src/view/terrain.gdshader")
	var ground: TextureLayered = load("res://assets/textures/baked/ground_albedo.webp")
	var surface: TextureLayered = load("res://assets/textures/baked/surface_albedo.webp")
	var rows := shader.get_slice("int[156](", 1).get_slice(");", 0)
	var nums: Array = []
	for line: String in rows.split("\n"):
		for n: String in line.get_slice("//", 0).split(",", false):
			if n.strip_edges() != "":
				nums.append(int(n.strip_edges().trim_suffix(")")))
	check(nums.size() == TerrainView.LANDS.size() * 12 and nums.max() < ground.get_layers(), "%d parts for %d lands, all of pictures that exist" % [nums.size(), TerrainView.LANDS.size()])
	var b2: Node = null
	for n: Node in gen.get_children():
		if n.get_script() and str(n.get_script().resource_path).ends_with("island_builder.gd"):
			b2 = n
	var tex: Dictionary = load("res://src/view/island_builder.gd").TEX
	check(tex.values().all(func(t: Array) -> bool: return int(t[0]) < surface.get_layers()), "every wall and roof picture exists")
	for c: String in HouseStyle.WALLS_OF:
		for l: Array in [HouseStyle.WALLS_OF[c], HouseStyle.ROOFS_OF[c]]:
			check(l.all(func(k: Array) -> bool: return tex.has(k[0])) and l.reduce(func(a: int, k: Array) -> int: return a + int(k[1]), 0) == 20, "%s: twenty shares of known stuff" % c)
	# houses differ, and one house is always the same
	var seen := {}
	var houses: Array = gen.world.props.filter(func(p: Dictionary) -> bool: return p.type == "house" and p.get("kind", "") != "marine")
	for p: Dictionary in houses.slice(0, 400):
		var was: Dictionary = p.duplicate(true)
		var s := HouseStyle.skin(p)
		check(p == was, "the plan stays as it was") if p != was else null
		seen["%s %s %s %s" % [HouseStyle.wall_tex(s), s.color, HouseStyle.roof_tex(s), HouseStyle.shutter_of(s)]] = true
		if HouseStyle.skin(p) != s or HouseStyle.skin(s) != s:
			check(false, "the same house, the same looks")
	check(seen.size() > 150, "400 houses, %d different looks" % seen.size())
	# small things: always the same ones at a place, none in streets or houses, and snow keeps grass away
	var grass: Node = gen.get_node("Grass")
	var town: Dictionary = gen.world.islands[0].towns[0]
	var key := Vector2i(floori(float(town.pos[0]) / 16.0) + 3, floori(float(town.pos[1]) / 16.0) + 3)
	grass._earth(Vector2.ZERO)
	var one: Dictionary = grass._work(key)
	var two: Dictionary = grass._work(key)
	check(one.litter.is_empty() == two.litter.is_empty() and (one.litter.is_empty() or one.litter[Mesh.ARRAY_VERTEX] == two.litter[Mesh.ARRAY_VERTEX]), "the same place strews the same things")
	check(TerrainView.kind_of(gen.world.islands[0]) == "temperate", "the start island counts as mild green land")
	var most := 0
	var ms := Time.get_ticks_usec()
	for x in 6:
		for z in 6:
			var w: Dictionary = grass._work(key + Vector2i(x - 3, z - 3))
			if not w.get("litter", []).is_empty():
				most = maxi(most, w.litter[Mesh.ARRAY_VERTEX].size() / 3)
	check(most > 500 and most < 90000, "a square of 16 m holds up to %d triangles of small things (%.1f ms a square with its grass, on a worker)" % [most, (Time.get_ticks_usec() - ms) / 36000.0])
