extends "res://tests/test_base.gd"
## Headless: is every thing solid where you see it, and only there? Level rays at knee, hip and head height from four sides at every
## kind of prop, building part and ship; the first drawn triangle against the first solid one.
## (Scanned props, assets/models/props, read as AIR here: headless Godot does not unpack their triangles.)
##   GHOST = you see it and walk (or shoot) through it;  AIR = something stops you that you don't see;  OFF = both, more than 0.2 m apart.
## Godot --headless --path . --script tests/probe_hitboxes.gd      (ONLY=name part)

const SOFT := ["Hanging", "Sail", "Flag", "Glow", "Label", "Smoke", "Wake", "Rope", "Tag", "Speech", "ShadowProxy", "Heap", "Poster", "Stream", "Sheet", "Bolt"]


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func run() -> void:
	await wait(60)
	var gen: Node = main.get_node("Generated")
	var best: Dictionary = {}
	for isl: Dictionary in gen.world.islands:
		for t: Dictionary in isl.get("towns", []):
			if best.is_empty() or int(t.get("houses", 0)) > int(best.houses):
				best = t
	var p := Vector2(best.pos[0], best.pos[1])
	gen.terrain.stream_around(p, 999)
	gen.stream_props(p, 100000)
	player.global_position = Vector3(p.x, gen.terrain.terrain.height(p.x, p.y) + 60.0, p.y)
	player.set_physics_process(false)
	await wait(6)
	var kinds := {}  # name without its number -> [nodes]
	for n: Node3D in get_nodes_in_group("prop") + get_nodes_in_group("building") + get_nodes_in_group("dock") + get_nodes_in_group("shipyard"):
		if n.has_meta("half") or not n.is_inside_tree():
			continue  # (houses: tests/probe_houses.gd)
		var k := _kind(n)
		if kinds.get(k, []).size() < 6 and not n in kinds.get(k, []):
			kinds.get_or_add(k, []).append(n)
	for k: String in kinds:
		_judge(k, kinds[k], [0.35, 0.9, 1.5], 0.07)
	# ships: every class, alone at sea
	var Assets: GDScript = load("res://src/view/assets.gd")
	var ShipModel: GDScript = load("res://src/view/ship_model.gd")
	var at := Vector3(p.x, 0, p.y) + Vector3(0, 400, 0)
	for slot: String in Assets._slots:
		if not Assets._slots[slot].has("build") or not slot.begins_with("pirate_") and not slot in ["ship_merchant", "boat_player", "boat_fishing"]:
			continue
		var holder := StaticBody3D.new()
		holder.name = "Ship_" + slot
		gen.add_child(holder)
		holder.global_position = at
		Assets.dress(holder, slot, 1)
		var col := CollisionShape3D.new()
		holder.add_child(col)
		holder.set_script(load("res://tests/fixtures/ship_dummy.gd"))
		ShipModel.fit(col, holder)
		await wait(3)
		var m: Node3D = ShipModel.model_of(holder)
		if m:
			_judge("Ship " + slot, [holder], [0.5, 1.5, 3.0, 6.0], 0.35)
		holder.free()


func _kind(n: Node) -> String:
	var s := str(n.name)
	var parent := str(n.get_parent().name)
	if s.begins_with("Solid_") or s.begins_with("Deco_"):
		return s.rstrip("0123456789")
	if s.begins_with("@"):
		return "in " + parent.rstrip("0123456789_")
	var out := ""
	for c in s:
		out += c if not c.is_valid_int() else ""
	return out.replace("__", "_").trim_suffix("_").left(34)


## [distance to what is drawn, to what is solid] along a ray, INF = nothing.
func _drawn(tris: Array, from: Vector3, dir: Vector3) -> float:
	var near := INF
	for t: Array in tris:
		var inv: Transform3D = t[1]
		var a := inv * from
		var hit: Dictionary = t[0].intersect_ray(a, (inv.basis * dir).normalized())
		if not hit.is_empty():
			near = minf(near, from.distance_to(inv.affine_inverse() * (hit.position as Vector3)))
	return near


func _judge(kind: String, nodes: Array, heights: Array, step: float) -> void:
	if OS.get_environment("ONLY") != "" and not kind.contains(OS.get_environment("ONLY")):
		return
	var rays := 0
	var ghost := 0
	var air := 0
	var off := 0
	var where := ""
	var gap := 0.0
	var gaps := 0
	for n: Node3D in nodes:
		var tris: Array = []
		var box := AABB()
		for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false) + ([n] if n is MeshInstance3D else []):
			if not m.is_visible_in_tree() or m.mesh == null or m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY or SOFT.any(func(s: String) -> bool: return str(m.name).contains(s) or str(m.get_parent().name).contains(s)):
				continue
			var tm := m.mesh.generate_triangle_mesh()
			if tm:
				tris.append([tm, m.global_transform.affine_inverse()])
				var b: AABB = m.global_transform * m.get_aabb()
				box = b if tris.size() == 1 else box.merge(b)
		if tris.is_empty():
			continue
		var own: Array = ([n] if n is CollisionObject3D else []) + n.find_children("*", "CollisionObject3D", true, false)
		var space := n.get_world_3d().direct_space_state
		var foot: float = n.global_position.y
		if OS.get_environment("ONLY") != "":
			print("  %s drawn y %.2f..%.2f, size %s, parts %d, shapes %s" % [n.name, box.position.y - foot, box.end.y - foot, box.size, tris.size(), own.map(func(o: Node) -> Array: return o.get_children().filter(func(c: Node) -> bool: return c is CollisionShape3D).map(func(c: CollisionShape3D) -> String: return "%s at %s" % [c.shape.get_class() + (str(c.shape.size) if c.shape is BoxShape3D else (str([c.shape.radius, c.shape.height]) if c.shape is CylinderShape3D else "")), c.position]))])
		for h: float in heights:
			if foot + h > box.end.y + 0.05:
				continue
			for side in 4:
				var dir: Vector3 = [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD][side]
				var across := Vector3.BACK if side < 2 else Vector3.RIGHT
				var lo: float = (box.position.z if side < 2 else box.position.x) - 0.15
				var hi: float = (box.end.z if side < 2 else box.end.x) + 0.15
				var s := maxf(step, (hi - lo) / 40.0)
				var deep: float = (box.size.x if side < 2 else box.size.z) + 2.0
				var u := lo
				while u <= hi:
					var from := Vector3(box.get_center().x, foot + h, u) if side < 2 else Vector3(u, foot + h, box.get_center().z)
					from -= dir * deep * 0.5
					u += s
					var seen := _drawn(tris, from, dir)
					var solid := INF
					var q := PhysicsRayQueryParameters3D.create(from, from + dir * deep, 0xffff)
					for tries in 8:
						var hit := space.intersect_ray(q)
						if hit.is_empty():
							break
						if hit.collider in own:
							solid = from.distance_to(hit.position)
							break
						q.exclude = q.exclude + [hit.rid]
					if seen == INF and solid == INF:
						continue
					rays += 1
					if solid == INF:
						ghost += 1
						where = "%.1f up" % h
					elif seen == INF:
						air += 1
					elif absf(seen - solid) > (0.2 if step < 0.2 else 0.5):
						off += 1
						gap += solid - seen
						gaps += 1
	if rays > 0:
		print("HIT %-36s %5d rays  ghost %3d%%  air %3d%%  off %3d%% (solid %+.2f m)  %s" % [kind, rays, ghost * 100 / rays, air * 100 / rays, off * 100 / rays, gap / maxi(gaps, 1), where])
