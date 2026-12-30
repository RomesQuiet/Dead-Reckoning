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
var butterflies: CPUParticles3D
var moths: CPUParticles3D
var mist: CPUParticles3D
## What is in the air on each kind of island: [colour, how much falls, how heavy].
const AIR := {"snowy": [Color(0.95, 0.97, 1.0, 0.9), 0.05, 0.25], "volcanic": [Color(0.16, 0.15, 0.15, 0.9), 1.0, 0.12], "desert": [Color(0.85, 0.7, 0.45, 0.6), 0.5, 0.05], "badlands": [Color(0.72, 0.42, 0.26, 0.6), 0.5, 0.05],
	"blossom": [Color(1.0, 0.74, 0.82, 1.0), 1.6, 0.2], "autumn": [Color(0.8, 0.38, 0.12, 1.0), 1.7, 0.3], "savanna": [Color(0.75, 0.62, 0.3, 0.9), 0.7, 0.2], "jungle": [Color(0.3, 0.5, 0.16, 1.0), 1.2, 0.35], "swamp": [Color(0.36, 0.4, 0.18, 1.0), 0.8, 0.3]}
const BARE := ["snowy", "volcanic", "desert", "badlands"]  ## no butterflies here
var _land := ""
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
	fireflies = _emitter("Fireflies", 55, 5.0, Vector2(0.03, 0.03), Color(0.9, 1.0, 0.35, 0.95), true)
	_box(fireflies, Vector3(16, 1.2, 16), Vector3(0, 1, 0), 180.0, 0.15, 0.5, Vector3.ZERO)
	dust = _emitter("Dust", 18, 0.7, Vector2(0.28, 0.28), Color(0.75, 0.66, 0.5, 0.35), false)
	_box(dust, Vector3(0.2, 0.05, 0.2), Vector3.UP, 70.0, 0.3, 0.9, Vector3(0, -0.8, 0))
	for i in SMOKES:
		var s := _emitter("Smoke%d" % i, 40, 7.0, Vector2(1.2, 1.2), Color(0.62, 0.62, 0.65, 0.2), false)
		_box(s, Vector3(0.12, 0.05, 0.12), Vector3.UP, 9.0, 0.9, 1.4, Vector3(0.1, 0.05, 0.0))
		s.angle_max = 360.0
		s.angular_velocity_min = -14.0
		s.angular_velocity_max = 14.0
		s.damping_min = 0.12
		s.damping_max = 0.2
		s.visibility_aabb = AABB(Vector3(-22, -2, -22), Vector3(44, 26, 44))
		_cloudy(s)
		var grow := Curve.new()
		grow.max_value = 6.0
		grow.add_point(Vector2(0, 0.6))
		grow.add_point(Vector2(0.3, 1.5))
		grow.add_point(Vector2(1, 4.6))
		s.scale_amount_curve = grow
		smokes.append(s)
	butterflies = _emitter("Butterflies", 9, 9.0, Vector2(0.11, 0.09), Color.WHITE, false)
	_box(butterflies, Vector3(11, 0.6, 11), Vector3(1, 0.15, 0), 180.0, 0.5, 1.1, Vector3.ZERO)
	butterflies.tangential_accel_min = -0.8
	butterflies.tangential_accel_max = 0.8
	butterflies.angle_max = 0.0
	var wings := QuadMesh.new()
	wings.size = Vector2(0.11, 0.09)
	wings.orientation = PlaneMesh.FACE_Y
	wings.subdivide_width = 1
	var beat := ShaderMaterial.new()
	beat.shader = preload("res://src/view/butterfly.gdshader")
	beat.set_shader_parameter("wing", _wings())
	wings.material = beat
	butterflies.mesh = wings
	var tints := Gradient.new()
	tints.set_color(0, Color("#f2efe2"))
	tints.set_color(1, Color("#d9792b"))
	tints.add_point(0.35, Color("#e8c53a"))
	tints.add_point(0.7, Color("#6f8fc9"))
	butterflies.color_ramp = null
	butterflies.color_initial_ramp = tints
	moths = _emitter("Moths", 12, 3.0, Vector2(0.035, 0.03), Color(0.9, 0.82, 0.62, 0.9), true)
	_box(moths, Vector3(0.35, 0.3, 0.35), Vector3(1, 0.2, 0), 180.0, 0.5, 1.2, Vector3.ZERO)
	moths.radial_accel_min = -3.4
	moths.radial_accel_max = -1.8
	moths.tangential_accel_min = -2.0
	moths.tangential_accel_max = 2.0
	mist = _emitter("Mist", 26, 14.0, Vector2(15.0, 3.2), Color(0.86, 0.89, 0.93, 0.1), false)
	_box(mist, Vector3(55, 0.6, 55), Vector3(1, 0, 0), 180.0, 0.05, 0.3, Vector3.ZERO)
	_cloudy(mist, 3.0)
	var veil := (mist.mesh as QuadMesh).material as StandardMaterial3D  # (never a wash over your eyes: it lies out there)
	veil.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	veil.distance_fade_min_distance = 9.0
	veil.distance_fade_max_distance = 24.0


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


## A puff of smoke or mist: ragged, lit by the sun, and never cut off hard where it meets a roof or the ground.
func _cloudy(p: CPUParticles3D, soft := 0.8) -> void:
	var m := (p.mesh as QuadMesh).material as StandardMaterial3D
	m.albedo_texture = _ragged()
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = soft
	m.backlight_enabled = true
	m.backlight = Color(0.35, 0.35, 0.35)


static var _rag: ImageTexture
static var _wing: ImageTexture


static func _ragged() -> ImageTexture:
	if _rag == null:
		var n := FastNoiseLite.new()
		n.seed = 7
		n.frequency = 0.045
		n.fractal_octaves = 4
		var img := Image.create(96, 96, false, Image.FORMAT_RGBA8)
		for y in 96:
			for x in 96:
				var d := Vector2(x - 47.5, y - 47.5).length() / 48.0
				var a := clampf((1.0 - d) * 1.7 + n.get_noise_2d(x, y) * 1.1 - 0.25, 0.0, 1.0) * smoothstep(1.0, 0.7, d)
				var light := 0.82 + 0.18 * clampf(1.0 - y / 96.0 + n.get_noise_2d(x + 200, y) * 0.6, 0.0, 1.0)
				img.set_pixel(x, y, Color(light, light, light, a))
		img.generate_mipmaps()
		_rag = ImageTexture.create_from_image(img)
	return _rag


static func _wings() -> ImageTexture:
	if _wing == null:
		var img := Image.create(48, 48, false, Image.FORMAT_RGBA8)
		for y in 48:
			for x in 48:
				var u := absf(x - 23.5) / 24.0
				var v := (y - 23.5) / 24.0
				var top := Vector2((u - 0.48) / 0.46, (v + 0.32) / 0.5).length()
				var low := Vector2((u - 0.36) / 0.36, (v - 0.42) / 0.42).length()
				var on := top < 1.0 or low < 1.0 or u < 0.06 and absf(v) < 0.7
				var edge := minf(top, low)
				var c := 0.12 if edge > 0.82 or u < 0.06 else 1.0
				img.set_pixel(x, y, Color(c, c, c, 1.0 if on else 0.0))
		img.generate_mipmaps()
		_wing = ImageTexture.create_from_image(img)
	return _wing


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
	var air := get_parent().get_node_or_null("Sky")
	dust.emitting = running and (air == null or air._wet < 0.2)  # (wet ground gives no dust)
	_wait -= delta / maxf(Engine.time_scale, 1.0)
	if _wait > 0.0:
		return
	_wait = 0.7
	var world := get_node_or_null("/root/World")
	var hour: float = world.clock.hour() if world else 12.0
	var day := hour > 6.5 and hour < 18.5
	var sky := get_parent().get_node_or_null("Sky")
	var dry: bool = sky == null or float(sky.rain_now) < 0.08
	var outdoors: bool = player.indoors == null and at.y > 1.0 and dry
	var here := camera.global_position
	var gen := get_parent()
	var wind: Vector2 = world.wind if world else Vector2.ZERO
	var blow := Vector3(wind.x, 0, wind.y)
	var rich: bool = get_node("/root/Settings").values.get("effects", "normal") != "low"
	var i: int = gen.island_index(gen.island_on(at)) if gen.has_method("island_on") else -1
	var land: String = str(gen.world.islands[i].get("biome", "")) if i >= 0 else ""
	if land != _land:
		_land = land
		var air_: Array = AIR.get(land, [Color(0.52, 0.55, 0.2, 0.95), 1.0, 0.25])
		((leaves.mesh as QuadMesh).material as StandardMaterial3D).albedo_color = air_[0]
		leaves.amount = maxi(int(45 * float(air_[1])), 2)
	leaves.gravity = Vector3(0, -float(AIR.get(land, [0, 0, 0.25])[2]), 0) + blow * 0.7
	leaves.global_position = at + Vector3(0, 6.0, 0) - blow * 6.0
	leaves.emitting = outdoors and day
	var room: bool = player.indoors != null and day and dry  # (motes in the light of the windows)
	pollen.emission_box_extents = Vector3(2.6, 1.1, 2.6) if room else Vector3(14, 2.5, 14)
	pollen.gravity = Vector3.ZERO if room else blow * 0.12
	pollen.global_position = at + Vector3(0, 1.2 if room else 2.0, 0)
	pollen.emitting = outdoors and day and not land in BARE or room
	butterflies.global_position = at + Vector3(0, 1.1, 0)
	butterflies.emitting = rich and outdoors and day and not land in BARE and wind.length() < 0.75
	var lamp: Node3D = null
	if rich and dry and (hour >= 19.5 or hour < 4.5):
		for l: Node3D in get_tree().get_nodes_in_group("lamp"):
			if l.global_position.distance_squared_to(at) < 400.0 and (lamp == null or l.global_position.distance_squared_to(at) < lamp.global_position.distance_squared_to(at)):
				lamp = l
	moths.emitting = lamp != null
	if lamp:
		moths.global_position = lamp.global_position
	mist.global_position = at + Vector3(0, 0.6, 0)
	mist.gravity = blow * 0.05
	mist.emitting = rich and player.indoors == null and at.y > -1.0 and hour > 4.5 and hour < 8.4 and wind.length() < 0.7
	for s: CPUParticles3D in smokes:  # (it leans with the wind)
		s.gravity = Vector3(0, 0.06, 0) + blow * 0.62
	fireflies.global_position = at + Vector3(0, 1.4, 0)
	fireflies.emitting = outdoors and not land in BARE and (hour >= 19.0 or hour < 5.0)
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
