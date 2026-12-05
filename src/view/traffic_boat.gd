extends Node3D
## A fishing boat of the sea's traffic (src/sim/traffic.gd): solid (your boat crashes into it), and a hull for the guns:
## a few hits sink it. (No crew to fight and no cargo worth taking.)

const WATER_Y := -0.3
var track: Dictionary = {}
var islands: Array = []
var hull := 24.0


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


func _physics_process(_delta: float) -> void:
	_place()


func _place() -> void:
	if track.is_empty():
		return
	var w: Dictionary = preload("res://src/sim/traffic.gd").where(track, get_node("/root/World").clock.minutes, islands)
	var p: Vector2 = w.pos
	global_position = Vector3(p.x, WATER_Y, p.y)
	look_at(global_position + Vector3(w.dir.x, 0.0, w.dir.y), Vector3.UP)


func hit_radius() -> float:
	return 3.5


func lead() -> Vector3:
	var T := preload("res://src/sim/traffic.gd")
	var now: float = get_node("/root/World").clock.minutes
	var a: Vector2 = T.where(track, now, islands).pos
	var b: Vector2 = T.where(track, now + 1.0, islands).pos
	return Vector3(b.x - a.x, 0.0, b.y - a.y)


func hit(damage: int, _by_player: bool) -> void:
	hull -= damage
	if hull <= 0.0:
		queue_free()
