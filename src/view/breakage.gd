extends Node3D
## What broke, and what became of it (ADR-023, laws 1 and 5). Force.hit() decides that something gives; this node makes it give:
## pieces of the same matter fall and lie there, can be picked up, and end in the island's stores; the thing itself is gone, a
## wall has a gap, a tree lies where it fell with its stump beside it. All of it is written in world_gen.broken (saved) and is
## still so when the place is built again. The islands mend their own things, out of their own timber, when you don't look.
## Node "Generated/Breakage", group "breakage".
##
## world_gen.broken = {prop name: {"i": island, "t": game minute, "parts": {key: joules taken so far, or GONE}, "holes": [[face, u, v, r]],
## "gaps": [section]}, "_flora": {"gone": {key: [minute, kind, x, y, z, scale, yaw]}}, "_logs": [...], "_ground": [...]}

const Strength := preload("res://src/sim/strength.gd")
const Reach := preload("res://src/view/reach.gd")
const Force := preload("res://src/view/force.gd")
const Flora := preload("res://src/sim/flora.gd")
const Books := preload("res://src/sim/books.gd")
const Sfx := preload("res://src/view/sfx.gd")
const Cannonball := preload("res://src/view/cannonball.gd")
const PropMaker := preload("res://src/view/prop_maker.gd")
const Piece := preload("res://src/view/piece.gd")
const ShipWounds := preload("res://src/view/ship_wounds.gd")
const TreeMaker := preload("res://src/view/tree_maker.gd")
const RockMaker := preload("res://src/view/rock_maker.gd")

const GONE := -1.0
const MOST := 60  ## pieces lying about at once
const MARKS := 24
const NEAR := 170.0  ## logs, stumps and scars nearer than this are there to be seen
const REGROW_DAYS := 150.0
const SCAR_DAYS := 12.0
const ITEM_OF := {"timber": "wood", "iron": "scrap", "cloth": "canvas"}
const COSTS := {"gap": 12, "hole": 8, "door": 2}  ## units of timber to mend one

var gen: Node3D
var fires: Node3D  ## fire.gd
var _hurt := {}  ## tree or rock -> joules taken (forgotten when you leave: a cut heals over)
var _pieces: Array = []
var _marks: Array[MeshInstance3D] = []
var _next_mark := 0
var _jobs: Array = []  ## props to build again: [name, the new one (made one frame, put in its place the next)]
var _falling: Array = []  ## trees on their way down: {body, way, g, t, still, hit}
var _logs := {}  ## number of the log -> node
var _scars := {}  ## number of the scar -> node
var _slow := 0.0
var _look := 0.0


func _ready() -> void:
	name = "Breakage"
	add_to_group("breakage")
	fires = load("res://src/view/fire.gd").new()
	fires.keeper = self
	add_child(fires)
	Flora.gone = _book("_flora", {"gone": {}}).gone.duplicate()


func _clock() -> float:
	return float(get_node("/root/World").clock.minutes)


## An entry of the book of broken things that is not a prop's.
func _book(what: String, empty_: Variant) -> Variant:
	if not gen.broken.has(what):
		gen.broken[what] = empty_
	return gen.broken[what]


## A prop's page (made when it is first hurt).
func page(top: Node3D) -> Dictionary:
	var nm := str(top.name)
	if not gen.broken.has(nm):
		gen.broken[nm] = {"i": gen.island_index(gen.island_near(top.global_position)), "t": _clock(), "parts": {}}
	return gen.broken[nm]


func hurt_of(t: Dictionary) -> float:
	if t.what in ["tree", "rock"]:
		return float(_hurt.get(t.key, 0.0))
	if t.what == "log":
		return float(t.node.get_meta("hurt", 0.0))
	if t.get("top") == null or not gen.broken.has(str(t.top.name)):
		return 0.0
	return maxf(float(gen.broken[str(t.top.name)].parts.get(t.key, 0.0)), 0.0)


## Something took a blow that left its trace (Force.hit): written down, and carried out if it gives.
func take(t: Dictionary, v: Dictionary, at: Vector3, way: Vector3, energy: float, by: String, kind: String) -> void:
	var gives: bool = v.state == "broken"
	match str(t.what):
		"ground":
			if kind in ["cannon", "blast"] and energy > 20000.0:
				scar(at, clampf(pow(energy / 400000.0, 0.33) * 1.1, 0.4, 1.6), kind)
			return
		"tree":
			_hurt[t.key] = v.hurt
			_chips(at, "wood", way)
			if gives:
				fell(t.grown, way, by)
			return
		"rock":
			_hurt[t.key] = v.hurt
			_chips(at, "rock", way)
			if gives:
				split(t.grown, way)
			return
		"log":
			t.node.set_meta("hurt", v.hurt)
			_chips(at, "wood", way)
			if gives:
				cut_up(t.node)
			return
	var top: Node3D = t.top
	var p := page(top)
	if t.what != "house" and t.what != "yard":  # (those keep count themselves: world_gen.struck)
		p.parts[t.key] = v.hurt
	_mark_on(at, way, kind, energy, str(t.matter))
	_chips(at, str(t.matter), way)
	if t.what == "house" or t.what == "yard":
		gen.struck(top, (v.hurt - hurt_of(t)) / Strength.SHOT_J, by == "player", at, way, kind, by)
		return
	if not gives:
		return
	if kind in ["cannon", "blast"] and energy > 100000.0:
		preload("res://src/view/people/attention.gd").alarm(get_tree(), "shot", at, 40.0, null)
	match str(t.what):
		"door":
			break_door(t.node, way, by)
		"thing":
			smash(t, way, by, kind)
		"wall", "dock", "bridge":
			p.erase("_")
			p.parts.erase(t.key)
			var gaps: Array = p.get_or_add("gaps", [])
			if not t.section in gaps:
				gaps.append(t.section)
				gaps.sort()
			var mid := top.to_global(Vector3(0.0, 0.0, -float(top.get_meta("long", 8.0)) / 2.0 + (float(t.section) + 0.5) * Force.SECTION))
			burst("stone" if t.what == "wall" else "wood", mid + Vector3.UP * 1.2, Vector3(1.2, 1.4, 1.6), way, 9, 0 if t.what == "wall" else Strength.salvage(COSTS.gap))
			_rebuild_soon(str(top.name))
			gen._blamed_if_seen(top.global_position, -6.0, by)
		"tower":
			p.parts["."] = GONE
			burst("stone", top.global_position + Vector3.UP * 2.0, Vector3(1.6, 2.5, 1.6), way, 12, 0)
			_rebuild_soon(str(top.name))
			gen._blamed_if_seen(top.global_position, -8.0, by)


# ---------------------------------------------------------------- small things

## A barrel, a table, a stall: gone, and its boards lie there.
func smash(t: Dictionary, way: Vector3, by := "", kind := "blunt") -> void:
	var node: Node3D = t.node
	var top: Node3D = t.top
	var p := page(top)
	p.parts[t.key] = GONE
	p.t = _clock()
	var box := bounds(node)
	var at: Vector3 = node.global_transform * box.get_center()
	var burnt := kind == "fire"
	if node.has_meta("kind") and str(node.get_meta("kind")) == "chest":
		_spill_chest(node)
	var glow := node.find_child("Glow", true, false) as Node3D
	var flame := glow.global_position if glow and glow.is_visible_in_tree() else Vector3.INF
	node.get_parent().remove_child(node)
	node.queue_free()
	if burnt:
		Cannonball.puff(self, at, Vector3.UP * 2.0, Color(0.14, 0.13, 0.12, 0.8), 0.9)
	else:
		var n: int = Strength.units(t.matter, float(t.bulk))
		burst(t.matter, at, box.size * 0.35, way, clampi(int(4 + float(t.bulk) * 14.0), 4, 9), Strength.salvage(n) if n > 0 else 0)
		if flame.is_finite() and randf() < 0.5:  # (the lamp was in it)
			fires.catch_near(flame, 1.5, by)
	if by == "player":
		preload("res://src/view/happenings.gd").tell("break", at, "", true)
		gen._blamed_if_seen(at, -1.0 if node != top else -2.0, by)


## Your own chest: what was in it lies on the floor.
func _spill_chest(chest: Node3D) -> void:
	var me := get_tree().get_first_node_in_group("player")
	if me:
		spill(me, str(chest.get_meta("house", "")), chest.global_position)


## Everything of yours out of a house's chest, dropped round a place. True = there was something.
func spill(me: Node3D, house: String, at: Vector3) -> bool:
	var k := 0
	var had: Dictionary = me.stash.get(house, {})
	me.stash.erase(house)
	me.stash_until.erase(house)
	for id: String in had:
		me.drops_made += 1
		var out := Vector2.from_angle(k * 2.4) * (0.5 + 0.12 * k)
		me.dropped.append({"no": me.drops_made, "id": id, "n": int(had[id]), "x": at.x + out.x, "y": at.y, "z": at.z + out.y})
		k += 1
	preload("res://src/view/drops.gd").tick(me)
	return k > 0


func break_door(hinge: Node3D, way: Vector3, by := "") -> void:
	var top := Force._top(hinge)
	var at := hinge.to_global(Vector3(float(hinge.get_meta("width", 1.4)) / 2.0, 1.1, 0.0))
	if top:
		page(top).parts["door"] = GONE
	hinge.remove_from_group("door_hinge")
	hinge.get_parent().remove_child(hinge)
	hinge.queue_free()
	burst("wood", at, Vector3(0.6, 0.9, 0.1), way, 6, Strength.salvage(Strength.units("wood", 0.23)))
	if by == "player":
		preload("res://src/view/happenings.gd").tell("break", at, "", true)
		gen._blamed_if_seen(at, -3.0, by)


## After a prop is built (or a room furnished): what was broken in it is not there any more.
func restore(top: Node3D, under: Node = null) -> void:
	var p: Variant = gen.broken.get(str(top.name))
	if not p is Dictionary or not p.has("parts"):
		return
	for b: Node in (under if under else top).find_children("*", "StaticBody3D", true, false):
		if float(p.parts.get(Force.key_of(b, top), 0.0)) == GONE:
			b.get_parent().remove_child(b)
			b.queue_free()
	if float(p.parts.get("door", 0.0)) == GONE:
		var hinge := top.get_node_or_null("DoorHinge")
		if hinge:
			top.remove_child(hinge)
			hinge.queue_free()


# ---------------------------------------------------------------- houses

## A ball went into a house at `at`: a hole through the wall there (through a roof: tiles). big = the front of a room comes down.
func hole(top: Node3D, at: Vector3, way: Vector3, big := false) -> void:
	var half: Vector3 = top.get_meta("half")
	var l := top.to_local(at)
	if l.y > half.y * 2.0 - 0.15:
		burst("clay", at, Vector3(0.8, 0.3, 0.8), Vector3.UP - way.normalized() * 0.4, 8, 0)
		return
	var x := absf(l.x) / half.x
	var z := absf(l.z) / half.z
	var face := (0 if l.z > 0.0 else 1) if z >= x else (2 if l.x > 0.0 else 3)
	var u: float = [l.x, -l.x, -l.z, l.z][face]
	var p := page(top)
	var holes: Array = p.get_or_add("holes", [])
	if holes.size() >= 10:
		return
	var r := 1.45 if big else 0.48
	var wide: float = (half.x if face < 2 else half.z) - r - 0.3
	holes.append([face, snappedf(clampf(u, -wide, wide), 0.01), snappedf(clampf(l.y, r * 0.8 + 0.1, half.y * 2.0 - r - 0.2), 0.01), r])
	burst("stone", at - way.normalized() * 0.3, Vector3(0.4, 0.4, 0.4) * (3.0 if big else 1.0), -way.normalized() * 0.6, 12 if big else 5, 0)
	_rebuild_soon(str(top.name))


## The whole house comes down: beams and stones fall where it stood, and on those who are in it. Returns how many of the
## island's own people were really killed in there.
func collapse(top: Node3D, half: Vector3, way: Vector3, by := "") -> int:
	var at := top.global_position
	for k in 12:
		var off := Vector3(randf_range(-0.8, 0.8) * half.x, randf_range(0.7, 1.6) * half.y, randf_range(-0.8, 0.8) * half.z)
		piece("wood" if k % 3 == 0 else "stone", top.to_global(off), way.normalized() * 1.5 + Vector3(randf_range(-1.5, 1.5), randf_range(-1, 1), randf_range(-1.5, 1.5)), "timber" if k % 3 == 0 else "", 3 if k % 3 == 0 else 0, 2.4)
	for k in 5:
		Cannonball.puff(self, at + Vector3(randf_range(-1, 1) * half.x, 1.0 + k * 0.8, randf_range(-1, 1) * half.z), Vector3.UP * 3.5, Color(0.5, 0.44, 0.36, 0.9), 2.6)
	Sfx.play(at + Vector3.UP * 2.0, "crash", 6.0, 0.7)
	var me := get_tree().get_first_node_in_group("player") as Node3D
	var dead := 0
	for n: Node3D in get_tree().get_nodes_in_group("npc"):
		if n.get("dead") == true or n.aboard or not _inside(top, half, n.global_position):
			continue
		var own: bool = n.island != "" and not n.id in me.crew if me else n.island != ""
		n.take_hit(9999, n.global_position + Vector3.UP * 3.0, 2.0, by if by != "" else "cannon", true)
		if n.get("dead") != true:
			n.kill(by if by != "" else "cannon")
		dead += 1 if own else 0
	if me:
		if _inside(top, half, me.global_position):
			_hurt_person(me, 60.0, me.global_position + Vector3.UP * 2.0)
		if spill(me, str(top.name), at + Vector3.UP * 0.1):
			get_node("/root/SaveGame").say(tr("Your house is a ruin. What was in your chest lies among the stones."))
	return dead


static func _inside(top: Node3D, half: Vector3, at: Vector3) -> bool:
	var l := top.to_local(at)
	return absf(l.x) < half.x and absf(l.z) < half.z and l.y > -0.5 and l.y < half.y * 2.0


# ---------------------------------------------------------------- pieces

## The box of a thing's shapes (local to it).
static func bounds(node: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for c: Node in node.get_children():
		if not c is CollisionShape3D or c.shape == null:
			continue
		var s: Shape3D = c.shape
		var half := Vector3.ONE * 0.4
		if s is BoxShape3D:
			half = s.size / 2.0
		elif s is CylinderShape3D:
			half = Vector3(s.radius, s.height / 2.0, s.radius)
		elif s is ConcavePolygonShape3D:
			var f: PackedVector3Array = s.get_faces()
			var b := AABB(f[0], Vector3.ZERO) if not f.is_empty() else AABB()
			for k in range(0, f.size(), 7):
				b = b.expand(f[k])
			out = b if first else out.merge(b)
			first = false
			continue
		var box := AABB(c.position - half, half * 2.0)
		out = box if first else out.merge(box)
		first = false
	return out if not first else AABB(Vector3(-0.3, 0.0, -0.3), Vector3(0.6, 0.8, 0.6))


## `n` pieces of `matter` fly from round `at` (within `spread`), the way of the blow; `units` of its good are shared among them.
func burst(matter: String, at: Vector3, spread: Vector3, way: Vector3, n: int, units: int) -> void:
	var push := way.normalized() if way.length() > 0.01 else Vector3.UP
	var good := str(Strength.MATTER.get(matter, {}).get("good", ""))
	n = maxi(n, 1)
	for k in n:
		var off := Vector3(randf_range(-1, 1) * spread.x, randf_range(-0.8, 1) * spread.y, randf_range(-1, 1) * spread.z)
		var share := units / n + (1 if k < units % n else 0) if good != "" else 0
		piece(matter, at + off, push * randf_range(0.6, 2.8) + off.normalized() * randf_range(0.4, 1.6) + Vector3.UP * randf_range(0.8, 2.6), good if share > 0 else "", share)
	Sfx.play(at, str(Strength.MATTER.get(matter, Strength.MATTER.wood).sound), 1.0, randf_range(0.85, 1.1))
	var dust := {"wood": Color(0.5, 0.4, 0.28, 0.8), "cloth": Color(0.6, 0.55, 0.45, 0.5)}.get(matter, Color(0.55, 0.5, 0.42, 0.85)) as Color
	Cannonball.puff(self, at, push + Vector3.UP * 2.0, dust, clampf(spread.length() * 0.8, 0.35, 2.4))


static var _boxes := {}
static var _shapes := {}


static func _box(size: Vector3) -> BoxMesh:
	if not _boxes.has(size):
		var b := BoxMesh.new()
		b.size = size
		_boxes[size] = b
	return _boxes[size]


static func _box_shape(size: Vector3) -> BoxShape3D:
	if not _shapes.has(size):
		var b := BoxShape3D.new()
		b.size = size
		_shapes[size] = b
	return _shapes[size]


## One piece. good/units: what it is worth ("" = nothing).
func piece(matter: String, at: Vector3, speed: Vector3, good := "", units := 0, big := 1.0) -> RigidBody3D:
	_pieces = _pieces.filter(func(o: Variant) -> bool: return is_instance_valid(o) and not o.is_queued_for_deletion())
	while _pieces.size() >= MOST:
		gather(_pieces.pop_front())
	var f: RigidBody3D = Piece.new()
	var mi := MeshInstance3D.new()
	var half := Vector3(0.07, 0.016, 0.42)
	var roll := randi() % 3
	match matter:
		"wood":
			half = [Vector3(0.07, 0.016, 0.42), Vector3(0.05, 0.02, 0.28), Vector3(0.09, 0.014, 0.6)][roll]
			mi.material_override = PropMaker.material("dark" if roll == 1 else "wood")
		"cloth", "thatch":
			half = [Vector3(0.3, 0.02, 0.22), Vector3(0.2, 0.03, 0.2), Vector3(0.15, 0.02, 0.35)][roll]
			mi.material_override = PropMaker.material("canvas" if matter == "cloth" else "hay")
		"iron":
			half = [Vector3(0.03, 0.03, 0.25), Vector3(0.09, 0.05, 0.09), Vector3(0.02, 0.05, 0.18)][roll]
			mi.material_override = PropMaker.material("iron")
		_:
			half = [Vector3(0.17, 0.12, 0.14), Vector3(0.11, 0.09, 0.13), Vector3(0.24, 0.15, 0.18)][roll]
	half *= big
	if matter in ["stone", "rock", "earth", "clay", "glass"]:  # a lump: one of the rocks, in the colour of what broke
		if matter in ["clay", "glass"]:
			half = Vector3(0.07, 0.012, 0.06) * big
		var lump := RockMaker.mesh("boulder", roll, 1)
		mi.mesh = lump
		var b := lump.get_aabb()
		mi.scale = Vector3(half.x * 2.0 / b.size.x, half.y * 2.0 / b.size.y, half.z * 2.0 / b.size.z)
		mi.position = -b.get_center() * mi.scale
		mi.material_override = PropMaker.material("rubble" if matter in ["stone", "rock"] else "plaster")
	else:
		mi.mesh = _box(half * 2.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 90.0
	var col := CollisionShape3D.new()
	col.shape = _box_shape((half * 2.0).max(Vector3.ONE * 0.05))
	f.name = "Piece"
	f.kind = matter
	f.extent = half
	f.size = maxf(half.x, maxf(half.y, half.z)) * 2.0
	f.density = float(Strength.MATTER.get(matter, Strength.MATTER.wood).afloat)
	f.mass = clampf(half.x * half.y * half.z * 8000.0 * f.density, 0.4, 60.0)
	f.good = good
	f.units = units
	f.add_child(col)
	f.add_child(mi)
	add_child(f, true)
	f.global_position = at
	f.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
	f.linear_velocity = speed
	f.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
	_pieces.append(f)
	return f


## Nobody took it: the people of the island have it now (or the sea has).
func gather(f: Variant) -> void:
	if not is_instance_valid(f) or f.is_queued_for_deletion():
		return
	if f.good != "" and f.units > 0:
		to_books(f.global_position, f.good, float(f.units))
	f.queue_free()


func to_books(at: Vector3, good: String, units: float) -> void:
	var isl: String = gen.island_on(at)
	for r: Dictionary in gen.ledger.values():
		if r.name == isl and isl != "":
			Books.store(r, good, units)
			return
	if gen.order:
		gen.order.Overboard(0, good, units)


## Pieces worth something within reach of somebody, the nearest first.
func near_piece(at: Vector3, reach := 1.9) -> RigidBody3D:
	var best: RigidBody3D = null
	for f: Variant in _pieces:
		if is_instance_valid(f) and not f.is_queued_for_deletion() and f.good != "" and f.global_position.distance_to(at) < reach and Reach.clear(self, at + Vector3.UP * 1.1, f.global_position + Vector3.UP * 0.2, [f]):
			best = f
			reach = f.global_position.distance_to(at)
	return best


## Everything of the same kind within two metres, into your bag.
func pick(p: Node3D) -> bool:
	var f := near_piece(p.global_position)
	if f == null:
		return false
	var good: String = f.good
	var n := 0
	for o: Variant in _pieces:
		if is_instance_valid(o) and not o.is_queued_for_deletion() and o.good == good and o.global_position.distance_to(p.global_position) < 2.6 and Reach.clear(p, p.global_position + Vector3.UP * 1.1, o.global_position + Vector3.UP * 0.2, [o]):
			n += int(o.units)
			o.queue_free()
	var id: String = ITEM_OF[good]
	p.bag[id] = int(p.bag.get(id, 0)) + n
	Sfx.play(p, "step_wood", -2.0, 1.2)
	get_node("/root/SaveGame").say(tr("Picked up: %s.") % ("%s x%d" % [tr(str(get_node("/root/Errands").items.items[id].name)), n]))
	return true


# ---------------------------------------------------------------- marks and scars

func _chips(at: Vector3, matter: String, way: Vector3) -> void:
	var tone := {"wood": Color(0.55, 0.42, 0.26, 0.9), "cloth": Color(0.7, 0.65, 0.55, 0.6), "iron": Color(1.0, 0.8, 0.4, 1.0)}.get(matter, Color(0.55, 0.51, 0.45, 0.85)) as Color
	Cannonball.puff(self, at - way.normalized() * 0.08, -way.normalized() * 1.6 + Vector3.UP, tone, 0.12)


static var _scar_mat: ShaderMaterial
static var _quad: QuadMesh


static func scar_material() -> ShaderMaterial:
	if _scar_mat == null:
		_scar_mat = ShaderMaterial.new()
		_scar_mat.shader = preload("res://src/view/scar.gdshader")
	return _scar_mat


## A dent, a bullet hole, a scorched patch on what stood it (the last few dozen).
func _mark_on(at: Vector3, way: Vector3, kind: String, energy: float, matter: String) -> void:
	if matter == "iron" or kind == "fire":
		return
	var hit := Reach.first(self, at - way.normalized() * 0.4, at + way.normalized() * 0.3)
	if hit.is_empty():
		return
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2.ONE
	var m: MeshInstance3D
	if _marks.size() < MARKS:
		m = MeshInstance3D.new()
		m.mesh = _quad
		m.material_override = scar_material()
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visibility_range_end = 45.0
		add_child(m)
		_marks.append(m)
	else:
		m = _marks[_next_mark]
		_next_mark = (_next_mark + 1) % MARKS
	var nrm: Vector3 = hit.normal
	var side := nrm.cross(Vector3.UP if absf(nrm.y) < 0.9 else Vector3.RIGHT).normalized()
	var wide: float = {"ball": 0.07, "cannon": 0.75, "blast": 1.1, "axe": 0.22, "blade": 0.24}.get(kind, clampf(energy / 2500.0, 0.10, 0.4))
	var tall := wide * (0.22 if kind == "blade" else 1.0)
	m.global_transform = Transform3D(Basis(side * wide, nrm.cross(side) * tall, nrm).rotated(nrm, randf() * TAU), hit.position + nrm * 0.012)
	m.set_instance_shader_parameter("look", 1.0 if kind in ["ball", "cannon"] else (2.0 if kind == "blast" else 0.0))
	m.set_instance_shader_parameter("seed", randf() * 50.0)


## Soft ground torn open: a dark bowl with the earth thrown up round it. Looks only: the ground's height is the seed's.
func scar(at: Vector3, r: float, kind := "blast") -> void:
	var list: Array = _book("_ground", [])
	for s: Array in list:
		if Vector2(float(s[0]) - at.x, float(s[1]) - at.z).length() < r * 0.6:
			s[2] = minf(maxf(float(s[2]), r) * 1.08, 2.4)
			s[4] = _clock()
			_drop_scar(s)
			_show_scar(s)
			return
	var s := [snappedf(at.x, 0.01), snappedf(at.z, 0.01), snappedf(r, 0.01), 1 if kind == "spade" else 0, _clock()]
	list.append(s)
	if list.size() > 80:
		_drop_scar(list.pop_front())
	_show_scar(s)
	if kind != "spade":
		for k in 4:
			piece("earth", at + Vector3.UP * 0.4, Vector3(randf_range(-2, 2), randf_range(3, 5.5), randf_range(-2, 2)), "", 0, 0.7)


func _scar_key(s: Array) -> Vector2:
	return Vector2(float(s[0]), float(s[1]))


func _drop_scar(s: Array) -> void:
	var n: Variant = _scars.get(_scar_key(s))
	if is_instance_valid(n):
		n.queue_free()
	_scars.erase(_scar_key(s))


## The scar on the ground as it lies: a little net of points on the very ground, clods round its edge.
func _show_scar(s: Array) -> void:
	if gen.terrain == null or gen.terrain.terrain == null:
		return
	var ground: RefCounted = gen.terrain.terrain
	var r := float(s[2]) * 1.5
	const N := 8
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	var mid := Vector3(float(s[0]), ground.height_fast(float(s[0]), float(s[1])), float(s[1]))
	for j in N + 1:
		for i in N + 1:
			var u := Vector2(i, j) / float(N)
			var x := (u.x - 0.5) * 2.0 * r
			var z := (u.y - 0.5) * 2.0 * r
			verts.append(Vector3(x, ground.height_fast(mid.x + x, mid.z + z) - mid.y + 0.035, z))
			normals.append(Vector3.UP)
			uvs.append(u)
			if i < N and j < N:
				var a := j * (N + 1) + i
				index.append_array(PackedInt32Array([a, a + 1, a + N + 1, a + 1, a + N + 2, a + N + 1]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var node := MeshInstance3D.new()
	node.name = "Scar"
	node.mesh = mesh
	node.material_override = scar_material()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 120.0
	add_child(node, true)
	node.global_position = mid
	node.set_instance_shader_parameter("look", 3.0 if int(s[3]) == 0 else 4.0)
	node.set_instance_shader_parameter("seed", fposmod(mid.x * 3.1 + mid.z, 50.0))
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(_scar_key(s))
	var clod := RockMaker.mesh("boulder", 1, 1)
	var wide := clod.get_aabb().size.x
	for k in 7 if int(s[3]) == 0 else 5:  # what was thrown out lies round it; what is dug lies in a heap on one side
		var a := dice.randf() * TAU if int(s[3]) == 0 else 0.6 + dice.randf_range(-0.5, 0.5)
		var d := float(s[2]) * dice.randf_range(0.85, 1.15)
		var c := MeshInstance3D.new()
		c.mesh = clod
		c.material_override = PropMaker.material("char")
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.visibility_range_end = 60.0
		var size := dice.randf_range(0.12, 0.26) * (1.0 if int(s[3]) == 0 else 2.0)
		c.scale = Vector3(1.0, 0.6, 1.0) * size / wide
		var x := cos(a) * d
		var z := sin(a) * d
		c.position = Vector3(x, ground.height_fast(mid.x + x, mid.z + z) - mid.y, z)
		c.rotation.y = a * 3.0
		node.add_child(c)
	_scars[_scar_key(s)] = node


## A hole where somebody dug: the heap of earth beside it.
func dug(at: Vector3) -> void:
	scar(at, 0.75, "spade")


# ---------------------------------------------------------------- trees and rocks

static func _hide(g: Dictionary) -> void:
	for mm: MultiMesh in g.mm:
		mm.set_instance_transform(int(g.n), Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -500, 0)))
	if is_instance_valid(g.node):
		var col: CollisionShape3D = g.node
		forget(col.global_position, 3.0)
		col.disabled = true
		col.queue_free()


## Walkers' map of the ground: something solid went or came here (it only notices whole bodies by itself).
static func forget(at: Vector3, reach: float) -> void:
	var walk: Variant = load("res://src/view/npcs/character.gd")._walk
	if walk != null:
		walk.forget_area(Vector2(at.x, at.z), reach)


func _write_gone(g: Dictionary) -> void:
	var gone: Dictionary = _book("_flora", {"gone": {}}).gone
	gone[g.key] = [_clock(), g.kind, snappedf(g.x, 0.01), snappedf(g.y, 0.01), snappedf(g.z, 0.01), snappedf(g.scale, 0.01), snappedf(g.yaw, 0.01)]
	Flora.gone = gone.duplicate()  # (workers read this one: it is never changed, only replaced)


## The tree goes: cut through, it stands a moment, leans away from the blow and comes down by its own weight.
func fell(g: Dictionary, way: Vector3, by := "") -> void:
	if Flora.gone.has(g.key):
		return
	_hurt.erase(g.key)
	_hide(g)
	_write_gone(g)
	stump(g.key)
	var tall := trunk_length(g)
	var r := maxf(float(g.r), 0.1)
	var body := RigidBody3D.new()
	body.name = "FallingTree"
	body.collision_layer = 16
	body.collision_mask = 1 | 4
	body.mass = clampf(PI * r * r * tall * 550.0, 20.0, 4000.0)
	body.angular_damp = 0.35
	body.linear_damp = 0.05
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = Vector3(0, tall * 0.5, 0)
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = r * 0.8
	shape.height = tall
	col.shape = shape
	col.position = Vector3(0, tall / 2.0 + 0.3, 0)
	body.add_child(col)
	body.add_child(_tree_look(g))
	add_child(body, true)
	body.global_position = Vector3(g.x, float(g.y) + 0.25, g.z)
	var lean := Vector3(way.x, 0.0, way.z).normalized() if Vector2(way.x, way.z).length() > 0.05 else Vector3.RIGHT
	body.angular_velocity = Vector3.UP.cross(lean) * 0.45
	_falling.append({"body": body, "g": g, "tall": tall, "t": 0.0, "still": 0.0, "hit": {}, "by": by})
	Sfx.play(Vector3(g.x, g.y + 1.0, g.z), "creak", 9.0, 0.7)
	Sfx.play(Vector3(g.x, g.y + 1.0, g.z), "splinter", 2.0, 0.8)


static func trunk_length(g: Dictionary) -> float:
	var box := TreeMaker.mesh(str(g.kind), int(g.v), 1).get_aabb() if TreeMaker.has(str(g.kind)) else AABB(Vector3.ZERO, Vector3(1, 5, 1))
	return clampf(box.end.y * float(g.scale) * 0.8, 1.5, 16.0)


func _tree_look(g: Dictionary) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Tree"
	if TreeMaker.has(str(g.kind)):
		mi.mesh = TreeMaker.mesh(str(g.kind), int(g.v))
	mi.scale = Vector3.ONE * float(g.scale)
	mi.rotation.y = float(g.yaw)
	mi.position.y = -0.4
	mi.visibility_range_end = 230.0
	return mi


## A falling tree: strikes whoever stands under it, and lies as a log once it is still.
func _fall(delta: float) -> void:
	for f: Dictionary in _falling.duplicate():
		var body: Variant = f.body
		if not is_instance_valid(body):
			_falling.erase(f)
			continue
		f.t += delta
		var up: Vector3 = body.global_basis.y
		var tip: Vector3 = body.global_position + up * float(f.tall)
		var speed: float = body.angular_velocity.length() * float(f.tall) * 0.6 + body.linear_velocity.length()
		if speed > 2.5:
			for n: Node3D in get_tree().get_nodes_in_group("npc") + get_tree().get_nodes_in_group("player"):
				if f.hit.has(n) or n.get("dead") == true or n.global_position.distance_squared_to(body.global_position) > float(f.tall) * float(f.tall) + 4.0:
					continue
				var pts := Geometry3D.get_closest_points_between_segments(body.global_position + up * 1.2, tip, n.global_position + Vector3.UP * 0.3, n.global_position + Vector3.UP * 1.7)
				if pts[0].distance_to(pts[1]) < 0.55 + float(f.g.r):
					f.hit[n] = true
					_hurt_person(n, clampf(speed * 7.0, 10.0, 90.0), pts[0], str(f.by))
		if speed > 2.5:  # a house, a stall, a fence, a boat it comes down on takes the blow
			var foot: Vector3 = body.global_position + up * 1.2
			var on := Reach.first(self, foot, tip, [body])
			if not on.is_empty() and not str(on.collider.name).begins_with("Chunk_") and not f.hit.has(on.collider) and (on.position as Vector3).distance_to(body.global_position) > 1.0:
				f.hit[on.collider] = true
				Force.hit(on.collider, on.position, Vector3.DOWN, 0.5 * body.mass * speed * speed * 0.3, str(f.by), "ram", int(on.get("shape", 0)))
		f.still = f.still + delta if body.linear_velocity.length() < 0.12 and body.angular_velocity.length() < 0.08 else 0.0
		if (f.still > 0.5 and up.y < 0.75) or f.t > 14.0:
			_falling.erase(f)
			_lie(f, body)


func _lie(f: Dictionary, body: RigidBody3D) -> void:
	var g: Dictionary = f.g
	var at := body.global_position
	var e := body.global_basis.get_euler()
	body.queue_free()
	if at.y < -1.5 and gen.island_on(at) == "":
		return  # (into the sea with it)
	Sfx.play(at, "fall", 8.0, 0.6)
	Cannonball.puff(self, at + body.global_basis.y * float(f.tall) * 0.6, Vector3.UP * 2.0, Color(0.45, 0.42, 0.3, 0.7), 1.8)
	var units := clampi(int(round(PI * float(g.r) * float(g.r) * float(f.tall) * float(Strength.MATTER.wood.units) * 0.5)), 1, 14)
	var logs: Array = _book("_logs", [])
	var entry := {"kind": g.kind, "v": int(g.v), "scale": float(g.scale), "r": float(g.r), "yaw": float(g.yaw), "tall": float(f.tall), "units": units, "t": _clock(),
		"x": at.x, "y": at.y, "z": at.z, "ex": e.x, "ey": e.y, "ez": e.z}
	logs.append(entry)
	if logs.size() > 60:
		var old: Dictionary = logs.pop_front()
		to_books(Vector3(old.x, old.y, old.z), "timber", float(old.units))
		_drop_log(old)
	_show_log(entry)


func _log_key(e: Dictionary) -> Vector3:
	return Vector3(snappedf(e.x, 0.01), snappedf(e.y, 0.01), snappedf(e.z, 0.01))


func _drop_log(e: Dictionary) -> void:
	var n: Variant = _logs.get(_log_key(e))
	if is_instance_valid(n):
		remove_child(n)
		n.queue_free()
	_logs.erase(_log_key(e))


func _show_log(e: Dictionary) -> Node3D:
	var body := StaticBody3D.new()
	body.name = "Log"
	body.add_to_group("log")
	body.add_to_group("prop")
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = maxf(float(e.r) * 0.85, 0.1)
	shape.height = float(e.tall)
	col.shape = shape
	col.position = Vector3(0, float(e.tall) / 2.0 + 0.3, 0)
	body.add_child(col)
	body.add_child(_tree_look(e))
	body.position = Vector3(e.x, e.y, e.z)
	body.rotation = Vector3(e.ex, e.ey, e.ez)
	body.set_meta("units", int(e.units))
	body.set_meta("entry", e)
	add_child(body, true)
	_logs[_log_key(e)] = body
	forget(body.to_global(col.position), float(e.tall) / 2.0 + 1.0)
	return body


## The trunk cut into lengths somebody can carry.
func cut_up(node: Node3D) -> void:
	var e: Dictionary = node.get_meta("entry")
	_book("_logs", []).erase(e)
	var a := node.global_position
	var b := node.to_global(Vector3(0, float(e.tall), 0))
	var n := clampi(int(e.units), 2, 7)
	for k in n:
		var share := int(e.units) / n + (1 if k < int(e.units) % n else 0)
		piece("wood", a.lerp(b, (k + 0.5) / n) + Vector3.UP * 0.4, Vector3(randf_range(-0.6, 0.6), 1.2, randf_range(-0.6, 0.6)), "timber" if share > 0 else "", share, 1.5)
	Sfx.play(a.lerp(b, 0.5), "splinter", 2.0, 0.9)
	forget(a.lerp(b, 0.5), float(e.tall) / 2.0 + 1.0)
	_drop_log(e)


static var _stump_mesh := {}


## What stays of a tree in the ground.
func stump(key: String) -> void:
	var g: Array = Flora.gone.get(key, [])
	if g.is_empty() or str(g[1]) == "rock" or _stumps.has(key):
		return
	var radius: float = float(preload("res://src/view/flora_view.gd").KINDS.get(g[1], {"solid": []}).solid[0]) * float(g[5])
	var mi := MeshInstance3D.new()
	var tag := snappedf(radius, 0.05)
	if not _stump_mesh.has(tag):
		var c := CylinderMesh.new()
		c.top_radius = tag * 0.85
		c.bottom_radius = tag * 1.15
		c.height = 0.62
		c.radial_segments = 11
		_stump_mesh[tag] = c
	mi.mesh = _stump_mesh[tag]
	mi.material_override = PropMaker.material("dark")
	mi.position = Vector3(0, 0.11, 0)
	mi.visibility_range_end = 90.0
	var body := StaticBody3D.new()
	body.name = "Stump"
	body.add_child(mi)
	var col := CollisionShape3D.new()
	var s := CylinderShape3D.new()
	s.radius = tag
	s.height = 0.62
	col.shape = s
	col.position = mi.position
	body.add_child(col)
	body.add_to_group("prop")
	body.set_meta("thing", "stumpfoot")
	body.position = Vector3(g[2], g[3], g[4])
	add_child(body, true)
	_stumps[key] = body


var _stumps := {}


func split(g: Dictionary, way: Vector3) -> void:
	if Flora.gone.has(g.key):
		return
	_hurt.erase(g.key)
	var at := Vector3(g.x, float(g.y) + float(g.scale) * 0.4, g.z)
	_hide(g)
	g.kind = "rock"
	_write_gone(g)
	burst("rock", at, Vector3.ONE * float(g.scale) * 0.6, way, clampi(int(4 + float(g.scale) * 2.0), 4, 9), 0)


## Whoever is struck by something falling.
func _hurt_person(n: Node3D, harm: float, at: Vector3, by := "") -> void:
	if n.is_in_group("player"):
		n.take_hit(int(harm), at, 4.0, null, true)
	else:
		n.take_hit(int(harm), at, 4.0, by if by != "" else "accident", true)


# ---------------------------------------------------------------- building things again

func _rebuild_soon(nm: String) -> void:
	if not _jobs.any(func(j: Array) -> bool: return j[0] == nm and j[1] == null):
		_jobs.append([nm, null])


## The prop of that name, made anew as it stands now: one frame to make it, the next to put it in the old one's place.
func _rebuild_step(at_once := false) -> void:
	if _jobs.is_empty():
		return
	var j: Array = _jobs[0]
	var found: Array = gen.prop_called(j[0])
	if found.is_empty():
		_jobs.pop_front()
		return
	if j[1] == null:
		if found[0].type == "house" and j.size() < 3 and not at_once:  # (its walls are worked out on another thread first)
			var p: Dictionary = gen.as_it_stands(found[0])
			j.append(WorkerThreadPool.add_task(func() -> void: gen.walls_ahead(p), false, "a shot wall"))
			return
		if j.size() > 2 and int(j[2]) >= 0:
			if not at_once and not WorkerThreadPool.is_task_completed(int(j[2])):
				return
			WorkerThreadPool.wait_for_task_completion(int(j[2]))
			j[2] = -1
		j[1] = gen._make_props([found[0]])
		return
	_jobs.pop_front()
	gen.put_instead(j[0], found[0], found[1], j[1])


## Everything waiting is done now (tests, before saving).
func settle() -> void:
	while not _jobs.is_empty():
		_rebuild_step(true)


func _process(delta: float) -> void:
	_rebuild_step()
	_look -= delta
	if _look <= 0.0:
		_look = 1.0
		_near_things()


func _physics_process(delta: float) -> void:
	if not _falling.is_empty():
		_fall(delta)
	_slow -= delta
	if _slow > 0.0:
		return
	_slow = 2.0
	var me := get_tree().get_first_node_in_group("player") as Node3D
	if me == null:
		return
	for ship: Node3D in get_tree().get_nodes_in_group("hull"):  # water through the holes, and hands to stop it
		if ship.has_meta("wounds") and not ship.is_queued_for_deletion():
			if ship.is_in_group("boat"):
				if ship.sinking >= 0.0 or ship.hull >= float(ship.stats.hull):
					if ship.sinking < 0.0:
						ShipWounds.mended(ship, true)
					continue
				var hands: float = float(me.hands()) * 0.5 + 1.5 * get_node("/root/Errands").mates.posted("repairs") if me.get("_boat") == ship else 0.5
				ShipWounds.leak(ship, 2.0, maxf(hands, 0.4))
			else:
				ShipWounds.leak(ship, 2.0, 1.0)
	for f: Variant in _pieces.duplicate():
		if not is_instance_valid(f):
			_pieces.erase(f)
		elif f.age() > Piece.HOLD and f.global_position.distance_to(me.global_position) > 60.0 or f.global_position.distance_to(me.global_position) > 400.0 or f.global_position.y < -60.0:
			_pieces.erase(f)
			gather(f)


## Logs, stumps and scars come and go with you.
func _near_things() -> void:
	var me := get_tree().get_first_node_in_group("player") as Node3D
	if me == null or gen.terrain == null:
		return
	var here := me.global_position
	for e: Dictionary in _book("_logs", []):
		var near := Vector2(e.x - here.x, e.z - here.z).length() < NEAR
		var had := is_instance_valid(_logs.get(_log_key(e)))
		if near and not had:
			_show_log(e)
		elif had and not near:
			_drop_log(e)
	for s: Array in _book("_ground", []):
		var near := Vector2(float(s[0]) - here.x, float(s[1]) - here.z).length() < NEAR
		var had := is_instance_valid(_scars.get(_scar_key(s)))
		if near and not had and gen.terrain.ground_ready(float(s[0]), float(s[1])):
			_show_scar(s)
		elif had and not near:
			_drop_scar(s)
	for key: String in Flora.gone:
		var g: Array = Flora.gone[key]
		var near := Vector2(float(g[2]) - here.x, float(g[4]) - here.z).length() < NEAR
		if near and not _stumps.has(key):
			stump(key)
		elif not near and _stumps.has(key):
			if is_instance_valid(_stumps[key]):
				_stumps[key].queue_free()
			_stumps.erase(key)


# ---------------------------------------------------------------- mending

## Once a day: each island puts a few of its things right, out of its own timber, where you don't see it done; woods grow back.
func mend_day(now: float) -> void:
	var here := get_tree().get_first_node_in_group("player") as Node3D
	var done := {}
	for nm: String in gen.broken.keys():
		if nm.begins_with("_"):
			continue
		var p: Dictionary = gen.broken[nm]
		var i := int(p.get("i", -1))
		if i < 0 or i >= gen.world.islands.size() or now - float(p.get("t", 0.0)) < 1000.0 or int(done.get(i, 0)) >= 4 or gen.ruins.has(nm):
			continue
		var r: Dictionary = gen.ledger.get(gen.world.islands[i].get("id", "gen_%d" % i), {})
		if r.is_empty() or float(r.get("population", 0)) < 5.0:
			continue
		var node: Node3D = gen.get_node_or_null(nm)
		if node and here and (node.global_position.distance_to(here.global_position) < 25.0 or not gen._out_of_sight(Vector2(node.global_position.x, node.global_position.z), get_viewport().get_camera_3d())):
			continue
		var need := mending(p)
		if Books.stock(r, "timber") * 0.5 < float(need):
			continue
		Books.draw(r, "timber", float(need))
		done[i] = int(done.get(i, 0)) + 1
		gen.broken.erase(nm)
		if node:
			_rebuild_soon(nm)
	var flora: Dictionary = _book("_flora", {"gone": {}}).gone
	var grown: Array = flora.keys().filter(func(k: String) -> bool: return str(flora[k][1]) != "rock" and now - float(flora[k][0]) > REGROW_DAYS * 1440.0)
	for k: String in grown:
		flora.erase(k)
	if not grown.is_empty():
		Flora.gone = flora.duplicate()
	var ground: Array = _book("_ground", [])
	for s: Array in ground.duplicate():
		if now - float(s[4]) > SCAR_DAYS * 1440.0:
			ground.erase(s)
			_drop_scar(s)


## Units of timber it takes to put a prop right.
static func mending(p: Dictionary) -> int:
	var n := 0
	for k: String in p.get("parts", {}):
		if float(p.parts[k]) == GONE:
			n += int(COSTS.door) if k == "door" else 1 if k != "." else 5
	return n + int(COSTS.gap) * p.get("gaps", []).size() + int(COSTS.hole) * p.get("holes", []).size()


# ---------------------------------------------------------------- the save

## What was read from a save, checked (a file players can edit).
static func clean(data: Variant, islands: int) -> Dictionary:
	var out := {}
	if not data is Dictionary:
		return out
	var num := func(v: Variant) -> bool: return v is float or v is int
	for k: Variant in data:
		var v: Variant = data[k]
		if not k is String:
			continue
		if k == "_flora":
			var gone := {}
			for key: Variant in (v.get("gone", {}) if v is Dictionary and v.get("gone") is Dictionary else {}):
				var g: Variant = v.gone[key]
				if key is String and g is Array and g.size() == 7 and g[1] is String and [0, 2, 3, 4, 5, 6].all(func(n: int) -> bool: return num.call(g[n])):
					gone[key] = g.duplicate()
			out[k] = {"gone": gone}
		elif k == "_logs":
			out[k] = v.filter(func(e: Variant) -> bool: return e is Dictionary and e.get("kind") is String and ["v", "scale", "r", "yaw", "tall", "units", "x", "y", "z", "ex", "ey", "ez"].all(func(n: String) -> bool: return num.call(e.get(n)))) if v is Array else []
		elif k == "_ground":
			out[k] = v.filter(func(s: Variant) -> bool: return s is Array and s.size() == 5 and s.all(func(n: Variant) -> bool: return num.call(n))) if v is Array else []
		elif not k.begins_with("_") and v is Dictionary and num.call(v.get("i")) and int(v.i) < islands:
			var p := {"i": int(v.i), "t": float(v.t) if num.call(v.get("t")) else 0.0, "parts": {}}
			for key: Variant in (v.parts if v.get("parts") is Dictionary else {}):
				if key is String and num.call(v.parts[key]):
					p.parts[key] = float(v.parts[key])
			if v.get("gaps") is Array:
				p.gaps = v.gaps.filter(func(n: Variant) -> bool: return num.call(n)).map(func(n: Variant) -> int: return int(n))
			if v.get("holes") is Array:
				p.holes = v.holes.filter(func(h: Variant) -> bool: return h is Array and h.size() == 4 and h.all(func(n: Variant) -> bool: return num.call(n)))
			out[k] = p
	return out


## The book was replaced by a save's: what is different is built again.
func changed(was: Dictionary) -> void:
	for nm: String in was.merged(gen.broken):
		if not nm.begins_with("_") and str(was.get(nm)) != str(gen.broken.get(nm)):
			_rebuild_soon(nm)
	for list: Dictionary in [_logs, _scars, _stumps]:
		for k: Variant in list:
			if is_instance_valid(list[k]):
				list[k].queue_free()
		list.clear()
	for f: Variant in _pieces:
		if is_instance_valid(f):
			f.queue_free()
	_pieces.clear()
	_hurt.clear()
	var gone: Dictionary = _book("_flora", {"gone": {}}).gone
	if str(gone.keys()) != str(Flora.gone.keys()):
		var spots := {}
		for k: String in gone.merged(Flora.gone):
			var g: Array = gone.get(k, Flora.gone.get(k))
			if gone.has(k) != Flora.gone.has(k):
				spots[Vector2(float(g[2]), float(g[4]))] = true
		Flora.gone = gone.duplicate()
		for s: Vector2 in spots:
			gen.terrain.redo_chunk(s)
	_look = 0.0
