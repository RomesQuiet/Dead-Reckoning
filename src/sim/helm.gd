extends RefCounted
## How a ship you can see follows its course (2026-12-27, developer: "some boats are laggy and are always turning 180 degrees
## instantly"). Where a ship IS stays a sum from the clock (traffic.gd, order_ships.gd); this is somebody at her helm: she
## makes for that point at her own pace, turns no quicker than a hull her size can, and rounds in an arc where her course
## turns back on itself. Pure: step() takes and gives numbers; one Helm per ship keeps them.

const TURN := 0.45  ## radians a second a small ship turns (bigger: slower)
const LOST := 420.0  ## further than this from her course she is simply put on it (a jump in time)
const SETTLE := 0.5  ## seconds over which her course's own speed is taken (the clock ticks with the picture, not with this)

const Sight := preload("res://src/view/sight.gd")
var speed := -1.0  ## metres a second she makes now (-1 = not under way yet)
var _goal := Vector2.INF
var _pace := Vector2.ZERO


## The turn she can make: radians a second, by how big she is (hit_radius).
static func rate(size: float) -> float:
	return TURN / sqrt(maxf(size / 8.0, 1.0))


## One step: [position, forward, speed]. `pace` = how her course itself moves (m/s), `rest` = the way she lies when it stands still.
static func step(pos: Vector2, fwd: Vector2, now: float, goal: Vector2, pace: Vector2, rest: Vector2, size: float, delta: float) -> Array:
	var turn := rate(size)
	var off := goal - pos
	var far := off.length()
	var want := pace.length()
	var under_way := want > 0.25
	var head := fwd
	if under_way:
		var ahead := maxf(size * 1.6, want * 3.0)  # (she steers for a point further on along her course: no wagging about it)
		head = off + pace / want * ahead
	elif far > 1.5 + size * 0.15:
		head = off
	elif rest.length() > 0.01:
		head = rest
	var bend := clampf(fwd.angle_to(head), -turn * delta, turn * delta) if head.length() > 0.01 else 0.0
	fwd = fwd.rotated(bend).normalized()
	var gap := off.dot(fwd)  # behind her course she hurries, ahead of it she eases off
	var aim := 0.0
	if under_way:
		aim = clampf(want + gap * 0.22, want * 0.3, want * 1.8 + 3.0)
	elif far > 1.5 + size * 0.15:
		aim = clampf(gap * 0.3, 0.6, 7.0)
	now = move_toward(now, aim, (1.6 if aim > now else 2.4) * delta)
	return [pos + fwd * now * delta, fwd, now]


## Sails `ship` toward `goal`, her course's place now. True if she was put there at once (first time, or far off it).
func follow(ship: Node3D, goal: Vector2, rest: Vector2, size: float, delta: float) -> bool:
	var pos := Vector2(ship.global_position.x, ship.global_position.z)
	if speed < 0.0 or pos.distance_to(goal) > LOST and not (Sight.watched(ship, ship.global_position) or Sight.watched(ship, Vector3(goal.x, 0.0, goal.y))):  # (never before your eyes: then she hurries after it)
		speed = maxf(speed, 0.0)
		_goal = goal
		_pace = Vector2.ZERO
		_put(ship, goal, rest if rest.length() > 0.01 else Vector2(-ship.global_basis.z.x, -ship.global_basis.z.z))
		return true
	if delta <= 0.0:
		return false
	var moved := (goal - _goal) / delta
	_goal = goal
	if moved.length() < 60.0:  # (a new course for the day is a jump, not a speed)
		_pace = _pace.lerp(moved, 1.0 - exp(-delta / SETTLE))
	var fwd := Vector2(-ship.global_basis.z.x, -ship.global_basis.z.z)
	var to := step(pos, fwd.normalized() if fwd.length() > 0.01 else rest, speed, goal, _pace, rest, size, delta)
	speed = to[2]
	_put(ship, to[0], to[1])
	return false


## She was sailed by something else for a while (a chase, a tow): take over from how she goes now.
func resume(at_speed: float) -> void:
	speed = maxf(at_speed, 0.0)
	_pace = Vector2.ZERO


## How she moves, for gunners to lead her.
func way(ship: Node3D) -> Vector3:
	return -ship.global_basis.z * maxf(speed, 0.0)


static func _put(ship: Node3D, at: Vector2, fwd: Vector2) -> void:
	ship.global_position = Vector3(at.x, ship.global_position.y, at.y)
	if fwd.length() > 0.01:
		ship.rotation = Vector3(0.0, atan2(-fwd.x, -fwd.y), 0.0)
