extends "res://tests/test_base.gd"
## House walls are worked out once (facade.gd): kept in memory, written to disk with the save, read back from there
## (2026-12-14, developer: "stored in RAM and then when saved on disk").


func run() -> void:
	var Cache: GDScript = load("res://src/view/building_cache.gd")
	var Facade: GDScript = load("res://src/view/facade.gd")
	Cache.dir = "user://test_buildings"
	Cache.open(4242, 99, [])
	var p := {"name": "TestHouse", "size": [8.0, 6.0, 6.0], "floors": 2, "roof_style": "pitched"}
	var a: Dictionary = Facade.arrays(p, 0.3, 3.4, Vector2(1.6, 2.4), 0)
	check(not a.wall.is_empty() and not a.stone.is_empty(), "a house's ground floor has wall and stone surfaces")
	var verts: PackedVector3Array = a.wall[Mesh.ARRAY_VERTEX]
	var holes := 0
	for v in verts:  # the door's sides reach right through the wall
		if absf(v.x) > 0.79 and absf(v.x) < 0.81 and v.z < 3.0 - 0.29 and v.z > 2.69:
			holes += 1
	check(holes > 0, "the door is a real hole: its sides go through the wall's thickness (%d corners)" % holes)
	check(Cache.size() == 1, "it is kept in memory")
	Cache.save()
	check(FileAccess.file_exists(Cache._path()), "saving writes it to disk")
	Cache.close()
	Cache.open(4242, 99, [])
	var back: Variant = Cache.fetch("TestHouse|[8.0, 6.0, 6.0]|pitched|2|0")
	check(back is Dictionary and (back.wall[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() == verts.size(), "read back from disk, the same mesh")
	DirAccess.remove_absolute(Cache._path())
	# the grammar: the same seed builds the same house; many seeds, many kinds of house
	var styles := {}
	var layouts := {}
	for k in 60:
		var q := {"name": "Kit%d" % k, "size": [9.0, 7.0, 7.0], "floors": 2, "roof_style": "pitched"}
		styles[Facade.style_of(q)] = true
		var once: RefCounted = Facade.new()
		once._grammar(q)
		layouts[str([once.style, once.rows, snappedf(once.bay_w, 0.1), once.shutters, once.quoins])] = true
	check(styles.size() >= 4, "the seeds pick %d different styles (plain, classical, timber, townhouse...)" % styles.size())
	check(layouts.size() >= 30, "60 houses of the same size come out as %d different layouts" % layouts.size())
	var again: RefCounted = Facade.new()
	again._grammar({"name": "Kit7", "roof_style": "pitched", "floors": 2})
	var first: RefCounted = Facade.new()
	first._grammar({"name": "Kit7", "roof_style": "pitched", "floors": 2})
	check(again.style == first.style and again.rows == first.rows and again.bay_w == first.bay_w, "the same seed always builds the same house")
	# real masonry (masonry_view.gd): bricks and stones stand out of the wall, never across the door
	for kind: String in ["brick", "stone", "boards", "plaster"]:
		var r: Array = Facade.relief_arrays(p, 0.3, 3.4, Vector2(1.6, 2.4), 0, kind, 1.25).relief
		var rv: PackedVector3Array = r[Mesh.ARRAY_VERTEX] if not r.is_empty() else PackedVector3Array()
		var in_door := 0
		var out_max := 0.0
		for v: Vector3 in rv:
			if v.z > 3.0 + 0.001 and absf(v.x) < 0.8 - 0.02 and v.y < 2.4 - 0.02:
				in_door += 1
			if absf(v.z) > 2.9:
				out_max = maxf(out_max, absf(v.z) - 3.0)
		check(rv.size() > 300, "%s: the ground floor gets %d corners of masonry" % [kind, rv.size()])
		check(in_door == 0, "%s: none of it across the door (%d corners)" % [kind, in_door])
		check(out_max > 0.01 and out_max < 0.07, "%s: it stands %.3f m out of the wall" % [kind, out_max])
	var ry: Array = Facade.relief_arrays(p, 0.3, 3.4, Vector2(1.6, 2.4), 0, "brick", 1.25).relief
	var top := 1.0
	for v: Vector3 in (ry[Mesh.ARRAY_VERTEX] as PackedVector3Array):
		if v.y > 0.5 and v.y < 1.0 and v.z > 3.01:
			var c := fposmod(v.y + 1.25 - Facade.BRICK_PHASE, Facade.BRICK_COURSE)
			top = minf(top, minf(c, Facade.BRICK_COURSE - c))
	check(top > 0.004 and top < 0.5, "brick edges keep %.4f m clear of the photo's mortar lines (the joint is real)" % top)
	var bare := 0
	for i in 40:  # plaster: some walls broken down to the rubble, never all of them
		var q := {"name": "Plastered%d" % i, "size": [8.0, 6.0, 6.0], "floors": 2, "roof_style": "pitched"}
		if not (Facade.relief_arrays(q, 0.3, 3.4, Vector2(1.6, 2.4), 0, "plaster", 0.0).stone as Array).is_empty():
			bare += 1
	check(bare > 5 and bare < 40, "%d of 40 plastered houses show rubble where the plaster fell away" % bare)
