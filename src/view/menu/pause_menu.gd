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
const PirateName := preload("res://src/sim/pirate_name.gd")
const Flags := preload("res://src/sim/flags.gd")
const GROUPS := MenuUI.GROUPS
const Combat := preload("res://src/sim/combat.gd")
const TABS := [["journal", "Journal"], ["map", "Map"], ["bag", "Bag"], ["prices", "Prices"], ["combat", "Combat"], ["character", "Character"], ["reputation", "Fame"], ["system", "System"]]

var _root: Control
var _tab := "journal"  ## the page the menu opens on: the last one you used
var _screen := ""  ## "" = a page of the book, else "settings" / "controls" (own screens)
var _group := "interface"  ## the Settings screen's open category
var _from_menu := false  ## the map was opened from the Map tab: closing it comes back here
var _draft: Dictionary = {}  ## the flag being designed (ADR-007), nothing until OK


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10


func is_open() -> bool:
	return _root != null


func _unhandled_input(event: InputEvent) -> void:
	if is_open() and not _screen in ["flag", "looks"] and (event.is_action_pressed("tab_prev") or event.is_action_pressed("tab_next")):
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
			_page("character" if _screen in ["flag", "looks"] else "system")  # Esc backs out of the flag / Settings first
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
	_root.modulate.a = 0.0  # (2026-12-16) pages ease in instead of popping
	_root.create_tween().tween_property(_root, "modulate:a", 1.0, 0.14)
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
	if which == "looks":
		_screen = "looks"
		_looks_screen()
		return
	if which == "flag":
		_screen = "flag"
		_flag_screen()
		return
	_screen = ""
	_tab = which
	_book(which)


# ---------------------------------------------------------------- the Settings screen (not a page of the book)

func _settings_screen() -> void:
	MenuUI.settings_screen(_shell(240), tr, _group, _pick_group, _page.bind("system"), true)  # (the same screen as the title screen's: menu_ui.gd)


func _pick_group(g: String) -> void:
	_group = g
	_page("settings")


## Your body, face, hair and clothes (looks_screen.gd).
func _looks_screen() -> void:
	var p := get_tree().get_first_node_in_group("player")
	var r := _new_root()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.add_child(dim)
	var screen: Control = load("res://src/view/menu/looks_screen.gd").new()
	screen.name = "Screen"
	r.add_child(screen)
	screen.open(p.appearance, "Done")
	screen.done.connect(func(look: Dictionary) -> void:
		p.change_appearance(look)
		_page("character"))
	screen.cancelled.connect(_page.bind("character"))


# ---------------------------------------------------------------- the book

## A dimmed backdrop and a parchment sheet with room for pages; returns the sheet's column.
func _shell(side_margin: int) -> VBoxContainer:
	var r := _new_root()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.add_child(dim)
	return MenuUI.sheet(r, side_margin)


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
	var body := MenuUI.scroll_area(col, 10)
	match which:
		"journal":
			_journal(body)
		"bag":
			_bag(body)
		"prices":
			_prices(body)
		"combat":
			_combat(body)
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


## (2026-12-16) The prices you saw at traders (player.prices_seen: your own eyes only), newest first, and where each
## good sold best: the page a trader plans a voyage with.
func _prices(body: Control) -> void:
	var p := get_tree().get_first_node_in_group("player")
	_heading(body, tr("Prices you have seen"))
	if p == null or p.prices_seen.is_empty():
		_line(body, tr("None yet. A trader shows you their prices when you trade cargo (your boat close by)."), true)
		return
	var today := int(World.clock.minutes / 1440.0)
	var isles: Array = p.prices_seen.keys()
	isles.sort_custom(func(a: String, b: String) -> bool: return int(p.prices_seen[a].day) > int(p.prices_seen[b].day))
	for isl: String in isles:
		var row: Array = []
		for g: String in Errands.goods:
			if p.prices_seen[isl].goods.has(g):
				row.append("%s %d" % [tr(Errands.goods[g].name), int(p.prices_seen[isl].goods[g])])
		_line(body, "%s  (%s):  %s" % [isl, tr("today") if today == int(p.prices_seen[isl].day) else tr("%d days ago") % (today - int(p.prices_seen[isl].day)), "  ·  ".join(row)])
	_heading(body, tr("Best place to sell"))
	for g: String in Errands.goods:
		var best: Dictionary = preload("res://src/sim/trade.gd").best_seen(p.prices_seen, g, "")
		if not best.is_empty():
			_line(body, tr("%s: %d at %s") % [tr(Errands.goods[g].name), best.price, best.island])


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
		elif it.get("kind") in ["weapon", "gun"]:
			MenuUI.button(row, tr("In your hand") if p.weapon == id else tr("Hold  (damage %d)") % int(it.damage), func() -> void:
				p.select_weapon(id)
				_page("bag")).name = "Hold_" + id


## ADR-008: your rank, and a column of mastery, points and moves for each fighting style.
func _combat(body: Control) -> void:
	var p := get_tree().get_first_node_in_group("player")
	_heading(body, tr("Rank: %s") % tr(str(Combat.rank(p.power()).name)) + "  ·  " + tr("Power %d") % int(round(p.power())))
	_line(body, tr("%s strike   ·   %s heavy blow (breaks guard)   ·   %s guard, press just before a blow to parry   ·   %s dodge   ·   %s and %s abilities") % [
		MenuUI.key_name("attack"), MenuUI.key_name("heavy"), MenuUI.key_name("block"), MenuUI.key_name("dodge"), MenuUI.key_name("ability_1"), MenuUI.key_name("ability_2")])
	_line(body, tr("A yellow warning can be parried. A red one cannot: get out of the way."), true)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 24)
	body.add_child(columns)
	for style: String in Combat.cfg().styles:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 6)
		columns.add_child(col)
		_heading(col, tr("%s mastery %d") % [tr(Combat.cfg().styles[style].name), p.fight.level(style)])
		var at: Array = Combat.progress(int(p.fight.xp[style]))
		_line(col, (tr("%d / %d to the next level") % at if at[1] > 0 else tr("Mastered")) + "\n" + tr("Points to spend: %d") % p.fight.points(style))
		for perk: Dictionary in Combat.cfg().styles[style].perks:
			var have: int = p.fight.ranks_of(perk.id)
			var kind := tr("ability, %d stamina") % int(perk.cost) if perk.has("cost") else "%d / %d" % [have, int(perk.ranks)]
			var b := MenuUI.button(col, "%s  (%s)%s" % [tr(perk.name), kind, "   +" if Combat.can_buy(perk.id, p.fight.xp, p.fight.perks) else ""],
				func() -> void:
					p.fight.buy(perk.id)
					_page("combat"))
			b.name = "Perk_" + perk.id
			b.disabled = not Combat.can_buy(perk.id, p.fight.xp, p.fight.perks)
			b.autowrap_mode = TextServer.AUTOWRAP_WORD
			_line(col, tr(perk.text) + ("   " + tr("Learned.") if have > 0 and perk.has("cost") else ""), true)


func _character(body: Control) -> void:  # ADR-004 R1: level, experience, stats to raise
	var p := get_tree().get_first_node_in_group("player")
	var at: Vector2i = Prog.progress(p.xp)
	_allegiance(body, p)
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
	_heading(body, tr("Power %d") % int(round(p.power())) + "  ·  " + tr(str(Combat.rank(p.power()).name)))
	_line(body, tr("You alone: %.1f   ·   your crew: %.1f   (a lone pirate is about 1; a small crew's captain about 20)") % [p.own_power(), p.crew_power()])
	var ship: Dictionary = Order.ship(p.ship_class)
	var ups: Array = []
	for u: String in p.upgrades:
		if int(p.upgrades[u]) > 0:
			ups.append("%s %d" % [tr(u.capitalize()), int(p.upgrades[u])])
	_line(body, tr("Your ship: %s") % tr(String(ship.get("label", p.ship_class))) + (("   ·   " + ", ".join(ups)) if not ups.is_empty() else ""))


## ADR-007: who you are and who you sail for.
func _allegiance(body: Control, p: Node) -> void:
	_heading(body, p.title())
	if p.flag_up:
		_line(body, tr("Captain of your own crew") if not p.crew.is_empty() else tr("Solo pirate"))
	elif p.serving() != "":
		_line(body, tr("You serve %s") % p.serving())
	_service(body, p)
	MenuUI.button(body, tr("Change your looks"), _page.bind("looks")).name = "ChangeLooks"
	MenuUI.button(body, tr("Change your flag") if p.flag_up else tr("Raise your flag"), _page.bind("flag")).name = "RaiseFlag"
	if p.flag_up:
		MenuUI.button(body, tr("Take your flag down"), func() -> void:
			p.strike_flag()
			_page("character")).name = "StrikeFlag"
	elif p.serving() != "":
		var text := tr("Leave %s") % p.serving()
		if "navy" in p.member_of:
			text += "  " + tr("(desertion)")
		MenuUI.button(body, text, func() -> void:
			p.leave_service()
			_page("character")).name = "LeaveService"


## ADR-005: your letter, your Marine rank, pay and unit, or the officers of the crew you sail with.
func _service(body: Control, p: Node) -> void:
	var gen := get_tree().get_first_node_in_group("world_gen")
	if gen == null or gen.order == null:
		return
	if p.corsair:
		_line(body, tr("You hold a letter of marque."))
	if p.pirate_crew >= 0:
		var officers: Array = gen.order.CrewInfo(p.pirate_crew).get("officers", [])
		if not officers.is_empty():
			_line(body, tr("With them: %s.") % ", ".join(officers.map(func(o: Dictionary) -> String: return "%s %s" % [tr(String(o.post)), o.name])))
	if not "navy" in p.member_of:
		return
	var honour: float = p.reputation.get("navy", 0.0)
	_line(body, tr("%s, paid %d coins every %d days") % [tr(Order.marine_rank(honour, p.marine_post)), Order.salary(honour, p.marine_post), int(Order.cfg().marines.salary.every_days)])
	var unit: Dictionary = gen.order.UnitInfo(gen.order.PlayerUnit) if gen.order.PlayerUnit >= 0 else {}
	if unit.is_empty():
		return
	var doing := tr("patrolling its islands")
	if p.marine_order == "escort":
		doing = tr("sailing with you")
	elif p.marine_order == "hunt" and int(unit.hunt) >= 0:
		doing = tr("hunting %s") % String(gen.order.CrewInfo(int(unit.hunt)).get("name", "")).capitalize()
	_line(body, tr("Your unit: %d soldiers, %s.") % [int(unit.crew), doing])
	MenuUI.button(body, tr("Order: sail with me"), command.bind("escort", -1)).name = "OrderEscort"
	MenuUI.button(body, tr("Order: patrol your islands"), command.bind("patrol", -1)).name = "OrderPatrol"
	var island: int = gen.island_index(gen.island_near(p.global_position))
	if island >= 0:  # only crews you can read about on the board here
		for c: Dictionary in gen.order.KnownAt(island, World.clock.minutes, 4).filter(func(x: Dictionary) -> bool: return not x.corsair).slice(0, 2):
			MenuUI.button(body, tr("Order: hunt %s") % String(c.name).capitalize(), command.bind("hunt", int(c.id)))


## Your order to your Marine unit.
func command(what: String, crew: int) -> void:
	var p := get_tree().get_first_node_in_group("player")
	var gen := get_tree().get_first_node_in_group("world_gen")
	p.marine_order = what
	if what == "escort":
		gen.order.Station(gen.island_index(gen.island_near(p.global_position)))
	else:
		gen.order.PlayerOrder(crew, World.clock.minutes)
	_page("character")


## ADR-007: the flag pop-up. Every button steps to the next choice, so mouse, keys and pad all work.
func _flag_screen() -> void:
	var p := get_tree().get_first_node_in_group("player")
	_draft = p.own_flag.duplicate(true) if not p.own_flag.is_empty() else PirateName.flag(
		{"pattern": "plain", "colors": ["#151515", "#8b1a1a", "#f2f2f2"], "emblem": "skull"})
	var col := _shell(420)
	var title := Label.new()
	title.text = tr("Raise your flag")
	title.theme_type_variation = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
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
		_line(col, tr("Raising it means leaving %s.") % p.serving())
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
		_page("character"))
	ok.name = "FlagOk"
	ok.grab_focus.call_deferred()
	MenuUI.button(bar, tr("Cancel"), _page.bind("character")).name = "FlagCancel"


## What the world knows of you: your own knowledge (the information rule), per crew and law.
func _fame(body: Control) -> void:
	var p := get_tree().get_first_node_in_group("player")
	var gen := get_tree().get_first_node_in_group("world_gen")
	_heading(body, p.title())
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
	MenuUI.button(v, tr("Save"), func() -> void: SaveGame.say(SaveGame.save_new()); close())
	MenuUI.button(v, tr("Load"), func() -> void:
		close()
		SaveGame.open_load_list(get_tree().root, func(path: String) -> void: SaveGame.say(SaveGame.load_game(path))))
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
