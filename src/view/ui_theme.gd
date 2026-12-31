extends RefCounted
## The game's one look for every menu, panel and HUD (set on the root window in settings.gd, so all UI gets it).
## Readable text, clear focus for keyboard/controller. Tune colours here.

## Design (2026-12-31, developer: "the baroque art is way too baroque... the same style, but some transparency and
## gradients, almost everything the same colour, with some few decorations"): ONE dark colour, see-through, that thins out
## across each field; ivory text; one gold, kept for what is chosen, for titles and for hairlines that fade at their ends.
## Decoration: a small divider under a page's title, strokes at a page's corners, a stud. Nothing else is carved.
## Crimson Pro throughout (SIL OFL): an old-style letter, wide capitals for titles.
const Gilt := preload("res://src/view/gilt.gd")
const PARCH := Color("#f1e9da")  ## ivory: text and light things on the dark fields
const PARCH_DARK := Color("#d8c39a")
const INK := Color("#f1e9da")  ## the colour of text on a page
const LEATHER := Color("#120e0b")  ## the one dark colour
const BRASS := Color("#9c8156")  ## hairlines, quiet marks
const BRASS_LIGHT := Color("#e6c88c")  ## the gold: what is chosen
const RUST := Color("#e6c88c")  ## titles
const CHOSEN := Color("#e6c88c", 0.20)  ## a chosen thing: the gold, thin, running out to the right
const TEXT := Color("#f1e9da")
const DIM := Color("#c3b8a3")


## Ebony with a hairline of gold: cards, fields, small buttons.
static func _box(fill: Color, edge: Color, width: int, radius: int, pad: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	return s


## The great page: the dark colour, thinning downward, strokes at its corners.
static func page(pad: Variant = Vector2(48, 36)) -> StyleBox:
	return Gilt.make({"fill": Color(LEATHER, 0.86), "fade": 0.62, "line": Color(BRASS_LIGHT, 0.42), "corners": 26.0}, pad)


## A smaller field (dialogs, the talk box, pop-ups).
static func slim(alpha: float = 0.9, pad: Variant = Vector2(24, 18)) -> StyleBox:
	return Gilt.make({"fill": Color(LEATHER, alpha), "fade": 0.82, "line": Color(BRASS_LIGHT, 0.4)}, pad)


## A row or button that runs out to the right; `on` = it is the chosen one.
static func strip(on: bool, alpha: float = 0.055, pad: Variant = Vector2(16, 8)) -> StyleBox:
	return Gilt.make({"fill": CHOSEN if on else Color(TEXT, alpha), "fade": 0.1 if on else 0.35, "across": true, "frame": false,
		"line": Color(BRASS_LIGHT, 0.55 if on else 0.14), "bar": 3.0 if on else 0.0}, pad)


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


## The slider's grip: a small gold diamond.
static func _knob() -> Texture2D:
	const N := 24
	var im := Image.create_empty(N, N, false, Image.FORMAT_RGBA8)
	for y in N:
		for x in N:
			im.set_pixel(x, y, Color(BRASS_LIGHT, clampf(10.5 - absf(x - 11.5) - absf(y - 11.5), 0.0, 1.0)))
	return ImageTexture.create_from_image(im)


## A tick box: a gold-edged square; on = filled with gold and ticked.
static func _tick(on: bool) -> Texture2D:
	const N := 26
	var im := Image.create_empty(N, N, false, Image.FORMAT_RGBA8)
	for y in N:
		for x in N:
			var edge := mini(mini(x, y), mini(N - 1 - x, N - 1 - y))
			var col := BRASS_LIGHT if edge < 2 else (BRASS_LIGHT if on else LEATHER)
			if on and edge >= 2:
				var p := Vector2(x, y)
				var d := minf(p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(6, 13), Vector2(11, 18))),
					p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(11, 18), Vector2(20, 8))))
				col = col.lerp(LEATHER, clampf(2.4 - d, 0.0, 1.0))
			im.set_pixel(x, y, col)
	return ImageTexture.create_from_image(im)


## Under an open tab: light that rises from its line and is gone at both ends.
static func _tab_light(on: bool) -> StyleBoxTexture:
	const W := 128
	const H := 32
	var im := Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	for y in H:
		for x in W:
			var side := smoothstep(1.0, 0.2, absf(x - W / 2.0) / (W / 2.0))
			var glow := 0.24 * pow(float(y) / H, 2.0) if y < H - 2 else 1.0
			im.set_pixel(x, y, Color(BRASS_LIGHT, side * glow * (1.0 if on else 0.4)))
	var s := StyleBoxTexture.new()
	s.texture = ImageTexture.create_from_image(im)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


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
	t.set_stylebox("panel", "PopupMenu", _box(Color(LEATHER, 0.97), Color(BRASS, 0.7), 1, 0, 8))
	t.set_stylebox("hover", "PopupMenu", _box(CHOSEN, Color(0, 0, 0, 0), 0, 0, 4))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", BRASS_LIGHT)
	t.set_constant("v_separation", "PopupMenu", 8)
	t.set_stylebox("panel", "TooltipPanel", _box(Color(LEATHER, 0.97), Color(BRASS, 0.7), 1, 0, 8))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_type_variation("Card", "PanelContainer")  # a plain part of a page
	t.set_stylebox("panel", "Card", Gilt.make({"fill": Color(TEXT, 0.05), "fade": 0.25, "line": Color(BRASS_LIGHT, 0.22), "frame": false}, 16.0))
	t.set_type_variation("Slim", "PanelContainer")
	t.set_stylebox("panel", "Slim", slim())
	t.set_color("font_color", "Label", INK)
	t.set_constant("outline_size", "Label", 0)
	t.set_color("title_color", "Window", INK)
	t.set_color("default_color", "RichTextLabel", INK)  # the talk box scrolls (2026-12-13)
	# Scroll bars (2026-12-13, developer: "more scroll bars in everything"): a dark leather track and a brass grip,
	# wide enough to see and to grab with the mouse.
	for bar: String in ["VScrollBar", "HScrollBar"]:
		var track := _box(Color(TEXT, 0.05), Color(0, 0, 0, 0), 0, 3, 0)
		var grip := _box(Color(BRASS, 0.75), Color(0, 0, 0, 0), 0, 3, 0)
		var grip_hot := _box(BRASS_LIGHT, Color(0, 0, 0, 0), 0, 3, 0)
		if bar == "VScrollBar":
			track.content_margin_left = 4
			track.content_margin_right = 4
		else:
			track.content_margin_top = 4
			track.content_margin_bottom = 4
		t.set_stylebox("scroll", bar, track)
		t.set_stylebox("scroll_focus", bar, track)
		t.set_stylebox("grabber", bar, grip)
		t.set_stylebox("grabber_highlight", bar, grip_hot)
		t.set_stylebox("grabber_pressed", bar, grip_hot)
	var line := StyleBoxLine.new()
	line.color = Color(BRASS_LIGHT, 0.3)
	line.thickness = 1
	t.set_stylebox("separator", "HSeparator", line)
	var post := StyleBoxLine.new()
	post.color = Color(BRASS_LIGHT, 0.22)
	post.thickness = 1
	post.vertical = true
	t.set_stylebox("separator", "VSeparator", post)
	# Sliders: a gold line and a carved knob.
	var groove := _box(Color(TEXT, 0.12), Color(0, 0, 0, 0), 0, 2, 0)
	groove.content_margin_top = 2
	groove.content_margin_bottom = 2
	var run := _box(Color(BRASS_LIGHT, 0.85), Color(0, 0, 0, 0), 0, 2, 0)
	run.content_margin_top = 2
	run.content_margin_bottom = 2
	t.set_stylebox("slider", "HSlider", groove)
	t.set_stylebox("grabber_area", "HSlider", run)
	t.set_stylebox("grabber_area_highlight", "HSlider", run)
	for state: String in ["grabber", "grabber_highlight", "grabber_disabled"]:
		t.set_icon(state, "HSlider", _knob())
	# Titles (menu headings).
	t.set_type_variation("Title", "Label")
	t.set_font("font", "Title", title_font)
	t.set_font_size("font_size", "Title", 38)
	t.set_color("font_color", "Title", RUST)
	t.set_color("font_shadow_color", "Title", Color(0, 0, 0, 0.5))
	t.set_constant("shadow_offset_x", "Title", 0)
	t.set_constant("shadow_offset_y", "Title", 2)
	t.set_constant("shadow_outline_size", "Title", 5)
	t.set_type_variation("Heading", "Label")
	t.set_font("font", "Heading", title_font)
	t.set_font_size("font_size", "Heading", 27)
	t.set_color("font_color", "Heading", RUST)
	# Buttons. The usual one: a thin field that runs out to the right; under the pointer it turns gold. "Plate": the main ones.
	t.set_font_size("font_size", "Button", 23)
	t.set_font("font", "Button", _font("res://assets/fonts/CrimsonPro.ttf", 600))
	t.set_stylebox("normal", "Button", strip(false))
	t.set_stylebox("hover", "Button", strip(true))
	t.set_stylebox("pressed", "Button", Gilt.make({"fill": Color(BRASS_LIGHT, 0.34), "fade": 0.4, "across": true, "frame": false, "line": BRASS_LIGHT, "bar": 3.0}, Vector2(16, 8)))
	t.set_stylebox("disabled", "Button", strip(false, 0.02))
	t.set_stylebox("focus", "Button", Gilt.make({"fill": Color(0, 0, 0, 0), "line": Color(BRASS_LIGHT, 0.9), "frame": false, "bar": 3.0}, Vector2(16, 8)))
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
			t.set_stylebox(state, row, strip(row == "RowOn" or state in ["hover", "pressed"], 0.055, Vector2(14, 5)))
		t.set_color("font_color", row, BRASS_LIGHT if row == "RowOn" else TEXT)
	t.set_type_variation("Plate", "Button")
	t.set_font("font", "Plate", title_font)
	t.set_font_size("font_size", "Plate", 27)
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		var lit := state in ["hover", "pressed"]
		t.set_stylebox(state, "Plate", Gilt.make({"fill": Color(BRASS_LIGHT, 0.24) if lit else (Color(0, 0, 0, 0) if state == "focus" else Color(LEATHER, 0.62)), "fade": 0.6,
			"line": Color(BRASS_LIGHT, 0.95 if lit or state == "focus" else (0.2 if state == "disabled" else 0.5)), "frame": false}, Vector2(34, 9)))
	# The tabs of a menu: words; the open one in gold over a line of light.
	for variation: String in ["TabButton", "TabActive"]:
		t.set_type_variation(variation, "Button")
		t.set_font("font", variation, title_font)
		t.set_font_size("font_size", variation, 25)
		var on := variation == "TabActive"
		for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
			var hot := on or state in ["hover", "pressed"]
			var box := Gilt.make({"fill": Color(BRASS_LIGHT, 0.0), "line": Color(0, 0, 0, 0)}, Vector2(16, 8)) if not hot else _tab_light(on)
			t.set_stylebox(state, variation, box)
		for color_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			t.set_color(color_name, variation, BRASS_LIGHT if on or color_name == "font_hover_color" else DIM)
	t.set_stylebox("normal", "LineEdit", Gilt.make({"fill": Color(LEATHER, 0.8), "fade": 0.8, "line": Color(BRASS_LIGHT, 0.45), "frame": false}, Vector2(14, 8)))
	t.set_stylebox("focus", "LineEdit", Gilt.make({"fill": Color(0, 0, 0, 0), "line": BRASS_LIGHT, "frame": false}, Vector2(14, 8)))
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("caret_color", "LineEdit", RUST)
	t.set_stylebox("background", "ProgressBar", _box(Color(TEXT, 0.12), Color(0, 0, 0, 0), 0, 2, 0))
	t.set_stylebox("fill", "ProgressBar", _box(BRASS_LIGHT, Color(0, 0, 0, 0), 0, 2, 0))
	# A key of the keyboard, as a cap (the Controls page).
	t.set_type_variation("KeyCap", "Label")
	var cap := _box(Color(TEXT, 0.07), Color(BRASS_LIGHT, 0.5), 1, 4, 3)
	cap.border_width_bottom = 2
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
			var row := _box(CHOSEN if state.begins_with("hover") else Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 3, 4)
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
