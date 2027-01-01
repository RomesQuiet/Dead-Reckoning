extends "res://tests/test_base.gd"
## 2026-12-28 (developer: "make ships able to be given to the player"): src/view/ship_gifts.gd.

const Gifts := preload("res://src/view/ship_gifts.gd")
const Order := preload("res://src/sim/order.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var errands: Node = root.get_node("Errands")
	var saves: Node = root.get_node("SaveGame")
	var box: Node = get_first_node_in_group("dialogue_box")
	var own: Node3D = main.get_node("Boat")
	await wait(40)
	var town: Dictionary = gen.world.islands[1].towns[0]
	var dock: Node3D = Gifts.dock_by(player, Vector3(town.pos[0], 0, town.pos[1]))

	# 1. A trader who likes you
	var traders: Array = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.role == "trader")
	traders.sort_custom(func(a: Node3D, b: Node3D) -> bool: return int(gen.order.Haven(gen.island_index(a.island)).get("traders", 0)) > int(gen.order.Haven(gen.island_index(b.island)).get("traders", 0)))
	var trader: Node3D = traders[0]  # (where there are most ships)
	var i: int = gen.island_index(trader.island)
	var fleet: int = int(gen.order.Haven(i).traders)
	var r := Gifts.ask(player, trader)
	check(not r.ok and r.line.contains("not that much"), "a stranger gets no ship")
	trader.memory.remember("saved_us", "player", 90.0)
	errands.choices_for(trader)
	check(errands.choices_for(trader).any(func(c: Dictionary) -> bool: return c.text == "Could you spare me a ship?"), "a friend can be asked")
	r = Gifts.ask(player, trader)
	check(r.ok == (fleet >= 2), "whether they can depends on the island's fleet (%d ships: %s)" % [fleet, r.line])
	if r.ok:
		check(int(gen.order.Haven(i).traders) == fleet - 1, "she comes out of the island's own fleet (%d -> %d)" % [fleet, int(gen.order.Haven(i).traders)])
		check(not Gifts.ask(player, trader).ok, "one from each island")
		check(not errands.choices_for(trader).any(func(c: Dictionary) -> bool: return c.text == "Could you spare me a ship?"), "and nobody offers to ask again")
	else:
		player.ships_given["island:" + trader.island] = true
		Gifts.give(player, "sloop", "Test", dock.get_meta("to"))
	await wait(10)
	var gifts: Array = get_nodes_in_group("boat").filter(func(b: Node3D) -> bool: return b.prize)
	check(gifts.size() == 1 and gifts[0].ship_class == "sloop" and gifts[0].moored and gifts[0].gift, "a sloop lies at the dock")
	var ship: Node3D = gifts[0]
	var near: Node3D = Gifts.dock_by(player, ship.global_position)
	var line := Geometry3D.get_closest_point_to_segment(Vector3(ship.global_position.x, 0, ship.global_position.z), near.get_meta("from"), near.get_meta("to"))
	var off: float = line.distance_to(Vector3(ship.global_position.x, 0, ship.global_position.z))
	check(off > 3.0 and off < 14.0, "alongside, not in the planks (%.1f m)" % off)
	var bow: Vector3 = ship.global_position - ship.global_basis.z * 10.0
	var stern: Vector3 = ship.global_position + ship.global_basis.z * 10.0
	var deep: float = maxf(gen.terrain.terrain.height(bow.x, bow.z), gen.terrain.terrain.height(stern.x, stern.z))
	check(deep < -0.7, "with water under her from bow to stern (%.1f m)" % deep)
	check(preload("res://src/view/quest_world.gd").markers(player).any(func(m: Dictionary) -> bool: return m.name == "Your new ship"), "marked for you")
	check(own.ship_class == "boat" and player.ship_class == "boat", "your own boat is still your own")

	# 2. Sail her as she is
	player.global_position = ship.global_position + Vector3(0, 3, 0)
	player._toggle_boat(ship)
	check(player._boat == ship and not ship.gift, "you can go aboard at once, and the mark goes")
	check(not Gifts.make_mine(player, ship), "not while you stand at a wheel")
	player._toggle_boat(ship)
	await wait(5)

	# 3. Make her your own: nothing is lost
	player.upgrades = {"sails": 1}
	player.ship_look.name = "Old Friend"
	player.refit_boat()
	own.cargo = {"cloth": 3}
	own.hull = own.stats.hull * 0.5
	var there: Vector3 = ship.global_position
	var home: Vector3 = own.global_position
	check(Gifts.here(player, there) == [ship], "the seller finds her")
	check(Gifts.make_mine(player, ship), "made your own")
	await wait(3)
	check(player.ship_class == "sloop" and not ship.prize and own.prize and ship.ship_class == "sloop" and ship.global_position.distance_to(there) < 1.5 and ship.moored, "your own ship is the sloop, the very hull, where she lay")
	check(own.ship_class == "boat" and own.global_position.distance_to(home) < 1.5 and own.cargo == {"cloth": 3} and absf(own.hull / own.stats.hull - 0.5) < 0.05, "your old boat lies where you left her, cargo, damage and all")
	check(player.upgrades.is_empty() and player.ship_look.name == "" and own.kept.look.name == "Old Friend", "fittings and name stayed with the old one")

	# 4. Saved
	var path: String = saves.slot_dir + "save_7.json"
	saves.save_game(path)
	own.kept = {}
	player.ships_given = {}
	saves.load_game(path)
	await wait(10)
	var again: Array = get_nodes_in_group("boat").filter(func(b: Node3D) -> bool: return b.prize)
	check(again.size() == 1 and again[0].ship_class == "boat" and again[0].kept.get("look", {}).get("name", "") == "Old Friend" and int(again[0].kept.upgrades.get("sails", 0)) == 1, "both ships are in the save")
	check(player.ship_class == "sloop" and player.ships_given.has("island:" + trader.island), "and who gave you one")

	# 5. And back again
	check(Gifts.make_mine(player, again[0]) and player.ship_class == "boat" and player.ship_look.name == "Old Friend" and int(player.upgrades.get("sails", 0)) == 1, "change back: the old name and fittings are there")

	# 6. The Marines
	player.marine_post = ""
	var chest: float = gen.order.Treasury
	player.global_position = (dock.get_meta("from") as Vector3) + Vector3.UP
	var n: int = get_nodes_in_group("boat").size()
	player.new_post("lieutenant")
	var paid: bool = gen.order.Treasury < chest
	check(paid == (get_nodes_in_group("boat").size() == n + 1), "a Lieutenant gets a cutter, out of the Marines' chest (%d -> %d)" % [chest, gen.order.Treasury])
	if paid:
		check(not Gifts.navy(player), "once for each post")

	# 7. At the seller's
	var sign: Node3D = get_nodes_in_group("interactable").filter(func(s: Node) -> bool: return s.get_meta("kind") == "boatshop").reduce(func(a: Node3D, b: Node3D) -> Node3D: return a if a == null or a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position) else b)
	Gifts.give(player, "brig", "Test", sign.global_position)
	errands.boatshop(sign)
	var found := -1
	for k in box._choices.size():
		if str(box._choices[k].text).begins_with("Make the Brig"):
			found = k
	check(found >= 0, "the boat seller offers to make her yours")
	if found >= 0:
		box.choose(found)
		check(player.ship_class == "brig", "chosen: she is")
