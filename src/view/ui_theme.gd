extends RefCounted
## The game's one look for every menu, panel and HUD (set on the root window in settings.gd, so all UI gets it).
## Dark sea-blue panels with a brass edge, readable text, clear focus for keyboard/controller. Tune colours here.

## Design (developer: "not that old dark-blue look", 2026-12-04): a ship's log. Parchment pages with ink text and brass
## edges for everything you read (menus, dialogue, bag, quests); dark leather strips for what sits on the 3D world (HUD text,
## bars, corner tag). Pirata One (titles, buttons) + Crimson Pro (text), both SIL OFL, in assets/fonts.
const PARCH := Color("#e8dbbb")
const PARCH_DARK := Color("#d6c59a")
const INK := Color("#2b1d12")
const LEATHER := Color("#2a1c12")
const BRASS := Color("#b8893b")
const BRASS_LIGHT := Color("#f0d68a")
const RUST := Color("#8a3b1e")
const TEXT := Color("#f1e6c8")  ## light text on leather
const DIM := Color("#b9a98a")


static func _box(fill: Color, edge: Color, width: int, radius: int, pad: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	s.shadow_color = Color(0, 0, 0, 0.4)
	s.shadow_size = 8
	return s


static func _font(path: String, weight: int = 0) -> Font:
	var f := load(path) as Font
	if weight == 0 or f == null:
		return f
	var v := FontVariation.new()
	v.base_font = f
	v.variation_opentype = {"wght": weight}
	return v


static func make() -> Theme:
	var t := Theme.new()
	t.default_font = _font("res://assets/fonts/CrimsonPro.ttf", 500)
	t.default_font_size = 21
	var title_font := _font("res://assets/fonts/PirataOne-Regular.ttf")
	# Pages.
	var page := _box(PARCH, BRASS, 3, 3, 22)
	t.set_stylebox("panel", "PanelContainer", page)
	t.set_stylebox("panel", "Panel", page)
	t.set_stylebox("panel", "AcceptDialog", page)
	t.set_stylebox("embedded_border", "Window", page)
	t.set_color("font_color", "Label", INK)
	t.set_constant("outline_size", "Label", 0)
	t.set_color("title_color", "Window", INK)
	var line := StyleBoxLine.new()
	line.color = BRASS
	line.thickness = 2
	t.set_stylebox("separator", "HSeparator", line)
	# Titles (menu headings).
	t.set_type_variation("Title", "Label")
	t.set_font("font", "Title", title_font)
	t.set_font_size("font_size", "Title", 40)
	t.set_color("font_color", "Title", RUST)
	# Buttons: leather with a brass edge, parchment text.
	t.set_font("font", "Button", title_font)
	t.set_font_size("font_size", "Button", 24)
	t.set_stylebox("normal", "Button", _box(Color("#4a3322"), Color("#7a5a2a"), 2, 3, 10))
	t.set_stylebox("hover", "Button", _box(Color("#6a4a30"), BRASS_LIGHT, 2, 3, 10))
	t.set_stylebox("pressed", "Button", _box(RUST, BRASS_LIGHT, 2, 3, 10))
	t.set_stylebox("disabled", "Button", _box(Color("#4a3322a0"), Color("#7a5a2a80"), 1, 3, 10))
	t.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), BRASS_LIGHT, 3, 3, 10))
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", BRASS_LIGHT)
	t.set_color("font_focus_color", "Button", BRASS_LIGHT)
	t.set_color("font_disabled_color", "Button", DIM)
	t.set_stylebox("normal", "LineEdit", _box(PARCH_DARK, Color("#7a5a2a"), 1, 2, 8))
	t.set_stylebox("focus", "LineEdit", _box(PARCH_DARK, BRASS, 2, 2, 8))
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("caret_color", "LineEdit", RUST)
	t.set_stylebox("background", "ProgressBar", _box(LEATHER, BRASS, 2, 3, 0))
	# Game menu tabs: ink on parchment, a brass underline; the open page is rust with a thick underline.
	for variation: String in ["TabButton", "TabActive"]:
		t.set_type_variation(variation, "Button")
		t.set_font_size("font_size", variation, 28)
		var under := StyleBoxFlat.new()
		under.bg_color = Color(0, 0, 0, 0)
		under.border_color = RUST if variation == "TabActive" else Color(0, 0, 0, 0)
		under.border_width_bottom = 4
		under.set_content_margin_all(8)
		for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
			var box: StyleBoxFlat = under.duplicate()
			if state == "hover" and variation == "TabButton":
				box.border_color = BRASS
			t.set_stylebox(state, variation, box)
		for color_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			t.set_color(color_name, variation, RUST if variation == "TabActive" else INK)
	# On the 3D world: leather strips, light text.
	t.set_type_variation("HudPanel", "Label")
	t.set_stylebox("normal", "HudPanel", _box(Color(LEATHER, 0.82), Color(BRASS, 0.7), 2, 3, 12))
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
	t.set_color("font_color", "Tag", Color("#6b5538"))
	t.set_font_size("font_size", "Tag", 18)
	t.set_type_variation("CornerTag", "Label")  # version tag over the world
	t.set_color("font_color", "CornerTag", TEXT)
	t.set_color("font_outline_color", "CornerTag", Color(0, 0, 0, 0.8))
	t.set_constant("outline_size", "CornerTag", 4)
	t.set_font_size("font_size", "CornerTag", 15)
	return t


## A baroque scroll (a spiral that tightens) growing from `p` sideways (`dir` +1 right, -1 left), curling up (`up`) or down.
## The one ornament of the HUD (bar ends, banner ends, talk box corners): minimalist baroque.
static func curl(ci: CanvasItem, p: Vector2, dir: float, r: float, color: Color = BRASS, width: float = 2.0, up: bool = true) -> void:
	var c := p + Vector2(dir * r, 0)
	var pts := PackedVector2Array()
	for i in 22:
		var a := PI + i * 0.3
		var v := Vector2(cos(a), sin(a) * (1.0 if up else -1.0)) * r * (1.0 - i / 30.0)
		pts.append(c + Vector2(v.x * dir, v.y))
	ci.draw_polyline(pts, color, width, true)
	ci.draw_circle(pts[-1], width * 0.9, color)


## A small diamond stud.
static func diamond(ci: CanvasItem, c: Vector2, r: float, fill: Color = BRASS_LIGHT, edge: Color = INK) -> void:
	var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
	ci.draw_colored_polygon(pts, fill)
	pts.append(pts[0])
	ci.draw_polyline(pts, edge, 1.5)


## "Dead Reckoning  alpha 0.5.0" from project.godot (shown in menus and the HUD corner).
static func version() -> String:
	return "%s  ·  %s" % [ProjectSettings.get_setting("application/config/name", ""), ProjectSettings.get_setting("application/config/version", "")]


## A small version tag in the bottom-right corner of `parent` (alpha builds say what they are).
static func tag(parent: Node) -> Label:
	var l := Label.new()
	l.name = "VersionTag"
	l.theme_type_variation = "CornerTag"
	l.theme = parent.get_tree().root.theme  # CanvasLayers pass no theme down
	l.text = version() + "  ·  " + parent.tr("ALPHA: things will change")
	l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	l.grow_vertical = Control.GROW_DIRECTION_BEGIN
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l
