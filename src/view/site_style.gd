extends RefCounted
## The same care house_style.gd gives house fronts, for everything else (2026-12-10): market stalls, towers, walls,
## Marine buildings, shipyards and the inside of houses. `b` is island_builder.gd (its _box/_mesh). Plain unnamed
## boxes (merged into few draw calls); which goods a stall shows comes from its name, never a random draw.

const SkyView := preload("res://src/view/sky.gd")
const Cloth := preload("res://src/view/cloth.gd")

const WOOD := "#5c3a1e"
const PLANK := "#8a6a42"
const STONE := "#7d7466"
const NAVY := "#34455f"
const Props := preload("res://src/view/props.gd")
const Worksite := preload("res://src/view/worksite.gd")
const GOODS := ["#8d4336", "#ab8c50", "#59603f", "#9c5844", "#d3c8b2", "#5d3f42"]  # (natural dyes: docs/STYLE.md)


static func _pick(name: String, what: String, n: int) -> int:
	return posmod(hash(name + "/" + what), n)


## A banner or valance that stirs in the wind (its own node, so it is never merged into the walls).
static func _hang(body: Node3D, width: float, drop: float, top: Vector3, color: Color, taper: float) -> MeshInstance3D:
	var cloth := Cloth.sheet(width, drop, color, taper)
	cloth.name = "Hanging"
	cloth.position = top
	cloth.visibility_range_end = 120.0
	body.add_child(cloth, true)
	return cloth


## A market stall: crates of goods in front, sacks and a barrel beside it, a lantern on a post.
static func stall(b: Node3D, body: Node3D, size: Vector3, name: String) -> void:
	var front := size.z / 2.0 + 0.45
	for k in 7:  # a valance of cloth flaps along the front
		var tone: String = GOODS[_pick(name, "valance", GOODS.size())] if k % 2 == 0 else "#e4dcc4"
		_hang(body, size.x / 7.0, 0.42, Vector3((k - 3) * size.x / 7.0, size.y + 0.05, size.z / 2.0 + 0.08), Color(tone), 0.55)
	# what is for sale today: boxes and baskets of real fruit and roots, before the counter and on it
	var goods := ["apple", "onion", "potato", "lemon", "lime"]
	for k in 3:
		var x := (k - 1) * size.x * 0.33
		var box: String = ["crate_open", "basket_a", "crate_open"][_pick(name, "box%d" % k, 3)]
		Props.put(body, box, Vector3(x, 0.0, front), PI / 2.0 if box == "crate_open" else 0.0, true, 0.78 if box == "crate_open" else 1.7)
		Worksite._heap(body, goods[_pick(name, "good%d" % k, goods.size())], Vector3(x, 0.24 if box == "crate_open" else 0.13, front), Vector2(0.33, 0.10) if box == "crate_open" else Vector2(0.22, 0.16), 26, 1.1)
	for k in 2:
		Props.put(body, "basket_a", Vector3(-0.75 + 1.4 * k, 0.94, 0.62), 0.0, false, 1.0)
		Worksite._heap(body, goods[_pick(name, "top%d" % k, goods.size())], Vector3(-0.75 + 1.4 * k, 1.0, 0.62), Vector2(0.13, 0.09), 14, 1.0)
	Props.put(body, "bananas", Vector3(0.0, 0.94, 0.5), 0.7, false, 1.1)
	Props.put(body, ["jug", "vase", "pot"][_pick(name, "pot", 3)].replace("jug", "vase"), Vector3(1.25, 0.94, 0.55), 0.4, false, 1.0)
	Props.put(body, "barrel_b", Vector3(size.x / 2.0 + 0.62, 0.0, -0.35), 0.8)
	Props.put(body, "basket_b", Vector3(-size.x / 2.0 - 0.55, 0.0, 0.45), 0.5, true, 1.9)
	lamp_post(b, body, Vector3(size.x / 2.0 + 0.4, 0, front), Vector3(-0.42, 0, 0))


## A post with a lantern hanging from its arm (`arm` = which way, how far).
static func lamp_post(b: Node3D, body: Node3D, at: Vector3, arm: Vector3, high := 2.6) -> void:
	b._box(body, Vector3(0.11, high, 0.11), at + Vector3(0, high / 2.0, 0), WOOD, false, "Wood")
	b._box(body, Vector3(0.17, 0.12, 0.17), at + Vector3(0, 0.06, 0), WOOD, false, "Wood")
	b._box(body, Vector3(maxf(absf(arm.x), 0.07), 0.07, maxf(absf(arm.z), 0.07)), at + arm / 2.0 + Vector3(0, high - 0.12, 0), WOOD, false, "Wood")
	Props.lantern(body, at + arm * 0.86 + Vector3(0, high - 0.17, 0))


## A round tower: stone foot, a gallery under the roof with teeth, arrow slits, a door.
static func tower(b: Node3D, body: Node3D, radius: float, height: float) -> void:
	for ring: Array in [[0.5, radius * 1.1, 1.0], [height * 0.55, radius * 0.94, 0.25], [height - 0.6, radius * 1.05, 0.5]]:
		var m := CylinderMesh.new()
		m.top_radius = ring[1]
		m.bottom_radius = ring[1]
		m.height = ring[2]
		b._mesh(body, m, Vector3(0, ring[0], 0), "#8d8576", "Rock058")
	for i in 12:
		var a := TAU * i / 12.0
		b._box(body, Vector3(0.4, 0.55, 0.4), Vector3(sin(a) * radius * 0.98, height - 0.08, cos(a) * radius * 0.98), "#d6d0c2", false, "Plaster007")
	for level in range(1, int(height / 3.5)):
		var y := level * 3.5
		var out := radius * (1.0 - 0.2 * y / height) + 0.02
		for i in 4:
			var a := TAU * i / 4.0 + level * 0.7
			b._box(body, Vector3(0.24, 0.8, 0.24), Vector3(sin(a) * (out - 0.08), y, cos(a) * (out - 0.08)), "#1c1712", false)
	b._box(body, Vector3(1.2, 2.1, 0.3), Vector3(0, 1.05, radius * 0.97), "#3f2a18", false, "Planks037A")
	b._box(body, Vector3(1.6, 0.25, 0.5), Vector3(0, 2.25, radius * 0.97), STONE, false, "Rock058")


## A wall: battlements along the top, a thicker foot, a buttress every few metres on both faces.
static func wall(b: Node3D, body: Node3D, length: float, height: float, thick: float) -> void:
	var teeth := maxi(int(length / 1.6), 1)
	for i in teeth:
		var z := -length / 2.0 + (i + 0.5) * length / teeth
		for side in [-1.0, 1.0]:
			b._box(body, Vector3(0.3, 0.55, 0.8), Vector3(side * thick / 2.0, height + 0.65, z), "#d6d0c2", false, "Plaster007")
	b._box(body, Vector3(thick + 0.35, 0.7, length), Vector3(0, 0.1, 0), STONE, false, "Rock058")
	for i in range(1, maxi(int(length / 6.0), 1)):
		var z := -length / 2.0 + i * length / maxi(int(length / 6.0), 1)
		for side in [-1.0, 1.0]:
			b._box(body, Vector3(0.45, height * 0.75, 0.8), Vector3(side * (thick / 2.0 + 0.2), height * 0.375 - 0.2, z), STONE, false, "Rock058")


## What marks a building as the Marines': a blue band, pillars and a lintel at the door, two long banners.
static func marine(b: Node3D, body: Node3D, size: Vector3) -> void:
	var half := size / 2.0
	var top: Node3D = body.get_node("Top")
	b._box(top, Vector3(size.x + 0.12, 0.45, size.z + 0.12), Vector3(0, size.y - 0.35, 0), NAVY, false, "Plaster007")
	for side in [-1.0, 1.0]:
		b._box(body, Vector3(0.35, 3.0, 0.35), Vector3(side * 1.25, 1.5, half.z + 0.45), "#e8e4da", false, "Plaster007")
		var x: float = side * maxf(half.x * 0.72, 2.0)
		var drop := minf(size.y - 1.4, 5.0)
		var banner := _hang(body, 0.9, drop, Vector3(x, size.y - 0.8, half.z + 0.2), Color(NAVY), 1.0)
		banner.material_override = Cloth.striped(Color(NAVY), Color("#e8e4da"))
		b._box(body, Vector3(1.1, 0.1, 0.12), Vector3(x, size.y - 0.75, half.z + 0.12), WOOD, false)
	b._box(body, Vector3(3.1, 0.35, 0.9), Vector3(0, 3.15, half.z + 0.35), "#e8e4da", false, "Plaster007")
	b._box(body, Vector3(1.4, 0.5, 0.08), Vector3(0, 3.55, half.z + 0.1), "#d8b24a", false)


## Round the slipway: an open shed, stacked timber, a crane with a load, barrels, a workbench.
static func yard(b: Node3D, body: Node3D) -> void:
	for x in [6.5, 11.5]:
		for z in [-8.0, -2.0]:
			b._box(body, Vector3(0.3, 3.2, 0.3), Vector3(x, 1.6, z), WOOD, true, "Planks037A")
	for side in [-1.0, 1.0]:
		b._box(body, Vector3(3.1, 0.15, 7.0), Vector3(9.0 + side * 1.45, 3.55, -5.0), "#7a3b32", false, "Planks037A")
		(body.get_child(body.get_child_count() - 1) as Node3D).rotation.z = -side * 0.28
	b._box(body, Vector3(3.0, 0.15, 1.1), Vector3(9.0, 0.95, -6.5), PLANK, true, "Planks037A")  # the bench
	for i in 12:  # timber
		b._box(body, Vector3(0.35, 0.3, 5.0), Vector3(-9.5 + 0.4 * (i % 5) + 0.2 * (i / 5), 0.15 + 0.31 * (i / 5), 1.0), PLANK if i % 2 == 0 else WOOD, false, "Planks037A")
	b._box(body, Vector3(1.9, 0.9, 5.0), Vector3(-8.7, 0.45, 1.0), PLANK, true)
	(body.get_child(body.get_child_count() - 2) as Node3D).visible = false  # (that box is only there to be solid)
	b._box(body, Vector3(0.4, 5.5, 0.4), Vector3(6.2, 2.75, 3.0), WOOD, true, "Planks037A")  # the crane
	b._box(body, Vector3(4.0, 0.25, 0.25), Vector3(4.4, 5.4, 3.0), WOOD, false, "Planks037A")
	b._box(body, Vector3(0.05, 2.2, 0.05), Vector3(2.7, 4.2, 3.0), "#b79a6a", false)
	b._box(body, Vector3(0.9, 0.7, 0.9), Vector3(2.7, 2.75, 3.0), PLANK, false, "Planks037A")
	for k in 3:
		var barrel := CylinderMesh.new()
		barrel.top_radius = 0.38
		barrel.bottom_radius = 0.38
		barrel.height = 1.0
		b._mesh(body, barrel, Vector3(6.4 + 0.85 * k, 0.5, -1.0), PLANK, "Planks037A")


## Inside the ground floor: a hearth with firewood, shelves of crockery, a laid table, a rug, curtains, a sideboard and
## what a household keeps along its walls. It leaves the windows free (`panes`: the ground floor's, facade.gd) and the way
## from the door to the bed.
static func interior(b: Node3D, house: Node3D, half: Vector3, name: String, panes := [], kind := "") -> void:
	var body := Node3D.new()  # its own node: drawn only near (world_gen.INDOOR_RANGE)
	body.name = "Inside"
	house.add_child(body)
	var windows := {"front": [], "back": [], "left": [], "right": []}  # [middle along the wall, half its width, middle's height, height]
	for pane: Array in panes:
		var n: Vector3 = pane[1]
		var c: Vector3 = pane[0]
		var side := ("front" if n.z > 0.0 else "back") if absf(n.z) > 0.5 else ("right" if n.x > 0.0 else "left")
		windows[side].append([c.x if absf(n.z) > 0.5 else c.z, float(pane[2]) / 2.0, c.y, float(pane[3])])
	var wall_x := half.x - 0.3
	var cloth: String = GOODS[_pick(name, "rug", GOODS.size())]
	var rug := Vector2(minf(half.x, 2.4), minf(half.z, 1.8))
	b._box(body, Vector3(rug.x, 0.02, rug.y), Vector3(0, 0.11, 0.4), cloth, false, "Canvas")
	b._box(body, Vector3(rug.x - 0.3, 0.02, rug.y - 0.3), Vector3(0, 0.114, 0.4), "#b8a47e", false, "Canvas")
	b._box(body, Vector3(rug.x - 0.5, 0.02, rug.y - 0.5), Vector3(0, 0.118, 0.4), cloth, false, "Canvas")
	# the hearth on the right wall, toward the front: jambs, a lintel, the chimney breast, logs waiting (they glow at night)
	var z := _free(windows.right, minf(half.z - 1.4, 2.0), 0.95, minf(1.4, half.z - 1.3), half.z - 1.2)
	b._box(body, Vector3(0.95, 0.05, 1.7), Vector3(wall_x - 0.4, 0.12, z), STONE, false, "Stone")
	for sz: float in [-0.62, 0.62]:
		b._box(body, Vector3(0.5, 1.1, 0.36), Vector3(wall_x - 0.25, 0.65, z + sz), STONE, false, "Rubble")
	b._box(body, Vector3(0.5, 0.34, 1.6), Vector3(wall_x - 0.25, 1.36, z), STONE, false, "Rubble")
	b._box(body, Vector3(0.06, 1.05, 0.9), Vector3(wall_x - 0.03, 0.63, z), "#14100c", false)
	b._box(body, Vector3(0.62, 0.09, 1.8), Vector3(wall_x - 0.29, 1.58, z), WOOD, false, "Wood")
	b._box(body, Vector3(0.36, 1.7, 1.1), Vector3(wall_x - 0.18, 2.48, z), STONE, false, "Rubble")
	for k in 3:
		Props.put(body, "branch_b", Vector3(wall_x - 0.3 + 0.04 * k, 0.2 + 0.05 * k, z - 0.2 + 0.2 * k), 0.4 * k - 0.4, false, 0.62)
	SkyView.pane(body, Vector3(0.06, 0.16, 0.42), Vector3(wall_x - 0.2, 0.3, z), true, true)
	Props.put(body, "pot", Vector3(wall_x - 0.3, 1.63, z - 0.55), 0.5, false, 0.7)
	Props.put(body, "candles", Vector3(wall_x - 0.3, 1.63, z + 0.45), 1.2, false, 0.8)
	var shelf := _free(windows.right, -half.z * 0.45, 0.85, -half.z + 1.5, -0.5)
	for row in 2:
		var y := 1.45 + 0.5 * row
		b._box(body, Vector3(0.3, 0.05, 1.6), Vector3(wall_x - 0.15, y, shelf), PLANK, false, "Planks037A")
		for sz: float in [-0.6, 0.6]:
			b._box(body, Vector3(0.24, 0.16, 0.04), Vector3(wall_x - 0.12, y - 0.1, shelf + sz), PLANK, false, "Wood")
		for i in 5:
			var what: String = ["pot", "bowl", "vase", "goblet_b", "plate", "basket_a", ""][_pick(name, "jar%d%d" % [row, i], 7)]
			if what != "":
				Props.put(body, what, Vector3(wall_x - 0.16, y + 0.03, shelf - 0.62 + 0.31 * i), 0.7 * i, false, {"basket_a": 0.75, "plate": 0.9, "vase": 0.8}.get(what, 0.85))
	if half.x >= 3.0:  # stools at the table, a candle on it
		for dz in [-0.75, 0.75]:
			Props.put(body, "stool", Vector3(half.x - 1.3, 0.1, 0.3 + dz), 0.4 + dz)
		Props.put(body, "candle", Vector3(half.x - 1.3, 0.9, 0.3), 0.0, false, 0.8)
		Props.put(body, "plate", Vector3(half.x - 1.55, 0.9, 0.05), 0.3, false)
		Props.put(body, ["goblet_b", "bowl", "board"][_pick(name, "laid", 3)], Vector3(half.x - 1.1, 0.9, 0.55), 0.9, false)
	b._box(body, Vector3(0.015, 0.5, 0.015), Vector3(0, 2.95, 0), "#1c1712", false)
	Props.lantern(body, Vector3(0, 2.72, 0), false)
	for w: Array in windows.front:  # curtains on a rod
		for edge: float in [-1.0, 1.0]:
			b._box(body, Vector3(0.2, float(w[3]) + 0.3, 0.05), Vector3(float(w[0]) + edge * (float(w[1]) + 0.05), float(w[2]) - 0.04, half.z - 0.35), cloth, false, "Canvas")
		b._box(body, Vector3(float(w[1]) * 2.0 + 0.5, 0.03, 0.03), Vector3(float(w[0]), float(w[2]) + float(w[3]) / 2.0 + 0.12, half.z - 0.35), WOOD, false, "Wood")
	# along the walls: what the household keeps. One floor: the left wall is free; more: the stairs run there
	var keeps := ["barrel_a", "crate_a", "basket_b", "tub", "bucket_a", "barrel_c", "basket_open", "crate_b"]
	var stairs := house.has_node("Storey1")
	if not stairs:
		if half.z >= 2.6:
			Props.put(body, "bench", Vector3(-half.x + 0.6, 0.1, 0.1), PI / 2.0)  # a painted sideboard
			Props.put(body, ["vase", "bowl", "candelabra"][_pick(name, "board", 3)], Vector3(-half.x + 0.62, 0.755, 0.25), 0.6, false, 0.9)
		Props.put(body, keeps[_pick(name, "left", keeps.size())], Vector3(-half.x + 0.75, 0.1, half.z - 0.85), 0.5)
	var gap := Vector2(0.95 if stairs else -half.x + 2.0, half.x - 1.75)  # the back wall between the bed and the chest
	if half.x > 5.4 and half.z > 3.4:
		_hall(b, house, body, half, name, kind == "marine", z)
	elif gap.y - gap.x > 0.7:
		Props.put(body, keeps[_pick(name, "back", keeps.size())], Vector3((gap.x + gap.y) / 2.0, 0.1, -half.z + 0.8), 1.0)
	if half.x - 0.8 > 2.0 and has_room(half.z, z):
		Props.put(body, "broom", Vector3(half.x * 0.5 + 0.4, 0.1, half.z - 0.42), 0.15, false)


## A big hall is no bare floor: rows of posts, and between them bunks and mess tables (Marines) or tables to eat and
## drink at, with stores along the walls. The way in from the door, the bed and the hearth stay free.
static func _hall(b: Node3D, house: Node3D, body: Node3D, half: Vector3, name: String, marine: bool, hearth: float) -> void:
	var stairs := 1.6 if house.has_node("Storey1") else 0.0
	var xs: Array[float] = []
	var step := 4.4
	var x0 := 2.4
	while x0 < half.x - 1.8:
		xs.append(x0)
		if -x0 > -half.x + 1.4 + stairs:
			xs.append(-x0)
		x0 += step
	var zs: Array[float] = []
	var z0 := -half.z + 3.2
	while z0 < half.z - 1.6:
		zs.append(z0)
		z0 += 3.8
	for x: float in xs:
		for z: float in zs:
			b._box(body, Vector3(0.26, 3.2, 0.26), Vector3(x, 1.7, z), WOOD, true, "Wood", house)
			b._box(body, Vector3(0.42, 0.16, 0.42), Vector3(x, 0.18, z), STONE, false, "Stone")
			for turn: float in [-1.0, 1.0]:  # braces up to the beams
				b._box(body, Vector3(0.9, 0.1, 0.1), Vector3(x + turn * 0.42, 3.02, z), WOOD, false, "Wood")
	if zs.size() < 2:  # long and shallow: a row along the back wall
		for k in int(half.x * 2.0 / 1.7):
			var at := Vector3(-half.x + 1.2 + stairs + 1.7 * k, 0.1, -half.z + 1.4)
			if absf(at.x) < 1.6 or at.x > half.x - 2.2:
				continue
			if marine:
				_bunk(b, body, at)
				Props.put(body, "chest", at + Vector3(0, 0, 1.35), PI, true, 0.65)
			elif _pick(name, "row%d" % k, 3) > 0:
				Props.put(body, ["barrel_a", "crate_a", "barrel_c", "crate_b", "tub", "barrel_b"][_pick(name, "keep%d" % k, 6)], at - Vector3(0, 0, 0.6), 0.3 * k)
		return
	var n := 0
	for x: float in xs:
		for i in zs.size() - 1:
			var at := Vector3(x, 0.1, (zs[i] + zs[i + 1]) / 2.0)
			n += 1
			if at.x > half.x - 3.4 and absf(at.z - hearth) < 2.4 or at.distance_to(Vector3(half.x - 1.3, 0.1, 0.3)) < 2.6:
				continue
			var roll := _pick(name, "bay%d" % n, 6)
			if marine and at.z < 0.6:  # two bunks head to foot against the post
				for side: float in [-0.75, 0.75]:
					_bunk(b, body, at + Vector3(side, 0, 0))
				Props.put(body, "chest", at + Vector3(0, 0, 1.35), PI, true, 0.7)
			elif roll < 4:  # a table with things on it, stools round it
				var round_top := not marine and roll < 2
				Props.put(body, "table_round" if round_top else "table", at, 0.0 if round_top else PI / 2.0)
				for k in 3 if round_top else 4:
					var a := TAU * k / 3.0 + 0.4 if round_top else (PI / 2.0 if k < 2 else -PI / 2.0)
					var off := Vector3(sin(a), 0, cos(a)) * 0.82 + (Vector3.ZERO if round_top else Vector3(0, 0, 0.32 if k % 2 == 0 else -0.32))
					Props.put(body, "stool", at + off, a * 1.7)
				for k in 3:
					Props.put(body, ["goblet", "plate", "bowl", "goblet_b", "candle"][_pick(name, "on%d%d" % [n, k], 5)], at + Vector3(0.2 * cos(2.1 * k), 0.75 if round_top else 0.8, 0.24 * sin(2.1 * k)), 0.8 * k, false, 0.9)
			elif roll == 4:
				var stack := Props.goods("stores")
				stack.position = at
				body.add_child(stack)
	for k in int(half.x * 2.0 / 2.6):  # stores along the back wall
		var x := -half.x + 1.4 + stairs + 2.6 * k
		if absf(x) > 1.9 and x < half.x - 2.0 and _pick(name, "wall%d" % k, 3) > 0:
			Props.put(body, ["barrel_a", "crate_a", "barrel_c", "crate_b", "tub", "barrel_b"][_pick(name, "keep%d" % k, 6)], Vector3(x, 0.1, -half.z + 0.85), 0.3 * k)


static func _bunk(b: Node3D, body: Node3D, at: Vector3) -> void:
	var bunk := StaticBody3D.new()
	bunk.name = "Bunk"
	bunk.add_to_group("prop")
	bunk.position = at
	body.add_child(bunk, true)
	b._bed(bunk, Vector3(0.9, 0.5, 2.0))


## Is there room for something beside the hearth, by the front wall?
static func has_room(deep: float, hearth: float) -> bool:
	return deep - hearth > 0.6


## The place nearest `want` along a wall where something `reach` wide to each side covers no window (or `want` itself).
static func _free(windows: Array, want: float, reach: float, from: float, to: float) -> float:
	var best := want
	var least := INF
	for k in int(maxf(to - from, 0.0) / 0.15) + 1:
		var at := from + 0.15 * k
		var clear := windows.all(func(w: Array) -> bool: return absf(float(w[0]) - at) > float(w[1]) + reach - 0.12)
		if clear and absf(at - want) < least:
			least = absf(at - want)
			best = at
	return best


## The town square's fountain (art pass, 2026-12-14; it was a pack model that looked like a paddling pool): an
## eight-sided basin of cut stone with a rim to sit on, water in it, a pillar with an upper bowl that spills over.
## Solid: the basin (you walk round it, or climb onto the rim). About 2.8 m across the basin's outside.
static var _fountain: ArrayMesh


static func fountain(b: Node3D, body: Node3D) -> void:
	var r := 2.6
	if _fountain == null:  # turned stone: an eight-sided basin with a moulded foot and rim, a baluster, a bowl, a finial
		var m = load("res://src/view/prop_maker.gd").Maker.new(1)
		var basin := []
		for q: Array in [[2.98, 0.0], [2.98, 0.10], [2.86, 0.16], [2.80, 0.24], [2.80, 0.60], [2.85, 0.66], [2.93, 0.70], [2.93, 0.79], [2.87, 0.83], [2.42, 0.83], [2.37, 0.79], [2.37, 0.70], [2.43, 0.66], [2.43, 0.14], [0.3, 0.14]]:
			basin.append([float(q[0]) / cos(PI / 8.0), q[1]])
		m.lathe("stone", Vector3.ZERO, basin, 8, false, Basis(Vector3.UP, PI / 8.0))
		m.lathe("stone", Vector3.ZERO, [[0.46, 0.13], [0.46, 0.22], [0.37, 0.27], [0.28, 0.35], [0.245, 0.5], [0.29, 0.72], [0.33, 0.95], [0.30, 1.16], [0.22, 1.38], [0.20, 1.48], [0.27, 1.54], [0.31, 1.60], [0.46, 1.65], [0.69, 1.76], [0.85, 1.90], [0.91, 1.965], [0.91, 2.0], [0.85, 2.015], [0.80, 1.97], [0.60, 1.88], [0.20, 1.84], [0.14, 1.96], [0.10, 2.06], [0.12, 2.13], [0.155, 2.2], [0.15, 2.28], [0.09, 2.36], [0.04, 2.42]], 28, true)
		_fountain = m.commit()
	var stone := MeshInstance3D.new()
	stone.name = "Fountain"
	stone.mesh = _fountain
	body.add_child(stone)
	_pool(body, r - 0.15, 0.55, 1.15, 8, PI / 8.0)  # the basin's water (the spill from the bowl lands 1.15 m out)
	_pool(body, 0.8, 1.985, 0.3, 24, 0.0)  # the bowl's water, brim-full (the jet falls back into its middle)
	_sheet(body)
	_falls(body)
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = r + 0.2
	shape.height = 0.82
	col.shape = shape
	col.position.y = 0.41
	body.add_child(col)


## A fountain's water surface: a flat disc at `y`, fountain_water.gdshader (see through, rings from `land`, foam).
static func _pool(body: Node3D, radius: float, y: float, land: float, sides: int, turn: float) -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.02
	disc.radial_segments = sides
	disc.rings = 1
	var water := MeshInstance3D.new()
	water.name = "Water"  # (named: the box merger leaves it alone)
	water.mesh = disc
	water.position.y = y
	water.rotation.y = turn
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://src/view/fountain_water.gdshader")
	mat.set_shader_parameter("land", land)
	water.material_override = mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(water, true)


## The water that moves: a jet up out of the spout falling back into the bowl, and a sheet spilling all round the bowl's
## lip into the basin. GPU particles (drops under gravity), drawn within 70 m.
static func _falls(body: Node3D) -> void:
	var drop := QuadMesh.new()
	drop.size = Vector2(0.016, 0.06)  # a falling drop is a streak
	var dm := StandardMaterial3D.new()
	dm.albedo_texture = preload("res://src/view/terrain_view.gd")._drop_texture()
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dm.vertex_color_use_as_albedo = true
	dm.albedo_color = Color(0.9, 0.95, 1.0, 0.5)
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED  # (lit drops facing the camera came out dark: water drops glint)
	drop.material = dm
	for spill in [false, true]:
		var pm := ParticleProcessMaterial.new()
		pm.gravity = Vector3(0, -9.8, 0)
		if spill:  # over the whole lip, outward
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
			pm.emission_ring_axis = Vector3.UP
			pm.emission_ring_radius = 0.86
			pm.emission_ring_inner_radius = 0.82
			pm.emission_ring_height = 0.01
			pm.direction = Vector3(0, -1, 0)
			pm.spread = 5.0
			pm.initial_velocity_min = 0.0
			pm.initial_velocity_max = 0.1
			pm.radial_velocity_min = 0.45
			pm.radial_velocity_max = 0.6
		else:  # straight up out of the spout, opening a little
			pm.direction = Vector3.UP
			pm.spread = 7.0
			pm.initial_velocity_min = 2.6
			pm.initial_velocity_max = 2.9
		pm.scale_min = 0.6
		pm.scale_max = 1.3
		var fade := Gradient.new()
		fade.set_color(0, Color(1, 1, 1, 0.9))
		fade.set_color(1, Color(1, 1, 1, 0.5))
		var ramp := GradientTexture1D.new()
		ramp.gradient = fade
		pm.color_ramp = ramp
		var gp := GPUParticles3D.new()
		gp.name = "Spill" if spill else "Jet"
		gp.process_material = pm
		gp.draw_pass_1 = drop
		gp.amount = 420 if spill else 260  # (the spill's drops are its spray: the sheet itself is _sheet)
		gp.lifetime = 0.62 if spill else 0.72
		gp.position = Vector3(0, 2.0 if spill else 2.42, 0)
		gp.visibility_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 3, 4))
		gp.visibility_range_end = 70.0
		gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(gp, true)


## The sheet spilling over the bowl's whole lip: a curtain along the path water falls (out 0.5 m/s, down under gravity)
## from the lip (0.86 m out, 2.0 m up) to the basin's water (0.57 m up), fountain_fall.gdshader streaming down it.
static func _sheet(body: Node3D) -> void:
	const AROUND := 40
	const DOWN := 10
	var t_end := sqrt((2.0 - 0.57) / 4.9)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in AROUND:
		for j in DOWN:
			var quad: Array = []
			for c: Vector2i in [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]:
				var a := TAU * float(c.x) / AROUND
				var t := t_end * float(c.y) / DOWN
				var r := 0.86 + 0.5 * t
				quad.append([Vector3(sin(a) * r, 2.0 - 4.9 * t * t, cos(a) * r), Vector2(float(c.x) / AROUND, float(c.y) / DOWN), Vector3(sin(a), 0.0, cos(a))])
			for k: int in [0, 1, 2, 0, 2, 3]:
				st.set_uv(quad[k][1])
				st.set_normal(quad[k][2])
				st.add_vertex(quad[k][0])
	var mi := MeshInstance3D.new()
	mi.name = "Sheet"
	mi.mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://src/view/fountain_fall.gdshader")
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 90.0
	body.add_child(mi, true)
