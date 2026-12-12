extends CanvasLayer
## Sun shafts, vignette and colour grade over the 3D picture (post.gdshader). Child of the Sky node; it reads the sky's
## sun, the hour and the weather. Not made in headless runs (no screen).

var _mat := ShaderMaterial.new()
var _sky: Node


func _ready() -> void:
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
	var size := get_viewport().get_visible_rect().size
	_mat.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))
	var toward := sun.global_basis.z  # (a light shines along -z: the sun sits the other way)
	var spot := cam.global_position + toward * 1000.0
	var day: float = (1.0 - float(_sky.night)) * (1.0 - float(_sky._grey)) * clampf(float(_sky._dim), 0.0, 1.0)
	var strength := 0.0 if cam.is_position_behind(spot) else day * 0.55
	_mat.set_shader_parameter("shafts", strength)
	if strength > 0.0:
		_mat.set_shader_parameter("sun_uv", cam.unproject_position(spot) / size)
		_mat.set_shader_parameter("shaft_color", Color(1.0, 0.9, 0.72).lerp(Color(1.0, 0.62, 0.38), clampf(1.0 - toward.y * 2.5, 0.0, 1.0)))  # redder near the horizon
