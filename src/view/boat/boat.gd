extends CharacterBody3D
## Small sailboat. While a driver is aboard: W/S = throttle, A/D = steer.
## shortcut: stats are exports, not data files; move to data/ when there is more than one boat type.

@export var max_speed: float = 14.0
@export var reverse_speed: float = 4.0
@export var acceleration: float = 6.0
@export var turn_rate: float = 1.2  ## radians per second at full turning

const WORLD_RADIUS := 190.0  ## keep boats on the 400x400 water plane in main.tscn
const Save := preload("res://src/sim/save.gd")

var driver: Node3D = null
var _speed: float = 0.0

@onready var seat: Node3D = $Seat
@onready var _float_height: float = global_position.y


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
	# Hitting land/characters costs speed instead of keeping full throttle.
	_speed = get_real_velocity().dot(-global_basis.z)
	global_position.y = _float_height  # collisions must never lift or sink the boat

	var flat := Vector2(global_position.x, global_position.z)
	if flat.length() > WORLD_RADIUS:
		flat = flat.limit_length(WORLD_RADIUS)
		global_position = Vector3(flat.x, _float_height, flat.y)
		_speed = 0.0


func save_state() -> Dictionary:
	return {"position": Save.vec_to(global_position), "rotation_y": rotation.y}


func load_state(data: Dictionary) -> void:
	var p := Save.vec_from(data.get("position"), global_position)
	var flat := Vector2(p.x, p.z).limit_length(WORLD_RADIUS)  # a hand-edited save can't put it off the map
	global_position = Vector3(flat.x, _float_height, flat.y)
	rotation.y = Save.number(data.get("rotation_y"), rotation.y)
	_speed = 0.0
	velocity = Vector3.ZERO
