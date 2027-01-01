extends Node
## You lie down, the night goes by behind your eyelids, you get up (ADR-023: the clock jumped while you stood beside the bed, and everybody
## in the street with it). errands.gd `_sleep`.

const NIGHT := 1.1  ## seconds of darkness

var p: Node3D
var bed: Node3D
var until := 0.0


static func go(who: Node3D, where: Node3D, morning: float) -> void:
	if who.has_node("Sleep"):
		return
	var s: Node = load("res://src/view/sleep.gd").new()
	s.name = "Sleep"
	s.p = who
	s.bed = where
	s.until = morning
	who.add_child(s)


func _ready() -> void:
	var stood := p.global_position
	var at := bed.global_transform * Vector3(0, 0.52, 0)
	p.set_physics_process(false)
	p.velocity = Vector3.ZERO
	var layer := CanvasLayer.new()
	layer.layer = 70
	add_child(layer)
	var dark := ColorRect.new()
	dark.color = Color(0.01, 0.01, 0.02, 0.0)
	dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(dark)
	var yaw: float = bed.global_rotation.y
	var t := create_tween()
	t.tween_method(func(k: float) -> void:  # over to the bed, and down
		p.global_position = stood.lerp(at, k) + Vector3.UP * 0.35 * sin(PI * k)
		p._model.global_rotation.y = lerp_angle(p._model.global_rotation.y, yaw, 0.2), 0.0, 1.0, 0.9)
	t.tween_callback(func() -> void:
		if p._rig:
			p._rig.move(Vector3.ZERO, yaw)
			p._rig.stance("")
			p._rig.loop("sleeping"))
	t.tween_interval(1.0)
	t.tween_property(dark, "color:a", 1.0, 0.9)
	t.tween_callback(func() -> void: get_node("/root/Errands")._slept(until))
	t.tween_interval(NIGHT)
	t.tween_property(dark, "color:a", 0.0, 1.2)
	t.tween_callback(func() -> void:
		if p._rig:
			p._rig.loop("Unarmed_Idle")
			p._rig.once("Lie_StandUp", 1.5))
	t.tween_method(func(k: float) -> void:
		p.global_position = at.lerp(stood, k), 0.0, 1.0, 1.3)
	t.tween_callback(func() -> void:
		p.set_physics_process(true)
		queue_free())
