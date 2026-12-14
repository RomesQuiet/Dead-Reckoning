extends "res://tests/test_base.gd"
## Headless: physics time per tick in the start town, then again without the rock colliders (art pass, 2026-12-14),
## then without the plant trunks too. Godot --headless --path . --script tests/probe_physics_cost.gd


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	await wait(600)
	print("PHYS with everything            %.2f ms/tick (%d shapes)" % [await _measure(), _count()])
	for c: Node in main.get_node("Generated/Terrain").find_children("*", "CollisionShape3D", true, false):
		if (c as CollisionShape3D).shape is ConvexPolygonShape3D:
			c.queue_free()
	await wait(5)
	print("PHYS without rock colliders     %.2f ms/tick (%d shapes)" % [await _measure(), _count()])
	for c: Node in main.get_node("Generated/Terrain").find_children("*", "CollisionShape3D", true, false):
		if (c as CollisionShape3D).shape is CylinderShape3D:
			c.queue_free()
	await wait(5)
	print("PHYS without plant trunks too   %.2f ms/tick (%d shapes)" % [await _measure(), _count()])


func _count() -> int:
	return main.get_node("Generated/Terrain").find_children("*", "CollisionShape3D", true, false).size()


func _measure() -> float:
	var sum := 0.0
	for k in 300:
		await root.get_tree().physics_frame
		sum += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	return sum / 300.0
