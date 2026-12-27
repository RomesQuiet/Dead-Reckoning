extends "res://tests/test_base.gd"
## The weapon hotbar (number keys), blades that hit harder and reach further, pistols: range, walls, ammunition,
## reloading, and what's in your hand surviving a reload.

const Trade := preload("res://src/sim/trade.gd")


func _press(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	player._unhandled_input(e)


func _attack() -> void:
	Input.action_press("attack")
	await wait(2)
	Input.action_release("attack")
	await wait(11)  # (the blow lands a moment after the press)


## Puts the brawler `ahead` metres away on the line of the screen's middle, full health, held still.
func _place(foe: Node3D, ahead: float) -> void:
	var cam := root.get_viewport().get_camera_3d()
	var aim := -cam.global_basis.z
	aim = Vector3(aim.x, 0, aim.z).normalized()
	var side: Vector3 = cam.project_ray_origin(root.get_viewport().get_visible_rect().size / 2.0) - player.global_position
	side -= aim * side.dot(aim)  # (the camera looks over your shoulder with a pistol)
	foe.set_physics_process(false)
	foe.global_position = player.global_position + aim * ahead + Vector3(side.x, 0, side.z)
	foe.look_at(Vector3(player.global_position.x, foe.global_position.y, player.global_position.z))  # (facing you: a back takes more)
	foe.health.heal_full()
	await wait(2)


## The middle of the screen on `high` metres over their feet, and a steady hand.
func _aim_at(foe: Node3D, high: float) -> void:
	for k in 14:
		await wait(1)
		var cam := root.get_viewport().get_camera_3d()
		var to := (foe.global_position + Vector3.UP * high - cam.project_ray_origin(root.get_viewport().get_visible_rect().size / 2.0)).normalized()
		var dir := -cam.global_basis.z
		player._pitch = clampf(player._pitch + (asin(to.y) - asin(dir.y)), -1.2, 1.2)
		player._yaw += wrapf(atan2(-to.x, -to.z) - atan2(-dir.x, -dir.z), -PI, PI)
		player._apply_camera_rotation()
	player.gunplay.steady = 1.0
	player.gunplay.kick = 0.0


func _shoot() -> void:
	player.gunplay.steady = 1.0
	player.gunplay.kick = 0.0
	player._try_shoot(player.held())
	await wait(3)


func run() -> void:
	var errands: Node = root.get_node("Errands")
	await remove_npcs(["Brawler"])
	await wait(30)
	var foe: Node3D = main.find_child("Brawler", true, false)
	foe.power = 1.0  # (everyone has their own strength: these numbers are against an ordinary one)
	# 1. The hotbar
	check(player.hotbar() == [""] and player.held().is_empty(), "empty hands: just your fists")
	player.bag = {"pistol": 1, "cutlass": 1, "knife": 1, "shot": 3}
	check(player.hotbar() == ["", "knife", "cutlass", "pistol"], "what you carry fills the slots in order (%s)" % str(player.hotbar()))
	_press("slot_3")
	await wait(2)
	check(player.weapon == "cutlass" and errands.weapon_bonus() == 12, "3 draws the cutlass (+12)")
	check(player._model.find_child("Held", true, false) != null, "...and it is in your hand")
	_press("slot_6")
	check(player.weapon == "cutlass", "an empty slot changes nothing")
	_press("weapon_next")
	check(player.weapon == "pistol", "the wheel goes to the next one")
	_press("weapon_next")
	await wait(2)
	check(player.weapon == "" and player._model.find_child("Held", true, false) == null, "...and round to bare hands")
	# 2. A blade reaches where a fist can't, and hits harder
	await _place(foe, 2.1)
	await _attack()
	check(foe.health.current == foe.health.maximum, "2.1 m is out of a fist's reach")
	await wait(60)
	player.stamina = player.STAMINA_MAX
	_press("slot_3")
	await _place(foe, 2.1)
	await _attack()
	check(foe.health.maximum - foe.health.current == 15 + 12, "the cutlass reaches it for 27 (%d)" % (foe.health.maximum - foe.health.current))
	# 3. The pistol
	await wait(60)
	_press("slot_4")
	await wait(5)
	var view := root.get_viewport().get_camera_3d()
	var on_screen := view.unproject_position(player.global_position + Vector3.UP * 1.5)
	check(on_screen.x < root.get_viewport().get_visible_rect().size.x / 2.0 - 40.0, "with the pistol out you stand left of the dot, not on it")
	await _place(foe, 12.0)
	await _aim_at(foe, 1.1)
	await _shoot()
	check(foe.health.maximum - foe.health.current == 45 and player.bag.shot == 2, "a shot hits at 12 m for 45 and costs one ball (%d)" % (foe.health.maximum - foe.health.current))
	await _shoot()
	check(foe.health.maximum - foe.health.current == 45 and player.bag.shot == 2, "no second shot while reloading")
	await wait(150)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(5, 5, 5)
	shape.shape = box
	wall.add_child(shape)
	main.add_child(wall)
	await _place(foe, 14.0)
	wall.global_position = player.global_position.lerp(foe.global_position, 0.5) + Vector3.UP
	await _aim_at(foe, 1.1)
	await _shoot()
	check(foe.health.current == foe.health.maximum and player.bag.shot == 1, "a wall stops the ball")
	wall.free()
	await wait(150)
	await _place(foe, 40.0)
	await _aim_at(foe, 1.1)
	await _shoot()
	check(foe.health.current == foe.health.maximum, "40 m is out of range")
	await wait(150)
	await _place(foe, 8.0)
	await _aim_at(foe, 1.1)
	await _shoot()
	check(foe.health.current == foe.health.maximum and not player.bag.has("shot"), "no powder and shot: nothing happens")
	# 3b. The head. Level the camera and put the middle of the screen on their head.
	player._pitch = 0.0
	player._apply_camera_rotation()
	await wait(30)
	for strong: bool in [false, true]:
		foe._get_up(foe.global_position)
		foe.power = 400.0 if strong else 1.0
		player.bag.shot = 2
		await wait(150)
		await _place(foe, 10.0)
		await _aim_at(foe, player.HEAD_HEIGHT)
		await _shoot()
		if strong:
			check(not foe.dead, "the very strong don't die of a head shot (%d of %d health left, down: %s)" % [foe.health.current, foe.health.maximum, foe.knocked_out])
		else:
			check(foe.dead, "a head shot kills an ordinary man")
	# 4. Buying: a pack of six, and what you buy is in your hand
	var items: Dictionary = errands.items
	var bag := {}
	var left := Trade.buy(items, "shot", {}, 1000000, bag)
	check(bag.get("shot") == 6, "powder and shot come six at a time")
	check(Trade.sell_price(items, "shot", {}) * 6 <= (1000000 - left), "...and selling them back singly never makes money")
	# 5. Saved
	player.bag = {"sabre": 1}
	player.select_weapon("sabre")
	var saved: Dictionary = player.save_state()
	player.weapon = ""
	player.load_state(saved)
	check(player.weapon == "sabre", "what's in your hand survives a reload")
	player.bag.erase("sabre")
	check(player.held().is_empty() and player.weapon == "", "sold or taken, it is out of your hand")
