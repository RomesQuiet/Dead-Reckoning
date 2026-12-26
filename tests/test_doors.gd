extends "res://tests/test_base.gd"
## Doors (2026-12-26): they open away from whoever comes, in time for a runner, stay open while somebody stands there,
## shut after them; nothing crosses a doorway; the leap's legs do what legs can.

const Swing := preload("res://src/view/door_swing.gd")
const Facade := preload("res://src/view/facade.gd")


func run() -> void:
	var door := Node3D.new()
	door.add_to_group("door_hinge")
	door.set_meta("width", 1.6)
	main.add_child(door)
	door.global_position = player.global_position + Vector3(-0.8, 0.0, -20.0)
	var swing := Swing.new()
	main.add_child(swing)
	var who: CharacterBody3D = null
	var mid := door.global_position + Vector3(0.8, 0.0, 0.0)
	await remove_npcs([])
	who = CharacterBody3D.new()
	who.set_script(null)
	who.add_to_group("player")
	main.add_child(who)
	who.global_position = mid + Vector3(0, 0, 9.0)
	swing._refresh = 0.0
	await wait(20)
	check(door.rotation.y == 0.0, "nobody near: shut")
	who.velocity = Vector3(0, 0, -9.0)
	var opened := -1
	var narrow := INF
	for k in 90:
		who.global_position += who.velocity / 60.0
		await wait(1)
		if absf(who.global_position.z - mid.z) < 0.25:
			narrow = minf(narrow, absf(door.rotation.y))
			opened = k
	check(opened > 0 and narrow > 1.2, "a runner finds it open (%.2f rad as they pass)" % narrow)
	who.velocity = Vector3.ZERO
	who.global_position = mid + Vector3(0, 0, 1.4)
	await wait(60)
	var least := INF
	for k in 150:
		await wait(1)
		least = minf(least, absf(door.rotation.y))
	check(least > 1.7, "it stays open while somebody stands there (never under %.2f)" % least)
	var from_front := signf(door.rotation.y)
	who.global_position = mid + Vector3(0, 0, 30.0)
	await wait(200)
	check(door.rotation.y == 0.0, "and shuts after them")
	who.global_position = mid + Vector3(0, 0, -1.4)
	await wait(60)
	check(signf(door.rotation.y) == -from_front and absf(door.rotation.y) > 1.7, "from the other side it goes the other way: never into whoever opens it")

	# nothing of the wall's dress lies across a doorway
	var crossing := 0
	for i in 60:
		var arr: Dictionary = Facade.arrays({"name": "TestHouse%d" % i, "size": [7.0, 4.0 if i % 2 else 7.2, 6.0], "floors": 1 + (i + 1) % 2, "roof_style": ["pitched", "flat"][i % 3 / 2], "kind": ["house", "townhouse"][i % 2]}, 0.3, 3.4, Vector2(1.6, 2.4), 0)
		for s: String in ["stone", "wall", "wood", "paint", "iron"]:
			var v: PackedVector3Array = arr[s][Mesh.ARRAY_VERTEX] if not (arr[s] as Array).is_empty() else PackedVector3Array()
			for k in range(0, v.size() - 2, 3):
				var a := v[k].min(v[k + 1]).min(v[k + 2])
				var b := v[k].max(v[k + 1]).max(v[k + 2])
				if b.z > 2.95 and a.x < 0.5 and b.x > -0.5 and a.y < 2.2 and b.y > 0.15:
					crossing += 1
	check(crossing == 0, "no band, stone or beam crosses a doorway (%d in 60 houses)" % crossing)

	# a leap: joints stay within what a leg can do, and in the air you keep your way
	await wait(5)
	player.global_position = Vector3(0, 0.1, 0)
	player.velocity = Vector3.ZERO
	await wait(20)
	Input.action_press("move_forward")
	await wait(30)
	Input.action_press("jump")
	await wait(4)
	Input.action_release("move_forward")
	Input.action_press("move_back")
	var going: Vector3 = player.velocity
	await wait(14)
	check(Vector2(player.velocity.x, player.velocity.z).dot(Vector2(going.x, going.z)) > 0.0, "in the air you can't turn on the spot")
	Input.action_release("move_back")
	Input.action_release("jump")
	await wait(50)
	var top := [0.0, 0.0]
	for long: int in [0, 1]:
		var y0: float = player.global_position.y
		Input.action_press("jump")
		await wait(3)
		if long == 0:
			Input.action_release("jump")
		for k in 45:
			await wait(1)
			top[long] = maxf(top[long], player.global_position.y - y0)
		Input.action_release("jump")
		await wait(30)
	check(top[1] > 1.0 and top[0] < top[1] * 0.75, "a tap is a hop (%.2f m), held is a leap (%.2f m)" % [top[0], top[1]])
