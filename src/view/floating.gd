extends Node3D
## A ship's looks riding the sea: heave, pitch and roll from the waves under its bow, stern and sides, and heel from
## the wind and from turning. A hull has weight: it follows through a damped spring, so a 7 m launch bobs quickly and
## a 69 m man-of-war hardly notices. Only this node moves; the ship's physics body stays level.

const Waves := preload("res://src/sim/waves.gd")
const NEAR := 700.0  ## beyond this from the camera a ship isn't worth moving

var length := 7.0
var beam := 2.5
var motion := Transform3D.IDENTITY  ## what the sea is doing to the hull (things standing aboard follow it)
var solid: Node3D  ## what you can touch of her (ship_model.gd fit): it rolls with what you see
var coarse := false  ## a ship (ship_model.gd) still wearing only its far copy
var _home := Transform3D.IDENTITY
var _at := Vector3.INF
var _yaw := 0.0
var _speed := 0.0
var _x := Vector3.ZERO  ## heave (m), pitch, roll (rad)
var _v := Vector3.ZERO
var _ask := 0.0
var _deep := 60.0  ## metres of water under her


func _ready() -> void:
	_home = transform


func _process(delta: float) -> void:
	var ship := get_parent() as Node3D
	if ship == null or delta <= 0.0:
		return
	var here := ship.global_position
	var camera := get_viewport().get_camera_3d()
	if camera and camera.global_position.distance_squared_to(here) > NEAR * NEAR:
		return
	if coarse and camera and camera.global_position.distance_squared_to(here) < 210.0 * 210.0:
		coarse = not load("res://src/view/ship_model.gd").refine(self)
	delta = minf(delta, 0.05 * maxf(Engine.time_scale, 1.0))  # (fast-forward: she rocks as fast as everything else)
	var basis := ship.global_basis.orthonormalized()
	var forward := Vector3(-basis.z.x, 0.0, -basis.z.z).normalized()
	var right := Vector3(basis.x.x, 0.0, basis.x.z).normalized()
	# The hull sits on the water over its whole footprint: a plane fitted to the sea under it at 27 points (heave = the average,
	# pitch = the slope along her, roll = the slope across), the wakes and the waves over a shallow floor included. A hull longer
	# than the waves averages them out and hardly pitches; a launch on the same sea is thrown about.
	_ask -= delta
	if _ask <= 0.0:
		_ask = 0.7
		_deep = load("res://src/view/player/player.gd").sea_depth(here)
	var sea := Waves.fit(here, forward, length, beam, _deep)
	var want := Vector3(sea.x, clampf(atan(sea.y), -0.6, 0.6), clampf(atan(sea.z) * 0.8, -0.7, 0.7))
	var yaw := atan2(forward.x, forward.z)
	if _at.is_finite() and _at.distance_to(here) < 5.0:
		_speed = lerpf(_speed, _at.distance_to(here) / delta, minf(delta * 3.0, 1.0))
		var turn := clampf(wrapf(yaw - _yaw, -PI, PI) / delta, -1.5, 1.5)
		want.z -= turn * _speed * 0.006  # a turning ship leans outward
	_at = here
	_yaw = yaw
	var world := get_node_or_null("/root/World")
	if world:  # the wind on the sails presses her over (a big heavy ship less)
		var wind: Vector2 = world.wind
		want.z -= wind.dot(Vector2(right.x, right.z)) * 0.13 * clampf(sqrt(12.0 / length), 0.35, 1.0)
	if ship.has_meta("calm") or (ship.get_parent() and ship.get_parent().has_meta("calm")):
		want *= 0.15  # grappled: the fighting deck is level
	var rate := TAU / (1.0 + length * 0.045)  # how fast this hull answers
	var parts := clampi(ceili(delta / 0.05), 1, 40)  # (a spring needs short steps)
	for i in parts:
		_v += ((want - _x) * rate * rate - _v * 0.9 * rate) * delta / parts
		_x += _v * delta / parts
	motion = Transform3D(Basis.from_euler(Vector3(_x.y, 0.0, _x.z)), Vector3(0.0, _x.x, 0.0))
	transform = motion * _home
	if solid and is_instance_valid(solid) and camera and camera.global_position.distance_squared_to(here) < 22500.0:
		solid.transform = transform
	var flagged := ship if ship.has_node("Flag") else ship.get_parent() as Node3D  # (a fleet's flagship sits one level down)
	var flag := flagged.get_node_or_null("Flag") as Node3D if flagged else null
	if flag:  # the flag is at the masthead: it goes where the mast goes
		if not flag.has_meta("level"):
			flag.set_meta("level", flag.transform)
		flag.transform = motion * (flag.get_meta("level") as Transform3D)
