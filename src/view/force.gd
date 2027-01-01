extends RefCounted
## The ONE door every blow, shot, blast and crash goes through when it meets something that is not a person (ADR-023, law 5).
## Finds out what was hit (a barrel, a door, a house, a stretch of wall, a tree, a ship, the ground), asks strength.gd what that
## does to it, and has breakage.gd carry it out: a mark, a hole, or pieces. Static, no state: that is in world_gen.broken.

const Strength := preload("res://src/sim/strength.gd")
const Reach := preload("res://src/view/reach.gd")

## What the small things are made of: [matter, cubic metres of it]. By the first letters of their name.
const THINGS := {
	"barrel": ["wood", 0.03], "crate": ["wood", 0.03], "tub": ["wood", 0.02], "bucket": ["wood", 0.01], "basket": ["wood", 0.006], "chest": ["wood", 0.05],
	"bed": ["wood", 0.08], "table": ["wood", 0.05], "stool": ["wood", 0.012], "bench": ["wood", 0.04], "wheel": ["wood", 0.03], "ladder": ["wood", 0.02],
	"stump": ["wood", 0.3], "log": ["wood", 0.15], "firewood": ["wood", 0.15], "trough": ["wood", 0.06], "hive": ["thatch", 0.05], "herb": ["wood", 0.02],
	"net": ["wood", 0.03], "fish": ["wood", 0.03], "laundry": ["cloth", 0.02], "bolt": ["cloth", 0.05], "sack": ["cloth", 0.03], "cart": ["wood", 0.12],
	"lamp": ["wood", 0.03], "lantern": ["wood", 0.03], "sign": ["wood", 0.03], "board": ["wood", 0.08], "gate": ["wood", 0.3], "hay": ["thatch", 0.3],
	"vase": ["clay", 0.01], "pot": ["clay", 0.03], "bowl": ["clay", 0.004], "flower": ["clay", 0.03], "coal": ["earth", 0.6], "firepit": ["stone", 0.1],
	"anvil": ["iron", 0.05], "anchor": ["iron", 0.06], "cannon": ["iron", 0.12], "alarm": ["wood", 0.15], "candelabra": ["iron", 0.002], "rail": ["wood", 0.08],
}
const DOOR_LOCK := 2500.0  ## a door gives at its lock and hinges long before its boards do
const SECTION := 4.0  ## metres: long things (walls, docks, bridges) break in stretches of this
const TREE_CUT := 120000.0  ## joules per square metre of trunk (radius squared) to bring a tree down


## `collider`: what a ray met (a node, or a ship without a body). `way`: which way the force goes. `by`: "player", somebody's
## name, or "" for nobody. Returns {"state": nothing | marked | holed | broken, "through": joules left behind it, "what", "matter"}.
static func hit(collider: Object, at: Vector3, way: Vector3, energy: float, by: String, kind := "blunt", shape := -1) -> Dictionary:
	var none := {"state": "nothing", "through": 0.0, "what": "", "matter": ""}
	if energy <= 0.0 or not is_instance_valid(collider) or not collider is Node3D or not (collider as Node).is_inside_tree():
		return none
	var t := what(collider as Node3D, at, shape)
	if t.is_empty():
		return none
	var tree := (collider as Node).get_tree()
	var keeper: Node = tree.get_first_node_in_group("breakage")
	if t.what == "piece":
		var body: RigidBody3D = t.node
		if body.freeze and body.has_method("wake"):
			body.wake()
		body.apply_impulse(way.normalized() * clampf(energy * 0.02, 0.5, 9.0) * sqrt(body.mass), at - body.global_position)
		return none.merged({"state": "marked", "what": "piece"}, true)
	if t.what == "ship":
		return _ship(t.node, at, way, energy, by, kind)
	if keeper == null or t.what == "fixed":
		return Strength.verdict(t.matter, kind, energy, 9999.0, t.thick).merged({"what": t.what, "matter": t.matter})
	var v := Strength.verdict(t.matter, kind, energy, t.bulk, t.thick, keeper.hurt_of(t), float(t.get("limit", 0.0)))
	v.what = t.what
	v.matter = t.matter
	if v.state != "nothing":
		keeper.take(t, v, at, way, energy, by, kind)
	return v


## Her planks: everything she feels goes through her own hit(), and what is left of it is written on her (ship_wounds.gd).
static func _ship(ship: Node3D, at: Vector3, way: Vector3, energy: float, by: String, kind: String) -> Dictionary:
	var v := Strength.verdict("wood", kind, energy, 9999.0, 0.25)
	v.what = "ship"
	v.matter = "wood"
	var damage := int(round(energy * float(Strength.BITE.get(kind, Strength.BITE.blunt).wood) / float(Strength.BITE.cannon.wood) / Strength.SHOT_J))
	if damage >= 1:
		preload("res://src/view/ship_wounds.gd").strike(ship, at, way, energy, kind)
		if ship.has_method("hit"):
			ship.hit(damage, by == "player")
	return v


## What a collider belongs to: {what, node, top (the prop it is part of), key, matter, bulk, thick, limit}. {} = nothing solid.
static func what(c: Node3D, at: Vector3, shape := -1) -> Dictionary:
	if c is RigidBody3D:
		return {"what": "piece", "node": c, "matter": "wood", "bulk": 0.01, "thick": 0.05}
	var up: Node = c
	while up != null and not up is Window:
		if up.is_in_group("hull"):
			return {"what": "ship", "node": up, "matter": "wood", "bulk": 1.0, "thick": 0.3}
		up = up.get_parent()
	if c.is_in_group("log"):
		return {"what": "log", "node": c, "matter": "wood", "bulk": 1.0, "thick": 0.4, "limit": 1500.0 + 200.0 * float(c.get_meta("units", 6))}
	if c.has_meta("hinge"):  # a shut door
		var hinge: Node3D = c.get_meta("hinge")
		return {"what": "door", "node": hinge, "top": _top(hinge), "key": "door", "matter": "wood", "bulk": 0.23, "thick": 0.06, "limit": DOOR_LOCK}
	if str(c.name).begins_with("Chunk_"):
		return _grown(c, at, shape)
	var top := _top(c)
	if top == null:
		return {"what": "fixed", "node": c, "matter": "stone", "bulk": 9999.0, "thick": 1.0}
	var kind := str(top.get_meta("what", ""))
	if c != top and c.name != &"Roof":  # something that stands by, in or on it
		var small := _thing(c)
		if small.is_empty():
			return {"what": "fixed", "node": c, "matter": "stone", "bulk": 9999.0, "thick": 1.0}
		return {"what": "thing", "node": c, "top": top, "key": key_of(c, top), "matter": small[0], "bulk": small[1], "thick": 0.03}
	if top.is_in_group("shipyard"):
		return {"what": "yard", "node": top, "top": top, "key": "slip", "matter": "wood", "bulk": 9999.0, "thick": 0.3, "limit": 140.0 * Strength.SHOT_J}
	match kind:
		"house":
			if top.has_meta("ruin"):
				return {"what": "fixed", "node": c, "matter": "stone", "bulk": 9999.0, "thick": 0.5}
			var half: Vector3 = top.get_meta("half", Vector3(4, 3, 4))
			return {"what": "house", "node": c, "top": top, "key": "house", "matter": str(top.get_meta("walls", "stone")), "bulk": 100.0, "thick": 0.3, "roof": c != top,
				"limit": clampf(half.x * half.y * half.z * 1.6, 60.0, 420.0) * Strength.SHOT_J}
		"wall":
			var z := section(top, at)
			return {"what": "wall", "node": top, "top": top, "key": "s%d" % z, "section": z, "matter": "stone", "bulk": 18.0, "thick": 1.0}
		"dock", "bridge":
			var z := section(top, at)
			return {"what": kind, "node": top, "top": top, "key": "s%d" % z, "section": z, "matter": "wood", "bulk": 11.0, "thick": 0.3}
		"tower":
			var well := str(top.name).begins_with("GenWell")
			return {"what": "tower", "node": top, "top": top, "key": ".", "matter": "stone", "bulk": 6.0 if well else 27.0, "thick": 1.0}
		"landmark":  # (a town's monument)
			return {"what": "tower", "node": top, "top": top, "key": ".", "matter": "stone", "bulk": 70.0, "thick": 1.5}
		"stall":
			return {"what": "thing", "node": top, "top": top, "key": ".", "matter": "wood", "bulk": 0.35, "thick": 0.04}
		"store":
			return {"what": "thing", "node": top, "top": top, "key": ".", "matter": "wood", "bulk": 0.5, "thick": 0.06}
		"board", "bench", "sign", "flag", "tree", "cannon":
			var b: Array = {"board": ["wood", 0.12], "bench": ["wood", 0.05], "sign": ["wood", 0.04], "flag": ["wood", 0.25], "tree": ["wood", 0.45], "cannon": ["iron", 0.12]}[kind]
			return {"what": "thing", "node": top, "top": top, "key": ".", "matter": b[0], "bulk": b[1], "thick": 0.1}
	return {"what": "fixed", "node": c, "matter": "stone", "bulk": 9999.0, "thick": 1.0}


## Which stretch of a long thing: counted along it from its first end.
static func section(top: Node3D, at: Vector3) -> int:
	return maxi(int((top.to_local(at).z + float(top.get_meta("long", 8.0)) / 2.0) / SECTION), 0)


## A tree or a rock on a piece of ground, else the ground itself.
static func _grown(chunk: Node3D, at: Vector3, shape: int) -> Dictionary:
	if shape > 0 and chunk is CollisionObject3D:
		var owner_: Object = chunk.shape_owner_get_owner(chunk.shape_find_owner(shape))
		if owner_ is Node and owner_.has_meta("grown"):
			var g: Dictionary = owner_.get_meta("grown")
			if g.stone:
				var s := float(g.scale)
				return {"what": "rock", "node": owner_, "top": null, "key": g.key, "matter": "rock", "bulk": 1.1 * s * s * s, "thick": s, "grown": g}
			var r := float(g.r)
			return {"what": "tree", "node": owner_, "top": null, "key": g.key, "matter": "wood", "bulk": 1.0, "thick": r * 2.0, "grown": g, "limit": TREE_CUT * r * r}
	return {"what": "ground", "node": chunk, "top": null, "key": "", "matter": "earth", "bulk": 9999.0, "thick": 5.0}


## The prop of the world (world_gen / island_builder) something is part of, or null.
static func _top(n: Node) -> Node3D:
	while n != null:
		if n.has_meta("what"):
			return n as Node3D
		n = n.get_parent()
	return null


## A small thing's place in its prop: the same each time the prop is built again.
static func key_of(c: Node3D, top: Node3D) -> String:
	var p := c.position
	var up := c.get_parent()
	while up != null and up != top and up is Node3D:
		p = (up as Node3D).transform * p
		up = up.get_parent()
	return "%d,%d,%d" % [roundi(p.x * 10.0), roundi(p.y * 10.0), roundi(p.z * 10.0)]


## [matter, bulk] of a barrel, a table... ([] = not one of those: a quest's thing, a landmark).
static func _thing(c: Node3D) -> Array:
	if c.is_in_group("interactable") and not str(c.get_meta("kind", "")) in ["bed", "chest", "sign"]:
		return []
	var nm := str(c.get_meta("thing", str(c.name))).to_lower().trim_prefix("deco_").trim_prefix("solid_")
	for k: String in THINGS:
		if nm.begins_with(k):
			return THINGS[k]
	return ["wood", 0.03] if c.is_in_group("prop") else []


# ---------------------------------------------------------------- blows and blasts

## A blow that met nobody (or a wall before them): the hand goes on into what is there. True = it struck something.
static func strike(who: Node3D, reach: float, way: Vector3, energy: float, kind: String, by: String, not_these: Array = []) -> bool:
	var out := Vector3(way.x, 0.0, way.z).normalized()
	for line: Array in [[1.3, 1.1], [1.25, 0.45]]:  # what stands as high as your chest, then what is lower
		var hit_ := Reach.first(who, who.global_position + Vector3.UP * float(line[0]), who.global_position + out * reach + Vector3.UP * float(line[1]), not_these + [who], Reach.SOLID | 16)
		if hit_.is_empty() or str(hit_.collider.name).begins_with("Chunk_") and int(hit_.shape) == 0:
			continue
		var v := hit(hit_.collider, hit_.position, out, energy, by, kind, int(hit_.shape))
		_ring(v, hit_.position)
		return true
	return false


static func _ring(v: Dictionary, at: Vector3) -> void:
	const Sfx := preload("res://src/view/sfx.gd")
	if v.state == "broken":
		return  # (breakage.gd makes that noise)
	match str(v.matter):
		"iron":
			Sfx.play(at, "clang", -2.0, 0.9)
		"stone", "rock":
			Sfx.play(at, "clang", -5.0, 1.25)
		"earth", "":
			pass
		_:
			Sfx.play(at, "hammer_wood", -1.0, 0.9)


## A blast at `at`: people within `radius` who can be reached are hurt (`harm` at the middle, less further out), things take
## their share of `energy` by how much of them faces it. A wall stops it; what breaks lets the rest through.
## `on_person`: Callable(person, harm) does the hurting (each caller knows whom it may hurt and how); null = nobody.
static func blast(at: Vector3, radius: float, energy: float, harm: float, by: String, who: Node3D, on_person := Callable(), kind := "blast", spare: Array = []) -> void:
	var tree := who.get_tree()
	var space := who.get_world_3d().direct_space_state
	var ball := SphereShape3D.new()
	ball.radius = radius
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform.origin = at
	q.collision_mask = Reach.SOLID | 16
	q.exclude = Reach.rids(spare)
	var seen := {}
	for r: Dictionary in space.intersect_shape(q, 48):
		if not is_instance_valid(r.collider) or r.collider.is_queued_for_deletion():
			continue
		var c: Node3D = r.collider
		var chunk := str(c.name).begins_with("Chunk_")
		var id: Variant = [c, r.shape] if chunk else c
		if seen.has(id) or chunk and int(r.shape) == 0:
			continue
		seen[id] = true
		var mid := c.global_position + Vector3.UP * 0.4
		if chunk:
			var o: Object = c.shape_owner_get_owner(c.shape_find_owner(int(r.shape)))
			mid = (o as Node3D).global_position if o is Node3D else at
		var ray := Reach.first(who, at, mid + (mid - at).normalized() * 0.3, spare)
		var spot: Vector3 = ray.position if not ray.is_empty() else mid
		if not ray.is_empty() and ray.collider != c and spot.distance_to(at) > 0.4 and not c.is_ancestor_of(ray.collider) and not (ray.collider as Node).is_ancestor_of(c):
			continue  # (something stands before it)
		var t := what(c, spot, int(r.shape))
		var d := clampf(at.distance_to(spot), 0.35, radius)
		var faces := 6.0 * pow(float(t.get("bulk", 0.03)) * 8.0, 0.667) / 3.0 if t.get("what", "") == "thing" else 3.0
		hit(c, spot, spot - at if d > 0.36 else Vector3.UP, energy * 0.3 * minf(faces / (4.0 * PI * d * d), 0.5) * (1.0 - 0.6 * d / radius), by, kind, int(r.shape))
	if on_person.is_valid() and harm > 0.0:
		for n: Node3D in tree.get_nodes_in_group("npc") + tree.get_nodes_in_group("player"):
			if n in spare or not n.visible or n.get("dead") == true:
				continue
			var d := (n.global_position + Vector3.UP).distance_to(at)
			if d > radius or not (Reach.clear(who, at, n.global_position + Vector3.UP * 1.2, spare) or Reach.clear(who, at, n.global_position + Vector3.UP * 0.5, spare)):
				continue
			on_person.call(n, harm * lerpf(1.0, 0.3, d / radius))
