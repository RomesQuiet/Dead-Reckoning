extends "res://src/view/merchant_ship.gd"
## A trading ship of the sea's traffic (src/sim/traffic.gd). It IS a merchant ship in every way that matters: you can
## shoot it, board it, rob it (the law of its home island hears), sink it; the only difference is that its route is the lane
## (not a market shipment) and its small cargo is made up. Solid: your boat crashes into it.

var track: Dictionary = {}
var islands: Array = []
var _alarm := 0.0  ## seconds it keeps running after you shot at it
var _flee := Vector2.ZERO  ## how far it has run off its lane
var _flee_vel := Vector2.ZERO
var _lost := 0.0  ## game minutes it spent held still (grappled or struck): its lane resumes where it stopped


func _ready() -> void:
	add_to_group("traffic_ship")
	max_hull = 36.0 + 40.0 * float(track.get("size", 0.5))  # a small trader is two or three hits, a big one five or six
	hull = max_hull
	super._ready()
	var body := StaticBody3D.new()  # layer 1 = the world: boats and walkers can't pass through it
	body.name = "Solid"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(7.0, 4.0, 24.0)  # a 28 m merchant: 7 m beam
	shape.shape = box
	shape.position.y = 1.0
	body.add_child(shape)
	add_child(body)


func _now() -> float:
	var clock_min: float = get_node("/root/World").clock.minutes
	return (clock_min if _held_at < 0.0 else _held_at) - _lost


func _physics_process(delta: float) -> void:
	var T := preload("res://src/sim/traffic.gd")
	var held := _held_at >= 0.0
	_alarm = maxf(_alarm - delta, 0.0)
	var before := _flee
	var here := Vector2(global_position.x, global_position.z)
	_flee = T.flee_step(_flee, here, _threat(), _alarm > 0.0 and not held, _flee_speed(), delta)
	_flee_vel = (_flee - before) / maxf(delta, 0.0001)
	_place()


## Small ones are quicker than big ones.
func _flee_speed() -> float:
	return lerpf(9.0, 5.0, float(track.get("size", 0.5)))


## Who they run from: your boat (or you).
func _threat() -> Vector2:
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null:
		return Vector2.INF
	var at: Vector3 = p._boat.global_position if p.get("_boat") else p.global_position
	return Vector2(at.x, at.z)


## Shot at by you: it runs (merchants have no guns: only warships fight back).
func hit(damage: int, by_player: bool) -> void:
	super.hit(damage, by_player)
	if by_player and not is_queued_for_deletion():
		_alarm = 25.0


func crew_size() -> int:
	return 1 + int(float(track.get("size", 0.5)) * 2.9)  # 1 to 3 sailors: no match for a fighter


func _place() -> void:
	if track.is_empty():
		return
	var T := preload("res://src/sim/traffic.gd")
	var w: Dictionary = T.where(track, _now(), islands)
	var p: Vector2 = w.pos + _flee if track.has("route") and _flee.length() < 1.0 else T.push_out(w.pos + _flee, islands)  # (a route already keeps off the land)
	global_position = Vector3(p.x, WATER_Y, p.y)
	var heading: Vector2 = (w.dir * float(track.speed) + _flee_vel).normalized() if _flee_vel.length() > 0.5 else w.dir
	look_at(global_position + Vector3(heading.x, 0.0, heading.y), Vector3.UP)
	_label.text = "%d %s%s" % [int(ship.amount), ship.good, ("  " + tr("STRUCK") if surrendered() else ("  %d%%" % int(hull / HULL * 100.0) if hull < HULL else ""))]


func lead() -> Vector3:
	if _held_at >= 0.0 or track.is_empty():
		return Vector3.ZERO
	var T := preload("res://src/sim/traffic.gd")
	var a: Vector2 = T.where(track, _now(), islands).pos
	var b: Vector2 = T.where(track, _now() + 1.0, islands).pos
	return Vector3(b.x - a.x + _flee_vel.x, 0.0, b.y - a.y + _flee_vel.y)


func hold_still(on: bool) -> void:
	var now: float = get_node("/root/World").clock.minutes
	if on and _held_at < 0.0:
		_held_at = now
	elif not on and _held_at >= 0.0:
		_lost += now - _held_at
		_held_at = -1.0
