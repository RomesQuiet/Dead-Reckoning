extends CanvasLayer
## Loading screen (autoload "Loading"): shown while a world is built. Building is one long blocking call, so each
## step forces one frame to be drawn (RenderingServer.force_draw) to keep the screen moving.
## World building calls step("text", share 0..1); done() hides it.

var _bar: ProgressBar
var _label: Label


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	var bg := ColorRect.new()
	bg.color = Color("#1a0a0b")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.custom_minimum_size = Vector2(520, 0)
	box.position = Vector2(-260, -190)
	box.add_theme_constant_override("separation", 14)
	bg.draw.connect(func() -> void:  # silk behind it all, lit in the middle
		var page: StyleBox = preload("res://src/view/ui_theme.gd").page()
		page.scale = 0.5
		page.shade = 0.9
		page.silk = 0.13
		page.paint(bg.get_canvas_item(), Rect2(Vector2(14, 14), bg.size - Vector2(28, 28))))
	bg.add_child(box)
	var crest := TextureRect.new()
	crest.texture = preload("res://src/view/gilt.gd").tex("crest")
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest.custom_minimum_size = Vector2(520, 150)
	crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(crest)
	var title := Label.new()
	title.text = "Dead Reckoning"
	title.uppercase = true
	title.theme_type_variation = "Title"
	title.add_theme_font_size_override("font_size", 56)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_color_override("font_color", Color(0.9, 0.85, 0.72))
	box.add_child(_label)
	_bar = ProgressBar.new()
	_bar.max_value = 1.0
	_bar.show_percentage = false
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.custom_minimum_size = Vector2(520, 14)
	box.add_child(_bar)
	visible = false


## Show the screen (if hidden) with this step's text and how far along the whole build is.
func step(text: String, share: float) -> void:
	if get_tree().root.theme:
		for c: Node in get_children():
			(c as Control).theme = get_tree().root.theme
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE  # the player grabs the mouse as it is built: give it back
	_label.text = tr(text)
	_bar.value = clampf(share, 0.0, 1.0)
	if DisplayServer.get_name() != "headless":
		RenderingServer.force_draw()  # building blocks the frame loop: draw this one now


func done() -> void:
	visible = false
	var p := get_tree().get_first_node_in_group("player")
	if p != null and not get_tree().paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED  # into the game: the mouse steers the camera again
