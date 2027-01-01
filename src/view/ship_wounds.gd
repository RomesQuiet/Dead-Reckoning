extends RefCounted
## What a fight leaves on a ship (ADR-023, law 5): a hole where each ball went in, water coming in through those under her
## waterline until somebody stops them, planks and rails flying, sails torn, and masts that go over the side. Her hull number
## stays what her own script counts; this is the rest of it, kept in meta "wounds" on the ship:
## {"holes": [[x, y, z, size, nx, nz]] (her model's metres), "masts": {index: joules}, "lost": [index], "leak": hull still to come in, "torn": bool}.
## Static. Force.hit() -> strike(); breakage.gd ticks the leaks.

const ShipModel := preload("res://src/view/ship_model.gd")
const Strength := preload("res://src/sim/strength.gd")
const Floater := preload("res://src/view/floater.gd")
const MOST := 14
const WATER := 0.35  ## metres over her waterline under which a hole takes water (she rolls)
const LEAK := 0.03  ## share of her hull one such hole lets in, all told, if nobody stops it
const LEAK_MOST := 0.15
const LEAK_RATE := 0.004  ## share of her hull a second, all holes together
const MAST_J := 3300000.0  ## joules per square metre of mast (radius squared)


static func of(ship: Node3D) -> Dictionary:
	if not ship.has_meta("wounds"):
		ship.set_meta("wounds", {"holes": [], "masts": {}, "lost": [], "leak": 0.0, "torn": false})
	return ship.get_meta("wounds")


## The model that was hit (of an admiral's fleet, the one nearest).
static func model_at(ship: Node3D, at: Vector3) -> Node3D:
	var best := ShipModel.model_of(ship)
	for k in range(1, 6):
		var more := ship.get_node_or_null("Hull%d/Model" % k) as Node3D
		if more == null:
			break
		if best == null or more.global_position.distance_squared_to(at) < best.global_position.distance_squared_to(at):
			best = more
	return best


static func strike(ship: Node3D, at: Vector3, way: Vector3, energy: float, kind: String) -> void:
	var m := model_at(ship, at)
	if m == null or not kind in ["cannon", "blast", "ram"]:
		return
	var w := of(ship)
	var flag := m == ShipModel.model_of(ship)
	var l := m.global_transform.affine_inverse() * at
	var length := float(m.get_meta("length"))
	if flag and kind == "cannon":
		var masts: Array = m.get_meta("masts", [])
		for i in masts.size():
			if i in w.lost:
				continue
			var foot: Vector3 = masts[i][0]
			var r := ShipModel.mast_radius(m)
			if l.y > foot.y + 0.6 and Vector2(l.x - foot.x, l.z - foot.z).length() < r + 0.35:
				w.masts[i] = float(w.masts.get(i, 0.0)) + energy * float(Strength.BITE.cannon.wood)
				if float(w.masts[i]) >= MAST_J * r * r:
					down(ship, i, way)
				return
	var side := Vector3(signf(l.x) if absf(l.z) < length * 0.44 else 0.0, 0.0, signf(l.z) if absf(l.z) >= length * 0.44 else 0.0)
	if side == Vector3.ZERO:
		side = Vector3.RIGHT
	var size := clampf(pow(energy / 240000.0, 0.33) * 0.55, 0.3, 1.0) * clampf(length / 20.0, 0.6, 1.4)
	if kind == "ram":
		size *= 1.3
	if flag:
		if w.holes.size() >= MOST:
			w.holes.pop_front()
		w.holes.append([snappedf(l.x, 0.01), snappedf(l.y, 0.01), snappedf(l.z, 0.01), snappedf(size, 0.01), side.x, side.z])
		if l.y < WATER:
			w.leak = minf(float(w.leak) + LEAK, LEAK_MOST)
	_show(m, l, size, side)
	var tree := ship.get_tree()
	for k in 2 if energy < 400000.0 else 4:  # what flew out of her side, or off her rail
		Floater.spawn(tree, "plank", at + side * 0.3, m.global_basis * side * randf_range(1.0, 3.5) + Vector3.UP * randf_range(1.0, 3.5))
	if flag and float(ship.get("max_hull") if ship.get("max_hull") != null else 1.0) > 0.0:
		var share: float = ship.get_node("/root/Naval").hull_share(ship)
		if share < 0.35 and share > 0.0 and w.lost.is_empty() and length >= 14.0 and randf() < 0.3:  # her rigging is shot through: a mast goes
			down(ship, (m.get_meta("masts") as Array).size() - 1 if (m.get_meta("masts") as Array).size() < 3 else 1, way)


static var _quad: QuadMesh


static func _show(m: Node3D, l: Vector3, size: float, side: Vector3) -> void:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2.ONE
	var mi := MeshInstance3D.new()
	mi.name = "ShotHole"
	mi.mesh = _quad
	mi.material_override = load("res://src/view/breakage.gd").scar_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 220.0
	var up := Vector3.UP
	var x := up.cross(side).normalized()
	mi.transform = Transform3D(Basis(x * size, up * size, side), l + side * 0.05)
	m.add_child(mi, true)
	mi.set_instance_shader_parameter("look", 1.0)
	mi.set_instance_shader_parameter("seed", fposmod(l.z * 7.0 + l.y * 3.0, 50.0))


## Mast `i` goes: she is made again with a stump there, and the mast with its canvas falls over the side the ball went.
static func down(ship: Node3D, i: int, way: Vector3) -> void:
	var w := of(ship)
	var m := ShipModel.model_of(ship)
	if m == null or i in w.lost or i >= (m.get_meta("masts") as Array).size():
		return
	var mast: Array = m.get_meta("masts")[i]
	var foot := m.to_global(mast[0])
	var tall := float(mast[1]) / 0.8
	w.lost.append(i)
	w.masts.erase(i)
	redress(ship)
	const Sfx := preload("res://src/view/sfx.gd")
	Sfx.play(foot, "creak", 10.0, 0.6)
	Sfx.play(foot, "crash", 2.0, 1.2)
	var over := ship.global_basis.x * signf(ship.global_basis.x.dot(way) if absf(ship.global_basis.x.dot(way)) > 0.05 else 1.0)
	_spar(ship.get_tree(), foot, tall, ShipModel.mast_radius(m), over)
	ship.set_meta("rig_cut_until", Time.get_ticks_msec() + 600000)  # (she does with the canvas she has left: naval.gd rigging)
	if ship.is_in_group("boat"):
		ship.get_node("/root/SaveGame").say(ship.tr("A mast has gone over the side! A new one is a shipyard's work."))
	var hurt: Array = []
	for n: Node3D in ship.get_tree().get_nodes_in_group("npc") + ship.get_tree().get_nodes_in_group("player"):  # whoever stood under it
		if n.get("dead") == true or n.global_position.distance_squared_to(foot) > tall * tall:
			continue
		var pts := Geometry3D.get_closest_points_between_segments(foot, foot + over * tall * 0.6 + Vector3.UP, n.global_position, n.global_position + Vector3.UP * 1.7)
		if pts[0].distance_to(pts[1]) < 0.6:
			hurt.append(n)
	for n: Node3D in hurt:
		n.take_hit(35, foot, 5.0, null if n.is_in_group("player") else "accident", true)


static func _spar(tree: SceneTree, foot: Vector3, tall: float, r: float, over: Vector3) -> void:
	for k in 2:  # it breaks in two as it comes down
		var s := Floater.spawn(tree, "spar", foot + Vector3.UP * tall * (0.35 + 0.35 * k) + over * (1.0 + 2.0 * k), over * (3.0 + 1.5 * k))
		if s:
			s.rotation = Vector3(PI / 2.0 * 0.8, atan2(over.x, over.z), 0.0)
			s.scale = Vector3.ONE
			var mesh := s.get_child(1) as MeshInstance3D
			if mesh and mesh.mesh is BoxMesh:
				mesh.scale = Vector3(r / 0.14, r / 0.14, tall * 0.25 / 3.2)
	var rag: RigidBody3D = Floater.spawn(tree, "plank", foot + Vector3.UP * tall * 0.5 + over * 2.0, over * 2.0)
	if rag:
		var cloth := rag.get_child(1) as MeshInstance3D
		var sheet := BoxMesh.new()
		sheet.size = Vector3(tall * 0.22, 0.03, tall * 0.25)
		cloth.mesh = sheet
		cloth.material_override = preload("res://src/view/prop_maker.gd").material("canvas")


## The ship built again as she is now (masts gone, holes shown): her model is changed for another in the same place.
static func redress(ship: Node3D) -> void:
	var w := of(ship)
	var old := ShipModel.model_of(ship)
	if old == null or not old.has_meta("made_of"):
		return
	var how: Array = old.get_meta("made_of")
	var up := old.get_parent()
	var made := ShipModel.make(how[0], how[1], how[2], how[3], how[4], w.lost)
	made.transform = old._home if "_home" in old and old.is_inside_tree() else old.transform
	var solid: Variant = old.get("solid")
	up.remove_child(old)
	old.queue_free()
	made.name = "Model"
	up.add_child(made)
	if is_instance_valid(solid):
		made.solid = solid
		for c: Node in solid.get_children():
			if c is CollisionShape3D and c.shape is ConcavePolygonShape3D:
				c.shape = ShipModel.solid(made)
				break
	if ship.has_method("_find_sails"):
		ship._find_sails()
	if ship.get("_thin") != null:
		ship._thin = false
	show_all(ship)


## All her holes (and torn canvas) on a model that has just been made.
static func show_all(ship: Node3D) -> void:
	var m := ShipModel.model_of(ship)
	if m == null or not ship.has_meta("wounds"):
		return
	var w := of(ship)
	for h: Array in w.holes:
		_show(m, Vector3(h[0], h[1], h[2]), float(h[3]), Vector3(h[4], 0.0, h[5]))
	if w.torn:
		tatter(ship, true)


## Chain shot through her canvas: rags and holes, until it is mended.
static func tatter(ship: Node3D, on: bool) -> void:
	of(ship).torn = on
	var m := ShipModel.model_of(ship)
	if m == null or not m.has_meta("sail_tone"):
		return
	var tone: Vector4 = m.get_meta("sail_tone")[0]
	for s: Node in m.find_children("Sail*", "Node3D", true, false):
		for mi: Node in s.get_children():
			if mi is MeshInstance3D:
				mi.set_instance_shader_parameter("sail_tone", Vector4(tone.x, tone.y, tone.z, 0.4 if on else tone.w))


## Every second or two: water comes in through what is open under the waterline, and hands stop the holes. `hands` = how many work at it.
static func leak(ship: Node3D, seconds: float, hands: float) -> void:
	if not ship.has_meta("wounds"):
		return
	var w := of(ship)
	if float(w.leak) <= 0.0:
		return
	var full: float = float(ship.max_hull) if "max_hull" in ship else (float(ship.stats.hull) if ship.get("stats") is Dictionary else 100.0)
	var comes := minf(LEAK_RATE * seconds, float(w.leak))
	w.leak = maxf(float(w.leak) - comes - 0.0035 * seconds * hands, 0.0)
	w.drip = float(w.get("drip", 0.0)) + comes * full
	if w.drip >= 1.0:
		var n := int(w.drip)
		w.drip -= n
		if ship.is_in_group("boat"):
			ship.hull -= n
			if ship.hull <= 0.0:
				ship._sink()
		elif ship.has_method("hit"):
			ship.hit(n, false)


## `share` of her hull was mended with real timber: as many holes are planked over; whole again, she has none.
static func mended(ship: Node3D, whole: bool, n := 1) -> void:
	if not ship.has_meta("wounds"):
		return
	var w := of(ship)
	if whole:
		w.holes.clear()
		w.leak = 0.0
	for k in n:
		if not w.holes.is_empty():
			w.holes.pop_front()
	var m := ShipModel.model_of(ship)
	if m:
		for h: Node in m.find_children("ShotHole*", "MeshInstance3D", false, false):
			m.remove_child(h)
			h.queue_free()
		for h: Array in w.holes:
			_show(m, Vector3(h[0], h[1], h[2]), float(h[3]), Vector3(h[4], 0.0, h[5]))


## New masts and canvas from a shipyard.
static func refit(ship: Node3D) -> void:
	if not ship.has_meta("wounds"):
		return
	ship.remove_meta("wounds")
	ship.remove_meta("rig_cut_until")
	redress(ship)
	ship.remove_meta("wounds")


static func save(ship: Node3D) -> Dictionary:
	if not ship.has_meta("wounds"):
		return {}
	var w := of(ship)
	return {"holes": w.holes.duplicate(true), "lost": w.lost.duplicate(), "leak": w.leak, "torn": w.torn}


static func load_state(ship: Node3D, d: Variant) -> void:
	if ship.has_meta("wounds"):
		ship.remove_meta("wounds")
	if not d is Dictionary or d.is_empty():
		return
	var num := func(v: Variant) -> bool: return v is float or v is int
	var w := of(ship)
	if d.get("holes") is Array:
		w.holes = d.holes.filter(func(h: Variant) -> bool: return h is Array and h.size() == 6 and h.all(func(v: Variant) -> bool: return num.call(v))).slice(0, MOST)
	if d.get("lost") is Array:
		w.lost = d.lost.filter(func(v: Variant) -> bool: return num.call(v) and int(v) >= 0 and int(v) < 4).map(func(v: Variant) -> int: return int(v))
	w.leak = clampf(float(d.leak), 0.0, LEAK_MOST) if num.call(d.get("leak")) else 0.0
	w.torn = d.get("torn") == true
	if not w.lost.is_empty():
		ship.set_meta("rig_cut_until", Time.get_ticks_msec() + 600000)
		redress(ship)
	else:
		show_all(ship)
