extends RefCounted
## Small helpers to build menu UI in code (keeps .tscn files tiny and readable as text).

const Sfx := preload("res://src/view/sfx.gd")


const Ui := preload("res://src/view/ui_theme.gd")


## What lies behind a menu: the picture under it, out of focus and darkened (backdrop.gdshader).
static func backdrop(parent: Node) -> void:
	var r := ColorRect.new()
	r.name = "Backdrop"
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://src/view/menu/backdrop.gdshader")
	r.material = mat
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(r)


## A page in the middle of the screen under its title; returns its column.
static func panel(parent: Node, title: String) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", Ui.page(Vector2(64, 40)))
	center.add_child(box)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(440, 0)
	v.add_theme_constant_override("separation", 10)
	box.add_child(v)
	heading(v, title)
	return v


## A title in wide capitals with the one small divider under it.
static func heading(parent: Node, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.uppercase = true
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.theme_type_variation = "Title"
	parent.add_child(label)
	flourish(parent)
	return label


## The divider: small and pale, a hairline with a leaf in its middle.
static func flourish(parent: Node, width := 300.0) -> void:
	var t := TextureRect.new()
	t.texture = Ui.Gilt.tex("divider")
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(0, width / 11.0)
	t.modulate = Color(1, 1, 1, 0.6)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)


## Parts of a page come in one after another, each a moment later than the last (menus run while the world stands still).
static func arrive(parts: Array, step := 0.035) -> void:
	for i in parts.size():
		var c: CanvasItem = parts[i]
		c.modulate.a = 0.0
		var t := c.create_tween()
		t.tween_interval(minf(step * i, 0.4))
		t.tween_property(c, "modulate:a", 1.0, 0.22).set_trans(Tween.TRANS_SINE)


## How full something is: a word, a thin bar, a number. `was` marks where it stood (a comparison).
static func meter(parent: Node, text: String, share: float, value: String, was := -1.0) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var l := _tag(text)
	l.custom_minimum_size = Vector2(130, 0)
	row.add_child(l)
	var b := Control.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(80, 0)
	b.draw.connect(func() -> void:
		var y := b.size.y / 2.0
		b.draw_rect(Rect2(0, y - 2, b.size.x, 4), Color(Ui.TEXT, 0.12))
		b.draw_rect(Rect2(0, y - 2, b.size.x * clampf(share, 0.0, 1.0), 4), Ui.BRASS_LIGHT)
		if was >= 0.0:
			b.draw_rect(Rect2(b.size.x * clampf(was, 0.0, 1.0) - 1.0, y - 7, 2, 14), Ui.TEXT))
	row.add_child(b)
	var n := Label.new()
	n.text = value
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	n.custom_minimum_size = Vector2(76, 0)
	row.add_child(n)
	return row


## A plain ebony part of a page; returns its column.
static func card(parent: Node, title := "") -> VBoxContainer:
	var box := PanelContainer.new()
	box.theme_type_variation = "Card"
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	box.add_child(v)
	if title != "":
		var l := Label.new()
		l.text = title
		l.theme_type_variation = "Heading"
		v.add_child(l)
	return v


## Columns of equal width.
static func columns(parent: Node, n: int, gap := 14) -> GridContainer:
	var g := GridContainer.new()
	g.columns = n
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", gap)
	g.add_theme_constant_override("v_separation", gap)
	parent.add_child(g)
	return g


## A main button.
static func plate(parent: Node, text: String, pressed: Callable, width := 340.0) -> Button:
	var b := button(parent, text, pressed)
	b.theme_type_variation = "Plate"
	b.custom_minimum_size = Vector2(width, 54)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return b


## The first key bound to an action, as text ("Esc", "Q"...).
static func key_name(action: String) -> String:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			return OS.get_keycode_string(e.physical_keycode if e.physical_keycode != 0 else e.keycode).replace("Escape", "Esc")
	return "?"


static func button(parent: Node, text: String, pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(func() -> void: Sfx.ui(b.get_tree(), "click_001"))
	b.pressed.connect(pressed)
	parent.add_child(b)
	return b


## The Settings screen's categories (one list for the title screen and the game menu).
const GROUPS := [["interface", "Interface"], ["graphics", "Graphics"], ["audio", "Audio"], ["controls", "Controls"], ["game", "Game"]]  ## (inside a world, "world" comes first: pause_menu.gd)


## A page filling `parent` (less `side_margin` left/right, 60 top/bottom); returns its column.
static func sheet(parent: Control, side_margin: int) -> VBoxContainer:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, side_margin)
	for side: String in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 44)
	parent.add_child(margin)
	var page := PanelContainer.new()
	page.add_theme_stylebox_override("panel", Ui.page(Vector2(54, 34)))
	margin.add_child(page)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	page.add_child(col)
	return col


## A scroll area that takes the rest of `col`; returns the column inside it.
static func scroll_area(col: Control, separation: int = 12) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", separation)
	scroll.add_child(v)
	return v


## THE Settings screen (2026-12-13, developer: "make the main menu settings the same as the in-game menu settings"):
## title, category tabs (Q / E), the category's rows in a scroll area, Back. `pick(group)` reopens it on another
## category; `in_world` = a world is running (its own settings show under Game, a change asks first).
static func settings_screen(col: VBoxContainer, translate: Callable, group: String, pick: Callable, back: Callable, in_world: bool) -> void:
	heading(col, translate.call("Settings"))
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 6)
	col.add_child(bar)
	bar.add_child(_tag(key_name("tab_prev")))
	for g: Array in GROUPS:
		var b := button(bar, translate.call(g[1]), pick.bind(g[0]))
		b.name = "Group_" + g[0]
		b.theme_type_variation = "TabActive" if g[0] == group else "TabButton"
		b.focus_mode = Control.FOCUS_NONE
	bar.add_child(_tag(key_name("tab_next")))
	var v := scroll_area(col, 4)
	settings_rows(v, translate, group)
	if group == "controls":
		_controls(v, translate.call("CONTROLS_TEXT"))
	plate(col, translate.call("Back"), back, 280.0).grab_focus.call_deferred()


## The controls as cards: a line is a heading, the next its "key: what it does | key: ...". One key to a line, the key
## in a small cap (two columns side by side never lined up: a long line on the left pushed its neighbour down).
static func _controls(parent: Node, text: String) -> void:
	var into: VBoxContainer = null
	for line: String in text.split("\n", false):
		if not line.contains(" | "):
			into = card(parent, line)
			continue
		if into == null:
			into = card(parent)
		for one: String in line.split(" | "):
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 20)
			into.add_child(row)
			var slot := HBoxContainer.new()
			slot.custom_minimum_size = Vector2(280, 0)
			slot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			slot.alignment = BoxContainer.ALIGNMENT_END
			row.add_child(slot)
			var k := Label.new()
			k.text = one.get_slice(": ", 0)
			k.theme_type_variation = "KeyCap"
			slot.add_child(k)
			var what := Label.new()
			what.text = one.substr(one.find(": ") + 2)
			what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			what.autowrap_mode = TextServer.AUTOWRAP_WORD
			row.add_child(what)


static func _tag(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "Tag"
	return l


## Settings rows (language, mouse, volume, AI). Changes apply and save at once.
## `group` picks a category of the Settings screen: "interface", "graphics", "audio", "controls", "game" ("" = all rows, the title screen).
static func settings_rows(parent: Node, translate: Callable, group: String = "") -> void:
	if group in ["", "interface"]:
		_option(parent, translate.call("Language"), ["English", "Português"], Settings.LANGUAGES, "language")
		for row: Array in [["ui_size", "Text and buttons"], ["hints", "Hints"], ["show_fps", "Show frame rate"]]:  # (2026-12-16: the page held only Language)
			var vals: Array = Settings.GRAPHICS[row[0]].keys() if Settings.GRAPHICS[row[0]] is Dictionary else Settings.GRAPHICS[row[0]]
			_option(parent, translate.call(row[1]), vals.map(func(v: String) -> String: return translate.call(v)), vals, row[0])
	if group in ["", "controls"]:
		_slider(parent, translate.call("Mouse sensitivity"), 0.0005, 0.01, "mouse_sensitivity")
	if group in ["", "audio"]:
		_slider(parent, translate.call("Volume"), 0.0, 1.0, "volume")
		_slider(parent, translate.call("Sounds of the world"), 0.0, 1.0, "world_volume")
		_slider(parent, translate.call("Music volume"), 0.0, 1.0, "music_volume")
	if group in ["", "graphics"]:  # (CPU, memory and graphics card: see Settings.GRAPHICS)
		for part: Array in [["", [["preset", "Quality preset"]]],
				["Screen", [["window_mode", "Window"], ["resolution", "Window size"], ["resolution_3d", "3D resolution"], ["upscaler", "Upscaling (AMD FSR)"], ["fps_limit", "Frame rate limit"], ["vsync", "Vertical sync"]]],
				["Picture", [["anti_aliasing", "Smooth edges"], ["fov", "Field of view"], ["shadows", "Shadows"], ["post_fx", "Light and reflections"], ["water", "Water"], ["effects", "Grass and spray"]]],
				["Distance", [["view_distance", "View distance"], ["people_distance", "People drawn within"], ["crowds", "People in the streets"]]]]:
			if part[0] != "":
				var head := Label.new()
				head.text = translate.call(part[0])
				head.theme_type_variation = "Heading"
				parent.add_child(head)
			for row: Array in part[1]:
				var opts: Variant = Settings.GRAPHICS[row[0]] if row[0] != "resolution" else Settings.sizes_here()
				var vals: Array = opts.keys() if opts is Dictionary else opts
				_option(parent, translate.call(row[1]), vals.map(func(v: String) -> String: return translate.call(v)), vals, row[0])
	if group in ["", "game"]:
		var ai_names: Array = Settings.AI_QUALITY.map(func(v: String) -> String: return translate.call(v))
		_option(parent, translate.call("AI talk"), ai_names, Settings.AI_QUALITY, "ai_quality")
		_option(parent, translate.call("Fast travel with the whole crew"), [translate.call("off"), translate.call("on")], Settings.SHOW_FPS, "crew_travel")


static func _ruled(parent: Node) -> HBoxContainer:
	var box := PanelContainer.new()
	var line := StyleBoxFlat.new()
	line.bg_color = Color(Ui.TEXT, 0.025)
	line.border_color = Color(Ui.BRASS_LIGHT, 0.12)
	line.border_width_bottom = 1
	line.set_content_margin_all(7)
	line.content_margin_left = 16
	line.content_margin_right = 12
	box.add_theme_stylebox_override("panel", line)
	parent.add_child(box)
	var row := HBoxContainer.new()
	box.add_child(row)
	return row


## A value as it is read: a capital first, short names of techniques in capitals.
static func _shown(n: String) -> String:
	if n in ["smaa", "taa"]:
		return n.to_upper()
	return n.substr(0, 1).to_upper() + n.substr(1)


## What a row costs, shown when the mouse rests on it.
const COSTS := {
	"preset": "Sets all the rows for picture and distance below at once.",
	"resolution_3d": "Graphics card. The biggest gain on a weak one: the world is drawn smaller and sharpened, the text stays sharp.",
	"shadows": "Graphics card and processor.", "post_fx": "Graphics card: reflections, soft shade in corners, light in the mist.",
	"water": "Processor and graphics card: how finely the water round you moves.", "effects": "Graphics card: how far grass and waterfall spray reach.",
	"anti_aliasing": "SMAA costs next to nothing. 4x and 8x are heavy.", "view_distance": "Processor and memory: how far the land is drawn finely.",
	"people_distance": "Processor and graphics card.", "crowds": "Processor. How many strangers walk near you; everybody else lives on all the same.",
	"vsync": "On: no torn picture. Off: more frames.",
}


static func _option(parent: Node, label: String, names: Array, values: Array, key: String) -> void:
	var row := _ruled(parent)
	var l := Label.new()
	l.text = label
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	row.get_parent().tooltip_text = parent.tr(COSTS[key]) if COSTS.has(key) else ""
	var o := OptionButton.new()
	o.name = key
	o.custom_minimum_size = Vector2(280, 0)
	for n: String in names:
		o.add_item(_shown(n))
	o.selected = values.find(Settings.values[key])
	o.set_meta("values", values)
	o.item_selected.connect(func(i: int) -> void:
		Settings.set_value(key, values[i])
		# A preset changes many rows, a row changes the preset: show them all as they are now.
		for other: OptionButton in parent.find_children("*", "OptionButton", true, false):
			if other.has_meta("values"):
				other.selected = other.get_meta("values").find(Settings.values[other.name]))
	row.add_child(o)


static func _slider(parent: Node, label: String, lo: float, hi: float, key: String) -> void:
	var row := _ruled(parent)
	var l := Label.new()
	l.text = label
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var s := HSlider.new()
	s.name = key
	s.custom_minimum_size = Vector2(300, 34)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.min_value = lo
	s.max_value = hi
	s.step = (hi - lo) / 100.0
	s.value = Settings.values[key]
	s.value_changed.connect(func(v: float) -> void: Settings.set_value(key, v))
	row.add_child(s)
