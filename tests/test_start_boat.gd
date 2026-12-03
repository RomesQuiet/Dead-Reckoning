extends "res://tests/test_base.gd"
## The start boat must float beside the dock, not sit in the ground (it spawned on land at the dock root).
func _init() -> void:
	scene_path = "res://src/view/main.tscn"
func run() -> void:
	await wait(30)
	var gen: Node = main.get_node("Generated")
	check(gen.terrain.terrain.height(boat.global_position.x, boat.global_position.z) < -0.5, "the start boat floats: no ground under it (%.2f)" % gen.terrain.terrain.height(boat.global_position.x, boat.global_position.z))
	var d: Node3D = gen.find_child("StartDock", false, false)
	print("boat ", boat.global_position, " ground there ", gen.terrain.terrain.height(boat.global_position.x, boat.global_position.z))
	print("dock ", d.get_meta("from"), " -> ", d.get_meta("to"))
	var a: Vector3 = d.get_meta("from"); var b: Vector3 = d.get_meta("to")
	for i in 11:
		var p := a.lerp(b, i / 10.0)
		print("  dock pt %d ground %.2f" % [i, gen.terrain.terrain.height(p.x, p.z)])
