extends "res://tests/test_base.gd"
## The dodge (src/view/player/evade.gd) and the timed warning light (src/view/glint.gd).

const Combat := preload("res://src/sim/combat.gd")


func _press(action: StringName) -> void:
	Input.action_press(action)
	await wait(2)
	Input.action_release(action)


func _rest() -> void:
	for a: String in ["move_forward", "move_left", "sprint", "dodge", "crouch", "block"]:
		Input.action_release(a)
	await wait(90)
	player.global_position = Vector3(0, 0.1, 0)
	player.velocity = Vector3.ZERO
	player.stamina = player.STAMINA_MAX
	player.health.heal_full()
	await wait(10)


func run() -> void:
	await remove_npcs()
	await _rest()
	var cfg: Dictionary = Combat.cfg().dodge

	var from := player.global_position
	var full: float = player.stamina
	await _press("dodge")
	check(player.evade.kind == "roll" and player.health.invulnerable, "alone, dodge rolls, and nothing hits you early in it")
	check(player.stamina < full, "it costs stamina")
	await wait(int(float(cfg.roll.safe[1]) * 60.0) + 2)
	check(player.evade.active() and not player.health.invulnerable, "the end of a roll is not safe")
	await wait(30)
	var far := (player.global_position - from).length()
	check(not player.evade.active() and far > 3.2 and far < 5.5, "a roll covers %.1f m and ends" % far)

	await _rest()
	await _press("dodge")
	for i in 3:
		await wait(int(float(cfg.roll.time) * float(cfg.chain_from) * 60.0) + 2)
		await _press("dodge")
	check(player.evade.chain == 4 and player.evade.active() and not player.health.invulnerable and player.tired_left > 0.0, "the fourth roll in a row leaves you open (chain %d)" % player.evade.chain)

	await _rest()
	player.stamina = 0.0
	await _press("dodge")
	check(player.evade.active() and not player.health.invulnerable, "with no breath you still move, unprotected")

	await _rest()
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await wait(40)
	await _press("crouch")
	var sliding: bool = player.evade.kind == "slide"
	await wait(10)
	check(sliding and player.health.invulnerable and not player.stealth.crouched, "at a sprint, crouch slides")
	Input.action_release("move_forward")
	Input.action_release("sprint")

	await _rest()
	player.knock_down()
	await wait(5)
	await _press("dodge")
	check(player.knocked_down_left > 0.0, "not the instant you hit the ground")
	await wait(30)
	await _press("dodge")
	check(player.knocked_down_left <= 0.0 and player.evade.kind == "roll", "knocked down, dodge rolls you up")

	await _rest()
	await _press("dodge")
	player.take_hit(10, player.global_position + Vector3(0, 0, -1), 0.0)
	check(player.health.current == player.health.maximum and player.evade.counter_left > 0.0, "a dodge at the last moment opens a counter")

	# The light: it flashes a moment before the blow, late enough to act on, early enough to make it.
	for red: bool in [false, true]:
		var lead := float(Combat.cfg().fighting.flash_red if red else Combat.cfg().fighting.flash_gold)
		var holder := Node3D.new()
		main.add_child(holder)
		var till := [1.0]
		var g: Node3D = load("res://src/view/glint.gd").warn(holder, load("res://src/view/glint.gd").RED if red else load("res://src/view/glint.gd").GOLD, Vector3.ZERO, func() -> float: return till[0])
		await process_frame
		var early: bool = g.flashed
		var at := -1.0
		while till[0] > 0.0:
			till[0] -= 1.0 / 60.0
			await process_frame
			if at < 0.0 and g.flashed:
				at = till[0]
		check(not early and absf(at - lead) < 0.05, "the %s light flashes %.2f s before the blow" % ["red" if red else "gold", at])
		var window: float = cfg.roll.safe[1] if red else 0.25
		check(lead - 0.2 < window and lead - 0.3 > 0.0, "press 0.2-0.3 s after it and you make it")
		for i in 20:
			await process_frame
		check(not is_instance_valid(g), "and is gone after")
		holder.free()
