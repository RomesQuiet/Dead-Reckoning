extends Node3D
## Small moving things in the air round you (2026-12-10, developer: "add particles"): drifting leaves and pollen by
## day, fireflies at night, dust under running feet, spray round a swimmer, smoke from nearby chimneys. Looks only.

const SMOKES := 10  ## chimneys smoking at once (the nearest)
const SMOKE_RANGE := 140.0

var leaves: CPUParticles3D
var pollen: CPUParticles3D
var fireflies: CPUParticles3D
var dust: CPUParticles3D
var splash: CPUParticles3D
var smokes: Array[CPUParticles3D] = []
var _wait := 0.0
var _last := Vector3.ZERO


func _ready() -> void:
	leaves = _emitter("Leaves", 45, 7.0, Vector2(0.11, 0.08), Color(0.52, 0.55, 0.2, 0.95), false)
	_box(leaves, Vector3(22, 1.5, 22), Vector3(0.6, -0.5, 0.3), 25.0, 0.4, 1.0, Vector3(0, -0.25, 0))
	leaves.angular_velocity_min = -180.0
	leaves.angular_velocity_max = 180.0
	leaves.angle_max = 360.0
	pollen = _emitter("Pollen", 90, 6.0, Vector2(0.025, 0.025), Color(1.0, 0.95, 0.7, 0.55), true)
	_box(pollen, Vector3(14, 2.5, 14), Vector3(1, 0.1, 0), 180.0, 0.05, 0.3, Vector3.ZERO)
	fireflies = _emitter("Fireflies", 55, 5.0, Vector2(0.055, 0.055), Color(0.9, 1.0, 0.35, 0.95), true)
	_box(fireflies, Vector3(16, 1.2, 16), Vector3(0, 1, 0), 180.0, 0.15, 0.5, Vector3.ZERO)
	dust = _emitter("Dust", 18, 0.7, Vector2(0.28, 0.28), Color(0.75, 0.66, 0.5, 0.35), false)
	_box(dust, Vector3(0.2, 0.05, 0.2), Vector3.UP, 70.0, 0.3, 0.9, Vector3(0, -0.8, 0))
	splash = _emitter("Splash", 26, 0.6, Vector2(0.1, 0.1), Color(0.92, 0.97, 1.0, 0.8), true)
	_box(splash, Vector3(0.5, 0.05, 0.5), Vector3.UP, 45.0, 1.2, 2.6, Vector3(0, -7.0, 0))
	for i in SMOKES:
		var s := _emitter("Smoke%d" % i, 14, 4.0, Vector2(0.7, 0.7), Color(0.7, 0.7, 0.72, 0.28), false)
		_box(s, Vector3(0.1, 0.05, 0.1), Vector3.UP, 12.0, 0.7, 1.2, Vector3(0.45, 0.1, 0.2))
		var grow := Curve.new()
		grow.add_point(Vector2(0, 0.4))
		grow.add_point(Vector2(1, 1.8))
		s.scale_amount_curve = grow
		smokes.append(s)


func _emitter(title: String, amount: int, life: float, size: Vector2, color: Color, glow: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()  # (CPU particles: the Compatibility renderer)
	p.name = title
	p.amount = amount
	p.lifetime = life
	p.local_coords = false  # what's in the air stays there when the emitter follows you
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := QuadMesh.new()
	quad.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if glow else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft()  # round and soft-edged, not a square
	quad.material = m
	p.mesh = quad
	var fade := Gradient.new()  # in and out softly
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.15, Color.WHITE)
	fade.add_point(0.7, Color.WHITE)
	p.color_ramp = fade
	add_child(p)
	return p


static var _puff: GradientTexture2D


static func _soft() -> GradientTexture2D:
	if _puff == null:
		_puff = GradientTexture2D.new()
		_puff.width = 32
		_puff.height = 32
		_puff.fill = GradientTexture2D.FILL_RADIAL
		_puff.fill_from = Vector2(0.5, 0.5)
		_puff.fill_to = Vector2(0.5, 0.0)
		var g := Gradient.new()
		g.set_color(0, Color.WHITE)
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.55, Color(1, 1, 1, 0.85))
		_puff.gradient = g
	return _puff


func _box(p: CPUParticles3D, extents: Vector3, direction: Vector3, spread: float, slow: float, fast: float, gravity: Vector3) -> void:
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = extents
	p.direction = direction
	p.spread = spread
	p.initial_velocity_min = slow
	p.initial_velocity_max = fast
	p.gravity = gravity


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var camera := get_viewport().get_camera_3d()
	if player == null or camera == null:
		return
	var at := player.global_position
	var speed := (at - _last).length() / maxf(delta, 0.001)
	_last = at
	var running: bool = speed > 4.5 and speed < 30.0 and player.is_on_floor() and not player.swimming
	dust.global_position = at + Vector3(0, 0.1, 0)
	dust.emitting = running
	splash.global_position = Vector3(at.x, player.water_surface(at) + 0.05, at.z)
	splash.emitting = player.swimming and speed > 0.8 and speed < 30.0
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.7
	var world := get_node_or_null("/root/World")
	var hour: float = world.clock.hour() if world else 12.0
	var day := hour > 6.5 and hour < 18.5
	var sky := get_parent().get_node_or_null("Sky")
	var dry: bool = sky == null or not str(sky.weather).contains("rain") and not str(sky.weather).contains("storm")
	var outdoors: bool = player.indoors == null and at.y > 1.0 and dry
	var here := camera.global_position
	leaves.global_position = at + Vector3(0, 6.0, 0)
	leaves.emitting = outdoors and day
	pollen.global_position = at + Vector3(0, 2.0, 0)
	pollen.emitting = outdoors and day
	fireflies.global_position = at + Vector3(0, 1.4, 0)
	fireflies.emitting = outdoors and (hour >= 19.0 or hour < 5.0)
	var near: Array = get_tree().get_nodes_in_group("chimney").filter(func(c: Node3D) -> bool: return c.global_position.distance_squared_to(here) < SMOKE_RANGE * SMOKE_RANGE)
	near.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(here) < b.global_position.distance_squared_to(here))
	var taken := {}  # chimneys that already have their smoke keep it (moving an emitter restarts the plume)
	var free: Array[CPUParticles3D] = []
	var keep: Array = near.slice(0, SMOKES)
	for s: CPUParticles3D in smokes:
		var mine: Array = keep.filter(func(c: Node3D) -> bool: return c.global_position.distance_squared_to(s.global_position) < 0.01)
		if s.emitting and not mine.is_empty():
			taken[mine[0]] = true
		else:
			free.append(s)
			s.emitting = false
	for c: Node3D in keep:
		if not taken.has(c) and not free.is_empty():
			var s: CPUParticles3D = free.pop_back()
			s.global_position = c.global_position
			s.emitting = true
