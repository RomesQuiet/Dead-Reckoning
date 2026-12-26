extends "res://tests/test_base.gd"
## 2026-12-26, developer: "there is a bug of the crew, and then another boat is created, when you board it". One ship of
## every kind: her crew is beaten, she becomes a prize, and there is still ONE ship where there was one.


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _hulls(at: Vector3) -> Array:
	return get_nodes_in_group("hull").filter(func(h: Node3D) -> bool: return is_instance_valid(h) and not h.is_queued_for_deletion() and h != main.get_node("Boat") and h.global_position.distance_to(at) < 70.0)


func run() -> void:
	var gen: Node = main.get_node("Generated")
	var naval: Node = root.get_node("Naval")
	var boat: Node3D = main.get_node("Boat")
	await wait(200)
	var done := {}
	for round_ in 14:
		var ships: Array = get_nodes_in_group("boardable").filter(func(s: Node3D) -> bool: return is_instance_valid(s) and not s.is_queued_for_deletion())
		var s: Node3D = null
		var kind := ""
		for c: Node3D in ships:
			var k: String = c.get_script().resource_path.get_file().get_basename() + ("_" + String(c.entry.kind) + "_" + String(c.entry.get("tier", "")) if c.is_in_group("order_ship") else "")
			if not done.has(k):
				s = c
				kind = k
				break
		if s == null:
			break
		done[kind] = true
		player.global_position = s.global_position + s.global_basis.x * (s.hit_radius() + 8.0)
		boat.moored = false
		boat.global_position = Vector3(player.global_position.x, boat.global_position.y, player.global_position.z)
		if player._boat == null:
			player._toggle_boat()
		await wait(60)
		if not is_instance_valid(s) or player._boat == null:
			print("%s: gone before boarding" % kind)
			continue
		if "hull" in s and s.has_method("disabled"):
			s.hull = 1.0
		var before := _hulls(s.global_position).size()
		if not naval.board_by_force(player, s):
			print("%s: no boarding" % kind)
			continue
		var there: Vector3 = s.global_position
		await wait(20)
		check(is_instance_valid(s), "%s: she is still there under your feet" % kind)
		var crew: Array = naval.fight.get("crew", [])
		var n := crew.size()
		for c: Variant in crew:
			if is_instance_valid(c):
				c.take_hit(9999, player.global_position, 0.0, "player")
		await wait(30)
		var after: Array = []
		for t in 6:
			await wait(60)
			after.append(_hulls(there).size())
		var names: Array = _hulls(there).map(func(h: Node3D) -> String: return "%s(%s, %.0f m)" % [h.name, h.get_script().resource_path.get_file(), h.global_position.distance_to(there)])
		check(after.max() <= before, "%s: a crew of %d beaten; ships here before %d, after %s: %s" % [kind, n, before, after, ", ".join(names)])
