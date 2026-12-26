extends RefCounted
## Rocks made in code (art pass, 2026-12-14; developer: "rocks on the ground, different rocks"): a sphere bent by
## noise, then cut by flat planes (the broken faces real stone has) and squashed into a kind: boulder (round, heavy),
## slab (flat, layered), shard (tall, split off a cliff), pebble (small). Each kind has a few variants; the same
## kind + variant is always the same shape. Vertex colour R = how open the spot is (cracks and hollows dark),
## G = a per-variant number (moss/lichen patches). Drawn with rock.gdshader.

const KINDS := {
	"boulder": {"variants": 5, "subdiv": 3, "cuts": [4, 8], "squash": Vector3(1.0, 0.72, 0.9), "bump": 0.22},
	"slab": {"variants": 4, "subdiv": 3, "cuts": [5, 9], "squash": Vector3(1.5, 0.42, 1.0), "bump": 0.12},
	"shard": {"variants": 4, "subdiv": 3, "cuts": [6, 10], "squash": Vector3(0.62, 1.55, 0.55), "bump": 0.14},
	"pebble": {"variants": 5, "subdiv": 2, "cuts": [2, 5], "squash": Vector3(1.0, 0.6, 0.85), "bump": 0.16},
}

static var _meshes := {}
static var _shapes := {}
static var _material: ShaderMaterial


## The mesh of `kind` variant `v` (about 2 m across before squashing; the bottom flat-ish at y = 0). lod 1 = the far
## copy: the same shape (same seed, same cuts and bumps) on a coarser sphere, a quarter of the triangles.
static func mesh(kind: String, v: int, lod := 0) -> ArrayMesh:
	var key := kind + str(v) + ("" if lod == 0 else "_lod%d" % lod)
	if _meshes.has(key):
		return _meshes[key]
	var real := _scanned(kind, v, lod)
	if real:
		_meshes[key] = real
		return real
	var spec: Dictionary = KINDS[kind]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([kind, v, "rock"])
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 0.9
	noise.fractal_octaves = 4
	var verts := PackedVector3Array()
	var faces := PackedInt32Array()
	_icosphere(maxi(int(spec.subdiv) - lod, 1), verts, faces)
	# cut planes: broken faces
	var cuts := []
	for c in rng.randi_range(spec.cuts[0], spec.cuts[1]):
		var nrm := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 1), rng.randf_range(-1, 1)).normalized()
		cuts.append([nrm, rng.randf_range(0.62, 0.86)])
	var squash: Vector3 = spec.squash * Vector3(rng.randf_range(0.85, 1.15), rng.randf_range(0.85, 1.15), rng.randf_range(0.85, 1.15))
	var open := PackedFloat32Array()
	open.resize(verts.size())
	for i in verts.size():
		var d := verts[i]
		var r := 1.0 + noise.get_noise_3dv(d * 1.3) * float(spec.bump) * 2.0
		var p := d * r
		for cut: Array in cuts:
			var over := p.dot(cut[0]) - float(cut[1])
			if over > 0.0:
				p -= cut[0] * over
		open[i] = clampf(p.length() / r, 0.0, 1.0)  # (pushed in by a cut or a dip = less open)
		p *= squash
		verts[i] = p
	# sit it on y = 0 with a flattened underside (stones rest on their broad side)
	var lo := INF
	for p in verts:
		lo = minf(lo, p.y)
	for i in verts.size():
		var p := verts[i]
		p.y -= lo
		p.y = maxf(p.y, squash.y * 0.12) - squash.y * 0.12
		verts[i] = p
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tone := rng.randf()
	for i in verts.size():
		st.set_color(Color(lerpf(0.55, 1.0, smoothstep(0.75, 1.0, open[i])), tone, 0.0))
		st.add_vertex(verts[i])
	for f in faces:
		st.add_index(f)
	st.generate_normals()
	var m := st.commit()
	_meshes[key] = m
	return m


## The shapes of real boulders (2026-12-25, tools/props: Poly Haven scans), as big as the made ones were, wearing the
## island's own stone (rock.gdshader), so a rock and the cliff beside it still belong together. turn = stood on end.
const Props := preload("res://src/view/props.gd")
const SCANS := {
	"boulder": ["rock_c", "moss_d", "rock_a", "moss_c", "moss_f"], "slab": ["rock_b", "moss_b", "rock_d", "moss_e"],
	"shard": ["moss_e", "rock_d", "moss_a", "rock_b"], "pebble": ["rock_e", "rock_a", "moss_c", "rock_d", "rock_c"],
}
const TRIANGLES := {"boulder": 1300, "slab": 1100, "shard": 1100, "pebble": 260}


## Every rock shape there is, made behind the loading screen (each takes some 10 ms, and one was made whenever a new one came in sight).
static func warm() -> void:
	for kind: String in SCANS:
		for v: int in KINDS[kind].variants:
			for lod in 2:
				mesh(kind, v, lod)


static func _scanned(kind: String, v: int, lod: int) -> ArrayMesh:
	var from: Mesh = Props.mesh(SCANS[kind][v % SCANS[kind].size()]) if SCANS.has(kind) else null
	if from == null or from.get_surface_count() == 0:
		return null
	var st := SurfaceTool.new()
	st.create_from(from, 0)
	var many: int = TRIANGLES[kind] / (4 if lod > 0 else 1) * 3
	var thin := st.generate_lod(0.6, many)
	var a := st.commit_to_arrays()
	var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nor: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = thin if thin.size() >= 60 else a[Mesh.ARRAY_INDEX]
	var turn := Basis(Vector3.BACK, PI / 2.0) if kind == "shard" and from.get_aabb().size.y < from.get_aabb().size.x * 1.1 else Basis()
	var box := AABB(turn * pos[0], Vector3.ZERO)
	for p in pos:
		box = box.expand(turn * p)
	var squash: Vector3 = KINDS[kind].squash
	var k := (squash.y * 2.0 / box.size.y) if kind == "shard" else (squash.x * 2.0 / maxf(box.size.x, box.size.z))
	var out := SurfaceTool.new()
	out.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tone := posmod(hash([kind, v]), 1000) / 1000.0
	var map := {}
	for i in idx:
		if not map.has(i):
			map[i] = map.size()
			var p := turn * pos[i] - Vector3(box.get_center().x, box.position.y + box.size.y * 0.07, box.get_center().z)
			var up := clampf((p.y / box.size.y) * 1.6 + 0.35, 0.0, 1.0)
			out.set_color(Color(lerpf(0.55, 1.0, up), tone, 0.0))
			out.set_normal(turn * nor[i])
			out.add_vertex(Vector3(p.x, maxf(p.y, 0.0), p.z) * k)
		out.add_index(map[i])
	return out.commit()


## A convex collider of the same shape (shared; scale it with the CollisionShape3D's transform).
static func shape(kind: String, v: int) -> ConvexPolygonShape3D:
	var key := kind + str(v)
	if not _shapes.has(key):
		var s := ConvexPolygonShape3D.new()
		s.points = mesh(kind, v, 1).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		_shapes[key] = s
	return _shapes[key]


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = preload("res://src/view/rock.gdshader")
		_material.set_shader_parameter("albedo_tex", load("res://assets/textures/baked/ground_albedo.webp"))
		_material.set_shader_parameter("nrao_tex", load("res://assets/textures/baked/ground_nrao.webp"))
	return _material


static func _icosphere(subdiv: int, verts: PackedVector3Array, faces: PackedInt32Array) -> void:
	var t := (1.0 + sqrt(5.0)) / 2.0
	for p in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		verts.append(p.normalized())
	var tri := [0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8, 3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1]
	for s in subdiv:
		var mid := {}
		var out := []
		for f in range(0, tri.size(), 3):
			var a: int = tri[f]
			var b: int = tri[f + 1]
			var c: int = tri[f + 2]
			var ab := _mid(a, b, verts, mid)
			var bc := _mid(b, c, verts, mid)
			var ca := _mid(c, a, verts, mid)
			out.append_array([a, ab, ca, b, bc, ab, c, ca, bc, ab, bc, ca])
		tri = out
	# (SurfaceTool wants clockwise fronts: flip the winding)
	for f in range(0, tri.size(), 3):
		faces.append_array([tri[f], tri[f + 2], tri[f + 1]])


static func _mid(a: int, b: int, verts: PackedVector3Array, mid: Dictionary) -> int:
	var key := Vector2i(mini(a, b), maxi(a, b))
	if mid.has(key):
		return mid[key]
	verts.append(((verts[a] + verts[b]) * 0.5).normalized())
	mid[key] = verts.size() - 1
	return verts.size() - 1
