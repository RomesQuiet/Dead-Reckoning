extends CanvasLayer
## A list of your saves to choose from: the death screen, Load in the game menu, Load game on the title screen.
## Built in code. `chosen(path)` when one is picked, `extra_pressed(id)` for the extra buttons, `cancelled` for Cancel.

const MenuUI := preload("res://src/view/menu/menu_ui.gd")

signal chosen(path: String)
signal extra_pressed(id: String)
signal cancelled

var _shade: ColorRect
var _cancel := false


## Esc = Cancel (the menu under it must not hear it).
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		if _cancel:
			cancelled.emit()
		get_viewport().set_input_as_handled()


## `saves`: SaveGame.list_saves(). `extras`: [[id, text], ...] shown under the list. `cancel`: show a Cancel button.
func setup(title: String, subtitle: String, saves: Array, extras: Array, cancel: bool, shade: Color) -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = get_tree().root.theme
	add_child(root)
	_shade = ColorRect.new()
	_shade.color = shade
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_shade)
	var v := MenuUI.panel(root, title)
	if subtitle != "":
		var l := Label.new()
		l.text = subtitle
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		v.add_child(l)
	if not saves.is_empty():
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size = Vector2(0, minf(76.0 * saves.size(), 310.0))
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		v.add_child(scroll)
		var list := VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_theme_constant_override("separation", 6)
		scroll.add_child(list)
		for s: Dictionary in saves:
			var b := MenuUI.button(list, String(s.label), func() -> void: chosen.emit(String(s.path)))
			b.autowrap_mode = TextServer.AUTOWRAP_WORD
			if list.get_child_count() == 1:
				b.grab_focus.call_deferred()
	for e: Array in extras:
		MenuUI.button(v, String(e[1]), func() -> void: extra_pressed.emit(String(e[0])))
	if cancel:
		_cancel = true
		var c := MenuUI.button(v, tr("Cancel"), func() -> void: cancelled.emit())
		if saves.is_empty():
			c.grab_focus.call_deferred()
	preload("res://src/view/ui_theme.gd").tag(root)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
