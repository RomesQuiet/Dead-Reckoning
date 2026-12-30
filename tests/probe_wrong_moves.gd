extends "res://tests/test_base.gd"
## Headless: watches everybody near you and writes down movement that can't be right (2026-12-30): SLIDE = the body goes one way or
## speed and the legs another, JUMP = a metre and more in one step, SPIN = more than 60 degrees in one step, TREAD = legs walk, body
## stands, FLOAT = off the ground without a leap. WHERE=town | deck | sea, SECONDS=40.

var last := {}
var found := {}
var example := {}
var seen := 0


func _init() -> void:
	scene_path = "res://src/view/main.tscn"
	OS.set_environment("SMALL_WORLD", "7")


func note(kind: String, n: Node3D, more: String) -> void:
	var how := "deck" if n.has_meta("on_deck") else "ship" if n.has_meta("on_ship") else "squad" if n.has_meta("marching") else str(n.get("action"))
	if how == "idle" and n.pastime.kind != "":
		how = "pastime " + str(n.pastime.kind)
	var key := "%s %s" % [kind, how]
	found[key] = int(found.get(key, 0)) + 1
	if not example.has(key):
		example[key] = "%s %s" % [n.name, more]


func watch(delta: float) -> void:
	for n: Node3D in get_nodes_in_group("npc"):
		if n.global_position.distance_to(player.global_position) > 40.0 or not n.has_model() or n.knocked_out or n.get("aboard") and not n.has_meta("on_deck"):
			last.erase(n)
			continue
		var on: Node3D = null
		if n.has_meta("on_deck"):
			on = boat.deck
		elif n.has_meta("on_ship"):
			for s: Node3D in get_nodes_in_group("hull"):
				if on == null or s.global_position.distance_squared_to(n.global_position) < on.global_position.distance_squared_to(n.global_position):
					on = s
		var at: Vector3 = n.global_position if on == null else on.global_transform.affine_inverse() * n.global_position
		var yaw: float = n.global_rotation.y - (on.global_rotation.y if on else 0.0)
		var legs: Vector3 = n._rig.told
		if last.has(n) and last[n][3] == on:
			seen += 1
			var step: Vector3 = at - last[n][0]
			var way := Vector2(step.x, step.z)
			var real := way.length() / delta
			var turned := absf(wrapf(yaw - last[n][1], -PI, PI))
			if way.length() > 1.0:
				note("JUMP", n, "%.1f m" % way.length())
			elif turned > 1.05:
				note("SPIN", n, "%d deg" % int(rad_to_deg(turned)))
			else:
				last[n][2] = lerpf(last[n][2], real, 0.2)
				last[n][4] = lerpf(last[n][4], Vector2(legs.x, legs.z).length(), 0.2)
				if absf(last[n][2] - last[n][4]) > 0.7:
					note("SLIDE" if last[n][2] > last[n][4] else "TREAD", n, "body %.1f legs %.1f m/s" % [last[n][2], last[n][4]])
			if on == null and n.is_physics_processing() and not n.is_on_floor() and not n.swimming and absf(step.y) < 0.002 and n.get("fetching") == null:
				note("FLOAT", n, "")
			last[n][0] = at
			last[n][1] = yaw
		else:
			last[n] = [at, yaw, 0.0, 0.0, 0.0]
			last[n][3] = on


func run() -> void:
	await wait(60)
	var gen: Node = main.get_node("Generated")
	player.god = true
	player.guide.over = true
	var where := OS.get_environment("WHERE")
	var big: Dictionary = gen.world.islands[0]
	for i: Dictionary in gen.world.islands:
		if i.towns[0].houses > big.towns[0].houses:
			big = i
	root.get_node("World").clock.minutes = 1440.0 + 13.0 * 60.0
	var errands: Node = root.get_node("Errands")
	if where in ["deck", "sea"]:
		player.ship_class = "brig"
		boat.apply_class("brig", {})
		for n: Node in get_nodes_in_group("npc").filter(func(o: Node) -> bool: return o.island == "" or o.island == gen.world.islands[0].name and not o.role in ["mentor", "brute", "trader"]).slice(0, 7):
			errands.sign_on(n)
			n.global_position = boat.global_position + Vector3(2, 1, 0)
		player.global_position = boat.global_position + Vector3(0, 1, 0)
		player._toggle_boat(boat)
		if where == "deck":
			Input.action_press("move_forward")
		await wait(60)
	else:
		var t: Dictionary = big.towns[0]
		gen.terrain.stream_around(Vector2(t.pos[0], t.pos[1]), 60)
		gen.stream_props(Vector2(t.pos[0], t.pos[1]), 100000)
		player.global_position = Vector3(t.spots[0][0], float(t.height) + 1.0, t.spots[0][1])
		await wait(240)
	var seconds := float(OS.get_environment("SECONDS")) if OS.has_environment("SECONDS") else 40.0
	var posts := ["guns", "sails", "lookout", "repairs"]
	for i in int(seconds * 60.0):
		await physics_frame
		watch(1.0 / 60.0)
		if where == "deck" and i % 400 == 200:  # (they change posts)
			for id: String in player.crew_book:
				player.crew_book[id].post = posts[(i / 400 + hash(id)) % 4]
		if where == "town" and i % 30 == 0:
			player.global_position.x += 0.5
	print("watched %d person-steps %s" % [seen, where])
	var keys := found.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return found[a] > found[b])
	for k: String in keys.slice(0, 16):
		print("WRONG %-28s %5d steps (%.2f%%)  e.g. %s" % [k, found[k], 100.0 * found[k] / maxf(seen, 1.0), example[k]])
