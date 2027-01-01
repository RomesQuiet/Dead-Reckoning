extends CanvasLayer
## Autoload "Pause": the two menus of the game (rebuilt 2026-12-31, developer: "the menu should open with tab, the settings
## menu with esc, the map entirely integrated in the menu").
##   Tab  the GAME MENU: one row of pages across the top (Q / E turn them): Map, Quests, Bag, Character (its own three:
##        loadout, skills, you), Crew, Prices, Fame. Each page is a script in menu/pages/ and is built anew when shown.
##   Esc  the SETTINGS MENU: resume, save, load, quit on the left, the settings on the right.
## The world stands still while either is open (it also lets the AI reflect on low-end PCs, see reflection.gd).

const MenuUI := preload("res://src/view/menu/menu_ui.gd")
const Prog := preload("res://src/sim/progression.gd")
const PirateName := preload("res://src/sim/pirate_name.gd")
const Flags := preload("res://src/sim/flags.gd")
const MENU := "res://src/view/menu/main_menu.tscn"
const GROUPS := MenuUI.GROUPS
const TABS := [["map", "Map"], ["quests", "Quests"], ["bag", "Bag"], ["character", "Character"], ["crew", "Crew"], ["prices", "Prices"], ["fame", "Fame"]]
const PAGES := {"quests": "quests", "bag": "bag", "character": "character", "crew": "crew", "prices": "prices", "fame": "fame"}
## old names, and the parts of the Character page, as pages of their own
const ALSO := {"journal": "quests", "reputation": "fame", "main": "settings", "system": "settings", "loadout": "character", "skills": "character", "you": "character", "combat": "character"}
const TOP := 74.0  ## height of the row of pages

var _root: Control
var _tab := "map"  ## the page that is open, and the one the menu opens on next time
var _part := "loadout"  ## the open part of the Character page
var _screen := ""  ## "" = a page of the game menu, else "settings" / "looks" / "flag" (screens of their own)
var _group := "graphics"  ## the open category of the settings
var _draft: Dictionary = {}  ## the flag being designed (ADR-007), nothing until OK
var _shown := ""  ## what the shell on screen was built for
var _bar_buttons := {}
var _hold: Control  ## where the page lies
var _paper: Control  ## the page
var _back: Control
var _purse: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10


func is_open() -> bool:
	return _root != null


func _map() -> Control:
	return get_tree().get_first_node_in_group("map_screen")


var _steered := false  ## the menu is used with arrows or a pad: something always has the focus
var _had := ""  ## the name of what had it last (pages make their rows anew at every press)


func _process(_delta: float) -> void:
	if not _steered or not is_open() or _screen != "" or not is_instance_valid(_paper):
		return
	var now := get_viewport().gui_get_focus_owner()
	if now != null:
		_had = now.name
		return
	var all: Array = _paper.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.is_visible_in_tree() and not b.disabled and b.focus_mode == Control.FOCUS_ALL)
	var same: Array = all.filter(func(b: Button) -> bool: return b.name == _had)
	var on: Array = all.filter(func(b: Button) -> bool: return b.theme_type_variation == "RowOn")
	for list: Array in [same, on, all]:
		if not list.is_empty():
			list[0].grab_focus()
			return


## The key that opened the game menu closes it, whatever has the focus (a button or the search line would eat Tab).
func _input(event: InputEvent) -> void:
	if is_open():
		if ["ui_up", "ui_down", "ui_left", "ui_right"].any(func(a: String) -> bool: return event.is_action_pressed(a)):
			_steered = true
		elif event is InputEventMouseButton:
			_steered = false
	if is_open() and _screen == "" and event.is_action_pressed("game_menu"):
		close()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if is_open():
		if _screen in ["", "settings"] and (event.is_action_pressed("tab_prev") or event.is_action_pressed("tab_next")):
			var step := 1 if event.is_action_pressed("tab_next") else -1
			var ids: Array = (TABS if _screen == "" else GROUPS).map(func(t: Array) -> String: return t[0])
			var to: String = ids[posmod(ids.find(_tab if _screen == "" else _group) + step, ids.size())]
			if _screen == "":
				_page(to)
			else:
				_pick_group(to)
		elif _screen == "" and _tab == "character" and (event.is_action_pressed("choice_1") or event.is_action_pressed("choice_2") or event.is_action_pressed("choice_3")):
			_page(["loadout", "skills", "you"][1 if event.is_action_pressed("choice_2") else (2 if event.is_action_pressed("choice_3") else 0)])
		elif event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			if _screen in ["flag", "looks"]:
				_page("you")
			else:
				close()
		elif event.is_action_pressed("game_menu") and _screen == "":
			close()
		else:
			return
		get_viewport().set_input_as_handled()
		return
	if get_tree().get_first_node_in_group("player") == null or get_tree().paused or SaveGame.dying:
		return
	if event.is_action_pressed("pause"):
		open("settings")
	elif event.is_action_pressed("game_menu"):
		open()
	elif event.is_action_pressed("map"):
		open("map")
	elif event.is_action_pressed("inventory"):
		open("bag")
	else:
		return
	get_viewport().set_input_as_handled()


## The game menu on the page you last used, or on `which`.
func open(which := "") -> void:
	get_tree().call_group("hud", "menu_open", true)
	get_tree().call_group("version_tag", "hide")
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_page(which if which != "" else _tab)


func close() -> void:
	_leave_map()
	_clear()
	get_tree().call_group("hud", "menu_open", false)
	get_tree().call_group("version_tag", "show")
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _clear() -> void:
	_shown = ""
	_bar_buttons = {}
	if _root:
		_root.queue_free()
		_root = null


func _leave_map() -> void:
	var map := _map()
	if map and map.visible:
		map.close()


func _new_root() -> Control:
	_clear()
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.theme = get_tree().root.theme  # (a CanvasLayer doesn't pass the window's theme down)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.modulate.a = 0.0
	_root.create_tween().tween_property(_root, "modulate:a", 1.0, 0.14)
	return _root


## One call for everything: a page of the game menu ("quests", "bag"...), a part of the Character page ("skills"...) or a
## screen of its own ("settings", "looks", "flag").
func _page(which: String) -> void:
	if which == "controls":
		_group = "controls"
	if which in ["loadout", "skills", "you"]:
		_part = which
	elif which == "combat":
		_part = "skills"
	which = "settings" if which == "controls" else ALSO.get(which, which)
	if which != "map":
		_leave_map()
		get_tree().paused = true  # (the map lets go of the world when it closes: the menu is still open)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().call_group("version_tag", "hide")
	match which:
		"settings":
			_screen = "settings"
			_settings_screen()
			return
		"looks":
			_screen = "looks"
			_looks_screen()
			return
		"flag":
			_screen = "flag"
			_flag_screen()
			return
	_screen = ""
	var before := _tab if _shown == "game" else ""
	_tab = which
	_shell()
	_fill(which, before)


# ---------------------------------------------------------------- the game menu

## The row of pages, once; the pages change under it.
func _shell() -> void:
	if _shown == "game":
		return
	var r := _new_root()
	_shown = "game"
	_back = Control.new()
	_back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_child(_back)
	MenuUI.backdrop(_back)
	_hold = Control.new()
	_hold.name = "Pages"
	_hold.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hold.offset_top = TOP
	_hold.clip_contents = true
	_hold.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_child(_hold)
	var top := PanelContainer.new()
	top.name = "Top"
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_bottom = TOP
	top.add_theme_stylebox_override("panel", MenuUI.Ui.Gilt.make({"fill": Color(MenuUI.Ui.LEATHER, 0.94), "fade": 0.8, "frame": false}, Vector2(28, 10)))
	r.add_child(top)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	top.add_child(row)
	var p := get_tree().get_first_node_in_group("player")
	var who := Label.new()
	who.text = p.title() if p else ""
	who.theme_type_variation = "Tag"
	who.clip_text = true
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(who)
	row.add_child(_key_cap("tab_prev"))
	for t: Array in TABS:
		var b := MenuUI.button(row, tr(t[1]), _page.bind(t[0]))
		b.name = "Tab_" + t[0]
		b.focus_mode = Control.FOCUS_NONE
		_bar_buttons[t[0]] = b
	row.add_child(_key_cap("tab_next"))
	_purse = Label.new()
	_purse.theme_type_variation = "Tag"
	_purse.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_purse.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_purse)


func _key_cap(action: String) -> Label:
	var l := Label.new()
	l.text = MenuUI.key_name(action)
	l.theme_type_variation = "KeyCap"
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


func _fill(which: String, before: String) -> void:
	var p := get_tree().get_first_node_in_group("player")
	for id: String in _bar_buttons:
		_bar_buttons[id].theme_type_variation = "TabActive" if id == which else "TabButton"
	if p and p.get("xp") != null:
		_purse.text = "%s   ·   %s" % [tr("Level %d") % Prog.level_for(p.xp), tr("%d coins") % p.coins]
	var old := _paper
	_paper = null
	if is_instance_valid(old):
		_hold.remove_child(old)
		old.queue_free()
	_back.visible = which != "map"
	if which == "map":
		var map := _map()
		if map and not map.visible:
			map.open()
		return
	_paper = MarginContainer.new()
	_paper.name = "Page_" + which
	for side: Array in [["left", 56], ["right", 56], ["top", 26], ["bottom", 26]]:
		_paper.add_theme_constant_override("margin_" + side[0], side[1])
	_hold.add_child(_paper)
	_paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var page: Control = load("res://src/view/menu/pages/%s.gd" % PAGES[which]).new()
	page.name = "Page"
	page.menu = self
	page.p = p
	_paper.add_child(page)
	page.build()
	if before != which:  # a new page slides in from the side it lies on
		var ids: Array = TABS.map(func(t: Array) -> String: return t[0])
		var way := signf(ids.find(which) - ids.find(before)) if before != "" else 0.0
		_paper.modulate.a = 0.0
		var t := _paper.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t.tween_property(_paper, "modulate:a", 1.0, 0.2)
		if way != 0.0:
			_paper.position.x = way * 70.0
			t.tween_property(_paper, "position:x", 0.0, 0.26)


# ---------------------------------------------------------------- Esc: the settings menu

func _settings_screen() -> void:
	var fresh := _shown != "settings"
	var r := _new_root()
	if not fresh:
		r.modulate.a = 1.0
	_shown = "settings"
	MenuUI.backdrop(r)
	var col := MenuUI.sheet(r, 90)
	var both := HBoxContainer.new()
	both.size_flags_vertical = Control.SIZE_EXPAND_FILL
	both.add_theme_constant_override("separation", 40)
	col.add_child(both)
	var rail := VBoxContainer.new()
	rail.name = "Rail"
	rail.custom_minimum_size = Vector2(270, 0)
	rail.add_theme_constant_override("separation", 8)
	both.add_child(rail)
	var game := Label.new()
	game.text = "Dead Reckoning"
	game.theme_type_variation = "Heading"
	rail.add_child(game)
	MenuUI.flourish(rail, 200.0)
	var rows := [["Resume", tr("Resume"), close],
		["Save", tr("Save"), func() -> void: SaveGame.say(SaveGame.save_new()); close()],
		["Load", tr("Load"), func() -> void:
			SaveGame.open_load_list(get_tree().root, func(path: String) -> void:
				close()
				SaveGame.say(SaveGame.load_game(path)))]]
	if OS.is_debug_build():  # the developer's cheat console (src/view/cheats.gd); release exports don't have it
		rows.append(["Cheats", tr("Cheats (F1)"), func() -> void:
			close()
			get_tree().get_first_node_in_group("cheats").open()])
	rows.append(["Quit", tr("Quit to menu"), quit_to_menu])
	for a: Array in rows:
		var b := MenuUI.button(rail, a[1], a[2])
		b.name = a[0]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if fresh:
		(rail.get_node("Resume") as Button).grab_focus.call_deferred()
		MenuUI.arrive(rail.get_children())
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail.add_child(gap)
	for l: String in ["%s   %s" % [MenuUI.key_name("game_menu"), tr("Map, quests, bag...")], "%s   %s" % [MenuUI.key_name("pause"), tr("Resume")]]:
		rail.add_child(MenuUI._tag(l))
	both.add_child(VSeparator.new())
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	both.add_child(right)
	MenuUI.settings_screen(right, tr, _group, _pick_group, close, true)  # (the same settings as the title screen's: menu_ui.gd)


func _pick_group(g: String) -> void:
	_group = g
	_page("settings")


func quit_to_menu() -> void:
	close()
	get_tree().change_scene_to_file(MENU)


# ---------------------------------------------------------------- your looks, your flag

## Your body, face, hair and clothes (looks_screen.gd).
func _looks_screen() -> void:
	var p := get_tree().get_first_node_in_group("player")
	var r := _new_root()
	MenuUI.backdrop(r)
	var screen: Control = load("res://src/view/menu/looks_screen.gd").new()
	screen.name = "Screen"
	r.add_child(screen)
	screen.open(p.appearance, "Done")
	screen.done.connect(func(look: Dictionary) -> void:
		p.change_appearance(look)
		_page("you"))
	screen.cancelled.connect(_page.bind("you"))


## ADR-005: your order to your Marine unit.
func command(what: String, crew: int) -> void:
	var p := get_tree().get_first_node_in_group("player")
	var gen := get_tree().get_first_node_in_group("world_gen")
	p.marine_order = what
	if what == "escort":
		gen.order.Station(gen.island_index(gen.island_near(p.global_position)))
	else:
		gen.order.PlayerOrder(crew, World.clock.minutes)
	_page("you")


## ADR-007: the flag pop-up. Every button steps to the next choice, so mouse, keys and pad all work.
func _flag_screen() -> void:
	var p := get_tree().get_first_node_in_group("player")
	_draft = p.own_flag.duplicate(true) if not p.own_flag.is_empty() else PirateName.flag(
		{"pattern": "plain", "colors": ["#151515", "#8b1a1a", "#f2f2f2"], "emblem": "skull"})
	var under := _new_root()
	MenuUI.backdrop(under)
	var col := MenuUI.sheet(under, 420)
	MenuUI.heading(col, tr("Raise your flag"))
	var preview := TextureRect.new()
	preview.name = "Preview"
	preview.custom_minimum_size = Vector2(288, 192)
	preview.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	col.add_child(preview)
	var rows: Array = [["pattern", tr("Pattern")], ["color0", tr("First colour")], ["color1", tr("Second colour")],
		["color2", tr("Third colour")], ["emblem", tr("Emblem")]]
	var buttons := {}
	var show := func() -> void:
		preview.texture = ImageTexture.create_from_image(Flags.image(_draft))
		for r: Array in rows:
			var value: String = _draft.colors[int(r[0].right(1))] if r[0].begins_with("color") else _draft[r[0]]
			var word: String = Flags.COLOR_NAMES.get(value, value) if r[0].begins_with("color") else value.replace("_", " ")
			buttons[r[0]].text = "%s:  < %s >" % [r[1], tr(word)]
	for r: Array in rows:
		var key: String = r[0]
		var b := MenuUI.button(col, "", func() -> void:
			var next: Dictionary = _draft.duplicate(true)
			if key.begins_with("color"):
				var i := int(key.right(1))
				next.colors[i] = PirateName.COLOURS[(PirateName.COLOURS.find(next.colors[i]) + 1) % PirateName.COLOURS.size()]
			else:
				var list: Array = Flags.PATTERNS if key == "pattern" else Flags.EMBLEMS
				next[key] = list[(list.find(next[key]) + 1) % list.size()]
			_draft = PirateName.flag(next)
			show.call())
		b.name = "Cycle_" + key
		buttons[key] = b
	show.call()
	if p.serving() != "":
		col.add_child(MenuUI._tag(tr("Raising it means leaving %s.") % p.serving()))
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 12)
	col.add_child(bar)
	MenuUI.button(bar, tr("Random"), func() -> void:
		_draft = PirateName.random_flag()
		show.call()).name = "FlagRandom"
	var ok := MenuUI.button(bar, tr("OK"), func() -> void:
		p.raise_flag(_draft)
		var gen := get_tree().get_first_node_in_group("world_gen")
		if gen:
			gen._fly_flags(p)
		_page("you"))
	ok.name = "FlagOk"
	ok.grab_focus.call_deferred()
	MenuUI.button(bar, tr("Cancel"), _page.bind("you")).name = "FlagCancel"

