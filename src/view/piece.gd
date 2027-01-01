extends "res://src/view/floater.gd"
## A piece of something that broke (breakage.gd): a plank, a stone, a shard, a rag of canvas. Falls, tumbles, floats if it is
## wood; once it lies still it costs nothing. What is worth something can be picked up (E) and is timber, iron or cloth in your
## bag; what nobody takes, the island's people gather when you are gone (it is in their stores then), or the sea keeps it.

const HOLD := 420.0  ## seconds it lies about before somebody gathers it (never while you are near)

var good := ""  ## "" = worth nothing
var units := 0
var _still := 0.0


func _ready() -> void:
	super()
	add_to_group("piece")
	collision_mask = 1 | 2 | 4 | 16 | 128
	can_sleep = true


func _physics_process(delta: float) -> void:
	if freeze:
		return
	_still = _still + delta if linear_velocity.length_squared() < 0.03 and angular_velocity.length_squared() < 0.12 and _under <= 0.0 else 0.0
	if _still > 0.8 or Time.get_ticks_msec() / 1000.0 - _born > 25.0 and _under <= 0.0:
		freeze = true
		set_physics_process(false)


func wake() -> void:
	freeze = false
	_still = 0.0
	set_physics_process(true)


func age() -> float:
	return Time.get_ticks_msec() / 1000.0 - _born
