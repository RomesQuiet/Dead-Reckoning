extends "res://tests/test_base.gd"
## The bag as you use it (2026-12-30): slots that stay put, more weapons than slots, nothing eaten for nothing, whole stacks moved.


func run() -> void:
	await wait(30)
	var errands: Node = root.get_node("Errands")
	var kinds: Array = errands.items.items.keys().filter(func(k: String) -> bool: return errands.items.items[k].kind == "weapon" and not k.contains("+"))
	player.bag = {kinds[3]: 1}
	check(player.hotbar() == ["", kinds[3]], "one weapon, slot 2")
	player.bag[kinds[0]] = 1
	player.bag[kinds[1]] = 1
	check(player.hotbar().slice(0, 2) == ["", kinds[3]], "a new one goes to the end: slot 2 is what it was")
	for k in mini(kinds.size(), 8):
		player.bag[kinds[k]] = 1
	var bar: Array = player.hotbar()
	check(bar.size() == mini(kinds.size(), 8) + 1 and bar.size() > player.SLOTS, "%d things for %d slots" % [bar.size(), player.SLOTS])
	var seen := {}
	for k in bar.size():
		player._cycle_weapon(1)
		var first: int = player.bar_from(bar)
		check(bar.find(player.weapon) >= first and bar.find(player.weapon) < first + player.SLOTS, "%s is in your hand and on the bar" % (player.weapon if player.weapon != "" else "fists"))
		seen[player.weapon] = true
	check(seen.size() == bar.size(), "the wheel reaches every one")
	var d: Dictionary = JSON.parse_string(JSON.stringify(player.save_state()))
	player.bar_order = []
	player.load_state(d)
	check(player.hotbar() == bar, "a save keeps the order")
	var food: String = errands.items.items.keys().filter(func(k: String) -> bool: return errands.items.items[k].kind == "food")[0]
	player.bag[food] = 3
	player.health.current = player.health.maximum
	errands.use_item(food)
	check(player.bag[food] == 3, "full health: nothing is eaten for nothing")
	player.health.current = 10
	errands.use_item(food)
	check(player.bag[food] == 2 and player.health.current > 10, "hurt: it heals")
	player.bag["shot"] = 40
	errands._move(player.bag, errands.Chests.of(player, "here"), "shot", 40)
	check(not player.bag.has("shot") and player.stash.here.shot == 40, "a whole stack goes into the chest at once")
	errands._box().close()
	# put down, picked up
	var Drops: GDScript = load("res://src/view/drops.gd")
	await wait(30)
	player.bag = {kinds[0]: 1, food: 5}
	check(Drops.drop(player, food, 5) == "" and not player.bag.has(food) and player.dropped.size() == 1, "five of them dropped at once")
	Drops.drop(player, kinds[0], 1)
	var lying: Array = get_nodes_in_group("interactable").filter(func(n: Node) -> bool: return n.get_meta("kind", "") == "dropped" and not n.is_queued_for_deletion())
	check(lying.size() == 2 and player.held().is_empty(), "they lie there, and the weapon is out of your hand")
	var d2: Dictionary = JSON.parse_string(JSON.stringify(player.save_state()))
	player.dropped = []
	player.load_state(d2)
	check(player.dropped.size() == 2, "a save keeps them where they lie")
	Drops.tick(player)
	lying = get_nodes_in_group("interactable").filter(func(n: Node) -> bool: return n.get_meta("kind", "") == "dropped" and not n.is_queued_for_deletion())
	for n: Node3D in lying:
		Drops.pick(player, n)
	check(player.bag.get(food, 0) == 5 and player.bag.get(kinds[0], 0) == 1 and player.dropped.is_empty(), "and back into the bag, nothing lost")
