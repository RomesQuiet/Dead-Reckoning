extends MeshInstance3D
## Foam trails behind every ship under way (group "hull"): a ribbon through where each one's stern has been,
## widening and fading. One mesh for all of them. Node "Wakes" under the world (world_gen.gd).

const Waves := preload("res://src/sim/waves.gd")
const LIFE := 7.0  ## seconds a patch of foam lasts
const STEP := 1.6  ## metres between points
const RANGE := 450.0

var _trails: Dictionary = {}  ## ship -> Array of [position, side, born]
var _mesh := ImmediateMesh.new()


func _ready() -> void:
	mesh = _mesh
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.roughness = 1.0  # (lit like everything else: it glowed at night)
	mat.metallic_specular = 0.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.render_priority = 1  # over the sea
	material_override = mat


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var from := camera.global_position
	for s: Node3D in get_tree().get_nodes_in_group("hull"):
		if s.global_position.distance_to(from) > RANGE:
			continue
		var back: Vector3 = s.global_basis.z  # forward is -Z
		var stern: Vector3 = s.global_position + back * float(s.hit_radius()) * 0.8
		var trail: Array = _trails.get(s, [])
		if trail.is_empty() or Vector2(stern.x - trail[-1][0].x, stern.z - trail[-1][0].z).length() > STEP:
			if not trail.is_empty() and Vector2(stern.x - trail[-1][0].x, stern.z - trail[-1][0].z).length() > 40.0:
				trail.clear()  # it jumped (loaded, towed): no stripe across the sea
			trail.append([stern, s.global_basis.x * float(s.hit_radius()) * 0.22, now])
			_trails[s] = trail
	_mesh.clear_surfaces()
	for s: Variant in _trails.keys():
		var trail: Array = _trails[s]
		while not trail.is_empty() and now - trail[0][2] > LIFE:
			trail.pop_front()
		if trail.is_empty() or not is_instance_valid(s):
			if trail.is_empty():
				_trails.erase(s)
			continue
		if trail.size() < 2 or s.global_position.distance_squared_to(from) < 19600.0:
			continue  # near you the water itself shows her track (water.gdshader hull_wake): flat ribbons lay over the waves as grey sheets
		for side: float in [-1.0, 1.0]:  # two halves: foam down the middle, nothing at the edges
			_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
			for p: Array in trail:
				var age: float = (now - p[2]) / LIFE
				var lace := 0.6 + 0.4 * sin(p[2] * 23.0)  # patchy, and the same patch stays the same
				for edge: float in [0.0, 1.0]:
					var v: Vector3 = p[0] + p[1] * side * edge * (0.7 + age * 1.6)
					v.y = Waves.SEA_LEVEL + Waves.surface_at(v.x, v.z) + 0.06
					_mesh.surface_set_normal(Vector3.UP)
					_mesh.surface_set_color(Color(0.92, 0.97, 1.0, (1.0 - edge) * 0.4 * lace * (1.0 - age) * minf(age * 6.0, 1.0)))
					_mesh.surface_add_vertex(v)
			_mesh.surface_end()

## Points kept behind a ship (for tests).
func length_of(ship: Node) -> int:
	return _trails.get(ship, []).size()
