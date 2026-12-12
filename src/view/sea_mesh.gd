extends RefCounted
## The near sea's mesh (developer, 2026-12-12: real water): rings round the middle. Near the camera the vertices are an
## even `spacing` apart (10-25 cm: fine enough for ripples and a swimmer's wake, never the millimetre slivers that choke a
## graphics card); further out each ring has as many points as `segments` and they spread with the distance (a couple
## of metres at the edge, 190 m). Rings with different counts are zipped together. The water shader lifts every vertex
## into the swell, the chop and the simulated ripples. Settings "water" picks the numbers; the node follows the camera.

const RADIUS := 190.0
const SPEC := {"off": [0.6, 160], "low": [0.4, 224], "medium": [0.28, 320], "high": [0.2, 400], "ultra": [0.14, 512]}


static func spec_for(quality: String) -> Array:
	return SPEC.get(quality, SPEC.high)


static func make(spacing: float, segments: int, outer := RADIUS) -> ArrayMesh:
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	verts.append(Vector3.ZERO)
	var starts: Array[int] = [0]
	var counts: Array[int] = [1]
	var r := spacing
	var k := 0
	while true:
		var gap := maxf(spacing, r * TAU / segments)
		var n := clampi(int(round(TAU * r / gap)), 6, segments)
		starts.append(verts.size())
		counts.append(n)
		var twist := 0.5 * TAU / n if k % 2 == 1 else 0.0
		for s in n:
			var a := TAU * float(s) / n + twist
			verts.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
		if r >= outer:
			break
		r = minf(r + gap, outer)
		k += 1
	# zip each ring to the next: walk round both, always stepping the one whose next point comes first
	for ring in range(1, starts.size()):
		var a0 := starts[ring - 1]
		var na := counts[ring - 1]
		var b0 := starts[ring]
		var nb := counts[ring]
		if na == 1:
			for s in nb:
				idx.append_array([0, b0 + (s + 1) % nb, b0 + s])
			continue
		var ia := 0
		var ib := 0
		var twist_a := 0.5 / na if (ring - 2) % 2 == 1 else 0.0
		var twist_b := 0.5 / nb if (ring - 1) % 2 == 1 else 0.0
		while ia < na or ib < nb:
			var next_a := (float(ia + 1) / na + twist_a) if ia < na else INF
			var next_b := (float(ib + 1) / nb + twist_b) if ib < nb else INF
			var pa := a0 + ia % na
			var pb := b0 + ib % nb
			if next_a <= next_b:
				idx.append_array([pa, a0 + (ia + 1) % na, pb])
				ia += 1
			else:
				idx.append_array([pa, b0 + (ib + 1) % nb, pb])
				ib += 1
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(Vector3(-outer - 8.0, -14.0, -outer - 8.0), Vector3(2.0 * outer + 16.0, 28.0, 2.0 * outer + 16.0))  # (the waves lift it)
	return mesh
