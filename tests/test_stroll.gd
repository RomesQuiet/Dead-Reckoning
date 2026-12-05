extends "res://tests/test_base.gd"
## People are not statues: an idle person with "stroll" walks to a few spots round their place, rests, walks on
## (never beyond the leash), and one without it stands still. Evening slots send workers part-way home.
const WorldGen := preload("res://src/sim/worldgen.gd")


func run() -> void:
	await remove_npcs(["Mira", "Rook"])
	var n: CharacterBody3D = main.get_node("Mira")
	player.global_position = n.global_position + Vector3(0, 0, 40)
	n._stats["stroll"] = true
	var spots := {}
	var farthest := 0.0
	for i in 1500:  # 25 s
		await wait(1)
		var p := Vector2(n.global_position.x, n.global_position.z)
		spots[Vector2i(int(p.x / 3.0), int(p.y / 3.0))] = true
		farthest = maxf(farthest, p.distance_to(Vector2(n._home.x, n._home.z)))
	check(spots.size() >= 4, "a stroller visits several places (%d cells)" % spots.size())
	check(farthest > 3.0 and farthest <= n.LEASH, "and stays within the leash of their spot (%.1f m of %.0f)" % [farthest, n.LEASH])
	var still: CharacterBody3D = main.get_node("Rook")
	still._stats["stroll"] = false
	var start := still.global_position
	await wait(900)
	check(still.global_position.distance_to(start) < 2.0, "without the stroll flag a person stays put")
	var routine: Array = WorldGen._promenade([0.0, 0.0], [10.0, 20.0]) as Array
	check(absf(routine[0] - 4.0) < 0.01 and absf(routine[1] - 8.0) < 0.01, "the evening walk is part-way from work toward home")
