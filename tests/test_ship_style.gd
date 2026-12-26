extends "res://tests/test_base.gd"
## 2026-12-26: your own ship: paint, sails, figurehead, name, fittings (src/sim/ship_style.gd, src/view/menu/ship_screen.gd,
## csharp/Sim/Shipwright.cs).

const Style := preload("res://src/sim/ship_style.gd")
const ShipModel := preload("res://src/view/ship_model.gd")
const Order := preload("res://src/sim/order.gd")


func run() -> void:
	# 1. The rules
	var a := Style.fresh()
	var b := a.duplicate()
	check(Style.price(a, b, 20.0) == 0, "nothing changed, nothing to pay")
	b.hull = Style.HULLS[3]
	b.trim = Style.TRIMS[2]
	check(Style.price(a, b, 20.0) == 1100, "one painter's bill for any number of colours (%d)" % Style.price(a, b, 20.0))
	b.sail_look = "stripes"
	b.name = "Grey Gull"
	check(Style.price(a, b, 20.0) == 1100 + 2200 + 400, "sails and a name on top (%d)" % Style.price(a, b, 20.0))
	var odd := Style.clean({"hull": "red; drop", "sail": 5, "sail_look": "neon", "figure": "tank", "name": "  Bad<b>Name</b> of a very long ship ", "strake": "#123456"})
	check(odd.hull == a.hull and odd.sail == a.sail and odd.sail_look == "plain" and odd.figure == "scroll" and odd.strake == "#123456" and not odd.name.contains("<") and odd.name.length() <= Style.NAME_MAX, "nonsense in a save is put right (%s)" % odd.name)
	var u := Order.with_upgrades("sloop", {"rudder": 2, "rigging": 1}, 40)
	check(is_equal_approx(u.turn, 1.24) and is_equal_approx(u.gather, 1.15) and u.speed == Order.with_upgrades("sloop", {}, 40).speed, "a better rudder turns her, better rigging gathers way")

	# 2. Every ship is sound: her helm on her deck, her masts, points where they can be
	for kind: String in ShipModel.CLASSES:
		var length: float = 28.0 if kind == "merchant" else float(Order.ship(kind).length)
		var made: Dictionary = ShipModel.Bridge.Build(ShipModel.plan(kind, length, "navy", 0, {}), true)
		var box: AABB = (made.hull as ArrayMesh).get_aabb()
		var c: Dictionary = ShipModel.CLASSES[kind]
		check(box.size.z > length * 0.98 and box.size.z < length * 1.75 and box.size.x < length * float(c.beam) * 1.45 and absf(made.helm.y + 0.1 - (float(c.deck) if c.get("open", false) else ShipModel._deck(c, length, 0.83))) < 0.05 and made.sails.size() >= 1 and int(made.triangles) < 130000,
			"%s: %.0f m long over all, %.1f m wide, %d sails, %d triangles" % [kind, box.size.z, box.size.x, made.sails.size(), made.triangles])

	# 3. The yard's screen: try, pay once, keep; fittings one by one
	await remove_npcs()
	var boat: Node3D = main.get_node("Boat")
	player.ship_class = "sloop"
	player.refit_boat()
	player.coins = 100000
	root.get_node("Errands").ship_screen()
	await wait(3)
	var screen: Control = root.get_node("ShipScreen/Screen")
	check(paused, "the world waits while you choose")
	screen.look.hull = Style.HULLS[2]
	screen.look.figure = "eagle"
	screen.look.name = "Grey Gull"
	screen._changed()
	var bill: int = screen.cost()
	check(bill == 1100 + 5200 + 400, "the bill adds up (%d)" % bill)
	for t: Array in screen.tabs():
		screen.show_tab(t[0])
		await process_frame
	check(screen.find_child("Fit_rudder", true, false) != null, "the fittings are listed")
	var turn_was: float = boat.stats.turn_rate
	check(screen.buy("rudder") and player.coins == 100000 - 15000 and boat.stats.turn_rate > turn_was * 1.1, "a better rudder is fitted at once")
	screen.done.emit(screen.look)
	await wait(3)
	check(not paused and player.coins == 100000 - 15000 - bill and player.ship_look.name == "Grey Gull", "paid and kept")
	var model := ShipModel.model_of(boat)
	check(model.get_node_or_null("ShipName") != null and model.get_node("ShipName").text == "GREY GULL" and str(model.get_meta("plan")).contains(Style.HULLS[2]), "her name is on her stern, her paint on her sides")

	# 4. It is saved
	var state: Dictionary = player.save_state()
	player.ship_look = Style.fresh()
	player.load_state(state)
	check(player.ship_look.name == "Grey Gull" and player.ship_look.figure == "eagle" and player.upgrades.get("rudder") == 1, "and saved")
	player.ship_class = "boat"
	player.upgrades = {}
