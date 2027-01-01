extends Node3D
## Thick grass (and a few wild flowers) on the ground round you (2026-12-10, developer: "add grass"). Looks only:
## no collision, nothing saved. Cells of CELL x CELL metres, built nearest first, freed when far. A cell's blades are worked
## out on a background thread (2026-12-25: 20 ms a cell on the game's own thread was the stutter you felt while walking);
## the game's thread only hands the finished list to the graphics card.
## The same cell always grows the same blades. Nothing grows through houses, streets, stalls or docks.

const CELL := 16.0
const RADIUS := 56.0  ## at the "normal" effects setting (Settings "effects" scales it)
const SPACING := 0.40  ## metres between tufts
const STEP := 1.6  ## ground sampled every 2 terrain_view.STEP (0.8): roots within a few cm of the ground, a quarter of the asks
const ALPINE := 1.35  ## flat ground grows grass up to this many times the rock line (alpine meadows; cliffs stay bare)
const FULL_TUFTS := 26.0  ## metres: real blades nearer than this (blades.gdshader), photographed clumps beyond
const FINE := 7.0  ## and nearer than this each clump has more of them, in smoother curves
const FAR_CELL := 32.0
const FAR_RADIUS := 210.0  ## the far ring of cheap clumps (art pass 2026-12-14: no bare ground where the blades stop)
const FAR_SPACING := 1.9
const SHADER := preload("res://src/view/grass.gdshader")
const BLADES := preload("res://src/view/blades.gdshader")

var terrain_view: Node3D  ## src/view/terrain_view.gd (heights, islands, biomes)
var radius := RADIUS
var _cells := {}  ## Vector2i -> Node3D
var _blocked := {}  ## Vector2i (cell) -> [[centre, half size, angle]] boxes where nothing grows
var _blades: ArrayMesh
var _blades_fine: ArrayMesh
var _blade_mat: ShaderMaterial
var _full := FULL_TUFTS
var _tuft_lite: ArrayMesh
var _flower: ArrayMesh
var _material: ShaderMaterial
var _flower_mat: ShaderMaterial
var _near_mat: ShaderMaterial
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
	# photographs of real grass clumps and wild flowers, 4 x 2 to a picture (2026-12-25, tools/props/branches.py)
	_material.set_shader_parameter("blade_tex", load("res://assets/textures/baked/tufts.png"))
	_near_mat = _material.duplicate()  # (the photographed clumps give way to blades as you come near)
	_near_mat.set_shader_parameter("give_way", FULL_TUFTS)
	_far_mat = _material.duplicate()
	_far_mat.set_shader_parameter("far", 1.0)
	_flower_mat = _material.duplicate()
	_flower_mat.set_shader_parameter("blade_tex", load("res://assets/textures/baked/wildflowers.png"))
	_flower_mat.set_shader_parameter("own_colour", 1.0)
	_litter_mat = ShaderMaterial.new()
	_litter_mat.shader = preload("res://src/view/litter.gdshader")
	LitterMaker.warm()  # (here, not on two threads at once)
	_blade_mat = ShaderMaterial.new()
	_blade_mat.shader = BLADES
	_blade_mat.set_shader_parameter("fade_from", FULL_TUFTS - 6.0)
	_blade_mat.set_shader_parameter("fade_end", FULL_TUFTS + 1.0)
	_blades = _strips(16, 2)
	_blades_fine = _strips(34, 4)
	_tuft_lite = _cards(2, 0.36, 0.47)
	_far_mesh = _clump_mesh()
	_flower = _cards(2, 0.21, 0.42)
	for p: Dictionary in props:
		if p.type in ["house", "stall", "store"]:
			var size: Array = p.size
			_block(Vector2(p.pos[0], p.pos[1]), Vector2(size[0], size[2]) / 2.0 + Vector2(0.35, 0.35), deg_to_rad(float(p.get("rot", 0.0))))
			if p.has("wing"):  # (a house's wing: town_plan._wing)
				var yaw := deg_to_rad(float(p.get("rot", 0.0)))
				var off := Vector2(p.wing.off[0], p.wing.off[1])
				var fwd := Vector2(sin(yaw), cos(yaw))
				var at := Vector2(p.pos[0], p.pos[1]) + Vector2(fwd.y, -fwd.x) * off.x + fwd * off.y
				_block(at, Vector2(p.wing.size[0], p.wing.size[2]) / 2.0 + Vector2(0.35, 0.35), yaw)
		elif p.type in ["tower", "landmark"]:  # (the town fountain is one, and wider than its post)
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


## Long grass grows here (the drifts of _which): enough to crouch in.
func is_long(p: Vector2) -> bool:
	if _nbytes.is_empty():
		_earth(p)
	if terrain_view == null or terrain_view.terrain == null or is_blocked(p) or _earth(p) > 0.45:
		return false
	var i: int = terrain_view.terrain.island_at(p.x, p.y)
	if i < 0 or terrain_view.terrain.height(p.x, p.y) < 2.3:
		return false
	var tall: bool = str(terrain_view.terrain.islands[i].get("biome", "")) in ["savanna", "desert", "badlands", "autumn", "highland"]
	return _drift(p) > (0.42 if tall else 0.60)


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or terrain_view == null:
		return
	var here := Vector2(camera.global_position.x, camera.global_position.z)
	_wait -= delta / maxf(Engine.time_scale, 1.0)
	if _wait <= 0.0:
		_wait = 0.4
		var settings := get_node_or_null("/root/Settings")
		var scale: float = clampf(settings.effects_distance() / 400.0, 0.0, 1.6) if settings else 1.0
		radius = RADIUS * scale
		_near_mat.set_shader_parameter("fade_end", radius)
		_full = FULL_TUFTS * clampf(scale, 0.45, 1.3)
		_near_mat.set_shader_parameter("give_way", _full)
		_blade_mat.set_shader_parameter("fade_from", _full - 6.0)
		_blade_mat.set_shader_parameter("fade_end", _full + 1.0)
		_flower_mat.set_shader_parameter("fade_end", radius)
		far_radius = FAR_RADIUS * scale
		_far_mat.set_shader_parameter("fade_end", far_radius)
		_scan(here)
		_scan_far(here)
	_collect(here)
	while _tasks.size() < WORKERS and not (_wanted.is_empty() and _far_wanted.is_empty()):
		var far := _wanted.is_empty()
		var key: Vector2i = _far_wanted.pop_front() if far else _wanted.pop_front()
		if _tasks.has([key, far]):
			continue
		if _nbytes.is_empty():
			_earth(Vector2.ZERO)  # (the noise is unpacked here, not by two threads at once)
		var made := {}
		_tasks[[key, far]] = [WorkerThreadPool.add_task(func() -> void: made.merge(_far_work(key) if far else _work(key)), false, "grass"), made]


const WORKERS := 2
var _tasks := {}  ## [cell, far ring?] -> [task, what it works out]


## Plants what the background threads have finished (one cell a frame), unless you are already gone from there.
func _collect(here: Vector2) -> void:
	for k: Array in _tasks:
		if WorkerThreadPool.is_task_completed(_tasks[k][0]):
			WorkerThreadPool.wait_for_task_completion(_tasks[k][0])
			var made: Dictionary = _tasks[k][1]
			_tasks.erase(k)
			var key: Vector2i = k[0]
			if k[1]:
				if not _far_cells.has(key) and _far_centre(key).distance_to(here) <= far_radius + FAR_CELL:
					_plant(_far_cells, "FarGrass", key, FAR_CELL, made)
			elif not _cells.has(key) and _centre(key).distance_to(here) <= radius + CELL:
				_plant(_cells, "Grass", key, CELL, made)
			return


func _exit_tree() -> void:
	for k: Array in _tasks:
		WorkerThreadPool.wait_for_task_completion(_tasks[k][0])
	_tasks.clear()


## The worked-out cell becomes a node: one MultiMesh for each list in it.
func _plant(cells: Dictionary, title: String, key: Vector2i, cell: float, made: Dictionary) -> int:
	var holder := Node3D.new()
	holder.name = "%s_%d_%d" % [title, key.x, key.y]
	add_child(holder)
	cells[key] = holder
	var origin := Vector2(key.x, key.y) * cell
	if made.has("tufts"):
		for i in 4:  # (quarters of the cell, so only what is right by you is drawn blade by blade in full)
			var at := origin + Vector2(i % 2, i / 2) * cell / 2.0
			_add(holder, _blades_fine, made.tufts[i], at, _blade_mat, 0.0, FINE + cell * 0.35)
			_add(holder, _blades, made.tufts[i], at, _blade_mat, FINE + cell * 0.35, _full + cell * 0.35)
		_add(holder, _tuft_lite, made.lite, origin, _near_mat)
		_add(holder, _flower, made.flowers, origin, _flower_mat)
	if not made.get("litter", []).is_empty():
		var lm := ArrayMesh.new()
		lm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made.litter)
		var li := MeshInstance3D.new()
		li.name = "Litter"
		li.mesh = lm
		li.material_override = _litter_mat
		li.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		li.visibility_range_end = LITTER + cell
		li.position = Vector3(origin.x, 0.0, origin.y)
		holder.add_child(li)
	if made.has("far"):
		_add(holder, _far_mesh, made.far, origin, _far_mat)
	return int(made.get("count", 0))


## A list for the graphics card (12 numbers of place, 4 of colour for each).
class Beds:
	var data := PackedFloat32Array()
	var n := 0

	func _init(most: int) -> void:
		data.resize(most * 16)

	func put(yaw: float, wide: float, tall: float, at: Vector3, r: float, g: float, b: float, a: float) -> void:
		var i := n * 16
		if i >= data.size():
			return
		var c := cos(yaw)
		var s := sin(yaw)
		data[i] = c * wide
		data[i + 2] = s * wide
		data[i + 3] = at.x
		data[i + 5] = tall
		data[i + 7] = at.y
		data[i + 8] = -s * wide
		data[i + 10] = c * wide
		data[i + 11] = at.z
		data[i + 12] = r
		data[i + 13] = g
		data[i + 14] = b
		data[i + 15] = a
		n += 1

	func done() -> PackedFloat32Array:
		data.resize(n * 16)
		return data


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
	return _plant(_cells, "Grass", key, CELL, _work(key))


## What grows in a cell. Runs on a background thread: reads the ground and the world's plan, touches no node.
func _work(key: Vector2i) -> Dictionary:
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
		return {}
	var biome: Dictionary = terrain_view._biomes[island]
	var low: Color = biome.colors.low
	var high: Color = biome.colors.high
	var rock_from := maxf(float(biome.rock_above), 0.01)
	var green: float = 1.0 if biome.flora.has("grass") or (low.g >= low.r and low.g > low.b) else 0.2  # deserts, snow: a few tufts
	var peak: float = 1.5 + float(terrain.islands[island].peak)
	var rock_line: float = float(biome.rock_above) * peak
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(terrain.islands[island].seed), key.x, key.y])
	var n := int(CELL / SPACING)
	var tufts: Array[Beds] = []
	for i in 4:
		tufts.append(Beds.new((n / 2 + 1) * (n / 2 + 1)))
	var count := 0
	var lite := Beds.new(n * n / 2 + 1)
	var flowers := Beds.new(n * n / 8)
	var wet: bool = terrain.islands[island].has("rivers")
	var lush: bool = str(terrain.islands[island].get("biome", "")) in ["jungle", "tropical", "swamp"]
	var tall: bool = str(terrain.islands[island].get("biome", "")) in ["savanna", "desert", "badlands", "autumn", "highland"]
	var snowy: bool = terrain.islands[island].get("biome", "") == "snowy"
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
			var shade := rng.randf_range(0.9, 1.1)
			if roll > green or is_blocked(p) or _earth(p) > 0.15 + 0.7 * rng.randf():  # (it thins out toward the bare patches)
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
			if snowy and _snowed(p, h) > 0.35:
				continue
			var color := low.lerp(high, clampf((h / peak) / rock_from, 0.0, 1.0))
			var at := Vector3(p.x - origin.x, h - 0.05, p.y - origin.y)
			var pic := _which(p, tall, rng.randi() % 100)
			var which := float(pic) / 8.0 + 0.02  # (the colour's alpha says which picture)
			var qx := 1 if at.x >= CELL / 2.0 else 0
			var qz := 1 if at.z >= CELL / 2.0 else 0
			tufts[qz * 2 + qx].put(yaw, 1.0, size, at - Vector3(qx, 0, qz) * CELL / 2.0, color.r * shade, color.g * shade, color.b * shade, clampf((_drift(p) - (0.30 if tall else 0.42)) / 0.32, 0.0, 1.0))
			count += 1
			if count % 2 == 1:  # every other one beyond FULL_TUFTS, a little bigger
				lite.put(yaw, size * 1.35, size * 1.1, at, color.r * shade, color.g * shade, color.b * shade, which)
			if rng.randf() < 0.016 * green:
				var kinds: Array = [6, 7, 4, 5] if lush else [0, 1, 2, 3, 4, 5]  # big leaves in the wet lands
				flowers.put(yaw, size, size, at, color.r, color.g, color.b, float(kinds[rng.randi() % kinds.size()]) / 8.0 + 0.02)
	var litter := _strew(island, biome, origin, ground, side, rock_line, wet, snowy)
	return {"litter": litter, "tufts": tufts.map(func(b: Beds) -> PackedFloat32Array: return b.done()), "lite": lite.done(), "flowers": flowers.done(), "count": count}


func _add(holder: Node3D, mesh: ArrayMesh, list: PackedFloat32Array, origin: Vector2, material: ShaderMaterial, begin := 0.0, end := 0.0) -> void:
	if list.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = list.size() / 16
	mm.buffer = list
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


## Turf and long grass come in drifts: 0 .. 1 (above some 0.6 it grows long).
func _drift(p: Vector2) -> float:
	return _sample(p * 0.031 + Vector2(0.13, 0.57)) if _nbytes.size() > 0 else 0.5


## Which of the eight grass pictures grows here: short turf (0, 1, 4, 6) and long wispy grass (2, 3, 5, 7) in drifts.
func _which(p: Vector2, tall: bool, roll: int) -> int:
	var drift := _drift(p)
	var long_here := drift > (0.42 if tall else 0.60)
	if roll % 7 == 0:
		long_here = not long_here
	return [2, 3, 5, 7][roll % 4] if long_here else [0, 1, 4, 6][roll % 4]


## `n` plain strips of `parts` pieces each: blades.gdshader makes a blade of every one (UV.x = its number + across, UV.y = up).
static func _strips(n: int, parts: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var up := PackedVector3Array()
	var ix := PackedInt32Array()
	for k in n:
		var at := v.size()
		for j in parts + 1:
			var t := float(j) / parts
			for s: float in [0.01, 0.99] if j < parts else [0.5]:
				v.append(Vector3(s * 0.01, t * 0.4, k * 0.01))
				uv.append(Vector2(k + s, t))
				up.append(Vector3.UP)
		for j in parts:
			var a := at + j * 2
			if j < parts - 1:
				ix.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
			else:
				ix.append_array([a, a + 1, a + 2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = up
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.custom_aabb = AABB(Vector3(-0.8, -0.1, -0.8), Vector3(1.6, 1.4, 1.6))
	return m


## `n` crossed cards, `half` wide to each side and `high`: one clump (the shader picks its picture).
static func _cards(n: int, half: float, high: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in n:
		var a := PI * float(k) / float(n) + 0.2
		var side := Vector3(cos(a), 0, sin(a)) * half
		var off := Vector3(-sin(a), 0, cos(a)) * half * 0.12 * (float(k) - float(n - 1) / 2.0)
		var up := Vector3(0, high, 0)
		var ring := [[off - side, 0.0, 0.0], [off + side, 1.0, 0.0], [off + side + up, 1.0, 1.0], [off - side + up, 0.0, 1.0]]
		for i: int in [0, 1, 2, 0, 2, 3]:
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
		var side := Vector3(cos(a), 0, sin(a)) * 0.95
		var up := Vector3(0, 0.62, 0)
		var ring := [[-side, 0.0, 0.0], [side, 1.0, 0.0], [side + up, 1.0, 1.0], [-side + up, 0.0, 1.0]]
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
	return smoothstep(0.60, 0.80, patch + (fine - 0.5) * 0.42)


const LitterMaker := preload("res://src/view/litter_maker.gd")
const LITTER := 40.0  ## metres: how far the small things on the ground are drawn (litter.gdshader "gone")
var _litter_mat: ShaderMaterial = null


## The small things that lie in this cell (litter_maker.gd), all in one piece. On a worker thread.
func _strew(island: int, biome: Dictionary, origin: Vector2, ground: PackedFloat32Array, side: int, rock_line: float, wet: bool, snowy: bool) -> Array:
	var terrain: RefCounted = terrain_view.terrain
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(terrain.islands[island].seed), "litter", int(origin.x), int(origin.y)])
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	for t: Array in LitterMaker.table(terrain_view.kind_of(terrain.islands[island])):
		var many: float = float(t[1]) * LitterMaker.THICK * lerpf(0.45, 1.7, _sample(origin * 0.0137 + Vector2(hash(t[0]) % 97, 0) * 0.01))  # (more here, fewer there, each kind in its own way)
		for k in int(many) + int(rng.randf() < many - int(many)):
			var p := origin + Vector2(rng.randf(), rng.randf()) * CELL
			var yaw := rng.randf() * TAU
			var size := rng.randf_range(0.75, 1.3)
			var v := rng.randi() % LitterMaker.VARIANTS
			var l := (p - origin) / STEP
			var gx := mini(int(l.x), side - 2)
			var gz := mini(int(l.y), side - 2)
			var h00 := ground[gz * side + gx]
			var h10 := ground[gz * side + gx + 1]
			var h01 := ground[(gz + 1) * side + gx]
			var h11 := ground[(gz + 1) * side + gx + 1]
			var f := l - Vector2(gx, gz)
			var h := h00 + (h10 - h00) * f.x + (h01 - h00) * f.y if f.x + f.y <= 1.0 else h11 + (h01 - h11) * (1.0 - f.x) + (h10 - h11) * (1.0 - f.y)
			if (h < 0.25 or h > 2.2) if t[2] == "shore" else (h < 2.2 or h > rock_line * ALPINE):
				continue
			if absf(h10 - h00) > 0.7 * STEP or absf(h01 - h00) > 0.7 * STEP or is_blocked(p) or (t[2] == "bare" and _earth(p) < 0.4) or (wet and terrain.water_at(p.x, p.y) > h - 0.1):
				continue
			if t[2] == "shore" and rng.randf() > exp(-pow((h - 0.95 - 0.35 * (_sample(p * 0.05) - 0.5)) / 0.32, 2.0)) + 0.12:
				continue  # (the tide line)
			if snowy and _snowed(p, h) > 0.5 and not t[0] in ["stick", "cone"]:
				continue
			var up := Vector3(-(h10 - h00) / STEP, 1.0, -(h01 - h00) / STEP).normalized()
			var turn := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, yaw)
			var piece: Array = LitterMaker.piece(t[0], v)
			points.append_array(Transform3D(turn.scaled(Vector3.ONE * size), Vector3(p.x - origin.x, h, p.y - origin.y)) * (piece[0] as PackedVector3Array))
			normals.append_array(Transform3D(turn, Vector3.ZERO) * (piece[1] as PackedVector3Array))
			colours.append_array(piece[2])
	if points.is_empty():
		return []
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = points
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_COLOR] = colours
	return out


## Where snow lies on the low ground of a snowy island (terrain.gdshader "lies": the same).
func _snowed(p: Vector2, h: float) -> float:
	var fine := _sample(p * 0.11)
	return smoothstep(0.44, 0.56, _sample(p * 0.023 + Vector2(0.61, 0.23)) * 0.72 + fine * 0.28) * smoothstep(1.6, 3.0, h + (fine - 0.5) * 2.0)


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
	return _plant(_far_cells, "FarGrass", key, FAR_CELL, _far_work(key))


func _far_work(key: Vector2i) -> Dictionary:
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
		return {}
	var biome: Dictionary = terrain_view._biomes[island]
	var low: Color = biome.colors.low
	var sparse: bool = not (biome.flora.has("grass") or (low.g >= low.r and low.g > low.b))  # dry or cold lands: thinner heath and scrub, in their own colour
	var peak: float = 1.5 + float(terrain.islands[island].peak)
	var rock_line: float = float(biome.rock_above) * peak
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(terrain.islands[island].seed), key.x, key.y, "far"])
	var snowy: bool = terrain.islands[island].get("biome", "") == "snowy"
	var n := int(FAR_CELL / FAR_SPACING)
	var list := Beds.new(n * n)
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
			var shade := rng.randf_range(0.92, 1.08)
			if is_blocked(p) or _earth(p) > 0.5 or (sparse and rng.randf() > 0.4) or (snowy and _snowed(p, 5.0) > 0.35):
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
			list.put(yaw, size, size, Vector3(p.x - origin.x, h - 0.08, p.y - origin.y), color.r * shade, color.g * shade, color.b * shade, float([0, 2, 4, 5, 1, 3][rng.randi() % 6]) / 8.0 + 0.02)
	return {"far": list.done(), "count": list.n}
