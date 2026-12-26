extends "res://tests/test_base.gd"
## NOT headless: hay and a bell, a porter with a load, pirates round their fire, a marked soldier and the hunt, a leap from above.
## Godot --path . --script tests/probe_doings.gd -- /abs/prefix


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _shot(name: String) -> void:
	paused = false
	RenderingServer.force_draw()
	root.get_texture().get_image().save_jpg("%s_%s.jpg" % [OS.get_cmdline_user_args()[0], name], 0.85)
	print("shot ", name)


func _look(from: Vector3, at: Vector3) -> void:
	var g: RefCounted = main.get_node("Generated").terrain.terrain
	from.y = g.height(from.x, from.z) + 0.2
	player.global_position = from
	player.velocity = Vector3.ZERO
	player._yaw = atan2(-(at.x - from.x), -(at.z - from.z))
	player._pitch = -0.2
	player._model.global_rotation.y = player._yaw


func run() -> void:
	root.get_node("World").clock.minutes = 1440.0 + 10 * 60.0
	await wait(260)
	var gen: Node = main.get_node("Generated")
	var isl: Dictionary = gen.world.islands[0]
	var hay: Array = get_nodes_in_group("hideout")
	if not hay.is_empty():
		_look(hay[0].global_position + Vector3(3.6, 0, 2.2), hay[0].global_position)
		player.stealth.crouched = true
		await wait(30)
		_shot("hay")
		player.stealth.crouched = false
	var bell: Node3D = gen.get_node("Hideouts")._stand("alarm_bell", "x", Vector2(player.global_position.x, player.global_position.z) + Vector2(2.5, -2.5), 0.6, "alarm_bell")
	_look(bell.global_position + Vector3(2.6, 0, 2.4), bell.global_position)
	await wait(12)
	_shot("bell")
	# a porter
	var shore: Node = gen.order_view.shore
	gen.landed = [{"to": isl.get("id", "gen_0"), "good": "cloth", "amount": 20.0, "minutes": root.get_node("World").clock.minutes, "loads": 6, "from_name": "Elsewhere"}]
	shore.hire(player)
	if not shore.hauls.is_empty():
		var n: Node3D = shore.hauls.keys()[0]
		shore.hauls[n].from = n.global_position
		shore.carry()
		for k in 3:
			await wait(26)
			_look(n.global_position - n.global_basis.z * 0.6 + n.global_basis.x * 2.8, n.global_position)
			var h: Dictionary = shore.hauls.get(n, {})
			print("LOAD ", h.get("load"), " ", h.load.global_position - n.global_position if h.get("load") else Vector3.ZERO, " ", h.load.get_aabb() if h.get("load") and h.load is VisualInstance3D else "", " seen ", h.load.is_visible_in_tree() if h.get("load") else "", " act ", n.action, " v ", n.velocity.length(), " range ", h.load.visibility_range_end if h.get("load") and h.load is GeometryInstance3D else "")
		_shot("porter")
		await wait(40)
		_look(n.global_position - n.global_basis.z * 2.4 + n.global_basis.x * 1.6, n.global_position)
		await wait(8)
		_shot("porter2")
		if OS.get_environment("ONLY") != "":
			return
	else:
		print("no porter")
	# a camp
	var crew := {}
	for e: Dictionary in gen.order.Drawable(0.0, 0.0, 400000.0, root.get_node("World").clock.minutes, 200, -1):
		if e.kind == "pirate" and int(e.coins) > 1000:
			crew = e
			break
	if not crew.is_empty():
		crew.island = 0
		var spot: Vector2 = gen.order_view.raids.spot_for(crew, "camp")
		_look(Vector3(spot.x + 7.0, 0, spot.y + 5.0), Vector3(spot.x, 0, spot.y))
		await wait(90)
		gen.order_view.raids.parties["c"] = gen.order_view.raids.spawn("c", crew, "camp", spot)
		gen.order_view.raids._moored_cache = []
		for k in 8:
			await wait(26)
			player.global_position.y = gen.terrain.terrain.height(player.global_position.x, player.global_position.z) + 0.1
			for b: Node3D in gen.order_view.raids.parties.get("c", {"bodies": []}).bodies:
				b.hunts = false
			gen.order_view.raids._busy_ashore(gen.order_view.raids.parties.get("c", {"bodies": []}))
		var b: Node3D = gen.order_view.raids.parties.c.bodies[1] if gen.order_view.raids.parties.has("c") else null
		if b:
			player.stealth.crouched = true
			player.stealth.tricks.marks[b] = {"at": b.global_position, "ms": Time.get_ticks_msec()}
			player.stealth.tricks.hunted = 30.0
			player.stealth.tricks.last_seen = Vector3(spot.x - 4, b.global_position.y, spot.y - 5)
			await wait(16)
		_shot("camp")
