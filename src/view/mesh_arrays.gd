extends RefCounted
## A mesh's triangles without asking the graphics card (2026-12-26): Mesh.surface_get_arrays() and get_faces() read them back
## from it, and the game stands still until the card has finished what it is at (every new size of box in a town did that).
## Boxes, cylinders and the like are worked out again instead; meshes made in code are kept here by whoever made them.

static var _kept := {}  ## mesh -> [surface arrays, ...]


static func keep(mesh: Mesh, surfaces: Array) -> void:
	_kept[mesh] = surfaces


## The arrays of one surface.
static func of(mesh: Mesh, surface := 0) -> Array:
	if _kept.has(mesh):
		return _kept[mesh][surface]
	if mesh is PrimitiveMesh:
		return (mesh as PrimitiveMesh).get_mesh_arrays()
	return mesh.surface_get_arrays(surface)


## Every triangle, corner by corner (like Mesh.get_faces).
static func faces(mesh: Mesh) -> PackedVector3Array:
	if not _kept.has(mesh) and not mesh is PrimitiveMesh:
		return mesh.get_faces()
	var out := PackedVector3Array()
	for s in mesh.get_surface_count():
		var a := of(mesh, s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		if a[Mesh.ARRAY_INDEX] == null or (a[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
			out.append_array(v)
			continue
		var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var n := out.size()
		out.resize(n + index.size())
		for i in index.size():
			out[n + i] = v[index[i]]
	return out
