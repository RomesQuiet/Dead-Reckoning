extends "res://tests/test_base.gd"
## M1.7 combat v2: 3-hit combo, block + guard (both sides), guard break, Shockwave special.

const Brain := preload("res://src/sim/brain.gd")
const Data := preload("res://src/sim/data.gd")


func _press(action: StringName) -> void:
	Input.action_press(action)
	await wait(2)
	Input.action_release(action)


func run() -> void:
	await remove_npcs(["Brawler", "BrawlerFarIsland"])
	var b: CharacterBody3D = main.get_node("Brawler")
	var b2: CharacterBody3D = main.get_node("BrawlerFarIsland")
	for n in [b, b2]:
		n.set_physics_process(false)  # frozen: only our hits change them
	await wait(10)
	player.global_position = Vector3.ZERO
	b.global_position = Vector3(0, 0, -1.3)
	b2.global_position = Vector3(50, 0, 50)
	await wait(5)

	# 1. Combo: 15, 18, then a 30 finisher.
	var hp: int = b.health.current
	var dealt := []
	for i in 3:
		await _press("attack")
		dealt.append(hp - b.health.current)
		hp = b.health.current
		await wait(18)  # 0.3 s: after the recovery, inside the 0.6 s window
		b.global_position = Vector3(0, 0, -1.3)  # undo knockback so the next hit reaches
	check(dealt == [15, 18, 30], "combo deals 15, 18, then a 30 finisher (%s)" % str(dealt))
	await wait(60)  # let the window run out
	hp = b.health.current
	await _press("attack")
	check(hp - b.health.current == 15, "waiting too long restarts the combo at hit 1")
	b.health.heal_full()

	# 2. Brutes block while you attack them up close, and attack otherwise.
	var brute: Array = Data.load_json("res://data/ai/brute.json").actions
	var ctx := {"aggression": 1.0, "player_in_aggro": 1.0}
	check(Brain.choose(brute, ctx) == "attack_player", "brute attacks when you aren't attacking")
	ctx.player_attacking = 1.0
	check(Brain.choose(brute, ctx) == "block", "brute blocks when you're attacking it up close")

	# 3. A blocking enemy takes 20%; the finisher breaks the guard: full damage + long stun.
	await wait(60)
	b._set_action("block")
	hp = b.health.current
	await _press("attack")
	check(hp - b.health.current == 3 and b.action == "block", "a blocked jab only does 3 (20% of 15)")
	await wait(18)
	b.global_position = Vector3(0, 0, -1.3)
	await _press("attack")
	await wait(18)
	b.global_position = Vector3(0, 0, -1.3)
	hp = b.health.current
	await _press("attack")
	check(hp - b.health.current == 30 and b.action != "block" and b._stagger_left > 1.0, "the finisher breaks the guard: full 30 and a %.1f s stun" % b._stagger_left)

	# 4. Shockwave: hits everyone within 4, breaks guards, pushes them away, then cools down.
	b.health.heal_full()
	b2.health.heal_full()
	b.global_position = Vector3(2.5, 0, 0)
	b2.global_position = Vector3(0, 0, 6)  # out of range
	b._set_action("block")
	await wait(70)  # any combo recovery over
	await _press("special")
	check(b.health.current == b.health.maximum - 25 and b.action != "block", "Shockwave hits through a block (25 damage)")
	check(b2.health.current == b2.health.maximum, "Shockwave misses someone 6 away")
	check(b.velocity.x > 5.0, "Shockwave knocks them away (%.1f units/s outward)" % b.velocity.x)
	await _press("special")
	check(b.health.current == b.health.maximum - 25, "Shockwave can't be used again during its cooldown")
	b.set_physics_process(true)
	await wait(90)
	check(b.is_on_floor() and absf(b.global_position.y) < 0.1, "knocked-away enemy lands back on the ground (y=%.2f)" % b.global_position.y)
	await remove_npcs()

	# 5. Player block: 20% damage, guard drains, guard break stuns, then hits land in full.
	player.health.heal_full()
	player.global_position = Vector3.ZERO
	Input.action_press("block")
	await wait(3)
	var php: int = player.health.current
	player.take_hit(10, Vector3(0, 0, -2), 6.0)
	check(php - player.health.current == 2 and player.guard == 75.0, "blocking: a 10 hit does 2, guard 100 -> 75")
	for i in 3:
		player.take_hit(10, Vector3(0, 0, -2), 0.0)
	check(player.guard == 0.0 and player.stunned_left > 0.5 and not player.blocking, "the 4th blocked hit breaks your guard: stunned")
	php = player.health.current
	player.take_hit(10, Vector3(0, 0, -2), 0.0)
	check(php - player.health.current == 10, "guard broken: the next hit lands in full")
	Input.action_release("block")
	await wait(180)  # stun over, 1 s pause, then refill
	check(player.guard > 50.0 and player.stunned_left == 0.0, "guard refills after a pause (%.0f)" % player.guard)

	# 6. Physics: blocking makes you walk at 40% speed.
	player.global_position = Vector3.ZERO
	await wait(10)
	Input.action_press("move_forward")
	await wait(60)
	Input.action_release("move_forward")
	var free_walk := player.global_position.length()
	await wait(30)
	player.global_position = Vector3.ZERO
	await wait(10)
	Input.action_press("block")
	Input.action_press("move_forward")
	await wait(60)
	Input.action_release("move_forward")
	Input.action_release("block")
	var block_walk := player.global_position.length()
	check(absf(block_walk / free_walk - 0.4) < 0.08, "blocking walk is ~40%% of normal (%.1f vs %.1f)" % [block_walk, free_walk])
