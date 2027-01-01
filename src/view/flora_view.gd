extends RefCounted
## Draws src/sim/flora.gd plants on a ground chunk (M2.6): one MultiMesh per kind per chunk (a few draw calls
## for hundreds of plants), plus a trunk collider for the solid ones on the chunk's own StaticBody.
## Parts: [mesh, size, offset y, colour]. mesh: "cyl" size [top r, bottom r, height] · "ball" [radius, height]
## · "cone" [radius, height]. solid: [collider radius, height] or [] (you walk through it).

const Assets := preload("res://src/view/assets.gd")
const Flora := preload("res://src/sim/flora.gd")
const KINDS := {
	"round": {"range": 150.0, "solid": [0.35, 2.5], "parts": [["cyl", [0.25, 0.35, 2.5], 1.25, "#6b4423"], ["ball", [1.6, 2.8], 3.4, "#2f7d32"]]},
	"autumn": {"range": 150.0, "solid": [0.35, 2.5], "parts": [["cyl", [0.25, 0.35, 2.5], 1.25, "#6b4423"], ["ball", [1.7, 2.6], 3.3, "#c8642a"]]},
	"pine": {"range": 150.0, "solid": [0.3, 3.0], "parts": [["cyl", [0.2, 0.3, 2.0], 1.0, "#5a3a1e"], ["cone", [1.6, 2.6], 2.8, "#24572f"], ["cone", [1.1, 2.0], 4.2, "#2a6337"]]},
	"snowpine": {"range": 150.0, "solid": [0.3, 3.0], "parts": [["cyl", [0.2, 0.3, 2.0], 1.0, "#5a3a1e"], ["cone", [1.6, 2.6], 2.8, "#2a5a3a"], ["cone", [1.1, 2.0], 4.2, "#eef3f6"]]},
	"palm": {"range": 150.0, "solid": [0.25, 4.0], "parts": [["cyl", [0.15, 0.25, 4.5], 2.25, "#8a6a42"], ["cone", [2.2, 0.7], 4.6, "#3f9a35"]]},
	"dead": {"range": 150.0, "solid": [0.25, 3.0], "parts": [["cyl", [0.08, 0.28, 3.6], 1.8, "#5e5248"], ["cyl", [0.05, 0.12, 1.6], 2.6, "#5e5248"]]},
	"cactus": {"range": 140.0, "solid": [0.35, 2.4], "parts": [["cyl", [0.3, 0.35, 2.6], 1.3, "#4f8a3c"], ["ball", [0.32, 0.4], 2.6, "#5c9a46"]]},
	"acacia": {"range": 150.0, "solid": [0.3, 3.0], "parts": [["cyl", [0.15, 0.3, 3.4], 1.7, "#6b5034"], ["ball", [2.4, 0.9], 3.7, "#7a8a32"]]},
	"blossom": {"range": 150.0, "solid": [0.3, 2.4], "parts": [["cyl", [0.2, 0.3, 2.4], 1.2, "#5a3a2a"], ["ball", [1.7, 2.4], 3.2, "#f0a8c8"]]},
	"jungle": {"range": 150.0, "solid": [0.4, 4.0], "parts": [["cyl", [0.3, 0.45, 5.0], 2.5, "#5a4028"], ["ball", [2.4, 2.6], 5.6, "#1f6a28"], ["ball", [1.6, 1.8], 4.2, "#2a7a30"]]},
	"rock": {"range": 150.0, "solid": [0.9, 1.2], "parts": [["ball", [1.0, 1.3], 0.35, "#8a8a80"]]},
	"bush": {"range": 90.0, "solid": [], "parts": [["ball", [0.8, 1.0], 0.35, "#3d8a36"]]},
	"drybush": {"range": 90.0, "solid": [], "parts": [["ball", [0.6, 0.7], 0.25, "#9a8a4a"]]},
	"grass": {"range": 45.0, "solid": [], "parts": [["cone", [0.35, 0.7], 0.3, "#5fae45"]]},
	"flowers": {"range": 45.0, "solid": [], "parts": [["cone", [0.3, 0.5], 0.2, "#5fae45"], ["ball", [0.14, 0.2], 0.55, "#e8d14a"]]},
	"reeds": {"range": 60.0, "solid": [], "parts": [["cyl", [0.03, 0.06, 1.6], 0.8, "#7d8a45"], ["cyl", [0.05, 0.05, 0.3], 1.6, "#6b4a2a"]]},
}

static var _meshes := {}
static var bushes := {}  ## 64 m patch -> [x, z, size] of each thicket somebody can crouch in (tricks.gd)
static var _material: ShaderMaterial


## Adds the plants (world coordinates) to `body`, a StaticBody3D at (origin.x, 0, origin.y).
## rock_color: the biome's rock colour (the same stone as its bare hilltops).
static func add(body: StaticBody3D, plants: Array, origin: Vector2, rock_color: String) -> void:
	var by_kind := {}
	var hide := PackedVector3Array()
	for p: Dictionary in plants:
		if p.kind in ["bush", "drybush", "reeds"]:
			hide.append(Vector3(p.x, p.z, p.scale))
		if not by_kind.has(p.kind):
			by_kind[p.kind] = []
		by_kind[p.kind].append(p)
	bushes[Vector2i(floori(origin.x / 64.0), floori(origin.y / 64.0))] = hide
	for kind: String in by_kind:
		if kind == "rock":
			continue  # (stones are made by add_stones now: real rock shapes, art pass 2026-12-14)
		var spec: Dictionary = KINDS.get(kind, KINDS.bush)
		if TreeMaker.has(kind):
			_add_made(body, kind, by_kind[kind], origin, spec)
			continue
		var list: Array = by_kind[kind]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var model := Assets.mesh("flora_" + kind)  # a real plant model if a pack gives one (data/assets.json)
		mm.mesh = model if model else _mesh(kind, rock_color if kind == "rock" else "")
		mm.instance_count = list.size()
		for n in list.size():
			var p: Dictionary = list[n]
			var basis := Basis(Vector3.UP, p.yaw).scaled(Vector3.ONE * p.scale * (float(Assets.slot("flora_" + kind).get("scale", 1.0)) if model else 1.0))
			mm.set_instance_transform(n, Transform3D(basis, Vector3(p.x - origin.x, p.y - 0.2, p.z - origin.y)))  # a bit sunk: slopes leave no gap
			if not spec.solid.is_empty():
				var col := CollisionShape3D.new()
				if kind == "rock" and model:  # what you see is what stops you: a rock model is wider than a post
					var seen: AABB = Transform3D(basis, Vector3(p.x - origin.x, p.y - 0.2, p.z - origin.y)) * model.get_aabb()
					var box := BoxShape3D.new()
					box.size = Vector3(model.get_aabb().size.x * 0.8, model.get_aabb().size.y, model.get_aabb().size.z * 0.8) * basis.get_scale().x
					col.shape = box
					col.position = seen.get_center()
					col.rotation.y = p.yaw
				else:
					var shape := CylinderShape3D.new()
					shape.radius = spec.solid[0] * p.scale
					shape.height = spec.solid[1] * p.scale
					col.shape = shape
					col.position = Vector3(p.x - origin.x, p.y + shape.height / 2.0 - 0.2, p.z - origin.y)
				body.add_child(col)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Flora_" + kind
		mmi.multimesh = mm
		if model == null:
			mmi.material_override = material()  # (a model keeps its own materials)
		mmi.visibility_range_end = spec.range
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # hundreds of plants in the shadow map: the dev Mac's FPS
		body.add_child(mmi)


## One mesh per kind (made once): its parts in one surface, coloured per vertex (one draw call per kind).
static func _mesh(kind: String, recolor: String) -> ArrayMesh:
	var key := kind + recolor
	if _meshes.has(key):
		return _meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Array in KINDS.get(kind, KINDS.bush).parts:
		var prim: PrimitiveMesh
		var size: Array = part[1]
		match part[0]:
			"cyl", "cone":
				var c := CylinderMesh.new()
				c.top_radius = size[0] if part[0] == "cyl" else 0.0
				c.bottom_radius = size[1] if part[0] == "cyl" else size[0]
				c.height = size[2] if part[0] == "cyl" else size[1]
				c.radial_segments = 7
				c.rings = 1
				prim = c
			_:
				var b := SphereMesh.new()
				b.radius = size[0]
				b.height = size[1]
				b.radial_segments = 8
				b.rings = 4
				prim = b
		var arrays := prim.get_mesh_arrays()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var color := Color(recolor if recolor != "" else part[3])
		for v in index:
			st.set_color(color)
			st.set_normal(normals[v])
			st.add_vertex(verts[v] + Vector3(0, part[2], 0))
	var mesh := st.commit()
	_meshes[key] = mesh
	return mesh


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()  # flora.gdshader: matte, vertex-coloured, swaying in the wind
		_material.shader = preload("res://src/view/flora.gdshader")
	return _material


const RockMaker := preload("res://src/view/rock_maker.gd")
const STONE_RANGE := {"pebble": 45.0, "boulder": 260.0, "slab": 320.0, "shard": 420.0}

## Adds src/sim/flora.gd `stones()` to `body` (at origin.x, 0, origin.y): one MultiMesh per kind + variant, the
## biome's rock colour and stone layer as per-instance data (rock.gdshader), a convex collider under every stone you
## could bump into.
static func add_stones(body: StaticBody3D, stones: Array, origin: Vector2, rock_color: Color) -> void:
	var groups := {}
	for s: Dictionary in stones:
		var key: String = s.kind + str(s.v)
		if not groups.has(key):
			groups[key] = []
		groups[key].append(s)
	for key: String in groups:
		var list: Array = groups[key]
		var kind: String = list[0].kind
		var v: int = list[0].v
		var mesh := RockMaker.mesh(kind, v)
		var tall := mesh.get_aabb().size.y
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = mesh
		mm.instance_count = list.size()
		var xfs: Array[Transform3D] = []
		var hard: Array = []
		for n in list.size():
			var s: Dictionary = list[n]
			var up: Vector3 = s.up
			var side := up.cross(Vector3(cos(s.yaw), 0.0, sin(s.yaw))).normalized()
			var basis := Basis(up.cross(side), up, side).orthonormalized().scaled(Vector3.ONE * float(s.scale))  # (2026-12-17: side x up made a MIRRORED basis, det -1: the GPU drew the rocks inside out)
			var at := Vector3(s.x - origin.x, float(s.y), s.z - origin.y) - up * tall * float(s.scale) * float(s.sink)  # (into the slope, not straight down: on a cliff that left only a rim showing)
			mm.set_instance_transform(n, Transform3D(basis, at))
			xfs.append(Transform3D(basis, at))
			mm.set_instance_custom_data(n, Color(rock_color.r, rock_color.g, rock_color.b, float(s.layer) / 16.0))
			if kind != "pebble" and float(s.scale) >= 0.5:  # every rock you could bump into has its shape (pebbles: you step over them)
				var col := CollisionShape3D.new()
				col.shape = RockMaker.shape(kind, v)
				col.transform = Transform3D(basis, at)
				body.add_child(col)
				var g := {"stone": true, "key": Flora.key(s.x, s.z, true), "kind": kind, "v": v, "x": s.x, "y": s.y, "z": s.z, "yaw": s.yaw, "scale": s.scale, "r": s.scale, "mm": [mm], "n": n, "node": col}
				col.set_meta("grown", g)  # (what a blow has met: src/view/force.gd)
				hard.append(g)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Stones_" + key
		mmi.multimesh = mm
		mmi.material_override = RockMaker.material()
		mmi.visibility_range_end = STONE_RANGE[kind] if kind == "pebble" else LOD_NEAR
		mmi.visibility_range_end_margin = 0.0 if kind == "pebble" else 6.0
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if kind == "pebble" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		body.add_child(mmi)
		if kind != "pebble":  # the far copy: a quarter of the triangles, no shadow (art pass speed-up)
			var fm := MultiMesh.new()
			fm.transform_format = MultiMesh.TRANSFORM_3D
			fm.use_custom_data = true
			fm.mesh = RockMaker.mesh(kind, v, 1)
			fm.instance_count = list.size()
			for g: Dictionary in hard:
				g.mm.append(fm)
			for n in list.size():
				fm.set_instance_transform(n, xfs[n])
				fm.set_instance_custom_data(n, Color(rock_color.r, rock_color.g, rock_color.b, float(list[n].layer) / 16.0))
			var far := MultiMeshInstance3D.new()
			far.name = "Stones_" + key + "_far"
			far.multimesh = fm
			far.material_override = RockMaker.material()
			far.visibility_range_begin = LOD_NEAR - 6.0
			far.visibility_range_begin_margin = 6.0
			far.visibility_range_end = STONE_RANGE[kind]
			far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			body.add_child(far)


const TreeMaker := preload("res://src/view/tree_maker.gd")
const SHADOWED := ["round", "autumn", "blossom", "jungle", "dead", "acacia", "pine", "snowpine", "palm", "cactus"]
const LOD_NEAR := 70.0  ## metres: full trees (with shadows) nearer, the light copy (no shadows) beyond

## Plants made in code (tree_maker.gd): one MultiMesh per kind + shape variant (picked by where the plant stands),
## per-plant colour variation, dryness and snow as instance data; trees cast shadows.
static func _add_made(body: StaticBody3D, kind: String, list: Array, origin: Vector2, spec: Dictionary) -> void:
	var by_v := {}
	for p: Dictionary in list:
		var v := absi(hash([int(p.x * 10.0), int(p.z * 10.0)])) % TreeMaker.VARIANTS
		if not by_v.has(v):
			by_v[v] = []
		by_v[v].append(p)
	var dry := TreeMaker.dryness(kind)
	for v: int in by_v:
		var vl: Array = by_v[v]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = TreeMaker.mesh(kind, v)
		mm.instance_count = vl.size()
		var hard: Array = []
		for n in vl.size():
			var p: Dictionary = vl[n]
			var basis := Basis(Vector3.UP, p.yaw).scaled(Vector3.ONE * p.scale)
			mm.set_instance_transform(n, Transform3D(basis, Vector3(p.x - origin.x, p.y - 0.15, p.z - origin.y)))
			var vary := fposmod(p.yaw * 7.13, 1.0)
			mm.set_instance_custom_data(n, Color(vary, clampf(dry + (vary - 0.5) * 0.15, 0.0, 1.0), 1.0 if kind == "snowpine" else 0.0, 0.0))
			if not spec.solid.is_empty():
				var col := CollisionShape3D.new()
				var shape := CylinderShape3D.new()
				shape.radius = spec.solid[0] * p.scale
				shape.height = spec.solid[1] * p.scale
				col.shape = shape
				col.position = Vector3(p.x - origin.x, p.y + shape.height / 2.0 - 0.2, p.z - origin.y)
				body.add_child(col)
				var g := {"stone": false, "key": Flora.key(p.x, p.z), "kind": kind, "v": v, "x": p.x, "y": p.y, "z": p.z, "yaw": p.yaw, "scale": p.scale, "r": shape.radius, "mm": [mm], "n": n, "node": col}
				col.set_meta("grown", g)
				hard.append(g)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Flora_%s_%d" % [kind, v]
		mmi.multimesh = mm
		if SHADOWED.has(kind):  # a tree: the full one near you (it casts the shadows), the light copy from LOD_NEAR out
			mmi.visibility_range_end = LOD_NEAR
			mmi.visibility_range_end_margin = 6.0
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # (its shadow comes from the light copy below: half the leaf cards)
			body.add_child(mmi)
			var far := MultiMeshInstance3D.new()
			far.name = "Flora_%s_%d_far" % [kind, v]
			var fm := MultiMesh.new()
			fm.transform_format = MultiMesh.TRANSFORM_3D
			fm.use_custom_data = true
			fm.mesh = TreeMaker.mesh(kind, v, 1)
			fm.instance_count = vl.size()
			for g: Dictionary in hard:
				g.mm.append(fm)
			for n in vl.size():  # (the same as above: MultiMeshes can't be read back in headless runs)
				var p: Dictionary = vl[n]
				fm.set_instance_transform(n, Transform3D(Basis(Vector3.UP, p.yaw).scaled(Vector3.ONE * p.scale), Vector3(p.x - origin.x, p.y - 0.15, p.z - origin.y)))
				var vary := fposmod(p.yaw * 7.13, 1.0)
				fm.set_instance_custom_data(n, Color(vary, clampf(dry + (vary - 0.5) * 0.15, 0.0, 1.0), 1.0 if kind == "snowpine" else 0.0, 0.0))
			far.multimesh = fm
			far.visibility_range_begin = LOD_NEAR - 6.0
			far.visibility_range_begin_margin = 6.0
			far.visibility_range_end = maxf(float(spec.range), 230.0)
			far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			body.add_child(far)
			var shade := MultiMeshInstance3D.new()  # near trees' shadows, cast by the light copy (the shadow pass was the biggest cost)
			shade.name = "Flora_%s_%d_shadow" % [kind, v]
			shade.multimesh = fm
			shade.visibility_range_end = LOD_NEAR
			shade.visibility_range_end_margin = 6.0
			shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			body.add_child(shade)
		else:
			mmi.visibility_range_end = float(spec.range)
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			body.add_child(mmi)


const Impostor := preload("res://src/view/impostor.gd")
const IMPOSTOR_FROM := 200.0  ## metres: real trees nearer (the chunks), pictures beyond

## Far forests on a distance-ring tile (terrain_view): one MultiMesh of crossed picture cards per kind + variant
## (impostor.gd), from IMPOSTOR_FROM out to the ring's own reach. Same placement and variant as the real trees.
## Once the whole tile is far (WHOLE_FROM) it is one drawn piece instead of up to 16.
static func add_impostors(tile: Node3D, trees: Array, origin: Vector2) -> void:
	var groups := {}  # per 64 m: the range is measured to each group's middle
	for p: Dictionary in trees:
		groups.get_or_add(Vector2i(floori((p.x - origin.x) / 64.0), floori((p.z - origin.y) / 64.0)), []).append(p)
	var all := PackedFloat32Array()
	var patches: Array[MultiMeshInstance3D] = []
	for k: Vector2i in groups:
		var list: Array = groups[k]
		var buf := PackedFloat32Array()  # per tree: the three rows of its transform (12 numbers), then its custom data (4)
		buf.resize(list.size() * 16)
		var at := 0
		for p: Dictionary in list:
			var v := absi(hash([int(p.x * 10.0), int(p.z * 10.0)])) % TreeMaker.VARIANTS
			var big: Vector2 = Impostor.size(p.kind, v) * float(p.scale)
			var c := cos(float(p.yaw)) * big.x
			var s := sin(float(p.yaw)) * big.x
			buf[at] = c
			buf[at + 2] = s
			buf[at + 3] = p.x - origin.x
			buf[at + 5] = big.y
			buf[at + 7] = p.y - 0.15 - Impostor.SINK * float(p.scale)
			buf[at + 8] = -s
			buf[at + 10] = c
			buf[at + 11] = p.z - origin.y
			buf[at + 12] = fposmod(p.yaw * 7.13, 1.0)
			buf[at + 13] = float(Impostor.slot(p.kind, v))
			at += 16
		all.append_array(buf)
		var mmi := _cards(buf, "Impostors_%d_%d" % [k.x, k.y], IMPOSTOR_FROM)
		tile.add_child(mmi)
		patches.append(mmi)
	if patches.size() > 1:
		var whole := _cards(all, "Impostors_all", WHOLE_FROM)
		tile.add_child(whole)
		for m: MultiMeshInstance3D in patches:  # (drawn only while the whole is not)
			m.visibility_parent = m.get_path_to(whole)


## Metres from a tile's middle: every patch of it is then past IMPOSTOR_FROM too (their middles lie within 136 m of it).
const WHOLE_FROM := 420.0


static func _cards(buf: PackedFloat32Array, named: String, from: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = Impostor.mesh()
	mm.instance_count = buf.size() / 16
	mm.buffer = buf
	var mmi := MultiMeshInstance3D.new()
	mmi.name = named
	mmi.multimesh = mm
	mmi.material_override = Impostor.material()
	mmi.visibility_range_begin = from
	mmi.layers = 1 | 4  # (in the mirrors: mirrors.gd IN)
	mmi.visibility_range_begin_margin = 10.0
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi
