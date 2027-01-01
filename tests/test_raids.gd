extends "res://tests/test_base.gd"
## Pirates ashore: they dig or raid, they and the Marines fight each other, and the treasure is guarded.


func run() -> void:
	await wait(30)
	await remove_npcs(["Rook", "Tess", "Mira"])
	var Raids: GDScript = load("res://src/view/raids.gd")  # (preloading it would compile people before the autoloads exist)
	check(Raids.task_of({"id": 3, "nature": "honourable"}, 5) == "dig", "an honourable crew digs, it doesn't raid")
	var raided := 0
	for d in 100:
		raided += 1 if Raids.task_of({"id": 3, "nature": "cruel"}, d) == "raid" else 0
	check(raided > 40, "a cruel crew mostly raids (%d days in 100)" % raided)

	var pirate: Node3D = main.get_node("Tess")
	var soldier: Node3D = main.get_node("Rook")
	var villager: Node3D = main.get_node("Mira")
	var raids: Node = Raids.new()
	main.add_child(raids)
	raids.set_physics_process(false)
	var base: Vector3 = main.get_node("Rook").global_position
	player.global_position = base + Vector3(0, 0, 40)
	for pair: Array in [[pirate, Vector3(0, 0.1, 0)], [soldier, Vector3(1.4, 0.1, 0)], [villager, Vector3(-7, 0.1, 0)]]:
		pair[0].global_position = base + pair[1]
		pair[0].set("_home", base + pair[1])
		pair[0]._routine.clear()
	pirate.role = "pirate"
	soldier.role = "soldier"
	soldier.faction = "navy"
	villager.coins = 90
	var purse: float = pirate.coins
	raids.parties = {"t": {"task": "raid", "spot": Vector2(base.x, base.z), "bodies": [pirate], "chest": null, "nature": "greedy"}}
	raids.fight(player)
	check(pirate.foe == soldier and soldier.foe == pirate, "a pirate and a Marine go for each other")
	var hp: int = soldier.health.current
	var hp2: int = pirate.health.current
	for i in 240:
		await wait(1)
		if soldier.health.current < hp and pirate.health.current < hp2:
			break
	check(soldier.health.current < hp and pirate.health.current < hp2, "both get hurt (%d and %d left)" % [soldier.health.current, pirate.health.current])
	check(player.health.current == player.health.maximum, "none of it lands on you")

	soldier.take_hit(100000, pirate.global_position, 0.0, str(pirate.name))
	soldier.take_hit(100000, pirate.global_position, 0.0, str(pirate.name))
	await wait(2)
	for k in 40:  # (first what the dead man had on him, by hand: chore.gd)
		raids.fight(player)
		if pirate.foe == villager:
			break
		await wait(10)
	check(pirate.foe == villager, "with the Marine down, the raider turns on a villager")
	villager.take_hit(100000, pirate.global_position, 0.0, str(pirate.name))
	await wait(2)
	check(villager.knocked_out, "who goes down")
	for k in 40:
		raids.fight(player)
		if villager.coins == 0:
			break
		await wait(10)
	check(villager.coins == 0 and pirate.coins >= purse + 90.0, "and is robbed")

	raids.parties = {"d": {"task": "dig", "spot": Vector2(base.x, base.z), "bodies": [pirate], "chest": null, "nature": "greedy"}}
	var chest: Node3D = raids._chest(pirate.global_position + Vector3(1, 0, 0), "d")
	chest.set_meta("coins", 700)
	var coins: int = player.coins
	raids.take(chest)
	check(player.coins == coins, "the chest can't be taken from under the diggers' noses")
	pirate.take_hit(100000, player.global_position, 0.0, "player")
	pirate.take_hit(100000, player.global_position, 0.0, "player")
	await wait(2)
	raids.take(chest)
	check(player.coins > coins and "d" in player.dug, "once they are down it is yours (%d coins)" % (player.coins - coins))
