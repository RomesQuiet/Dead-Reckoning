extends CharacterBody3D
## Third-person player: walk / run / jump, with a camera that orbits the player.
## PHASE 0 PLACEHOLDER: later, movement decisions will move into src/sim and this
## script will only draw the result (see CLAUDE.md, "sim vs view").

const WATER_LEVEL := -0.4  ## must match the Water node height in main.tscn
const RESPAWN_POINT := Vector3.ZERO

@export_group("Movement")
@export var walk_speed: float = 5.0
@export var sprint_speed: float = 9.0
@export var acceleration: float = 40.0  ## how fast we reach full speed (units/s^2)
@export var jump_velocity: float = 7.0
@export var gravity_scale: float = 2.0  ## >1 = snappier, less floaty jumps
@export var turn_speed: float = 12.0  ## how fast the model turns toward movement
@export var water_speed_factor: float = 0.5  ## wading is slower

@export_group("Camera")
@export var mouse_sensitivity: float = 0.003
@export var stick_sensitivity: float = 2.5
@export var min_pitch: float = -1.2  ## radians; negative = looking down on player
@export var max_pitch: float = 0.5

var _yaw: float = 0.0
var _pitch: float = -0.35
var _boat: Node3D = null  ## the boat we are driving, or null when on foot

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
	elif event.is_action_pressed("interact"):
		_toggle_boat()


func _toggle_boat() -> void:
	if _boat:
		var boat := _boat
		_boat = null
		boat.driver = null
		var exit_position := boat.global_position + boat.global_basis.x * 2.0 + Vector3.UP
		reparent(boat.get_parent())
		global_position = exit_position
		_yaw += boat.global_rotation.y  # keep the camera looking the same way
		rotation = Vector3.ZERO
		$CollisionShape3D.disabled = false
		return

	for boat: Node3D in get_tree().get_nodes_in_group("boat"):
		if global_position.distance_to(boat.global_position) < 4.5:
			_boat = boat
			boat.driver = self
			$CollisionShape3D.disabled = true  # don't shove our own boat
			velocity = Vector3.ZERO
			_yaw -= boat.global_rotation.y
			reparent(boat.seat, false)
			transform = Transform3D.IDENTITY
			_model.rotation.y = 0.0  # face the bow
			_apply_camera_rotation()
			return


func _physics_process(delta: float) -> void:
	_update_camera_from_sticks(delta)
	if _boat:
		return  # the boat moves us; boat.gd reads the movement keys

	if global_position.y < -20.0:
		_respawn()  # fell off the world edge
		return
	var in_water := global_position.y < WATER_LEVEL - 0.2  # feet under the surface

	# Gravity and jumping. In water you can always kick up, so you can climb back onto land.
	if not is_on_floor():
		velocity += get_gravity() * gravity_scale * delta
	if Input.is_action_just_pressed("jump") and (is_on_floor() or in_water):
		velocity.y = jump_velocity

	# Move relative to where the camera is looking (not relative to the player).
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := Basis(Vector3.UP, _yaw) * Vector3(input_dir.x, 0.0, input_dir.y)
	var speed := sprint_speed if Input.is_action_pressed("sprint") else walk_speed
	if in_water:
		speed *= water_speed_factor
	var target := direction * speed

	velocity.x = move_toward(velocity.x, target.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, target.z, acceleration * delta)

	# Turn the visible model toward where we are going (model faces -Z).
	if direction.length_squared() > 0.01:
		var target_angle := atan2(-direction.x, -direction.z)
		_model.rotation.y = lerp_angle(_model.rotation.y, target_angle, turn_speed * delta)

	move_and_slide()


func _respawn() -> void:
	if _boat:
		_toggle_boat()
	global_position = RESPAWN_POINT
	velocity = Vector3.ZERO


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
