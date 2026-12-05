extends Node3D
## A fishing boat of the sea's traffic (src/sim/traffic.gd): solid (your boat crashes into it), and a hull for the guns:
## a few hits sink it. (No crew to fight and no cargo worth taking.)

const WATER_Y := -0.3
var track: Dictionary = {}
var islands: Array = []
var hull := 24.0
var _alarm := 0.0
var _flee := Vector2.ZERO
var _flee_vel := Vector2.ZERO
const FLEE_SPEED := 6.0


func _ready() -> void:
	add_to_group("hull")
	add_to_group("traffic_boat")
	var body := StaticBody3D.new()
	body.name = "Solid"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.2, 2.0, 5.5)
	shape.shape = box
	shape.position.y = 0.6
	body.add_child(shape)
	add_child(body)
	_place()


func _physics_process(delta: float) -> void:
	var T := preload("res://src/sim/traffic.gd")
	_alarm = maxf(_alarm - delta, 0.0)
	var before := _flee
	var p := get_tree().get_first_node_in_group("player") as Node3D
	var threat := Vector2.INF
	if p:
		var at: Vector3 = p._boat.global_position if p.get("_boat") else p.global_position
		threat = Vector2(at.x, at.z)
	_flee = T.flee_step(_flee, Vector2(global_position.x, global_position.z), threat, _alarm > 0.0, FLEE_SPEED, delta)
	_flee_vel = (_flee - before) / maxf(delta, 0.0001)
	_place()


func _place() -> void:
	if track.is_empty():
		return
	var w: Dictionary = preload("res://src/sim/traffic.gd").where(track, get_node("/root/World").clock.minutes, islands)
	var T := preload("res://src/sim/traffic.gd")
	var p: Vector2 = T.push_out(w.pos + _flee, islands, track.c if track.kind == "fish" else Vector2.INF)
	global_position = Vector3(p.x, WATER_Y, p.y)
	var heading: Vector2 = (w.dir * 2.5 + _flee_vel).normalized() if _flee_vel.length() > 0.5 else w.dir
	look_at(global_position + Vector3(heading.x, 0.0, heading.y), Vector3.UP)


func hit_radius() -> float:
	return 3.5


func lead() -> Vector3:
	var T := preload("res://src/sim/traffic.gd")
	var now: float = get_node("/root/World").clock.minutes
	var a: Vector2 = T.where(track, now, islands).pos
	var b: Vector2 = T.where(track, now + 1.0, islands).pos
	return Vector3(b.x - a.x + _flee_vel.x, 0.0, b.y - a.y + _flee_vel.y)


func hit(damage: int, by_player: bool) -> void:
	hull -= damage
	if by_player:
		_alarm = 25.0
	if hull <= 0.0:
		queue_free()
