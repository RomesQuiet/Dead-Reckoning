extends CharacterBody3D
## Third-person player: walk / run / jump, with a camera that orbits the player.
## PHASE 0 PLACEHOLDER: later, movement decisions will move into src/sim and this
## script will only draw the result (see CLAUDE.md, "sim vs view").

@export_group("Movement")
@export var walk_speed: float = 5.0
@export var sprint_speed: float = 9.0
@export var acceleration: float = 40.0  ## how fast we reach full speed (units/s^2)
@export var jump_velocity: float = 7.0
@export var gravity_scale: float = 2.0  ## >1 = snappier, less floaty jumps
@export var turn_speed: float = 12.0  ## how fast the model turns toward movement

@export_group("Camera")
@export var mouse_sensitivity: float = 0.003
@export var stick_sensitivity: float = 2.5
@export var min_pitch: float = -1.2  ## radians; negative = looking down on player
@export var max_pitch: float = 0.5

var _yaw: float = 0.0
var _pitch: float = -0.35

@onready var _pivot: Node3D = $CameraPivot
@onready var _spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var _model: Node3D = $Model


func _ready() -> void:
	# Stop the camera arm from bumping into the player's own body.
	_spring_arm.add_excluded_object(get_rid())
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_apply_camera_rotation()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_rotate_camera(-event.relative.x * mouse_sensitivity, -event.relative.y * mouse_sensitivity)
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED  # click = grab mouse again
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE  # Esc = release mouse


func _physics_process(delta: float) -> void:
	_update_camera_from_sticks(delta)

	# Gravity and jumping
	if not is_on_floor():
		velocity += get_gravity() * gravity_scale * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity

	# Move relative to where the camera is looking (not relative to the player).
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := Basis(Vector3.UP, _yaw) * Vector3(input_dir.x, 0.0, input_dir.y)
	var speed := sprint_speed if Input.is_action_pressed("sprint") else walk_speed
	var target := direction * speed

	velocity.x = move_toward(velocity.x, target.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, target.z, acceleration * delta)

	# Turn the visible model toward where we are going (model faces -Z).
	if direction.length_squared() > 0.01:
		var target_angle := atan2(-direction.x, -direction.z)
		_model.rotation.y = lerp_angle(_model.rotation.y, target_angle, turn_speed * delta)

	move_and_slide()


func _update_camera_from_sticks(delta: float) -> void:
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if look != Vector2.ZERO:
		_rotate_camera(-look.x * stick_sensitivity * delta, -look.y * stick_sensitivity * delta)


func _rotate_camera(yaw_delta: float, pitch_delta: float) -> void:
	_yaw += yaw_delta
	_pitch = clampf(_pitch + pitch_delta, min_pitch, max_pitch)
	_apply_camera_rotation()


func _apply_camera_rotation() -> void:
	_pivot.rotation = Vector3(_pitch, _yaw, 0.0)
