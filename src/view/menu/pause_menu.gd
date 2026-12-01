extends CanvasLayer
## Autoload "Pause": Esc / (Start) in the game opens it: Resume, Save, Load, Settings, Controls, Quit to menu.
## The world pauses (also lets the AI reflect on low-end PCs, see reflection.gd).

const MenuUI := preload("res://src/view/menu/menu_ui.gd")
const MENU := "res://src/view/menu/main_menu.tscn"

var _root: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10


func is_open() -> bool:
	return _root != null


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("pause"):
		return
	if is_open():
		close()
	elif get_tree().get_first_node_in_group("player") and not get_tree().paused:
		open()
	get_viewport().set_input_as_handled()


func open() -> void:
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_page("main")


func close() -> void:
	if _root:
		_root.queue_free()
		_root = null
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _page(which: String) -> void:
	if _root:
		_root.queue_free()
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = get_tree().root.theme  # (a CanvasLayer doesn't pass the window's theme down)
	add_child(_root)
	match which:
		"main":
			var v := MenuUI.panel(_root, tr("Paused"))
			MenuUI.button(v, tr("Resume"), close).grab_focus.call_deferred()
			MenuUI.button(v, tr("Save"), func() -> void: SaveGame.say(SaveGame.save_game()); close())
			MenuUI.button(v, tr("Load"), func() -> void: close(); SaveGame.say(SaveGame.load_game()))
			MenuUI.button(v, tr("Settings"), _page.bind("settings"))
			MenuUI.button(v, tr("Character"), _page.bind("character"))
			MenuUI.button(v, tr("Controls"), _page.bind("controls"))
			if OS.is_debug_build():  # the developer's cheat console (src/view/cheats.gd); release exports don't have it
				MenuUI.button(v, tr("Cheats (F1)"), func() -> void:
					close()
					get_tree().get_first_node_in_group("cheats").open())
			MenuUI.button(v, tr("Quit to menu"), quit_to_menu)
		"settings":
			var v := MenuUI.panel(_root, tr("Settings"))
			MenuUI.settings_rows(v, tr)
			MenuUI.world_rows(v, tr, true)  # this world's own: a change asks first
			MenuUI.button(v, tr("Back"), _page.bind("main")).grab_focus.call_deferred()
		"character":  # ADR-004 R1: level, experience, stats to raise
			var v := MenuUI.panel(_root, tr("Character"))
			var p := get_tree().get_first_node_in_group("player")
			var Prog := preload("res://src/sim/progression.gd")
			var at: Vector2i = Prog.progress(p.xp)
			var head := Label.new()
			head.text = tr("Level %d   (%d / %d XP)   Points to spend: %d") % [Prog.level_for(p.xp), at.x, at.y, p.points]
			v.add_child(head)
			var says := {"strength": tr("hits harder"), "toughness": tr("more health"), "agility": tr("dodge again sooner"), "seamanship": tr("sail faster"), "charisma": tr("better prices")}
			for stat: String in Prog.cfg().stats:
				var b := MenuUI.button(v, "%s  %d   (%s)%s" % [tr(stat.capitalize()), int(p.stats[stat]), says.get(stat, ""), "   +" if p.points > 0 else ""],
					func() -> void:
						p.raise_stat(stat)
						_page("character"))
				b.name = "Raise_" + stat
				b.disabled = p.points <= 0
			MenuUI.button(v, tr("Back"), _page.bind("main")).grab_focus.call_deferred()
		"controls":
			var v := MenuUI.panel(_root, tr("Controls"))
			var l := Label.new()
			l.text = tr("CONTROLS_TEXT")
			l.autowrap_mode = TextServer.AUTOWRAP_WORD
			l.custom_minimum_size = Vector2(700, 0)
			v.add_child(l)
			MenuUI.button(v, tr("Back"), _page.bind("main")).grab_focus.call_deferred()


func quit_to_menu() -> void:
	close()
	get_tree().change_scene_to_file(MENU)
