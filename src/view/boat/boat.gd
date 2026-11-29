extends CharacterBody3D
## Small sailboat. While a driver is aboard: W/S = throttle, A/D = steer.
## shortcut: stats are exports, not data files; move to data/ when there is more than one boat type.

@export var max_speed: float = 14.0
@export var reverse_speed: float = 4.0
@export var acceleration: float = 6.0
@export var turn_rate: float = 1.2  ## radians per second at full turning

var driver: Node3D = null
var _speed: float = 0.0

@onready var seat: Node3D = $Seat


func _physics_process(delta: float) -> void:
	var throttle := 0.0
	var steer := 0.0
	if driver:
		throttle = Input.get_axis("move_back", "move_forward")
		steer = Input.get_axis("move_right", "move_left")

	var target := throttle * (max_speed if throttle > 0.0 else reverse_speed)
	_speed = move_toward(_speed, target, acceleration * delta)
	# Boats turn better when moving; keep a little turning so you can't get stuck.
	rotate_y(steer * turn_rate * delta * clampf(absf(_speed) / 4.0, 0.3, 1.0))

	velocity = -global_basis.z * _speed  # stays flat on the water: no gravity
	move_and_slide()
