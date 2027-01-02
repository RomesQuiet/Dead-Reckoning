extends Node3D
## Ground of the big generated islands (M2.1). Heights: src/sim/terrain.gd.
## - Far view: one coarse mesh per island, always shown, sunk FAR_SINK below the real ground so the
##   detailed chunks always cover it up close. No collision.
## - Chunks: CHUNK x CHUNK metres, mesh + collision (world layer 1), built nearest-first around the player
##   (BUILDS_PER_FRAME at most), freed when far. Sea-only chunks are remembered as empty.

const Spans := preload("res://src/sim/spans.gd")
const Terrain := preload("res://src/sim/terrain.gd")
const Flora := preload("res://src/sim/flora.gd")
const FloraView := preload("res://src/view/flora_view.gd")
const Cache := preload("res://src/view/terrain_cache.gd")
const DEFAULT_BIOME := {"colors": {"wet": "#a39470", "sand": "#cbb98f", "low": "#6e8450", "high": "#586f40", "patch": "#848f58", "rock": "#8a8a80", "top": "#8a8a80"},
	"rock_above": 0.55, "top_above": 2.0, "density": 0, "flora": {}}
const CHUNK := 64.0
const STEP := 0.8  ## metres between chunk vertices (2 until 2026-12-10, 4/3, then 1 on 2026-12-12: developer: "more triangles")
const LOAD_RADIUS := 256.0
const UNLOAD_RADIUS := 330.0
const BUILDS_PER_FRAME := 2
## Between the solid near chunks and the coarse far mesh: two rings of ground you can see but not walk on (no collision, no plants),
## coarser the further out: a tile every ~1/32 of its size per vertex row. They sit a little under what is nearer, so the
## nearer one always wins where they overlap. (2026-12-06, developer: "the islands' terrain is very low resolution".)
const RINGS := [
	{"name": "Mid", "size": 256.0, "step": 3.0, "load": 1500.0, "unload": 1800.0, "sink": 1.0},
	{"name": "Fine", "size": 384.0, "step": 8.0, "load": 4200.0, "unload": 5000.0, "sink": 2.0},
]
const FAR_STEP := 12.0  ## metres between far-view vertices
const FAR_SINK := 3.0
const HIDDEN_BELOW := -80.0  ## the sea floor is real ground now (shelves, sandbars, deep water): only this deep is dropped
const DEEP := Color("#24414d")  ## the sea floor far down (shallows keep the island's wet sand)

var terrain: Terrain
var _chunks := {}  ## Vector2i -> StaticBody3D
var _empty := {}  ## Vector2i -> true (no land: nothing to build)
var _tiles: Array = [{}, {}]  ## per ring: Vector2i -> MeshInstance3D
var _tiles_empty: Array = [{}, {}]
var _material: ShaderMaterial
var _coarse: ShaderMaterial  ## rings and far views: the same, cut away where the real chunks are
const NEAR_CUT := 190.0  ## inside LOAD_RADIUS less a chunk: the chunks always cover this
var _biomes: Array = []  ## per island: its biome (data/worldgen.json "biomes"), colours as Color
var _patches := FastNoiseLite.new()  ## lighter / darker patches of ground (meadows, moss, snow drifts)


## biomes: data/worldgen.json "biomes" (an island's "biome" picks one; none = plain green, no plants).
func setup(islands: Array, biomes: Dictionary = {}, progress: Callable = Callable()) -> void:
	terrain = Terrain.new(islands)
	terrain.known = _known_height
	_patches.frequency = 1.0 / 45.0
	for isl: Dictionary in islands:
		var b: Dictionary = biomes.get(isl.get("biome", ""), DEFAULT_BIOME).duplicate(true)
		for c: String in b.colors:
			b.colors[c] = Color(b.colors[c])
		if isl.get("template") == "start":  # (it was bare: the first land you ever see, 2026-12-31)
			b.density = 8
			b.flora = {"round": 5, "pine": 1, "bush": 3, "flowers": 1, "rock": 1}
		_biomes.append(b)
	_material = ShaderMaterial.new()
	_material.shader = load("res://src/view/terrain.gdshader")
	_material.set_shader_parameter("albedo_tex", load("res://assets/textures/baked/ground_albedo.webp"))  # (art pass: real PBR sets, tools/art_bake.gd)
	_material.set_shader_parameter("nrao_tex", load("res://assets/textures/baked/ground_nrao.webp"))
	var noise := NoiseTexture2D.new()
	noise.width = 512
	noise.height = 512
	noise.seamless = true
	var shape := FastNoiseLite.new()
	shape.frequency = 1.0 / 64.0
	shape.fractal_octaves = 4
	noise.noise = shape
	_material.set_shader_parameter("noise_tex", noise)
	_coarse = _material.duplicate()
	_coarse.set_shader_parameter("near_cut", NEAR_CUT)
	falls.clear()
	_falls_seen = -1
	_falls_by_seen = -1
	for i in islands.size():
		_water_view(i)  # (far views are built when an island comes within FAR_VIEW: _far_step)
		if progress.is_valid():
			progress.call(float(i + 1) / islands.size())


## Rivers (a ribbon on each river's surface) and lakes (a disc at their level), with the sea's own material.
## A waterfall (points k to e of river ri): a plain sheet from lip to foot, until you are near enough for the real one (_near_falls).
func _waterfall(i: int, ri: int, k: int, e: int, lip: Array, foot: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var l0: Vector3 = lip[0]
	var l1: Vector3 = lip[1]
	var f0: Vector3 = foot[0]
	var f1: Vector3 = foot[1]
	var back := (l0 + l1) / 2.0 - (f0 + f1) / 2.0
	var out := Vector3(back.x, 0, back.z).normalized() * -0.15  # just in front of the water sheet (downstream)
	var across := l0.distance_to(l1)
	var length := (l0 + l1).distance_to(f0 + f1) / 2.0
	# A curved sheet, not a flat panel (2026-12-14, developer: "waterfalls look like stairs"): the water shoots out over
	# the lip and arcs down (out ~ the square root of how far it has fallen), spreading a little as it falls, its middle
	# bulging forward. 12 rows x 6 columns.
	var lip_m := (l0 + l1) / 2.0
	var foot_m := (f0 + f1) / 2.0
	var away := Vector3(foot_m.x - lip_m.x, 0, foot_m.z - lip_m.z)
	away = away.normalized() if away.length() > 0.01 else -out.normalized()
	var throw := clampf((lip_m.y - foot_m.y) * 0.18, 0.4, 3.0)
	const ROWS := 12
	const COLS := 6
	var grid: Array = []
	for r in ROWS + 1:
		var t := float(r) / ROWS
		var row: Array = []
		for c in COLS + 1:
			var u := float(c) / COLS
			var spread := lerpf(1.0, 1.25, t)
			var a := lerp(l0, f0, t) as Vector3
			var b := lerp(l1, f1, t) as Vector3
			var m := (a + b) / 2.0
			var p := m + (lerp(a, b, u) as Vector3 - m) * spread
			p += away * throw * (sqrt(t) - t) * 2.0  # the arc
			p += out.normalized() * -0.25 * sin(u * PI) * (1.0 - t * 0.5)  # its middle full, its edges thin
			row.append(p + out + Vector3.UP * 0.05)
		grid.append(row)
	for r in ROWS:
		for c in COLS:
			for q: Vector2i in [Vector2i(c, r), Vector2i(c + 1, r), Vector2i(c, r + 1), Vector2i(c + 1, r), Vector2i(c + 1, r + 1), Vector2i(c, r + 1)]:
				var uv := Vector2(float(q.x) / COLS, float(q.y) / ROWS)
				st.set_normal(out.normalized())
				st.set_uv(Vector2(uv.x * across, uv.y * length))  # metres: the streaks keep their size on any fall
				st.set_uv2(uv)
				st.add_vertex(grid[q.y][q.x])
	if _veil_mat == null:
		_veil_mat = ShaderMaterial.new()
		_veil_mat.shader = preload("res://src/view/fall_veil.gdshader")
		_veil_mat.set_shader_parameter("noise_tex", _material.get_shader_parameter("noise_tex"))
		_veil_mat.render_priority = 1  # (as _run_mat)
	var foam := _veil_mat
	var sheet := MeshInstance3D.new()
	sheet.name = "Fall_%d_%d_%d" % [i, ri, k]
	sheet.mesh = st.commit()
	sheet.material_override = foam
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheet.visibility_range_end = 2000.0
	add_child(sheet)
	var lip_mid := (l0 + l1) / 2.0
	var foot_mid := (f0 + f1) / 2.0
	var out_dir := Vector3(foot_mid.x - lip_mid.x, 0.0, foot_mid.z - lip_mid.z)
	if out_dir.length() < 0.01:
		out_dir = (l1 - l0).cross(Vector3.UP)
	out_dir = out_dir.normalized()
	var drop := maxf(lip_mid.y - foot_mid.y, 0.5)
	falls.append({"lip": lip_mid, "foot": foot_mid, "across": l1 - l0, "out": out_dir, "drop": drop, "power": clampf(drop / 6.0, 0.5, 2.0), "sheet": sheet, "l0": l0, "l1": l1, "wide": f0.distance_to(f1),
		"isl": i, "river": ri, "from": k, "to": e, "run": null, "drops": PackedVector3Array(), "ways": PackedVector3Array(), "spray": null, "pour": null})


## The haze over the foot of a fall, made when you come near (2026-12-28: every fall of the world had one standing by).
func _haze(f: Dictionary) -> CPUParticles3D:
	var spray := CPUParticles3D.new()  # (CPU particles: the Compatibility renderer)
	spray.name = "Spray"
	spray.amount = 40
	spray.lifetime = 1.4
	spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	spray.emission_box_extents = Vector3(float(f.wide) * 0.4, 0.2, 1.0)
	spray.direction = Vector3.UP
	spray.spread = 35.0
	spray.initial_velocity_min = 1.5
	spray.initial_velocity_max = 3.5
	spray.gravity = Vector3(0, -2.0, 0)
	spray.scale_amount_min = 0.6
	spray.scale_amount_max = 1.4
	var puff := QuadMesh.new()
	puff.size = Vector2(0.8, 0.8)
	var mist := StandardMaterial3D.new()
	mist.albedo_color = Color(1, 1, 1, 0.35)
	mist.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist.vertex_color_use_as_albedo = true  # (lit by the sun, like the smoke: unshaded it glowed white at night)
	mist.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mist.render_priority = 2  # (over the water behind it, as the drops)
	mist.albedo_texture = _drop_texture()  # (round and soft: it was grey squares)
	puff.material = mist
	spray.mesh = puff
	(f.sheet as Node3D).add_child(spray)
	spray.position = f.foot
	return spray


## The falls round you get their drops and their haze, those left behind lose them (called twice a second). There are hundreds of
## falls in the world: kept ready all of them, their 1400 particle systems cost every frame, wherever you were.
## The water itself (_run_sheet) is worked out for one fall a call, the nearest that has none, and kept.
func _near_falls(at: Vector3, spray_range: float, pour_range: float) -> void:
	var next := {}
	var next_d := RUN_RANGE
	var made := false
	for f: Dictionary in falls:
		var d := (f.foot as Vector3).distance_to(at)
		if d < next_d and f.run == null:
			next = f
			next_d = d
		if d < spray_range:
			if f.spray == null:
				f.spray = _haze(f)
			f.spray.visibility_range_end = spray_range
		elif f.spray != null and d > spray_range + 25.0:
			f.spray.queue_free()
			f.spray = null
		if d < pour_range:
			if f.pour == null and f.run != null and not made:  # (one a call: no hitch where many falls lie together)
				f.pour = _pour(f)
				made = f.pour != null
		elif f.pour != null and d > pour_range + 25.0:
			for n: String in ["Pour", "PourSplash"]:
				var old := (f.sheet as Node).get_node_or_null(n)
				if old:
					old.name = "Gone"
					old.queue_free()
			f.pour = null
	if not next.is_empty():
		var t0 := Spans.start()
		next.run = _run_sheet(next)
		Spans.add("fall", t0)
		(next.sheet as MeshInstance3D).mesh = next.run
		(next.sheet as MeshInstance3D).material_override = _run_mat


const RUN_RANGE := 2100.0  ## metres: a fall is seen from 2000
var _run_mat: ShaderMaterial = null


## The water of a fall: a sheet on the river's own course (every bend of the cascade), just over the planned water line
## that the bed is carved under (terrain._carve), and on over the steep rapids below it. Also f.drops and f.ways: where
## drops tear off it and which way they fly. (2026-12-28: particles alone fell into the rock, and a straight sheet from
## lip to foot cut through the hill.)
func _run_sheet(f: Dictionary) -> ArrayMesh:
	const COLS := 10
	var pts: Array = terrain.islands[f.isl].rivers[f.river].pts
	var first: int = f.from
	var foot: int = f.to
	var last := foot
	var more := 0.0
	while last < pts.size() - 1 and more < 40.0 and not Terrain.is_fall(pts[last], pts[last + 1]) and _steepness(pts, last) > 0.45:
		more += Vector2(pts[last][0], pts[last][1]).distance_to(Vector2(pts[last + 1][0], pts[last + 1][1]))
		last += 1
	var mids := PackedVector3Array()
	var halves := PackedFloat32Array()
	var steeps := PackedFloat32Array()
	var downs := PackedFloat32Array()  # metres down the run
	var lip_row := 0
	var foot_row := 0
	for k in range(maxi(first - 1, 0), mini(last + 1, pts.size() - 1)):  # (2 m over the river above and below, so there is no gap)
		var a := Vector3(pts[k][0], pts[k][2], pts[k][1])
		var b := Vector3(pts[k + 1][0], pts[k + 1][2], pts[k + 1][1])
		var a2 := Vector2(a.x, a.z)
		var b2 := Vector2(b.x, b.z)
		var p0 := Vector2(pts[maxi(k - 1, 0)][0], pts[maxi(k - 1, 0)][1])
		var p3 := Vector2(pts[mini(k + 2, pts.size() - 1)][0], pts[mini(k + 2, pts.size() - 1)][1])
		var long := maxf(a.distance_to(b), 0.1)
		var t0 := maxf(0.0, 1.0 - 2.0 / long) if k < first else 0.0
		var t1 := minf(1.0, 2.0 / long) if k == last else 1.0
		var sa := (_steepness(pts, k - 1) + _steepness(pts, k)) * 0.5
		var sb := (_steepness(pts, k) + _steepness(pts, k + 1)) * 0.5
		var n := clampi(ceili((t1 - t0) * long / 1.5), 2, 40)
		var straight := Terrain.is_fall(pts[k], pts[k + 1])
		if k == first:
			lip_row = maxi(mids.size() - 1, 0)
		for j in range(0 if mids.is_empty() else 1, n + 1):
			var t := lerpf(t0, t1, float(j) / n)
			var xz := a2.lerp(b2, t) if straight else a2.cubic_interpolate(b2, p0, p3, t)  # (as _river_surface)
			var mid := Vector3(xz.x, lerpf(a.y, b.y, t), xz.y)
			downs.append(0.0 if mids.is_empty() else downs[-1] + mid.distance_to(mids[-1]))
			mids.append(mid)
			halves.append(lerpf(float(pts[k][3]), float(pts[k + 1][3]), t) * 0.55)
			steeps.append(clampf(lerpf(sa, sb, t) / 1.5, 0.0, 1.0))
		if k < foot:
			foot_row = mids.size() - 1
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var drops := PackedVector3Array()
	var ways := PackedVector3Array()
	var rows := mids.size()
	for r in rows:
		var half := halves[r]
		var steep := steeps[r]
		var way := (mids[mini(r + 1, rows - 1)] - mids[maxi(r - 1, 0)]).normalized()
		var flat := Vector3(way.x, 0.0, way.z)
		if flat.length() < 0.001:
			flat = f.out
		var side := Vector3.UP.cross(flat).normalized()
		var up := way.cross(side).normalized()
		if up.y < 0.0:
			up = -up
		var ends := clampf(minf(r, rows - 1 - r) / 2.0, 0.0, 1.0)
		var churn := clampf(1.0 - absf(downs[r] - downs[foot_row]) / 4.0, 0.0, 1.0)
		for c in COLS + 1:
			var u := float(c) / COLS
			var p := mids[r] + side * ((u * 2.0 - 1.0) * half) + up * (0.12 + 0.3 * sin(u * PI) * steep)  # (its middle full, its edges on the banks)
			verts.append(p)
			norms.append((up + side * (-cos(u * PI) * 0.35 * steep)).normalized())
			uvs.append(Vector2(u * half * 2.0, downs[r]))
			uv2.append(Vector2(u, 0.0))
			cols.append(Color(steep, ends, churn))
			if r >= lip_row and r <= foot_row and c > 0 and c < COLS:
				drops.append(p + up * 0.1)
				ways.append((way + up * 0.3).normalized())
			if r > 0 and c < COLS:
				var i0 := (r - 1) * (COLS + 1) + c
				var i1 := i0 + COLS + 1
				idx.append_array([i0, i0 + 1, i1, i0 + 1, i1 + 1, i1])
	f.drops = drops
	f.ways = ways
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if _run_mat == null:
		_run_mat = ShaderMaterial.new()
		_run_mat.shader = preload("res://src/view/fall_run.gdshader")
		_run_mat.set_shader_parameter("noise_tex", _material.get_shader_parameter("noise_tex"))
		_run_mat.render_priority = 1  # (after the river and the sea, which are see-through too and were painted over it)
	return mesh


## Metres down per metre along of a river's piece k (0 past its ends).
static func _steepness(pts: Array, k: int) -> float:
	if k < 0 or k >= pts.size() - 1:
		return 0.0
	return (float(pts[k][2]) - float(pts[k + 1][2])) / maxf(Vector2(pts[k][0], pts[k][1]).distance_to(Vector2(pts[k + 1][0], pts[k + 1][1])), 0.1)


## The drops that tear off a fall: born all over its water (_run_sheet), thrown along it and a little out; and the splash at
## its foot. GPU particles: Forward+ only (the Compatibility renderer keeps the sheet alone).
func _pour(f: Dictionary) -> Node:
	if RenderingServer.get_current_rendering_method() == "gl_compatibility" or DisplayServer.get_name() == "headless":
		return null
	var drops: PackedVector3Array = f.drops
	var ways: PackedVector3Array = f.ways
	if drops.is_empty():
		return null
	var width := maxf((f.l0 as Vector3).distance_to(f.l1), 1.0)
	var foot: Vector3 = f.foot
	var out: Vector3 = f.out
	var sheet: Node3D = f.sheet
	var where := Image.create_empty(drops.size(), 1, false, Image.FORMAT_RGBF)
	var whither := Image.create_empty(drops.size(), 1, false, Image.FORMAT_RGBF)
	var box := AABB(Vector3.ZERO, Vector3.ZERO)
	for k in drops.size():
		var p := drops[k] - foot
		box = box.expand(p)
		where.set_pixel(k, 0, Color(p.x, p.y, p.z))
		whither.set_pixel(k, 0, Color(ways[k].x, ways[k].y, ways[k].z))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_DIRECTED_POINTS
	pm.emission_point_texture = ImageTexture.create_from_image(where)
	pm.emission_normal_texture = ImageTexture.create_from_image(whither)
	pm.emission_point_count = drops.size()
	pm.direction = Vector3(0.0, 0.0, 1.0)  # (z = the way in the picture)
	pm.spread = 9.0
	pm.initial_velocity_min = 3.5
	pm.initial_velocity_max = 7.0
	pm.turbulence_enabled = true  # the drops break up into ropes and lumps
	pm.turbulence_noise_strength = 0.8
	pm.turbulence_noise_scale = 3.0
	pm.turbulence_influence_min = 0.04
	pm.turbulence_influence_max = 0.12
	pm.gravity = Vector3(0.0, -6.0, 0.0)
	pm.scale_min = 0.6
	pm.scale_max = 1.5
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 0.6, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	_keep_pour = [pm]  # (kept: with the last fall gone its shader would be thrown away, and compiled again at the next)
	var pour := GPUParticles3D.new()
	pour.name = "Pour"
	pour.amount = clampi(int(width * float(f.drop) * 15.0), 200, 1800)
	pour.lifetime = 0.8
	pour.randomness = 0.5
	pour.local_coords = false
	pour.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY  # each drop stretched along the way it moves, facing you
	pour.process_material = pm
	pour.draw_pass_1 = _drop_mesh(0.10, 0.45, true)
	pour.visibility_aabb = box.grow(5.0)
	pour.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheet.add_child(pour)
	pour.global_position = foot
	var sm := ParticleProcessMaterial.new()
	sm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	sm.emission_box_extents = Vector3(width * 0.45, 0.1, 0.8)
	sm.direction = Vector3.UP
	sm.spread = 55.0
	sm.initial_velocity_min = 1.5
	sm.initial_velocity_max = 4.5
	sm.gravity = Vector3(0.0, -9.81, 0.0)
	sm.scale_min = 0.6
	sm.scale_max = 1.4
	_keep_pour.append(sm)
	var splash := GPUParticles3D.new()
	splash.name = "PourSplash"
	splash.amount = clampi(int(width * 50.0), 200, 1000)
	splash.lifetime = 1.1
	splash.randomness = 0.5
	splash.local_coords = false
	splash.process_material = sm
	splash.draw_pass_1 = _drop_mesh(0.16, 0.45)
	splash.visibility_aabb = AABB(Vector3(-width - 4.0, -3.0, -width - 4.0), Vector3(width * 2.0 + 8.0, 9.0, width * 2.0 + 8.0))
	splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheet.add_child(splash)
	splash.global_transform = Transform3D(Basis(Vector3.UP.cross(out).normalized(), Vector3.UP, out), foot + Vector3.UP * 0.2)
	return pour


static var _keep_pour: Array = []
static var _drop_mats := {}
static var _drop_tex: Texture2D = null


## A soft round drop (bright middle, fading edge), so the falling water is not made of squares.
static func _drop_texture() -> Texture2D:
	if _drop_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 32
		t.height = 32
		_drop_tex = t
	return _drop_tex


static func _drop_mesh(size: float, alpha: float, streak := false) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size * (3.2 if streak else 1.2))
	var key := "%.2f%s" % [alpha, streak]
	if not _drop_mats.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if streak:
			m.cull_mode = BaseMaterial3D.CULL_DISABLED  # (the particles turn it themselves: along its fall, facing you)
		else:
			m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			m.billboard_keep_scale = true
		m.render_priority = 2  # (over the sheet of the fall)
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = _drop_texture()
		m.albedo_color = Color(0.86, 0.94, 1.0, alpha)
		_drop_mats[key] = m
	q.material = _drop_mats[key]
	return q


## How a waterfall throws whoever is under it (m/s to add): pressed down and out under the falling water, pushed out
## and under in the churning pool at its foot. Zero away from every fall.
func fall_push(p: Vector3) -> Vector3:
	if _falls_seen != falls.size() or Vector2(p.x - _falls_at.x, p.z - _falls_at.z).length_squared() > 100.0:  # (only those near by are asked: there are hundreds)
		_falls_seen = falls.size()
		_falls_at = p
		_falls_near = falls.filter(func(f: Dictionary) -> bool: return absf(p.x - f.foot.x) < 31.0 and absf(p.z - f.foot.z) < 31.0)
	for f: Dictionary in _falls_near:
		var foot: Vector3 = f.foot
		if absf(p.x - foot.x) > 20.0 or absf(p.z - foot.z) > 20.0:
			continue
		var out: Vector3 = f.out
		var across: Vector3 = f.across
		var half := across.length() * 0.5 + 0.5
		var rel := p - foot
		var side := absf(rel.dot(across.normalized()))
		var ahead := rel.dot(out)  # metres downstream of the foot
		if side > half or ahead < -1.5 or ahead > 4.0 or p.y > float(f.lip.y) + 0.5:
			continue
		var power: float = f.power
		var under := 1.0 - smoothstep(1.0, 4.0, ahead)
		return out * (1.5 + 2.0 * under) * power + Vector3.DOWN * 3.5 * under * power
	return Vector3.ZERO


var _falls_by: Array[Dictionary] = []
var _falls_by_at := Vector3.INF
var _falls_by_seen := -1


## The falls whose foot lies within 100 m of p on each axis (asked anew after 16 m: there are hundreds in the world).
func falls_by(p: Vector3) -> Array[Dictionary]:
	if _falls_by_seen != falls.size() or Vector2(p.x - _falls_by_at.x, p.z - _falls_by_at.z).length_squared() > 256.0:
		_falls_by_seen = falls.size()
		_falls_by_at = p
		_falls_by = falls.filter(func(f: Dictionary) -> bool: return absf(p.x - f.foot.x) < 100.0 and absf(p.z - f.foot.z) < 100.0)
	return _falls_by


func _water_view(i: int) -> void:
	var isl: Dictionary = terrain.islands[i]
	if isl.get("rivers", []).is_empty() and isl.get("lakes", []).is_empty():
		return
	var sea := get_tree().current_scene.get_node_or_null("Water") as MeshInstance3D if get_tree().current_scene else null
	var mat: Material = sea.get_active_material(0) if sea else null
	if mat == null:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.1, 0.45, 0.75, 0.85)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat = m
	for ri in isl.get("rivers", []).size():
		var pts: Array = isl.rivers[ri].pts
		var side := []
		for k in pts.size():
			var a := Vector2(pts[maxi(k - 1, 0)][0], pts[maxi(k - 1, 0)][1])
			var b := Vector2(pts[mini(k + 1, pts.size() - 1)][0], pts[mini(k + 1, pts.size() - 1)][1])
			var across := (b - a).normalized().orthogonal() * float(pts[k][3]) * 0.5
			var c := Vector2(pts[k][0], pts[k][1])
			side.append([Vector3(c.x + across.x, float(pts[k][2]), c.y + across.y), Vector3(c.x - across.x, float(pts[k][2]), c.y - across.y)])
		var st := _river_surface(pts, float(isl.rivers[ri].depth))
		var mi := MeshInstance3D.new()
		mi.name = "River_%d_%d" % [i, ri]
		mi.mesh = st
		mi.material_override = _river_material()
		mi.layers = 1 | 4
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 3000.0
		add_child(mi)
		var k := 0
		while k < pts.size() - 1:  # a run of steep pieces is one cascade: one waterfall from its top to its foot
			if Terrain.is_fall(pts[k], pts[k + 1]):
				var e := k + 1
				while e < pts.size() - 1 and Terrain.is_fall(pts[e], pts[e + 1]) and float(pts[k][2]) - float(pts[e + 1][2]) < 40.0:  # (a long cascade down a mountain: a fall every 40 m or so)
					e += 1
				_waterfall(i, ri, k, e, side[k], side[e])
				k = e
			else:
				k += 1
	for li in isl.get("lakes", []).size():
		var lake: Dictionary = isl.lakes[li]
		var mi := MeshInstance3D.new()
		mi.name = "Lake_%d_%d" % [i, li]
		mi.mesh = _lake_surface(float(lake.r) * 1.05)
		mi.material_override = _river_material()
		mi.layers = 1 | 4
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 4000.0
		add_child(mi)
		mi.position = Vector3(lake.pos[0], float(lake.level), lake.pos[1])


## The water of one river as a fine mesh: the course smoothed (Catmull-Rom through its points), a cross-section of 9 vertices
## a little wider than the carved channel (the banks hide the edges), a vertex every ~2 m along. The shader lifts the
## vertices into waves that run downstream (river.gdshader), so this is real geometry that moves, not a flat picture.
## A step that is a waterfall stays one straight piece. UV.x = 0..1 across, UV.y = metres along, COLOR.r = speed / 6.
const HANG := 3.0  ## metres a river surface may stand over the ground before it is drawn running down it (_river_surface)


func _river_surface(pts: Array, depth: float) -> ArrayMesh:
	var centre: Array = []  # [Vector2 xz, surface, width, speed, metres along]
	var along := 0.0
	for k in pts.size() - 1:
		var p0 := Vector2(pts[maxi(k - 1, 0)][0], pts[maxi(k - 1, 0)][1])
		var p1 := Vector2(pts[k][0], pts[k][1])
		var p2 := Vector2(pts[k + 1][0], pts[k + 1][1])
		var p3 := Vector2(pts[mini(k + 2, pts.size() - 1)][0], pts[mini(k + 2, pts.size() - 1)][1])
		var run := p1.distance_to(p2)
		var fall := Terrain.is_fall(pts[k], pts[k + 1])
		var speed := 5.5 if fall else clampf(0.35 + 9.0 * sqrt(maxf(float(pts[k][2]) - float(pts[k + 1][2]), 0.0) / maxf(run, 0.1)), 0.3, 3.5)
		var n := 1 if fall else clampi(ceili(run / 2.0), 1, 60)
		for j in n:
			var f := float(j) / n
			var xz := p1.lerp(p2, f) if fall else p1.cubic_interpolate(p2, p0, p3, f)
			centre.append([xz, lerpf(float(pts[k][2]), float(pts[k + 1][2]), f), lerpf(float(pts[k][3]), float(pts[k + 1][3]), f), speed, along + run * f, fall])
		along += run
	centre.append([Vector2(pts[-1][0], pts[-1][1]), float(pts[-1][2]), float(pts[-1][3]), centre[-1][3] if not centre.is_empty() else 0.5, along, false])
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	const ACROSS := 9
	for k in centre.size():
		var a: Vector2 = centre[maxi(k - 1, 0)][0]
		var b: Vector2 = centre[mini(k + 1, centre.size() - 1)][0]
		var side := (b - a).normalized().orthogonal()
		var half := float(centre[k][2]) * 0.5 * 1.3
		# (2026-12-16) where the planned surface stands more than HANG over the ground (a steep slope, a gully) the sheet
		# hung in the air: a dark slab on the mountainside from the valley, a navy ceiling from below. There the water
		# runs down the ground instead (river.gdshader draws steep water as a white cascade).
		var y := float(centre[k][1])
		var ground: float = terrain.height(centre[k][0].x, centre[k][0].y)
		if y - ground > maxf(HANG, depth + 0.6):  # (its own bed lies `depth` under it: a deep river was drawn metres down in its trench, with a step at every fall)
			y = ground + 0.4
		for u in ACROSS:
			var f := float(u) / (ACROSS - 1)
			var o := (f * 2.0 - 1.0) * half
			verts.append(Vector3(centre[k][0].x + side.x * o, y, centre[k][0].y + side.y * o))
			uvs.append(Vector2(f, float(centre[k][4])))
			cols.append(Color(float(centre[k][3]) / 6.0, 0.0, 0.0))
	for k in centre.size() - 1:
		if centre[k][5]:
			continue  # over a waterfall there is no sheet of river: the fall has its own (_run_sheet)
		for u in ACROSS - 1:
			var i0 := k * ACROSS + u
			idx.append_array([i0, i0 + 1, i0 + ACROSS, i0 + 1, i0 + ACROSS + 1, i0 + ACROSS])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# (Godot stores vertices relative to the mesh's box: a huge box would round positions to metres. Keep it tight, a little taller for the waves.)
	var box := AABB(verts[0], Vector3.ZERO)
	for v: Vector3 in verts:
		box = box.expand(v)
	mesh.custom_aabb = box.grow(0.6)
	return mesh


## A lake: a disc of rings and spokes (local to its centre) with the same liquid shader, flowing slowly (a gentle drift).
## UV.x = 0..1 across (west-east), UV.y = metres from the west edge, so the waves run eastward.
func _lake_surface(r: float) -> ArrayMesh:
	var rings := clampi(ceili(r / 6.0), 4, 40)
	var spokes := clampi(ceili(r / 3.0), 24, 96)
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	verts.append(Vector3.ZERO)
	uvs.append(Vector2(0.5, r))
	cols.append(Color(0.12, 0.0, 0.0))
	for ri in range(1, rings + 1):
		for si in spokes:
			var a := TAU * si / spokes
			var o := Vector2.from_angle(a) * r * ri / rings
			verts.append(Vector3(o.x, 0.0, o.y))
			uvs.append(Vector2(o.x / (2.0 * r) + 0.5, o.x + r))
			cols.append(Color(0.12, 0.0, 0.0))
	for si in spokes:
		idx.append_array([0, 1 + si, 1 + (si + 1) % spokes])
	for ri in range(1, rings):
		for si in spokes:
			var a0 := 1 + (ri - 1) * spokes + si
			var a1 := 1 + (ri - 1) * spokes + (si + 1) % spokes
			var b0 := 1 + ri * spokes + si
			var b1 := 1 + ri * spokes + (si + 1) % spokes
			idx.append_array([a0, b0, a1, a1, b0, b1])
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(Vector3(-r, -0.6, -r), Vector3(2.0 * r, 1.2, 2.0 * r))
	return mesh


static var _river_mat: ShaderMaterial = null


## One shared material for every river: streaks and foam that run downstream (river.gdshader).
static func _river_material() -> ShaderMaterial:
	if _river_mat == null:
		_river_mat = ShaderMaterial.new()
		_river_mat.shader = load("res://src/view/river.gdshader")
	return _river_mat


var _ring_wait := 0.0
const SPRAY_RANGE := 400.0  ## a waterfall's spray is drawn and simulated only this close (Settings "effects")
var ring_scale := 1.0  ## x every ring's load/unload distance (Settings "view_distance")
## Every waterfall: {lip, foot, across (lip vector), out (downstream, flat), drop (m), power, sheet, run (its water, once
## you came near), pour (its drops)}.
## water_sim.gd churns the pools; fall_push() throws whoever stands or swims under one.
var falls: Array[Dictionary] = []
var _falls_near: Array[Dictionary] = []
var _falls_at := Vector3.INF
var _falls_seen := -1
var _spray_wait := 0.0
var _veil_mat: ShaderMaterial = null


func _process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or terrain == null:
		return
	var here := Vector2(player.global_position.x, player.global_position.z)
	var t1 := Spans.start()
	_chunk_step(here)
	Spans.add("ground", t1)
	if player.get("_boat") == null:  # (aboard, the deck carries you)
		stand_on(here)
	if _arrival_left > 0.0:
		_arrival_left -= _delta
		var near := _missing(here)
		var left := 0
		for m: Array in near:
			left += 1 if m[0] <= ARRIVED else 0
		_arrival_wanted = maxi(_arrival_wanted, left)
		var share := 0.85 * (1.0 - float(left) / maxi(_arrival_wanted, 1))
		if left == 0 and _arrival_left <= PEOPLE_IN:
			share = 0.85 + 0.15 * (1.0 - clampf(_arrival_left / PEOPLE_IN, 0.0, 1.0))
		get_node("/root/Loading").step("Dropping anchor", share)
		if (near.is_empty() or near[0][0] > ARRIVED) and get_parent().props_ready(here.x, here.y) and (get_node_or_null("../Dressing") == null or get_node("../Dressing").laid(here)):  # the ground is here: now its people (one a frame, world_gen.gd)
			if _arrival_left > PEOPLE_IN:
				_arrival_left = PEOPLE_IN
				get_parent()._check_left = 0.0
			elif _arrival_left < PEOPLE_IN - 0.2 and get_parent()._waking.is_empty():
				_arrival_left = 0.0
		if _arrival_left <= 0.0:
			get_node("/root/Loading").done()
	_far_step(here)
	_spray_wait -= _delta
	if _spray_wait <= 0.0:
		_spray_wait = 0.5
		var settings := get_node_or_null("/root/Settings")
		var spray_range: float = settings.effects_distance() if settings else SPRAY_RANGE
		var scale: float = settings.view_scale() if settings else 1.0
		if scale != ring_scale:  # View distance changed in Settings: the rings grow or shrink from here
			ring_scale = scale
			_rings_settled_at = Vector2(INF, INF)
		_near_falls(player.global_position, spray_range, 0.0 if settings and str(settings.values.get("water", "high")) == "off" else minf(spray_range, 160.0))
	_ring_wait -= _delta
	if _ring_wait <= 0.0:  # the solid ground first; then one distant tile a frame until the rings are full
		_ring_wait = 0.0 if _ring_step(here) else 0.25  # (tiles build on a worker thread: check each frame while busy)


const FEET := 1.5  ## metres round you that must be solid at once
const DEEP_ENOUGH := 2.0  ## metres of water: you float there (player.gd SWIM_DEPTH 1.3)
const ARRIVED := 110.0  ## metres of ground that must be there before the arrival screen goes


## Teleported or loaded onto land that isn't built yet: what is under your feet is built now, so you can't fall through
## (0.1-0.5 s a chunk); the rest comes from the worker threads, nearest first. Over deep water nobody stands on the
## floor: nothing waits. (2026-12-25: 9 whole chunks were built at once, at sea too, and ~50 for a fast travel: freezes
## of 3-5 s off a new island and far longer on arriving at one.)
func stand_on(here: Vector2) -> void:
	for k in 4:
		var p := here + Vector2(FEET if k % 2 else -FEET, FEET if k > 1 else -FEET)
		if ground_ready(p.x, p.y) or terrain.height_fast(p.x, p.y) < terrain.water_at(p.x, p.y) - DEEP_ENOUGH:
			continue
		_build_chunk(Vector2i(floori(p.x / CHUNK), floori(p.y / CHUNK)))


var _arrival_left := 0.0  ## seconds the arrival screen may still stay
var _arrival_wanted := 0  ## chunks that were missing near you when it went up (the bar counts them down)
const PEOPLE_IN := 1.5  ## at most this much of it for the people to come in, once the ground is there


## After a jump across the map: the loading screen stays up while the ground near you comes in (_process takes it down).
func cover_arrival() -> void:
	if DisplayServer.get_name() == "headless" or get_tree().paused:
		return
	_arrival_left = 15.0
	_arrival_wanted = 0
	get_node("/root/Loading").step("Dropping anchor", 0.0)


## Loads up to `budget` missing chunks (nearest first) and frees far ones. Tests call it with a big budget.
var _settled_at := Vector2(INF, INF)  ## where a scan last found every chunk in place (no need to look again close by)
var _rings_settled_at := Vector2(INF, INF)
const RESCAN := 4.0  ## metres you move before chunks are looked through again (once everything round you is built)
const RING_RESCAN := 32.0  ## the same for the distant rings (their tiles are 256-384 m)


func stream_around(center: Vector2, budget: int) -> void:
	_chunk_finish()
	if center.distance_to(_settled_at) < RESCAN:
		return  # (nothing was missing a few metres from here: hundreds of checks a frame saved)
	var wanted := _missing(center)
	for i in mini(budget, wanted.size()):
		_build_chunk(wanted[i][1])
	_settled_at = center if wanted.size() <= budget else Vector2(INF, INF)


## The same for the start of a world, behind the loading screen: every missing chunk, on the worker threads, telling
## how far it got (0..1). It was one long call that left the loading bar still for 9 s.
func fill_around(center: Vector2, progress: Callable) -> void:
	_chunk_finish()
	var wanted := _missing(center)
	var next := 0
	while next < wanted.size() or not _chunk_tasks.is_empty():
		while next < wanted.size() and _chunk_tasks.size() < CHUNK_WORKERS:
			var job := {"key": wanted[next][1]}
			_chunk_tasks.append([WorkerThreadPool.add_task(_chunk_work.bind(job), true, "terrain chunk"), job])
			next += 1
		var t: Array = _chunk_tasks.pop_front()
		WorkerThreadPool.wait_for_task_completion(t[0])
		_chunk_place(t[1])
		progress.call(float(next - _chunk_tasks.size()) / wanted.size())
	_settled_at = center


## One ring tile per call (nearest first, inner ring first); tiles beyond a ring's unload distance go. True = built one.
func stream_rings(center: Vector2) -> bool:
	var pick := _ring_pick(center)
	if pick.is_empty():
		return false
	_build_tile(pick[0], pick[1])
	return true


## The game's way (from _process): the next tile is built on a worker thread; the main thread only adds the finished
## mesh (a tile cost ~80 ms of the frame on the dev Mac). True while there is work.
## (2026-12-16) RING_WORKERS tiles at once: one at a time left the island's coarse far model (heights every ~56 m on
## big islands) standing round the exact near ground for many seconds, and a crag of the near ground stood out of
## that smooth old mountain as a dark slab until the Mid tiles came.
const RING_WORKERS := 3
var _ring_tasks: Array = []  ## [[task id, job]]
var _ring_busy := {}  ## Vector3i(ring, key) being built: not picked twice


func _ring_step(center: Vector2) -> bool:
	for t: Array in _ring_tasks.duplicate():
		if WorkerThreadPool.is_task_completed(t[0]):
			WorkerThreadPool.wait_for_task_completion(t[0])
			_ring_tasks.erase(t)
			_ring_busy.erase(Vector3i(t[1].r, t[1].key.x, t[1].key.y))
			var t0 := Spans.start()
			_place_tile(t[1])
			Spans.add("tile", t0)
			return true  # (one a frame: three at once were a hitch)
	while _ring_tasks.size() < RING_WORKERS:
		var pick := _ring_pick(center)
		if pick.is_empty():
			break
		var job := {"r": pick[0], "key": pick[1]}
		_ring_busy[Vector3i(pick[0], pick[1].x, pick[1].y)] = true
		_ring_tasks.append([WorkerThreadPool.add_task(_tile_work.bind(job), false, "terrain ring tile"), job])
	return not _ring_tasks.is_empty()


const CHUNK_WORKERS := 3
var _chunk_tasks: Array = []  ## [[task id, job]]


## The game's way: the nearest missing chunks are computed on worker threads; the main thread only adds them, one a frame.
func _chunk_step(center: Vector2) -> void:
	for t: Array in _chunk_tasks:
		if WorkerThreadPool.is_task_completed(t[0]):
			WorkerThreadPool.wait_for_task_completion(t[0])
			_chunk_tasks.erase(t)
			if not _chunks.has(t[1].key):
				_chunk_place(t[1])
			break
	if _chunk_tasks.size() >= CHUNK_WORKERS or center.distance_to(_settled_at) < RESCAN:
		return
	var busy := _chunk_tasks.map(func(t: Array) -> Vector2i: return t[1].key)
	var wanted := _missing(center).filter(func(w: Array) -> bool: return not w[1] in busy)
	if wanted.is_empty():
		if _chunk_tasks.is_empty():
			_settled_at = center
		return
	for w: Array in wanted.slice(0, CHUNK_WORKERS - _chunk_tasks.size()):
		var job := {"key": w[1]}  # (high priority: solid ground goes before the distant tiles)
		_chunk_tasks.append([WorkerThreadPool.add_task(_chunk_work.bind(job), true, "terrain chunk"), job])


func _chunk_finish() -> void:
	for t: Array in _chunk_tasks:
		WorkerThreadPool.wait_for_task_completion(t[0])
		if not _chunks.has(t[1].key):
			_chunk_place(t[1])
	_chunk_tasks.clear()


## How much wider the ground and towns are loaded while time runs fast (developer, 2026-12-29: "according to the speed"):
## 1 at usual speed and 3x, about 2 at 10x, 3 from 25x on.
static func wide() -> float:
	return clampf(sqrt(Engine.time_scale) * 0.6, 1.0, 3.0)


## Frees far chunks; returns [distance, key] of the missing ones, nearest first.
func _missing(center: Vector2) -> Array:
	for key: Vector2i in _chunks.keys():
		if _center(key).distance_to(center) > UNLOAD_RADIUS * wide():
			_chunks[key].queue_free()
			_chunks.erase(key)
	var wanted: Array = []
	var r := int(ceil(LOAD_RADIUS * wide() / CHUNK))
	var c := Vector2i(floori(center.x / CHUNK), floori(center.y / CHUNK))
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var key := c + Vector2i(dx, dz)
			if _chunks.has(key) or _empty.has(key):
				continue
			var d := _center(key).distance_to(center)
			if d <= LOAD_RADIUS * wide():
				wanted.append([d, key])
	wanted.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return wanted


func _exit_tree() -> void:
	for t: Array in _chunk_tasks:
		WorkerThreadPool.wait_for_task_completion(t[0])
	_chunk_tasks.clear()
	if _far_task != -1:
		WorkerThreadPool.wait_for_task_completion(_far_task)
		_far_task = -1
	for t: Array in _ring_tasks:
		WorkerThreadPool.wait_for_task_completion(t[0])
	_ring_tasks.clear()
	_ring_busy.clear()


## Frees ring tiles beyond their unload distance; returns [ring, key] of the nearest missing tile, or [] (all built).
func _ring_pick(center: Vector2) -> Array:
	if center.distance_to(_rings_settled_at) < RING_RESCAN:
		return []
	# The list of what is missing is made once for a place, nearest ring and tile first, and worked off (it was looked for
	# anew every frame while tiles were coming in: hundreds of squares each time).
	if center.distance_to(_ring_list_at) < RING_RESCAN and ring_scale == _ring_list_scale:
		while not _ring_list.is_empty():
			var t: Array = _ring_list.pop_back()
			var k: Vector2i = t[1]
			if not (_tiles[t[0]].has(k) or _tiles_empty[t[0]].has(k) or _ring_busy.has(Vector3i(t[0], k.x, k.y))):
				return [t[0], k]
		_rings_settled_at = _ring_list_at  # every ring is full round there
		return []
	_ring_list.clear()
	_ring_list_at = center
	_ring_list_scale = ring_scale
	for r in RINGS.size():
		var ring: Dictionary = RINGS[r]
		for key: Vector2i in _tiles[r].keys():
			if _tile_center(ring, key).distance_to(center) > float(ring.unload) * ring_scale:
				_tiles[r][key].queue_free()
				_tiles[r].erase(key)
	for r in RINGS.size():
		var ring: Dictionary = RINGS[r]
		var size: float = ring.size
		var span := int(ceil(float(ring.load) * ring_scale / size))
		var c := Vector2i(floori(center.x / size), floori(center.y / size))
		for dx in range(-span, span + 1):
			for dz in range(-span, span + 1):
				var key := c + Vector2i(dx, dz)
				if _tiles[r].has(key) or _tiles_empty[r].has(key) or _ring_busy.has(Vector3i(r, key.x, key.y)):
					continue
				var d := _tile_center(ring, key).distance_to(center)
				if d <= float(ring.load) * ring_scale:
					_ring_list.append([r, key, r * 1e6 + d])
	_ring_list.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2])  # (taken from the end)
	return _ring_pick(center)


var _ring_list: Array = []  ## [ring, tile, order], the next one last
var _ring_list_at := Vector2(INF, INF)
var _ring_list_scale := 0.0


func _tile_center(ring: Dictionary, key: Vector2i) -> Vector2:
	return Vector2((key.x + 0.5) * float(ring.size), (key.y + 0.5) * float(ring.size))


func _build_tile(r: int, key: Vector2i) -> void:
	var job := {"r": r, "key": key}
	_tile_work(job)
	_place_tile(job)


## The costly part of a ring tile (heights + vertex arrays), on a worker thread in the game (_ring_step).
func _tile_work(job: Dictionary) -> void:
	var ring: Dictionary = RINGS[job.r]
	var key: Vector2i = job.key
	var size: float = ring.size
	var step: float = ring.step
	var origin := Vector2(key.x * size, key.y * size)
	var mid := origin + Vector2(size, size) / 2.0
	job.empty = true
	var near := false
	for isl: Dictionary in terrain.islands:
		if mid.distance_to(Vector2(isl.pos[0], isl.pos[1])) < float(isl.radius) * Terrain.BOUND + size * 0.75:
			near = true
			break
	if not near:
		return
	var n := int(size / step)
	var heights := _heights(Cache.Kind.MID if job.r == 0 else Cache.Kind.FINE, key, origin, n, step)
	if heights.is_empty():
		return
	var mine := terrain.island_at(mid.x, mid.y)
	job.arrays = _grid_arrays(heights, n, step, -float(ring.sink), mine if mine != -1 else _nearest(origin), origin)
	job.origin = origin
	job.empty = false
	if job.r == 0:  # far forests (impostors): the same trees the chunks grow, worked out per 64 m chunk so none moves
		var trees: Array = []
		var per := int(size / CHUNK)
		for cx in per:
			for cz in per:
				var sub := origin + Vector2(cx, cz) * CHUNK
				for i in terrain.islands.size():
					var isl: Dictionary = terrain.islands[i]
					if (sub + Vector2(CHUNK, CHUNK) / 2.0).distance_to(Vector2(isl.pos[0], isl.pos[1])) < float(isl.radius) * Terrain.BOUND + CHUNK:
						for p: Dictionary in Flora.scatter(terrain, i, _biomes[i], sub, CHUNK):
							if FloraView.SHADOWED.has(p.kind):
								trees.append(p)
		job.trees = trees


## Main thread: the finished tile goes into the world (or is remembered as empty).
func _place_tile(job: Dictionary) -> void:
	var r: int = job.r
	var key: Vector2i = job.key
	if job.empty:
		_tiles_empty[r][key] = true
		return
	var ring: Dictionary = RINGS[r]
	var mi := MeshInstance3D.new()
	mi.name = "%s_%d_%d" % [ring.name, key.x, key.y]
	mi.mesh = _mesh_from(job.arrays)
	mi.material_override = _coarse
	mi.layers = 1 | 4  # (in the mirrors: mirrors.gd IN)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position = Vector3(job.origin.x, 0.0, job.origin.y)
	_tiles[r][key] = mi
	if not job.get("trees", []).is_empty():
		FloraView.add_impostors(mi, job.trees, job.origin)


func ring_tile_count(r: int) -> int:
	return _tiles[r].size()


## True when the ground under this point is solid (its chunk is built), or there's no land there at all.
func ground_ready(x: float, z: float) -> bool:
	var key := Vector2i(floori(x / CHUNK), floori(z / CHUNK))
	return _chunks.has(key) or _empty.has(key)


func chunk_count() -> int:
	return _chunks.size()


func _center(key: Vector2i) -> Vector2:
	return Vector2((key.x + 0.5) * CHUNK, (key.y + 0.5) * CHUNK)


func _build_chunk(key: Vector2i) -> void:
	var job := {"key": key}
	_chunk_work(job)
	_chunk_place(job)


## The costly part of a chunk (heights + vertex arrays): pure CPU work, safe on a worker thread.
func _chunk_work(job: Dictionary) -> void:
	var key: Vector2i = job.key
	var origin := Vector2(key.x * CHUNK, key.y * CHUNK)
	job.empty = true
	if terrain.island_at(origin.x + CHUNK / 2.0, origin.y + CHUNK / 2.0) == -1 and not _near_island(origin):
		return
	var n := roundi(CHUNK / STEP)
	var heights := _heights(Cache.Kind.CHUNK, key, origin, n, STEP)
	if heights.is_empty():
		return
	var mine := terrain.island_at(origin.x + CHUNK / 2.0, origin.y + CHUNK / 2.0)
	job.arrays = _grid_arrays(heights, n, STEP, 0.0, mine if mine != -1 else _nearest(origin), origin)
	job.empty = job.arrays.is_empty()
	job.solid = PackedFloat32Array()
	job.solid.resize(heights.size())
	for i in heights.size():
		job.solid[i] = heights[i] / STEP  # (the shape is scaled by STEP as a whole)
	# plants and stones are worked out here too, off the main thread (stones ask the ground ~1000 times a chunk)
	var growth := []
	for i in terrain.islands.size():
		var isl: Dictionary = terrain.islands[i]
		if (origin + Vector2(CHUNK, CHUNK) / 2.0).distance_to(Vector2(isl.pos[0], isl.pos[1])) < float(isl.radius) * Terrain.BOUND + CHUNK:
			growth.append([i, Flora.scatter(terrain, i, _biomes[i], origin, CHUNK), Flora.stones(terrain, i, _biomes[i], origin, CHUNK)])
	job.growth = growth


## Main thread: the chunk goes into the world with its collision and plants.
func _chunk_place(job: Dictionary) -> void:
	var key: Vector2i = job.key
	if job.empty:
		_empty[key] = true
		return
	var origin := Vector2(key.x * CHUNK, key.y * CHUNK)
	var mesh := _mesh_from(job.arrays)
	var body := StaticBody3D.new()
	body.name = "Chunk_%d_%d" % [key.x, key.y]
	body.add_to_group("walkable")  # the ground itself (character._is_blocked)
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	body.position = Vector3(origin.x, 0.0, origin.y)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	body.add_child(mi)
	mi.layers = 1 | 4  # (in the mirrors: mirrors.gd IN)
	# A height field with the very triangles you see (2026-12-26): 0.5 ms. Made from the mesh it took 20 ms a chunk, each
	# time you walked 64 m, reading the triangles back from the graphics card on top of that. (Test: test_hitboxes.)
	var col := CollisionShape3D.new()
	var field := HeightMapShape3D.new()
	field.map_width = roundi(CHUNK / STEP) + 1
	field.map_depth = field.map_width
	field.map_data = job.solid
	col.shape = field
	col.scale = Vector3.ONE * STEP
	col.position = Vector3(CHUNK / 2.0, 0.0, CHUNK / 2.0)
	body.add_child(col)
	for g: Array in job.get("growth", []):  # plants and stones of every island this chunk touches (made in _chunk_work)
		var i: int = g[0]
		if not g[1].is_empty():
			FloraView.add(body, g[1], origin, "#" + _biomes[i].colors.rock.to_html(false))
		if not g[2].is_empty():
			FloraView.add_stones(body, g[2], origin, _biomes[i].colors.rock)
	_chunks[key] = body


## The piece of ground under a point is made anew (a save has other trees standing: breakage.gd).
func redo_chunk(at: Vector2) -> void:
	var key := Vector2i(floori(at.x / CHUNK), floori(at.y / CHUNK))
	if not _chunks.has(key):
		return
	var old: Node = _chunks[key]
	_chunks.erase(key)
	remove_child(old)
	old.queue_free()
	_build_chunk(key)


## Any island's edge within reach of this chunk (the chunk centre alone can miss a coast).
func _near_island(origin: Vector2) -> bool:
	var mid := origin + Vector2(CHUNK, CHUNK) / 2.0
	for isl: Dictionary in terrain.islands:
		if mid.distance_to(Vector2(isl.pos[0], isl.pos[1])) < float(isl.radius) * Terrain.BOUND + CHUNK * 0.75:
			return true
	return false


## The island whose shore is closest to this chunk (for its colours).
func _nearest(origin: Vector2) -> int:
	var best := 0
	var gap := INF
	for i in terrain.islands.size():
		var isl: Dictionary = terrain.islands[i]
		var d := origin.distance_to(Vector2(isl.pos[0], isl.pos[1])) - float(isl.radius)
		if d < gap:
			gap = d
			best = i
	return best


## An island's coarse far view is only needed once it could be seen: the camera sees 4 km (Godot's default far
## plane) and the fog hides it before that. Built nearest first, one at a time, on a worker thread (building all
## ~30 at start was 76 of 92 s of a test world's loading on the dev Mac).
const FAR_VIEW := 6000.0  ## metres from an island's edge at which its far view is made
var _far_done := {}  ## island index -> true (made, or being made)
var _far_task := -1
var _far_job := {}


var _far_asked := Vector2(INF, INF)


func _far_step(here: Vector2) -> void:
	if _far_task != -1:
		if not WorkerThreadPool.is_task_completed(_far_task):
			return
		WorkerThreadPool.wait_for_task_completion(_far_task)
		_far_task = -1
		_far_place(_far_job)
	if here.distance_squared_to(_far_asked) < 400.0 or _far_done.size() >= terrain.islands.size():
		return  # (nothing new has come near since)
	var best := -1
	var best_d := FAR_VIEW
	for i in terrain.islands.size():
		if _far_done.has(i):
			continue
		var isl: Dictionary = terrain.islands[i]
		var d := here.distance_to(Vector2(isl.pos[0], isl.pos[1])) - float(isl.radius) * Terrain.BOUND
		if d < best_d:
			best_d = d
			best = i
	if best != -1:
		_far_done[best] = true
		_far_job = {"i": best}
		_far_task = WorkerThreadPool.add_task(_far_work.bind(_far_job), false, "island far view")
	else:
		_far_asked = here


## Tests and probes: every island's far view now, on this thread.
func build_far_views() -> void:
	for i in terrain.islands.size():
		if not _far_done.has(i):
			_far_done[i] = true
			_far_view(i)


func _far_view(i: int) -> void:
	var job := {"i": i}
	_far_work(job)
	_far_place(job)


func _far_place(job: Dictionary) -> void:
	var isl: Dictionary = terrain.islands[job.i]
	var mi := MeshInstance3D.new()
	mi.name = "Far_%s" % str(isl.name).replace(" ", "_")
	mi.mesh = _mesh_from(job.arrays)
	mi.material_override = _coarse
	mi.layers = 1 | 4  # (in the mirrors: mirrors.gd IN)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position = Vector3(job.origin.x, 0.0, job.origin.y)


func _far_work(job: Dictionary) -> void:
	var i: int = job.i
	var isl: Dictionary = terrain.islands[i]
	var size: float = float(isl.radius) * Terrain.BOUND * 2.0
	var step := maxf(FAR_STEP, size / 160.0)  # big islands: coarser (seen from afar anyway), so loading stays quick
	var n := int(ceil(size / step))
	var origin := Vector2(isl.pos[0], isl.pos[1]) - Vector2(size, size) / 2.0
	var heights: Variant = Cache.fetch(Cache.Kind.FAR, i)
	if heights == null or heights.size() != (n + 1) * (n + 1):
		heights = PackedFloat32Array()
		heights.resize((n + 1) * (n + 1))
		for iz in n + 1:
			for ix in n + 1:
				heights[iz * (n + 1) + ix] = terrain.height(origin.x + ix * step, origin.y + iz * step)
		Cache.keep(Cache.Kind.FAR, i, 0, heights)
	job.arrays = _grid_arrays(heights, n, step, -FAR_SINK, i, origin)
	job.origin = origin


## The ground at a point of a chunk whose heights are known, or NAN. (2026-12-25: asked afresh, a point costs 45 us, and
## people finding their way asked for thousands.)
func _known_height(x: float, z: float) -> float:
	var key := Vector2i(floori(x / CHUNK), floori(z / CHUNK))
	if key != _known_key or _known.is_empty():
		var found: Variant = Cache.fetch(Cache.Kind.CHUNK, key.x, key.y)
		if not found is PackedFloat32Array:
			return NAN
		_known_key = key
		_known = found
	var n := roundi(CHUNK / STEP)
	var gx := clampf((x - key.x * CHUNK) / STEP, 0.0, n - 0.001)
	var gz := clampf((z - key.y * CHUNK) / STEP, 0.0, n - 0.001)
	var i := int(gz) * (n + 1) + int(gx)
	var fx := gx - int(gx)
	return lerpf(lerpf(_known[i], _known[i + 1], fx), lerpf(_known[i + n + 1], _known[i + n + 2], fx), gz - int(gz))


var _known := PackedFloat32Array()
var _known_key := Vector2i(1 << 30, 0)


## The (n+1)^2 ground heights of a square: from the cache, or worked out now and kept (terrain_cache.gd).
## Empty = nothing there to draw (all deep sea).
func _heights(kind: int, key: Vector2i, origin: Vector2, n: int, step: float) -> PackedFloat32Array:
	var found: Variant = Cache.fetch(kind, key.x, key.y)
	if found != null and (found.is_empty() or found.size() == (n + 1) * (n + 1)):
		return found
	var heights := PackedFloat32Array()
	heights.resize((n + 1) * (n + 1))
	var top := -INF
	for iz in n + 1:
		for ix in n + 1:
			var h := terrain.height(origin.x + ix * step, origin.y + iz * step)
			heights[iz * (n + 1) + ix] = h
			top = maxf(top, h)
	if top < HIDDEN_BELOW:
		heights = PackedFloat32Array()
	Cache.keep(kind, key.x, key.y, heights)
	return heights


## A grid of (n+1)^2 heights as a coloured mesh; quads fully under the sea floor are left out.
## island: whose biome colours it (index in terrain.islands); origin: world x/z of vertex (0, 0).
func _grid_mesh(heights: PackedFloat32Array, n: int, step: float, sink: float, island: int, origin: Vector2) -> ArrayMesh:
	return _mesh_from(_grid_arrays(heights, n, step, sink, island, origin))


## The mesh from _grid_arrays' output (main thread: this is where the graphics server gets it).
func _mesh_from(arrays: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if not arrays.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, _material)
	return mesh


## _grid_mesh's vertices, normals, colours as plain arrays: pure CPU work, safe on a worker thread.
## The rows of terrain.gdshader LAND and the towns of PAVED, in their order.
const LANDS := ["", "tropical", "temperate", "autumn", "snowy", "desert", "volcanic", "swamp", "savanna", "highland", "blossom", "badlands", "jungle"]
const FOLK := ["", "harbour", "whitewash", "thatch", "northern", "adobe", "blackstone"]


## The kind of land an island is (the start island has none written down: green and mild).
static func kind_of(isl: Dictionary) -> String:
	return str(isl.biome) if str(isl.get("biome", "")) != "" else "temperate"


func land_of(island: int) -> int:
	if island < 0 or island >= terrain.islands.size():
		return 0
	var isl: Dictionary = terrain.islands[island]
	return maxi(LANDS.find(kind_of(isl)), 0) + 16 * maxi(FOLK.find(str(isl.get("culture", "harbour"))), 0)


func _grid_arrays(heights: PackedFloat32Array, n: int, step: float, sink: float, island: int, origin: Vector2) -> Array:
	# Each grid point is ONE vertex shared by its quads (an index list says which three make each triangle): six times
	# fewer vertices for the graphics card and for this code than one per triangle corner, same picture (2026-12-12).
	var road := _road_field(n, step, origin)  # distance to the nearest street edge per vertex (empty = no street here)
	var biome: Dictionary = _biomes[island] if island < _biomes.size() else DEFAULT_BIOME
	var peak: float = 1.5 + float(terrain.islands[island].peak) if island < terrain.islands.size() else 60.0
	var m := n + 1
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var norms := PackedVector3Array()
	var broad := PackedVector2Array()  ## (2026-12-16) UV2.x = how level the ground is over ±8 m (as the far tiles see it): rock or grass is picked from it far off, so near and far ground agree
	broad.resize(m * m)
	var kind := float(land_of(island))  ## UV2.y = which photos this land wears, and who paved its streets (terrain.gdshader LAND, PAVED)
	var k := maxi(1, roundi(8.0 / step))
	verts.resize(m * m)
	cols.resize(m * m)
	uvs.resize(m * m)
	norms.resize(m * m)
	var idx := PackedInt32Array()
	for iz in n:
		for ix in n:
			var i := iz * m + ix
			if maxf(maxf(heights[i], heights[i + 1]), maxf(heights[i + m], heights[i + m + 1])) < HIDDEN_BELOW:
				continue
			idx.append_array([i, i + 1, i + m, i + 1, i + m + 1, i + m])
	if idx.is_empty():
		return []
	var two := 2.0 * step
	for iz in m:
		for ix in m:
			var i := iz * m + ix
			var h := heights[i]
			var x := origin.x + ix * step
			var z := origin.y + iz * step
			verts[i] = Vector3(ix * step, h + sink, iz * step)
			if h >= 2.2 and _in_town(island, x, z):  # settlements stand on grass, never on grey rock (from above it read as water)
				cols[i] = _color(2.4, biome, 1000.0, _patches.get_noise_2d(x, z))
			else:
				cols[i] = _color(h, biome, peak, _patches.get_noise_2d(x, z))
			uvs[i] = Vector2(st_uv_x(road, h, biome, peak, x, z, island), road[i]) if not road.is_empty() else Vector2(_zone(h, biome, peak), ROAD_NONE)
			# the slope from the neighbours on each side (one side at the grid's edge)
			var hl := heights[i - 1] if ix > 0 else h
			var hr := heights[i + 1] if ix < n else h
			var hu := heights[i - m] if iz > 0 else h
			var hd := heights[i + m] if iz < n else h
			var dx := two if ix > 0 and ix < n else step
			var dz := two if iz > 0 and iz < n else step
			norms[i] = Vector3(-(hr - hl) / dx, 1.0, -(hd - hu) / dz).normalized()
			var x0 := maxi(ix - k, 0)
			var x1 := mini(ix + k, n)
			var z0 := maxi(iz - k, 0)
			var z1 := mini(iz + k, n)
			broad[i] = Vector2(Vector3(-(heights[iz * m + x1] - heights[iz * m + x0]) / maxf((x1 - x0) * step, 0.01), 1.0, -(heights[z1 * m + ix] - heights[z0 * m + ix]) / maxf((z1 - z0) * step, 0.01)).normalized().y, kind)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = broad
	arrays[Mesh.ARRAY_INDEX] = idx
	return arrays

## --- Streets are the ground itself (developer, 2026-12-12: "for the streets instead of a new object it should be the own terrain with new textures").
## UV.y of every ground vertex = metres to the nearest street EDGE (negative = on the street); the ground shader paints
## worn earth / cobbles there with an irregular edge. ROAD_NONE = no street near.
const ROAD_NONE := 9.0
const ROAD_CELL := 32.0
var _street_cells := {}  ## Vector2i -> Array of [ax, az, bx, bz, half width]


## world.props: every "path" with a street (not docks or bridges, those are objects) becomes a segment of the ground paint.
func set_streets(props: Array) -> void:
	_street_cells = {}
	for p: Dictionary in props:
		if not p.type in ["path", "square"] or not p.has("town") or not p.has("from"):
			continue
		var a := Vector2(p.from[0], p.from[1])
		var b := Vector2(p.to[0], p.to[1])
		var reach := float(p.width) * 0.5 + 6.0
		var seg := [a.x, a.y, b.x, b.y, float(p.width) * 0.5]
		for cx in range(floori((minf(a.x, b.x) - reach) / ROAD_CELL), floori((maxf(a.x, b.x) + reach) / ROAD_CELL) + 1):
			for cz in range(floori((minf(a.y, b.y) - reach) / ROAD_CELL), floori((maxf(a.y, b.y) + reach) / ROAD_CELL) + 1):
				var k := Vector2i(cx, cz)
				if not _street_cells.has(k):
					_street_cells[k] = []
				_street_cells[k].append(seg)


## Distance to the nearest street edge for each vertex of an (n+1)^2 grid; empty when no street is near the grid.
func _road_field(n: int, step: float, origin: Vector2) -> PackedFloat32Array:
	if _street_cells.is_empty():
		return PackedFloat32Array()
	var size := n * step
	var any := false
	for cx in range(floori(origin.x / ROAD_CELL), floori((origin.x + size) / ROAD_CELL) + 1):
		for cz in range(floori(origin.y / ROAD_CELL), floori((origin.y + size) / ROAD_CELL) + 1):
			if _street_cells.has(Vector2i(cx, cz)):
				any = true
	if not any:
		return PackedFloat32Array()
	var out := PackedFloat32Array()
	out.resize((n + 1) * (n + 1))
	for iz in n + 1:
		for ix in n + 1:
			var x := origin.x + ix * step
			var z := origin.y + iz * step
			var best := ROAD_NONE
			var list: Array = _street_cells.get(Vector2i(floori(x / ROAD_CELL), floori(z / ROAD_CELL)), [])
			for s: Array in list:
				var ab := Vector2(s[2] - s[0], s[3] - s[1])
				var t := clampf((Vector2(x - s[0], z - s[1])).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
				var d := Vector2(x, z).distance_to(Vector2(s[0], s[1]) + ab * t) - float(s[4])
				if d < best:
					best = d
			out[iz * (n + 1) + ix] = clampf(best, -3.0, ROAD_NONE)
	return out


## (the zone number the shader reads in UV.x, same rules as the plain ground)
func st_uv_x(_road: PackedFloat32Array, h: float, biome: Dictionary, peak: float, x: float, z: float, island: int) -> float:
	if h >= 2.2 and _in_town(island, x, z):
		return 1.0
	return _zone(h, biome, peak)


## Is ground point (x, z) inside one of island `i`'s settlements (a little beyond its streets)?
func _in_town(i: int, x: float, z: float) -> bool:
	if i >= terrain.islands.size():
		return false
	for t: Dictionary in terrain.islands[i].get("towns", []):
		if Vector2(x - float(t.pos[0]), z - float(t.pos[1])).length() < float(t.radius) * 1.15:
			return true
	return false


## Which texture a height uses: 0 sand, 1 grass, 2 rock (blended between vertices).
static func _zone(h: float, biome: Dictionary, peak: float) -> float:
	if h < 2.2:
		return 0.0
	var t := clampf(h / peak, 0.0, 1.0)
	return 2.0 if t > float(biome.rock_above) else 1.0


## Ground colour by height in the island's biome: wet sand, beach, grass (low to high, with patches), rock, top.
static func _color(h: float, biome: Dictionary, peak: float, patch: float) -> Color:
	var c: Dictionary = biome.colors
	if c.low is String:
		c = DEFAULT_BIOME.colors.duplicate()  # not converted yet (setup() turns them into Colors)
		for k: String in c:
			c[k] = Color(c[k])
	if h < 0.0:
		return c.wet.lerp(DEEP, smoothstep(-0.5, -16.0, h))  # light sand in the shallows, dark down deep
	if h < 2.2:
		return c.sand
	var t := clampf(h / peak, 0.0, 1.0)
	if t > float(biome.top_above):
		return c.top
	if t > float(biome.rock_above):
		return c.rock
	var ground: Color = c.low.lerp(c.high, t / float(biome.rock_above))
	return ground.lerp(c.patch, clampf((patch - 0.15) * 3.0, 0.0, 0.7))
