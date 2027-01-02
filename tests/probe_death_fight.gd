extends "res://tests/test_base.gd"
## Die in a real land fight: does the screen come, and does anybody become not-a-number on the way?


func run() -> void:
	var saves: Node = root.get_node("SaveGame")
	await wait(30)
	var foes: Array = get_nodes_in_group("npc").slice(0, 6)
	var bad := {}
	for round_ in 6:
		player.health.heal_full()
		player.health.current = 30
		for k in foes.size():
			var f: Node3D = foes[k]
			revive(f)
			f.global_position = player.global_position + Vector3(1.4, 0.2, 0).rotated(Vector3.UP, k)
			f._home = f.global_position
			f._routine = []
			f.set_physics_process(true)
			f._set_action("attack_player")
		var died_at := -1
		for i in 1800:
			await physics_frame
			if i % 20 == 0 and not saves.dying:
				player.fight.press_attack() if player.fight.has_method("press_attack") else Input.action_press("attack")
			else:
				Input.action_release("attack")
			for n: Node3D in [player] + foes:
				if not n.global_transform.is_finite() and not bad.has(n.name):
					bad[n.name] = "frame %d of round %d, action %s" % [i, round_, n.get("action")]
			if saves.dying and died_at < 0:
				died_at = i
			if saves._chooser != null:
				break
		print("round %d: died at %d, screen %s, health %d, scale %.2f" % [round_, died_at, saves._chooser != null, player.health.current, Engine.time_scale])
		check(saves._chooser != null, "round %d: the death screen is up" % round_)
		saves._close_death()
		player.global_position += Vector3(0.5, 0.2, 0)
	check(bad.is_empty(), "nobody became not-a-number %s" % str(bad))
