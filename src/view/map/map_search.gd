extends Control
## The one search bar of the map (developer, 2026-12-31: "no sidebar, only a very dynamic search bar"). It answers while you
## type: places, people, trades and goods you know of (Errands.known.find), your flags, your quests. With nothing typed it
## offers what you probably want: the quest you follow, your ship, your home, what is near. Under the answers: what the map
## shows (each a word to switch on or off). Up / down and Enter, or the mouse; resting on an answer already shows where it is.

const UiTheme := preload("res://src/view/ui_theme.gd")
const Marks := preload("res://src/view/map/chart_marks.gd")
const MapView := preload("res://src/sim/map_view.gd")
const MOST := 8
const NARROW := 420.0
const WIDE := 640.0

var map: Control
var box: LineEdit
var rows: Array = []  ## the answers on show: known.gd entries, flags {kind "flag", mark}, quests {kind "quest"}
var _drop: PanelContainer
var _lines: VBoxContainer
var _chips: HFlowContainer
var _at := 0
var _open := 0.0  ## 0 = a slim bar, 1 = open
var _light := 0.0
var _last: Array[String] = []  ## what you looked for lately


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = get_tree().root.theme
	box = LineEdit.new()
	box.name = "Search"
	box.placeholder_text = tr("G   Find a place, a person, a trade")
	box.clear_button_enabled = true
	box.alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.text_changed.connect(func(_t: String) -> void: ask())
	box.text_submitted.connect(func(_t: String) -> void: pick(_at))
	box.focus_entered.connect(ask)
	box.focus_exited.connect(func() -> void: _hide_soon())
	box.gui_input.connect(_keys)
	add_child(box)
	_drop = PanelContainer.new()
	_drop.add_theme_stylebox_override("panel", UiTheme.slim(0.93, Vector2(12, 12)))
	_drop.mouse_filter = Control.MOUSE_FILTER_STOP
	_drop.visible = false
	add_child(_drop)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_drop.add_child(v)
	_lines = VBoxContainer.new()
	_lines.add_theme_constant_override("separation", 3)
	v.add_child(_lines)
	_chips = HFlowContainer.new()
	_chips.add_theme_constant_override("h_separation", 6)
	_chips.add_theme_constant_override("v_separation", 6)
	v.add_child(_chips)
	for l: Array in map.LAYER_LIST:
		var b := Button.new()
		b.name = "Layer_" + l[0]
		b.text = tr(l[1])
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 17)
		b.pressed.connect(func() -> void:
			map.toggle_layer(l[0])
			_paint_chips())
		_chips.add_child(b)


func _process(delta: float) -> void:
	if not map.visible:
		return
	_open = move_toward(_open, 1.0 if _drop.visible else 0.0, delta * 6.0)
	var wide := lerpf(NARROW, WIDE, smoothstep(0.0, 1.0, _open))
	box.size = Vector2(wide, 46)
	box.position = Vector2((size.x - wide) / 2.0, 18)
	_drop.custom_minimum_size.x = wide
	_drop.size = Vector2(wide, 0)
	_drop.position = Vector2(box.position.x, 68)
	_light = move_toward(_light, 1.0 if _drop.visible else 0.0, delta * 7.0)
	_drop.modulate.a = _light


func typing() -> bool:
	return box != null and box.has_focus()


## Opens the bar ready to type.
func focus() -> void:
	box.grab_focus()
	box.select_all()


func shut() -> void:
	_drop.visible = false
	if box.has_focus():
		box.release_focus()


func _hide_soon() -> void:
	await get_tree().create_timer(0.12, true).timeout  # (a click on an answer comes first)
	if is_instance_valid(box) and not box.has_focus():
		_drop.visible = false


func _keys(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		if box.text != "":
			box.clear()
			ask()
		else:
			shut()
	elif e.is_action_pressed("ui_down") or e.is_action_pressed("ui_up"):
		if rows.is_empty():
			return
		_at = posmod(_at + (1 if e.is_action_pressed("ui_down") else -1), rows.size())
		_paint()
		_show(rows[_at])
	elif e is InputEventJoypadButton and e.is_action_pressed("ui_accept") and _at >= 0 and _at < rows.size():
		pick(_at)
	else:
		return
	box.accept_event()


## The answers to what is typed now.
func ask() -> void:
	var q := box.text.strip_edges()
	rows = found(q) if q != "" else offers()
	_at = 0
	_drop.visible = true
	_fill()
	if q != "" and not rows.is_empty():
		_show(rows[0])


func found(q: String) -> Array:
	var out: Array = Errands.known.find(q)
	var low := q.to_lower()
	for e: Dictionary in _own():
		if str(e.name).to_lower().contains(low):
			out.push_front(e)
	return out.slice(0, MOST)


## Your quests and flags, as entries like those of known.gd.
func _own() -> Array:
	var out: Array = []
	for q: Dictionary in Errands.log.all():
		if not q.marks.is_empty():
			var at: Vector3 = q.marks[0].pos
			out.append({"id": "", "kind": "quest", "name": q.title, "sub": tr("the quest you follow") if q.tracked else tr("a quest"), "pos": Vector2(at.x, at.z), "island": -1})
	var player: Node = map._player()
	for i in player.marks.size() if player else 0:
		out.append({"id": "", "kind": "flag", "mark": i, "name": map.flag_name(i), "sub": tr("your waypoint") if i == player.waypoint else tr("your flag"), "pos": Vector2(player.marks[i][0], player.marks[i][1]), "island": -1})
	return out


## Nothing typed yet: what you most likely want.
func offers() -> Array:
	var out: Array = _own().filter(func(e: Dictionary) -> bool: return e.sub in [tr("the quest you follow"), tr("your waypoint")])
	var all: Array = map.known_places()
	var here: Vector2 = map.here()
	out.append_array(all.filter(func(e: Dictionary) -> bool: return e.kind in ["ship", "home"]).slice(0, 2))
	for name_ in _last:
		out.append_array(all.filter(func(e: Dictionary) -> bool: return e.name == name_).slice(0, 1))
	var near: Array = all.filter(func(e: Dictionary) -> bool: return e.kind in ["town", "shop", "shipyard", "dock", "landmark", "board"] and e.pos.distance_to(here) > 12.0)
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.pos.distance_squared_to(here) < b.pos.distance_squared_to(here))
	for e: Dictionary in near:
		if out.size() >= MOST - 1:
			break
		if out.all(func(o: Dictionary) -> bool: return o.name != e.name):
			out.append(e)
	return out


func _fill() -> void:
	for c in _lines.get_children():
		_lines.remove_child(c)
		c.queue_free()
	if rows.is_empty():
		var l := Label.new()
		l.text = tr("Nothing you know of goes by that name. Ask people.")
		l.theme_type_variation = "Tag"
		_lines.add_child(l)
	var here: Vector2 = map.here()
	for i in rows.size():
		var e: Dictionary = rows[i]
		var b := Button.new()
		b.name = "Found%d" % i
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 46)
		b.mouse_entered.connect(func() -> void:
			_at = i
			_paint()
			_show(e))
		b.gui_input.connect(func(ev: InputEvent) -> void:  # (the right button held travels, here as on the map)
			if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_RIGHT:
				if ev.pressed and map.can_go(e):
					map.hold_on(e)
				else:
					map.hold_off())
		b.pressed.connect(pick.bind(i))
		b.draw.connect(func() -> void:
			var font := b.get_theme_default_font()
			var mid := b.size.y / 2.0
			Marks.icon(b, str(e.kind), Vector2(26, mid), 11.0, 1.0, i == _at)
			b.draw_string(font, Vector2(50, mid + 1), str(e.name), HORIZONTAL_ALIGNMENT_LEFT, b.size.x - 170, 21, UiTheme.BRASS_LIGHT if i == _at else UiTheme.TEXT)
			b.draw_string(font, Vector2(50, mid + 17), str(e.sub), HORIZONTAL_ALIGNMENT_LEFT, b.size.x - 170, 15, UiTheme.DIM)
			b.draw_string(font, Vector2(b.size.x - 116, mid + 6), MapView.length_text(here.distance_to(e.pos)), HORIZONTAL_ALIGNMENT_RIGHT, 104, 17, UiTheme.DIM))
		_lines.add_child(b)
		b.modulate.a = 0.0
		var t := b.create_tween()
		t.tween_interval(0.02 * i)
		t.tween_property(b, "modulate:a", 1.0, 0.12)
	_paint()
	_paint_chips()


func _paint() -> void:
	for i in _lines.get_child_count():
		var b := _lines.get_child(i) as Button
		if b:
			b.theme_type_variation = "RowOn" if i == _at else "Row"
			b.queue_redraw()


func _paint_chips() -> void:
	for l: Array in map.LAYER_LIST:
		_chips.get_node("Layer_" + l[0]).theme_type_variation = "RowOn" if map.layer(l[0]) else "Row"


func _show(e: Dictionary) -> void:
	map.point_at(e)


func pick(i: int) -> void:
	if i < 0 or i >= rows.size():
		return
	var e: Dictionary = rows[i]
	_last.erase(str(e.name))
	_last.push_front(str(e.name))
	_last = _last.slice(0, 3)
	if e.kind == "flag":
		map.go_to_flag(int(e.mark))
	map.point_at(e)
	shut()
