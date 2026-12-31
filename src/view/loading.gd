extends CanvasLayer
## Loading screen (autoload "Loading"): shown while a world is built. Building is one long blocking call, so each
## step forces one frame to be drawn (RenderingServer.force_draw) to keep the screen moving.
## World building calls step("text", share 0..1); done() hides it.
## The bar is ONE bar for the whole wait (2026-12-28, developer: "make the progress bar really a progress bar"): it never
## goes back. A caller that runs one job after another gives each its stretch of the bar with span(from, to), and while
## the shaders are still compiling (group "warming") done() is ignored: shader_warmup.gd says it last.

const ART := "res://assets/ui/title.jpg"
const UiTheme := preload("res://src/view/ui_theme.gd")

var _root: Control
var _bar: Control
var _label: Label
var _percent: Label
var _at := 0.0  ## how far the bar is, 0..1
var _from := 0.0
var _to := 1.0


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var back := ColorRect.new()
	back.color = Color("#0f0c0a")
	_fill(back)
	if ResourceLoader.exists(ART):  # the game's own evening sea, darkened toward the bar
		var art := TextureRect.new()
		art.texture = load(ART)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_fill(art)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(0.035, 0.028, 0.022, 0.55), Color(0.035, 0.028, 0.022, 0.3), Color(0.035, 0.028, 0.022, 0.94)])
	var shade := GradientTexture2D.new()
	shade.gradient = g
	shade.fill_to = Vector2(0, 1)
	var dim := TextureRect.new()
	dim.texture = shade
	dim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fill(dim)
	var box := VBoxContainer.new()
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.anchor_top = 1.0
	box.anchor_bottom = 1.0
	box.offset_left = -420
	box.offset_right = 420
	box.offset_top = -420
	box.offset_bottom = -56
	box.alignment = BoxContainer.ALIGNMENT_END
	box.add_theme_constant_override("separation", 14)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(box)
	var title := Label.new()
	title.text = "Dead Reckoning"
	title.uppercase = true
	title.theme_type_variation = "Title"
	title.add_theme_font_size_override("font_size", 60)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 25)
	box.add_child(_label)
	_bar = Control.new()
	_bar.custom_minimum_size = Vector2(0, 44)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.draw.connect(_draw_bar)
	box.add_child(_bar)
	_percent = Label.new()
	_percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_percent.theme_type_variation = "Heading"
	box.add_child(_percent)
	visible = false


func _fill(c: Control) -> void:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(c)


## A thin line that fills with light, a brighter point where it is.
func _draw_bar() -> void:
	var y := _bar.size.y / 2.0
	var r := Rect2(40.0, y - 2.0, _bar.size.x - 80.0, 4.0)
	_bar.draw_rect(r, Color(1, 1, 1, 0.13))
	var x := r.position.x + r.size.x * _at
	if x > r.position.x + 1.0:
		_band(r.position.x, x, r.position.y, r.end.y, UiTheme.BRASS, UiTheme.BRASS_LIGHT)
		UiTheme.diamond(_bar, Vector2(x, y), 7.0, UiTheme.BRASS_LIGHT, UiTheme.LEATHER)


## From `top` on the left to `bottom` on the right.
func _band(x0: float, x1: float, y0: float, y1: float, top: Color, bottom: Color) -> void:
	_bar.draw_primitive(PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]), PackedColorArray([top, bottom, bottom, top]), PackedVector2Array())


## The stretch of the bar the next job's own 0..1 fills.
func span(from: float, to: float) -> void:
	_from = from
	_to = to


## How far the bar is now (0..1).
func at() -> float:
	return _at


## Show the screen (if hidden) with this step's text and how far along the job is.
func step(text: String, share: float) -> void:
	if get_tree().root.theme:
		_root.theme = get_tree().root.theme
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE  # the player grabs the mouse as it is built: give it back
	_label.text = tr(text)
	_at = maxf(_at, lerpf(_from, _to, clampf(share, 0.0, 1.0)))
	_percent.text = "%d %%" % floori(_at * 100.0)
	_bar.queue_redraw()
	if OS.get_environment("DR_LOAD_LOG") != "":  # (to time the steps and give each its true share)
		print("LOAD %d %.3f %s" % [Time.get_ticks_msec(), _at, text])
	if DisplayServer.get_name() != "headless":
		RenderingServer.force_draw()  # building blocks the frame loop: draw this one now


func done() -> void:
	if get_tree().get_first_node_in_group("warming") != null:
		return  # the graphics are still being prepared: the screen stays
	visible = false
	_at = 0.0
	span(0.0, 1.0)
	var p := get_tree().get_first_node_in_group("player")
	if p != null and not get_tree().paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED  # into the game: the mouse steers the camera again
