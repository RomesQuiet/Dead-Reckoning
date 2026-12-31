extends "res://src/view/transit_lines.gd"
## Her mooring lines (ADR-023: ships are hauled to the dock, not put there): one from her bow and one from her stern to posts of the
## dock, slack while she lies, taut while she is hauled. Child of the boat until she casts off (boat.gd _rope_to / _cast_off).

const ShipModel := preload("res://src/view/ship_model.gd")
var boat: Node3D
var dock: Node3D


func _process(_delta: float) -> void:
	if not is_instance_valid(boat) or not is_instance_valid(dock):
		queue_free()
		return
	var cam := get_viewport().get_camera_3d()
	visible = cam != null and cam.global_position.distance_to(boat.global_position) < 120.0
	if not visible:
		return
	var from_: Vector3 = dock.get_meta("from")
	var to_: Vector3 = dock.get_meta("to")
	var line := Geometry3D.get_closest_point_to_segment(Vector3(boat.global_position.x, 0.0, boat.global_position.z), from_, to_)
	var side := 1.0 if boat.to_local(line).x > 0.0 else -1.0
	for i in 2:
		var end := 0.14 if i == 0 else 0.88
		var rail := ShipModel.on_deck(boat, side * 0.95, end) + Vector3.UP * 0.35
		var post := Geometry3D.get_closest_point_to_segment(Vector3(rail.x, 0.0, rail.z), from_, to_) + (to_ - from_).normalized() * (0.6 if i == 0 else -0.6)
		var out := Vector3(rail.x - post.x, 0.0, rail.z - post.z).normalized() * (float(dock.get_meta("width")) * 0.5 - 0.2)
		post = Vector3(post.x + out.x, 0.12, post.z + out.z)
		var slack := 0.10 if boat.berthing.is_empty() else 0.02
		var low := (rail + post) * 0.5 + Vector3.DOWN * rail.distance_to(post) * slack
		_stretch(_lines[i * 2], rail, low)
		_stretch(_lines[i * 2 + 1], low, post)
	for i in [4, 5]:
		(_lines[i] as Node3D).visible = false
