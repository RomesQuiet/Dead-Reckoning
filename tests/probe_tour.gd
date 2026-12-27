extends "res://tests/test_base.gd"
## NOT headless: the scenes of the guided tour (docs/tour_*), filmed by Godot's own movie writer, every frame drawn however long it takes.
## Godot --path . --write-movie /abs/x.avi --fixed-fps 30 --script tests/probe_tour.gd -- scene,scene    (scenes: town day talk sneak gun fight sail)
## Prints "SCENE name first last": the frames of the film that are that scene.

const FPS := 30
var gen: Node
var cam: Camera3D


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func secs(t: float) -> void:
	for k in int(t * FPS):
		await process_frame


func _hud(on: bool) -> void:
	(main.get_node("HUD") as CanvasLayer).visible = on


func _ground(p: Vector2) -> Vector3:
	return Vector3(p.x, gen.terrain.terrain.height(p.x, p.y), p.y)


func _mine() -> void:
	(player.get_node("CameraPivot/SpringArm3D/Camera3D") as Camera3D).current = true


func _film(from: Callable, t: float) -> void:
	cam.current = true
	for k in int(t * FPS):
		from.call(k / (t * FPS))
		await process_frame


func run() -> void:
	gen = main.get_node("Generated")
	print("WINDOW ", root.size)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280, 720)
	cam = Camera3D.new()
	cam.far = 8000.0
	cam.fov = 55.0
	main.add_child(cam)
	main.get_node("HUD/CheatConsole").run("time 9.5; weather clear")
	root.get_node("World").cheated = false
	player.health.maximum = 3000
	player.health.current = 3000
	if not "talk" in OS.get_cmdline_user_args()[0]:
		root.get_node("Settings").values.ai_quality = "off"
	await secs(9.0)
	for s: String in OS.get_cmdline_user_args()[0].split(","):
		var a := Engine.get_process_frames()
		await call("_" + s)
		print("SCENE %s %d %d" % [s, a, Engine.get_process_frames()])
	print("PROBE done")


func _near(role_not: Array, most := 60.0) -> Array:
	var out: Array = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.is_physics_processing() and n.can_talk() and n.has_model() and not n.role in role_not and not n.pastime.seated and n.global_position.distance_to(player.global_position) < most)
	out.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(player.global_position) < b.global_position.distance_squared_to(player.global_position))
	return out


## no names, bars or words over people's heads: a view of the place itself
func _bare() -> void:
	_hud(false)
	for l: Node in root.find_children("*", "Label3D", true, false):
		(l as VisualInstance3D).layers = 0


var _city := false


func _to_city() -> void:
	if _city or gen.world.islands.size() < 5:
		return
	_city = true
	var t := _big()
	player.visible = false
	player.global_position = _town_middle() + Vector3.UP
	gen.terrain.stand_on(Vector2(t.pos[0], t.pos[1]))
	cam.global_position = _town_middle() + Vector3(0, 60, 60)
	cam.current = true
	print("CITY ", t.name, " ", t.houses)
	await secs(45.0)


func _big() -> Dictionary:
	var big: Dictionary = gen.world.islands[0].towns[0]
	if _city:
		for isl: Dictionary in gen.world.islands:
			for t: Dictionary in isl.towns:
				if int(t.get("houses", 0)) > int(big.get("houses", 0)) and int(t.houses) <= int(OS.get_environment("CITY") if OS.get_environment("CITY") != "" else "400"):
					big = t
	return big


func _town_middle() -> Vector3:
	var t := _big()
	return _ground(Vector2(t.pos[0], t.pos[1]))


func _town() -> void:
	await _to_city()
	player.visible = false
	var m := _town_middle()
	await _film(func(u: float) -> void:
		if Engine.get_process_frames() % 15 == 0:
			_bare()
		var a := lerpf(0.4, 1.7, smoothstep(0.0, 1.0, u))
		cam.look_at_from_position(m + Vector3(cos(a) * lerpf(95, 34, u), lerpf(48, 17, u), sin(a) * lerpf(95, 34, u)), m + Vector3.UP * 2.0), 10.0)


## along a street at the height of a head
func _street() -> void:
	await _to_city()
	player.visible = false
	var m := _town_middle()
	var best: Array = []
	for p: Dictionary in gen.world.props:
		if p.type == "path" and p.has("from"):
			var f := Vector2(p.from[0], p.from[1])
			var t := Vector2(p.to[0], p.to[1])
			if f.distance_to(Vector2(m.x, m.z)) < 120.0 and (best.is_empty() or f.distance_to(t) > best[0].distance_to(best[1])):
				best = [f, t]
	var a: Vector2 = best[0]
	var b: Vector2 = best[1]
	if a.distance_to(Vector2(m.x, m.z)) < b.distance_to(Vector2(m.x, m.z)):  # towards the square
		a = best[1]
		b = best[0]
	b = a + (b - a).limit_length(26.0)
	player.global_position = _ground(a) + Vector3.UP
	await secs(6.0)
	await _film(func(u: float) -> void:
		if Engine.get_process_frames() % 15 == 0:
			_bare()
		var at := _ground(a.lerp(b, u * 0.75))
		var to := _ground(a.lerp(b, u * 0.75) + (b - a).normalized() * 12.0)
		cam.look_at_from_position(at + Vector3.UP * 2.3, to + Vector3.UP * 2.2), 9.0)


func _day() -> void:
	await _to_city()
	player.visible = false
	var m := _town_middle()
	var world: Node = root.get_node("World")
	var from: float = floorf(world.clock.minutes / 1440.0) * 1440.0 + 5.2 * 60.0 + 1440.0
	cam.fov = 60.0
	await _film(func(u: float) -> void:
		if Engine.get_process_frames() % 15 == 0:
			_bare()
		world.clock.minutes = from + u * 18.6 * 60.0
		cam.look_at_from_position(m + Vector3(-60, 30, 46), m + Vector3(6, 4, -6)), 10.0)
	world.clock.minutes = from + 1440.0 + 4.8 * 60.0
	cam.fov = 55.0
	await secs(1.0)


func _type(box: Node, text: String) -> void:
	box._type()
	for k in text.length():
		box._text_box.text = text.left(k + 1)
		if k % 2:
			await process_frame
	await secs(0.35)
	await box.say(text)


func _talk() -> void:
	_mine()
	_hud(true)
	var llm: Node = root.get_node("Llm")
	llm.start()
	while llm.status == "starting":
		await process_frame
	print("AI ", llm.status, " ", llm.tier)
	var n: Node3D = null
	for o: Node3D in _near(["soldier", "trader", "mentor"], 90.0):
		if not o.has_meta("on_ship"):
			n = o
			break
	n.traits.kindness = 1.0
	n.traits.sociability = 1.0
	n.pastime.stop(n)
	n.velocity = Vector3.ZERO
	n.set_physics_process(false)
	n.memory.remember("complimented", "player", 8.0)
	player.global_position = n.global_position - n.global_basis.z * 1.9 + n.global_basis.x * 0.5 + Vector3.UP * 0.1
	player.look_toward(n.global_position)
	await secs(1.0)
	var box: Node = get_first_node_in_group("dialogue_box")
	var mid: Vector3 = (n.global_position + player.global_position) * 0.5 + Vector3.UP * 1.05
	var out: Vector3 = (n.global_position - player.global_position).normalized()
	cam.fov = 46.0
	cam.look_at_from_position(mid + out.cross(Vector3.UP) * 3.9 - out * 2.8 + Vector3.UP * 0.3, mid)
	get_first_node_in_group("hud").frame.visible = false
	cam.current = true
	box.open(n)
	while box._reading:
		await process_frame
	print("ROLL talk %d" % Engine.get_process_frames())
	await secs(0.8)
	for line: String in ["Hello! I just came off the boat. What do you do all day?", "I used to be a baker, before the sea.", "Is there anybody I should be afraid of here?"]:
		await _type(box, line)
		print("SAID ", n._bubble.text)
		await secs(2.6)
	await _type(box, "Would you show me the way to the dock?")
	print("SAID ", n._bubble.text)
	await secs(1.6)
	n.set_physics_process(true)
	if box.is_open():
		box.close()
	get_first_node_in_group("hud").frame.visible = true
	_mine()
	for k in int(9.0 * FPS):
		var to: Vector3 = n.global_position - player.global_position
		player._yaw = lerp_angle(player._yaw, atan2(-to.x, -to.z), 0.08)
		player._apply_camera_rotation()
		if to.length() > 3.2:
			Input.action_press("move_forward", 0.8)
		else:
			Input.action_release("move_forward")
		await process_frame
	Input.action_release("move_forward")
	llm.stop()


func _sneak() -> void:
	_mine()
	_hud(true)
	var hay: Array = get_nodes_in_group("hideout")
	hay.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(_town_middle()) < b.global_position.distance_to(_town_middle()))
	var h: Node3D = hay[0]
	var out: Vector3 = (_town_middle() - h.global_position)
	out.y = 0.0
	out = out.normalized()
	var side := out.cross(Vector3.UP)
	player.global_position = _ground(Vector2(h.global_position.x, h.global_position.z) - Vector2(out.x, out.z) * 8.0) + Vector3.UP * 0.2
	player.look_toward(h.global_position)
	player._pitch = -0.22
	var n: Node3D = _near(["trader", "mentor"], 200.0)[0]
	n.pastime.stop(n)
	n.global_position = _ground(Vector2(h.global_position.x, h.global_position.z) + Vector2(out.x, out.z) * 9.0 + Vector2(side.x, side.z) * 1.5) + Vector3.UP * 0.2
	n._home = n.global_position
	n.rotation.y = atan2(-out.x, -out.z)
	n.set_physics_process(false)
	await secs(1.0)
	print("ROLL sneak %d" % Engine.get_process_frames())
	Input.action_press("crouch")
	await secs(0.1)
	Input.action_release("crouch")
	Input.action_press("move_forward")
	for k in 90:
		if player.global_position.distance_to(h.global_position) < 2.0:
			break
		await process_frame
	Input.action_release("move_forward")
	await secs(0.4)
	player.stealth.tricks.go_in(h)
	await secs(0.8)
	n.set_physics_process(true)
	n.action = "idle"
	await process_frame
	player.stealth.tricks._throw = 0.0
	player.stealth.tricks.whistle()
	print("WHISTLE ", n.has_meta("search"), " ", n.action, " ", n.global_position.distance_to(h.global_position))
	for k in int(11.0 * FPS):
		if n.global_position.distance_to(h.global_position) < 2.3:
			break
		await process_frame
	await secs(0.5)
	player.stealth.takedown()
	await secs(1.6)
	player.stealth.tricks.come_out()
	await secs(1.0)
	player.stealth.crouched = false


func _foe(ahead: float, right := 0.0) -> Node3D:
	var b: Node3D = gen.get_node("StartBrute")
	var fwd := -Basis(Vector3.UP, player._yaw).z
	var at := player.global_position + fwd * ahead + Basis(Vector3.UP, player._yaw).x * right
	b.visible = true
	b.ensure_model()
	b.global_position = _ground(Vector2(at.x, at.z)) + Vector3.UP * 0.1
	b._home = b.global_position
	b.set_physics_process(true)
	return b


func _open_ground() -> void:
	var m := _town_middle()
	var best := m
	for k in 24:
		var p := Vector2(m.x, m.z) + Vector2.from_angle(TAU * k / 24.0) * 78.0
		if gen.terrain.terrain.height(p.x, p.y) > 1.5 and not player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(_ground(p) + Vector3.UP * 20, _ground(p) + Vector3.UP * 0.4, 1)):
			best = _ground(p)
			break
	player.global_position = best + Vector3.UP * 0.3
	player.look_toward(m)
	player._pitch = -0.10
	player._apply_camera_rotation()


func _gun() -> void:
	_mine()
	_hud(true)
	_open_ground()
	player.bag = {"musket": 1, "pistol": 1, "blunderbuss": 1, "sabre": 1, "shot": 20}
	player.select_weapon("musket")
	var b := _foe(20.0)
	b.set_physics_process(false)
	b.rotation.y = player._yaw
	await secs(1.2)
	print("ROLL gun %d" % Engine.get_process_frames())
	Input.action_press("aim")
	for k in int(2.6 * FPS):
		var l: Array = player.gunplay.line()
		var to: Vector3 = (b.global_position + Vector3.UP * 1.62 - l[0]).normalized()
		player._pitch += (asin(to.y) - asin(l[1].y)) * 0.12
		player._yaw += wrapf(atan2(-to.x, -to.z) - atan2(-l[1].x, -l[1].z), -PI, PI) * 0.12
		player._apply_camera_rotation()
		await process_frame
	b.set_physics_process(true)
	player.gunplay.shoot()
	await secs(1.8)
	Input.action_release("aim")
	await secs(1.0)


func _fight() -> void:
	_hud(true)
	_mine()
	_open_ground()
	player.bag = {"sabre": 1}
	player.select_weapon("sabre")
	var b := _foe(5.0)
	if b.knocked_out or b.dead:
		b.dead = false
		b._get_up(b.global_position)
	b.weapon = "broadsword+fine"
	b.power = 60.0
	b.health.maximum = 900
	b.health.current = 900
	b._stats.role = "captain"
	b.hunts = true
	b.set_meta("refused", Time.get_ticks_msec() + 600000)
	player.health.maximum = 3000
	player.health.current = 3000
	await secs(1.0)
	b._fighter().pick()
	b.fighter.moves = ["whirl", "lunge", "quake"]
	b.fighter.move_wait = 1.0
	print("ROLL fight %d %s" % [Engine.get_process_frames(), b.fighter.style])
	player.lock = b
	_hud(false)
	cam.fov = 40.0
	cam.current = true
	var mid := player.global_position
	var ang: float = player._yaw + 1.1
	for k in int(13.0 * FPS):
		var d := b.global_position.distance_to(player.global_position)
		var want := (player.global_position + b.global_position) * 0.5 + Vector3.UP * 0.95
		mid = want if k == 0 else mid.lerp(want, 0.1)
		ang += 0.0035
		var w := clampf(d, 2.0, 6.0) * 0.75 + 3.6
		cam.look_at_from_position(mid + Vector3(sin(ang) * w, 0.7, cos(ang) * w), mid)
		if player.lock == null:
			player.lock = b
		var red: bool = b._windup_left > 0.0 and b._attack_kind in ["whirl", "quake", "heavy", "lunge", "shove", "knockdown"]
		for a: String in ["attack", "block", "dodge", "move_back", "move_forward", "move_left"]:
			Input.action_release(a)
		if red and b._windup_left < 0.35:
			Input.action_press("move_back")
			Input.action_press("dodge")
		elif red:
			Input.action_press("move_back")
		elif b._windup_left > 0.0 and b._windup_left < 0.16:
			Input.action_press("block")
		elif d > 2.4:
			Input.action_press("move_forward")
		elif k % 16 == 0:
			Input.action_press("attack")
		await process_frame
	for a: String in ["attack", "block", "dodge", "move_back", "move_forward"]:
		Input.action_release(a)
	player.lock = null
	b.global_position = Vector3(0, -50, 0)


func _sail() -> void:
	_mine()
	_hud(true)
	var dock: Node3D = get_nodes_in_group("dock")[0]
	var a: Vector3 = dock.get_meta("from")
	var b: Vector3 = dock.get_meta("to")
	player.guide.sails = true
	player.global_position = boat.global_position + Vector3.UP
	player._toggle_boat(boat)
	boat.moored = false
	boat.global_position += (b - a).normalized() * 260.0
	await secs(2.0)
	Input.action_press("move_forward")
	await secs(3.0)
	print("ROLL sail %d" % Engine.get_process_frames())
	_hud(false)
	await _film(func(u: float) -> void:
		var side: Vector3 = boat.global_basis.x
		var f: Vector3 = -boat.global_basis.z
		var e := smoothstep(0.0, 1.0, u)
		cam.look_at_from_position(boat.global_position + side * lerpf(13.0, -9.0, e) + f * lerpf(9.0, -13.0, e) + Vector3.UP * lerpf(2.6, 6.0, e), boat.global_position + Vector3.UP * 2.6), 10.0)
	Input.action_release("move_forward")
	_mine()


## a Marine ship and a pirate, at each other with their guns, far from any land
func _battle() -> void:
	_hud(false)
	player.visible = false
	var pirate: Dictionary = {}
	var marine: Dictionary = {}
	for e: Dictionary in gen.order.Nearby(0.0, 0.0, 400000.0, root.get_node("World").clock.minutes):
		if e.kind == "pirate" and pirate.is_empty() and e.ship in ["brig", "frigate", "galleon"]:
			pirate = e
		elif e.kind == "marine" and marine.is_empty() and not e.corrupt and e.ship in ["frigate", "warship", "brig"]:
			marine = e
	print("BATTLE ", marine.get("ship"), " ", pirate.get("ship"))
	marine.mode = "patrol"
	var fleet: Node = gen.get_node("OrderShips")
	fleet.set_physics_process(false)
	for n: Node in get_nodes_in_group("order_ship"):
		n.queue_free()
	await secs(0.1)
	var far := Vector2(9000.0, 9000.0)
	player.global_position = Vector3(far.x + 60.0, 1.0, far.y + 40.0)
	player.set_physics_process(false)
	var ships := []
	for e: Dictionary in [marine, pirate]:
		var s: Node3D = load("res://src/view/order_ship.gd").new()
		s.key = ("m" if e.kind == "marine" else "p") + str(e.id)
		s.entry = e
		s.plan = {"kind": "moor", "pos": far + Vector2(ships.size() * 115.0, 0.0), "dir": Vector2.UP}
		fleet.add_child(s)
		ships.append(s)
	cam.fov = 50.0
	cam.current = true
	cam.look_at_from_position(Vector3(far.x, 12, far.y + 90), Vector3(far.x + 60, 8, far.y))
	await secs(9.0)
	var fights := 0
	var ang := 0.7
	for k in int(15.0 * FPS):
		if not is_instance_valid(ships[0]) or not is_instance_valid(ships[1]):
			break
		if Engine.get_process_frames() % 15 == 0:
			_bare()
		if k % 75 == 20:
			fights += 1
			var i := (k / 75) % 2
			root.get_node("Naval").fire(ships[i], ships[1 - i], 4, false, 5)
		var a: Vector3 = ships[0].global_position
		var b: Vector3 = ships[1].global_position
		ang += 0.0022
		var mid := (a + b) * 0.5
		var w := a.distance_to(b) * 0.55 + 34.0
		player.global_position = mid + Vector3(0, 1, 0)
		cam.look_at_from_position(mid + Vector3(sin(ang) * w, 7.0, cos(ang) * w), mid + Vector3.UP * 9.0)
		await process_frame


## your boat in a gale
func _storm() -> void:
	player.guide.sails = true
	player.global_position = boat.global_position + Vector3.UP
	player._toggle_boat(boat)
	boat.moored = false
	boat.global_position = Vector3(9000, boat.global_position.y, 9000)
	main.get_node("HUD/CheatConsole").run("weather storm")
	var Waves := load("res://src/sim/waves.gd")
	Waves.locked_state = 3.2
	_hud(false)
	cam.current = true
	Input.action_press("move_forward")
	await _film(func(_u: float) -> void:
		cam.look_at_from_position(boat.global_position + Vector3(15, 5, 12), boat.global_position + Vector3.UP * 3.0), 6.0)
	print("ROLL storm %d" % Engine.get_process_frames())
	await _film(func(u: float) -> void:
		if Engine.get_process_frames() % 15 == 0:
			_bare()
		cam.look_at_from_position(boat.global_position + boat.global_basis * Vector3(lerpf(14.0, 8.0, u), 4.2, lerpf(-14.0, 6.0, u)), boat.global_position + Vector3.UP * 3.0), 10.0)
	Input.action_release("move_forward")


## the square of a city at the height of a head, with its people
func _people() -> void:
	root.get_node("Settings").values.crowds = "many"
	await _to_city()
	player.visible = false
	var m := _town_middle()
	player.global_position = m + Vector3.UP
	cam.global_position = m + Vector3(0, 2.2, 14)
	await secs(25.0)
	cam.fov = 48.0
	await _film(func(u: float) -> void:
		if Engine.get_process_frames() % 15 == 0:
			_bare()
		var a := 0.6 + u * 0.9
		cam.look_at_from_position(m + Vector3(sin(a) * 9.0, 2.0, cos(a) * 9.0), m + Vector3.UP * 1.3), 10.0)


## the chart of the whole world
func _map() -> void:
	main.get_node("HUD/CheatConsole").run("reveal")
	root.get_node("World").cheated = false
	_mine()
	_hud(true)
	var map: Node = get_first_node_in_group("map_screen")
	map.open()
	map.show_zoom(300.0)
	await secs(4.0)


func _who() -> void:
	await _to_city()
	player.visible = false
	var m := _town_middle()
	player.global_position = m + Vector3.UP
	cam.global_position = m + Vector3(0, 2.2, 14)
	await secs(25.0)
	cam.fov = 48.0
	cam.current = true
	var a := 1.299
	cam.look_at_from_position(m + Vector3(sin(a) * 9.0, 2.0, cos(a) * 9.0), m + Vector3.UP * 1.3)
	await secs(0.5)
	for v: Node in main.find_children("*", "VisualInstance3D", true, false):
		if not v.is_visible_in_tree() or v is Light3D:
			continue
		var c: Vector3 = v.global_transform * v.get_aabb().get_center()
		if cam.is_position_behind(c) or c.distance_to(cam.global_position) > 160.0:
			continue
		var p := cam.unproject_position(c) * (1280.0 / root.get_visible_rect().size.x)
		if Rect2(320, 60, 140, 95).has_point(p):
			print("WHO %s %s at %s dist %.0f above square %.1f size %s" % [v.get_path(), v.get_class(), p.round(), c.distance_to(cam.global_position), c.y - m.y, v.get_aabb().size * v.global_basis.get_scale()])
	RenderingServer.force_draw()


## the start town's square on its feast day, and who lives there
func _feast() -> void:
	_hud(false)
	player.visible = false
	var world: Node = root.get_node("World")
	var Customs := load("res://src/sim/customs.gd")
	var w: Dictionary = gen.ways_of(str(gen.world.islands[0].name))
	var today := int(world.clock.minutes / 1440.0)
	world.clock.minutes = (today + Customs.days_to(w, today)) * 1440.0 + 16.5 * 60.0
	print("WAYS ", w.feast.name, " ", w.token.say, " ", w.dyes)
	var m := _town_middle()
	player.global_position = m + Vector3(0, 1, 4)
	await secs(14.0)
	await _film(func(u: float) -> void:
		if Engine.get_process_frames() % 15 == 0:
			_bare()
		var a := 0.3 + u * 0.8
		cam.look_at_from_position(m + Vector3(sin(a) * 15.0, 3.2, cos(a) * 15.0), m + Vector3.UP * 1.9), 4.0)


## seven people each of three islands, in rows
func _folk() -> void:
	_hud(false)
	player.visible = false
	var Customs := load("res://src/sim/customs.gd")
	var Looks := load("res://src/view/people/looks.gd")
	var Rig := load("res://src/view/rig.gd")
	var m := _town_middle() + Vector3(0, 0, 60)
	m.y = 60.0
	var sets := [{"name": "Snow Test", "seed": 3, "culture": "northern", "biome": "snowy"}, {"name": "Dust Test", "seed": 5, "culture": "adobe", "biome": "desert"}, {"name": "Leaf Test", "seed": 9, "culture": "thatch", "biome": "jungle"}]
	for r in 3:
		var w: Dictionary = Customs.of(7, sets[r])
		print("FOLK ", sets[r].culture, " ", w.token.say, " ", w.dyes)
		for k in 7:
			var n := Node3D.new()
			main.add_child(n)
			n.global_position = m + Vector3(k * 1.05 - 3.2, r * 2.35, 0)
			n.rotation.y = PI
			Rig.attach(n, Looks.person("%s %d" % [sets[r].name, k], {"role": ["fisher", "farmer", "weaver", "trader", "miner", "villager", "woodcutter"][k], "female": k % 2 == 1, "culture": w.culture, "ways": w}))
	cam.fov = 40.0
	cam.current = true
	cam.look_at_from_position(m + Vector3(0, 3.4, 10.5), m + Vector3(0, 3.3, 0))
	await secs(7.0)
