extends Node3D
## Your map flags standing in the world: a thin column of light on each (gold = the waypoint), seen from far off. And the area in which to
## look for somebody, for the quest you follow: a faint gold ring round it.

const HEIGHT := 600.0

var _beams: Array[MeshInstance3D] = []


var _ring: MeshInstance3D


func _ready() -> void:
	_ring = _beam()
	(_ring.mesh as CylinderMesh).height = 1.0
	(_ring.mesh as CylinderMesh).top_radius = 1.0
	(_ring.mesh as CylinderMesh).bottom_radius = 1.0
	(_ring.mesh as CylinderMesh).radial_segments = 64
	(_ring.mesh as CylinderMesh).cap_top = false
	(_ring.mesh as CylinderMesh).cap_bottom = false
	(_ring.material_override as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	(_ring.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.75, 0.25, 0.13)
	_ring.visible = false


func _area(me: Node3D) -> void:
	_ring.visible = false
	for m: Dictionary in get_node("/root/Quests").markers():
		var wide := float(m.get("radius", 0.0))
		if wide > 0.0 and Vector2(me.global_position.x - m.pos.x, me.global_position.z - m.pos.z).length() < wide + 250.0:
			_ring.visible = true
			_ring.global_position = m.pos + Vector3.UP * 1.0
			_ring.scale = Vector3(wide, 9.0, wide)
			return


func _process(_delta: float) -> void:
	var me := get_parent()
	_area(me)
	while _beams.size() < me.marks.size():
		_beams.append(_beam())
	for i in _beams.size():
		var b := _beams[i]
		b.visible = i < me.marks.size()
		if not b.visible:
			continue
		var at := Vector3(me.marks[i][0], HEIGHT / 2.0 - 5.0, me.marks[i][1])
		var far := Vector2(at.x - me.global_position.x, at.z - me.global_position.z).length()
		b.global_position = at
		var wide := clampf(far * 0.004, 0.4, 12.0)  # thin beside you, still a line from kilometres away
		b.scale = Vector3(wide, 1.0, wide)
		(b.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.7, 0.15, 0.75) if i == me.waypoint else Color(0.95, 0.92, 0.84, 0.45)


func _beam() -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.5
	mesh.bottom_radius = 0.5
	mesh.height = HEIGHT
	mesh.radial_segments = 8
	mesh.rings = 0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.disable_fog = true
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.top_level = true
	add_child(m)
	return m
