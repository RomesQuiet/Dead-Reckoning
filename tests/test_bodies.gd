extends "res://tests/test_base.gd"
## Knocked out = down for hours where they fell. Killed = the body lies until someone sees it, who carries it off.
## Only those who see a killing know who did it. All of it survives a reload.


func run() -> void:
	var world: Node = root.get_node("World")
	var errands: Node = root.get_node("Errands")
	var saves: Node = root.get_node("SaveGame")
	var gen: Node = main.get_node("Generated")
	await remove_npcs(["Brawler", "Mira"])
	await wait(10)
	var victim: Node = main.find_child("Brawler", true, false)
	var mira: Node = main.find_child("Mira", true, false)
	var mira_spot: Vector3 = mira.global_position
	mira.set_physics_process(false)
	mira.global_position = mira_spot + Vector3(0, 0, 400)  # nobody around
	# 1. Out for hours
	world.config.knockout_hours = 4.0
	var spot: Vector3 = victim.global_position + Vector3(6, 0, 0)
	victim.global_position = spot
	victim.take_hit(100000, spot + Vector3.RIGHT, 0.0)
	world.clock.minutes += 3.0 * 60.0
	await wait(60)
	check(victim.knocked_out and not victim.dead, "three hours later they are still down")
	check(saves.save_game(saves.slot_dir + "down.json") == "Saved", "saved while they're down")
	world.clock.minutes += 61.0
	await wait(36)  # (woken within half a second; then they set off home, 6 m away)
	check(not victim.knocked_out and victim.global_position.distance_to(spot) < 3.0, "after four they come round where they fell")
	saves.load_game(saves.slot_dir + "down.json")
	await wait(5)
	check(victim.knocked_out and victim.global_position.distance_to(spot) < 0.5, "a reload keeps them down")
	# 2. Killing is asked, and a killing nobody sees puts nothing on you
	mira.global_position = mira_spot + Vector3(0, 0, 400)
	mira.set_physics_process(false)
	player.global_position = spot + Vector3(1.2, 0.2, 0)
	var rep: Dictionary = player.reputation.duplicate()
	check(errands.interact(player), "E next to someone out cold asks what to do")
	var box: Node = get_first_node_in_group("dialogue_box")
	check(box.is_open() and not victim.dead, "...and does nothing until you choose")
	box.choose(1)
	await wait(5)
	check(victim.dead and not box.is_open(), "\"Kill them\" kills them")
	check(player.reputation == rep and not mira.memory.has("saw_me_kill"), "nobody saw: nobody knows it was you")
	player.global_position = spot + Vector3(30, 0.2, 0)
	world.clock.minutes += 3.0 * 1440.0
	await wait(150)
	check(victim.dead and not victim.gone and victim.visible, "days later the body is still there: nobody found it")
	saves.save_game(saves.slot_dir + "dead.json")
	# 3. Somebody finds it, comes, and carries it off
	mira.global_position = spot + Vector3(-8, 0.3, 0)
	mira.set("_home", mira.global_position)
	mira.set("_routine", [])
	mira.set_physics_process(true)
	var carried := false
	var high := 0.0
	for i in 60 * 90:
		await physics_frame
		if box.is_open():
			box.close()
		if mira.fetching == victim and mira.get("_holding"):
			carried = true
			high = victim.global_position.y - mira.global_position.y
		if victim.gone:
			break
	check(carried and absf(high - 1.1) < 0.2, "who sees it walks up and lifts it (%.2f m up)" % high)
	check(victim.gone and not victim.visible and mira.fetching == null, "...and takes it away")
	check(victim.global_position.distance_to(spot) > 10.0, "away from where it lay (%.0f m)" % victim.global_position.distance_to(spot))
	saves.save_game(saves.slot_dir + "gone.json")
	saves.load_game(saves.slot_dir + "dead.json")
	await wait(2)
	check(victim.dead and not victim.gone and victim.visible, "an older save has the body back where it was")
	saves.load_game(saves.slot_dir + "gone.json")
	await wait(2)
	check(victim.dead and victim.gone and not victim.visible, "a reload doesn't bring the dead back")
	# 4. One of the crowd, killed in front of a witness
	gen.population.Finish()
	var row := 0
	while gen.population.Person(row).island == "" or gen._bg.has(row):
		row += 1
	var isle: String = gen.population.Person(row).island
	mira.global_position = spot + Vector3(-4, 0.3, 0)
	mira.set("_home", mira.global_position)
	var other: Node = gen._spawn(row, spot + Vector3(0, 0.3, 0))
	await wait(5)
	var heads: int = gen.population.CountOn(isle)
	player.global_position = spot + Vector3(1.2, 0.2, 0)
	other.take_hit(100000, spot + Vector3.RIGHT, 0.0)
	await wait(2)
	mira.look_at(Vector3(player.global_position.x, mira.global_position.y, player.global_position.z))  # (eyes are in front: ADR-012)
	other.kill()
	check(mira.memory.has("saw_me_kill"), "who sees you do it remembers")
	other.take_away()
	await wait(2)
	check(gen.population.CountOn(isle) == heads - 1 and not gen._bg.has(row), "one of the crowd is gone from the island (%d -> %d)" % [heads, gen.population.CountOn(isle)])
	saves.save_game(saves.slot_dir + "crowd.json")
	saves.load_game(saves.slot_dir + "crowd.json")
	gen.population.Finish()
	check(gen.population.Person(row).island == "", "...and stays gone after a reload")
