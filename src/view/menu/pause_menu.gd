extends CanvasLayer
## Autoload "Pause": Esc / (Start) in the game opens the GAME MENU (Ubisoft-style: a full-screen book with a tab bar,
## Q / E (LB / RB) turn the pages): Journal, Map, Bag, Character, Fame, System. Settings and Controls are NOT pages of it:
## they are their own screens (reached from System, Esc goes back). The world pauses while it is open
## (it also lets the AI reflect on low-end PCs, see reflection.gd).

const MenuUI := preload("res://src/view/menu/menu_ui.gd")
const Prog := preload("res://src/sim/progression.gd")
const Factions := preload("res://src/sim/factions.gd")
const Order := preload("res://src/sim/order.gd")
const MENU := "res://src/view/menu/main_menu.tscn"
const GROUPS := [["interface", "Interface"], ["graphics", "Graphics"], ["audio", "Audio"], ["controls", "Controls"], ["game", "Game"]]
const TABS := [["journal", "Journal"], ["map", "Map"], ["bag", "Bag"], ["character", "Character"], ["reputation", "Fame"], ["system", "System"]]

var _root: Control
var _tab := "journal"  ## the page the menu opens on: the last one you used
var _screen := ""  ## "" = a page of the book, else "settings" / "controls" (own screens)
var _group := "interface"  ## the Settings screen's open category
var _from_menu := false  ## the map was opened from the Map tab: closing it comes back here


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10


func is_open() -> bool:
	return _root != null


func _unhandled_input(event: InputEvent) -> void:
	if is_open() and (event.is_action_pressed("tab_prev") or event.is_action_pressed("tab_next")):
		var step := 1 if event.is_action_pressed("tab_next") else -1
		var list: Array = TABS if _screen == "" else GROUPS
		var ids: Array = list.map(func(t: Array) -> String: return t[0])
		var now: String = _tab if _screen == "" else _group
		var to: String = ids[posmod(ids.find(now) + step, ids.size())]
		if _screen == "":
			_page(to)
		else:
			_group = to
			_page("settings")
		get_viewport().set_input_as_handled()
		return
	if not event.is_action_pressed("pause"):
		return
	if is_open():
		if _screen != "":
			_page("system")  # Esc backs out of Settings / Controls first
		else:
			close()
	elif get_tree().get_first_node_in_group("player") and not get_tree().paused:
		open()
	get_viewport().set_input_as_handled()


func open() -> void:
	get_tree().call_group("hud", "menu_open", true)
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_page(_tab if _tab != "map" else "journal")


func close() -> void:
	_clear()
	_from_menu = false
	get_tree().call_group("hud", "menu_open", false)
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _clear() -> void:
	if _root:
		_root.queue_free()
		_root = null


func _new_root() -> Control:
	_clear()
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.theme = get_tree().root.theme  # (a CanvasLayer doesn't pass the window's theme down)
	add_child(_root)
	return _root


## One call for everything: a page of the book ("journal", "bag", ..., "system") or an own screen ("settings", "controls").
func _page(which: String) -> void:
	if which == "main":
		which = "system"
	if which == "map":
		_open_map()
		return
	if which == "controls":
		_group = "controls"
		which = "settings"
	if which == "settings":
		_screen = "settings"
		_settings_screen()
		return
	_screen = ""
	_tab = which
	_book(which)


# ---------------------------------------------------------------- the Settings screen (not a page of the book)

func _settings_screen() -> void:
	var col := _shell(240)
	var title := Label.new()
	title.text = tr("Settings")
	title.theme_type_variation = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 6)
	col.add_child(bar)
	bar.add_child(_hint(MenuUI.key_name("tab_prev")))
	for g: Array in GROUPS:
		var b := MenuUI.button(bar, tr(g[1]), func() -> void:
			_group = g[0]
			_page("settings"))
		b.name = "Group_" + g[0]
		b.theme_type_variation = "TabActive" if g[0] == _group else "TabButton"
		b.focus_mode = Control.FOCUS_NONE
	bar.add_child(_hint(MenuUI.key_name("tab_next")))
	col.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 12)
	scroll.add_child(v)
	MenuUI.settings_rows(v, tr, _group)
	if _group == "controls":
		var l := Label.new()
		l.text = tr("CONTROLS_TEXT")
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		v.add_child(l)
	if _group == "game":
		_line(v, tr("This world's own settings"), true)
		MenuUI.world_rows(v, tr, true)  # a change asks first
	MenuUI.button(col, tr("Back"), _page.bind("system")).grab_focus.call_deferred()


# ---------------------------------------------------------------- the book

## A dimmed backdrop and a parchment sheet with room for pages; returns the sheet's column.
func _shell(side_margin: int) -> VBoxContainer:
	var r := _new_root()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.add_child(dim)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, side_margin)
	for side: String in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 60)
	r.add_child(margin)
	var sheet := PanelContainer.new()
	margin.add_child(sheet)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	sheet.add_child(col)
	return col


func _book(which: String) -> void:
	var col := _shell(110)
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 6)
	col.add_child(bar)
	bar.add_child(_hint(MenuUI.key_name("tab_prev")))
	for t: Array in TABS:
		var b := MenuUI.button(bar, tr(t[1]), _page.bind(t[0]))
		b.name = "Tab_" + t[0]
		b.theme_type_variation = "TabActive" if t[0] == which else "TabButton"
		b.focus_mode = Control.FOCUS_NONE
	bar.add_child(_hint(MenuUI.key_name("tab_next")))
	col.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)
	match which:
		"journal":
			_journal(body)
		"bag":
			_bag(body)
		"character":
			_character(body)
		"reputation":
			_fame(body)
		"system":
			_system(body)
	var foot := Label.new()
	foot.theme_type_variation = "Tag"
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foot.text = "%s  %s      %s / %s  %s" % [MenuUI.key_name("pause"), tr("Resume"), MenuUI.key_name("tab_prev"), MenuUI.key_name("tab_next"), tr("Turn the page")]
	col.add_child(foot)
	var first := body.find_children("*", "Button", true, false)
	if not first.is_empty():
		(first[0] as Button).grab_focus.call_deferred()


func _hint(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "Tag"
	return l


func _heading(body: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "Title"
	l.add_theme_font_size_override("font_size", 32)
	body.add_child(l)


func _line(body: Control, text: String, muted: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	if muted:
		l.theme_type_variation = "Tag"
	body.add_child(l)
	return l


func _journal(body: Control) -> void:
	_heading(body, tr("Missions"))
	var lines := (Quests.log_text() + Errands.log_text()).strip_edges().split("\n", false)
	if lines.is_empty():
		_line(body, tr("Nothing to do yet. Talk to people: they know what needs doing."), true)
	for l in lines:
		_line(body, l.replace("•", "◆"))
	var done: Array = Quests.quests.filter(func(q: Dictionary) -> bool: return Quests.state.get(q.id) == "done")
	if not done.is_empty():
		_heading(body, tr("Finished"))
		for q: Dictionary in done:
			_line(body, "✓ " + tr(q.title), true)


func _bag(body: Control) -> void:
	var p := get_tree().get_first_node_in_group("player")
	_heading(body, tr("Your bag"))
	_line(body, tr("%d coins") % p.coins)
	if p.bag.is_empty():
		_line(body, tr("Empty. Traders sell food, bandages and weapons."), true)
	for id: String in p.bag:
		var it: Dictionary = Errands.items.items.get(id, {})
		var row := HBoxContainer.new()
		body.add_child(row)
		var name_label := Label.new()
		var shown_name: String = tr(it.get("name", id))
		name_label.text = "%s  x%d" % [shown_name.substr(0, 1).to_upper() + shown_name.substr(1), p.bag[id]]
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		if it.get("kind") in ["food", "medicine"]:
			MenuUI.button(row, tr("Use  (+%d HP)") % int(it.heal), func() -> void:
				Errands.use_item(id)
				_page("bag")).name = "Use_" + id
		elif it.get("kind") == "weapon":
			var w := Label.new()
			w.text = tr("your punches +%d") % int(it.damage)
			w.theme_type_variation = "Tag"
			row.add_child(w)


func _character(body: Control) -> void:  # ADR-004 R1: level, experience, stats to raise
	var p := get_tree().get_first_node_in_group("player")
	var at: Vector2i = Prog.progress(p.xp)
	_heading(body, tr("Level %d") % Prog.level_for(p.xp))
	_line(body, tr("%d / %d XP   ·   Points to spend: %d") % [at.x, at.y, p.points])
	var says := {"strength": tr("hits harder"), "toughness": tr("more health"), "agility": tr("dodge again sooner"), "seamanship": tr("sail faster"), "charisma": tr("better prices")}
	for stat: String in Prog.cfg().stats:
		var b := MenuUI.button(body, "%s  %d   (%s)%s" % [tr(stat.capitalize()), int(p.stats[stat]), says.get(stat, ""), "   +" if p.points > 0 else ""],
			func() -> void:
				p.raise_stat(stat)
				_page("character"))
		b.name = "Raise_" + stat
		b.disabled = p.points <= 0
	# ADR-005: how strong you are in a fight (you alone, plus a crew at your back), and the ship you sail
	_heading(body, tr("Power %d") % int(round(p.power())))
	_line(body, tr("You alone: %.1f   ·   your crew: %.1f   (a lone pirate is about 1; a small crew's captain about 20)") % [p.own_power(), p.crew_power()])
	var ship: Dictionary = Order.ship(p.ship_class)
	var ups: Array = []
	for u: String in p.upgrades:
		if int(p.upgrades[u]) > 0:
			ups.append("%s %d" % [tr(u.capitalize()), int(p.upgrades[u])])
	_line(body, tr("Your ship: %s") % tr(String(ship.get("label", p.ship_class))) + (("   ·   " + ", ".join(ups)) if not ups.is_empty() else ""))


## What the world knows of you: your own knowledge (the information rule), per crew and law.
func _fame(body: Control) -> void:
	var p := get_tree().get_first_node_in_group("player")
	var gen := get_tree().get_first_node_in_group("world_gen")
	_heading(body, tr("Your name"))
	var ids: Array = p.reputation.keys()
	for id: String in p.member_of:
		if not id in ids:
			ids.append(id)
	for id: String in p.bounty:
		if not id in ids:
			ids.append(id)
	ids.sort_custom(func(a: String, b: String) -> bool: return p.reputation.get(a, 0.0) > p.reputation.get(b, 0.0))
	var shown := 0
	for id: String in ids:
		if gen == null or not gen.politics.get("factions", {}).has(id):
			continue
		var f: Dictionary = gen.politics.factions[id]
		var t := "%s:  %+d" % [f.name.capitalize(), int(p.reputation.get(id, 0.0))]
		if id in p.member_of:
			t += "   ·   " + tr("you are %s") % Factions.rank(gen.faction_config, f, p.reputation.get(id, 0.0))
		if p.bounty.get(id, 0.0) > 0.0:
			t += "   ·   " + tr("bounty %d") % int(p.bounty[id])
		_line(body, t)
		shown += 1
	if shown == 0:
		_line(body, tr("Nobody knows your name yet."), true)
	if gen == null or gen.order == null:
		return
	# ADR-005: your place in the world order
	if p.marine_post != "" or "navy" in p.member_of:
		_line(body, tr("The Marines: %s") % tr(Order.marine_rank(p.reputation.get("navy", 0.0), p.marine_post)))
	if int(p.pirate_crew) >= 0:
		var crew: Dictionary = gen.order.CrewInfo(int(p.pirate_crew))
		if not crew.is_empty():
			_line(body, tr("Your crew: %s, captain %s   ·   you are %s") % [String(crew.name).capitalize(), crew.captain.name, tr(Order.pirate_post(p.crew_standing))])
	# Who is famous at sea: the Marines' top brass (everyone hears of them) and the pirates known where you are
	_heading(body, tr("Famous at sea"))
	var top := [Order.cfg().marines.posts.vice_admiral.label, Order.cfg().marines.posts.admiral.label, Order.cfg().marines.posts.commander.label]
	var brass := 0
	for n: Dictionary in gen.order.Notables(400):
		if brass < 5 and top.any(func(l: String) -> bool: return String(n.what).begins_with(l)):
			_line(body, "%s  —  %s" % [n.title, n.what])
			brass += 1
	var here: int = gen.island_index(gen.island_near(p.global_position))
	var heard: Array = gen.order.KnownAt(here, World.clock.minutes, 6) if here >= 0 else []
	for c: Dictionary in heard:
		_line(body, "%s  —  %s %s (%s)   ·   %s %s" % [c.captain.title, tr("captain of"), String(c.name).capitalize(), tr(String(c.tier_label)), Errands._money(float(c.bounty)), tr("coins")])
	if brass == 0 and heard.is_empty():
		_line(body, tr("You haven't heard of anyone yet."), true)


func _system(body: Control) -> void:
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(380, 0)
	v.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_theme_constant_override("separation", 10)
	body.add_child(v)
	MenuUI.button(v, tr("Resume"), close)
	MenuUI.button(v, tr("Save"), func() -> void: SaveGame.say(SaveGame.save_game()); close())
	MenuUI.button(v, tr("Load"), func() -> void: close(); SaveGame.say(SaveGame.load_game()))
	MenuUI.button(v, tr("Settings"), _page.bind("settings"))
	if OS.is_debug_build():  # the developer's cheat console (src/view/cheats.gd); release exports don't have it
		MenuUI.button(v, tr("Cheats (F1)"), func() -> void:
			close()
			get_tree().get_first_node_in_group("cheats").open())
	MenuUI.button(v, tr("Quit to menu"), quit_to_menu)


## The Map tab: the map is its own full screen; closing it brings you back to the book.
func _open_map() -> void:
	var map := get_tree().get_first_node_in_group("map_screen")
	if map == null:
		return
	_clear()
	_from_menu = true
	get_tree().call_group("hud", "menu_open", false)  # the map is its own screen
	map.closed.connect(_map_closed, CONNECT_ONE_SHOT)
	map.open()


func _map_closed() -> void:
	if _from_menu:
		_from_menu = false
		open()


func quit_to_menu() -> void:
	close()
	get_tree().change_scene_to_file(MENU)
