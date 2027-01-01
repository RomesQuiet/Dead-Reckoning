extends "res://tests/test_base.gd"
## 2026-12-28 (developer): a crew that has had enough takes the ship; quick pause; time x25 at the helm.


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _press(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	root.get_node("Errands").hurry._unhandled_input(e)


func run() -> void:
	var errands: Node = root.get_node("Errands")
	var naval: Node = root.get_node("Naval")
	var world: Node = root.get_node("World")
	var mates: Node = errands.mates
	var hurry: Node = errands.hurry
	var gen: Node = main.get_node("Generated")
	await wait(40)
	var folk: Array = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.navigation <= 0.0 and n.faction == "" and not n.dialogue.is_empty() and not str(n.name).begins_with("Start") and n.island == gen.world.islands[0].name).slice(0, 3)
	player.ship_class = "sloop"
	boat.apply_class("sloop", {})
	for n: Node3D in folk:
		n.set_physics_process(true)
		errands.sign_on(n)
		n.global_position = boat.global_position + Vector3(2, 1, 0)
	player.global_position = boat.global_position + Vector3(0, 1, 0)
	player._toggle_boat(boat)
	var sea := Vector3(0, -0.3, -9000)
	while mates.coast(sea) < 1500.0:
		sea.x += 700.0
	boat.global_position = sea
	boat.moored = false
	await wait(40)
	check(mates.at_sea() and player.hands() == 3, "at sea with three hands")

	# quick pause
	_press("quick_pause")
	check(paused and hurry._still != null and not root.get_node("Pause").is_open(), "P: everything stands still, no menu")
	_press("quick_pause")
	check(not paused and hurry._still == null, "P again: on it goes")

	# faster
	_press("sprint")
	var before: float = world.clock.minutes
	await create_timer(1.0, true, false, true).timeout  # (real seconds)
	var fast: float = world.clock.minutes - before
	check(hurry.on and is_equal_approx(Engine.time_scale, float(hurry.STEPS[0])), "Shift at the helm: time x%d" % int(Engine.time_scale))
	hurry.slower()
	check(not hurry.on and Engine.time_scale == 1.0, "Ctrl: back to normal")
	before = world.clock.minutes
	await create_timer(1.0, true, false, true).timeout  # (real seconds)
	var plain: float = world.clock.minutes - before
	check(fast > plain * 2.0, "the clock ran faster (%.2f against %.2f minutes)" % [fast, plain])

	# they have had enough
	mates._calm_until = 0.0
	for n: Node3D in folk.slice(0, 2):
		n.memory.remember("didnt_pay_my_wages", "player", -80.0)
		mates.book(n.id).owed = 500
	folk[2].memory.remember("saved_me", "player", 60.0)
	mates.tick(player)
	check(not mates.trouble.is_empty() and mates.trouble.why == "owed" and mates.aggrieved().size() == 2, "two of three want their money: they say so first")
	player.coins = 5000
	for n: Node3D in folk.slice(0, 2):
		n.memory.entries = n.memory.entries.filter(func(e: Dictionary) -> bool: return e.event != "didnt_pay_my_wages")
		n.memory.remember("didnt_pay_my_wages", "player", -20.0)
	mates.pay_up(folk[0])
	paused = false
	mates.tick(player)
	check(mates.trouble.is_empty() and player.coins == 4000, "paid: they go back to work (%d)" % player.coins)

	# too late this time: they rise, you win
	for n: Node3D in folk.slice(0, 2):
		n.memory.remember("cheated_me", "player", -80.0)
	mates.tick(player)
	check(mates.trouble.get("why") == "hate", "hated, not for money")
	mates.trouble.until = 0.0
	mates.tick(player)
	check(naval.fight.get("mutiny", false) and naval.fight.crew.size() == 2 and naval.fight.mates == [folk[2]] and player.crew == [folk[2].id] and player._boat == null, "mutiny: two against you, one with you")
	var came := false
	var low := INF
	for k in 300:
		await physics_frame
		came = came or folk.slice(0, 2).any(func(n: Node) -> bool: return n.action == "attack_player")
		low = minf(low, player.global_position.y)
	for n: Node3D in folk:
		print(n.name, " ", n.action, " hunts ", n.hunts, " phys ", n.is_physics_processing(), " at ", n.global_position - boat.global_position, " you ", player.global_position - boat.global_position, " out ", n.knocked_out)
	var close: float = minf(folk[0].global_position.distance_to(player.global_position), folk[1].global_position.distance_to(player.global_position))
	check(close < 3.0 or player.health.current < player.health.maximum, "they get to you over the deck (%.1f m)" % close)
	check(came and low > -0.3, "they come for you, and you stand on your own deck (lowest %.1f)" % low)
	player._toggle_boat(boat)
	check(player._boat == null, "no slipping back to the wheel in the middle of it")
	player.health.heal_full()
	for n: Node3D in folk.slice(0, 2):
		n.health.current = int(n.health.maximum * 0.4)
		n.give_up(player)
	await wait(5)
	var box: Node = get_first_node_in_group("dialogue_box")
	check(naval.fight.is_empty() and player._boat == boat and box._choices.size() == 2, "they give in: you have your ship and the say")
	check(folk.slice(0, 2).all(func(n: Node) -> bool: return n.given_up and not n.dead), "alive, on their knees")
	box._choices[1].call.call()
	await wait(30)
	check(player.crew.size() >= 1 and folk[2].aboard and not paused, "the one who stood by you is aboard (%d in the crew)" % player.crew.size())
	check(folk.slice(0, 2).all(func(n: Node) -> bool: return n.health.current < n.health.maximum), "and nobody was healed by it")

	# and you lose: over the rail, and they sail off with her
	for n: Node3D in folk:
		if not n.id in player.crew:
			player.crew.append(n.id)
			n.join_crew()
		n.memory.remember("cheated_me", "player", -300.0)
	mates._calm_until = 0.0
	await wait(40)
	player.coins = 1000
	mates.rise()
	await wait(5)
	check(naval.fight.get("mutiny", false), "all three rise")
	var her: Node3D = boat
	var stood: Vector3 = her.global_position
	player.global_position = her.global_position + Vector3(40.0, -0.6, 0.0)
	player.health.current = 9
	load("res://src/view/quarrels.gd").yielded(folk[0])  # (you give in: T)
	await wait(10)
	check(not root.get_node("SaveGame").dying and player.coins < 1000 and player.health.current <= 10, "you gave in: alive, as hurt as you were, poorer (%d coins)" % player.coins)
	var own: Node3D = load("res://src/view/fleet.gd").own(self)
	check(naval.fight.is_empty() and player.crew.is_empty() and own != null and own != her and own.ship_class == "boat" and own.global_position.distance_to(stood) < 40.0, "lost: they lower the launch for you, right there")
	check(player.global_position.distance_to(stood) < 60.0 and player.health.current > 0, "and nobody puts you anywhere: you are in the water beside her")
	check(is_instance_valid(her) and her.prize and her.ship_class == "sloop" and her.hand in folk and her.souls.size() == 3, "the very ship is theirs, with one of them at her helm")
	check(folk.all(func(n: Node) -> bool: return n.island != "" and not n.hunts and not n.aboard and n.global_position.distance_to(her.global_position) < 20.0), "and they are all on her")
	await wait(1200)
	check(her.global_position.distance_to(stood) > 3.0, "she sails off (%.0f m)" % her.global_position.distance_to(stood))
