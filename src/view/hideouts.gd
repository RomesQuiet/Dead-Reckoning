extends Node3D
## Things to hide in and the bells of the Marine posts (ADR-012), node Generated/Hideouts: hay heaped at the edges of towns and
## behind the walls of posts, one alarm bell at each. Where they stand comes from the place's own seed; they are put up when you are
## near, on ground that is free, and people walk round them.

const PropMaker := preload("res://src/view/prop_maker.gd")
const NEAR := 230.0
const GONE := 330.0

var gen: Node
var up := {}  ## key -> [nodes]
var _wait := 0.0


func _process(delta: float) -> void:
	_wait -= delta / maxf(Engine.time_scale, 1.0)
	if _wait > 0.0 or gen == null or gen.world.is_empty() or gen.terrain == null or gen.terrain.terrain == null:
		return
	_wait = 0.7
	var me := get_tree().get_first_node_in_group("player") as Node3D
	if me:
		look_round(Vector2(me.global_position.x, me.global_position.z))


func look_round(here: Vector2) -> void:
	for i in gen.world.islands.size():
		var isl: Dictionary = gen.world.islands[i]
		if here.distance_to(Vector2(isl.pos[0], isl.pos[1])) > float(isl.radius) * 1.3 + NEAR:
			continue
		for t in isl.get("towns", []).size():
			var town: Dictionary = isl.towns[t]
			_one("town_%d_%d" % [i, t], here, Vector2(town.pos[0], town.pos[1]), float(town.radius), clampi(2 + int(town.get("houses", 6)) / 7, 2, 9), Vector2.ZERO)
		for site: Dictionary in isl.get("sites", []):
			if site.kind != "shipyard":
				_one("site_%s_%d" % [site.type, i], here, Vector2(site.pos[0], site.pos[1]), float(site.radius), 4, Vector2(site.dir[0], site.dir[1]))
	for key: String in up.keys():
		if up[key][0].distance_to(here) > GONE + float(up[key][1]):
			for n: Variant in up[key][2]:
				if is_instance_valid(n):
					n.queue_free()
			up.erase(key)


func _one(key: String, here: Vector2, middle: Vector2, radius: float, many: int, gate: Vector2) -> void:
	if up.has(key) or here.distance_to(middle) > radius + NEAR * 0.5 or not gen.ground_ready(middle.x, middle.y):
		return
	var made: Array = []
	up[key] = [middle, radius, made]
	if gate != Vector2.ZERO:
		var out := gate.orthogonal()
		for k in 10:  # just inside, off to one side of the way in
			var p := middle + gate * radius * (0.5 - 0.06 * (k / 2)) + out * radius * (0.3 + 0.05 * k) * (1.0 if k % 2 == 0 else -1.0)
			if _free(p, 1.6):
				made.append(_stand("alarm_bell", key, p, atan2(gate.x, gate.y), "alarm_bell"))
				break
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([key, int(gen.world.seed), "hay"])
	for k in many * 9:
		if made.size() >= many + 1:
			break
		var p := middle + Vector2.from_angle(rng.randf() * TAU) * radius * rng.randf_range(0.45, 0.98)
		if made.all(func(n: Node3D) -> bool: return Vector2(n.global_position.x, n.global_position.z).distance_to(p) > 14.0) and _free(p, 1.5):
			made.append(_stand("hay_heap", key, p, rng.randf() * TAU, "hideout"))


func _free(p: Vector2, wide: float) -> bool:
	var g: RefCounted = gen.terrain.terrain
	var h: float = g.height(p.x, p.y)
	if h < 1.6 or g.water_at(p.x, p.y) > h - 0.3 or absf(g.height(p.x + wide, p.y) - g.height(p.x - wide, p.y)) > 0.8 or absf(g.height(p.x, p.y + wide) - g.height(p.x, p.y - wide)) > 0.8:
		return false
	var grass: Node = gen.get_node_or_null("Grass")
	if grass and (grass.is_blocked(p) or grass.is_blocked(p + Vector2(wide, 0)) or grass.is_blocked(p - Vector2(wide, 0)) or grass.is_blocked(p + Vector2(0, wide)) or grass.is_blocked(p - Vector2(0, wide))):
		return false  # (a street, a house, a door)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = SphereShape3D.new()
	q.shape.radius = wide
	q.transform.origin = Vector3(p.x, h + wide + 0.5, p.y)
	q.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _stand(kind: String, key: String, p: Vector2, yaw: float, group: String) -> Node3D:
	var body := StaticBody3D.new()
	body.name = "%s_%s_%d" % [kind, key, get_child_count()]
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_to_group("prop")
	body.add_to_group(group)
	body.position = Vector3(p.x, gen.terrain.terrain.height(p.x, p.y), p.y)
	body.rotation.y = yaw
	var look := PropMaker.make(kind, hash([key, int(p.x), int(p.y)]))
	look.visibility_range_end = 130.0
	body.add_child(look)
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 1.15 if kind == "hay_heap" else 0.16
	shape.height = 1.5 if kind == "hay_heap" else 2.7
	col.shape = shape
	col.position.y = shape.height / 2.0 - 0.1
	body.add_child(col)
	add_child(body)
	return body
