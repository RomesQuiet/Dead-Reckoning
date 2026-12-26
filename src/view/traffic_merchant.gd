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
	($Solid as StaticBody3D).collision_layer = 1  # (layer 1 = the world: boats crash into traffic)


func _now() -> float:
	var clock_min: float = get_node("/root/World").clock.minutes
	return (clock_min if _held_at < 0.0 else _held_at) - _lost


func _physics_process(delta: float) -> void:
	var T := preload("res://src/sim/traffic.gd")
	var held := _held_at >= 0.0
	_alarm = maxf(_alarm - delta, 0.0)
	var before := _flee
	var here := Vector2(global_position.x, global_position.z)
	_watch_left -= delta
	if _watch_left <= 0.0:
		_watch_left = 1.0 + randf() * 0.5
		_look_out()
	_flee = T.flee_step(_flee, here, _threat(), _alarm > 0.0 and not held, _flee_speed(), delta)
	_flee_vel = (_flee - before) / maxf(delta, 0.0001)
	_place()


## Small ones are quicker than big ones.
func _flee_speed() -> float:
	return lerpf(9.0, 5.0, float(track.get("size", 0.5)))


## A pirate that lives off ships like her, close: she runs too (unless Marines are closer still), and says so.
func _look_out() -> void:
	var was := _pirate
	_pirate = null
	var near := 330.0
	var guard := INF
	for o: Node3D in get_tree().get_nodes_in_group("order_ship"):
		if o.is_queued_for_deletion() or o.disabled():
			continue
		var d := o.global_position.distance_to(global_position)
		if o.entry.kind == "marine":
			guard = minf(guard, d)
		elif d < near and o.entry.get("robs", false) and not o.entry.get("corsair", false):
			near = d
			_pirate = o
	if guard < near:
		_pirate = null
	if _pirate:
		_alarm = maxf(_alarm, 6.0)
		if was == null:
			preload("res://src/view/ship_temper.gd").shout(self, "chased", 20.0)


var _pirate: Node3D
var _watch_left := 0.0


## Who they run from: the pirate on her heels, else your boat (or you).
func _threat() -> Vector2:
	if is_instance_valid(_pirate):
		return Vector2(_pirate.global_position.x, _pirate.global_position.z)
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
	_tag.say("%d %s%s" % [int(ship.amount), ship.good, "  " + tr("STRUCK") if surrendered() else ""], hull / max_hull, 1)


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
