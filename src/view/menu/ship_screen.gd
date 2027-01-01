extends "res://src/view/menu/looks_screen.gd"
## Your ship, at a shipyard (2026-12-26, developer: "add a personalization and upgrade part of the boats"): her paint, sails,
## figurehead and name on the real ship, turning before you, and what the yard can fit her with. Colours cost nothing to try;
## `Pay and keep` asks once for everything (src/sim/ship_style.gd). Fittings are paid one by one.

const Style := preload("res://src/sim/ship_style.gd")
const ShipModel := preload("res://src/view/ship_model.gd")
const Assets := preload("res://src/view/assets.gd")
const Order := preload("res://src/sim/order.gd")

signal fitted  ## something was bought: the boat changes at once

var you: Node3D  ## the player
var flag: Texture2D
var _ship: Node3D
var _bill: Label
var _keep: Button


func tabs() -> Array:
	return [["paint", "Paint"], ["sails", "Sails"], ["bow", "Bow and name"], ["fit", "Fittings"]]


func heading() -> String:
	return "Your ship"


## player, her flag as a picture (or null).
func start(player: Node3D, picture: Texture2D) -> void:
	you = player
	flag = picture
	tab = "paint"
	open(player.ship_look, "Pay and keep")
	_keep = find_child("Done", true, false)
	_bill = Label.new()
	_bill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_keep.get_parent().get_parent().add_child(_bill)
	_keep.get_parent().get_parent().move_child(_bill, _keep.get_parent().get_index())
	_changed()


func length() -> float:
	return float(Order.ship(you.ship_class).length)


func cost() -> int:
	return Style.price(_before, look, length())


func _figure(on: Node3D) -> void:
	_stage.get_child(_stage.get_child_count() - 2).visible = false  # (no wooden disc: she floats on a dark floor)
	_ship = Node3D.new()
	on.add_child(_ship)
	_zoom = 0.0
	_turn = -0.9
	_turn_now = -0.9


## Dress her again in what is chosen.
func _changed() -> void:
	if _ship == null:
		return
	for c in _ship.get_children():
		_ship.remove_child(c)
		c.queue_free()
	var slot: String = "boat_player" if you.ship_class == "boat" else "pirate_" + you.ship_class
	var s: Dictionary = Assets.slot(slot)
	var m: Node3D = ShipModel.make(String(s.build), float(s.get("length", length())), "player", int(s.get("gun_decks", 0)), Style.dressed(look, you.upgrades, flag))
	m.process_mode = Node.PROCESS_MODE_ALWAYS
	_ship.set_meta("calm", true)
	_ship.add_child(m)
	if _bill:
		var c := cost()
		_bill.text = tr("Nothing to pay yet. You have %d coins.") % int(you.coins) if c == 0 else tr("The yard asks %d coins. You have %d.") % [c, int(you.coins)]
		_bill.modulate = Color("#e08a6a") if c > you.coins else Color.WHITE
		_keep.disabled = c > you.coins


func surprise() -> void:
	for part: String in Style.COLOURS:
		look[part] = Style.COLOURS[part][randi() % Style.COLOURS[part].size()]
	look.sail_look = ["plain", "plain", "stripes", "bands", "flag" if flag else "stripes"][randi() % 5]
	look.figure = Style.FIGURES.keys()[randi() % Style.FIGURES.size()]
	_changed()
	show_tab(tab)


func _process(delta: float) -> void:
	if _ship == null:
		return
	var stick := Input.get_axis("look_left", "look_right")
	if absf(stick) > 0.2:
		_turn += stick * delta * 2.4
	elif not _dragging:
		_turn += delta * 0.06
	_turn_now = lerpf(_turn_now, _turn, 1.0 - exp(-delta * 12.0))
	_zoom_now = lerpf(_zoom_now, _zoom, 1.0 - exp(-delta * 5.0))
	_ship.rotation.y = _turn_now
	_place_camera()


func _place_camera() -> void:
	if _ship == null or _cam == null:
		return
	var l := length()
	var at := {"paint": Vector3(0, l * 0.12, 0), "sails": Vector3(0, l * 0.42, 0), "bow": Vector3(0, l * 0.10, 0), "fit": Vector3(0, l * 0.30, 0)}[tab] as Vector3
	var away: float = l * lerpf({"paint": 2.2, "sails": 3.3, "bow": 1.5, "fit": 3.0}[tab], 0.85, _zoom_now)
	_eye = _eye.lerp(at, 0.12) if _eye != Vector3.ZERO else at
	_far = lerpf(_far, away, 0.12) if _far > 0.0 else away
	_cam.far = 400.0
	_cam.transform = Transform3D(Basis.IDENTITY, _eye + Vector3(0, l * 0.22, -_far)).looking_at(_eye)


var _eye := Vector3.ZERO
var _far := 0.0


func _pages(which: String) -> void:
	_zoom = 0.0
	match which:
		"paint":
			_colour("Hull", "hull")
			_colour("Gun strake", "strake")
			_colour("Wales", "wale")
			_colour("Rails and carving", "trim")
			_colour("Inside the bulwarks", "inside")
		"sails":
			_colour("Canvas", "sail")
			var kinds: Array = Style.SAIL_LOOKS.keys()
			if flag == null:
				kinds.erase("flag")  # (raise a flag of your own first: Esc > Character)
			_choice("Painted with", kinds.map(func(k: String) -> String: return Style.SAIL_LOOKS[k]), maxi(kinds.find(look.sail_look), 0), func(i: int) -> void:
				look.sail_look = kinds[i]
				_changed()
				show_tab.call_deferred("sails"), "SailLook")
			if look.sail_look in ["stripes", "bands"]:
				_colour("Second colour", "sail2")
		"bow":
			var kinds: Array = Style.FIGURES.keys()
			_choice("Figurehead", kinds.map(func(k: String) -> String: return Style.FIGURES[k]), kinds.find(look.figure), func(i: int) -> void:
				look.figure = kinds[i]
				_changed(), "Figure")
			if length() < 17.0:
				_note("A boat this small has no room for a figurehead. The ships from a sloop up carry one.")
			var row := _row("Her name")
			var e := LineEdit.new()
			e.name = "ShipNameEdit"
			e.max_length = Style.NAME_MAX
			e.text = look.name
			e.placeholder_text = tr("Unnamed")
			e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			e.text_changed.connect(func(t: String) -> void:
				look.name = Style.clean_name(t)
				_changed())
			row.add_child(e)
			_note("Painted across her stern in gold.")
		"fit":
			_fittings()


func _colour(label: String, part: String) -> void:
	_swatches(label, Style.COLOURS[part], look[part], func(c: String) -> void: look[part] = c)


func _note(text: String) -> void:
	var l := Label.new()
	l.text = tr(text)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.modulate = Color(1, 1, 1, 0.7)
	_rows.add_child(l)


## What the yard can fit: what it does now, what one more level would do, and its price.
func _fittings() -> void:
	var now := Order.with_upgrades(you.ship_class, you.upgrades, 40)
	_note(tr("Hull %d · speed x%.2f · %d guns · hold %d · turns x%.2f · gathers way x%.2f") % [int(now.hull), float(now.speed), int(now.guns), int(now.hold), float(now.turn), float(now.gather)])
	for kind: String in Order.cfg().upgrades:
		var u: Dictionary = Order.cfg().upgrades[kind]
		var level := int(you.upgrades.get(kind, 0))
		var most: int = u.levels.size()
		var row := _row(u.label)
		var pips := Label.new()
		pips.text = "◆".repeat(level) + "◇".repeat(most - level)
		pips.custom_minimum_size = Vector2(70, 0)
		row.add_child(pips)
		var what := Label.new()
		what.text = tr(String(u.get("does", "")))
		what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(what)
		var price := Order.upgrade_price(kind, level)
		var b := MenuUI.button(row, tr("Full") if price < 0 else tr("%d coins") % price, buy.bind(kind))
		b.name = "Fit_" + kind
		b.disabled = price < 0 or price > you.coins
		if price >= 0:  # (what it takes of the island's own goods)
			var needs := Order.upgrade_needs(kind, level)
			var lacks := Order.short_of(needs, yard()) if not yard().is_empty() else ""
			what.text += "  " + tr("Takes %s.") % ", ".join(needs.keys().map(func(g: String) -> String: return "%d %s" % [int(needs[g]), tr(g)]))
			if lacks != "":
				b.disabled = true
				b.text = tr("No %s left here") % tr(lacks)


## The books of the island whose yard this is ({} = none: a test's ship).
func yard() -> Dictionary:
	var errands := get_node("/root/Errands")
	return errands._region_named(errands._gen().island_near(you.global_position)) if errands._gen() else {}


func buy(kind: String) -> bool:
	var price := Order.upgrade_price(kind, int(you.upgrades.get(kind, 0)))
	if price < 0 or you.coins < price:
		return false
	var needs := Order.upgrade_needs(kind, int(you.upgrades.get(kind, 0)))
	var region := yard()
	if not region.is_empty():  # (out of the island's stores into her: nothing is taken unless it is all there)
		if Order.short_of(needs, region) != "":
			return false
		for g: String in needs:
			preload("res://src/sim/books.gd").draw(region, g, float(needs[g]))
	you.coins -= price
	var errands := get_node("/root/Errands")  # (the yard's people earn it)
	if errands._gen():
		errands.Books.give(errands._region_named(errands._gen().island_near(you.global_position)), float(price))
	you.upgrades[kind] = int(you.upgrades.get(kind, 0)) + 1
	fitted.emit()
	_changed()
	show_tab("fit")
	return true
