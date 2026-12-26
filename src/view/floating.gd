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
	delta = minf(delta, 0.05)
	var basis := ship.global_basis.orthonormalized()
	var forward := Vector3(-basis.z.x, 0.0, -basis.z.z).normalized()
	var right := Vector3(basis.x.x, 0.0, basis.x.z).normalized()
	var waves := Waves.uniforms_at(here.x, here.z)
	var at := func(p: Vector3) -> float: return Waves.height(p.x, p.z, waves)
	# The hull sits on the water over its whole footprint: 7 x 3 points on the waterplane, a plane fitted to them
	# (heave = the average, pitch = the slope along her, roll = the slope across). A hull longer than the waves
	# averages them out and hardly pitches; a launch on the same sea is thrown about (the size and area of the hull decide).
	var sum := 0.0
	var along_cov := 0.0
	var along_var := 0.0
	var across_cov := 0.0
	var across_var := 0.0
	var count := 0
	for ia in 7:
		var sa := (float(ia) / 6.0 - 0.5) * length * 0.9
		for ib in 3:
			var sb := (float(ib) / 2.0 - 0.5) * beam * 0.9
			var hh: float = at.call(here + forward * sa + right * sb)
			sum += hh
			along_cov += hh * sa
			along_var += sa * sa
			across_cov += hh * sb
			across_var += sb * sb
			count += 1
	var pitch_slope := along_cov / maxf(along_var, 0.001)
	var roll_slope := across_cov / maxf(across_var, 0.001)
	var want := Vector3(sum / count, clampf(atan(pitch_slope), -0.6, 0.6), clampf(atan(roll_slope) * 0.8, -0.7, 0.7))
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
	_v += ((want - _x) * rate * rate - _v * 0.9 * rate) * delta
	_x += _v * delta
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
