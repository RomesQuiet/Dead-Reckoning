extends CharacterBody3D
## Melee enemy: chases the player, telegraphs (turns yellow), then punches. Stats: data/npcs/*.json.
## shortcut: hard-coded chase/attack states; replace with the Utility AI in src/sim at M1.3.

const Health := preload("res://src/sim/health.gd")
const Data := preload("res://src/sim/data.gd")
const BODY_COLOR := Color(0.45, 0.25, 0.6)
const WINDUP_COLOR := Color(1.0, 0.85, 0.1)

@export_file("*.json") var stats_path: String = "res://data/npcs/brawler.json"

var health: Health
var _stats: Dictionary
var _home: Vector3
var _windup_left: float = 0.0  ## > 0 while telegraphing an attack
var _cooldown_left: float = 0.0
var _stagger_left: float = 0.0
var _material: StandardMaterial3D

@onready var _body: MeshInstance3D = $Body
@onready var _fist: Node3D = $Fist
@onready var _label: Label3D = $HealthLabel


func _ready() -> void:
	_stats = Data.load_json(stats_path)
	health = Health.new(int(_stats.max_health))
	_home = global_position
	_material = _body.get_surface_override_material(0).duplicate()  # own copy: flashes don't recolor every brawler
	_body.set_surface_override_material(0, _material)
	_update_label()


func _physics_process(delta: float) -> void:
	if global_position.y < -20.0:
		global_position = _home
	if not is_on_floor():
		velocity += get_gravity() * 2.0 * delta
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)
	_stagger_left = maxf(_stagger_left - delta, 0.0)

	var player := get_tree().get_first_node_in_group("player") as Node3D
	var to_player := Vector3.ZERO
	if player:
		to_player = player.global_position - global_position
		to_player.y = 0.0
	var distance := to_player.length()
	var move := Vector3.ZERO

	if _windup_left > 0.0:
		# Committed to the attack: getting hit doesn't cancel it, so dodging is the answer.
		_windup_left -= delta
		if _windup_left <= 0.0:
			_finish_attack(player, distance)
	elif player and _stagger_left == 0.0 and distance < _stats.aggro_range:
		rotation.y = atan2(-to_player.x, -to_player.z)
		if distance > _stats.attack_range:
			move = to_player / distance * float(_stats.move_speed)
		elif _cooldown_left == 0.0:
			_windup_left = _stats.attack_windup
			_material.albedo_color = WINDUP_COLOR

	velocity.x = move_toward(velocity.x, move.x, 20.0 * delta)
	velocity.z = move_toward(velocity.z, move.z, 20.0 * delta)
	move_and_slide()


func _finish_attack(player: Node3D, distance: float) -> void:
	_material.albedo_color = BODY_COLOR
	_cooldown_left = _stats.attack_cooldown
	var tween := create_tween()
	tween.tween_property(_fist, "position:z", -1.0, 0.06)
	tween.tween_property(_fist, "position:z", -0.45, 0.15)
	if player and distance <= _stats.attack_range:
		player.take_hit(int(_stats.attack_damage), global_position, _stats.attack_knockback)


## Called by the player's punch.
func take_hit(amount: int, from: Vector3, knockback: float) -> void:
	if not health.take_damage(amount):
		return
	_update_label()
	if health.current == 0:
		_die()
		return
	var push := global_position - from
	push.y = 0.0
	velocity = push.normalized() * knockback + Vector3.UP * 2.0
	_stagger_left = 0.3
	if _windup_left == 0.0:  # don't hide the yellow attack warning
		_material.albedo_color = Color.WHITE
		create_tween().tween_property(_material, "albedo_color", BODY_COLOR, 0.15)


func _die() -> void:
	visible = false
	remove_from_group("enemy")
	set_physics_process(false)
	$CollisionShape3D.set_deferred("disabled", true)
	await get_tree().create_timer(float(_stats.respawn_time)).timeout
	global_position = _home
	velocity = Vector3.ZERO
	_windup_left = 0.0
	_material.albedo_color = BODY_COLOR
	health.heal_full()
	_update_label()
	$CollisionShape3D.set_deferred("disabled", false)
	add_to_group("enemy")
	set_physics_process(true)
	visible = true


func _update_label() -> void:
	_label.text = "%s  %d/%d" % [_stats.name, health.current, health.maximum]
