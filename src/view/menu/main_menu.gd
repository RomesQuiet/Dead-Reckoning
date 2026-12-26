extends Control
## Title screen (the project's main scene): Continue (if there's a save), New game, Settings, Quit.

const MenuUI := preload("res://src/view/menu/menu_ui.gd")
const GAME := "res://src/view/main.tscn"

var _main: Control
var _settings: Control


const TITLE_ART := "res://assets/ui/title.jpg"


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build()


func _build() -> void:
	for c in get_children():
		c.queue_free()
	var sea := TextureRect.new()  # backdrop: deep sea at the top to dusk at the horizon
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color("#0b1f2e"), Color("#1d4f6a"), Color("#c98a4a")])
	grad.offsets = PackedFloat32Array([0.0, 0.7, 1.0])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)
	sea.texture = tex
	sea.stretch_mode = TextureRect.STRETCH_SCALE
	sea.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sea.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(sea)
	if ResourceLoader.exists(TITLE_ART):  # (2026-12-16) the game's own evening sea (tests/probe_title.gd), slowly drifting
		sea.texture = load(TITLE_ART)
		sea.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		sea.resized.connect(func() -> void: sea.pivot_offset = sea.size / 2.0)
		var drift := sea.create_tween().set_loops()
		drift.tween_property(sea, "scale", Vector2(1.07, 1.07), 25.0).set_trans(Tween.TRANS_SINE)
		drift.tween_property(sea, "scale", Vector2.ONE, 25.0).set_trans(Tween.TRANS_SINE)
	_main = Control.new()
	_main.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_main)
	var v := MenuUI.panel(_main, "Dead Reckoning")  # the title: a name, never translated
	var sub := Label.new()
	sub.text = tr("An open sea that remembers you")
	sub.theme_type_variation = "Tag"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	preload("res://src/view/ui_theme.gd").tag(_main)
	if SaveGame.latest_slot() != "":
		MenuUI.button(v, tr("Continue"), continue_game).grab_focus.call_deferred()
	if SaveGame.latest_slot() != "":
		MenuUI.button(v, tr("Load game"), func() -> void:
			SaveGame.open_load_list(self, func(path: String) -> void:
				SaveGame.continue_path = path
				continue_game()))
	var new_button := MenuUI.button(v, tr("New game"), _show_new_world)
	if SaveGame.latest_slot() == "":
		new_button.grab_focus.call_deferred()  # keyboard/controller can start without a mouse
	MenuUI.button(v, tr("Settings"), _show_settings)
	MenuUI.button(v, tr("Quit"), get_tree().quit)


func new_game() -> void:
	SaveGame.new_game()
	if is_instance_valid(_name_edit):
		SaveGame.pending_name = _name_edit.text
	SaveGame.pending_look = Looks.to_save(_look) if not _look.is_empty() else {}
	Loading.step("Charting the islands", 0.0)  # up before the long build starts
	get_tree().change_scene_to_file(GAME)


const PirateName := preload("res://src/sim/pirate_name.gd")
var _name_edit: LineEdit


## Before a new world is made: its own settings, chosen now and kept with it (Settings.WORLD_KEYS).
func _show_new_world() -> void:
	_main.visible = false
	_settings = Control.new()
	_settings.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_settings)
	var page := MenuUI.sheet(_settings, 300)  # (a page with a scroll area: it grows with every new world setting)
	var title := Label.new()
	title.text = tr("New world")
	title.theme_type_variation = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(title)
	var v := MenuUI.scroll_area(page)
	var l := Label.new()
	l.text = tr("These shape how your world lives. They stay with it: change them later only if you mean to.")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.custom_minimum_size = Vector2(520, 0)
	v.add_child(l)
	var row := HBoxContainer.new()
	v.add_child(row)
	var name_label := Label.new()
	name_label.text = tr("Your name")
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	_name_edit = LineEdit.new()
	_name_edit.name = "PlayerName"
	_name_edit.max_length = PirateName.MAX_NAME
	_name_edit.placeholder_text = PirateName.DEFAULT
	_name_edit.custom_minimum_size = Vector2(220, 0)
	row.add_child(_name_edit)
	if SaveGame.pending_name != "":
		_name_edit.text = SaveGame.pending_name
	var looks := HBoxContainer.new()
	v.add_child(looks)
	var looks_label := Label.new()
	looks_label.text = tr("Your looks")
	looks_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	looks.add_child(looks_label)
	var change := MenuUI.button(looks, tr("Choose your body, face and clothes"), _show_looks)
	change.name = "ChooseLooks"
	change.custom_minimum_size = Vector2(220, 0)
	MenuUI.world_rows(v, tr, false)
	MenuUI.button(page, tr("Start"), new_game).grab_focus.call_deferred()
	MenuUI.button(page, tr("Back"), _build)


const Looks := preload("res://src/view/people/looks.gd")
var _look: Dictionary = {}  ## what you made of yourself ({} = the usual newcomer)


## The character maker (looks_screen.gd), and back to the new world page.
func _show_looks() -> void:
	if is_instance_valid(_name_edit):
		SaveGame.pending_name = _name_edit.text
	if is_instance_valid(_settings):
		_settings.queue_free()
	_settings = Control.new()
	_settings.name = "Looks"
	_settings.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_settings)
	var screen: Control = load("res://src/view/menu/looks_screen.gd").new()
	screen.name = "Screen"
	_settings.add_child(screen)
	screen.open(_look if not _look.is_empty() else Looks.yours(), "Done")
	screen.done.connect(func(look: Dictionary) -> void:
		_look = look
		_settings.queue_free()
		_show_new_world())
	screen.cancelled.connect(func() -> void:
		_settings.queue_free()
		_show_new_world())


func continue_game() -> void:
	SaveGame.continue_after_load = true
	Loading.step("Charting the islands", 0.0)
	get_tree().change_scene_to_file(GAME)


var _group := "interface"  ## the Settings screen's open category (as in the game menu)


## The same Settings screen as the game menu's (2026-12-13): categories, Q / E, scroll bars (menu_ui.gd settings_screen).
func _show_settings(group: String = "") -> void:
	if group != "":
		_group = group
	if is_instance_valid(_settings):
		_settings.queue_free()
	_main.visible = false
	_settings = Control.new()
	_settings.name = "Settings"
	_settings.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_settings)
	MenuUI.settings_screen(MenuUI.sheet(_settings, 240), tr, _group, _show_settings, _build, false)  # Back rebuilds: a new language shows at once


func _unhandled_input(event: InputEvent) -> void:
	if not (is_instance_valid(_settings) and _settings.name == "Settings" and not _main.visible):
		return
	if event.is_action_pressed("tab_prev") or event.is_action_pressed("tab_next"):
		var ids: Array = MenuUI.GROUPS.map(func(g: Array) -> String: return g[0])
		_show_settings(ids[posmod(ids.find(_group) + (1 if event.is_action_pressed("tab_next") else -1), ids.size())])
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		_build()
		get_viewport().set_input_as_handled()
