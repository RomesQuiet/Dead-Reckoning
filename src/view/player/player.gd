extends CharacterBody3D
## Third-person player: walk / run / jump / wade, boat boarding, punch and dodge.
## PHASE 0 PLACEHOLDER: later, movement and combat rules move into src/sim and this
## script will only draw the result (see CLAUDE.md, "sim vs view").

const Health := preload("res://src/sim/health.gd")
const Data := preload("res://src/sim/data.gd")
const Save := preload("res://src/sim/save.gd")
const WATER_LEVEL := -0.4  ## must match the Water node height in main.tscn
const RESPAWN_POINT := Vector3.ZERO
const TALK_RANGE := 3.0

@export_group("Movement")
@export var walk_speed: float = 5.0
@export var sprint_speed: float = 9.0
@export var acceleration: float = 40.0  ## how fast we reach full speed (units/s^2)
@export var jump_velocity: float = 7.0
@export var gravity_scale: float = 2.0  ## >1 = snappier, less floaty jumps
@export var turn_speed: float = 12.0  ## how fast the model turns toward movement
@export var water_speed_factor: float = 0.5  ## wading is slower

@export_group("Combat")
@export var max_health: int = 100
@export var dodge_speed: float = 16.0
@export var dodge_time: float = 0.25  ## seconds of dash (and invulnerability)
@export var dodge_cooldown: float = 0.6

@export_group("Camera")
@export var mouse_sensitivity: float = 0.003
@export var stick_sensitivity: float = 2.5
@export var min_pitch: float = -1.2  ## radians; negative = looking down on player
@export var max_pitch: float = 0.5

var _yaw: float = 0.0
var _pitch: float = -0.35
var _boat: Node3D = null  ## the boat we are driving, or null when on foot
var health: Health
var _punch: Dictionary = Data.load_json("res://data/abilities/punch.json")
var _punch_cooldown_left: float = 0.0
var _dodge_left: float = 0.0
var _dodge_cooldown_left: float = 0.0
var _dodge_direction: Vector3 = Vector3.ZERO

@onready var _pivot: Node3D = $CameraPivot
@onready var _spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var _model: Node3D = $Model
@onready var _nose: Node3D = $Model/Nose


func _ready() -> void:
	health = Health.new(max_health)
	# Stop the camera arm from bumping into the player's own body.
	_spring_arm.add_excluded_object(get_rid())
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_apply_camera_rotation()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_rotate_camera(-event.relative.x * mouse_sensitivity, -event.relative.y * mouse_sensitivity)
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED  # click = grab mouse again
	elif event.is_action_pressed("ui_cancel") and event is InputEventKey:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE  # Esc = release mouse (not (B), that's dodge)
	elif event.is_action_pressed("interact"):
		var npc := talk_target()
		if npc:
			get_tree().get_first_node_in_group("dialogue_box").open(npc)
		else:
			_toggle_boat()


## The character we'd talk to if we pressed interact now, or null.
func talk_target() -> Node3D:
	if _boat:
		return null
	for npc: Node3D in get_tree().get_nodes_in_group("npc"):
		if npc.can_talk() and global_position.distance_to(npc.global_position) < TALK_RANGE:
			return npc
	return null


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
			_dodge_left = 0.0
			health.invulnerable = false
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
	_punch_cooldown_left = maxf(_punch_cooldown_left - delta, 0.0)
	_dodge_cooldown_left = maxf(_dodge_cooldown_left - delta, 0.0)

	# Move relative to where the camera is looking (not relative to the player).
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := Basis(Vector3.UP, _yaw) * Vector3(input_dir.x, 0.0, input_dir.y)

	# Gravity and jumping. In water you can always kick up, so you can climb back onto land.
	if not is_on_floor():
		velocity += get_gravity() * gravity_scale * delta
	if Input.is_action_just_pressed("jump") and (is_on_floor() or in_water):
		velocity.y = jump_velocity
	if Input.is_action_just_pressed("attack"):
		_try_punch(direction)
	if Input.is_action_just_pressed("dodge"):
		_try_dodge(direction)

	if _dodge_left > 0.0:
		_dodge_left -= delta
		velocity.x = _dodge_direction.x * dodge_speed
		velocity.z = _dodge_direction.z * dodge_speed
		if _dodge_left <= 0.0:
			health.invulnerable = false
	else:
		var speed := sprint_speed if Input.is_action_pressed("sprint") else walk_speed
		if in_water:
			speed *= water_speed_factor
		velocity.x = move_toward(velocity.x, direction.x * speed, acceleration * delta)
		velocity.z = move_toward(velocity.z, direction.z * speed, acceleration * delta)

	if direction.length_squared() > 0.01:
		_face(direction, turn_speed * delta)
	move_and_slide()


## Turn the visible model toward a direction (model faces -Z). weight 1.0 = snap.
func _face(direction: Vector3, weight: float) -> void:
	_model.rotation.y = lerp_angle(_model.rotation.y, atan2(-direction.x, -direction.z), weight)


func _try_punch(direction: Vector3) -> void:
	if _punch_cooldown_left > 0.0:
		return
	_punch_cooldown_left = _punch.cooldown
	if direction.length_squared() > 0.01:
		_face(direction, 1.0)  # punch where you're steering
	var forward := -_model.global_basis.z
	var landed := false
	for npc: Node3D in get_tree().get_nodes_in_group("npc"):  # you can punch anyone; they'll remember
		var to_npc := npc.global_position - global_position
		to_npc.y = 0.0
		if to_npc.length() <= _punch.reach and forward.dot(to_npc.normalized()) >= _punch.arc_dot and not npc.knocked_out:
			npc.take_hit(int(_punch.damage), global_position, _punch.knockback)
			landed = true
	var tween := create_tween()  # shortcut: the yellow "nose" box is the fist until real animations (M1.6)
	tween.tween_property(_nose, "position:z", -0.9, 0.06)
	tween.tween_property(_nose, "position:z", -0.4, 0.12)
	if landed:
		_hit_stop()


## A tiny freeze on impact makes hits feel heavy.
func _hit_stop() -> void:
	Engine.time_scale = 0.05
	await get_tree().create_timer(0.06, true, false, true).timeout
	Engine.time_scale = 1.0


func _try_dodge(direction: Vector3) -> void:
	if _dodge_cooldown_left > 0.0 or not is_on_floor():
		return
	_dodge_direction = direction.normalized() if direction.length_squared() > 0.01 else -_model.global_basis.z
	_dodge_left = dodge_time
	_dodge_cooldown_left = dodge_time + dodge_cooldown
	health.invulnerable = true


## Called by enemies. Ignored while dodging (health is invulnerable).
func take_hit(amount: int, from: Vector3, knockback: float) -> void:
	if not health.take_damage(amount):
		return
	if health.current == 0:
		_respawn()
		return
	var push := global_position - from
	push.y = 0.0
	velocity += push.normalized() * knockback + Vector3.UP * 3.0


func _respawn() -> void:
	if _boat:
		_toggle_boat()
	global_position = RESPAWN_POINT
	velocity = Vector3.ZERO
	_dodge_left = 0.0
	health.invulnerable = false
	health.heal_full()


func save_state() -> Dictionary:
	return {"position": Save.vec_to(global_position), "yaw": _yaw, "health": health.current, "on_boat": _boat != null}


## Load the boats first: if the save says "on the boat", we board the nearest one.
func load_state(data: Dictionary) -> void:
	if _boat:
		_toggle_boat()
	global_position = Save.vec_from(data.get("position"), RESPAWN_POINT)
	velocity = Vector3.ZERO
	_dodge_left = 0.0
	health.invulnerable = false
	health.current = clampi(int(Save.number(data.get("health"), max_health)), 1, health.maximum)
	_yaw = Save.number(data.get("yaw"), _yaw)
	_apply_camera_rotation()
	if data.get("on_boat") == true:
		_toggle_boat()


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
