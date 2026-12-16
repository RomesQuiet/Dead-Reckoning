extends "res://tests/test_base.gd"
## NOT headless: a swordsman's yellow warning, a gunner's red aim, your parries, the Combat page.
## Godot --path . --script tests/probe_combat.gd -- /abs/prefix  -> _sword.png, _gunner.png, _page.png


func _shot(shot: String) -> void:
	RenderingServer.force_draw()  # (macOS barely draws a window hidden behind others)
	root.get_texture().get_image().save_png("%s_%s.png" % [OS.get_cmdline_user_args()[0], shot])


func run() -> void:
	await remove_npcs(["Brawler"])
	await wait(120)
	var pause: Node = root.get_node("Pause")
	pause.close()  # (losing focus can open it)
	var foe: Node3D = main.find_child("Brawler", true, false)
	foe.set_physics_process(false)
	player.bag = {"cutlass": 1}
	player.select_weapon("cutlass")
	player.fight.learn("blades", 60)
	player.fight.buy("lunge")
	player.stamina = 35.0
	player.fight.parries_used = 1
	player._pitch = -0.15
	player._apply_camera_rotation()
	await wait(20)
	var cam := root.get_viewport().get_camera_3d()
	var aim := -cam.global_basis.z
	aim = Vector3(aim.x, 0, aim.z).normalized()
	var right := Vector3(-aim.z, 0, aim.x)
	for shot: Array in [["sword", "cutlass", 2.4, foe.WINDUP_COLOR], ["gunner", "pistol", 8.0, foe.HEAVY_COLOR]]:
		foe.global_position = player.global_position + aim * float(shot[2]) + right * 0.9
		foe.look_at(Vector3(player.global_position.x, foe.global_position.y, player.global_position.z))
		foe.weapon = shot[1]
		foe.power = 12.0
		foe._set_action("idle")
		foe._set_action("attack_player")
		foe._material.albedo_color = shot[3]
		if foe._rig:
			foe._wear_tint()  # (its physics, which does this, is frozen here)
		foe.learn("Veteran")
		if foe._rig:
			foe._rig.once("Sword_Attack" if shot[1] == "cutlass" else "Pistol_Idle", 5.0)
		await wait(30)
		_shot(shot[0])
	# (2026-12-16) your own cutlass mid-swing: the blade's streak of light (swing_trail.gd)
	foe.global_position = player.global_position + Vector3(40, 0, 0)
	player.swing(1.0, 1.0, 0.4, 0.0, false, "blades", "Sword_Attack", 0.7)
	await wait(14)
	_shot("swing")
	player.fight.learn("fists", 12)
	pause.open()
	pause._page("combat")
	await wait(5)
	_shot("page")
