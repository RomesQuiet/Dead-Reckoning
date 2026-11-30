extends "res://tests/test_base.gd"
## M1.5 island blockout physics: docks hold you above the water, houses/trees are solid, paths aren't.


func _walk(action: String, frames: int) -> void:
	Input.action_press(action)
	await wait(frames)
	Input.action_release(action)
	await wait(10)


func run() -> void:
	await remove_npcs()
	var props: Node = main.get_node("Props")
	check(props.get_child_count() >= 20, "island props were built from data (%d)" % props.get_child_count())

	# 1. Walk from the island onto the Start dock (camera faces -Z, dock runs north to z=-38).
	player.global_position = Vector3(-16, 0, -20)
	await wait(20)
	await _walk("move_forward", 150)  # 5 u/s * 2.5 s = ~12 units north
	var p: Vector3 = player.global_position
	check(p.z < -27.0 and p.z > -38.0, "walked out along the dock (z=%.1f)" % p.z)
	check(absf(p.y) < 0.1 and player.is_on_floor(), "the dock holds you at ground height over the water (y=%.2f)" % p.y)
	# 2. Walk off the end -> you're in the water (feet on the sea floor), not floating.
	await _walk("move_forward", 120)
	check(player.global_position.z < -38.0 and player.global_position.y < -0.9, "walking off the end drops you into the sea (y=%.2f)" % player.global_position.y)

	# 3. A house wall is solid: walking into TownHouseA (5 wide, centre x=16, z=8) beside its door stops at the wall.
	player.global_position = Vector3(17.8, 0, 16)  # south of it, off the door (door 1.6 m wide in the middle of this wall)
	await wait(20)
	await _walk("move_forward", 120)
	var z := player.global_position.z
	check(z > 10.0 and z < 10.8, "a house wall stops you (z=%.2f, wall at 10.0 + body radius)" % z)

	# 4. Paths are paint: walking along one doesn't lift or stop you.
	player.global_position = Vector3(7, 0, 5)
	await wait(20)
	check(absf(player.global_position.y) < 0.05, "a path doesn't lift you (y=%.3f)" % player.global_position.y)

	# 5. The boat can't sail through a dock.
	boat.global_position = Vector3(-26, boat.global_position.y, -34)
	boat.rotation.y = -PI / 2  # bow toward +X, straight at the dock (x -17.25..-14.75)
	boat.driver = player
	Input.action_press("move_forward")
	await wait(240)
	Input.action_release("move_forward")
	boat.driver = null
	check(boat.global_position.x < -17.0, "the dock stops the boat (x=%.2f)" % boat.global_position.x)
	check(absf(boat.global_position.y + 0.3) < 0.01, "and the boat stays at water height")
