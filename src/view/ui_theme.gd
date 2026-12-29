extends RefCounted
## The game's one look for every menu, panel and HUD (set on the root window in settings.gd, so all UI gets it).
## Readable text, clear focus for keyboard/controller. Tune colours here.

## Design (developer, 2026-12-26: "make the UI specialised baroque art, not that weird thing it is now"): a gilded cabinet
## of about 1700. Carved gold frames with acanthus, scrolls and shells (gilt.gd; made by tools/ui/baroque.py) round wine-red
## silk damask or ebony, ivory text, light falling as from a candle. The carving belongs to the big things (pages, crests,
## medallions, grand buttons); small things (fields, cards, rows) are plain ebony with a hairline of gold, so text stays easy
## to read. Crimson Pro throughout (SIL OFL): an old-style letter, wide capitals for titles.
const Gilt := preload("res://src/view/gilt.gd")
const PARCH := Color("#f4e8cf")  ## ivory: text and light things on the dark fields
const PARCH_DARK := Color("#d8c39a")
const INK := Color("#f4e8cf")  ## the colour of text on a page
const LEATHER := Color("#160d0a")  ## ebony
const BRASS := Color("#b07f36")
const BRASS_LIGHT := Color("#f3cf85")
const RUST := Color("#f3cf85")  ## titles
const WINE := Color("#3f1217")
const TEXT := Color("#f4e8cf")
const DIM := Color("#e0cca4")


## Ebony with a hairline of gold: cards, fields, small buttons.
static func _box(fill: Color, edge: Color, width: int, radius: int, pad: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	return s


## The great page: wine-red damask in the carved frame.
static func page(pad: Variant = Vector2(58, 50)) -> StyleBox:
	return Gilt.make({"frame": "page", "scale": 0.42, "fill": WINE, "silk": 0.16, "shade": 0.72, "inset": 12.0}, pad)


## Ebony in the small frame (dialogs, the talk box, pop-ups).
static func slim(alpha: float = 0.94, pad: Variant = Vector2(26, 20)) -> StyleBox:
	return Gilt.make({"frame": "slim", "scale": 0.42, "fill": Color(LEATHER, alpha), "shade": 0.4, "inset": 5.0}, pad)


## A grand button: a leaf at each end.
static func plate(fill: Color, light: Color = Color.WHITE) -> StyleBox:
	return Gilt.make({"frame": "plate", "fill": fill, "silk": 0.10, "shade": 0.35, "inset": 3.0, "light": light}, Vector2(64, 10))


static func _font(path: String, weight: int = 0) -> Font:
	var f := load(path) as Font
	if weight == 0 or f == null:
		return f
	var v := FontVariation.new()
	v.base_font = f
	v.variation_opentype = {"wght": weight}
	return v


static func title_font() -> Font:
	var v := FontVariation.new()
	v.base_font = load("res://assets/fonts/CrimsonPro.ttf")
	v.variation_opentype = {"wght": 640}
	v.spacing_glyph = 2
	return v


## A soft dark field that fades out to both sides: text over the world, without a box.
static func veil() -> StyleBoxTexture:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.16, 0.84, 1.0])
	g.colors = PackedColorArray([Color(LEATHER, 0.0), Color(LEATHER, 0.78), Color(LEATHER, 0.78), Color(LEATHER, 0.0)])
	var x := GradientTexture2D.new()
	x.gradient = g
	x.width = 256
	x.height = 4
	var s := StyleBoxTexture.new()
	s.texture = x
	s.content_margin_left = 46
	s.content_margin_right = 46
	s.content_margin_top = 5
	s.content_margin_bottom = 6
	return s


static func _knob() -> Texture2D:
	var im := Gilt.tex("knob").get_image()
	im.decompress()
	im.resize(30, 30, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(im)


## A tick box: a gold-edged square; on = filled with gold and ticked.
static func _tick(on: bool) -> Texture2D:
	const N := 26
	var im := Image.create_empty(N, N, false, Image.FORMAT_RGBA8)
	for y in N:
		for x in N:
			var edge := mini(mini(x, y), mini(N - 1 - x, N - 1 - y))
			var col := BRASS_LIGHT if edge < 2 else (Color("#c9943f") if on else Color("#120a08"))
			if on and edge >= 2:
				var p := Vector2(x, y)
				var d := minf(p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(6, 13), Vector2(11, 18))),
					p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(11, 18), Vector2(20, 8))))
				col = col.lerp(Color("#1b0d08"), clampf(2.4 - d, 0.0, 1.0))
			im.set_pixel(x, y, col)
	return ImageTexture.create_from_image(im)


static func make() -> Theme:
	var t := Theme.new()
	t.default_font = _font("res://assets/fonts/CrimsonPro.ttf", 500)
	t.default_font_size = 23
	var title_font := title_font()
	# Pages.
	var page := page()
	t.set_stylebox("panel", "PanelContainer", page)
	t.set_stylebox("panel", "Panel", page)
	t.set_stylebox("panel", "AcceptDialog", slim(0.98))
	t.set_stylebox("embedded_border", "Window", slim(0.98))
	t.set_stylebox("panel", "PopupMenu", _box(Color("#1d120e"), BRASS, 1, 2, 8))
	t.set_stylebox("hover", "PopupMenu", _box(Color("#5a1b22"), Color(0, 0, 0, 0), 0, 0, 4))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", BRASS_LIGHT)
	t.set_constant("v_separation", "PopupMenu", 8)
	t.set_stylebox("panel", "TooltipPanel", _box(Color("#1d120e"), BRASS, 1, 2, 8))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_type_variation("Card", "PanelContainer")  # a plain part of a page
	t.set_stylebox("panel", "Card", _box(Color(LEATHER, 0.62), Color(BRASS, 0.55), 1, 2, 14))
	t.set_type_variation("Slim", "PanelContainer")
	t.set_stylebox("panel", "Slim", slim())
	t.set_color("font_color", "Label", INK)
	t.set_constant("outline_size", "Label", 0)
	t.set_color("title_color", "Window", INK)
	t.set_color("default_color", "RichTextLabel", INK)  # the talk box scrolls (2026-12-13)
	# Scroll bars (2026-12-13, developer: "more scroll bars in everything"): a dark leather track and a brass grip,
	# wide enough to see and to grab with the mouse.
	for bar: String in ["VScrollBar", "HScrollBar"]:
		var track := _box(Color(LEATHER, 0.45), Color(BRASS, 0.5), 1, 6, 0)
		var grip := _box(BRASS, Color("#7a5a2a"), 1, 6, 0)
		var grip_hot := _box(BRASS_LIGHT, BRASS, 1, 6, 0)
		if bar == "VScrollBar":
			track.content_margin_left = 6
			track.content_margin_right = 6
		else:
			track.content_margin_top = 6
			track.content_margin_bottom = 6
		t.set_stylebox("scroll", bar, track)
		t.set_stylebox("scroll_focus", bar, track)
		t.set_stylebox("grabber", bar, grip)
		t.set_stylebox("grabber_highlight", bar, grip_hot)
		t.set_stylebox("grabber_pressed", bar, grip_hot)
	var line := StyleBoxLine.new()
	line.color = BRASS
	line.thickness = 2
	t.set_stylebox("separator", "HSeparator", line)
	var post := StyleBoxLine.new()
	post.color = Color(BRASS, 0.6)
	post.thickness = 1
	post.vertical = true
	t.set_stylebox("separator", "VSeparator", post)
	# Sliders: a gold line and a carved knob.
	var groove := _box(Color(LEATHER, 0.9), Color(BRASS, 0.7), 1, 3, 0)
	groove.content_margin_top = 4
	groove.content_margin_bottom = 4
	var run := _box(BRASS, Color(BRASS_LIGHT, 0.6), 1, 3, 0)
	run.content_margin_top = 4
	run.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", groove)
	t.set_stylebox("grabber_area", "HSlider", run)
	t.set_stylebox("grabber_area_highlight", "HSlider", run)
	for state: String in ["grabber", "grabber_highlight", "grabber_disabled"]:
		t.set_icon(state, "HSlider", _knob())
	# Titles (menu headings).
	t.set_type_variation("Title", "Label")
	t.set_font("font", "Title", title_font)
	t.set_font_size("font_size", "Title", 42)
	t.set_color("font_color", "Title", RUST)
	t.set_color("font_shadow_color", "Title", Color(0, 0, 0, 0.75))
	t.set_constant("shadow_offset_x", "Title", 0)
	t.set_constant("shadow_offset_y", "Title", 3)
	t.set_constant("shadow_outline_size", "Title", 5)
	t.set_type_variation("Heading", "Label")
	t.set_font("font", "Heading", title_font)
	t.set_font_size("font_size", "Heading", 27)
	t.set_color("font_color", "Heading", RUST)
	# Buttons. The usual one: ebony and a hairline. "Plate": the grand one with carved ends.
	t.set_font_size("font_size", "Button", 23)
	t.set_font("font", "Button", _font("res://assets/fonts/CrimsonPro.ttf", 600))
	var usual := {"normal": [Color("#1d120e"), Color(BRASS, 0.75), 1], "hover": [Color("#4a161c"), BRASS_LIGHT, 1], "pressed": [Color("#6a2028"), BRASS_LIGHT, 2], "disabled": [Color(0.09, 0.055, 0.045, 0.6), Color(BRASS, 0.3), 1]}
	for state: String in usual:
		var b := _box(usual[state][0], usual[state][1], usual[state][2], 2, 8)
		b.content_margin_left = 16
		b.content_margin_right = 16
		t.set_stylebox(state, "Button", b)
	t.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), BRASS_LIGHT, 2, 2, 8))
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", BRASS_LIGHT)
	t.set_color("font_focus_color", "Button", BRASS_LIGHT)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(DIM, 0.55))
	# A line you click in the talk box and at a trader's (2026-12-29: no more numbers); "RowOn" = the one chosen.
	for row: String in ["Row", "RowOn"]:
		t.set_type_variation(row, "Button")
		t.set_font_size("font_size", row, 22)
		for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
			var lit: bool = row == "RowOn" or state in ["hover", "pressed"]
			var face := _box(Color("#4a161c") if lit else Color(LEATHER, 0.55), BRASS_LIGHT if lit else Color(BRASS, 0.45), 1, 2, 5)
			face.content_margin_left = 14
			face.content_margin_right = 14
			t.set_stylebox(state, row, face)
		t.set_color("font_color", row, BRASS_LIGHT if row == "RowOn" else TEXT)
	t.set_type_variation("Plate", "Button")
	t.set_font("font", "Plate", title_font)
	t.set_font_size("font_size", "Plate", 27)
	t.set_stylebox("normal", "Plate", plate(Color("#230f10")))
	t.set_stylebox("hover", "Plate", plate(Color("#5e1c23"), Color(1.18, 1.14, 1.05)))
	t.set_stylebox("pressed", "Plate", plate(Color("#7a2630"), Color(1.25, 1.2, 1.1)))
	t.set_stylebox("disabled", "Plate", plate(Color("#1a1210"), Color(0.5, 0.48, 0.45)))
	t.set_stylebox("focus", "Plate", plate(Color(0, 0, 0, 0), Color(1.22, 1.18, 1.08)))
	# The rail of a game menu: words, the open one in gold beside a leaf (pause_menu.gd draws the leaf).
	for variation: String in ["TabButton", "TabActive"]:
		t.set_type_variation(variation, "Button")
		t.set_font("font", variation, title_font)
		t.set_font_size("font_size", variation, 27)
		var on := variation == "TabActive"
		for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
			var box := _box(Color(0.42, 0.10, 0.13, 0.55) if on else (Color(1, 0.85, 0.55, 0.08) if state == "hover" else Color(0, 0, 0, 0)), Color(BRASS_LIGHT, 0.9) if on else Color(0, 0, 0, 0), 0, 0, 7)
			box.border_width_bottom = 2 if on else 0
			box.content_margin_left = 14
			box.content_margin_right = 14
			t.set_stylebox(state, variation, box)
		for color_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			t.set_color(color_name, variation, BRASS_LIGHT if on or color_name == "font_hover_color" else DIM)
	t.set_stylebox("normal", "LineEdit", _box(Color("#120a08"), Color(BRASS, 0.8), 1, 2, 8))
	t.set_stylebox("focus", "LineEdit", _box(Color("#120a08"), BRASS_LIGHT, 2, 2, 8))
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("caret_color", "LineEdit", RUST)
	t.set_stylebox("background", "ProgressBar", _box(LEATHER, BRASS, 2, 3, 0))
	t.set_stylebox("fill", "ProgressBar", _box(Color("#c9943f"), BRASS_LIGHT, 1, 2, 0))
	# A key of the keyboard, as a cap (the Controls page).
	t.set_type_variation("KeyCap", "Label")
	var cap := _box(Color("#24150f"), BRASS, 1, 6, 3)
	cap.border_width_bottom = 3
	cap.content_margin_left = 12
	cap.content_margin_right = 12
	t.set_stylebox("normal", "KeyCap", cap)
	t.set_color("font_color", "KeyCap", BRASS_LIGHT)
	t.set_font_size("font_size", "KeyCap", 21)
	# Tick boxes (2026-12-28: the engine's own were small grey squares; on and off looked alike).
	for kind: String in ["CheckBox", "CheckButton"]:
		for state: String in ["checked", "checked_disabled"]:
			t.set_icon(state, kind, _tick(true))
		for state: String in ["unchecked", "unchecked_disabled"]:
			t.set_icon(state, kind, _tick(false))
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var row := _box(Color(1, 0.85, 0.55, 0.10) if state.begins_with("hover") else Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 3, 4)
			t.set_stylebox(state, kind, row)
		t.set_stylebox("focus", kind, _box(Color(0, 0, 0, 0), BRASS_LIGHT, 1, 3, 4))
		t.set_color("font_color", kind, DIM)
		t.set_color("font_pressed_color", kind, TEXT)
		t.set_color("font_hover_color", kind, BRASS_LIGHT)
		t.set_color("font_hover_pressed_color", kind, BRASS_LIGHT)
		t.set_constant("h_separation", kind, 10)
	# On the 3D world: text on a soft dark veil.
	t.set_type_variation("HudPanel", "Label")
	t.set_stylebox("normal", "HudPanel", veil())
	t.set_font_size("font_size", "HudPanel", 19)
	t.set_color("font_color", "HudPanel", TEXT)
	t.set_color("font_outline_color", "HudPanel", Color(0, 0, 0, 0.6))
	t.set_constant("outline_size", "HudPanel", 2)
	t.set_type_variation("BarText", "Label")
	t.set_font_size("font_size", "BarText", 15)
	t.set_color("font_color", "BarText", Color.WHITE)
	t.set_color("font_outline_color", "BarText", Color(0, 0, 0, 0.9))
	t.set_constant("outline_size", "BarText", 4)
	t.set_type_variation("Tag", "Label")  # small muted line inside a page
	t.set_color("font_color", "Tag", DIM)
	t.set_font_size("font_size", "Tag", 20)
	t.set_type_variation("CornerTag", "Label")  # version tag over the world
	t.set_color("font_color", "CornerTag", TEXT)
	t.set_color("font_outline_color", "CornerTag", Color(0, 0, 0, 0.8))
	t.set_constant("outline_size", "CornerTag", 4)
	t.set_font_size("font_size", "CornerTag", 15)
	return t


## A gold ornament of gilt.gd's, `w` wide, its middle at `at` (dividers, crests, leaves).
static func ornament(ci: CanvasItem, name: String, at: Vector2, w: float, tint: Color = Color.WHITE, flip: bool = false) -> void:
	var t: Texture2D = Gilt.tex(name)
	var size := Vector2(w, w * t.get_height() / t.get_width())
	ci.draw_texture_rect(t, Rect2(at - size / 2.0, Vector2(-size.x if flip else size.x, size.y)), false, tint)


## A small diamond stud.
static func diamond(ci: CanvasItem, c: Vector2, r: float, fill: Color = BRASS_LIGHT, edge: Color = INK) -> void:
	for k in 2:  # (four-cornered primitives: they are drawn together, polygons one by one)
		var w := r + (1.1 if k == 0 else -1.1)
		ci.draw_primitive(PackedVector2Array([c + Vector2(0, -w), c + Vector2(w, 0), c + Vector2(0, w), c + Vector2(-w, 0)]), PackedColorArray([edge if k == 0 else fill]), PackedVector2Array())


## "Dead Reckoning  alpha 0.5.0" from project.godot (shown in menus and the HUD corner).
static func version() -> String:
	return "%s  ·  %s" % [ProjectSettings.get_setting("application/config/name", ""), ProjectSettings.get_setting("application/config/version", "")]


## A small version tag in the bottom-right corner of `parent` (alpha builds say what they are).
static func tag(parent: Node) -> Label:
	var l := Label.new()
	l.name = "VersionTag"
	l.add_to_group("version_tag")  # (hidden while the chart or a menu is up)
	l.theme_type_variation = "CornerTag"
	l.theme = parent.get_tree().root.theme  # CanvasLayers pass no theme down
	l.text = version() + "  ·  " + parent.tr("ALPHA: things will change")
	l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	l.grow_vertical = Control.GROW_DIRECTION_BEGIN
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l
