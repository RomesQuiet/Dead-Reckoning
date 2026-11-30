extends Node3D
## A merchant ship carrying cargo between islands (Phase 1.7 C4: the markets' shipments, src/sim/market.gd). Looks
## only: the goods already changed hands in the market rules; this is what you see of it on the sea. It sails from
## the seller's shore to the buyer's, steering round land, and is gone when it arrives.

const WATER_Y := -0.3
const SPEED := 9.0
var target := Vector3.ZERO
var cargo := ""
var _heading := Vector3.FORWARD


func _ready() -> void:
	for part: Array in [[Vector3(2.6, 1.2, 7.5), Vector3(0, 0.3, 0), "#7a5230"], [Vector3(0.2, 6.5, 0.2), Vector3(0, 3.8, 0), "#5c3a1e"],
			[Vector3(0.1, 4.0, 3.6), Vector3(0, 4.2, 0.3), "#e8dcc0"], [Vector3(1.8, 0.8, 2.2), Vector3(0, 1.2, -1.8), "#a0703c"]]:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[0]
		mi.mesh = box
		mi.position = part[1]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(part[2])
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		mi.material_override = mat
		mi.visibility_range_end = 1500.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	var label := Label3D.new()
	label.text = cargo
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0006
	label.font_size = 32
	label.position = Vector3(0, 8, 0)
	label.visibility_range_end = 120.0
	add_child(label)


func _physics_process(delta: float) -> void:
	var to := target - global_position
	to.y = 0.0
	if to.length() < 30.0:
		queue_free()  # arrived: unloading at the docks
		return
	_heading = _clear_way(to.normalized())
	global_position += _heading * SPEED * delta
	global_position.y = WATER_Y
	look_at(global_position + _heading, Vector3.UP)


func _clear_way(want: Vector3) -> Vector3:
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen == null:
		return want
	for turn in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6]:
		var dir := want.rotated(Vector3.UP, turn)
		var ahead := global_position + dir * 30.0
		if gen.terrain.terrain.height(ahead.x, ahead.z) < -1.0:
			return dir
	return -want
