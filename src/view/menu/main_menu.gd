extends Control
## Title screen (the project's main scene): Continue (if there's a save), New game, Settings, Quit.

const MenuUI := preload("res://src/view/menu/menu_ui.gd")
const GAME := "res://src/view/main.tscn"

var _main: Control
var _settings: Control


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
	var v := MenuUI.panel(_settings, tr("New world"))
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
	MenuUI.world_rows(v, tr, false)
	MenuUI.button(v, tr("Start"), new_game).grab_focus.call_deferred()
	MenuUI.button(v, tr("Back"), _build)


func continue_game() -> void:
	SaveGame.continue_after_load = true
	Loading.step("Charting the islands", 0.0)
	get_tree().change_scene_to_file(GAME)


func _show_settings() -> void:
	_main.visible = false
	_settings = Control.new()
	_settings.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_settings)
	var v := MenuUI.panel(_settings, tr("Settings"))
	MenuUI.settings_rows(v, tr)
	MenuUI.button(v, tr("Back"), _build).grab_focus.call_deferred()  # rebuild = new language shows at once
