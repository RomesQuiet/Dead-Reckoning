extends "res://tests/test_base.gd"
## ADR-008: the power curve and ranks, parries that run out (yours and theirs), finite guards, heavy blows, red
## attacks, abilities paid in stamina, mastery points, armed enemies and gunners, and what a save keeps.

const Combat := preload("res://src/sim/combat.gd")

var foe: CharacterBody3D


func _press(action: StringName) -> void:
	Input.action_press(action)
	await wait(2)
	Input.action_release(action)
	await wait(9)  # (the blow lands a moment after the press)


## You at the origin facing -Z, them `ahead` metres in front, frozen, fresh.
func _setup(ahead: float, power: float = 1.0) -> void:
	Input.action_release("block")
	await wait(90)  # stuns, recoveries and combo windows over
	player.global_position = Vector3.ZERO
	player.velocity = Vector3.ZERO
	player._model.rotation.y = 0.0
	player.health.heal_full()
	player.stamina = player.STAMINA_MAX
	player.guard = 100.0
	player.fight.rest()
	if foe.out_of_it():
		revive(foe, foe.global_position)
	foe._stats.yields = 0.0  # (this one never gives in)
	foe.set_physics_process(false)
	foe._set_action("idle")
	foe.global_position = Vector3(0, 0, -ahead)
	foe.velocity = Vector3.ZERO
	foe.health.heal_full()
	foe.power = power
	foe.weapon = ""
	foe._parries_used = 0
	foe._guard_used = 0.0
	foe._gun_wait = 0.0
	foe._cooldown_left = 0.0
	foe._windup_left = 0.0
	foe._stagger_left = 0.0
	await wait(3)


func _wall(z: float) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6, 4, 0.4)
	shape.shape = box
	wall.add_child(shape)
	main.add_child(wall)
	wall.global_position = Vector3(0, 2, z)
	return wall


func run() -> void:
	var pause: Node = root.get_node("Pause")
	await remove_npcs(["Brawler"])
	foe = main.get_node("Brawler")
	await wait(10)

	# 1. The scale
	check(Combat.fight_factor(1, 1) == 1.0 and Combat.fight_factor(5, 1) > 1.1 and Combat.fight_factor(5, 1) < 1.35,
		"five points on an ordinary person is a clear edge, not a rout (x%.2f)" % Combat.fight_factor(5, 1))
	check(Combat.fight_factor(100, 1450) < 0.25, "and a legend still shrugs you off (x%.2f)" % Combat.fight_factor(100, 1450))
	check([Combat.rank_index(1), Combat.rank_index(4), Combat.rank_index(20), Combat.rank_index(2000)] == [0, 1, 2, 5], "power sorts into ranks")

	# 2. Your parries run out
	await _setup(1.3)
	var parried := 0
	for i in 3:
		Input.action_press("block")
		await wait(3)
		var guard: float = player.guard
		player.take_hit(5, foe.global_position, 0.0, foe)
		if player.guard == guard:
			parried += 1
		Input.action_release("block")
		await wait(40)  # long enough to open a new window
	check(parried == 2 and player.fight.parries() == 0 and player.guard < 100.0, "two parries, then the third well-timed press only blocks (%d)" % parried)
	await wait(360)
	check(player.fight.parries() == 1, "one comes back after a while")
	# mashing: pressing again at once opens no window
	Input.action_press("block")
	await wait(3)
	Input.action_release("block")
	await wait(3)
	Input.action_press("block")
	await wait(3)
	var before_guard: float = player.guard
	player.take_hit(5, foe.global_position, 0.0, foe)
	check(player.guard < before_guard and player.fight.parries() == 1, "tapping guard again and again parries nothing")

	# 3. Red attacks: no guard, no parry
	await _setup(1.3)
	Input.action_press("block")
	await wait(3)
	var hp: int = player.health.current
	player.take_hit(10, foe.global_position, 0.0, foe, true)
	check(hp - player.health.current == 10 and player.fight.parries() == 2 and player.guard == 100.0, "a red attack goes through guard and parry")

	# 4. Their parries run out too
	await _setup(1.3, 4.0)
	foe._set_action("block")
	check(foe.parries_left() == 1, "a Fighter has one parry")
	await _press("attack")
	check(foe.health.current == foe.health.maximum and player.stunned_left > 0.4 and foe.parries_left() == 0,
		"a guarding Fighter turns your jab aside and you reel (%.1f s)" % player.stunned_left)
	check("Fighter" in foe.known, "trading blows tells you how good they are")
	await wait(90)
	foe.global_position = Vector3(0, 0, -1.3)
	foe._set_action("block")
	await _press("attack")
	check(foe.health.current < foe.health.maximum, "with the parry spent, the next jab gets through the guard")
	await _setup(1.3)
	check(foe.parries_left() == 0, "an ordinary person has none")

	# 5. A guard is only so big
	foe._set_action("block")
	for i in 3:
		foe.take_hit(15, Vector3.ZERO, 0.0)
	check(foe.action == "block", "three soaked blows leave the guard up")
	foe.take_hit(15, Vector3.ZERO, 0.0)
	check(foe.action != "block" and foe._stagger_left > 1.0, "the fourth breaks it: they're stunned")

	# 6. Heavy blow: slow, can't be parried, breaks guard
	await _setup(1.5, 4.0)
	foe._set_action("block")
	await _press("heavy")
	check(foe.health.current == foe.health.maximum, "a heavy blow takes a moment to land")
	await wait(40)
	var want := int(round(32 * Combat.fight_factor(player.power(), 4.0)))
	check(foe.health.maximum - foe.health.current == want and foe.action != "block" and foe.parries_left() == 1 and player.stunned_left == 0.0,
		"then it goes through the guard unparried (%d)" % (foe.health.maximum - foe.health.current))
	check(player.stamina < player.STAMINA_MAX - 10.0, "it costs stamina")

	# 7. Perfect dodge
	await _setup(1.3)
	player.stamina = 40.0
	await _press("dodge")
	hp = player.health.current
	var tired: float = player.stamina
	player.take_hit(10, foe.global_position, 0.0, foe)
	check(player.health.current == hp and player.stamina == tired + 20.0, "a blow dodged at the last moment gives stamina back")
	foe._attack_kind = "knockdown"
	foe.global_position = player.global_position + Vector3(0, 0, -1.0)
	foe._finish_attack()
	check(player.knocked_down_left <= 0.0, "and a knockdown you dodge doesn't floor you")

	# 8. Mastery: points per style, spent only on that style
	player.fight.xp = {"fists": 0, "blades": 0, "guns": 0}
	player.fight.perks = {}
	check(Combat.level(0) == 0 and Combat.level(10) == 1 and Combat.level(550) == 10, "ten levels")
	check(not player.fight.buy("heavy_hands"), "no level, no point")
	var power: float = player.power()
	player.fight.learn("fists", 30)
	check(player.fight.level("fists") == 2 and player.fight.points("fists") == 2 and player.fight.points("blades") == 0 and player.power() == power + 2.0,
		"hitting with your fists raises fist mastery: 2 points and +2 power")
	check(player.fight.buy("heavy_hands") and player.fight.buy("heavy_hands") and not player.fight.buy("heavy_hands") and not player.fight.buy("keen_edge"),
		"the points buy fist skills and nothing else")
	check(is_equal_approx(player.fight.damage_mult("fists"), 1.20) and player.fight.damage_mult("blades") == 1.0, "and make only your fists hit harder")
	var cleaned: Array = Combat.clean({"fists": 10}, {"footwork": 5, "heavy_hands": 4, "flying": 1})
	check(cleaned[1] == {"footwork": 1}, "a tampered save can't hold more than its points (%s)" % str(cleaned[1]))

	# 9. Techniques (ADR-010): a base move and twists, as your mastery allows
	check(player.fight.made.fists[0].base == "kick" and player.fight.made.blades[0].base == "lunge", "you start with one move for each kind of weapon")
	check(Combat.build({"base": "kick", "twists": ["heavy", "long"]}).name == "Heavy Long Kick" and Combat.build({"base": "kick", "twists": ["heavy", "long"]}).cost == 53
		and is_equal_approx(Combat.build({"base": "kick", "twists": ["heavy"]}).damage, 22 * 1.4), "twists change the numbers, the cost and the name")
	check(player.fight.set_technique("fists", 0, "kick", ["heavy"]) and not player.fight.set_technique("fists", 0, "kick", ["heavy", "long"]) and not player.fight.set_technique("fists", 0, "palm", [])
		and not player.fight.set_technique("fists", 0, "kick", ["deep"]), "mastery 2: one twist, no moves from further on, only twists that fit")
	check(Combat.clean_made({"fists": [{"base": "palm", "twists": ["nonsense"]}, 5]}, {"fists": 0}).fists[0].base == "kick", "a tampered save can't hold moves you haven't opened")
	player.fight.set_technique("fists", 0, "kick", [])
	player.fight.made.fists[1] = {"base": "", "twists": []}
	await _setup(1.8)
	player.stamina = 20.0
	check(not player.fight.use_ability(0), "too tired to kick")
	player.stamina = player.STAMINA_MAX
	check(not player.fight.use_ability(1), "nothing on the second key")
	await _press("ability_1")
	check(foe.health.current < foe.health.maximum - 20 and foe.velocity.z < -8.0 and player.stamina < 75.0,
		"Kick hurts, throws them back and costs stamina (%.0f left)" % player.stamina)
	# a blade: Lunge moves you, hits, and stops at walls
	player.bag = {"cutlass": 1, "pistol": 1, "shot": 5}
	player.weapon = "cutlass"
	player.fight.learn("blades", 60)
	check(player.fight.set_technique("blades", 0, "whirlwind", []) and player.fight.set_technique("blades", 1, "lunge", []), "either move on either key")
	await _setup(40.0)
	await _press("ability_2")
	await wait(40)
	check(absf(-player.global_position.z - 5.0) < 1.0 and absf(player.global_position.y) < 0.2, "a lunge carries you about 5 m (%.1f)" % -player.global_position.z)
	await _setup(4.0)
	await _press("ability_2")
	await wait(40)
	check(foe.health.current < foe.health.maximum and -player.global_position.z < 3.8, "it cuts whoever is in the way and stops there (%.1f)" % -player.global_position.z)
	await _setup(40.0)
	var wall := _wall(-2.0)
	await wait(3)
	await _press("ability_2")
	await wait(40)
	check(player.global_position.z > -1.8 and player.global_position.z < -0.8, "and a wall stops it (z %.2f)" % player.global_position.z)
	wall.free()
	await _setup(2.0)
	foe.global_position = Vector3(0, 0, 2.0)  # behind you
	await _press("ability_1")
	check(foe.health.current < foe.health.maximum, "Whirlwind reaches behind you")
	var blade_xp: int = player.fight.xp.blades
	await _setup(1.5)
	foe.health.current = 1
	foe.remove_meta("beaten_day")  # (each person teaches you once a day)
	await _press("attack")
	check(foe.dead and player.fight.xp.blades == blade_xp + 6, "a fight won with a blade teaches blades (+%d)" % (player.fight.xp.blades - blade_xp))
	revive(foe, Vector3(0, 0, -1.5))

	# 10. Guns: Quick Load and Deadeye
	player.weapon = "pistol"
	player.fight.learn("guns", 60)
	check(player.fight.set_technique("guns", 0, "quick_load", []) and player.fight.set_technique("guns", 1, "deadeye", []), "gun moves")
	player.fight.rest()
	player.reload_left = 2.0
	check(player.fight.use_ability(0) and player.reload_left == 0.0, "Quick Load")
	check(player.fight.use_ability(1) and player.fight.deadeye_left > 0.0, "Deadeye is armed")

	# 10b. What a weapon is like: a knife in the back, an estoc through a guard, a club on one; a hungry blow
	player.bag = {"knife": 1, "estoc": 1, "club": 1, "pistol": 1}
	player.weapon = "knife"
	await _setup(1.4)
	foe.rotation.y = PI  # facing you
	player.swing(10.0, 2.0, 0.3, 0.0, false, "blades", "")
	var front: int = foe.health.maximum - foe.health.current
	await _setup(1.4)
	foe.rotation.y = 0.0  # his back to you
	player.swing(10.0, 2.0, 0.3, 0.0, false, "blades", "")
	check(foe.health.maximum - foe.health.current > front * 2, "a knife from behind: %d, from the front %d" % [foe.health.maximum - foe.health.current, front])
	var through := {}
	for w: String in ["knife", "estoc"]:
		player.weapon = w
		await _setup(1.4)
		foe._parries_used = 99
		foe._set_action("block")
		foe.rotation.y = PI
		player.swing(20.0, 2.0, 0.3, 0.0, false, "blades", "")
		through[w] = foe.health.maximum - foe.health.current
	check(through.estoc > through.knife * 2, "an estoc goes through a guard (%d against %d)" % [through.estoc, through.knife])
	check(Combat.family({"kind": "weapon", "family": "blunt"}).guard > 2.0 and Combat.family({}).back == 1.0, "a club wears guards down; bare hands are bare hands")
	player.weapon = ""
	player.health.current = 50
	player.fight.xp.fists = 60
	check(player.fight.set_technique("fists", 0, "kick", ["leeching"]), "a hungry kick")
	await _setup(1.6)
	player.health.current = 50
	player.fight.use_ability(0)
	check(player.health.current == 50, "closes no wound of an ordinary fighter (law 1)")
	await _setup(1.6)
	var trained: float = player.trained
	player.trained = 400.0
	player.health.current = 50
	player.stamina = player.STAMINA_MAX
	player.fight.use_ability(0)
	check(player.health.current == 57, "a master's gives health back (%d)" % player.health.current)
	player.trained = trained
	player.fight.set_technique("fists", 0, "kick", ["twin"])
	await _setup(1.6)
	player.fight.use_ability(0)
	var once: int = foe.health.current
	foe.global_position = player.global_position + Vector3(0, 0, -1.6)
	await wait(30)
	check(foe.health.current < once, "a twin kick lands twice")
	player.fight.xp.fists = 30
	player.fight.made = Combat.clean_made(null, player.fight.xp)

	# 11. Armed enemies
	player.weapon = ""
	await _setup(1.5)
	foe.weapon = "cutlass"
	foe._set_action("attack_player")
	check(foe._model.find_child("Held", true, false) != null and foe._reach() > 1.9, "a swordsman draws his blade and reaches further")
	foe._attack_kind = "punch"
	hp = player.health.current
	foe._blow_mult = 1.0  # (whatever flurry they were in)
	foe._finish_attack()
	check(hp - player.health.current == int(round((10 + 12 * 0.6) * Combat.fight_factor(foe.power, player.power()))), "and cuts harder than a fist (%d)" % (hp - player.health.current))
	foe._set_action("idle")
	await wait(2)
	check(foe._model.find_child("Held", true, false) == null, "and puts it away after")

	# 12. A gunner: a red aim, and cover or a dodge saves you
	await _setup(9.0)
	foe.weapon = "pistol"
	check(foe._can_shoot(player, 9.0) and not foe._can_shoot(player, 2.0), "a pistol is for someone at a distance")
	wall = _wall(-4.0)
	await wait(3)
	check(not foe._can_shoot(player, 9.0), "not through a wall")
	wall.free()
	await wait(3)
	hp = player.health.current
	await _press("dodge")
	foe._fire(player)
	check(player.health.current == hp, "dodge the shot")
	await _setup(9.0)
	foe.weapon = "pistol"
	foe._think_left = 0.0
	foe.set_physics_process(true)
	hp = player.health.current
	await wait(20)
	var aimed: bool = foe._attack_kind == "shot" and foe._windup_left > 0.0
	await wait(90)
	check(aimed and player.health.current < hp and foe._gun_wait > 4.0, "left alone, they aim, fire and have to load (-%d)" % (hp - player.health.current))
	foe.set_physics_process(false)

	# 13. Soldiers are Fighters with steel
	var npc: CharacterBody3D = load("res://src/view/npcs/character.tscn").instantiate()
	var stats: Dictionary = foe._stats.duplicate(true)
	stats.merge({"id": "guard", "role": "soldier"}, true)
	npc.stats = stats
	main.add_child(npc)
	check(npc.power >= 3.2 and npc.power <= 6.0 and npc.weapon in ["cutlass", "sabre", "pistol"] and npc.parries_left() == 1, "a soldier: power %.1f, one parry, a %s" % [npc.power, npc.weapon])
	npc.free()

	# 14. The skill tree and the save
	pause.open()
	pause._page("skills")
	await wait(2)
	pause._root.find_child("Perk_footwork", true, false).pressed.emit()
	check(pause._root.find_child("Learn", true, false).disabled, "the tree shows a skill; no points left in fists")
	pause._root.find_child("Move_lunge", true, false).pressed.emit()
	check(pause._root.find_child("Key_blades_1", true, false) != null and pause._root.find_child("Twist_blades_0_heavy", true, false) != null, "and lets you put your techniques together")
	player.fight.learn("fists", 30)
	pause._page("skills")
	await wait(2)
	pause._root.find_child("Perk_footwork", true, false).pressed.emit()
	pause._root.find_child("Learn", true, false).pressed.emit()
	await wait(2)
	player.fight.set_technique("fists", 1, "", [])
	player.fight.made.fists[1] = {"base": "second_wind", "twists": []}
	pause.close()
	check(player.fight.ranks_of("footwork") == 1, "a button spends the point")
	player.weapon = ""
	player.stamina = 62.0
	player.health.current = 20
	check(player.fight.use_ability(1) and player.health.current == 20 and player.stamina > 80.0, "Second Wind gives breath, not health (%d)" % int(player.stamina))
	player.fight._wind_wait = 0.0
	player.stamina = player.STAMINA_MAX
	player.trained = 400.0
	check(player.fight.use_ability(1) and player.health.current == 55, "a master's gives health too")
	player.stamina = player.STAMINA_MAX
	check(not player.fight.use_ability(1), "and not again straight away")
	var saved: Dictionary = player.save_state()
	var xp: Dictionary = player.fight.xp.duplicate()
	var perks: Dictionary = player.fight.perks.duplicate()
	player.fight.xp = {"fists": 0, "blades": 0, "guns": 0}
	player.fight.perks = {}
	player.load_state(JSON.parse_string(JSON.stringify(saved)))
	check(player.fight.xp == xp and player.fight.perks == perks, "mastery and skills survive a reload")
