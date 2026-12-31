extends Node3D
## Grappling lines between two hulls lying alongside (transit.gd lash): three ropes, rail to rail, drawn as she moves.

var a: Node3D
var b: Node3D
var _lines: Array = []


func _ready() -> void:
	top_level = true
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.28, 0.17)
	mat.roughness = 1.0
	for i in 6:  # three lines, two lengths each: they hang
		var rope := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.022
		mesh.bottom_radius = 0.022
		mesh.height = 1.0
		mesh.radial_segments = 5
		mesh.rings = 0
		rope.mesh = mesh
		rope.material_override = mat
		add_child(rope)
		_lines.append(rope)


func _process(_delta: float) -> void:
	if not is_instance_valid(a) or not is_instance_valid(b):
		queue_free()
		return
	if a.global_position.distance_to(b.global_position) > float(a.hit_radius() + b.hit_radius()) + 22.0:  # (parted: somebody has cut them)
		queue_free()
		return
	var side := 1.0 if a.global_basis.x.dot(b.global_position - a.global_position) > 0.0 else -1.0
	var back := 1.0 if b.global_basis.x.dot(a.global_position - b.global_position) > 0.0 else -1.0
	for i in 3:
		var u := 0.3 + 0.2 * i
		var from := preload("res://src/view/ship_model.gd").on_deck(a, side * 0.97, u) + Vector3.UP * 0.6
		var to := preload("res://src/view/ship_model.gd").on_deck(b, back * 0.97, u) + Vector3.UP * 0.4
		var low := (from + to) * 0.5 + Vector3.DOWN * from.distance_to(to) * 0.09
		_stretch(_lines[i * 2], from, low)
		_stretch(_lines[i * 2 + 1], low, to)


func _stretch(rope: Node3D, from: Vector3, to: Vector3) -> void:
	var way := to - from
	var long := way.length()
	if long < 0.1:
		return
	var y := way / long
	var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	rope.global_transform = Transform3D(Basis(x, y * long, x.cross(y)), (from + to) * 0.5)
