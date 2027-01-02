extends Node
## Autoload "Settings": player options, saved in user://settings.json, applied at once.
## Also registers the Portuguese text table (data/text/pt_PT.json): code calls tr with the English text,
## and English needs no table (the key IS the English text). Example: tr\(<the English line>\).

const Data := preload("res://src/sim/data.gd")
var path := "user://settings.json"  ## tests point this elsewhere so they never touch your real settings
const LANGUAGES := ["en", "pt_PT"]
const AI_QUALITY := ["auto", "high", "best", "off"]  ## (an old settings file saying "low" falls back to auto)
## strangers: how many have a body near you
const CROWDS := {"few": 8, "normal": 16, "many": 28}  ## strangers with a body near you (~0.12 ms a frame each on the dev PC, 2026-12-25)
const TALK_CHOICES := ["few", "all"]  ## few = the interaction panel; "all" (the old full list) is only for tests, never saved or loaded
## Graphics & performance (the player's own, not the world's). Listed from least to most, as you see them; the numbers
## are what the game uses. CPU and memory: view_distance (distant ground tiles, sea traffic), people_distance
## (how far people are drawn and animated), effects (waterfall spray), fps_limit. Graphics card: resolution_3d, shadows.
const FPS_LIMITS := {"30": 30, "60": 60, "90": 90, "120": 120, "144": 144, "240": 240, "off": 0}
const VSYNC := ["off", "on"]
const WINDOW := ["windowed", "fullscreen"]
const RENDER_SCALES := {"auto": 0.0, "50%": 0.5, "60%": 0.6, "70%": 0.7, "85%": 0.85, "100%": 1.0}
const SHADOWS := {"off": 0.0, "low": 45.0, "medium": 75.0, "high": 100.0, "ultra": 160.0}  ## how far the sun's shadows reach (metres; off = none)
const VIEW_DISTANCES := {"near": 0.5, "normal": 1.0, "far": 1.5}  ## x the distant ground rings and sea traffic range
const PEOPLE_DISTANCES := {"near": 40.0, "normal": 75.0, "far": 90.0}  ## metres people are drawn and animated (2026-12-25: 35 / 22 / 60 before the new bodies, whose far copies are cheap)
const EFFECTS := {"low": 150.0, "normal": 400.0, "high": 600.0}  ## "Grass and spray": metres a waterfall's spray is drawn; the grass round you grows with it (/ 400)
## Screen and picture (2026-12-10, developer: "graphics settings like resolution"). "auto" keeps the window as it is.
const RESOLUTIONS := {"auto": Vector2i.ZERO, "1280x720": Vector2i(1280, 720), "1600x900": Vector2i(1600, 900), "1920x1080": Vector2i(1920, 1080),
	"2560x1440": Vector2i(2560, 1440), "3840x2160": Vector2i(3840, 2160)}
## (2026-12-16) smaa = a sharp post pass (default: also smooths leaves and grass, no trail); taa = smoother over frames,
## swaying grass may smear a little; 2x-8x = MSAA (geometry edges only).
const ANTI_ALIASING := {"off": Viewport.MSAA_DISABLED, "smaa": Viewport.MSAA_DISABLED, "taa": Viewport.MSAA_DISABLED, "2x": Viewport.MSAA_2X, "4x": Viewport.MSAA_4X, "8x": Viewport.MSAA_8X}  ## smooths jagged edges
const FOVS := {"60": 60.0, "70": 70.0, "75": 75.0, "85": 85.0, "95": 95.0, "105": 105.0}  ## how wide the camera sees (degrees)
const UI_SIZES := {"80%": 0.8, "90%": 0.9, "100%": 1.0, "115%": 1.15, "130%": 1.3}
const SHOW_FPS := ["off", "on"]
## The water (2026-12-12, developer: "real fluid physics, whatever it costs"): how big and fine the simulated water round
## you is (water_sim.gd) and how fine the near sea is drawn (sea_mesh.gd), waterfalls, spray. "off" = wave maths only.
const WATER := ["off", "low", "medium", "high", "ultra"]
## Light in the air (2026-12-14): high = shade in corners (SSAO), reflections (SSR), light shafts in fog, bloom;
## medium = shade + bloom; low = bloom only. Applied to the sky's Environment (apply_scene).
const POST_FX := ["low", "medium", "high", "ultra"]  ## ultra (2026-12-30) = bounced light, reflections at full size and twice as far, finer fog and shade
## How the picture is rebuilt when the 3D is drawn smaller. "fsr 2" at 100% also smooths edges over time.
const UPSCALERS := ["auto", "fsr 1", "fsr 2", "off"]
## One choice for all of the above (2026-12-14, developer: presets for weaker PCs). Changing any one of them by hand
## makes it "custom". High = the defaults.
const PRESETS := {
	"low": {"shadows": "low", "view_distance": "near", "people_distance": "near", "crowds": "few", "effects": "low", "water": "low", "post_fx": "low", "resolution_3d": "70%"},
	"medium": {"shadows": "medium", "view_distance": "normal", "people_distance": "near", "crowds": "normal", "effects": "low", "water": "medium", "post_fx": "medium", "resolution_3d": "85%"},
	"high": {"shadows": "high", "view_distance": "normal", "people_distance": "normal", "crowds": "normal", "effects": "normal", "water": "high", "post_fx": "high", "resolution_3d": "auto"},
	"ultra": {"shadows": "ultra", "view_distance": "far", "people_distance": "far", "crowds": "many", "effects": "high", "water": "ultra", "post_fx": "ultra", "resolution_3d": "100%"},
}
## The settings that can make the picture need much more of the graphics card.
const PICTURE := ["preset", "upscaler", "resolution_3d", "resolution", "window_mode", "post_fx", "anti_aliasing", "shadows", "water"]
const PRESET_NAMES := ["low", "medium", "high", "ultra", "custom"]
const DEFAULTS := {"language": "en", "mouse_sensitivity": 0.003, "volume": 0.8, "music_volume": 0.6, "world_volume": 0.9, "ai_quality": "auto", "crowds": "normal", "talk_choices": "few", "map_off": "wind,grid",
	"fps_limit": "off", "vsync": "on", "window_mode": "windowed", "resolution_3d": "auto", "shadows": "high", "view_distance": "normal", "people_distance": "normal", "effects": "normal", "water": "high",
	"resolution": "auto", "anti_aliasing": "smaa", "fov": "75", "ui_size": "100%", "show_fps": "off", "hints": "on", "crew_travel": "on", "upscaler": "auto", "post_fx": "high", "preset": "high"}
## Each graphics key and the values it may take (load_file keeps only these).
const GRAPHICS := {"fps_limit": FPS_LIMITS, "vsync": VSYNC, "window_mode": WINDOW, "resolution_3d": RENDER_SCALES, "shadows": SHADOWS,
	"view_distance": VIEW_DISTANCES, "people_distance": PEOPLE_DISTANCES, "crowds": CROWDS, "effects": EFFECTS, "water": WATER,
	"resolution": RESOLUTIONS, "anti_aliasing": ANTI_ALIASING, "fov": FOVS, "ui_size": UI_SIZES, "show_fps": SHOW_FPS, "hints": SHOW_FPS, "crew_travel": SHOW_FPS, "upscaler": UPSCALERS, "post_fx": POST_FX, "preset": PRESET_NAMES}

var values: Dictionary = DEFAULTS.duplicate()


func _enter_tree() -> void:
	get_tree().root.theme = preload("res://src/view/ui_theme.gd").make()  # one look for all UI
	for locale: String in LANGUAGES:
		var table := Translation.new()
		table.locale = locale
		var texts := Data.load_json("res://data/text/%s.json" % locale)
		for key: String in texts:
			if not key.begins_with("_"):
				table.add_message(key, texts[key])
		TranslationServer.add_translation(table)
	load_file()
	apply()


func load_file() -> void:
	values = DEFAULTS.duplicate()
	var json := JSON.new()
	if FileAccess.file_exists(path) and json.parse(FileAccess.get_file_as_string(path)) == OK and json.data is Dictionary:
		var d: Dictionary = json.data
		if d.get("language") in LANGUAGES:
			values.language = d.language
		if d.get("ai_quality") in AI_QUALITY:
			values.ai_quality = d.ai_quality
		if d.get("map_off") is String:
			values.map_off = d.map_off  # the map layers you switched off (comma-separated, ADR-006)
		for key: String in GRAPHICS:
			if d.get(key) is String and d[key] in GRAPHICS[key]:
				values[key] = d[key]
		if not d.has("aa_picked") and values.anti_aliasing == "off":
			values.anti_aliasing = "smaa"  # (2026-12-16) "off" was the old default, not a choice: files from before get SMAA once
		if d.get("mouse_sensitivity") is float:
			values.mouse_sensitivity = clampf(d.mouse_sensitivity, 0.0005, 0.01)
		if d.get("volume") is float:
			values.volume = clampf(d.volume, 0.0, 1.0)
		if d.get("world_volume") is float:
			values.world_volume = clampf(d.world_volume, 0.0, 1.0)
		if d.get("music_volume") is float:
			values.music_volume = clampf(d.music_volume, 0.0, 1.0)


## Tests call this so a player's saved settings (e.g. Portuguese, AI off) can't change test results.
func reset_to_defaults() -> void:
	values = DEFAULTS.duplicate()
	apply()


func set_value(key: String, value: Variant) -> void:
	var old: Variant = values.get(key)
	values[key] = value
	if key == "preset" and PRESETS.has(value):  # a preset sets all of its rows
		for k: String in PRESETS[value]:
			values[k] = PRESETS[value][k]
	elif PRESETS.high.has(key) and values.get("preset", "") != "custom":  # one row changed by hand: no longer a preset
		var p: String = values.preset
		if not PRESETS.has(p) or PRESETS[p].get(key) != value:
			values.preset = "custom"
	if old != value and key in PICTURE and has_node("/root/Llm"):
		get_node("/root/Llm").make_room()  # before the bigger picture is made
	apply()
	save_file()
	if key == "ai_quality" and old != value and has_node("/root/Llm"):
		var llm := get_node("/root/Llm")
		llm.stop()
		llm.start()  # restart with the new model size (or stay off)


func save_file() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(values.merged({"aa_picked": true}), "\t"))


func apply() -> void:
	TranslationServer.set_locale(values.language)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(values.volume, 0.0001)))
	preload("res://src/view/sfx.gd").channels()
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("World"), linear_to_db(maxf(values.world_volume, 0.0001)))
	Engine.max_fps = fps_cap()
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ADAPTIVE if values.vsync == "on" else DisplayServer.VSYNC_DISABLED)
		var full: bool = values.window_mode == "fullscreen"
		if (DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN) != full:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if full else DisplayServer.WINDOW_MODE_WINDOWED)
	if is_inside_tree():
		_apply_screen()
		var scale := float(RENDER_SCALES[values.resolution_3d])
		if scale == 0.0:  # auto: a Retina screen has 4x the pixels; draw the 3D at the normal size (menus stay sharp)
			scale = 1.0 / maxf(DisplayServer.screen_get_scale(), 1.0)
			if get_tree().root.size.y >= 1800:  # 4K: draw two thirds of the pixels and let FSR 2 rebuild the rest ("Quality")
				scale = minf(scale, 0.67)
		if values.window_mode == "fullscreen":  # the screen keeps its size: a smaller "window size" draws the world that small
			var want: Vector2i = RESOLUTIONS[values.resolution]
			if want != Vector2i.ZERO:
				scale = minf(scale, clampf(float(want.y) / maxf(float(DisplayServer.screen_get_size().y), 1.0), 0.25, 1.0))
		# Below full size the picture is rebuilt by AMD FSR. FSR 2 looks better but draws everything's movement as well and
		# costs a fixed 1-3 ms: only where there is power to spare. The low preset (and anybody without reflections) gets
		# FSR 1, which costs next to nothing. (2026-12-26: "Low" was slower than High.)
		var forward: bool = ProjectSettings.get_setting("rendering/renderer/rendering_method", "") == "forward_plus"
		var mode := Viewport.SCALING_3D_MODE_BILINEAR
		if scale < 0.99 and forward:
			mode = Viewport.SCALING_3D_MODE_FSR2 if values.post_fx in ["high", "ultra"] else Viewport.SCALING_3D_MODE_FSR
		if forward and values.upscaler != "auto":
			mode = {"fsr 1": Viewport.SCALING_3D_MODE_FSR if scale < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR, "fsr 2": Viewport.SCALING_3D_MODE_FSR2, "off": Viewport.SCALING_3D_MODE_BILINEAR}[values.upscaler]
		var root := get_tree().root
		if root.scaling_3d_mode != mode:
			root.scaling_3d_mode = mode
		if not is_equal_approx(root.scaling_3d_scale, scale):
			root.scaling_3d_scale = scale
		var player := get_tree().get_first_node_in_group("player")
		if player:
			player.mouse_sensitivity = values.mouse_sensitivity
		apply_scene()


var _fps: Label
var _sized := ""  ## the resolution last given to the window (so other changes don't move it)


func _apply_screen() -> void:
	var root := get_tree().root
	root.msaa_3d = ANTI_ALIASING[values.anti_aliasing]
	root.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if values.anti_aliasing == "smaa" else Viewport.SCREEN_SPACE_AA_DISABLED
	root.use_taa = values.anti_aliasing == "taa"
	root.content_scale_factor = UI_SIZES[values.ui_size]
	var size: Vector2i = RESOLUTIONS[values.resolution]
	var windowed: bool = values.window_mode == "windowed" and DisplayServer.get_name() != "headless"
	if windowed and size != Vector2i.ZERO and _sized != values.resolution:
		if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:  # (a maximised window ignores a new size: 720p did nothing)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var screen := DisplayServer.window_get_current_screen()
		var room := DisplayServer.screen_get_usable_rect(screen)
		DisplayServer.window_set_size(size.min(room.size))
		DisplayServer.window_set_position(room.position + (room.size - size.min(room.size)) / 2)
	_sized = values.resolution if windowed else ""
	if values.show_fps == "on" and _fps == null:
		var layer := CanvasLayer.new()
		layer.layer = 100
		add_child(layer)
		_fps = Label.new()
		_fps.theme = root.theme
		_fps.theme_type_variation = "CornerTag"
		_fps.position = Vector2(14, 140)
		layer.add_child(_fps)
	if _fps:
		_fps.visible = values.show_fps == "on"
	set_process(values.show_fps == "on")


func _process(_delta: float) -> void:
	if _fps and _fps.visible:
		_fps.text = "%d FPS" % Engine.get_frames_per_second()


## The window sizes that fit this screen (4K on a 1440p screen was offered, and drawn).
func sizes_here() -> Array:
	var screen := DisplayServer.screen_get_size() if DisplayServer.get_name() != "headless" else Vector2i(9999, 9999)
	return RESOLUTIONS.keys().filter(func(k: String) -> bool: return RESOLUTIONS[k].x <= screen.x and RESOLUTIONS[k].y <= screen.y)


## The settings that live on the running scene's nodes (the sun's shadows). Also called when a world's scene starts.
func apply_scene(scene: Node = null) -> void:
	if scene == null:
		scene = get_tree().current_scene if is_inside_tree() else null
	var sun := scene.get_node_or_null("Sun") as DirectionalLight3D if scene else null
	if sun == null and is_inside_tree():  # (a world loaded under another scene: tests, the new-world screen)
		var gen := get_tree().get_first_node_in_group("world_gen")
		sun = gen.get_parent().get_node_or_null("Sun") as DirectionalLight3D if gen else null
	var player := get_tree().get_first_node_in_group("player") if is_inside_tree() else null
	var camera := player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D if player else null
	if camera:
		camera.fov = FOVS[values.fov]
	if sun:
		var reach: float = SHADOWS[values.shadows]
		sun.shadow_enabled = reach > 0.0
		if reach > 0.0:
			sun.directional_shadow_max_distance = reach
			# steady shadows: a bigger push off surfaces (no speckle on walls), a little blur, split edges blended
			sun.shadow_bias = 0.06
			sun.shadow_normal_bias = 1.6
			sun.shadow_blur = 1.6
			RenderingServer.directional_soft_shadow_filter_set_quality({"ultra": RenderingServer.SHADOW_QUALITY_SOFT_HIGH, "high": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM}.get(values.shadows, RenderingServer.SHADOW_QUALITY_SOFT_LOW))
			sun.directional_shadow_blend_splits = true
			sun.directional_shadow_fade_start = 0.85
			# every split draws the shadowed world once more
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if values.shadows == "ultra" else (DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if values.shadows in ["medium", "high"] else DirectionalLight3D.SHADOW_ORTHOGONAL)
	var gen := get_tree().get_first_node_in_group("world_gen") if is_inside_tree() else null
	var sky := gen.get_node_or_null("Sky") if gen else null
	if sky and sky.get("_env"):
		apply_post(sky._env)


## "Light and reflections" on an Environment (sky.gd calls it when it makes its own; Forward+ only).
func apply_post(env: Environment) -> void:
	if ProjectSettings.get_setting("rendering/renderer/rendering_method", "") != "forward_plus":
		return
	var q: String = values.get("post_fx", "high")
	env.ssao_enabled = true  # (2027-01-01: without it everything looked flat; LOW takes it at low quality)
	var full: bool = q == "ultra"
	env.ssr_enabled = q in ["high", "ultra"]
	env.ssr_max_steps = 128 if full else 72
	env.ssil_enabled = full  # (light that bounces: a red wall warms the street before it)
	env.ssil_radius = 6.0
	env.ssil_intensity = 1.0
	env.volumetric_fog_enabled = q in ["high", "ultra"]
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_HIGH if full else (RenderingServer.ENV_SSAO_QUALITY_LOW if q == "low" else RenderingServer.ENV_SSAO_QUALITY_MEDIUM), not full, 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_MEDIUM, true, 0.5, 4, 50.0, 300.0)
	RenderingServer.environment_set_volumetric_fog_volume_size(96 if full else 64, 96 if full else 64)
	if RenderingServer.has_method("environment_set_ssr_half_size"):
		RenderingServer.call("environment_set_ssr_half_size", not full)


## The frame-rate cap you chose (0 = none). The conversation box lowers it while you talk, then puts this back.
func fps_cap() -> int:
	return int(FPS_LIMITS[values.fps_limit])


## Graphics numbers the world reads (view scripts ask, a few times a second, so a change shows at once).
func view_scale() -> float:
	return float(VIEW_DISTANCES[values.view_distance])


func people_distance() -> float:
	return float(PEOPLE_DISTANCES[values.people_distance])


func effects_distance() -> float:
	return float(EFFECTS[values.effects])
