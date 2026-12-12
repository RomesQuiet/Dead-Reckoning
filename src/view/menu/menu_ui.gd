extends RefCounted
## Small helpers to build menu UI in code (keeps .tscn files tiny and readable as text).

const Sfx := preload("res://src/view/sfx.gd")


static func panel(parent: Node, title: String) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var box := PanelContainer.new()
	center.add_child(box)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(420, 0)
	v.add_theme_constant_override("separation", 10)
	box.add_child(v)
	var label := Label.new()
	label.text = title
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.theme_type_variation = "Title"
	v.add_child(label)
	return v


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


## Settings rows (language, mouse, volume, AI). Changes apply and save at once.
## `group` picks a category of the Settings screen: "interface", "graphics", "audio", "controls", "game" ("" = all rows, the title screen).
static func settings_rows(parent: Node, translate: Callable, group: String = "") -> void:
	if group in ["", "interface"]:
		_option(parent, translate.call("Language"), ["English", "Português"], Settings.LANGUAGES, "language")
	if group in ["", "controls"]:
		_slider(parent, translate.call("Mouse sensitivity"), 0.0005, 0.01, "mouse_sensitivity")
	if group in ["", "audio"]:
		_slider(parent, translate.call("Volume"), 0.0, 1.0, "volume")
		_slider(parent, translate.call("Music volume"), 0.0, 1.0, "music_volume")
	if group in ["", "graphics"]:  # (CPU, memory and graphics card: see Settings.GRAPHICS)
		for row: Array in [["window_mode", "Window"], ["resolution", "Window size"], ["resolution_3d", "3D resolution"], ["anti_aliasing", "Smooth edges"],
				["fov", "Field of view"], ["ui_size", "Text and buttons"], ["show_fps", "Show frame rate"], ["fps_limit", "Frame rate limit"], ["vsync", "Vertical sync"],
				["shadows", "Shadows"], ["view_distance", "View distance"], ["people_distance", "People drawn within"], ["effects", "Effects"], ["water", "Water"]]:
			var opts: Variant = Settings.GRAPHICS[row[0]]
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


static func _option(parent: Node, label: String, names: Array, values: Array, key: String, warn: bool = false) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = label
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var o := OptionButton.new()
	o.name = key
	for n in names:
		o.add_item(n)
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
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = label
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var s := HSlider.new()
	s.name = key
	s.custom_minimum_size = Vector2(180, 0)
	s.min_value = lo
	s.max_value = hi
	s.step = (hi - lo) / 100.0
	s.value = Settings.values[key]
	s.value_changed.connect(func(v: float) -> void: Settings.set_value(key, v))
	row.add_child(s)
