extends VBoxContainer
## What every page of the game menu shares (src/view/menu/pause_menu.gd). A page is made anew each time it is shown.

const MenuUI := preload("res://src/view/menu/menu_ui.gd")
const Ui := preload("res://src/view/ui_theme.gd")
const Pic := preload("res://src/view/menu/item_pic.gd")

var menu: Node
var p: Node  ## the player


func build() -> void:
	pass


## A column of a page that scrolls by itself. `wide` = fixed width (0 = takes its share).
func column(parent: Control, wide := 0.0, share := 1.0, separation := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(wide, 0)
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if wide == 0.0:
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.size_flags_stretch_ratio = share
	parent.add_child(v)
	return MenuUI.scroll_area(v, separation)


func side_by_side(gap := 34) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	h.add_theme_constant_override("separation", gap)
	add_child(h)
	return h


func heading(on: Control, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "Heading"
	on.add_child(l)
	return l


func line(on: Control, text: String, muted := false) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if muted:
		l.theme_type_variation = "Tag"
	on.add_child(l)
	return l


func cell(table: Control, text: String, muted := false, align := HORIZONTAL_ALIGNMENT_RIGHT) -> Label:
	var l := line(table, text, muted)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.horizontal_alignment = align
	return l


## A row you can press: a picture, a name, a small line under it, a word at its right end.
func row(on: Control, id: String, pic: Control, title: String, sub: String, end: String, chosen: bool, pressed: Callable) -> Button:
	var b := MenuUI.button(on, "", pressed)
	b.name = id
	b.theme_type_variation = "RowOn" if chosen else "Row"
	b.custom_minimum_size = Vector2(0, 62)
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 12
	h.offset_right = -12
	h.add_theme_constant_override("separation", 12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	if pic:
		h.add_child(pic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", -4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var a := Label.new()
	a.text = title
	a.clip_text = true
	a.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if chosen:
		a.add_theme_color_override("font_color", Ui.BRASS_LIGHT)
	v.add_child(a)
	if sub != "":
		var s := MenuUI._tag(sub)
		s.clip_text = true
		s.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		s.add_theme_font_size_override("font_size", 18)
		v.add_child(s)
	if end != "":
		h.add_child(MenuUI._tag(end))
	return b


## A small sign drawn by `paint(control, middle)`.
func sign_(size: float, paint: Callable) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(size, size)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void: paint.call(c, c.size / 2.0))
	return c


static func empty(on: Control) -> void:
	for c in on.get_children():
		on.remove_child(c)
		c.queue_free()


static func capital(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1)
