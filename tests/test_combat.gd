extends "res://tests/test_base.gd"
## Health rules, punch hit/miss, dodge invulnerability, enemy attack, death and respawn.

const Health := preload("res://src/sim/health.gd")


func run() -> void:
	# Pure sim logic, no scene needed.
	var h := Health.new(50)
	check(h.take_damage(20) and h.current == 30, "damage lowers health")
	h.invulnerable = true
	check(not h.take_damage(20) and h.current == 30, "invulnerable blocks damage")
	h.invulnerable = false
	h.take_damage(999)
	check(h.current == 0 and not h.take_damage(5), "health stops at 0; no damage after death")

	# Keep one brawler, frozen so it can't interfere until we want it to.
	await remove_npcs(["Brawler"])
	var brawler: CharacterBody3D = main.get_node("Brawler")
	brawler.set_physics_process(false)
	await wait(30)

	# Punch lands on an enemy in front (player faces -Z at start)...
	player.global_position = Vector3.ZERO
	brawler.global_position = Vector3(0, 0, -1.3)
	await wait(5)
	await _press("attack")
	check(brawler.health.current < brawler.health.maximum, "punch hits an enemy in front (%d hp)" % brawler.health.current)

	# ...and misses one behind.
	var before: int = brawler.health.current
	brawler.global_position = Vector3(0, 0, 1.3)
	await wait(30)  # punch cooldown
	await _press("attack")
	check(brawler.health.current == before, "punch misses an enemy behind")

	# Dodging makes the player invulnerable, but only while dodging.
	await _press("dodge")
	var hp: int = player.health.current
	player.take_hit(10, brawler.global_position, 0.0)
	check(player.health.current == hp, "dodging player takes no damage")
	await wait(40)
	player.take_hit(10, brawler.global_position, 0.0)
	check(player.health.current == hp - 10, "after the dodge, hits land again")

	# The enemy chases and hits the player on its own (near its home: characters are leashed to it).
	player.health.heal_full()
	player.global_position = Vector3(2, 0, -8)
	brawler.global_position = Vector3(2, 0, -16)
	brawler.set_physics_process(true)
	for i in 600:  # up to 10 s: a grab only hurts when he throws you, 2.5 s after it lands
		await wait(1)
		if player.health.current < player.health.maximum:
			break
	check(player.health.current < player.health.maximum, "enemy chases and hits the player (%d hp)" % player.health.current)

	# Enemy dies at 0, and stays dead (law 11).
	brawler.take_hit(9999, player.global_position, 0.0)
	await wait(2)
	check(brawler.dead and not brawler.is_in_group("enemy"), "enemy is dead at 0 health")
	await wait(270)
	check(brawler.dead and brawler.health.current == 0, "and does not get up")

	# Death: "You died", then YOU choose a save; with none yet, a new world begins (the dead don't come back).
	brawler.set_physics_process(false)
	player.global_position = Vector3(5, 0, 5)
	player.take_hit(9999, Vector3.ZERO, 0.0)
	await wait(2)
	check(root.get_node("SaveGame").dying, "at 0 HP you die (\"You died\" moment)")
	await wait(170)
	var sg: Node = root.get_node("SaveGame")
	check(sg._chooser != null and sg.list_saves().is_empty(), "you died: no saves, so the screen offers to start again (nothing is chosen for you)")
	var anew := [false]
	sg.started_anew.connect(func() -> void: anew[0] = true)
	var was: int = root.get_node("World").world_seed
	sg.after_death("", true)
	check(not sg.dying and not root.get_tree().paused and anew[0] and root.get_node("World").world_seed != was, "start again: a new world, not the old one over again")
	root.get_node("World").world_seed = was
	player._respawn()
	player.global_position = Vector3(3, 0, 3)
	await wait(5)
	sg.save_game()
	player.global_position = Vector3(-5, 0, 6)
	player.take_hit(9999, Vector3.ZERO, 0.0)
	await wait(170)
	check(sg._chooser != null and sg.list_saves().size() == 1 and player.global_position.distance_to(Vector3(-5, 0, 6)) < 1.0, "with a save: the screen lists it and waits for your choice")
	sg.after_death(sg.list_saves()[0].path, false)
	await wait(3)
	check(player.global_position.distance_to(Vector3(3, 0, 3)) < 1.0 and player.health.current == player.health.maximum and not sg.dying, "choosing it loads it (%s)" % str(player.global_position))


func _press(action: StringName) -> void:
	Input.action_press(action)
	await wait(2)
	Input.action_release(action)
	if action == &"attack":
		await wait(9)  # (the blow lands a moment after the press)
