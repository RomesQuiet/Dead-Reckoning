extends CanvasLayer
## Sun shafts, vignette and colour grade over the 3D picture (post.gdshader). Child of the Sky node; it reads the sky's
## sun, the hour and the weather. Not made in headless runs (no screen).

var _mat := ShaderMaterial.new()
var _sky: Node


func _ready() -> void:
	add_to_group("post_fx")
	layer = 0  # under the HUD and menus (CanvasLayer 1+)
	_sky = get_parent()
	_mat.shader = preload("res://src/view/post.gdshader")
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = _mat
	add_child(rect)


func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var sun: Light3D = _sky._sun
	if cam == null or sun == null:
		return
	_underwater(cam, _dt)
	var size := get_viewport().get_visible_rect().size
	_mat.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))
	var toward := sun.global_basis.z  # (a light shines along -z: the sun sits the other way)
	var spot := cam.global_position + toward * 1000.0
	var day: float = (1.0 - float(_sky.night)) * (1.0 - float(_sky._grey)) * clampf(float(_sky._dim), 0.0, 1.0)
	var strength := 0.0 if cam.is_position_behind(spot) else day * 0.55 * float(_sky.open_sun)
	_mat.set_shader_parameter("shafts", strength)
	if strength > 0.0:
		_mat.set_shader_parameter("sun_uv", cam.unproject_position(spot) / size)
		_mat.set_shader_parameter("shaft_color", Color(1.0, 0.9, 0.72).lerp(Color(1.0, 0.62, 0.38), clampf(1.0 - toward.y * 2.5, 0.0, 1.0)))  # redder near the horizon

## Under the water (developer, 2026-12-12: "swimming feels like water... an underwater view"): the picture wavers, goes
## soft and blue-green, and the fog closes in to a few metres (put back as it was when you come up).
var under := 0.0
var _kept_fog := []
var _player_script: GDScript = null


func _underwater(cam: Camera3D, dt: float) -> void:
	if _player_script == null:
		_player_script = load("res://src/view/player/player.gd")
	var surface: float = _player_script.water_surface(cam.global_position)
	var want := 1.0 if cam.global_position.y < surface - 0.05 else 0.0
	under = move_toward(under, want, dt * 6.0)
	_mat.set_shader_parameter("under", under)
	var env: Environment = _sky.get("_env")
	if env == null:
		return
	if want > 0.0 and _kept_fog.is_empty():
		_kept_fog = [env.fog_enabled, env.fog_density, env.fog_light_color, env.fog_sky_affect, env.fog_mode]
	if want > 0.0:
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		env.fog_density = 0.05  # clear close by, gone by ~40 m
		env.fog_light_color = Color(0.06, 0.3, 0.33)
		env.fog_sky_affect = 1.0
	elif not _kept_fog.is_empty():
		env.fog_enabled = _kept_fog[0]
		env.fog_density = _kept_fog[1]
		env.fog_light_color = _kept_fog[2]
		env.fog_sky_affect = _kept_fog[3]
		env.fog_mode = _kept_fog[4]
		_kept_fog = []
