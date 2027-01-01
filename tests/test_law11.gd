extends "res://tests/test_base.gd"
## Law 11 (ADR-023): there are no knockouts. Health 0 = dead, at once, by anybody or anything, for good. Before that people give in
## (kneel, no target any more) and live; the bound are awake and unhurt; bodies fall, are carried to real graves, and leave the books
## once; only those who saw a murder blame you; wounds heal with time; you die too.

const Mercy := preload("res://src/sim/mercy.gd")
var gen: Node
var errands: Node
var spot := Vector3.ZERO


func _rules() -> void:
	var timid := {"traits": {"bravery": 0.1, "pride": 0.2, "aggression": 0.2}, "kind": "civil", "key": "a"}
	var brave := {"traits": {"bravery": 1.0, "pride": 1.0, "aggression": 1.0}, "kind": "captain", "key": "a"}
	check(Mercy.gives_in(0.4, timid) and not Mercy.gives_in(0.9, timid), "the timid give in early (at %.2f of their health)" % Mercy.point(timid))
	check(Mercy.point(brave) == 0.0, "a proud captain never does")
	check(not Mercy.gives_in(0.0, timid), "at nothing left it is too late")
	check(Mercy.point(timid.merged({"foes": 4})) > Mercy.point(timid) and Mercy.point(timid.merged({"friends": 3})) < Mercy.point(timid), "sooner against many, later among friends")
	check(Mercy.strikes(2, 8, false, "crew") and not Mercy.strikes(6, 8, false, "crew") and not Mercy.strikes(3, 8, false, "marine") and Mercy.strikes(3, 8, true, "marine"), "a crew strikes when too few stand; Marines later; sooner without their captain")
	check(Mercy.lawful({"struck_first": true}) and Mercy.lawful({"outlaw": true}) and not Mercy.lawful({}) and not Mercy.lawful({"outlaw": true, "helpless": true}) and not Mercy.lawful({"struck_first": true, "avenger": true}) and not Mercy.lawful({"soldier": true, "struck_first": true}), "self-defence and pirates: no murder. The helpless, soldiers, avengers: murder")
	check(Mercy.fall(4.0) == 0.0 and Mercy.fall(30.0) == 1.0, "a storey is nothing, a cliff is death")


func _put(npc: Node3D, at: Vector3) -> void:
	npc.global_position = at
	npc._home = at
	npc._routine = []
	npc.velocity = Vector3.ZERO


func run() -> void:
	_rules()
	gen = main.get_node("Generated")
	errands = root.get_node("Errands")
	var world: Node = root.get_node("World")
	var saves: Node = root.get_node("SaveGame")
	var box: Node = get_first_node_in_group("dialogue_box")
	await remove_npcs(["Brawler", "Mira", "Tess"])
	await wait(10)
	var foe: Node3D = main.find_child("Brawler", true, false)
	var mira: Node3D = main.find_child("Mira", true, false)
	var tess: Node3D = main.find_child("Tess", true, false)
	spot = foe.global_position + Vector3(6, 0, 0)
	for n: Node3D in [mira, tess]:
		n.set_physics_process(false)
		n.global_position = spot + Vector3(0, 0, 400)

	# --- giving in
	foe.set_physics_process(true)
	foe.stats.yields = 0.35
	foe._stats.yields = 0.35
	foe.power = 1.0
	_put(foe, spot)
	player.global_position = spot + Vector3(1.4, 0.1, 0)
	foe._set_action("attack_player")
	foe.take_hit(int(foe.health.maximum * 0.7 / 1.0), player.global_position, 0.0)
	check(foe.given_up and not foe.knocked_out and not foe.dead and foe.health.current > 0, "badly hurt, he gives in: alive, on his knees (%d of %d)" % [foe.health.current, foe.health.maximum])
	check(foe.out_of_it() and not foe.is_in_group("enemy"), "...and is nobody's target")
	check(foe.memory.has("beat_me_up"), "he remembers who did it")
	player.health.heal_full()
	var hp: int = player.health.current
	await wait(300)
	check(foe.given_up and player.health.current == hp, "five seconds later he is still there, and has not lifted a hand")
	saves.save_game(saves.slot_dir + "kneel.json")
	saves.load_game(saves.slot_dir + "kneel.json")
	await wait(3)
	check(foe.given_up and not foe.dead, "a reload keeps him on his knees")
	var coins: int = player.coins
	foe.coins = 120.0
	player.global_position = foe.global_position + Vector3(1.2, 0.1, 0)
	await wait(2)
	check(player.coins == coins, "nothing jumps into your purse by itself")
	check(errands.interact(player) and box.is_open(), "E on somebody on their knees asks what to do")
	load("res://src/view/downed.gd").rob(player, foe)
	check(player.coins == coins + 120 and foe.coins == 0.0, "he hands over his purse")
	player.global_position = spot + Vector3(40, 0.1, 0)
	await wait(90)
	check(not foe.given_up and not foe.out_of_it() and foe.health.current < foe.health.maximum, "you walk away: he gets up, as hurt as he was")

	# --- wounds heal with time, by themselves
	var hurt: int = foe.health.current
	foe.needs.hunger = 0.2
	foe._last_minutes = world.clock.minutes
	world.clock.minutes += 300.0
	foe._update_routine()
	check(foe.health.current > hurt and foe.health.current < foe.health.maximum, "five hours later his wounds have begun to heal (%d -> %d)" % [hurt, foe.health.current])

	# --- bound: awake, unhurt, and loose after some hours
	hurt = foe.health.current
	foe.set_physics_process(true)
	_put(foe, spot)
	foe.Mortal.bind(foe)
	check(foe.bound and foe.knocked_out and not foe.dead and foe.health.current == hurt, "bound: helpless, and not hurt by it")
	await wait(30)
	saves.save_game(saves.slot_dir + "bound.json")
	saves.load_game(saves.slot_dir + "bound.json")
	await wait(3)
	check(foe.bound and foe.health.current == hurt, "a reload keeps him tied up")
	world.clock.minutes += 8.0 * 60.0
	await wait(90)
	check(not foe.bound and not foe.knocked_out and foe.health.current >= hurt and foe.health.current < foe.health.maximum, "hours later he has worked himself loose, no healthier for it")
	# a friend cuts him loose sooner
	foe.set_physics_process(true)
	_put(foe, spot)
	foe.Mortal.bind(foe)
	_put(mira, spot + Vector3(-7, 0.3, 0))
	mira.look_at(Vector3(spot.x, mira.global_position.y, spot.z))
	mira.set_physics_process(true)
	player.global_position = spot + Vector3(30, 0.1, 0)
	for i in 900:
		await physics_frame
		if box.is_open():
			box.close()
		if not foe.bound:
			break
	check(not foe.bound and mira.fetching == null, "somebody who finds him cuts him loose")
	mira.set_physics_process(false)
	mira.global_position = spot + Vector3(0, 0, 400)

	# --- death: at once, whoever did it, and for good
	revive(foe)
	foe.set_physics_process(true)
	_put(foe, spot)
	foe.take_hit(99999, spot + Vector3.RIGHT, 0.0, "cannon")
	check(foe.dead and foe.health.current == 0, "health 0 is death, in the same moment, whatever did it")
	world.clock.minutes += 2.0 * 1440.0
	player.global_position = spot + Vector3(30, 0.1, 0)
	await wait(120)
	check(foe.dead and not foe.gone and foe.visible, "days later he lies there: nobody gets up again")

	# --- a body falls
	revive(foe)
	_put(foe, spot + Vector3.UP * 6.0)
	foe.kill("fall")
	await wait(90)
	check(absf(foe.global_position.y - spot.y) < 0.6, "a body falls by its own weight till the ground holds it (%.2f)" % (foe.global_position.y - spot.y))

	# --- lawful, or murder: only those who see it know
	for fair: bool in [true, false]:
		revive(foe)
		mira.memory.entries.clear()
		_put(foe, spot)
		_put(mira, spot + Vector3(-4, 0.3, 0))
		mira.set_physics_process(true)
		player.global_position = spot + Vector3(1.2, 0.2, 0)
		mira.look_at(Vector3(player.global_position.x, mira.global_position.y, player.global_position.z))
		await wait(2)
		mira.look_at(Vector3(player.global_position.x, mira.global_position.y, player.global_position.z))
		if fair:
			foe.set_meta("struck_first", true)
		foe.take_hit(99999, player.global_position, 0.0)
		check(foe.dead and mira.memory.has("saw_me_kill") == not fair, "self-defence in front of her is %s" % ("no murder" if fair else "murder when he never raised a hand"))
	mira.set_physics_process(false)
	mira.global_position = spot + Vector3(0, 0, 400)
	revive(foe)
	foe._stats.yields = 0.35
	_put(foe, spot)
	foe.set_meta("struck_first", true)
	foe.give_up(player)
	check(not foe.Mortal.lawful(foe, foe.given_up), "whoever struck first or not: killing somebody on their knees is murder")

	# --- one NPC gives in to another, who stops
	revive(foe)
	_put(foe, spot)
	foe._stats.yields = 0.5
	_put(tess, spot + Vector3(1.4, 0.2, 0))
	tess._stats.traits.kindness = 0.9
	tess.traits.kindness = 0.9
	tess.power = foe.power
	tess.set_physics_process(true)
	foe.set_physics_process(true)
	player.global_position = spot + Vector3(20, 0.2, 0)
	tess.foe = foe
	foe.take_hit(int(foe.health.maximum * 0.6), tess.global_position, 0.0, str(tess.name), true)
	check(foe.given_up, "people give in to each other as well")
	hurt = foe.health.current
	for i in 240:
		await physics_frame
	check(foe.health.current == hurt and not foe.dead, "...and whoever has a heart lets them be")
	tess.foe = null
	tess.set_physics_process(false)

	# --- a head count: somebody of the crowd dies far from anybody, on a ship, once
	gen.population.Finish()
	var row := 0
	while gen.population.Person(row).island == "" or gen._bg.has(row):
		row += 1
	var isle: String = gen.population.Person(row).island
	var region: Dictionary = gen._regions_by_name()[isle]
	var one: Node3D = gen._spawn(row, spot + Vector3(3, 0.3, 0))
	await wait(3)
	var people: int = region.population
	var all: float = gen.all_coins()
	one.kill("sea")
	check(int(region.population) == people, "a body is still somebody till the world has let go of it")
	one.set_meta("sea", true)
	errands.bodies.the_sea_has(one)
	await wait(2)
	check(int(region.population) == people - 1 and not gen._bg.has(row), "then the island has one head fewer, once (%d -> %d)" % [people, int(region.population)])
	check(absf(gen.all_coins() - all) < 1.0, "and not a coin more or less in the world (%.1f)" % (gen.all_coins() - all))

	# --- you too
	player.health.heal_full()
	player.take_hit(99999, spot, 0.0)
	await wait(2)
	check(saves.dying, "at 0 you die")
