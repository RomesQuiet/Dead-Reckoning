extends "res://tests/test_base.gd"
## Walks through houses and measures what is wrong with them (2026-12-26, developer: "there are some bugs on the
## buildings. And in their doors too"): can you get in at the door, is the threshold level with the street, can you go up
## the stairs, does anything stand in the way, do two buildings run into each other, does a floor hang over the ground.
## TOWNS=n: how many towns of the world. Prints BAD lines and a count of each kind.


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _hit(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, r := 0.3) -> Dictionary:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = r
	cap.height = 1.5
	q.shape = cap
	q.collision_mask = 1
	var steps := int(from.distance_to(to) / 0.15) + 1
	for k in steps + 1:
		q.transform.origin = from.lerp(to, float(k) / steps)
		for h: Dictionary in space.intersect_shape(q, 4):
			return {"by": str(h.collider.name), "at": q.transform.origin, "shape": h.collider.shape_owner_get_owner(h.collider.shape_find_owner(h.shape)).name if h.collider is CollisionObject3D else ""}
	return {}


func run() -> void:
	var gen: Node = main.get_node("Generated")
	await wait(10)
	var bad := {}
	var seen := 0
	var towns: Array = []
	for i in gen.world.islands.size():
		for t: Dictionary in gen.world.islands[i].get("towns", []):
			towns.append([i, t])
	towns.sort_custom(func(a: Array, b: Array) -> bool: return hash(a[1].name) < hash(b[1].name))
	var many := int(OS.get_environment("TOWNS")) if OS.get_environment("TOWNS") != "" else 4
	var note := func(kind: String, h: Node, more: String) -> void:
		bad[kind] = bad.get(kind, 0) + 1
		if bad[kind] <= 6:
			print("BAD %-12s %s %s" % [kind, h.name, more])
	for pick: Array in towns.slice(0, many):
		var t: Dictionary = pick[1]
		var c := Vector3(t.pos[0], 0, t.pos[1])
		gen.terrain.stream_around(Vector2(c.x, c.z), 60)
		player.set_physics_process(false)
		player.global_position = Vector3(c.x, float(t.height) + 60.0, c.z)
		for k in 4:
			gen.stream_props(Vector2(c.x, c.z), 4000)
		await wait(6)
		var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
		var houses: Array = []
		for b: Node in gen.get_children():
			if b.has_meta("half") and Vector2(b.global_position.x - c.x, b.global_position.z - c.z).length() < float(t.radius) + 30.0 and gen.terrain.ground_ready(b.global_position.x, b.global_position.z):
				houses.append(b)
		print("town %s: %d houses (%s)" % [t.name, houses.size(), t.kind])
		for h: Node3D in houses.slice(0, 60):
			seen += 1
			var half: Vector3 = h.get_meta("half")
			var x := h.global_transform
			var up := Vector3.UP * 1.02
			# the way in: from 0.4 m before the threshold to 1.3 m inside
			var h1: Dictionary = _hit(space, x * Vector3(0, 0.1, half.z + 0.5) + up, x * Vector3(0, 0.1, half.z - 1.4) + up)
			if not h1.is_empty():
				note.call("doorway", h, "%s/%s at %s" % [h1.by, h1.shape, (x.affine_inverse() * (h1.at as Vector3)).snapped(Vector3.ONE * 0.1)])
			# the approach: 3 m before the door
			var q := PhysicsRayQueryParameters3D.create(x * Vector3(0, 2.0, half.z + 2.2), x * Vector3(0, -6.0, half.z + 2.2), 1)
			var g := space.intersect_ray(q)
			var floor_y: float = (x * Vector3(0, 0.1, 0)).y
			if g.is_empty():
				note.call("no ground", h, "")
			elif absf(floor_y - g.position.y) > 0.6 and not h.get_children().any(func(n: Node) -> bool: return str(n.name).contains("Ramp")):
				if str(g.collider.name) != str(h.name) or floor_y - g.position.y > 0.6:
					note.call("step", h, "floor %.2f m over the street (hit %s)" % [floor_y - g.position.y, g.collider.name])
			# the corners: hanging over the ground, or drowned in it
			for cx: float in [-1.0, 1.0]:
				for cz: float in [-1.0, 1.0]:
					var p := x * Vector3(cx * half.x, 0, cz * half.z)
					var ground: float = gen.terrain.terrain.height(p.x, p.z)
					if p.y - ground > 0.35 and not h.has_meta("plinth") and not _has_foot(h):
						note.call("hangs", h, "corner %.2f m over the ground" % (p.y - ground))
					elif ground - p.y > 0.5:
						note.call("buried", h, "corner %.2f m in the ground" % (ground - p.y))
			# up the stairs
			if h.has_node("Storey1"):
				var sx := -half.x + 0.2 + 0.55
				var low := x * Vector3(sx, 0.0, half.z - 0.9) + Vector3.UP * 1.35
				var high := x * Vector3(sx, 3.4, -half.z + 1.1) + Vector3.UP * 1.05
				var h2 := _hit(space, low, high, 0.22)
				if not h2.is_empty():
					note.call("stairs", h, "%s/%s at %s" % [h2.by, h2.shape, (x.affine_inverse() * (h2.at as Vector3)).snapped(Vector3.ONE * 0.1)])
			# two buildings in one place
			for o: Node3D in houses:
				if o != h and str(o.name) > str(h.name) and o.global_position.distance_to(h.global_position) < 26.0:
					var oh: Vector3 = o.get_meta("half")
					var into := 0
					for cx in [-0.98, 0.0, 0.98]:
						for cz in [-0.98, 0.0, 0.98]:
							var l := o.global_transform.affine_inverse() * (x * Vector3(cx * half.x, 1.0, cz * half.z))
							if absf(l.x) < oh.x - 0.05 and absf(l.z) < oh.z - 0.05:
								into += 1
					if into > 0:
						note.call("overlap", h, "runs into %s (%d points)" % [o.name, into])
	print("HOUSES %d  %s" % [seen, str(bad)])
	check(true, "looked at %d houses" % seen)


func _has_foot(h: Node3D) -> bool:
	return h.find_children("*", "CollisionShape3D", false, false).any(func(c: CollisionShape3D) -> bool: return c.shape is BoxShape3D and c.position.y < -0.05 and (c.shape as BoxShape3D).size.x > 4.0)
