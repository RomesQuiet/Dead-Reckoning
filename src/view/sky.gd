extends Node3D
## Day and night (node "Generated/Sky"): turns the scene's sun into the sun or the moon, colours the sky, air and
## ambient light, lights the lamps and windows after dark, and draws stars, a moon, blocky clouds and rain.

const Daylight := preload("res://src/sim/daylight.gd")
const Data := preload("res://src/sim/data.gd")
const LAMPS := 6  ## real lights at once, on the lamps nearest you (the rest only glow); Forward+ lights LAMPS_FORWARD
const LAMPS_FORWARD := 16  ## (clustered lighting: a street of lanterns each throws its own warm pool, with soft shadows on the nearest few)
const LAMP_RANGE := 90.0
const CLOUDS := 70
const CLOUD_SPAN := 3600.0  ## clouds wrap round you in a square this wide

static var _glass: StandardMaterial3D
static var _window: StandardMaterial3D

var data: Dictionary = Data.load_json("res://data/sky.json")
var force_weather := ""  ## tests and cheats
var night := 0.0
var weather := "clear"
var lights: Array[OmniLight3D] = []
var clouds: MultiMeshInstance3D
var stars: MultiMeshInstance3D
var rain: MultiMeshInstance3D
var _moon: MeshInstance3D
var _sun: DirectionalLight3D
var _env: Environment
var _cloud_mat: StandardMaterial3D
static var FORWARD: bool = RenderingServer.get_current_rendering_method() == "forward_plus"  ## (the look was tuned on Compatibility first)
const AMBIENT_BOOST := 1.4  ## (2026-12-16: 2.0 was from the toon days; with sky light on top it washed every shadow out)
const SUN_BOOST := 2.75
const EYE_DAY := 0.32  ## how bright an open sunny place is on average: from here up the eye does nothing
const EYE_OPENS := 2.1
const CLOUD_DARK := 0.30  ## what is left of the sun behind a thick cloud (clouds.gdshaderinc: the same number)
var _wet := 0.0  ## how wet props look (rain darkens them, then they dry)
var rain_now := 0.0  ## 0..1 how hard it rains here now (drops on the water: water_sim.gd, water.gdshader "rain"; wet people)
var _drift := Vector2.ZERO
var _cloud_at: Array[Transform3D] = []  ## where each cloud ball sits in the repeating square
var _spots: Array[Vector3] = []
var _left := 0.0
var _lamp_left := 0.0
var _dim := 1.0  ## weather and place values glide, so a change never pops
var _grey := 0.0
var _fog := 1.0
var _tint := Color(1, 1, 1, 0)
var open_sun := 1.0  ## 0..1 how much of the sun gets through the clouds where you are (it moves smoothly)
var _sun_full := 1.0  ## its strength with nothing in front of it
var _slope := Vector2.ZERO  ## how its rays lean: cloud heights sideways
var _cover := 0.35
var _cloud_pic: Image  ## clouds.png, small: for working out here what clouds.gdshaderinc works out on the graphics card
var _inside := 0.0  ## 0..1 under a roof: the light of the sky stays outside
var _asked := {}  ## what the sky's picture was last made with


## The one material of every window pane and lamp glass: dark by day, warm after dark.
static func glass() -> StandardMaterial3D:
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.albedo_color = Color(0.03, 0.04, 0.05)  # (2026-12-16) real glass: dark, glossy, mirrors the sky by day (was a flat unshaded blue slab)
		_glass.roughness = 0.05
		_glass.metallic_specular = 0.5  # (real glass reflects ~4% head-on, a lot at a slant)
		_glass.emission_enabled = true  # lit from inside at night (sky.gd sets how much)
		_glass.emission = Color(1.0, 0.78, 0.38)
		_glass.emission_energy_multiplier = 0.0
	return _glass


## The warm light behind a window after dark (2026-12-17): see-through by day, so real glass shows the room.
static func window_glow() -> StandardMaterial3D:
	if _window == null:
		_window = StandardMaterial3D.new()
		_window.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_window.render_priority = 1  # always after the glass: sorted by distance they swapped as you moved, and windows flickered (2027-01-02)
		_window.albedo_color = Color(1.0, 0.78, 0.38, 0.0)
		_window.emission_enabled = true
		_window.emission = Color(1.0, 0.78, 0.38)
		_window.emission_energy_multiplier = 0.0
	return _window


static var panes_lit := true  ## false by day: the glow is see-through then, and its panes (group "night_pane") aren't drawn at all


static var _panes := {}


## A glowing pane or lantern as a child of `parent`; `lamp` ones can also throw real light near you.
static func pane(parent: Node3D, size: Vector3, at: Vector3, lamp := false, window := false) -> MeshInstance3D:
	if not _panes.has(size):  # (one mesh per size: the graphics card draws them together)
		_panes[size] = BoxMesh.new()
		_panes[size].size = size
	var mi := MeshInstance3D.new()
	mi.mesh = _panes[size]
	mi.material_override = window_glow() if window else glass()
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if lamp:
		mi.add_to_group("lamp")
	parent.add_child(mi)
	return mi


func _ready() -> void:
	var scene := get_parent().get_parent()
	_sun = scene.get_node_or_null("Sun")
	if _sun:
		_sun.light_angular_distance = 0.0  # (2026-12-25: with the sun as a disc, open ground half shaded itself, with a dither over everything)
	var we := scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we:
		_env = we.environment.duplicate(true)
		# Realistic light (developer, 2026-12-14): the sky lights the shade and is mirrored in wet and smooth surfaces.
		_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		_env.ambient_light_sky_contribution = 0.42  # (2026-12-16) the rest from the ambient colour of the hour: shade in pure sky light read navy
		_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		_env.glow_enabled = true  # sun glare, lanterns and bright sails bloom a little
		_env.glow_intensity = 0.3
		_env.glow_strength = 0.9
		_env.glow_bloom = 0.04
		_env.glow_hdr_threshold = 0.9
		if FORWARD:  # Forward+ only: real ambient occlusion, real light shafts in the air, tone mapping, HDR bloom
			_env.ssao_enabled = true
			_env.ssao_light_affect = 0.45  # (corners stay darker in the sun too: without it everything sat flat on everything)
			_env.ssao_radius = 2.2
			_env.ssao_intensity = 3.4
			_env.ssao_power = 1.5
			_env.ssao_detail = 0.9
			_env.ssil_enabled = false  # (bounced light: ~9 fps on the dev PC for a subtle look; off, as before the art pass)
			_env.ssil_radius = 4.0
			_env.ssil_intensity = 0.8
			_env.ssr_enabled = true  # reflections of what is on screen: wet stone, glass, puddles, metal (2026-12-14)
			_env.ssr_max_steps = 56
			_env.ssr_fade_in = 0.15
			_env.ssr_fade_out = 2.0
			_env.ssr_depth_tolerance = 0.5
			_env.volumetric_fog_enabled = true
			_env.volumetric_fog_density = 0.0012
			_env.volumetric_fog_length = 90.0
			_env.volumetric_fog_albedo = Color(1, 1, 1)
			_env.volumetric_fog_anisotropy = 0.6
			_env.tonemap_mode = Environment.TONE_MAPPER_AGX  # film-like highlights; the sun can be bright without burning out
			_env.tonemap_white = 12.0
			_env.tonemap_exposure = 1.0
			_env.adjustment_saturation = 1.02
			_env.glow_hdr_threshold = 1.0
			_env.glow_intensity = 0.45
			# the eye gets used to the dark of a wood, a room, a night (up to EYE_OPENS x brighter); open daylight stays as it is
			var eye := CameraAttributesPractical.new()
			eye.auto_exposure_enabled = true
			eye.auto_exposure_scale = EYE_DAY
			eye.auto_exposure_max_sensitivity = EYE_DAY / 0.00125
			eye.auto_exposure_min_sensitivity = EYE_DAY / EYE_OPENS / 0.00125
			eye.auto_exposure_speed = 1.2
			we.camera_attributes = eye
			_env.fog_height = 8.0  # a low morning mist that thins with height
			_env.fog_height_density = 0.006
		# Fog by distance, not the thickening kind: that one left 3% of an island 3 km off (developer, 2026-12-13).
		_env.fog_mode = Environment.FOG_MODE_DEPTH
		_env.fog_depth_curve = 1.15  # (more haze in the middle distance: depth, like real air)
		_env.fog_density = 1.0  # (in this mode: how solid it is at the far end)
		_env.fog_aerial_perspective = 0.55  # far things sink into the sky behind THEM: warm toward a low sun, blue away from it
		_env.fog_sun_scatter = 0.12
		_env.adjustment_enabled = true
		_env.adjustment_contrast = 1.13  # (2026-12-16) AgX is flat on its own
		_env.adjustment_saturation = 1.10  # (natural pigments: docs/STYLE.md)
		var sm := ShaderMaterial.new()
		sm.shader = preload("res://src/view/sky.gdshader")
		_env.sky.sky_material = sm
		_env.sky.radiance_size = Sky.RADIANCE_SIZE_256
		var settings := get_node_or_null("/root/Settings")
		if settings:
			settings.apply_post(_env)  # Settings > Graphics > Light and reflections
		we.environment = _env
	if FORWARD and DisplayServer.get_name() != "headless":
		add_child(preload("res://src/view/mirrors.gd").new())
	for k in (LAMPS_FORWARD if FORWARD else LAMPS):
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.7, 0.35)
		l.omni_range = 11.0
		l.omni_attenuation = 1.6  # a lantern: a bright core and a soft fall-off
		l.light_specular = 0.6
		l.shadow_enabled = FORWARD and k < 3  # the three nearest cast shadows (windows, doors, stalls throw them across the street)
		l.shadow_bias = 0.05
		l.visible = false
		add_child(l)
		lights.append(l)
	_make_clouds()
	_make_stars()
	_make_rain()
	if DisplayServer.get_name() != "headless":
		add_child(preload("res://src/view/post_fx.gd").new())  # sun shafts, vignette, grade
	apply(true)


func _flat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	m.disable_fog = true
	return m


func _many(mesh: Mesh, count: int, material: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mesh.surface_set_material(0, material)
	mm.mesh = mesh
	mm.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


## Deliberately crude: each cloud is three squashed five-sided balls.
func _make_clouds() -> void:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 5
	ball.rings = 2
	_cloud_mat = _flat(Color(1, 1, 1, 0.85))
	var arrays := ball.get_mesh_arrays()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	clouds = _many(mesh, CLOUDS * 3, _cloud_mat)
	clouds.visible = false  # (art pass 2026-12-14: the clouds are drawn by sky.gdshader; these stay for the weather counts)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for c in CLOUDS:
		var middle := Vector3(rng.randf() * CLOUD_SPAN, rng.randf_range(230.0, 330.0), rng.randf() * CLOUD_SPAN)
		var size := rng.randf_range(35.0, 80.0)
		for k in 3:
			var s := size * (1.0 if k == 0 else 0.65)
			var at := middle + Vector3((k - 1) * size * 0.8, 0, rng.randf_range(-0.4, 0.4) * size)
			_cloud_at.append(Transform3D(Basis().scaled(Vector3(s, s * 0.3, s * 0.7)), at))
			clouds.multimesh.set_instance_transform(c * 3 + k, _cloud_at.back())


func _make_stars() -> void:
	var dot := QuadMesh.new()
	dot.size = Vector2(6, 6)
	var m := _flat(Color(1, 1, 0.92, 0.0))
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	stars = _many(dot, 250, m)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for i in 250:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.08, 1), rng.randf_range(-1, 1)).normalized()
		stars.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * rng.randf_range(0.6, 1.7)), dir * 3200.0))
	var ball := SphereMesh.new()
	ball.radius = 70.0
	ball.height = 140.0
	ball.radial_segments = 10
	ball.rings = 5
	ball.material = _flat(Color(0.9, 0.93, 1.0, 0.0))
	_moon = MeshInstance3D.new()
	_moon.mesh = ball
	add_child(_moon)


func _make_rain() -> void:  # (rain.gdshader does all of it: the drops cost the script nothing)
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://src/view/rain.gdshader")
	q.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = 4200
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	for i in mm.instance_count:
		mm.set_instance_custom_data(i, Color(dice.randf(), dice.randf(), dice.randf(), dice.randf()))
	rain = MultiMeshInstance3D.new()
	rain.multimesh = mm
	rain.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain.visible = false
	add_child(rain)


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	var wind: Vector2 = get_node("/root/World").wind
	_drift += wind * delta * 6.0
	_cloud_shade(at, delta)
	_lightning(at, delta)
	stars.global_position = at
	_left -= delta
	if _left <= 0.0:
		_left = 0.5
		apply(false)
		move_clouds(at)
	_lamp_left -= delta / maxf(Engine.time_scale, 1.0)
	if _lamp_left <= 0.0:
		_lamp_left = 0.35
		light_lamps(at)
		_light_room()


# ---------------------------------------------------------------- lightning

var snowing := false
var thunder := 0.0   ## 0..1 how much of a thunderstorm it is here
var rainbow := 0.0
var strikes := 0     ## so far (tests)
var _mist := 0.0
var _mist_at := 0.0
var _next_strike := 4.0
var _since := 9.0    ## seconds since the last one
var _strong := 0.0
var _bolt: MeshInstance3D
var _flash_lamp: DirectionalLight3D
var _bangs: Array = []  ## [seconds until you hear it, where, how loud]


## A strike somewhere round you: the clouds light up on that side, often a bolt stands under them, and the thunder comes as late
## as it is far (340 m a second). Soft-edged and at most three pulses: nobody should have to look away.
func _lightning(at: Vector3, delta: float) -> void:
	for b: Array in _bangs:
		b[0] -= delta
		if b[0] <= 0.0:
			preload("res://src/view/sfx.gd").play(b[1], "thunder", b[2], randf_range(0.85, 1.05))
	_bangs = _bangs.filter(func(b: Array) -> bool: return b[0] > 0.0)
	_since += delta
	if thunder > 0.15:
		_next_strike -= delta * thunder
		if _next_strike <= 0.0:
			_next_strike = randf_range(5.0, 17.0)
			strike(at + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * (450.0 + 2600.0 * randf() * randf()), randf() < 0.65)
	if _since > 1.2:
		if _flash_lamp and _flash_lamp.visible:
			_flash_lamp.visible = false
			_bolt.visible = false
			RenderingServer.global_shader_parameter_set("lightning", Vector4(0, 1, 0, 0))
		return
	var glow := maxf(maxf(exp(-_since * 14.0), 0.75 * exp(-absf(_since - 0.16) * 20.0)), 0.45 * exp(-absf(_since - 0.36) * 11.0)) * _strong
	var to := (_bolt.global_position + Vector3.UP * 500.0 - at).normalized()
	RenderingServer.global_shader_parameter_set("lightning", Vector4(to.x, to.y, to.z, glow * 0.7))
	_flash_lamp.light_energy = glow * 0.95
	(_bolt.material_override as StandardMaterial3D).albedo_color = Color(3.4, 3.7, 4.6, clampf(glow * 2.2, 0.0, 1.0))


func strike(where: Vector3, bolt: bool) -> void:
	strikes += 1
	if _flash_lamp == null:
		_flash_lamp = DirectionalLight3D.new()
		_flash_lamp.shadow_enabled = false
		_flash_lamp.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
		_flash_lamp.light_color = Color(0.78, 0.85, 1.0)
		_flash_lamp.light_specular = 0.6
		add_child(_flash_lamp)
		_bolt = MeshInstance3D.new()
		_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.disable_fog = true
		_bolt.material_override = mat
		add_child(_bolt)
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam else Vector3.ZERO
	var away := Vector2(where.x - eye.x, where.z - eye.z).length()
	_bolt.global_position = Vector3(where.x, 0.0, where.z)
	_bolt.mesh = _bolt_mesh(Vector2(where.z - eye.z, eye.x - where.x).normalized(), maxf(away * 0.0024, 0.6))
	_bolt.visible = bolt
	_flash_lamp.visible = true
	_flash_lamp.look_at_from_position(Vector3.ZERO, -(Vector3(where.x - eye.x, 700.0, where.z - eye.z).normalized()), Vector3.UP if away > 50.0 else Vector3.RIGHT)
	_strong = clampf(1.25 - away / 3600.0, 0.35, 1.0) * (1.0 if bolt else 0.7)
	_since = 0.0
	_bangs.append([away / 340.0, where + Vector3.UP * 250.0, lerpf(3.0, -9.0, clampf(away / 3000.0, 0.0, 1.0))])


## A crooked line from the clouds to the ground with a few arms, as a flat ribbon that faces you.
func _bolt_mesh(side: Vector2, wide: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var across := Vector3(side.x, 0.0, side.y)
	var line := func(from: Vector3, to: Vector3, w: float, joints: int, self_: Callable) -> void:
		var was := from
		for k in range(1, joints + 1):
			var f := float(k) / joints
			var jag := from.distance_to(to) * 0.045 * (1.0 if k < joints else 0.0)
			var p := from.lerp(to, f) + across * randf_range(-jag, jag) + Vector3.UP * randf_range(-jag, jag) * 0.4
			var a := across * w * (1.0 - 0.5 * (f - 1.0 / joints)) * 0.5
			var b := across * w * (1.0 - 0.5 * f) * 0.5
			for v: Vector3 in [was - a, was + a, p + b, was - a, p + b, p - b]:
				st.add_vertex(v)
			if w > wide * 0.6 and k > 2 and k < joints - 2 and randf() < 0.3:
				var out := p + across * randf_range(90.0, 230.0) * (1.0 if randf() < 0.5 else -1.0) + Vector3.DOWN * randf_range(80.0, 230.0)
				self_.call(p, out, w * 0.4, 6, self_)
			was = p
	line.call(Vector3(randf_range(-120, 120), 900.0, randf_range(-120, 120)), Vector3(0, -2, 0), wide, 18, line)
	return st.commit()


## The clouds live in a square that repeats for ever: each one is drawn in the copy nearest you.
func move_clouds(at: Vector3) -> void:
	for i in _cloud_at.size():
		clouds.multimesh.set_instance_transform(i, cloud_spot(i, at))


func cloud_spot(i: int, at: Vector3) -> Transform3D:
	var half := CLOUD_SPAN / 2.0
	var t: Transform3D = _cloud_at[i]
	t.origin.x = at.x + wrapf(t.origin.x + _drift.x - at.x, -half, half)
	t.origin.z = at.z + wrapf(t.origin.z + _drift.y - at.z, -half, half)
	return t


## The clouds stand in the world and drift with the wind; when one comes between you and the sun the light goes, softly,
## and comes back. (Far places have their own: cloud_shade() in clouds.gdshaderinc.)
func _cloud_shade(at: Vector3, delta: float) -> void:
	var drift := _drift * -0.0009  # (in cloud heights of 1.2 km; the pattern moves against the look-up)
	_look_up -= delta
	if _look_up <= 0.0:  # (they come and go over seconds)
		_look_up = 0.15
		_sun_want = through_clouds(Vector2(at.x, at.z) / 1200.0 + _slope + drift)
	open_sun = move_toward(open_sun, _sun_want, delta * maxf(absf(_sun_want - open_sun), 0.15) * 0.8)
	if _sun:
		_sun.light_energy = _sun_full * open_sun
	RenderingServer.global_shader_parameter_set("clouds", Vector4(drift.x, drift.y, at.x / 1200.0, at.z / 1200.0))
	RenderingServer.global_shader_parameter_set("cloud_sun", Vector4(_slope.x, _slope.y, minf(_cover, 0.84), open_sun))  # (never quite shut: a sheet without a seam looks like nothing at all)


var _look_up := 0.0
var _sun_want := 1.0


## clouds.gdshaderinc cloud_at() at h 0.2, and what a thickness like that lets through.
func through_clouds(p: Vector2) -> float:
	if _cover > 0.88:
		return 1.0  # (one grey sheet: the weather's own `dim` counts it)
	if _cloud_pic == null:
		_cloud_pic = preload("res://assets/textures/baked/clouds.png").get_image().duplicate()
		if _cloud_pic.is_compressed():
			_cloud_pic.decompress()
		_cloud_pic.clear_mipmaps()
		_cloud_pic.resize(128, 128, Image.INTERPOLATE_TRILINEAR)
	var closed := smoothstep(0.62, 0.9, _cover)
	var here := clampf((_pick(p * 0.055).r - (1.0 - _cover)) * 2.4 + 0.14 + closed * 0.5, 0.0, 1.0)
	if here <= 0.0:
		return 1.0
	var tall := 0.3 + 0.7 * here
	var body := (_pick(p * 0.19 + Vector2(0.31, 0.77)).g + closed * 0.2 - (1.0 - here) * 0.76) * (1.0 - smoothstep(tall * 0.35, tall, 0.2)) * 2.1
	if body <= 0.0:
		return 1.0
	var dens := clampf(body - (1.0 - _pick(p * 0.62 + Vector2(0.042, 0.026)).b) * lerpf(0.75, 0.45, here), 0.0, 1.0)
	return lerpf(CLOUD_DARK, 1.0, exp(-dens * 5.0))


func _pick(uv: Vector2) -> Color:
	var q := uv * 128.0 - Vector2(0.5, 0.5)
	var x := floori(q.x)
	var y := floori(q.y)
	var f := q - Vector2(x, y)
	var c := func(i: int, j: int) -> Color: return _cloud_pic.get_pixel(posmod(i, 128), posmod(j, 128))
	return (c.call(x, y) as Color).lerp(c.call(x + 1, y), f.x).lerp((c.call(x, y + 1) as Color).lerp(c.call(x + 1, y + 1), f.x), f.y)


## Only what changed is told to the sky: every word to it has the mirrored sky (all the light in the shade) made anew.
func _tell_sky(what: String, value: Variant) -> void:
	if _asked.get(what) != value:
		_asked[what] = value
		(_env.sky.sky_material as ShaderMaterial).set_shader_parameter(what, value)


## The light that comes back up from what lies round you: sand glows under a chin and an awning, grass a little, the sea blue.
func _bounce(sun_light: Vector3, sky_light: Color) -> Vector3:
	var gen := get_parent()
	var cam := get_viewport().get_camera_3d()
	var soil := Color(0.03, 0.075, 0.10)  # the sea, a lake
	if cam and gen.get("terrain") and gen.terrain and gen.terrain.terrain:
		var g: RefCounted = gen.terrain.terrain
		var p := cam.global_position
		var h: float = g.height_fast(p.x, p.z)
		if h > g.water_at(p.x, p.z):
			var town: bool = not gen.town_at(p).is_empty()
			soil = Color(0.30, 0.25, 0.17) if h < 2.2 else (Color(0.20, 0.17, 0.14) if town else Color(0.11, 0.12, 0.05))
			if _place().get("tint", "") == "#e8f0ff":
				soil = Color(0.6, 0.62, 0.66)
	var lit := sun_light * clampf(_sun.global_basis.z.y, 0.0, 1.0) * 0.8 + Vector3(sky_light.r, sky_light.g, sky_light.b) * 0.7
	return (Vector3(soil.r, soil.g, soil.b) * lit).snappedf(0.004)


## Sets everything for the clock's hour. `now` = jump straight to the weather instead of gliding.
func apply(now: bool) -> void:
	var world := get_node("/root/World")
	var hour: float = world.clock.hour()
	var l: Dictionary = Daylight.at(data, hour)
	var w: Dictionary = Daylight.mix(data, force_weather, force_weather, 0.0) if force_weather != "" else Daylight.sky(data, world.world_seed, world.clock.minutes)
	if force_weather == "" and world.storm > 0.2:  # the great storms of the open sea bring their own sky, thicker the deeper you go in
		var deep := smoothstep(0.2, 0.6, float(world.storm))
		var there: Dictionary = data.weathers.storm
		for k: String in ["dim", "grey", "fog", "clouds", "rain", "thunder"]:
			w[k] = lerpf(w[k], there[k], deep)
		if deep > 0.6:
			w.name = "storm"
	weather = w.name
	var place := _place()
	snowing = place.get("snow", false) and float(w.rain) > 0.0
	thunder = 0.0 if snowing else float(w.thunder)
	world.front = maxf(float(w.thunder), float(w.rain) * 0.35)  # bad weather brings wind
	var step := 1.0 if now else 0.05
	_dim = lerpf(_dim, float(w.dim), step)
	_grey = lerpf(_grey, float(w.grey), step)
	_fog = lerpf(_fog, float(w.fog) * float(place.get("fog", 1.0)), step)
	var tint := Color(String(place.tint)) if place.has("tint") else Color(1, 1, 1)
	tint.a = 0.45 if place.has("tint") else 0.0
	_tint = _tint.lerp(tint, step)
	night = l.night
	var gloom := lerpf(1.0, _dim, clampf((_grey - 0.3) * 1.25, 0.0, 0.85))  # (under a storm the sky itself is dark: it stood there white, 2026-12-27)
	var grey := func(c: Color) -> Color: return c.lerp(Color(c.v, c.v * 1.01, c.v * 1.07) * 0.9, _grey) * Color(gloom, gloom, gloom)
	var horizon: Color = grey.call(l.horizon)
	horizon = horizon.lerp(Color(_tint.r, _tint.g, _tint.b) * horizon.v, _tint.a)
	var away: Color = grey.call(l.far)
	away = away.lerp(Color(_tint.r, _tint.g, _tint.b) * away.v, _tint.a)
	_cover = clampf(float(w.clouds) * 0.55 + _grey * 0.45, 0.05, 1.0)
	if _env:  # sky.gdshader: colours of the hour, sun, real clouds
		# a low sun leaves the land to the light of the sky: it counts for more then (else a bright sky stood over black fields)
		var low := (1.0 - smoothstep(0.15, 0.5, _sun.global_basis.z.y if _sun else 1.0)) * (1.0 - night * 0.5)
		var glow := 1.0 - 0.14 * low
		_tell_sky("sky_top_color", grey.call(l.top) * glow)
		_tell_sky("sky_horizon_color", horizon * glow)
		_tell_sky("sky_far_color", away * glow)
		_tell_sky("ground_horizon_color", horizon.lerp(away, 0.5))
		_tell_sky("ground_bottom_color", horizon * 0.4)
		_tell_sky("night", snappedf(night, 0.01))
		var cl := Color(1, 1, 1).lerp(l.horizon, 0.35) * lerpf(1.0, 0.2, night) * lerpf(1.0, 0.7, _grey) * lerpf(1.0, gloom, 0.6)
		_tell_sky("cloud_color", cl)
		_env.ambient_light_color = grey.call(l.ambient)
		_env.ambient_light_sky_contribution = lerpf(0.42, 0.12, night)  # (a night sky is nearly black straight up: the open ground under it went pitch dark beside lit walls)
		_env.ssao_intensity = lerpf(3.4, 1.5, night)  # (by moonlight the corners need no more black)
		_env.ambient_light_energy = 0.4 * lerpf(1.0, _dim, 0.4 * (1.0 - night)) * (AMBIENT_BOOST if FORWARD else 1.0) * (1.0 + 1.5 * low + 1.9 * night) * lerpf(1.0, 0.45, _inside)
		_env.fog_light_color = horizon
		_env.fog_depth_end = float(data.fog_end) / maxf(_fog, 0.5)  # mist and rain pull the wall of air closer
		_env.fog_depth_begin = _env.fog_depth_end * 0.04
		_env.fog_sky_affect = clampf(0.3 * _fog, 0.0, 0.9)
	if _sun:
		var moon := hour < 5.5 or hour >= 19.5
		var t := fposmod(hour - (19.5 if moon else 5.5), 24.0) / (10.0 if moon else 14.0)  # 0 = rising .. 1 = setting
		var up := deg_to_rad(maxf(sin(t * PI) * 44.0, 8.0))
		var round := lerpf(-PI / 2.0, PI / 2.0, t) + deg_to_rad(30.0)
		# the sun moves in half-degree steps: a shadow map redrawn every frame at a slightly new angle shimmered
		_sun.rotation = Vector3(-deg_to_rad(snappedf(rad_to_deg(up), 0.5)), deg_to_rad(snappedf(rad_to_deg(round), 0.5)), 0)
		_sun.light_color = (l.sun as Color) * Color(1.0, 0.94, 0.85)  # (a lower, warmer sun: long shadows)
		_sun_full = float(l.energy) * _dim * (SUN_BOOST if FORWARD else 1.0)
		_sun.light_energy = _sun_full * open_sun
		_moon.global_position = stars.global_position + _sun.global_basis.z * 3000.0
		# the sea's glitter faces the real sun (w = how bright it is: the moon's is faint)
		var to_sun := _sun.global_basis.z.normalized()
		RenderingServer.global_shader_parameter_set("sun_dir", Vector4(to_sun.x, to_sun.y, to_sun.z, clampf(_sun.light_energy, 0.0, 2.0) * (0.15 if moon else 1.0)))
		_slope = Vector2(to_sun.x, to_sun.z) / maxf(to_sun.y, 0.22)
		if _env:
			var c := _sun.light_color.srgb_to_linear() * _sun_full
			var light := Vector3(c.r, c.g, c.b)
			_tell_sky("sun_to", to_sun.snappedf(0.0005))
			_tell_sky("sun_light", light.snappedf(0.004))
			_tell_sky("bounce_color", _bounce(light * lerpf(0.3, 1.0, snappedf(open_sun, 0.2)), (_env.ambient_light_color as Color).srgb_to_linear()))
	# what the sea mirrors: the sky just above the horizon (it stayed a fixed daytime blue at night)
	RenderingServer.global_shader_parameter_set("sea_sky", horizon.lerp(grey.call(l.top), 0.6) * lerpf(1.0, _dim, 0.5))
	(stars.multimesh.mesh.surface_get_material(0) as StandardMaterial3D).albedo_color.a = night * (1.0 - _grey)
	(_moon.mesh.surface_get_material(0) as StandardMaterial3D).albedo_color.a = night * (1.0 - _grey * 0.9) if hour < 5.5 or hour >= 19.5 else 0.0  # (before that it hung as a grey ball in front of the setting sun)
	var cloud := Color(1, 1, 1).lerp(l.horizon, 0.45) * lerpf(1.0, 0.25, night) * lerpf(1.0, 0.65, _grey)
	cloud.a = 0.85
	_cloud_mat.albedo_color = cloud
	clouds.multimesh.visible_instance_count = int(CLOUDS * float(w.clouds)) * 3
	var wet_was := _wet
	_wet = lerpf(_wet, 0.12 if snowing else clampf(float(w.rain) * 2.0, 0.0, 1.0), step * (0.5 if float(w.rain) > _wet * 0.5 else 0.12))  # (it dries slowly)
	# The sun out again behind the last of a shower, and not high: a rainbow opposite it.
	var bow := smoothstep(0.25, 0.6, _wet) * smoothstep(0.35, 0.1, rain_now) * (1.0 - night) * smoothstep(0.35, 0.8, _sun_full * open_sun) * (1.0 - _grey) if wet_was >= _wet else 0.0
	if _sun:
		bow *= smoothstep(0.62, 0.5, _sun.global_basis.z.y)
	rainbow = move_toward(rainbow, bow, 1.0 if now else 0.08)
	RenderingServer.global_shader_parameter_set("rainbow", rainbow)
	# Mist lies in the low ground of a still morning, and rises off wet land after the rain.
	if _env:
		var dawn := smoothstep(4.0, 5.6, hour) * smoothstep(9.2, 7.2, hour) * smoothstep(0.75, 0.3, float(world.wind.length()))
		var steam := smoothstep(0.3, 0.8, _wet) * smoothstep(0.3, 0.05, rain_now) * (1.0 - night)
		_mist = lerpf(_mist, maxf(dawn, steam * 0.6), step)
		var g: Variant = get_parent().get("terrain")
		var eye := get_viewport().get_camera_3d()
		var land: float = maxf(g.terrain.height_fast(eye.global_position.x, eye.global_position.z), 0.0) if eye and g and g.terrain else 0.0
		_mist_at = lerpf(_mist_at, land, step)
		_env.fog_height = lerpf(8.0, _mist_at + 3.5, _mist)
		_env.fog_height_density = 0.006 + 0.09 * _mist
	RenderingServer.global_shader_parameter_set("wetness", _wet)  # props darken in rain, dry off after
	rain_now = lerpf(rain_now, float(w.rain), step * 1.6 if not now else 1.0)
	rain.visible = rain_now > 0.02
	(rain.multimesh.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("amount", rain_now)
	(rain.multimesh.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("snow", 1.0 if snowing else 0.0)
	RenderingServer.global_shader_parameter_set("rain", 0.0 if snowing else rain_now)  # rings on the water
	glass().emission_energy_multiplier = clampf(night * 1.4, 0.0, 1.0) * 1.6
	var lit := clampf(night * 1.4, 0.0, 1.0)
	window_glow().emission_energy_multiplier = lit * 1.6
	preload("res://src/view/far_house.gd").material().set_shader_parameter("lit", lit * 1.3)
	window_glow().albedo_color.a = lit * 0.85  # (by day not there at all: you see into the room)
	if (lit > 0.0) != panes_lit:
		_show_panes(lit > 0.0)


## Dusk and dawn: the panes of the town come and go. A lamp somebody put out (tricks.gd) stays out, and the panes of the room
## you are in are _light_room's.
func _show_panes(on: bool) -> void:
	panes_lit = on
	for pane: Node3D in get_tree().get_nodes_in_group("night_pane"):
		if pane in _room_panes:
			continue
		if on and pane.has_meta("put_out"):
			pane.remove_meta("put_out")
		elif on or pane.visible:
			pane.visible = on
		else:
			pane.set_meta("put_out", true)


## The air of the island you're on ({} = open sea or an ordinary island).
func _place() -> Dictionary:
	var gen := get_parent()
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null or gen.world.is_empty():
		return {}
	var i: int = gen.island_index(gen.island_on(p.global_position))
	return data.places.get(String(gen.world.islands[i].get("biome", "")), {}) if i >= 0 else {}


var _room: OmniLight3D  ## the light of the room you are in: by day what comes in at the windows, by night its lantern


var _windows: Array[SpotLight3D] = []
var _room_panes: Array = []  ## the lamplight behind the windows of the house you are in
var _room_house: Node3D = null


func _light_room() -> void:
	var p := get_tree().get_first_node_in_group("player")
	var house: Node3D = p.indoors if p and is_instance_valid(p.indoors) else null
	if _room == null:
		_room = OmniLight3D.new()
		_room.shadow_enabled = false
		_room.light_specular = 0.2
		add_child(_room)
	_room.visible = house != null
	_inside = 1.0 if house else 0.0
	if house != _room_house:
		for pane: Variant in _room_panes:
			if is_instance_valid(pane):
				pane.visible = panes_lit or not pane.is_in_group("night_pane")
		_room_panes.clear()
		_room_house = house
		if house:
			for mi: MeshInstance3D in house.find_children("*", "MeshInstance3D", true, false):
				if mi.material_override == window_glow() and not mi.is_in_group("lamp"):
					_room_panes.append(mi)
	for l in _windows:
		l.visible = false
	if house == null:
		return
	var half: Vector3 = house.get_meta("half", Vector3(4, 3, 4))
	var floor_y := 3.4 * float(p.indoor_storey)
	_room.global_position = house.global_transform * Vector3(0, 2.1 + floor_y, 0.3)
	_room.omni_range = maxf(half.x, half.z) * 1.7 + 2.0
	_room.omni_attenuation = 0.8
	_room.light_color = Color(1.0, 0.96, 0.9).lerp(Color(1.0, 0.72, 0.42), night)
	_room.light_energy = lerpf(0.45 * _dim, 1.15, night)
	# the windows are where the day comes in (from in here they are no yellow lamps): a pool of light on the floor under each
	var near: Array = []
	for pane: Variant in _room_panes:
		if not is_instance_valid(pane):
			continue
		pane.visible = false
		var at: Vector3 = house.global_transform.affine_inverse() * (pane as Node3D).global_position
		if absf(at.y - floor_y - 1.5) < 1.4:
			near.append([at.distance_squared_to(house.global_transform.affine_inverse() * p.global_position), at])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var outside: Color = _env.ambient_light_color if _env else Color.WHITE
	for k in mini(near.size(), 5):
		if k >= _windows.size():
			var s := SpotLight3D.new()
			s.spot_angle = 58.0
			s.spot_angle_attenuation = 0.7
			s.spot_attenuation = 0.9
			s.light_specular = 0.5
			add_child(s)
			_windows.append(s)
		var l: SpotLight3D = _windows[k]
		var at: Vector3 = near[k][1]
		var side := absf(at.x) / maxf(half.x, 0.1) > absf(at.z) / maxf(half.z, 0.1)
		var inward := Vector3(-signf(at.x), -0.62, 0.0) if side else Vector3(0.0, -0.62, -signf(at.z))
		var way := (house.global_basis * inward).normalized()
		l.global_position = house.global_transform * (at + Vector3(inward.x, 0.0, inward.z) * -0.35)
		l.look_at(l.global_position + way, Vector3.UP if absf(way.y) < 0.99 else Vector3.FORWARD)
		l.spot_range = maxf(half.x, half.z) * 2.0 + 2.0
		# (a window on the sun's side lets the sun itself in)
		var sunny := clampf(-(way * Vector3(1, 0, 1)).normalized().dot((_sun.global_basis.z * Vector3(1, 0, 1)).normalized()), 0.0, 1.0) * open_sun if _sun else 0.0
		l.light_color = outside.lerp(_sun.light_color if _sun else outside, sunny * 0.8)
		l.light_energy = (1.6 + 3.2 * sunny) * _dim * lerpf(1.0, 0.06, night)
		l.visible = true


## The real lights go to the lamps nearest `at`; off by day.
func light_lamps(at: Vector3) -> void:
	_spots.clear()
	if night > 0.2:
		for lamp: Node3D in get_tree().get_nodes_in_group("lamp"):
			var p := lamp.global_position
			if p.distance_squared_to(at) < LAMP_RANGE * LAMP_RANGE:
				_spots.append(p)
		_spots.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(at) < b.distance_squared_to(at))
	for k in lights.size():
		lights[k].visible = k < _spots.size()
		if lights[k].visible:
			lights[k].global_position = _spots[k]
			lights[k].light_energy = 1.6 * night
