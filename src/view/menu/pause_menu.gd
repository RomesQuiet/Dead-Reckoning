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
	get_tree().call_group("version_tag", "hide")
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_page(_tab if _tab != "map" else "journal")


func close() -> void:
	_clear()
	_from_menu = false
	get_tree().call_group("hud", "menu_open", false)
	get_tree().call_group("version_tag", "show")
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
	MenuUI.backdrop(r)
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
	MenuUI.backdrop(r)
	return MenuUI.sheet(r, side_margin)


## The rail of sections on the left, the open one on the right under its title.
func _book(which: String) -> void:
	var p := get_tree().get_first_node_in_group("player")
	var both := HBoxContainer.new()
	both.size_flags_vertical = Control.SIZE_EXPAND_FILL
	both.add_theme_constant_override("separation", 34)
	var page := _shell(90)
	page.add_child(both)
	var rail := VBoxContainer.new()
	rail.custom_minimum_size = Vector2(232, 0)
	rail.add_theme_constant_override("separation", 5)
	both.add_child(rail)
	if p != null and p.get("xp") != null:
		var who := Label.new()
		who.text = p.title()
		who.theme_type_variation = "Heading"
		who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		who.autowrap_mode = TextServer.AUTOWRAP_WORD
		rail.add_child(who)
		var purse := _hint("%s   ·   %s" % [tr("Level %d") % Prog.level_for(p.xp), tr("%d coins") % p.coins])
		purse.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rail.add_child(purse)
	MenuUI.flourish(rail, 232.0)
	for t: Array in TABS:
		var b := MenuUI.button(rail, tr(t[1]), _page.bind(t[0]))
		b.name = "Tab_" + t[0]
		b.theme_type_variation = "TabActive" if t[0] == which else "TabButton"
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		if t[0] == which:  # a leaf points at the open one
			b.draw.connect(func() -> void: MenuUI.Ui.ornament(b, "pointer", Vector2(b.size.x - 26.0, b.size.y / 2.0), 44.0, Color.WHITE, true))
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail.add_child(gap)
	for l: String in ["%s / %s   %s" % [MenuUI.key_name("tab_prev"), MenuUI.key_name("tab_next"), tr("Turn the page")], "%s   %s" % [MenuUI.key_name("pause"), tr("Resume")]]:
		var foot := _hint(l)
		foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rail.add_child(foot)
	both.add_child(VSeparator.new())
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 8)
	both.add_child(col)
	for t: Array in TABS:
		if t[0] == which:
			MenuUI.heading(col, tr(t[1]))
	var body := MenuUI.scroll_area(col, 12)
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
	l.theme_type_variation = "Heading"
	body.add_child(l)


func _line(body: Control, text: String, muted: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	if muted:
		l.theme_type_variation = "Tag"
	body.add_child(l)
	return l


## A story as you would tell it: what happened so far, what you know, whom you could suspect, what comes next.
func _story(body: Control, s: Dictionary) -> void:
	var tale: Node = Errands.stories
	var c := MenuUI.card(body, str(s.title))
	_line(c, tr(tale.PARTS[int(s.act)]), true)
	_line(c, "\n".join(s.log))
	_line(c, "â—† " + tale.goal(s))
	if not s.known.is_empty():
		_line(c, tr("What you know: %s.") % ". ".join(s.known))
	if not s.truth in ["you", "payer"]:
		_line(c, tr("Who it could be:"), true)
		for who: Array in tale.suspects(s):
			_line(c, "%s: %s" % who)
		if not s.crew.is_empty():
			_line(c, tr("%s alone, with nobody's help") % str(s.crew.captain))

func _journal(body: Control) -> void:
	var me := get_tree().get_first_node_in_group("player")
	for key: String in me.stories if me else {}:
		_story(body, me.stories[key])
	var now := MenuUI.card(body, tr("Small jobs") if me and not me.stories.is_empty() else tr("Missions"))
	var lines := (Quests.log_text() + Errands.log_text()).strip_edges().split("\n", false)
	if lines.is_empty() and me and not me.stories.is_empty():
		_line(now, tr("None just now."), true)
	elif lines.is_empty():
		_line(now, tr("Nothing to do yet. Talk to people: they know what needs doing."), true)
	for l in lines:
		_line(now, l.replace("•", "◆"))
	if me and not me.stories_told.is_empty():
		var told := MenuUI.card(body, tr("Stories you were in"))
		for key: String in me.stories_told:
			_line(told, "âœ“ %s: %s" % [me.stories_told[key].title, me.stories_told[key].end])
			if not me.stories_told[key].log.is_empty():
				_line(told, str(me.stories_told[key].log[-1]), true)
	var done: Array = Quests.quests.filter(func(q: Dictionary) -> bool: return Quests.state.get(q.id) == "done")
	if not done.is_empty():
		var past := MenuUI.card(body, tr("Finished"))
		for q: Dictionary in done:
			_line(past, "✓ " + tr(q.title), true)


## (2026-12-16) The prices you saw at traders (player.prices_seen: your own eyes only), newest first, and where each
## good sold best: the page a trader plans a voyage with.
func _prices(body: Control) -> void:
	var p := get_tree().get_first_node_in_group("player")
	if p == null or p.prices_seen.is_empty():
		_line(body, tr("None yet. A trader shows you their prices when you trade cargo (your boat close by)."), true)
		return
	var today := int(World.clock.minutes / 1440.0)
	var isles: Array = p.prices_seen.keys()
	isles.sort_custom(func(a: String, b: String) -> bool: return int(p.prices_seen[a].day) > int(p.prices_seen[b].day))
	var seen := MenuUI.card(body, tr("Prices you have seen"))
	var wares: Array = Errands.goods.keys().filter(func(g: String) -> bool: return isles.any(func(isl: String) -> bool: return p.prices_seen[isl].goods.has(g)))
	var table := MenuUI.columns(seen, 2 + wares.size(), 18)  # an island a row, a ware a column, the dearest place in gold
	for head: String in ["", ""] + wares.map(func(g: String) -> String: return tr(Errands.goods[g].name)):
		_cell(table, head, true)
	for isl: String in isles:
		_cell(table, isl, false, HORIZONTAL_ALIGNMENT_LEFT)
		_cell(table, tr("today") if today == int(p.prices_seen[isl].day) else tr("%d days ago") % (today - int(p.prices_seen[isl].day)), true, HORIZONTAL_ALIGNMENT_LEFT)
		for g: String in wares:
			var c := _cell(table, str(int(p.prices_seen[isl].goods[g])) if p.prices_seen[isl].goods.has(g) else "–")
			if isl == preload("res://src/sim/trade.gd").best_seen(p.prices_seen, g, "").get("island", ""):
				c.add_theme_color_override("font_color", MenuUI.Ui.BRASS_LIGHT)
	var sell := MenuUI.card(body, tr("Best place to sell"))
	for g: String in Errands.goods:
		var best: Dictionary = preload("res://src/sim/trade.gd").best_seen(p.prices_seen, g, "")
		if not best.is_empty():
			_line(sell, tr("%s: %d at %s") % [tr(Errands.goods[g].name), best.price, best.island])


func _cell(table: Control, text: String, muted := false, align := HORIZONTAL_ALIGNMENT_RIGHT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if muted:
		l.theme_type_variation = "Tag"
	table.add_child(l)
	return l


## A card for each thing you carry: what it is, how many, what you can do with it.
func _bag(body: Control) -> void:
	var p := get_tree().get_first_node_in_group("player")
	if p.bag.is_empty():
		_line(MenuUI.card(body), tr("Empty. Traders sell food, bandages and weapons."), true)
	var grid := MenuUI.columns(body, 3)
	var ids: Array = p.bag.keys()  # (weapons first, in the order of your slots; then what they fire; then what heals)
	var bar: Array = p.hotbar()
	var rank := func(id: String) -> int: return bar.find(id) if id in bar else 100 + ["ammo", "medicine", "food"].find(str(Errands.items.items.get(id, {}).get("kind", "")))
	ids.sort_custom(func(a: String, b: String) -> bool: return rank.call(a) < rank.call(b) or rank.call(a) == rank.call(b) and a < b)
	for id: String in ids:
		var it: Dictionary = Errands.items.items.get(id, {})
		var shown_name: String = tr(it.get("name", id))
		var c := MenuUI.card(grid)
		var top := HBoxContainer.new()
		c.add_child(top)
		var pic := Control.new()
		pic.custom_minimum_size = Vector2(54, 54)
		pic.draw.connect(_picture.bind(pic, str(it.get("look", it.get("kind", ""))), p.weapon == id))
		top.add_child(pic)
		var words := VBoxContainer.new()
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.add_theme_constant_override("separation", 0)
		top.add_child(words)
		var name_label := Label.new()
		name_label.text = shown_name.substr(0, 1).to_upper() + shown_name.substr(1)
		name_label.theme_type_variation = "Heading"
		words.add_child(name_label)
		_line(words, "x%d" % p.bag[id], true)
		for row: Array in preload("res://src/sim/trade.gd").specs(Errands.items, id):
			_line(c, "%s: %s" % [tr(row[0]), tr(row[1])], true)
		if it.get("kind") in ["food", "medicine"]:
			MenuUI.button(c, tr("Use  (+%d HP)") % int(it.heal), func() -> void:
				Errands.use_item(id)
				_page("bag")).name = "Use_" + id
		elif it.get("kind") in ["weapon", "gun", "thrown"]:
			MenuUI.button(c, tr("In your hand") if p.weapon == id else tr("Hold  (damage %d)") % int(it.damage), func() -> void:
				p.select_weapon("" if p.weapon == id else id)
				_page("bag")).name = "Hold_" + id
			var at: int = p.bar_order.find(id)
			if at > 0:  # (your slots, your order)
				MenuUI.button(c, tr("One slot forward  (now %d)") % (at + 2), func() -> void:
					p.bar_order.erase(id)
					p.bar_order.insert(at - 1, id)
					_page("bag")).name = "Slot_" + id
		var many := int(p.bag[id])
		var put := HBoxContainer.new()
		c.add_child(put)
		for how: Array in [[tr("Drop"), 1]] + ([[tr("Drop all"), many]] if many > 1 else []):
			MenuUI.button(put, how[0], func() -> void:
				var why: String = preload("res://src/view/drops.gd").drop(p, id, how[1])
				if why != "":
					SaveGame.say(tr(why))
				_page("bag")
				if why != "":
					_line(_root, tr(why))).name = "Drop%d_%s" % [how[1], id]


const Frame := preload("res://src/view/hud_frame.gd")


## A thing's picture on its card, in a small gold ring.
func _picture(on: Control, look: String, held: bool) -> void:
	var c := on.size / 2.0
	on.draw_circle(c, 25.0, Color(0.03, 0.015, 0.01, 0.9))
	on.draw_arc(c, 25.0, 0.0, TAU, 40, MenuUI.Ui.BRASS_LIGHT if held else MenuUI.Ui.BRASS, 2.0, true)
	Frame.picture(on, c, look, MenuUI.Ui.BRASS_LIGHT if held else MenuUI.Ui.TEXT)


## ADR-008: your rank, and a column of mastery, points and moves for each fighting style.
func _combat(body: Control) -> void:
	var p := get_tree().get_first_node_in_group("player")
	var top := MenuUI.card(body, tr("Rank: %s") % tr(str(Combat.rank(p.power()).name)) + "  ·  " + tr("Power %d") % int(round(p.power())))
	_line(top, tr("%s strike   ·   %s heavy blow (breaks guard)   ·   %s guard, press just before a blow to parry   ·   %s dodge   ·   %s and %s abilities") % [
		MenuUI.key_name("attack"), MenuUI.key_name("heavy"), MenuUI.key_name("block"), MenuUI.key_name("dodge"), MenuUI.key_name("ability_1"), MenuUI.key_name("ability_2")])
	_line(top, tr("A yellow warning can be parried. A red one cannot: get out of the way."), true)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 14)
	body.add_child(columns)
	for style: String in Combat.cfg().styles:
		var col := MenuUI.card(columns)
		_heading(col, tr("%s mastery %d") % [tr(Combat.cfg().styles[style].name), p.fight.level(style)])
		var at: Array = Combat.progress(int(p.fight.xp[style]))
		_line(col, (tr("%d / %d to the next level") % at if at[1] > 0 else tr("Mastered")) + "\n" + tr("Points to spend: %d") % p.fight.points(style))
		for slot in 2:
			_technique(col, p, style, slot)
		for perk: Dictionary in Combat.cfg().styles[style].perks:
			var have: int = p.fight.ranks_of(perk.id)
			var b := MenuUI.button(col, "%s  (%d / %d)%s" % [tr(perk.name), have, int(perk.ranks), "   +" if Combat.can_buy(perk.id, p.fight.xp, p.fight.perks) else ""],
				func() -> void:
					p.fight.buy(perk.id)
					_page("combat"))
			b.name = "Perk_" + perk.id
			b.disabled = not Combat.can_buy(perk.id, p.fight.xp, p.fight.perks)
			b.autowrap_mode = TextServer.AUTOWRAP_WORD
			_line(col, tr(perk.text), true)


## One of your techniques (ADR-010): its key, what it is and costs; click the move to change it, a twist to add or drop it.
func _technique(col: Control, p: Node, style: String, slot: int) -> void:
	var at: int = p.fight.level(style)
	var made: Dictionary = p.fight.made[style][slot]
	var built := Combat.build(made)
	var open := Combat.open_bases(style, at)
	var next: Array = Combat.cfg().styles[style].bases.filter(func(b: Dictionary) -> bool: return int(b.from) > at)
	var what: String = "%s  (%d)" % [tr(str(built.name)), int(built.cost)] if not built.is_empty() else tr("(nothing yet)")
	var b := MenuUI.button(col, "%s:  %s" % [MenuUI.key_name("ability_%d" % (slot + 1)), what], func() -> void:
		var i := open.map(func(o: Dictionary) -> String: return o.id).find(made.base)
		p.fight.set_technique(style, slot, open[(i + 1) % open.size()].id, [])
		_page("combat"))
	b.name = "Move_%s_%d" % [style, slot]
	b.disabled = open.size() < 2 and made.base != ""
	b.autowrap_mode = TextServer.AUTOWRAP_WORD
	if not built.is_empty():
		_line(col, tr(str(built.text)), true)
	elif not next.is_empty():
		_line(col, tr("Another move opens at mastery %d.") % int(next[0].from), true)
	var room := Combat.twist_room(at)
	if made.base == "" or room == 0:
		return
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	col.add_child(flow)
	for t: String in Combat.twists_for(made.base):
		var on: bool = t in made.twists
		var twist: Dictionary = Combat.cfg().twists[t]
		var k := MenuUI.button(flow, ("- " if on else "+ ") + tr(str(twist.name)), func() -> void:
			var list: Array = made.twists.duplicate()
			if on:
				list.erase(t)
			else:
				list.append(t)
			p.fight.set_technique(style, slot, made.base, list)
			_page("combat"))
		k.name = "Twist_%s_%d_%s" % [style, slot, t]
		k.disabled = not on and made.twists.size() >= room
		k.tooltip_text = "%s  (%+d)" % [tr(str(twist.text)), int(twist.cost)]


func _character(page: Control) -> void:  # ADR-004 R1: level, experience, stats to raise
	var p := get_tree().get_first_node_in_group("player")
	var at: Vector2i = Prog.progress(p.xp)
	var two := MenuUI.columns(page, 2)
	_allegiance(MenuUI.card(two), p)
	var body := MenuUI.card(two, tr("Level %d") % Prog.level_for(p.xp))
	_line(body, tr("%d / %d XP   ·   Points to spend: %d") % [at.x, at.y, p.points])
	var says := {"strength": tr("hits harder"), "toughness": tr("more health"), "agility": tr("dodge again sooner"), "seamanship": tr("sail faster"), "charisma": tr("better prices")}
	for stat: String in Prog.cfg().stats:
		var b := MenuUI.button(body, "%s  %d   (%s)%s" % [tr(stat.capitalize()), int(p.stats[stat]), says.get(stat, ""), "   +" if p.points > 0 else ""],
			func() -> void:
				p.raise_stat(stat)
				_page("character"))
		b.name = "Raise_" + stat
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = p.points <= 0
	# ADR-005: how strong you are in a fight (you alone, plus a crew at your back), and the ship you sail
	var strong := MenuUI.card(page, tr("Power %d") % int(round(p.power())) + "  ·  " + tr(str(Combat.rank(p.power()).name)))
	_line(strong, tr("You alone: %.1f   ·   your crew: %.1f   (a lone pirate is about 1; a small crew's captain about 20)") % [p.own_power(), p.crew_power()])
	var people := MenuUI.card(page, tr("Your crew") + "  ·  %d / %d" % [p.crew.size(), Errands.crew_size])
	if p.crew.is_empty():
		_line(people, tr("Nobody yet. Talk to people you get on with and ask them to sail with you; a navigator keeps you clear of squalls and reefs."))
	else:
		_line(people, tr("Food aboard for %.1f days   ·   wages %d coins a day") % [p.stores / p.crew.size(), Errands.crew_mates().reduce(func(a: int, n: Node) -> int: return a + Errands.mates.wage(n), 0)] + (("   ·   " + tr("you owe them %d coins") % Errands.mates.owed()) if Errands.mates.owed() > 0 else ""))
	for n: Node in Errands.crew_mates():
		var where_ := tr("aboard") if n.aboard else (tr("lies senseless") if n.knocked_out else (tr("with you") + ("  (%s)" % Errands.command.doing(n) if Errands.command.doing(n) != "" else "") if n.following else tr("waits at %s") % _place_of(n)))
		var like: float = n.memory.opinion_of("player")
		var mood := tr("devoted to you") if like >= 60.0 else (tr("content") if like >= 15.0 else (tr("uneasy") if like >= 0.0 else tr("close to leaving")))
		_line(people, "%s  ·  %s%s  ·  %s  ·  %s" % [n.real_name, tr(str(n.role)) if str(n.role) != "" else tr("sailor"), "  " + tr("(navigator, skill %d%%)") % int(n.navigation * 100.0) if n.navigation > 0.0 else "", mood, tr(Errands.mates.rules.posts[str(Errands.mates.book(n.id).post)].does) if n.aboard else where_])
	var ship: Dictionary = Order.ship(p.ship_class)
	var ups: Array = []
	for u: String in p.upgrades:
		if int(p.upgrades[u]) > 0:
			ups.append("%s %d" % [tr(u.capitalize()), int(p.upgrades[u])])
	_line(strong, tr("Your ship: %s") % tr(String(ship.get("label", p.ship_class))) + (("   ·   " + ", ".join(ups)) if not ups.is_empty() else ""))


func _place_of(n: Node3D) -> String:
	var gen := get_tree().get_first_node_in_group("world_gen")
	var name_: String = gen.island_near(n.global_position) if gen else ""
	return name_ if name_ != "" else tr("sea")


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
	var you := MenuUI.card(body, p.title())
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
		_line(you, t)
		shown += 1
	if shown == 0:
		_line(you, tr("Nobody knows your name yet."), true)
	if gen == null or gen.order == null:
		return
	# ADR-005: your place in the world order
	if p.marine_post != "" or "navy" in p.member_of:
		_line(you, tr("The Marines: %s") % tr(Order.marine_rank(p.reputation.get("navy", 0.0), p.marine_post)))
	if int(p.pirate_crew) >= 0:
		var crew: Dictionary = gen.order.CrewInfo(int(p.pirate_crew))
		if not crew.is_empty():
			_line(you, tr("Your crew: %s, captain %s   ·   you are %s") % [String(crew.name).capitalize(), crew.captain.name, tr(Order.pirate_post(p.crew_standing))])
	# Who is famous at sea: the Marines' top brass (everyone hears of them) and the pirates known where you are
	var sea := MenuUI.card(body, tr("Famous at sea"))
	var table := MenuUI.columns(sea, 3, 18)
	var top := [Order.cfg().marines.posts.vice_admiral.label, Order.cfg().marines.posts.admiral.label, Order.cfg().marines.posts.commander.label]
	var brass := 0
	for n: Dictionary in gen.order.Notables(400):
		if brass < 5 and top.any(func(l: String) -> bool: return String(n.what).begins_with(l)):
			_cell(table, n.title, false, HORIZONTAL_ALIGNMENT_LEFT)
			_cell(table, n.what, true, HORIZONTAL_ALIGNMENT_LEFT)
			_cell(table, "")
			brass += 1
	var here: int = gen.island_index(gen.island_near(p.global_position))
	var heard: Array = gen.order.KnownAt(here, World.clock.minutes, 6) if here >= 0 else []
	for c: Dictionary in heard:
		_cell(table, c.captain.title, false, HORIZONTAL_ALIGNMENT_LEFT)
		_cell(table, "%s %s (%s)" % [tr("captain of"), String(c.name).capitalize(), tr(String(c.tier_label))], true, HORIZONTAL_ALIGNMENT_LEFT)
		_cell(table, "%s %s" % [Errands._money(float(c.bounty)), tr("coins")])
	if brass == 0 and heard.is_empty():
		_line(sea, tr("You haven't heard of anyone yet."), true)


func _system(body: Control) -> void:
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(380, 0)
	v.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_theme_constant_override("separation", 10)
	body.add_child(v)
	MenuUI.plate(v, tr("Resume"), close)
	MenuUI.plate(v, tr("Save"), func() -> void: SaveGame.say(SaveGame.save_new()); close())
	MenuUI.plate(v, tr("Load"), func() -> void:
		close()
		SaveGame.open_load_list(get_tree().root, func(path: String) -> void: SaveGame.say(SaveGame.load_game(path))))
	MenuUI.plate(v, tr("Settings"), _page.bind("settings"))
	if OS.is_debug_build():  # the developer's cheat console (src/view/cheats.gd); release exports don't have it
		MenuUI.plate(v, tr("Cheats (F1)"), func() -> void:
			close()
			get_tree().get_first_node_in_group("cheats").open())
	MenuUI.plate(v, tr("Quit to menu"), quit_to_menu)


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
