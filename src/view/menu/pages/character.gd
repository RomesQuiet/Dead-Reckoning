extends "res://src/view/menu/pages/page.gd"
## Character, in three parts (1, 2, 3 or a click):
##   Loadout  you, with what you hold in your hand; your weapon slots on the left, the picked weapon on the right
##   Skills   the tree: your body, your fists, your blades, your guns (menu/skill_tree.gd)
##   You      who you are and who you sail for: name, flag, letters, posts, how strong you are, your ship

const Prog := preload("res://src/sim/progression.gd")
const Combat := preload("res://src/sim/combat.gd")
const Order := preload("res://src/sim/order.gd")
const Trade := preload("res://src/sim/trade.gd")
const Stage := preload("res://src/view/menu/stage.gd")
const Tree_ := preload("res://src/view/menu/skill_tree.gd")
const PARTS := [["loadout", "Loadout"], ["skills", "Skills"], ["you", "You"]]

static var picked := "-"  ## the weapon looked at ("" = fists)
var _part := ""
var _body: HBoxContainer
var _left: VBoxContainer
var _right: VBoxContainer
var _stage: Control
var _tree: Control


func build() -> void:
	_part = menu._part
	add_theme_constant_override("separation", 14)
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 18)
	add_child(bar)
	for i in PARTS.size():
		var one := HBoxContainer.new()
		one.add_theme_constant_override("separation", 2)
		bar.add_child(one)
		var k := Label.new()
		k.text = str(i + 1)
		k.theme_type_variation = "KeyCap"
		k.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		one.add_child(k)
		var b := MenuUI.button(one, tr(PARTS[i][1]), menu._page.bind(PARTS[i][0]))
		b.name = "Part_" + PARTS[i][0]
		b.theme_type_variation = "TabActive" if PARTS[i][0] == _part else "TabButton"
		b.focus_mode = Control.FOCUS_NONE
	_body = side_by_side(30)
	match _part:
		"loadout": _loadout()
		"skills": _skills()
		"you": _you()


func _mirror(held: String) -> Control:
	if DisplayServer.get_name() == "headless":
		return Control.new()
	var s := Stage.person(p.appearance, 0.0, held)
	s.size_flags_stretch_ratio = 0.95
	return s


# ---------------------------------------------------------------- loadout

func _loadout() -> void:
	if picked == "-" or not picked in p.hotbar():
		picked = p.weapon
	_left = column(_body, 400.0, 1.0, 6)
	_stage = _mirror(_look(picked))
	_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(_stage)
	_right = column(_body, 440.0)
	_slots()
	_weapon()
	MenuUI.arrive(_left.get_children())


func _look(id: String) -> String:
	return str(Errands.items.items.get(id, {}).get("look", ""))


func _slots() -> void:
	empty(_left)
	heading(_left, tr("In your belt"))
	var bar: Array = p.hotbar()
	for i in bar.size():
		var id: String = bar[i]
		var it: Dictionary = Errands.items.items.get(id, {})
		var sub: String = tr("in your hand") if p.weapon == id else ("" if id == "" else tr("damage %d") % int(it.damage))
		if it.get("kind") == "gun":
			sub += "   ·   " + tr("%d shots") % int(p.bag.get("shot", 0))
		row(_left, "Weapon_" + (id if id != "" else "fists"), Pic.control(str(it.get("look", "fist")), Vector2(74, 40), p.weapon == id), capital(tr(str(it.get("name", "Fists")))), sub, str(i + 1) if i < 6 else "", id == picked, func() -> void:
			picked = id
			if _stage is SubViewportContainer:
				_stage.hold(_look(id))
			_slots()
			_weapon())
	heading(_left, tr("To mend yourself"))
	var any := false
	for id: String in p.bag:
		var it: Dictionary = Errands.items.items.get(id, {})
		if it.get("kind") in ["food", "medicine"]:
			any = true
			row(_left, "Use_" + id, Pic.control(str(it.kind), Vector2(74, 40)), capital(tr(str(it.name))), tr("+%d health") % int(it.heal), "x%d" % int(p.bag[id]), false, func() -> void:
				Errands.use_item(id)
				_slots()
				_weapon())
	if not any:
		line(_left, tr("Nothing. Traders sell food and bandages."), true)


func _style(it: Dictionary) -> String:
	return "guns" if it.get("kind") in ["gun", "thrown"] else ("blades" if it.get("kind") == "weapon" else "fists")


func _weapon() -> void:
	empty(_right)
	var it: Dictionary = Errands.items.items.get(picked, {})
	var now: Dictionary = p.held()
	heading(_right, capital(tr(str(it.get("name", "Fists")))))
	if it.get("kind") != "gun" and it.get("kind") != "thrown":
		line(_right, capital(tr(str(Combat.family(it).text))) + ".", true)
	var was := func(key: String, most: float, turned := false) -> float:  # (the mark on the bar: what you hold now)
		if p.weapon == picked or not now.has(key):
			return -1.0
		return 1.0 - float(now[key]) / most if turned else float(now[key]) / most
	var harm := float(it.get("damage", 0)) * float(it.get("pellets", 1))
	MenuUI.meter(_right, tr("Damage"), harm / 120.0, "+%d" % int(harm), was.call("damage", 120.0))
	if it.has("range"):
		MenuUI.meter(_right, tr("Range"), float(it.range) / 80.0, "%d m" % int(it.range), was.call("range", 80.0))
		MenuUI.meter(_right, tr("Loading"), 1.0 - float(it.reload) / 7.0, "%.1f s" % float(it.reload), was.call("reload", 7.0, true))
	else:
		MenuUI.meter(_right, tr("Reach"), float(it.get("reach", 0.0)) / 1.4, "+%.1f m" % float(it.get("reach", 0.0)), was.call("reach", 1.4))
		MenuUI.meter(_right, tr("Speed"), 1.0 - (float(it.get("swing", 0.7)) - 0.5) / 1.2, "%.1f s" % float(it.get("swing", 0.7)), was.call("swing", 1.7, true))
		MenuUI.meter(_right, tr("Breaks guard"), float(Combat.family(it).guard) / 3.2, "x%.1f" % float(Combat.family(it).guard))
	var hold := MenuUI.button(_right, tr("In your hand") if p.weapon == picked else tr("Take it in hand"), func() -> void:
		p.select_weapon(picked)
		_slots()
		_weapon())
	hold.name = "Hold_" + (picked if picked != "" else "fists")
	hold.disabled = p.weapon == picked
	var at: int = p.bar_order.find(picked)
	if at > 0:
		MenuUI.button(_right, tr("One slot forward  (now %d)") % (at + 2), func() -> void:
			p.bar_order.erase(picked)
			p.bar_order.insert(at - 1, picked)
			_slots()
			_weapon()).name = "Slot_" + picked
	var of := _style(it)
	heading(_right, tr("Techniques: %s") % tr(str(Combat.cfg().styles[of].name)))
	for i in 2:
		var made := Combat.build(p.fight.made[of][i])
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		_right.add_child(h)
		var k := Label.new()
		k.text = MenuUI.key_name("ability_%d" % (i + 1))
		k.theme_type_variation = "KeyCap"
		k.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		h.add_child(k)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 0)
		h.add_child(v)
		line(v, "%s  (%d)" % [tr(str(made.name)), int(made.cost)] if not made.is_empty() else tr("(nothing yet)"))
		if not made.is_empty():
			line(v, tr(str(made.text)), true)
	MenuUI.button(_right, tr("Change them in the skill tree"), func() -> void:
		Tree_.picked = "root_" + of
		menu._page("skills")).name = "ToSkills"


# ---------------------------------------------------------------- skills

func _skills() -> void:
	_tree = Tree_.new()
	_tree.p = p
	_tree.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(_tree)
	_right = column(_body, 400.0)
	_tree.changed.connect(_node)
	_tree.build()
	_node()


## The picked node of the tree in words, and what you can do with it.
func _node() -> void:
	empty(_right)
	var n: Dictionary = _tree.node(Tree_.picked)
	if n.is_empty():
		return
	heading(_right, n.title)
	line(_right, n.text, true)
	var again := func() -> void:
		_tree.refresh()
		_node()
	match str(n.kind):
		"body":
			var at: Vector2i = Prog.progress(p.xp)
			MenuUI.meter(_right, tr("Level %d") % Prog.level_for(p.xp), float(at.x) / at.y, "%d / %d" % [at.x, at.y])
			line(_right, tr("Points to spend: %d") % p.points)
		"stat":
			MenuUI.meter(_right, tr("Now"), float(p.stats[n.id]) / int(Prog.cfg().max_stat), str(int(p.stats[n.id])))
			line(_right, tr("Points to spend: %d") % p.points)
			var b := MenuUI.button(_right, tr("Raise it"), func() -> void:
				p.raise_stat(n.id)
				again.call())
			b.name = "Learn"
			b.disabled = p.points <= 0
		"style":
			var at: Array = Combat.progress(int(p.fight.xp[n.id]))
			MenuUI.meter(_right, tr("Mastery %d") % p.fight.level(n.id), float(at[0]) / maxf(at[1], 1.0) if at[1] > 0 else 1.0, "%d / %d" % at if at[1] > 0 else tr("Full"))
			line(_right, tr("Points to spend: %d") % p.fight.points(n.id))
			line(_right, tr("It grows with every blow that lands."), true)
		"perk":
			line(_right, tr("%d of %d learned") % [p.fight.ranks_of(n.id), int(n.ranks)])
			line(_right, tr("Points to spend: %d") % p.fight.points(n.style))
			var b := MenuUI.button(_right, tr("Learn it"), func() -> void:
				p.fight.buy(n.id)
				again.call())
			b.name = "Learn"
			b.disabled = not Combat.can_buy(n.id, p.fight.xp, p.fight.perks)
		"move":
			if not n.open:
				line(_right, tr("Opens at mastery %d.") % int(n.from))
				return
			line(_right, tr("Costs %d stamina.") % int(n.cost))
			for i in 2:
				var made: Dictionary = p.fight.made[n.style][i]
				var here: bool = made.base == n.id
				var b := MenuUI.button(_right, (tr("On your key %s") if here else tr("Put it on key %s")) % MenuUI.key_name("ability_%d" % (i + 1)), func() -> void:
					p.fight.set_technique(n.style, i, n.id, [])
					again.call())
				b.name = "Key_%s_%d" % [n.style, i]
				b.disabled = here
				if here:
					_twists(n.style, i, made, again)
		"twist":
			line(_right, tr("Your techniques can take %d now.") % Combat.twist_room(p.fight.level(n.style)) if n.open else tr("Opens at mastery %d.") % int(n.from))


## What twists the technique on a key has, each a press to add or take off.
func _twists(style: String, slot: int, made: Dictionary, again: Callable) -> void:
	var room := Combat.twist_room(p.fight.level(style))
	if room == 0:
		line(_right, tr("Your first twist opens at mastery 1."), true)
		return
	line(_right, tr("Twists: %d of %d") % [made.twists.size(), room], true)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	_right.add_child(flow)
	for t: String in Combat.twists_for(made.base):
		var on: bool = t in made.twists
		var twist: Dictionary = Combat.cfg().twists[t]
		var k := MenuUI.button(flow, tr(str(twist.name)), func() -> void:
			var list: Array = made.twists.duplicate()
			if on:
				list.erase(t)
			else:
				list.append(t)
			p.fight.set_technique(style, slot, made.base, list)
			again.call())
		k.name = "Twist_%s_%d_%s" % [style, slot, t]
		k.theme_type_variation = "RowOn" if on else "Row"
		k.disabled = not on and made.twists.size() >= room
		k.tooltip_text = "%s  (%+d)" % [tr(str(twist.text)), int(twist.cost)]


# ---------------------------------------------------------------- you

func _you() -> void:
	_left = column(_body, 440.0, 1.0, 8)
	_stage = _mirror(_look(p.weapon))
	_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(_stage)
	_right = column(_body, 440.0, 1.0, 8)
	var gen := get_tree().get_first_node_in_group("world_gen")
	heading(_left, p.title())
	if p.flag_key() != "" and gen:
		var t := TextureRect.new()
		t.texture = gen.flag_texture(p.flag_key())
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		t.custom_minimum_size = Vector2(0, 110)
		_left.add_child(t)
	if p.flag_up:
		line(_left, tr("Captain of your own crew") if not p.crew.is_empty() else tr("Solo pirate"))
	elif p.serving() != "":
		line(_left, tr("You serve %s") % p.serving())
	_service(gen)
	MenuUI.button(_left, tr("Change your looks"), menu._page.bind("looks")).name = "ChangeLooks"
	MenuUI.button(_left, tr("Change your flag") if p.flag_up else tr("Raise your flag"), menu._page.bind("flag")).name = "RaiseFlag"
	if p.flag_up:
		MenuUI.button(_left, tr("Take your flag down"), func() -> void:
			p.strike_flag()
			menu._page("you")).name = "StrikeFlag"
	elif p.serving() != "":
		MenuUI.button(_left, tr("Leave %s") % p.serving() + ("  " + tr("(desertion)") if "navy" in p.member_of else ""), func() -> void:
			p.leave_service()
			menu._page("you")).name = "LeaveService"
	heading(_right, tr("Power %d") % int(round(p.power())) + "   ·   " + tr(str(Combat.rank(p.power()).name)))
	var most := maxf(p.power(), 1.0)
	MenuUI.meter(_right, tr("You alone"), p.own_power() / most, "%.1f" % p.own_power())
	MenuUI.meter(_right, tr("Your crew"), p.crew_power() / most, "%.1f" % p.crew_power())
	line(_right, tr("A lone pirate is about 1, a small crew's captain about 20."), true)
	heading(_right, tr("Your body"))
	MenuUI.meter(_right, tr("Health"), float(p.health.current) / maxf(p.health.maximum, 1.0), "%d / %d" % [p.health.current, p.health.maximum])
	for stat: String in Prog.cfg().stats:
		MenuUI.meter(_right, tr(stat.capitalize()), float(p.stats[stat]) / int(Prog.cfg().max_stat), str(int(p.stats[stat])))
	var ship: Dictionary = Order.ship(p.ship_class)
	heading(_right, tr("Your ship: %s") % tr(String(ship.get("label", p.ship_class))))
	for u: String in p.upgrades:
		if int(p.upgrades[u]) > 0:
			line(_right, "%s %d" % [tr(u.capitalize()), int(p.upgrades[u])], true)
	MenuUI.arrive(_left.get_children() + _right.get_children())


## ADR-005: your letter, your Marine rank, pay and unit, or the officers of the crew you sail with.
func _service(gen: Node) -> void:
	if gen == null or gen.order == null:
		return
	if p.corsair:
		line(_left, tr("You hold a letter of marque."))
	if p.pirate_crew >= 0:
		var officers: Array = gen.order.CrewInfo(p.pirate_crew).get("officers", [])
		if not officers.is_empty():
			line(_left, tr("With them: %s.") % ", ".join(officers.map(func(o: Dictionary) -> String: return "%s %s" % [tr(String(o.post)), o.name])))
	if not "navy" in p.member_of:
		return
	var honour: float = p.reputation.get("navy", 0.0)
	line(_left, tr("%s, paid %d coins every %d days") % [tr(Order.marine_rank(honour, p.marine_post)), Order.salary(honour, p.marine_post), int(Order.cfg().marines.salary.every_days)])
	var unit: Dictionary = gen.order.UnitInfo(gen.order.PlayerUnit) if gen.order.PlayerUnit >= 0 else {}
	if unit.is_empty():
		return
	var doing := tr("patrolling its islands")
	if p.marine_order == "escort":
		doing = tr("sailing with you")
	elif p.marine_order == "hunt" and int(unit.hunt) >= 0:
		doing = tr("hunting %s") % String(gen.order.CrewInfo(int(unit.hunt)).get("name", "")).capitalize()
	line(_left, tr("Your unit: %d soldiers, %s.") % [int(unit.crew), doing])
	MenuUI.button(_left, tr("Order: sail with me"), menu.command.bind("escort", -1)).name = "OrderEscort"
	MenuUI.button(_left, tr("Order: patrol your islands"), menu.command.bind("patrol", -1)).name = "OrderPatrol"
	var island: int = gen.island_index(gen.island_near(p.global_position))
	if island >= 0:  # only crews you can read about on the board here
		for c: Dictionary in gen.order.KnownAt(island, World.clock.minutes, 4).filter(func(x: Dictionary) -> bool: return not x.corsair).slice(0, 2):
			MenuUI.button(_left, tr("Order: hunt %s") % String(c.name).capitalize(), menu.command.bind("hunt", int(c.id)))
