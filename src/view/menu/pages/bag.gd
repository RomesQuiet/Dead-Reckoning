extends "res://src/view/menu/pages/page.gd"
## The Bag: everything you carry as a grid of pictures, the picked one large beside it with what you can do with it.

const Trade := preload("res://src/sim/trade.gd")
const Drops := preload("res://src/view/drops.gd")
const Stage := preload("res://src/view/menu/stage.gd")
const KINDS := [["Weapons", ["weapon", "gun", "thrown"]], ["Powder and shot", ["ammo"]], ["Medicine", ["medicine"]], ["Food", ["food"]], ["Letters and parcels", ["parcel"]], ["Materials", ["material"]], ["Other things", []]]

static var picked := ""
var _grid: VBoxContainer
var _card: VBoxContainer
var _note := ""


func build() -> void:
	var h := side_by_side(44)
	_grid = column(h, 0.0, 1.5, 14)
	_card = column(h, 0.0, 1.0)
	refresh()
	MenuUI.arrive(_grid.get_children())


func refresh() -> void:
	empty(_grid)
	empty(_card)
	if int(p.bag.get(picked, 0)) <= 0:
		picked = p.weapon if p.weapon != "" else (str(p.bag.keys()[0]) if not p.bag.is_empty() else "")
	if p.bag.is_empty():
		line(_grid, tr("Empty. Traders sell food, bandages and weapons."), true)
	var bar: Array = p.hotbar()
	var listed: Array = []
	for kind: Array in KINDS:
		var ids: Array = p.bag.keys().filter(func(id: String) -> bool: return not id in listed and (kind[1].is_empty() or str(Errands.items.items.get(id, {}).get("kind", "")) in kind[1]))
		listed.append_array(ids)
		if ids.is_empty():
			continue
		ids.sort_custom(func(a: String, b: String) -> bool: return bar.find(a) < bar.find(b) if a in bar and b in bar else a < b)
		heading(_grid, tr(kind[0]))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 10)
		flow.add_theme_constant_override("v_separation", 10)
		_grid.add_child(flow)
		for id: String in ids:
			flow.add_child(_tile(id))
	if picked != "":
		_show()


func _tile(id: String) -> Button:
	var it: Dictionary = Errands.items.items.get(id, {})
	var b := Button.new()
	b.name = "Item_" + id
	b.custom_minimum_size = Vector2(150, 118)
	b.theme_type_variation = "RowOn" if id == picked else "Row"
	b.tooltip_text = capital(tr(str(it.get("name", id))))
	b.pressed.connect(func() -> void:
		picked = id
		_note = ""
		refresh())
	var pic := Pic.control(str(it.get("look", it.get("kind", ""))), Vector2(130, 66), id == p.weapon)
	pic.position = Vector2(10, 8)
	b.add_child(pic)
	var name_ := MenuUI._tag(capital(tr(str(it.get("name", id)))))
	name_.add_theme_font_size_override("font_size", 18)
	name_.clip_text = true
	name_.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_.position = Vector2(6, 82)
	name_.size = Vector2(138, 28)
	b.add_child(name_)
	if int(p.bag[id]) > 1:
		var n := Label.new()
		n.text = "x%d" % p.bag[id]
		n.add_theme_font_size_override("font_size", 18)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		n.position = Vector2(90, 2)
		n.size = Vector2(52, 24)
		b.add_child(n)
	return b


func _show() -> void:
	var id := picked
	var it: Dictionary = Errands.items.items.get(id, {})
	var look := str(it.get("look", ""))
	if look != "" and DisplayServer.get_name() != "headless":
		var st := Stage.thing(look)
		st.custom_minimum_size = Vector2(0, 260)
		_card.add_child(st)
	else:
		_card.add_child(Pic.control(str(it.get("look", it.get("kind", ""))), Vector2(0, 200), true))
	var t := heading(_card, capital(tr(str(it.get("name", id)))))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for r: Array in Trade.specs(Errands.items, id):
		var h := HBoxContainer.new()
		_card.add_child(h)
		var a := line(h, tr(r[0]), true)
		a.size_flags_stretch_ratio = 0.7
		line(h, tr(r[1]))
	if str(it.get("about", "")) != "":
		line(_card, tr(str(it.about)), true)
	if _note != "":
		line(_card, _note).add_theme_color_override("font_color", Color("#ff9a78"))
	var do := VBoxContainer.new()
	do.add_theme_constant_override("separation", 6)
	_card.add_child(do)
	if it.get("kind") in ["food", "medicine"]:
		MenuUI.button(do, tr("Use  (+%d HP)") % int(it.heal), func() -> void:
			var before: int = int(p.bag.get(id, 0))
			Errands.use_item(id)
			_note = tr("You are in full health. Keep it for later.") if int(p.bag.get(id, 0)) == before else ""
			refresh()).name = "Use_" + id
	elif it.get("kind") in ["weapon", "gun", "thrown"]:
		MenuUI.button(do, tr("In your hand: put it away") if p.weapon == id else tr("Take it in hand"), func() -> void:
			p.select_weapon("" if p.weapon == id else id)
			refresh()).name = "Hold_" + id
		var at: int = p.bar_order.find(id)
		if at > 0:  # (your slots, your order)
			MenuUI.button(do, tr("One slot forward  (now %d)") % (at + 2), func() -> void:
				p.bar_order.erase(id)
				p.bar_order.insert(at - 1, id)
				refresh()).name = "Slot_" + id
	var many := int(p.bag[id])
	for how: Array in [[tr("Drop"), 1]] + ([[tr("Drop all"), many]] if many > 1 else []):
		MenuUI.button(do, how[0], func() -> void:
			_note = tr(Drops.drop(p, id, how[1]))
			refresh()).name = "Drop%d_%s" % [how[1], id]
	var tricks: RefCounted = p.stealth.tricks
	if tricks.uniform:
		MenuUI.button(do, tr("Take off the Marine uniform") if tricks.disguise != "" else tr("Put on the Marine uniform"), func() -> void:
			tricks.drop_disguise() if tricks.disguise != "" else tricks.wear_uniform()
			refresh())
