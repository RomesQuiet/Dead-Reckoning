extends Node3D
## Thick grass (and a few wild flowers) on the ground round you (2026-12-10, developer: "add grass"). Looks only:
## no collision, nothing saved. Cells of CELL x CELL metres, built nearest first (one a frame), freed when far.
## The same cell always grows the same blades. Nothing grows through houses, streets, stalls or docks.

const CELL := 16.0
const RADIUS := 56.0  ## at the "normal" effects setting (Settings "effects" scales it)
const SPACING := 0.62  ## metres between tufts
const STEP := 1.6  ## ground sampled every 2 terrain_view.STEP (0.8): roots within a few cm of the ground, a quarter of the asks
const ALPINE := 1.35  ## flat ground grows grass up to this many times the rock line (alpine meadows; cliffs stay bare)
const FULL_TUFTS := 24.0  ## metres: full tufts nearer than this, four-blade ones beyond (art pass speed-up)
const FAR_CELL := 32.0
const FAR_RADIUS := 210.0  ## the far ring of cheap clumps (art pass 2026-12-14: no bare ground where the blades stop)
const FAR_SPACING := 1.9
const SHADER := preload("res://src/view/grass.gdshader")

var terrain_view: Node3D  ## src/view/terrain_view.gd (heights, islands, biomes)
var radius := RADIUS
var _cells := {}  ## Vector2i -> Node3D
var _blocked := {}  ## Vector2i (cell) -> [[centre, half size, angle]] boxes where nothing grows
var _tuft: ArrayMesh
var _tuft_lite: ArrayMesh
var _flower: ArrayMesh
var _material: ShaderMaterial
var _flower_mat: ShaderMaterial
var _far_mat: ShaderMaterial
var _far_mesh: ArrayMesh
var _far_cells := {}
var _far_wanted: Array[Vector2i] = []
var far_radius := FAR_RADIUS
var _noise: Image  ## the ground shader's noise (terrain_view), so grass keeps off the same bare patches
var _wait := 0.0
var _wanted: Array[Vector2i] = []


## view: the ground; props: the world's props (world_gen.world.props).
func setup(view: Node3D, props: Array) -> void:
	terrain_view = view
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	var blades: Texture2D = load("res://assets/textures/baked/blades.png")
	_material.set_shader_parameter("blade_tex", blades)
	_far_mat = _material.duplicate()
	_far_mat.set_shader_parameter("far", 1.0)
	_flower_mat = ShaderMaterial.new()
	_flower_mat.shader = preload("res://src/view/flower.gdshader")
	_tuft = _tuft_mesh(10, 0.42, 0.055, 0.22)
	_tuft_lite = _tuft_mesh(4, 0.42, 0.075, 0.22)  # (LOD: the same tuft from FULL_TUFTS out, fewer and wider blades)
	_far_mesh = _clump_mesh()
	_flower = _flower_mesh()
	for p: Dictionary in props:
		if p.type in ["house", "stall"]:
			var size: Array = p.size
			_block(Vector2(p.pos[0], p.pos[1]), Vector2(size[0], size[2]) / 2.0 + Vector2(0.35, 0.35), deg_to_rad(float(p.get("rot", 0.0))))
			if p.has("wing"):  # (a house's wing: town_plan._wing)
				var yaw := deg_to_rad(float(p.get("rot", 0.0)))
				var off := Vector2(p.wing.off[0], p.wing.off[1])
				var fwd := Vector2(sin(yaw), cos(yaw))
				var at := Vector2(p.pos[0], p.pos[1]) + Vector2(fwd.y, -fwd.x) * off.x + fwd * off.y
				_block(at, Vector2(p.wing.size[0], p.wing.size[2]) / 2.0 + Vector2(0.35, 0.35), yaw)
		elif p.type == "tower":  # (the town fountain is one, and wider than its post)
			var r: float = float(p.radius) + (3.0 if str(p.name).begins_with("GenWell") else 0.4)
			_block(Vector2(p.pos[0], p.pos[1]), Vector2(r, r), 0.0)
		elif p.type == "square":  # (a town square, world_gen._ground_marks: the box inside its circle)
			_block(Vector2(p.from[0], p.from[1]), Vector2.ONE * float(p.width) * 0.35, 0.0)
		elif p.type == "bench":
			_block(Vector2(p.pos[0], p.pos[1]), Vector2(1.2, 0.8), deg_to_rad(float(p.get("rot", 0.0))))
		elif p.type == "shipyard":
			_block(Vector2(p.pos[0], p.pos[1]), Vector2(12.0, float(p.get("length", 26.0))), deg_to_rad(float(p.get("rot", 0.0))))
		elif p.type in ["path", "dock", "bridge"] and p.has("from"):
			var a := Vector2(p.from[0], p.from[1])
			var b := Vector2(p.to[0], p.to[1])
			_block((a + b) / 2.0, Vector2(a.distance_to(b) / 2.0 + 0.3, float(p.get("width", 3.0)) / 2.0 + 0.3), -(b - a).angle())


## A box turned by `angle` (a node's rotation.y) that grass keeps out of.
func _block(at: Vector2, half: Vector2, angle: float) -> void:
	var reach := half.length()
	for x in range(floori((at.x - reach) / CELL), floori((at.x + reach) / CELL) + 1):
		for z in range(floori((at.y - reach) / CELL), floori((at.y + reach) / CELL) + 1):
			var key := Vector2i(x, z)
			if not _blocked.has(key):
				_blocked[key] = []
			_blocked[key].append([at, half, angle])


func is_blocked(p: Vector2) -> bool:
	for b: Array in _blocked.get(Vector2i(floori(p.x / CELL), floori(p.y / CELL)), []):
		var d := (p - (b[0] as Vector2)).rotated(b[2])
		if absf(d.x) < b[1].x and absf(d.y) < b[1].y:
			return true
	return false


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or terrain_view == null:
		return
	var here := Vector2(camera.global_position.x, camera.global_position.z)
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.4
		var settings := get_node_or_null("/root/Settings")
		var scale: float = clampf(settings.effects_distance() / 400.0, 0.0, 1.6) if settings else 1.0
		radius = RADIUS * scale
		_material.set_shader_parameter("fade_end", radius)
		far_radius = FAR_RADIUS * scale
		_far_mat.set_shader_parameter("fade_end", far_radius)
		_scan(here)
		_scan_far(here)
	if not _wanted.is_empty():
		grow(_wanted.pop_front())
	elif not _far_wanted.is_empty():
		grow_far(_far_wanted.pop_front())


func _scan(here: Vector2) -> void:
	for key: Vector2i in _cells.keys():
		if _centre(key).distance_to(here) > radius + CELL:
			_cells[key].queue_free()
			_cells.erase(key)
	_wanted.clear()
	var span := int(ceil(radius / CELL))
	var c := Vector2i(floori(here.x / CELL), floori(here.y / CELL))
	for x in range(-span, span + 1):
		for z in range(-span, span + 1):
			var key := c + Vector2i(x, z)
			if not _cells.has(key) and _centre(key).distance_to(here) <= radius + CELL * 0.5:
				_wanted.append(key)
	_wanted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _centre(a).distance_squared_to(here) < _centre(b).distance_squared_to(here))


func _centre(key: Vector2i) -> Vector2:
	return Vector2((key.x + 0.5) * CELL, (key.y + 0.5) * CELL)


## Builds one cell now (tests call it directly). Returns how many tufts grew.
func grow(key: Vector2i) -> int:
	if _cells.has(key):
		return 0
	var holder := Node3D.new()
	holder.name = "Grass_%d_%d" % [key.x, key.y]
	add_child(holder)
	_cells[key] = holder
	var terrain: RefCounted = terrain_view.terrain
	var origin := Vector2(key.x, key.y) * CELL
	var mid := _centre(key)
	var island := -1
	for i in terrain.islands.size():
		var isl: Dictionary = terrain.islands[i]
		if mid.distance_to(Vector2(isl.pos[0], isl.pos[1])) < float(isl.radius) * terrain.BOUND + CELL:
			island = i
			break
	if island == -1:
		return 0
	var biome: Dictionary = terrain_view._biomes[island]
	var low: Color = biome.colors.low
	var green: float = 1.0 if biome.flora.has("grass") or (low.g >= low.r and low.g > low.b) else 0.2  # deserts, snow: a few tufts
	var peak: float = 1.5 + float(terrain.islands[island].peak)
	var rock_line: float = float(biome.rock_above) * peak
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(terrain.islands[island].seed), key.x, key.y])
	var n := int(CELL / SPACING)
	var tufts: Array = []
	var colors: Array = []
	var flowers: Array = []
	var petals: Array = []
	var wet: bool = terrain.islands[island].has("rivers")
	var ground := PackedFloat32Array()  # the ground every STEP metres: asking the terrain per tuft cost 14 ms a cell
	var side := int(CELL / STEP) + 1
	ground.resize(side * side)
	for iz in side:
		for ix in side:
			ground[iz * side + ix] = terrain.height(origin.x + ix * STEP, origin.y + iz * STEP)
	for ix in n:
		for iz in n:
			var p := origin + Vector2(ix + rng.randf(), iz + rng.randf()) * SPACING
			var roll := rng.randf()
			var yaw := rng.randf() * TAU
			var size := rng.randf_range(0.6, 1.35)
			var shade := rng.randf_range(0.8, 1.25)
			if roll > green or is_blocked(p) or _earth(p) > 0.5:
				continue
			var local := (p - origin) / STEP
			var gx := mini(int(local.x), side - 2)
			var gz := mini(int(local.y), side - 2)
			var f := local - Vector2(gx, gz)
			var h00 := ground[gz * side + gx]
			var h10 := ground[gz * side + gx + 1]
			var h01 := ground[(gz + 1) * side + gx]
			var h11 := ground[(gz + 1) * side + gx + 1]
			# the same two triangles the ground mesh draws (terrain_view._grid_arrays), so roots sit on it
			var h := h00 + (h10 - h00) * f.x + (h01 - h00) * f.y if f.x + f.y <= 1.0 else h11 + (h01 - h11) * (1.0 - f.x) + (h10 - h11) * (1.0 - f.y)
			if h < 2.3 or h > rock_line * ALPINE or (h > rock_line and rng.randf() > 1.0 - (h - rock_line) / (rock_line * (ALPINE - 1.0) + 0.01)) or (wet and terrain.water_at(p.x, p.y) > h - 0.3):
				continue
			if absf(h10 - h00) > 0.9 * STEP or absf(h01 - h00) > 0.9 * STEP:
				continue  # cliffs stay bare
			var color: Color = low.lerp(biome.colors.high, clampf((h / peak) / maxf(float(biome.rock_above), 0.01), 0.0, 1.0))
			var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(size, size, size)), Vector3(p.x - origin.x, h - 0.05, p.y - origin.y))
			tufts.append(xf)
			colors.append(Color(color.r * shade, color.g * shade, color.b * shade))
			if rng.randf() < 0.025 * green:
				flowers.append(xf)
				petals.append([Color("#f2e9d8"), Color("#e8c63c"), Color("#c9608f"), Color("#7f8fe0")][rng.randi() % 4])
	_add(holder, _tuft, tufts, colors, origin, _material, 0.0, FULL_TUFTS)  # full tufts near you
	_add(holder, _tuft_lite, tufts, colors, origin, _material, FULL_TUFTS - 3.0, 0.0)  # four blades each beyond
	_add(holder, _flower, flowers, petals, origin, _flower_mat)
	return tufts.size()


func _add(holder: Node3D, mesh: ArrayMesh, list: Array, colors: Array, origin: Vector2, material: ShaderMaterial, begin := 0.0, end := 0.0) -> void:
	if list.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i])
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = material
	if begin > 0.0:
		mmi.visibility_range_begin = begin
		mmi.visibility_range_begin_margin = 3.0
	if end > 0.0:
		mmi.visibility_range_end = end
		mmi.visibility_range_end_margin = 3.0
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mmi)
	mmi.position = Vector3(origin.x, 0.0, origin.y)


func cell_count() -> int:
	return _cells.size()


## `blades` thin bent blades round one root (UV.y: 0 root, 1 tip, for the wind and the shading).
static func _tuft_mesh(blades: int, height: float, width: float, spread: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for b in blades:
		var a := TAU * b / blades + rng.randf()
		var root := Vector3(cos(a), 0, sin(a)) * spread * rng.randf()
		var side := Vector3(-sin(a), 0, cos(a)) * width
		var lean := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.05, 0.18)
		var tall := height * rng.randf_range(0.65, 1.15)
		var mid := root + lean * 0.3 + Vector3.UP * tall * 0.55
		var tip := root + lean + Vector3.UP * tall
		# one photo blade per strip (blades.png holds 8 good ones side by side), its edges cut out by the picture
		var cell := rng.randi() % 8
		var u0 := (float(cell) + 0.08) / 9.0
		var u1 := (float(cell) + 0.92) / 9.0
		var ring := [[root - side, u0, 0.0], [root + side, u1, 0.0], [mid + side, u1, 0.55], [mid - side, u0, 0.55], [tip + side * 0.9, u1, 1.0], [tip - side * 0.9, u0, 1.0]]
		for q: Array in [[0, 1, 2], [0, 2, 3], [3, 2, 4], [3, 4, 5]]:
			for i: int in q:
				st.set_uv(Vector2(ring[i][1], ring[i][2]))
				st.set_normal(Vector3.UP)
				st.add_vertex(ring[i][0])
	return st.commit()


## The far ring's clump: three crossed cards of the whole blade picture (a tuft of eight blades), 1.4 m wide.
static func _clump_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var a := PI * float(k) / 3.0
		var side := Vector3(cos(a), 0, sin(a)) * 1.05
		var up := Vector3(0, 0.8, 0)
		var ring := [[-side, 0.0, 0.0], [side, 8.0 / 9.0, 0.0], [side + up, 8.0 / 9.0, 1.0], [-side + up, 0.0, 1.0]]
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_uv(Vector2(ring[i][1], ring[i][2]))
			st.set_normal(Vector3.UP)
			st.add_vertex(ring[i][0])
	return st.commit()


## The ground shader's bare-earth patches here (same noise, same formula as terrain.gdshader): 0 grass .. 1 earth.
func _earth(p: Vector2) -> float:
	if _noise == null:
		var tex: Texture2D = terrain_view._material.get_shader_parameter("noise_tex") if terrain_view and terrain_view._material else null
		if tex == null or tex.get_image() == null:
			return 0.0
		_noise = tex.get_image()
		_noise.decompress()
		_noise.convert(Image.FORMAT_L8)
		_nw = _noise.get_width()
		_nh = _noise.get_height()
		_nbytes = _noise.get_data()
	var patch := _sample(p * 0.017 + Vector2(0.37, 0.11))
	var fine := _sample(p * 0.11)
	return smoothstep(0.56, 0.7, patch + (fine - 0.5) * 0.3)


var _nbytes: PackedByteArray  ## the noise as plain bytes (get_pixel was most of the grass's cost)
var _nw := 1
var _nh := 1


func _sample(uv: Vector2) -> float:
	var w := _nw
	var h := _nh
	var x := fposmod(uv.x, 1.0) * w - 0.5
	var y := fposmod(uv.y, 1.0) * h - 0.5
	var x0 := posmod(floori(x), w)
	var y0 := posmod(floori(y), h)
	var fx := x - floorf(x)
	var fy := y - floorf(y)
	var x1 := (x0 + 1) % w
	var y1 := (y0 + 1) % h
	var a := lerpf(_nbytes[y0 * w + x0], _nbytes[y0 * w + x1], fx)
	var b := lerpf(_nbytes[y1 * w + x0], _nbytes[y1 * w + x1], fx)
	return lerpf(a, b, fy) / 255.0


func _scan_far(here: Vector2) -> void:
	for key: Vector2i in _far_cells.keys():
		if _far_centre(key).distance_to(here) > far_radius + FAR_CELL:
			_far_cells[key].queue_free()
			_far_cells.erase(key)
	_far_wanted.clear()
	var span := int(ceil(far_radius / FAR_CELL))
	var c := Vector2i(floori(here.x / FAR_CELL), floori(here.y / FAR_CELL))
	for x in range(-span, span + 1):
		for z in range(-span, span + 1):
			var key := c + Vector2i(x, z)
			if not _far_cells.has(key) and _far_centre(key).distance_to(here) <= far_radius + FAR_CELL * 0.5:
				_far_wanted.append(key)
	_far_wanted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _far_centre(a).distance_squared_to(here) < _far_centre(b).distance_squared_to(here))


func _far_centre(key: Vector2i) -> Vector2:
	return Vector2((key.x + 0.5) * FAR_CELL, (key.y + 0.5) * FAR_CELL)


## One cell of the far ring: sparse big clumps on the grassy ground, so the land doesn't go bare where the blades end.
func grow_far(key: Vector2i) -> int:
	if _far_cells.has(key):
		return 0
	var holder := Node3D.new()
	holder.name = "FarGrass_%d_%d" % [key.x, key.y]
	add_child(holder)
	_far_cells[key] = holder
	var terrain: RefCounted = terrain_view.terrain
	var origin := Vector2(key.x, key.y) * FAR_CELL
	var mid := _far_centre(key)
	var island := -1
	for i in terrain.islands.size():
		var isl: Dictionary = terrain.islands[i]
		if mid.distance_to(Vector2(isl.pos[0], isl.pos[1])) < float(isl.radius) * terrain.BOUND + FAR_CELL:
			island = i
			break
	if island == -1:
		return 0
	var biome: Dictionary = terrain_view._biomes[island]
	var low: Color = biome.colors.low
	var sparse: bool = not (biome.flora.has("grass") or (low.g >= low.r and low.g > low.b))  # dry or cold lands: thinner heath and scrub, in their own colour
	var peak: float = 1.5 + float(terrain.islands[island].peak)
	var rock_line: float = float(biome.rock_above) * peak
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(terrain.islands[island].seed), key.x, key.y, "far"])
	var list: Array = []
	var colors: Array = []
	var n := int(FAR_CELL / FAR_SPACING)
	# the ground every 2 m (17 x 17 asks instead of three per clump: this ring cost 16 ms a frame)
	const G := 2.0
	var side := int(FAR_CELL / G) + 1
	var ground := PackedFloat32Array()
	ground.resize(side * side)
	for gz in side:
		for gx in side:
			ground[gz * side + gx] = terrain.height(origin.x + gx * G, origin.y + gz * G)
	for ix in n:
		for iz in n:
			var p := origin + Vector2(ix + rng.randf(), iz + rng.randf()) * FAR_SPACING
			var yaw := rng.randf() * TAU
			var size := rng.randf_range(0.7, 1.3)
			var shade := rng.randf_range(0.85, 1.15)
			if is_blocked(p) or _earth(p) > 0.5 or (sparse and rng.randf() > 0.4):
				continue
			var l := (p - origin) / G
			var cx := mini(int(l.x), side - 2)
			var cz := mini(int(l.y), side - 2)
			var f := l - Vector2(cx, cz)
			var h00 := ground[cz * side + cx]
			var h10 := ground[cz * side + cx + 1]
			var h01 := ground[(cz + 1) * side + cx]
			var h11 := ground[(cz + 1) * side + cx + 1]
			var h := lerpf(lerpf(h00, h10, f.x), lerpf(h01, h11, f.x), f.y)
			if h < 2.3 or h > rock_line * ALPINE:
				continue
			if absf(h10 - h00) > 1.6 or absf(h01 - h00) > 1.6:
				continue
			var color: Color = low.lerp(biome.colors.high, clampf((h / peak) / maxf(float(biome.rock_above), 0.01), 0.0, 1.0))
			list.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(size, size, size)), Vector3(p.x - origin.x, h - 0.08, p.y - origin.y)))
			colors.append(Color(color.r * shade, color.g * shade, color.b * shade))
	_add(holder, _far_mesh, list, colors, origin, _far_mat)
	return list.size()


## A thin stem with a small head (the instance colour is the petals'; UV.x 1 = stem, drawn green).
static func _flower_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0.02, 0.34, 0.0)
	for v: Vector3 in [Vector3(-0.008, 0, 0), Vector3(0.008, 0, 0), top]:
		st.set_uv(Vector2(1.0, v.y / 0.34))
		st.set_normal(Vector3.UP)
		st.add_vertex(v)
	for i in 5:
		var a := TAU * i / 5.0
		var b := TAU * (i + 0.75) / 5.0
		for v: Vector3 in [top, top + Vector3(cos(a), 0.1, sin(a)) * 0.055, top + Vector3(cos(b), 0.1, sin(b)) * 0.055]:
			st.set_uv(Vector2(0.0, 1.0))
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	return st.commit()
