extends "res://tests/test_base.gd"
## The start boat must float beside the dock, not sit in the ground (it spawned on land at the dock root).
func _init() -> void:
	scene_path = "res://src/view/main.tscn"
func run() -> void:
	await wait(30)
	var gen: Node = main.get_node("Generated")
	var highest := -INF  # the ground under the whole hull (2.8 x 7 m box, bottom 0.5 m under the boat's centre)
	for x in [-1.4, 0.0, 1.4]:
		for z in [-3.5, 0.0, 3.5]:
			var p: Vector3 = boat.global_transform * Vector3(x, 0, z)
			highest = maxf(highest, gen.terrain.terrain.height(p.x, p.z))
	var bottom: float = boat.global_position.y - 0.5
	check(highest < bottom - 0.3, "the start boat floats: the ground under its whole hull is below its keel (highest %.2f, keel %.2f)" % [highest, bottom])
	var d: Node3D = gen.find_child("StartDock", false, false)
	print("boat ", boat.global_position, " ground there ", gen.terrain.terrain.height(boat.global_position.x, boat.global_position.z))
	print("dock ", d.get_meta("from"), " -> ", d.get_meta("to"))
	var a: Vector3 = d.get_meta("from"); var b: Vector3 = d.get_meta("to")
	for i in 11:
		var p := a.lerp(b, i / 10.0)
		print("  dock pt %d ground %.2f" % [i, gen.terrain.terrain.height(p.x, p.z)])
