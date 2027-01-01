extends "res://tests/test_base.gd"
## 2026-12-29: a trader's counter is clicked (tabs, lines, a box with what the thing is like) and takes returns.

const Trade := preload("res://src/sim/trade.gd")


func run() -> void:
	var errands: Node = root.get_node("Errands")
	var world: Node = root.get_node("World")
	var box: Node = get_first_node_in_group("dialogue_box")
	await wait(30)
	var rules: Dictionary = errands.items.refunds
	check(Trade.refund(rules, 1000, 0.0, 60.0 * 23) == 1000 and Trade.refund(rules, 1000, 0.0, 60.0 * 48) == 750 and Trade.refund(rules, 1000, 0.0, 60.0 * 73) == 0, "all back within a day, three quarters within three, then nothing")
	var trader: Node = null
	for n: Node in get_nodes_in_group("npc"):
		if n.role == "trader" and n.island != "":
			trader = n
	player.coins = 25000
	errands.open_shop(trader)
	await wait(3)
	check(box.visible and box._tabs.get_child_count() >= 3 and box._detail.visible, "tabs, a list and the box beside it")
	var rows: Array = box._choices.filter(func(c: Dictionary) -> bool: return c.has("item"))
	check(rows.size() >= 3 and not rows[0].item.specs.is_empty(), "%d things, each with what it is like" % rows.size())
	var xp: int = player.xp
	var meal: Dictionary = rows.filter(func(c: Dictionary) -> bool: return c.id == "meal")[0]
	box._clicked(box._choices.find(meal))
	check(player.coins == 25000 and box._choices[box._selected].id == "meal", "clicking a line only shows it")
	(box._spec.get_child(box._spec.get_child_count() - 1) as Button).pressed.emit()
	await wait(3)
	var paid: int = 25000 - player.coins
	check(player.bag.get("meal") == 1 and paid > 0 and box._choices[box._selected].id == "meal", "the button under it buys it (%d coins)" % paid)
	var bought_xp: int = player.xp - xp
	errands._returns_menu(trader)
	await wait(3)
	box._choices[box._selected].call.call()
	check(player.coins == 25000 and not player.bag.has("meal"), "returned the same day: every coin back")
	errands._buy(trader, "meal")
	check(player.xp - xp == bought_xp, "buying it again teaches nothing new")
	world.clock.minutes += 60.0 * 30
	check(errands.refund_of(trader, player.receipts[-1]) == int(float(player.receipts[-1].paid) * 0.75), "a day later: three quarters")
	player.health.current = player.health.maximum
	errands._use("meal")
	check(player.bag.get("meal") == 1, "in full health it stays in the bag")
	player.health.current -= 10
	errands._use("meal")
	check(errands.refund_of(trader, player.receipts[-1]) == 0, "eaten is eaten")
	box.close()
	check(not paused, "closed")
