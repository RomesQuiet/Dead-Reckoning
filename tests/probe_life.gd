extends "res://tests/test_base.gd"
## What do people do all day? Lets the real start town run and writes down, every second, what everybody near you is at;
## with a window it also takes pictures. WHERE=city: on the square of the biggest town. Godot [--headless] --path . --script tests/probe_life.gd -- <hour> [seconds] [/abs/prefix] [shots]
## Prints: how often each thing was seen, how many walked / stood / talked, and anything odd (people inside each other, sunk or floating).


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	var a := OS.get_cmdline_user_args()
	var hour := a[0] if a.size() > 0 else "10"
	var seconds := int(a[1]) if a.size() > 1 else 40
	var prefix := a[2] if a.size() > 2 else ""
	var shots := int(a[3]) if a.size() > 3 else 4
	var gen: Node = main.get_node("Generated")
	main.get_node("HUD/CheatConsole").run("time " + hour + "; weather clear")
	var isl: Dictionary = gen.world.islands[0]
	var town: Dictionary = isl.towns[0]
	if OS.get_environment("WHERE") == "city":
		for i: Dictionary in gen.world.islands:
			for t: Dictionary in i.towns:
				if int(t.get("houses", 0)) > int(town.get("houses", 0)):
					town = t
	var y: float = gen.terrain.terrain.height(town.pos[0], town.pos[1])
	player.global_position = Vector3(town.pos[0], y + 0.5, town.pos[1])
	gen.terrain.stand_on(Vector2(town.pos[0], town.pos[1]))
	await wait(240)
	var tally := {}
	var odd := {}
	var held_up := {}  # name -> seconds on their way and not moving
	var walked := 0
	var stood := 0
	var spoke := 0
	var seen := 0
	var square := 0
	for s in seconds:
		await wait(60)
		var near: Array = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.is_physics_processing() and n.global_position.distance_to(player.global_position) < 45.0)
		for n: Node3D in near:
			seen += 1
			square += int(Vector2(n.global_position.x - town.pos[0], n.global_position.z - town.pos[1]).length() < 17.0)
			var what: String = n.action if n.action != "idle" else (("%s:%s" % [n.pastime.kind, n.pastime.clip]) if n.pastime.kind != "" and n.pastime.there(n) else ("-> " + n.pastime.kind if n.pastime.kind != "" else n.doing + " (about)"))
			if n._abed:
				what += " in bed"
			tally[what] = tally.get(what, 0) + 1
			if Vector2(n.velocity.x, n.velocity.z).length() > 0.3:
				walked += 1
			else:
				stood += 1
			spoke += 1 if n._bubble_left > 0.0 else 0
			var going: bool = n.action == "idle" and (what.begins_with("->") or Vector2(n._home.x - n.global_position.x, n._home.z - n.global_position.z).length() > 14.0) and n.doing != "" and not n.pastime.seated and not n._abed and not (n.pastime.kind != "" and n.pastime.there(n))
			held_up[n.name] = int(held_up.get(n.name, 0)) + 1 if going and Vector2(n.velocity.x, n.velocity.z).length() < 0.1 else 0
			if held_up[n.name] >= 5:  # five seconds on the way to something and not moving
				var g: Vector3 = n._home if n.pastime.kind == "" else (n.pastime._gate if n.pastime._gate.is_finite() else n.pastime.spot)
				odd["stuck: " + n.name] = "%d s, %s %s, %.1f m to go (blocked there %s), home %.1f m, place %s, given up %s, at %s" % [held_up[n.name], n.role, what, Vector2(g.x - n.global_position.x, g.z - n.global_position.z).length(),
					n._is_blocked_shared(Vector2(g.x, g.z)), Vector2(n._home.x - n.global_position.x, n._home.z - n.global_position.z).length(), n.pastime.place.get_meta("use") if is_instance_valid(n.pastime.place) else "none", n._give_up_until > n.memory_clock(), n.global_position]
			var ground: float = gen.terrain.terrain.height(n.global_position.x, n.global_position.z)
			if n.global_position.y < ground - 0.4:
				odd["sunk: %s" % n.name] = odd.get("sunk: %s" % n.name, 0) + 1
			for o: Node3D in near:
				if o.get_index() > n.get_index() and o.global_position.distance_to(n.global_position) < 0.35:
					odd["inside each other: %s %s" % [n.name, o.name]] = 1
		if prefix != "" and s % maxi(seconds / shots, 1) == maxi(seconds / shots, 1) - 1:
			var best: Node3D = null  # look at whoever has company, near you
			for n: Node3D in near:
				if n.pastime.there(n) and (best == null or (n.pastime.circle.size() * 10 - n.global_position.distance_to(player.global_position)) > (best.pastime.circle.size() * 10 - best.global_position.distance_to(player.global_position))):
					best = n
			var k := s / maxi(seconds / shots, 1)
			var cam := Camera3D.new()
			main.add_child(cam)
			cam.fov = 60.0
			var at: Vector3 = (near[(k * 7) % near.size()] if k % 2 == 1 and not near.is_empty() else (best if best else player)).global_position
			var side := Vector3(cos(k * 1.9), 0, sin(k * 1.9))
			cam.global_position = at + side * 4.6 + Vector3.UP * 1.75
			cam.look_at(at + Vector3.UP * 1.0)
			cam.current = true
			(main.get_node("HUD") as CanvasLayer).visible = false
			await wait(30)
			RenderingServer.force_draw()
			root.get_texture().get_image().save_png("%s_%s_%d.png" % [prefix, hour, k])
			cam.queue_free()
			(main.get_node("HUD") as CanvasLayer).visible = true
	print("LIFE at %s h: %d looks at people, %.1f near you at a time, %.1f on the square, %d%% walking, %d%% speaking" % [hour, seen, float(seen) / seconds, float(square) / seconds, 100 * walked / maxi(seen, 1), 100 * spoke / maxi(seen, 1)])
	var keys := tally.keys()
	keys.sort_custom(func(x: String, z: String) -> bool: return tally[x] > tally[z])
	for k: String in keys.slice(0, 40):
		print("  %4d  %s" % [tally[k], k])
	for k: String in odd:
		print("  ODD ", k, " ", odd[k])
	if ClassDB.class_exists("Node"):
		print("  people step: ", load("res://src/bridge/PersonBridge.cs") != null)
	check(true, "probe done")
