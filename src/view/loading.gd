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
	back.color = Color("#140809")
	_fill(back)
	if ResourceLoader.exists(ART):  # the game's own evening sea, darkened toward the bar
		var art := TextureRect.new()
		art.texture = load(ART)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_fill(art)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(0.02, 0.005, 0.0, 0.55), Color(0.02, 0.005, 0.0, 0.3), Color(0.02, 0.005, 0.0, 0.94)])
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
	var crest := TextureRect.new()
	crest.texture = UiTheme.Gilt.tex("crest")
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest.custom_minimum_size = Vector2(0, 140)
	crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(crest)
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


## The gold filling in a sunk trough, inside the carved bar, a notch at every tenth.
func _draw_bar() -> void:
	var r := Rect2(70.0, 9.0, _bar.size.x - 140.0, _bar.size.y - 18.0)
	_bar.draw_rect(r, Color(0.04, 0.015, 0.01, 0.95))
	var f := Rect2(r.position, Vector2(r.size.x * _at, r.size.y))
	if f.size.x >= 1.0:
		var mid := f.position.y + f.size.y * 0.38
		_band(f.position.x, f.end.x, f.position.y, mid, Color("#f9e2a4"), Color("#dfa94a"))
		_band(f.position.x, f.end.x, mid, f.end.y, Color("#dfa94a"), Color("#7d4f1c"))
		_bar.draw_rect(Rect2(f.end.x - 3.0, f.position.y, 3.0, f.size.y), Color("#fff6d8"))  # the bright edge that moves
	for k in range(1, 10):
		var x := r.position.x + r.size.x * k / 10.0
		_bar.draw_line(Vector2(x, r.position.y + 2), Vector2(x, r.end.y - 2), Color(0, 0, 0, 0.35), 1.0)
	var k2 := (r.size.y + 4.0) / 48.0  # (the carved frame's opening is 48 of its 112 px high)
	UiTheme.Gilt.make({"frame": "bar", "fill": Color(0, 0, 0, 0)}, 0.0).paint(_bar.get_canvas_item(), Rect2(r.position.x - 82.0 * k2, r.get_center().y - 56.0 * k2, r.size.x + 164.0 * k2, 112.0 * k2))


func _band(x0: float, x1: float, y0: float, y1: float, top: Color, bottom: Color) -> void:
	_bar.draw_primitive(PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]), PackedColorArray([top, top, bottom, bottom]), PackedVector2Array())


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
