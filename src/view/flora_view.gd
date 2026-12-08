extends RefCounted
## Draws src/sim/flora.gd plants on a ground chunk (M2.6): one MultiMesh per kind per chunk (a few draw calls
## for hundreds of plants), plus a trunk collider for the solid ones on the chunk's own StaticBody.
## Parts: [mesh, size, offset y, colour]. mesh: "cyl" size [top r, bottom r, height] · "ball" [radius, height]
## · "cone" [radius, height]. solid: [collider radius, height] or [] (you walk through it).

const Assets := preload("res://src/view/assets.gd")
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
static var _material: StandardMaterial3D


## Adds the plants (world coordinates) to `body`, a StaticBody3D at (origin.x, 0, origin.y).
## rock_color: the biome's rock colour (the same stone as its bare hilltops).
static func add(body: StaticBody3D, plants: Array, origin: Vector2, rock_color: String) -> void:
	var by_kind := {}
	for p: Dictionary in plants:
		if not by_kind.has(p.kind):
			by_kind[p.kind] = []
		by_kind[p.kind].append(p)
	for kind: String in by_kind:
		var spec: Dictionary = KINDS.get(kind, KINDS.bush)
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


static func material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		_material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED  # matte (see CLAUDE.md lighting gotchas)
	return _material
