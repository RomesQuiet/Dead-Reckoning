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


## A gilded page in the middle of the screen, its title under the cartouche; returns its column.
static func panel(parent: Node, title: String) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var box := PanelContainer.new()
	var look := Ui.page(Vector2(84, 62))
	look.crest = 96.0
	box.add_theme_stylebox_override("panel", look)
	center.add_child(box)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(440, 0)
	v.add_theme_constant_override("separation", 10)
	box.add_child(v)
	heading(v, title)
	return v


## A title in wide capitals with a carved flourish under it.
static func heading(parent: Node, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.uppercase = true
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.theme_type_variation = "Title"
	parent.add_child(label)
	flourish(parent)
	return label


static func flourish(parent: Node, width := 460.0) -> void:
	var t := TextureRect.new()
	t.texture = Ui.Gilt.tex("divider")
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(0, width / 11.0)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)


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


## The grand button with carved ends.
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
const GROUPS := [["interface", "Interface"], ["graphics", "Graphics"], ["audio", "Audio"], ["controls", "Controls"], ["game", "Game"]]


## A gilded page filling `parent` (less `side_margin` left/right, 60 top/bottom); returns its column.
static func sheet(parent: Control, side_margin: int) -> VBoxContainer:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, side_margin)
	for side: String in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 78 if side == "top" else 44)
	parent.add_child(margin)
	var page := PanelContainer.new()
	var look := Ui.page(Vector2(66, 52))
	look.crest = 88.0
	page.add_theme_stylebox_override("panel", look)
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
	if group == "game":
		var note := _tag(translate.call("This world's own settings") if in_world else translate.call("Each world's own settings (simulation depth, crowds, talk choices) are chosen when you make a new world."))
		note.autowrap_mode = TextServer.AUTOWRAP_WORD
		v.add_child(note)
		if in_world:
			world_rows(v, translate, true)  # a change asks first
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
				["Screen", [["window_mode", "Window"], ["resolution", "Window size"], ["resolution_3d", "3D resolution"], ["fps_limit", "Frame rate limit"], ["vsync", "Vertical sync"]]],
				["Picture", [["anti_aliasing", "Smooth edges"], ["fov", "Field of view"], ["shadows", "Shadows"], ["post_fx", "Light and reflections"], ["water", "Water"], ["effects", "Effects"]]],
				["Distance", [["view_distance", "View distance"], ["people_distance", "People drawn within"]]]]:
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


## The world's own settings (Settings.WORLD_KEYS). On the new-world screen they're simply chosen; in a running
## world (warn = true) a change asks first, because it changes how this world lives from then on.
static func world_rows(parent: Node, translate: Callable, warn: bool) -> void:
	var depth_names: Array = Settings.DEPTHS.map(func(v: String) -> String: return translate.call(v))
	_option(parent, translate.call("Simulation depth"), depth_names, Settings.DEPTHS, "simulation_depth", warn)
	var crowd_keys: Array = Settings.CROWDS.keys()
	_option(parent, translate.call("Crowds"), crowd_keys.map(func(v: String) -> String: return translate.call(v)), crowd_keys, "crowds", warn)
	var talk_names: Array = Settings.TALK_CHOICES.map(func(v: String) -> String: return translate.call(v))
	_option(parent, translate.call("Talk choices"), talk_names, Settings.TALK_CHOICES, "talk_choices", warn)


const WORLD_WARNING := "This setting belongs to this world. Changing it changes how the world is simulated from now on: it will live differently than it would have, and your experience of it will change. Change it anyway?"


static func _ruled(parent: Node) -> HBoxContainer:
	var box := PanelContainer.new()
	var line := StyleBoxFlat.new()
	line.bg_color = Color(0, 0, 0, 0.16)
	line.border_color = Color(Ui.BRASS, 0.35)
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


static func _option(parent: Node, label: String, names: Array, values: Array, key: String, warn: bool = false) -> void:
	var row := _ruled(parent)
	var l := Label.new()
	l.text = label
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var o := OptionButton.new()
	o.name = key
	o.custom_minimum_size = Vector2(280, 0)
	for n: String in names:
		o.add_item(_shown(n))
	o.selected = values.find(Settings.values[key])
	if not warn:
		o.item_selected.connect(func(i: int) -> void: Settings.set_value(key, values[i]))
	else:
		var ask := ConfirmationDialog.new()
		ask.name = key + "_warning"
		ask.title = parent.tr("Change this world?")
		ask.dialog_text = parent.tr(WORLD_WARNING)
		ask.dialog_autowrap = true
		ask.min_size = Vector2i(520, 0)
		ask.process_mode = Node.PROCESS_MODE_ALWAYS
		row.add_child(ask)
		o.item_selected.connect(func(i: int) -> void:
			ask.set_meta("want", values[i])
			o.selected = values.find(Settings.values[key])  # nothing changes until you say yes
			ask.popup_centered())
		ask.confirmed.connect(func() -> void:
			Settings.set_value(key, ask.get_meta("want"))
			o.selected = values.find(Settings.values[key]))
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
