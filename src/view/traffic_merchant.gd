extends "res://src/view/merchant_ship.gd"
## A trading ship of the sea's traffic (src/sim/traffic.gd). It IS a merchant ship in every way that matters: you can
## shoot it, board it, rob it (the law of its home island hears), sink it; the only difference is that its route is the lane
## (not a market shipment) and its small cargo is made up. Solid: your boat crashes into it.

var track: Dictionary = {}
var islands: Array = []
var _lost := 0.0  ## game minutes it spent held still (grappled or struck): its lane resumes where it stopped


func _ready() -> void:
	add_to_group("traffic_ship")
	super._ready()
	var body := StaticBody3D.new()  # layer 1 = the world: boats and walkers can't pass through it
	body.name = "Solid"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(5.0, 4.0, 18.0)
	shape.shape = box
	shape.position.y = 1.0
	body.add_child(shape)
	add_child(body)


func _now() -> float:
	var clock_min: float = get_node("/root/World").clock.minutes
	return (clock_min if _held_at < 0.0 else _held_at) - _lost


func _place() -> void:
	if track.is_empty():
		return
	var w: Dictionary = preload("res://src/sim/traffic.gd").where(track, _now(), islands)
	var p: Vector2 = w.pos
	global_position = Vector3(p.x, WATER_Y, p.y)
	look_at(global_position + Vector3(w.dir.x, 0.0, w.dir.y), Vector3.UP)
	_label.text = "%d %s%s" % [int(ship.amount), ship.good, ("  " + tr("STRUCK") if surrendered() else ("  %d%%" % int(hull / HULL * 100.0) if hull < HULL else ""))]


func lead() -> Vector3:
	if _held_at >= 0.0 or track.is_empty():
		return Vector3.ZERO
	var T := preload("res://src/sim/traffic.gd")
	var a: Vector2 = T.where(track, _now(), islands).pos
	var b: Vector2 = T.where(track, _now() + 1.0, islands).pos
	return Vector3(b.x - a.x, 0.0, b.y - a.y)


func hold_still(on: bool) -> void:
	var now: float = get_node("/root/World").clock.minutes
	if on and _held_at < 0.0:
		_held_at = now
	elif not on and _held_at >= 0.0:
		_lost += now - _held_at
		_held_at = -1.0
