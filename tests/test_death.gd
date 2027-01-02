extends "res://tests/test_base.gd"
## Dying (developer, 2027-01-02: "the game just breaks and saves the death, no death screen"): the death screen comes,
## nothing is saved over the living, and nothing in the world turns into not-a-number.


func run() -> void:
	var saves: Node = root.get_node("SaveGame")
	await wait(10)
	saves.auto.on = true
	saves.auto.start(player)  # (an autosave half way through as you die)
	player.health.invulnerable = false
	player.take_hit(99999, player.global_position + Vector3.RIGHT, 0.0)
	check(saves.dying, "health 0: you die")
	check(not saves.auto.busy(), "the autosave half done is dropped")
	check(saves.save_game(saves.slot_dir + "dead.json") != "Saved" and not FileAccess.file_exists(saves.slot_dir + "dead.json"), "the dead save nothing")
	await create_timer(saves.DEATH_DELAY + 1.0).timeout
	check(saves._chooser != null and paused, "the death screen is up")
	var broken: Array = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return not n.global_transform.is_finite())
	check(broken.is_empty() and player.global_transform.is_finite(), "nobody turned into not-a-number (%d)" % broken.size())
	saves._close_death()
