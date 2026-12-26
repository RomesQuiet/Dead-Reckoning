extends Control
## Who you are, to look at (2026-12-25, developer: "create a character customization"): your body, face, hair and
## clothes, on a real person you can turn round. Opened before a new world (main_menu.gd) and from the game menu's
## Character page (pause_menu.gd). Works on a copy of the look (src/view/people/looks.gd) and hands it back with `done`.

signal done(look: Dictionary)
signal cancelled

const MenuUI := preload("res://src/view/menu/menu_ui.gd")
const Looks := preload("res://src/view/people/looks.gd")
const Rig := preload("res://src/view/rig.gd")
const TABS := [["body", "Body"], ["face", "Face"], ["hair", "Hair"], ["clothes", "Clothes"]]
const SKINS := [["#c99b7d", "Fair"], ["#6b4230", "Dark"], ["#bd8f6a", "Golden"]]
const POSES := ["", "idle_foldarms", "walk", "think", "talk_cool"]

var look := {}
var tab := "body"
var group := "Head"
var _before := {}
var _rig: Rig
var _stage: Node3D
var _cam: Camera3D
var _view: SubViewport
var _rows: VBoxContainer
var _bar: HBoxContainer
var _turn := 0.35
var _turn_now := 0.35
var _zoom := 0.0  ## 0 = the whole of you, 1 = your face
var _zoom_now := 0.0
var _dragging := false
var _tries := 0


## (ship_screen.gd shows a ship on the same screen: its own tabs, heading, figure and pages)
func tabs() -> Array:
	return TABS


func heading() -> String:
	return "Your looks"


## Open on a look. `accept` = the words on the button that keeps it.
func open(start: Dictionary, accept: String = "Done") -> void:
	look = start.duplicate(true)
	_before = start.duplicate(true)
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 48)
	add_child(margin)
	var page := PanelContainer.new()
	margin.add_child(page)
	var halves := HBoxContainer.new()
	halves.add_theme_constant_override("separation", 22)
	page.add_child(halves)
	halves.add_child(_mirror())
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_stretch_ratio = 1.05
	col.add_theme_constant_override("separation", 10)
	halves.add_child(col)
	var title := Label.new()
	title.text = tr(heading())
	title.theme_type_variation = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	_bar = HBoxContainer.new()
	_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_bar.add_theme_constant_override("separation", 6)
	col.add_child(_bar)
	col.add_child(HSeparator.new())
	_rows = MenuUI.scroll_area(col, 8)
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 10)
	col.add_child(foot)
	MenuUI.button(foot, tr("Surprise me"), surprise).name = "Surprise"
	MenuUI.button(foot, tr("Start over"), func() -> void:
		look = _before.duplicate(true)
		_changed()
		show_tab(tab)).name = "StartOver"
	MenuUI.button(foot, tr("Back"), func() -> void: cancelled.emit()).name = "Back"
	var keep := MenuUI.button(foot, tr(accept), func() -> void: done.emit(look))
	keep.name = "Done"
	keep.grab_focus.call_deferred()
	show_tab(tab)


# ---------------------------------------------------------------- the mirror: you, turning

func _mirror() -> Control:
	var frame := SubViewportContainer.new()
	frame.stretch = true
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.gui_input.connect(_on_mirror_input)
	frame.mouse_default_cursor_shape = Control.CURSOR_DRAG
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	frame.add_child(_view)
	_stage = Node3D.new()
	_view.add_child(_stage)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.115, 0.095, 0.075)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.62, 0.66, 0.74)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	we.environment = e
	_stage.add_child(we)
	# a window to one side, a lamp behind
	for l: Array in [[Vector3(-28, 215, 0), Color(1.0, 0.95, 0.87), 1.7, true], [Vector3(-12, 100, 0), Color(0.62, 0.74, 1.0), 0.45, false], [Vector3(-25, -20, 0), Color(1.0, 0.76, 0.5), 1.0, false]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = l[0]
		sun.light_color = l[1]
		sun.light_energy = l[2]
		sun.shadow_enabled = l[3]
		sun.shadow_blur = 1.5
		sun.directional_shadow_max_distance = 9.0
		_stage.add_child(sun)
	var floor_ := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.95
	disc.bottom_radius = 1.0
	disc.height = 0.08
	floor_.mesh = disc
	floor_.position.y = -0.04
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.20, 0.13, 0.085)
	wood.roughness = 0.8
	floor_.material_override = wood
	_stage.add_child(floor_)
	_cam = Camera3D.new()
	_cam.fov = 26.0
	_stage.add_child(_cam)
	_cam.current = true
	var on := Node3D.new()
	_stage.add_child(on)
	_figure(on)
	_place_camera()
	return frame


## Who stands on the disc.
func _figure(on: Node3D) -> void:
	_rig = Rig.attach(on, look)
	_rig.body.Always = true
	_rig.body.TurnOnSpot(false)


func _on_mirror_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom = minf(_zoom + 0.14, 1.0)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = maxf(_zoom - 0.14, 0.0)
	elif event is InputEventMouseMotion and _dragging:
		_turn += event.relative.x * 0.010


func _process(delta: float) -> void:
	if _rig == null:
		return
	var stick := Input.get_axis("look_left", "look_right")
	if absf(stick) > 0.2:
		_turn += stick * delta * 2.4
	_turn_now = lerpf(_turn_now, _turn, 1.0 - exp(-delta * 12.0))
	_zoom_now = lerpf(_zoom_now, _zoom, 1.0 - exp(-delta * 7.0))
	_rig.move(Vector3.ZERO, _turn_now)
	_rig.body.Snap(_turn_now)
	_place_camera()


func _place_camera() -> void:
	if _rig == null or _cam == null:
		return
	var tall: float = _rig.body.Tall
	var eye := lerpf(tall * 0.53, tall - 0.115, _zoom_now)
	var away := lerpf(tall * 2.35, 1.12, _zoom_now)
	_cam.position = Vector3(0.0, eye + lerpf(0.10, 0.0, _zoom_now), -away)
	_cam.look_at(Vector3(0.0, eye, 0.0))
	_rig.look_at(_cam.position if absf(angle_difference(_turn_now, 0.0)) < 1.3 else Vector3.INF)


## Something is different: dress the person in the mirror again.
func _changed() -> void:
	if _rig:
		_rig.dress(look)


func surprise() -> void:
	_tries += 1
	look = Looks.anybody(Time.get_ticks_msec() + _tries, look.shape.female)
	_changed()
	show_tab(tab)


# ---------------------------------------------------------------- the pages

func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed("tab_prev") or event.is_action_pressed("tab_next"):
		var ids: Array = tabs().map(func(t: Array) -> String: return t[0])
		show_tab(ids[posmod(ids.find(tab) + (1 if event.is_action_pressed("tab_next") else -1), ids.size())])
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		cancelled.emit()
		get_viewport().set_input_as_handled()


func show_tab(which: String) -> void:
	tab = which
	for c in _bar.get_children():
		_bar.remove_child(c)
		c.queue_free()
	_bar.add_child(MenuUI._tag(MenuUI.key_name("tab_prev")))
	for t: Array in tabs():
		var b := MenuUI.button(_bar, tr(t[1]), show_tab.bind(t[0]))
		b.name = "Tab_" + t[0]
		b.theme_type_variation = "TabActive" if t[0] == tab else "TabButton"
		b.focus_mode = Control.FOCUS_NONE
	_bar.add_child(MenuUI._tag(MenuUI.key_name("tab_next")))
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	_pages(tab)


func _pages(which: String) -> void:
	_zoom = {"body": 0.0, "face": 1.0, "hair": 0.94, "clothes": 0.0}[which]
	match which:
		"body":
			_body_page()
		"face":
			_face_page()
		"hair":
			_hair_page()
		"clothes":
			_clothes_page()


func _body_page() -> void:
	_choice("Sex", ["Man", "Woman"], 1 if look.shape.female else 0, func(i: int) -> void:
		Looks.set_female(look, i == 1)
		_changed()
		show_tab("body"))
	_slide("Height", 0.90, 1.10, look.tall, func(v: float) -> void: look.tall = v)
	for s: Array in Looks.BODY_SLIDERS:
		if s[0] == "bust" and not look.shape.female or s[0] == "belly" and look.shape.female:
			continue
		_part(s[0], s[1], s[2], s[3])
	_heading("Skin")
	_swatches("Tone", SKINS.map(func(s: Array) -> String: return s[0]), SKINS[Looks.complexion(look)][0], func(c: String) -> void:
		Looks.set_skin(look, SKINS.map(func(s: Array) -> String: return s[0]).find(c)))
	_slide("Sunburnt", 0.0, 1.0, look.skin.y, func(v: float) -> void: look.skin.y = v)
	_slide("Age", 0.0, 1.0, look.shape.sliders.get("old", 0.2), func(v: float) -> void:
		look.shape.sliders.old = snappedf(v, 0.01)
		Looks.set_skin(look))
	_slide("Freckles", 0.0, 1.0, look.marks.w, func(v: float) -> void: look.marks.w = v)
	_slide("Dirt of the road", 0.0, 1.0, look.marks.x, func(v: float) -> void: look.marks.x = v)


func _face_page() -> void:
	var names: Array = Looks.FACE_GROUPS.keys()
	_choice("Part of the face", names, names.find(group), func(i: int) -> void:
		group = names[i]
		show_tab("face"))
	for s: Array in Looks.FACE_GROUPS[group]:
		_part(s[0], s[1], float(s[2]) if s.size() > 2 else -1.0, float(s[3]) if s.size() > 3 else 1.0)
	if group == "Forehead and brows":
		_choice("Brows", range(0, 13).map(func(i: int) -> String: return str(i) if i > 0 else "None"), look.shape.brow, func(i: int) -> void:
			look.shape.brow = i
			_changed())
	if group == "Eyes":
		_swatches("Colour", Looks.cfg().eyes.brown + Looks.cfg().eyes.light, Looks._hex(look.eye_tone), func(c: String) -> void: look.eye_tone = Color(c))


func _hair_page() -> void:
	_choice("Hair", Looks.HAIRS.map(func(h: String) -> String: return Looks.HAIR_NAMES[h]), Looks.HAIRS.find(look.shape.hair), func(i: int) -> void:
		look.shape.hair = Looks.HAIRS[i]
		_changed())
	_choice("Tied at the neck", ["No", "Yes"], 1 if look.shape.queue else 0, func(i: int) -> void:
		look.shape.queue = i == 1
		_changed())
	_slide("Cropped", 0.0, 1.0, look.skin.w, func(v: float) -> void: look.skin.w = v)
	if not look.shape.female:
		_choice("Beard", Looks.BEARDS.map(func(b: String) -> String: return Looks.BEARD_NAMES[b]), Looks.BEARDS.find(look.shape.beard), func(i: int) -> void:
			look.shape.beard = Looks.BEARDS[i]
			_changed())
		_slide("Stubble", 0.0, 1.0, look.skin.z, func(v: float) -> void: look.skin.z = v)
	var tones: Array = []
	for k: String in Looks.cfg().hair:
		tones += Looks.cfg().hair[k]
	_swatches("Colour", tones, Looks._hex(look.hair_tone), func(c: String) -> void:
		var t := Color(c)
		look.hair_tone = Color(t.r, t.g, t.b, look.hair_tone.a))
	_slide("Grey", 0.0, 1.0, look.hair_tone.a, func(v: float) -> void: look.hair_tone.a = v)


func _clothes_page() -> void:
	var dyes: Array = []
	for k: String in Looks.cfg().dyes:
		dyes.append(Looks.cfg().dyes[k][0])
	for place: String in Looks.PLACES:
		var have: Array = Looks.pieces_for(place, look.shape.female)
		if have.size() < 2:
			continue
		var now := Looks.piece_at(look, place)
		_choice(Looks.PLACE_NAMES[place], have.map(func(p: String) -> String: return Looks.PIECE_NAMES[p]), maxi(have.find(now.get("piece", "")), 0), func(i: int) -> void:
			Looks.put_on(look, place, have[i])
			_changed()
			show_tab.call_deferred("clothes"), "Piece_" + place)
		if now.is_empty():
			continue
		_swatches("", dyes, Looks._hex(now.dye), func(c: String) -> void: Looks.piece_at(look, place).dye = c)
		if Looks.PATTERNED.has(now.piece):
			_choice("Pattern", Looks.PATTERNS, int(now.get("pattern", 0)), func(i: int) -> void:
				Looks.piece_at(look, place).pattern = i
				_changed(), "Pattern_" + place)
		if now.piece in ["coat", "jacket", "waistcoat", "bodice", "tricorn", "bicorne", "straw", "boots", "sash", "kerchief", "bandana", "mobcap", "baldric", "belt"]:
			_swatches("Trim", dyes, Looks._hex(now.get("dye2", now.dye)), func(c: String) -> void: Looks.piece_at(look, place).dye2 = c)


# ---------------------------------------------------------------- rows

func _heading(text: String) -> void:
	var l := Label.new()
	l.text = tr(text)
	l.theme_type_variation = "Tag"
	_rows.add_child(l)


func _row(label: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_rows.add_child(row)
	var l := Label.new()
	l.text = tr(label) if label != "" else ""
	l.custom_minimum_size = Vector2(190, 0)
	row.add_child(l)
	return row


## A body or face slider, kept in shape.sliders.
func _part(key: String, label: String, lo: float, hi: float) -> void:
	_slide(label, lo, hi, float(look.shape.sliders.get(key, 0.0)), func(v: float) -> void: look.shape.sliders[key] = snappedf(v, 0.01), "Part_" + key)


func _slide(label: String, lo: float, hi: float, now: float, set_it: Callable, id := "") -> void:
	var row := _row(label)
	var s := HSlider.new()
	s.name = id if id != "" else label.replace(" ", "")
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.min_value = lo
	s.max_value = hi
	s.step = (hi - lo) / 100.0
	s.value = now
	s.value_changed.connect(func(v: float) -> void:
		set_it.call(v)
		_changed())
	row.add_child(s)


func _choice(label: String, names: Array, now: int, set_it: Callable, id := "") -> void:
	var row := _row(label)
	var o := OptionButton.new()
	o.name = id if id != "" else label.replace(" ", "")
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for n: String in names:
		o.add_item(tr(n))
	o.selected = now
	o.item_selected.connect(set_it)
	row.add_child(o)


func _swatches(label: String, colours: Array, now: String, set_it: Callable) -> void:
	var row := _row(label)
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 5)
	flow.add_theme_constant_override("v_separation", 5)
	row.add_child(flow)
	var all: Array = colours.duplicate()
	if not now in all:
		all.push_front(now)  # (a shade of their own)
	for c: String in all:
		var b := Button.new()
		b.custom_minimum_size = Vector2(26, 26)
		b.toggle_mode = false
		b.tooltip_text = c
		for state: String in ["normal", "hover", "pressed", "focus"]:
			var box := StyleBoxFlat.new()
			box.bg_color = Color(c)
			box.set_corner_radius_all(3)
			box.set_border_width_all(3 if c == now or state in ["hover", "focus"] else 1)
			box.border_color = Color("#d9a441") if c == now or state == "focus" else (Color("#f0e2c0") if state == "hover" else Color(0, 0, 0, 0.55))
			b.add_theme_stylebox_override(state, box)
		b.pressed.connect(func() -> void:
			set_it.call(c)
			_changed()
			show_tab.call_deferred(tab))
		flow.add_child(b)
