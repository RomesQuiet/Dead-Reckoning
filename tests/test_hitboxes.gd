extends "res://tests/test_base.gd"
## What you see is what stops you (developer, 2026-12-14: "every plan drawn must match the ground hitboxes"): a house's
## turret, bay window and dormer have shapes where they are drawn; the ground's shape is the mesh you see.


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var builder: Node3D = main.get_node_or_null("Props") if main.get_node_or_null("Props") else main.get_node("Generated")  # (the real world builds with Generated)
	var HouseStyle: GDScript = load("res://src/view/house_style.gd")
	# a house name whose dice give a turret and a bay window (both picked by the name)
	var name := ""
	for k in 4000:
		var p := {"name": "HitHouse%d" % k}
		if HouseStyle._roll(p, "turret", 4) == 0 and HouseStyle._roll(p, "balcony", 3) != 0 and HouseStyle._roll(p, "oriel", 2) == 0:
			name = p.name
			break
	check(name != "", "found a house name with a turret and a bay window")
	var at := Vector3(3000, 0, 3000)  # (open sea: nothing else in the way of the rays)
	var house := {"type": "house", "name": name, "pos": [at.x, at.z], "y": 0.0, "rot": 0.0, "size": [9.0, 7.0, 7.0], "floors": 2,
		"color": "#c9b79a", "roof": "#b5523b", "roof_style": "pitched", "clutter": false}
	builder.build([house])
	await wait(10)
	var space := builder.get_world_3d().direct_space_state
	var ray := func(from: Vector3, to: Vector3) -> Dictionary:
		var q := PhysicsRayQueryParameters3D.create(from, to)
		return space.intersect_ray(q)
	# the bay window sticks out 0.6 m over the door on the upper floor: a level ray toward the front hits its glass, not the wall
	var bay: Dictionary = ray.call(at + Vector3(0, 3.4 + 1.5, 20), at + Vector3(0, 3.4 + 1.5, 0))
	check(not bay.is_empty() and absf(bay.position.z - at.z - (3.5 + 0.6)) < 0.15, "the bay window stops you where it is drawn (hit %.2f m out, drawn 4.10)" % (bay.position.z - at.z if not bay.is_empty() else -1.0))
	# a balcony carries you, and its rail stops you
	var with := ""
	for k in 4000:
		if HouseStyle._roll({"name": "BalHouse%d" % k}, "balcony", 3) == 0:
			with = "BalHouse%d" % k
			break
	var there := at + Vector3(60, 0, 0)
	builder.build([house.merged({"name": with, "pos": [there.x, there.z]}, true)])
	await wait(10)
	var floor_: Dictionary = ray.call(there + Vector3(0.6, 6.0, 3.5 + 0.5), there + Vector3(0.6, 2.0, 3.5 + 0.5))
	var rail: Dictionary = ray.call(there + Vector3(0.6, 3.4 + 0.6, 20), there + Vector3(0.6, 3.4 + 0.6, 0))
	check(not floor_.is_empty() and absf(floor_.position.y - 3.5) < 0.3 and not rail.is_empty() and rail.position.z - there.z > 4.3, "a balcony holds you (floor at %.2f m, rail %.2f m out)" % [floor_.position.y if floor_ else -1.0, rail.position.z - there.z if rail else -1.0])
	# the turret stands at a front corner: a ray down onto it hits its cone roof, well above the eaves
	var r := clampf(3.5 * 0.32, 0.9, 1.5)
	var corner := Vector3(4.5 - r * 0.35, 0, 3.5 - r * 0.35)
	var hits := 0
	for side: float in [-1.0, 1.0]:
		var c := at + Vector3(side * corner.x, 0, corner.z)
		var down: Dictionary = ray.call(c + Vector3(0, 30, 0), c)
		if not down.is_empty() and down.position.y > 7.0 + 1.6:
			hits += 1
	check(hits == 1, "a ray down onto the turret hits its roof above the eaves (on the one corner it stands on)")
	# the ground: its collision is the mesh you see (one shape built from it)
	var gen := main.get_node_or_null("Generated")
	var chunk: Node = null
	if gen:
		for c: Node in gen.find_children("Chunk_*", "StaticBody3D", true, false):
			chunk = c
			break
	if chunk:
		var mi: MeshInstance3D = chunk.get_child(0)
		var col: CollisionShape3D = chunk.get_child(1)
		var tri: PackedVector3Array = mi.mesh.get_faces()
		var off := 0
		var landed := 0
		for k in 200:  # drop a ray in the middle of drawn triangles all over it: it must land on them
			var f := (k * 7919) % (tri.size() / 3) * 3
			var spot: Vector3 = mi.global_transform * ((tri[f] + tri[f + 1] + tri[f + 2]) / 3.0)
			var down_on := PhysicsRayQueryParameters3D.create(spot + Vector3(0, 0.4, 0), spot - Vector3(0, 0.4, 0), 1)
			var got: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(down_on)
			if got.is_empty() or got.collider == mi.get_parent():
				landed += 1 if not got.is_empty() else 0
				off += 1 if got.is_empty() or absf(got.position.y - spot.y) > 0.02 else 0
		check(col.shape is HeightMapShape3D and landed > 100 and off == 0, "the ground's shape is the triangles drawn (%d rays, %d off)" % [landed, off])
	# a cannonball strikes the planks, not the air round them (2026-12-26)
	if gen:
		var target: Node3D = get_first_node_in_group("boat")
		var ball: Node3D = load("res://src/view/cannonball.gd").new()
		gen.add_child(ball)
		ball.set_physics_process(false)
		var side: Vector3 = target.global_basis.x
		ball.global_position = target.global_position + side * 2.6 + Vector3.UP * 0.3
		check(not ball._strikes(target, ball.global_position + side * 1.0), "a ball a metre off her side has not hit her")
		ball.global_position = target.global_position + Vector3.UP * 0.3
		check(ball._strikes(target, target.global_position + side * 6.0 + Vector3.UP * 0.3), "one through her side has")
		ball.free()
