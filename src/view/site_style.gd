extends RefCounted
## The same care house_style.gd gives house fronts, for everything else (2026-12-10): market stalls, towers, walls,
## Marine buildings, shipyards and the inside of houses. `b` is island_builder.gd (its _box/_mesh). Plain unnamed
## boxes (merged into few draw calls); which goods a stall shows comes from its name, never a random draw.

const SkyView := preload("res://src/view/sky.gd")
const Cloth := preload("res://src/view/cloth.gd")

const WOOD := "#5c3a1e"
const PLANK := "#8a6a42"
const STONE := "#7d7466"
const NAVY := "#2f4f86"
const GOODS := ["#c8372f", "#e0a526", "#5c9a3a", "#b0623a", "#d9d2c0", "#7a4a8a"]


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
	for k in 3:
		var x := (k - 1) * size.x * 0.33
		b._box(body, Vector3(0.8, 0.45, 0.55), Vector3(x, 0.22, front), PLANK, false, "Planks037A")
		var color: String = GOODS[_pick(name, "crate%d" % k, GOODS.size())]
		for i in 6:
			b._box(body, Vector3(0.2, 0.18, 0.2), Vector3(x - 0.24 + 0.24 * (i % 3), 0.52 + 0.02 * (i % 2), front - 0.11 + 0.22 * (i / 3)), color, false)
	for k in 3:  # sacks
		b._box(body, Vector3(0.55, 0.5 - 0.1 * k, 0.45), Vector3(-size.x / 2.0 - 0.45, 0.25 - 0.05 * k, 0.5 - 0.5 * k), "#b79a6a", false, "Plaster007")
	var barrel := CylinderMesh.new()
	barrel.top_radius = 0.33
	barrel.bottom_radius = 0.33
	barrel.height = 0.9
	b._mesh(body, barrel, Vector3(size.x / 2.0 + 0.5, 0.45, -0.4), PLANK, "Planks037A")
	b._box(body, Vector3(0.1, 2.3, 0.1), Vector3(size.x / 2.0 + 0.4, 1.15, front), WOOD, false)
	SkyView.pane(body, Vector3(0.2, 0.28, 0.2), Vector3(size.x / 2.0 + 0.4, 2.35, front), true)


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


## Inside the ground floor: a rug, a hearth, shelves with jars, stools, a hanging lantern. Against the walls, looks only.
static func interior(b: Node3D, house: Node3D, half: Vector3, name: String) -> void:
	var body := Node3D.new()  # its own node: drawn only near (world_gen.INDOOR_RANGE)
	body.name = "Inside"
	house.add_child(body)
	var wall_x := half.x - 0.3
	var rug: String = ["#8a3b32", "#35597a", "#6a7a3a", "#7a5a8a", "#a0702f"][_pick(name, "rug", 5)]
	b._box(body, Vector3(minf(half.x, 2.4), 0.02, minf(half.z, 1.8)), Vector3(0, 0.11, 0.4), rug, false)
	b._box(body, Vector3(minf(half.x, 2.4) - 0.4, 0.02, minf(half.z, 1.8) - 0.4), Vector3(0, 0.115, 0.4), "#d9c9a0", false)
	b._box(body, Vector3(minf(half.x, 2.4) - 0.8, 0.02, minf(half.z, 1.8) - 0.8), Vector3(0, 0.12, 0.4), rug, false)
	var z := minf(half.z - 1.4, 2.0)  # the hearth, right wall, toward the front
	b._box(body, Vector3(0.5, 1.5, 1.6), Vector3(wall_x - 0.25, 0.85, z), STONE, false, "Rock058")
	b._box(body, Vector3(0.05, 0.7, 0.9), Vector3(wall_x - 0.5, 0.55, z), "#14100c", false)
	SkyView.pane(body, Vector3(0.06, 0.3, 0.6), Vector3(wall_x - 0.53, 0.4, z))
	b._box(body, Vector3(0.65, 0.12, 1.8), Vector3(wall_x - 0.3, 1.65, z), WOOD, false, "Planks037A")
	for row in 2:
		var y := 1.45 + 0.6 * row
		b._box(body, Vector3(0.3, 0.07, 1.6), Vector3(wall_x - 0.15, y, -half.z * 0.45), PLANK, false, "Planks037A")
		for i in 5:
			var tall := 0.16 + 0.06 * _pick(name, "jar%d%d" % [row, i], 4)
			b._box(body, Vector3(0.18, tall, 0.18), Vector3(wall_x - 0.16, y + 0.04 + tall / 2.0, -half.z * 0.45 - 0.62 + 0.31 * i), GOODS[_pick(name, "tint%d%d" % [row, i], GOODS.size())], false)
	if half.x >= 3.0:  # stools at the table, a candle on it
		for dz in [-0.75, 0.75]:
			b._box(body, Vector3(0.45, 0.08, 0.45), Vector3(half.x - 1.3, 0.55, 0.3 + dz), PLANK, false, "Planks037A")
			b._box(body, Vector3(0.1, 0.45, 0.1), Vector3(half.x - 1.3, 0.32, 0.3 + dz), WOOD, false)
		b._box(body, Vector3(0.08, 0.2, 0.08), Vector3(half.x - 1.3, 1.0, 0.3), "#eadfc0", false)
	b._box(body, Vector3(0.04, 0.5, 0.04), Vector3(0, 2.95, 0), "#1c1712", false)
	SkyView.pane(body, Vector3(0.24, 0.3, 0.24), Vector3(0, 2.6, 0))
	for side in [-1.0, 1.0]:  # curtains inside the front windows
		var x: float = side * (0.8 + half.x) / 2.0
		for edge in [-0.55, 0.55]:
			b._box(body, Vector3(0.22, 1.2, 0.05), Vector3(x + edge, 1.6, half.z - 0.33), rug, false)


## The town square's fountain (art pass, 2026-12-14; it was a pack model that looked like a paddling pool): an
## eight-sided basin of cut stone with a rim to sit on, water in it, a pillar with an upper bowl that spills over.
## Solid: the basin (you walk round it, or climb onto the rim). About 2.8 m across the basin's outside.
static func fountain(b: Node3D, body: Node3D) -> void:
	var r := 2.6
	var side := 2.0 * r * tan(PI / 8.0)
	for k in 8:
		var a := float(k) * TAU / 8.0
		var out := Vector3(sin(a), 0, cos(a))
		var holder := Node3D.new()
		holder.rotation.y = a
		holder.position = out * r
		body.add_child(holder)
		b._box(holder, Vector3(side + 0.05, 0.7, 0.35), Vector3(0, 0.35, 0), "#9a9286", false, "Stone")
		b._box(holder, Vector3(side + 0.25, 0.12, 0.55), Vector3(0, 0.76, 0.02), "#b0a898", false, "Stone")  # the rim
	b._box(body, Vector3(r * 2.0, 0.2, r * 2.0), Vector3(0, 0.1, 0), "#7d7466", false, "Stone")  # basin floor
	_pool(body, r - 0.15, 0.55, 1.15, 8, PI / 8.0)  # the basin's water (the spill from the bowl lands 1.15 m out)
	b._box(body, Vector3(0.55, 1.5, 0.55), Vector3(0, 0.95, 0), "#9a9286", false, "Stone")  # the pillar
	var bowl := MeshInstance3D.new()
	var cup := CylinderMesh.new()
	cup.top_radius = 0.85
	cup.bottom_radius = 0.35
	cup.height = 0.35
	cup.radial_segments = 12
	bowl.mesh = cup
	bowl.position.y = 1.8
	bowl.material_override = b._material("#a8a090", "Stone")
	body.add_child(bowl)
	b._box(body, Vector3(0.22, 0.5, 0.22), Vector3(0, 2.15, 0), "#9a9286", false, "Stone")  # the spout
	_pool(body, 0.8, 1.985, 0.3, 12, 0.0)  # the bowl's water, brim-full over its solid top (the jet falls back into its middle)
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
	drop.size = Vector2(0.035, 0.035)
	var dm := StandardMaterial3D.new()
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
