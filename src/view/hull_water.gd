extends RefCounted
## Ships and the water round them (2026-12-27, developer: "the water gets through them, and they don't separate the water"): tells the
## sea's shader (water.gdshader) where the nearest hulls lie. No sea is drawn inside a hull, it never stands over her rail, and a
## hull under way parts it: a wave at the bow, a trough beside her, and arms of foam that spread behind.

const ShipModel := preload("res://src/view/ship_model.gd")
const MOST := 6
const NEAR := 170.0

static var _near: Array = []  ## her models, nearest first (looked up a few times a second)
static var _next := 0


static func tick(tree: SceneTree, mat: ShaderMaterial, eye: Vector3) -> void:
	if mat == null:
		return
	if Engine.get_process_frames() >= _next:
		_next = Engine.get_process_frames() + 12
		_near = []
		for s: Node3D in tree.get_nodes_in_group("hull"):
			if s.global_position.distance_squared_to(eye) > NEAR * NEAR:
				continue
			var first := ShipModel.model_of(s)
			if first:
				_near.append([s, first])
			for k in range(1, 6):
				var more := s.get_node_or_null("Hull%d/Model" % k)
				if more == null:
					break
				if more.has_meta("kind") and not more.get_parent().is_in_group("hull"):
					_near.append([s, more])
		_near.sort_custom(func(a: Array, b: Array) -> bool: return a[1].global_position.distance_squared_to(eye) < b[1].global_position.distance_squared_to(eye))
		_near = _near.slice(0, MOST)
	var x := PackedVector4Array()
	var y := PackedVector4Array()
	var z := PackedVector4Array()
	var what := PackedVector4Array()
	for one: Array in _near:
		var s: Variant = one[0]
		var m: Variant = one[1]
		if not is_instance_valid(s) or not is_instance_valid(m) or not m.is_inside_tree() or float(s.get("sinking") if s.get("sinking") != null else -1.0) >= 0.0:
			continue  # (water in her: she is going down)
		var at: Transform3D = m.global_transform
		var c: Dictionary = ShipModel.CLASSES[m.get_meta("kind")]
		var length: float = m.get_meta("length")
		var b := at.basis.orthonormalized()
		x.append(Vector4(b.x.x, b.x.y, b.x.z, at.origin.x))
		y.append(Vector4(b.y.x, b.y.y, b.y.z, at.origin.y))
		z.append(Vector4(b.z.x, b.z.y, b.z.z, at.origin.z))
		what.append(Vector4(length, length * float(c.beam) * 0.5, float(c.deck) + float(c.rail), float(m.get("_speed") if m.get("_speed") != null else 0.0)))
	mat.set_shader_parameter("hulls", x.size())
	if x.is_empty():
		return
	for a: PackedVector4Array in [x, y, z, what]:
		a.resize(MOST)
	mat.set_shader_parameter("hull_x", x)
	mat.set_shader_parameter("hull_y", y)
	mat.set_shader_parameter("hull_z", z)
	mat.set_shader_parameter("hull_is", what)
