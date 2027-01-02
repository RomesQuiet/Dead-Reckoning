extends Node3D
## Builds the island blockout (houses, docks, trees, paths...) from data/islands/layout.json at startup.
## Props may carry "y" (ground height, generated islands); default 0 = the flat hand-made island tops.
## Everything solid is a StaticBody3D on layer 1 (world), like the islands. Toon materials, matte.
## shortcut: primitive shapes; swap in CC0 meshes at M1.6 by changing what each "type" builds.

const Data := preload("res://src/sim/data.gd")
const DOCK_TOP := 0.0  ## same height as the island tops, so you walk straight onto it

@export_file("*.json") var layout_path := "res://data/islands/layout.json"

var _materials := {}
## Identical meshes and collision shapes are ONE shared resource (most walls, posts and roofs repeat a size): a city
## world had 97k mesh instances but only 13k different meshes. Same look and the same collisions, far less RAM.
## Nothing changes a prop's mesh or shape after it's built (if something ever must: duplicate() it first).
var _shared := {}


func _ready() -> void:
	build(Data.load_json(layout_path).get("props", []))


var on_progress := Callable()  ## optional: called with 0..1 while building (the loading bar)


var into: Node = null  ## where built props go (null = straight under this node). world_gen builds them aside, merges,
## then adds the result: taking 14,000 merged boxes back out of the live scene was a quarter of the loading time


func _put(node: Node) -> void:
	(into if into else self).add_child(node)


func _last_built() -> Node:
	var holder: Node = into if into else self
	return holder.get_child(holder.get_child_count() - 1)


func build(props: Array) -> void:
	var done := 0
	for p: Dictionary in props:
		done += 1
		if on_progress.is_valid() and done % 150 == 0:
			on_progress.call(float(done) / props.size())
		if _gone(p):
			if p.type == "tower":
				_felled_tower(p)
				_last_built().set_meta("what", "rubble")
			elif p.type == "landmark":
				var heap := _body(p.name, Vector3(p.pos[0], p.y, p.pos[1]), deg_to_rad(float(p.rot)))
				_rubble(heap, Vector3.ZERO, Vector2.ONE * float(p.get("radius", 5.0)) * 1.6, 26, "#8a8178")
				heap.set_meta("what", "rubble")
			continue
		if p.type == "dock":  # a lantern at the sea end of every dock
			_dock(p)
			var dock := _last_built() as Node3D
			dock.set_meta("what", "dock")
			var end := Vector2(p.from[0], p.from[1]).distance_to(Vector2(p.to[0], p.to[1])) / 2.0 - 0.4
			SiteStyle.lamp_post(self, dock, Vector3(float(p.width) / 2.0 - 0.15, DOCK_TOP, end), Vector3(-0.45, 0, 0), 2.8)
			continue
		match p.type:
			"island":
				_island(p)
			"house", "stall":
				_house(p)
				if p.type == "house":
					_lights(_last_built(), p)
			"store":
				var shed := _body(p.name, Vector3(p.pos[0], p.get("y", 0.0), p.pos[1]), deg_to_rad(p.get("rot", 0)))
				shed.add_to_group("prop")
				SiteStyle.store(self, shed, Vector3(p.size[0], p.size[1], p.size[2]), str(p.trader))
			"tower":
				_tower(p)
			"board":
				_board(p)
			"tree":
				_tree(p)
			"path":
				_path(p)
			"sign":
				_sign(p)
			"wall":
				_wall(p)
			"bridge":
				_bridge(p)
			"flag":
				_flag(p)
			"landmark":
				_landmark(p)
			"cannon":
				_cannon(p)
			"shipyard":
				_shipyard(p)
			"bench":
				_bench(p)
			_:
				push_error("island layout: unknown prop type " + str(p.type))
				continue
		_last_built().set_meta("what", p.type)  # (what a blow has met: src/view/force.gd)


## A town's landmark (src/sim/town_plan.gd): one of the landmark maker's, grown big. What you see is what stops you.
func _landmark(p: Dictionary) -> void:
	var parts: Dictionary = load("res://src/view/place_maker.gd").work(p.kind, int(p.seed))
	var body := _body(p.name, Vector3(p.pos[0], float(p.y) - 0.5, p.pos[1]), deg_to_rad(float(p.rot)))
	body.add_to_group("prop")
	var faces := PackedVector3Array()
	var grow := float(p.grow)
	for what: String in parts:
		var arr: Array = parts[what]
		var pts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		if pts.is_empty():
			continue
		for i in pts.size():
			pts[i] *= grow
		arr[Mesh.ARRAY_VERTEX] = pts
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.name = "Look_%s" % what
		mi.mesh = mesh
		mi.material_override = load("res://src/view/prop_maker.gd").material(what)
		body.add_child(mi)
		var index: Variant = arr[Mesh.ARRAY_INDEX]
		if index == null:
			faces.append_array(pts)
		else:
			for i: int in index:
				faces.append(pts[i])
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)


## A door high above the street: a stone landing before it, and steps down along the house's own wall (a ramp straight out of a door three
## metres up lay across the whole street, 2027-01-01). One solid slope under the steps: feet don't stumble on them.
func _stoop(body: Node3D, half: Vector3, drop: float, side: float) -> void:
	const DEEP := 2.1  # the landing: whoever lives here stands on it (worldgen door_spot, 1.6 m out)
	const RUN := 1.55  # metres along for each one down
	const STONE := "#7d7466"
	var wide := DOOR.x + 1.0
	var foot := -drop - 0.5
	_box(body, Vector3(wide, 0.1 - foot, DEEP), Vector3(0, (0.1 + foot) / 2.0, half.z + DEEP / 2.0), STONE, true, "Rock058")
	_box(body, Vector3(0.3, 0.1 - foot, 1.4), Vector3(side * (wide / 2.0 + 0.13), (0.1 + foot) / 2.0, half.z + 0.75), STONE, false, "Rock058")
	var x0 := wide / 2.0
	var long := (drop + 0.1) * RUN
	var z := half.z + 0.75
	var steps := ceili((drop + 0.1) / 0.19)
	for k in steps:
		var top := 0.1 - (drop + 0.1) * (k + 0.5) / steps
		_box(body, Vector3(long / steps + 0.02, top - foot, 1.4), Vector3(side * (x0 + 0.25 + long * (k + 0.5) / steps), (top + foot) / 2.0, z), STONE, false, "Rock058")
	var slope := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for dz: float in [-0.7, 0.7]:
		for p: Vector2 in [Vector2(x0 - 0.05, 0.1), Vector2(x0 + 0.3, 0.1), Vector2(x0 + 0.3 + long, -drop), Vector2(x0 + 0.3 + long + 0.5 * RUN, foot), Vector2(x0 - 0.05, foot)]:  # (level a little way past the landing: no edge to trip on)
			pts.append(Vector3(side * p.x, p.y, z + dz))
	slope.points = pts
	var col := CollisionShape3D.new()
	col.shape = slope
	body.add_child(col)


## A flat-topped island (top at y = 0, like the hand-made ones in main.tscn).
func _island(p: Dictionary) -> void:
	var body := _body(p.name, Vector3(p.pos[0], -2.0, p.pos[1]), 0.0)
	var cyl := CylinderMesh.new()
	cyl.top_radius = p.radius
	cyl.bottom_radius = p.radius
	cyl.height = 4.0
	cyl.radial_segments = 48
	_mesh(body, cyl, Vector3.ZERO, p.color)
	var shape := CylinderShape3D.new()
	shape.radius = p.radius
	shape.height = 4.0
	_shape(body, shape, Vector3.ZERO)


const WALL := 0.3  ## house wall thickness
const FLOOR_H := 3.4  ## one storey (data/worldgen.json towns.floor_height); the ground floor is the room you walk into
const DOOR := Vector2(1.6, 2.4)  ## door width, height: in the wall facing the square (local +Z)
const RAMP_W := 1.1  ## the stairs up (a ramp along the left wall, low end at the front): 30-35 degrees, walkable


const Assets := preload("res://src/view/assets.gd")
const SkyView := preload("res://src/view/sky.gd")
const HouseStyle := preload("res://src/view/house_style.gd")
const StreetProps := preload("res://src/view/street_props.gd")
const SiteStyle := preload("res://src/view/site_style.gd")


## A lantern by the door (it glows after dark). (Its two flat "windows" a storey stuck on the front wall went
## 2026-12-17: the facade has real windows with their own glow, and these floated over walls with none.)
func _lights(body: Node3D, p: Dictionary) -> void:
	var half := Vector3(p.size[0], p.size[1], p.size[2]) / 2.0
	var at := Vector3(DOOR.x / 2.0 + 0.38, 2.62, half.z)
	_box(body, Vector3(0.03, 0.03, 0.4), at + Vector3(0, 0, 0.18), "#2e2a26", false)  # an iron arm out of the wall, and its brace
	_box(body, Vector3(0.03, 0.26, 0.03), at + Vector3(0, -0.1, 0.02), "#2e2a26", false)
	Props.lantern(body, at + Vector3(0, -0.02, 0.33))


## What a town lives from, and what of it stands by its houses (2026-12-26, "so it feels unique everywhere").
const TRADES := {"fishers": ["fish_rack", "net_rack", "fish_rack", "anchor", "net_rack"], "woodcutters": ["firewood", "firewood", "trough"], "herders": ["trough", "firewood", "laundry"], "beekeepers": ["hive", "flower_pots", "herb_rack"],
	"potters": ["pot_stack", "pot_stack", "firewood"], "weavers": ["bolt_rack", "laundry", "laundry"], "smiths": ["coal_heap", "firewood", "coal_heap"], "gardeners": ["flower_pots", "flower_pots", "herb_rack", "laundry"], "chandlers": ["anchor", "net_rack", "bolt_rack"], "healers": ["herb_rack", "herb_rack", "flower_pots"]}


## (world_gen.gd knows the land it stands on.)
func _trade_of(_body: Node3D, house_name: String) -> String:
	return str(TRADES.keys()[posmod(hash(StreetProps.town_of(house_name) + "/trade"), TRADES.size())])


## A spot beside a house, brought down (or up) to the ground there: on a hill the house stands level, its things don't.
func _on_ground(_body: Node3D, local: Vector3) -> Vector3:
	return local  # (the hand-made islands are flat)


## Barrels, crates and the like beside a house's front corners (data/assets.json "deco_house"), from its name: the
## same every time, no random draws (the world stays the same). Outside the walls, off the door.
func _house_clutter(body: Node3D, half: Vector3, house_name: String) -> void:
	var trade: Array = TRADES.get(_trade_of(body, house_name), [])
	for side in [-1, 1]:
		if not trade.is_empty() and posmod(hash([house_name, side, "trade"]), 100) < 58:  # what this town lives from stands by its houses
			var what: String = trade[posmod(hash([house_name, side, "what"]), trade.size())]
			var it := StaticBody3D.new()
			it.name = "Deco_" + what
			it.add_to_group("prop")
			it.position = _on_ground(body, Vector3(side * (half.x + 0.75), 0.0, half.z - 1.35))
			it.rotation.y = 0.0 if side > 0 else PI
			body.add_child(it)
			var model := PropMaker.make(what, posmod(hash([house_name, side, 3]), 1000))
			it.add_child(model)
			Assets.fit_collision(it, model)
			continue
		if posmod(hash([house_name, side]), 2) == 0:
			Assets.place(body, "deco_house", hash([house_name, side, 1]), _on_ground(body, Vector3(side * (half.x + 0.8), 0.0, half.z - 0.8)), float(posmod(hash([house_name, side, 2]), 360)) * 0.0174)


var rooms_later := false  ## leave rooms bare for now: meta "room" on the house furnishes it
var ruins := {}  ## {house name: island index}: shot to pieces (ADR-009; saved with the world order)
var broken := {}  ## what else is broken, by prop (ADR-023; src/view/breakage.gd; saved with the world order)


## Is this whole thing gone (a bench, a stall, a sign: smashed and not mended yet)?
func _gone(p: Dictionary) -> bool:
	return float(broken.get(str(p.get("name", "")), {}).get("parts", {}).get(".", 0.0)) == -1.0


## (world_gen.gd: a house with the holes that were shot in it.)
func as_it_stands(p: Dictionary) -> Dictionary:
	return p


## A long thing with gaps in it: [[its middle along z, its length]] of what still stands (4 m stretches: force.gd SECTION).
func _stretches(p: Dictionary, length: float) -> Array:
	var gaps: Array = broken.get(str(p.get("name", "")), {}).get("gaps", [])
	if gaps.is_empty():
		return [[0.0, length]]
	var out: Array = []
	var from := 0.0
	var n := int(ceil(length / 4.0))
	for k in n + 1:
		if k == n or k in gaps:
			var to := minf(k * 4.0, length)
			if to - from > 0.3:
				out.append([(from + to) / 2.0 - length / 2.0, to - from])
			from = minf((k + 1) * 4.0, length)
	return out


## Stones lying where something of stone stood.
func _rubble(body: Node3D, at: Vector3, wide: Vector2, n: int, color: String, solid := true) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([str(body.name), at])
	for k in n:
		var s := dice.randf_range(0.35, 0.95)
		var here := at + Vector3(dice.randf_range(-0.5, 0.5) * wide.x, s * 0.2, dice.randf_range(-0.5, 0.5) * wide.y)
		_box(body, Vector3(s, s * 0.6, s * 0.8), here, "#7d7466" if k % 3 == 0 else color, solid and k < n / 2, "Rubble")


## What is left of a house the guns brought down: stumps of wall, heaps of its own stone, charred beams, a chimney still
## standing, smoke. You can walk among it and hide behind it.
func _ruin(p: Dictionary) -> void:
	var size := Vector3(p.size[0], p.size[1], p.size[2])
	var body := _body(p.name, Vector3(p.pos[0], p.get("y", 0.0), p.pos[1]), deg_to_rad(p.get("rot", 0)))
	body.add_to_group("building")
	body.set_meta("ruin", true)
	var wall := HouseStyle.wall_tex(p)
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(p.name)
	for side in 4:
		var along := size.x if side < 2 else size.z
		var n := int(along / 1.6)
		for k in n:
			var h := dice.randf_range(0.3, 1.1) + (dice.randf_range(0.6, 2.2) if k == 0 or k == n - 1 else 0.0)
			if dice.randf() < 0.3 and k > 0 and k < n - 1:
				continue  # a gap the ball made
			var at := -along / 2.0 + (k + 0.5) * along / n
			var spot := Vector3(at, h / 2.0, (size.z / 2.0 - 0.15) * (1 if side == 0 else -1)) if side < 2 else Vector3((size.x / 2.0 - 0.15) * (1 if side == 2 else -1), h / 2.0, at)
			_box(body, Vector3(along / n, h, 0.3) if side < 2 else Vector3(0.3, h, along / n), spot, p.color, true, wall)
	for k in 14:  # rubble
		var s := dice.randf_range(0.35, 0.95)
		_box(body, Vector3(s, s * 0.6, s * 0.8), Vector3(dice.randf_range(-0.4, 0.4) * size.x, s * 0.22, dice.randf_range(-0.4, 0.4) * size.z), "#7d7466" if k % 3 == 0 else p.color, k < 5, wall)
		(body.get_child(body.get_child_count() - 1) as Node3D).rotation = Vector3(dice.randf_range(-0.4, 0.4), dice.randf() * TAU, dice.randf_range(-0.4, 0.4)) if not body.get_child(body.get_child_count() - 1) is CollisionShape3D else Vector3.ZERO
	for k in 7:  # beams of the roof, burnt
		_box(body, Vector3(0.18, 0.18, dice.randf_range(2.2, 4.6)), Vector3(dice.randf_range(-0.35, 0.35) * size.x, dice.randf_range(0.25, 0.9), dice.randf_range(-0.3, 0.3) * size.z), "#1d1712", false, "Wood")
		(body.get_child(body.get_child_count() - 1) as Node3D).rotation = Vector3(dice.randf_range(-0.35, 0.35), dice.randf() * TAU, 0.0)
	_box(body, Vector3(0.9, size.y * 0.75, 0.7), Vector3(size.x * 0.28, size.y * 0.375, -size.z / 2.0 + 0.5), "#6d5a4a", true, "Brick")
	var smoke := Node3D.new()
	smoke.name = "Smoke"
	smoke.position = Vector3(0, 0.8, 0)
	smoke.add_to_group("chimney")
	body.add_child(smoke)


func _house(p: Dictionary) -> void:
	if p.type == "house" and ruins.has(p.get("name", "")):
		_ruin(p)
		return
	if p.type == "house":
		p = HouseStyle.skin(as_it_stands(p))
	var size := Vector3(p.size[0], p.size[1], p.size[2])
	var body := _body(p.get("name", "House"), Vector3(p.pos[0], p.get("y", 0.0), p.pos[1]), deg_to_rad(p.get("rot", 0)))
	body.add_to_group("building")  # things dropped on the ground avoid these (src/view/errands.gd)
	if p.type == "stall":
		body.add_to_group("prop")  # walked round: its counter is no floor (character._is_blocked)
		_box(body, size, Vector3(0, size.y / 2.0, 0), p.color, true, "Plaster")
		var stall: Node3D = Assets.dress(body, "stall" if StreetProps.roll(String(p.get("name", "Stall")), "roof", 4) == 0 else "stall_bare", hash(p.name))  # a real market stall if a pack gives one
		if stall:  # then its own shape is what stops you, not the blockout box round it
			for c in body.get_children():
				if c is CollisionShape3D:
					body.remove_child(c)
					c.free()
			Assets.fit_collision(body, stall)
		if posmod(hash([p.name, "sq"]), 2) == 0:  # a cart, lantern or bench beside it
			Assets.place(body, "deco_square", hash([p.name, "sq", 1]), _on_ground(body, Vector3(half_size(size).x + 1.2, 0.0, 0.0)), float(posmod(hash([p.name, "sq", 2]), 360)) * 0.0174)
	else:  # hollow: four walls with a door, a floor and a ceiling, so you can walk in
		var half := size / 2.0
		var wall := HouseStyle.wall_tex(p)  # plaster, brick, stone or boards (art pass 2026-12-14)
		# Every storey is a room: the ground floor's walls are the body's; each upper storey is a node "Storey<f>"
		# (its floor with the stairwell open, its walls), so player.gd can hide the storeys above you.
		var floors: int = p.get("floors", 1)
		var room: float = size.y if floors <= 1 else minf(FLOOR_H, size.y)
		var rh := room / 2.0
		_shots = _shot_boxes(p)
		if p.get("clutter", true):
			_house_clutter(body, half, String(p.get("name", "House")))
		if float(p.get("plinth", 0.0)) > 0.0:  # a hill town: stone footing down to the lowest ground under the house
			var pl: float = p.plinth
			_box(body, Vector3(size.x, pl, size.z), Vector3(0, -pl / 2.0, 0), "#7d7466", true, "Rock058")
		if float(p.get("step", 0.0)) > 0.0:  # ...and a ramp from the door down to the street
			var drop: float = p.step
			if drop <= 0.7:
				_ramp(body, body, Vector3(0, -drop, half.z + drop * 2.4), Vector3(0, 0.1, half.z), DOOR.x + 0.6, "#7d7466")  # up to the floor's top
			else:
				_stoop(body, half, drop, -1.0 if hash(str(p.get("name", ""))) % 2 else 1.0)
		_wall_box(body, Vector3(size.x, room, WALL), Vector3(0, rh, -half.z + WALL / 2.0))  # back
		for side in [-1, 1]:
			_wall_box(body, Vector3(WALL, room, size.z), Vector3(side * (half.x - WALL / 2.0), rh, 0))
			var w := (size.x - DOOR.x) / 2.0  # front, either side of the door
			_wall_box(body, Vector3(w, room, WALL), Vector3(side * (DOOR.x / 2.0 + w / 2.0), rh, half.z - WALL / 2.0))
		_wall_box(body, Vector3(DOOR.x, room - DOOR.y, WALL), Vector3(0, DOOR.y + (room - DOOR.y) / 2.0, half.z - WALL / 2.0))  # over the door
		_box(body, Vector3(size.x - 0.12, 0.1, size.z - 0.12), Vector3(0, 0.05, 0), "#7a5a3a", true, "Floor")  # wooden floor (short of the walls' outer face: in the same plane the two flickered)
		if float(p.get("step", 0.0)) <= 0.0:  # (a ramp or a landing reaches the floor by itself)
			var sill := ConvexPolygonShape3D.new()  # the doorstep is worn to a slope: ten centimetres straight up stopped whoever walked in
			var lip := size.z / 2.0 - 0.08
			sill.points = PackedVector3Array([Vector3(-0.78, 0.0, lip), Vector3(0.78, 0.0, lip), Vector3(-0.78, 0.1, lip), Vector3(0.78, 0.1, lip), Vector3(-0.78, 0.0, lip + 0.45), Vector3(0.78, 0.0, lip + 0.45)])
			var sill_ := CollisionShape3D.new()
			sill_.shape = sill
			body.add_child(sill_)
		_box(body, Vector3(DOOR.x, 0.1, WALL + 0.06), Vector3(0, 0.062, half.z - WALL / 2.0 + 0.03), "#6b5138", false, "Wood")  # the threshold
		var ramp_x := -half.x + WALL + RAMP_W / 2.0
		var well := WALL + RAMP_W + 0.1  # the stairwell: the strip along the left wall, open in every upper floor
		for f in range(1, floors):
			var below: Node3D = body if f == 1 else body.get_node("Storey%d" % (f - 1))
			_ramp(body, below, Vector3(ramp_x, FLOOR_H * (f - 1), half.z - WALL - 0.2), Vector3(ramp_x, FLOOR_H * f, -half.z + WALL + 0.2), RAMP_W, "#7a5a3a")
			var storey := Node3D.new()
			storey.name = "Storey%d" % f
			body.add_child(storey)
			var base := FLOOR_H * f
			var h := FLOOR_H if f < floors - 1 else size.y - base
			_box(storey, Vector3(size.x - well - 0.06, 0.2, size.z - 0.12), Vector3(well / 2.0 - 0.03, base - 0.1, 0), "#7a5a3a", true, "Floor", body)  # its floor
			_wall_box(storey, Vector3(size.x, h, WALL), Vector3(0, base + h / 2.0, -half.z + WALL / 2.0), body)
			_wall_box(storey, Vector3(size.x, h, WALL), Vector3(0, base + h / 2.0, half.z - WALL / 2.0), body)
			for side in [-1, 1]:
				_wall_box(storey, Vector3(WALL, h, size.z), Vector3(side * (half.x - WALL / 2.0), base + h / 2.0, 0), body)
				pass  # (the floors are marked by the stone band of facade.gd now)
		_shots = []
		if p.has("holes"):  # what fell out of the wall lies before it
			for b: AABB in _shot_boxes(p):
				var out := Vector3(signf(b.get_center().x) if b.size.x < b.size.z else 0.0, 0.0, signf(b.get_center().z) if b.size.x >= b.size.z else 0.0)
				_rubble(body, b.get_center() * Vector3(1, 0, 1) + out * 0.8, Vector2(1.6, 1.6), 4 if b.size.y < 1.5 else 11, p.color, false)
		var ground_panes: Array = []
		for f in floors:  # the walls you see: built piece by piece round their doors and windows (facade.gd)
			var holder: Node3D = body if f == 0 else body.get_node("Storey%d" % f)
			var arr: Dictionary = Facade.arrays(p, WALL, FLOOR_H, DOOR, f)
			if f == 0:
				ground_panes = arr.get("panes", [])
			var fm := ArrayMesh.new()
			var paint := HouseStyle.shutter_of(p)
			var mats := {"wall": _material(p.color, wall), "stone": _material("#9a9286", "Stone"), "wood": _material("#5c3a1e", "Wood"),
				"paint": _material(paint, "PaintedWood" if p.has("culture") else "Planks037A"), "glass": _real_glass(), "iron": _material("#2e2a26"),
				"canvas": PropMaker.material("canvas"), "stripe": PropMaker.material("stripe"), "room": _material(ROOMS[posmod(hash(String(p.get("name", ""))), ROOMS.size())], "Plaster")}
			var kept: Array = []  # what the house in one piece is made of (far_house.gd)
			for s: String in mats:
				if arr.has(s) and not (arr[s] as Array).is_empty():
					if s != "room" and s != "glass":
						kept.append([arr[s], mats[s]])
					fm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr[s])
					fm.surface_set_material(fm.get_surface_count() - 1, mats[s])
			for pane: Array in arr.get("panes", []):  # what glows at night behind each window (sky.gd)
				var nrm: Vector3 = pane[1]
				var sz := Vector3(float(pane[2]), float(pane[3]), 0.03) if absf(nrm.z) > 0.5 else Vector3(0.03, float(pane[3]), float(pane[2]))
				SkyView.pane(holder, sz * 0.95, pane[0], false, true)
			var fi := MeshInstance3D.new()
			fi.name = "Facade"
			_masonry_tag(fi, p, f, wall, mats["wall"])
			fi.mesh = fm
			fi.set_meta("parts", kept)
			holder.add_child(fi)
		var top := Node3D.new()  # the top ceiling + roof: hidden while you're inside (player.gd), so the camera sees in
		top.name = "Top"
		body.add_child(top)
		_box(top, Vector3(size.x - 0.12, 0.2, size.z - 0.12), Vector3(0, size.y - 0.1, 0), "#7a5a3a", false, "Floor")  # ceiling: looks only (a jump tops out ~3.1 m; storeys are 3.4)
		body.set_meta("half", half)
		body.set_meta("walls", "wood" if wall in ["Siding", "PaintedBoards", "GreyBoards", "PaintedPlanks", "TarredBoards", "Planks037A"] else ("thatch" if HouseStyle.roof_tex(p) == "Thatch" else "stone"))
		if p.type == "house":
			body.set_meta("panes", ground_panes)
		_furniture(body, half)
		var room_name := String(p.get("name", "House"))
		var room_kind := String(p.get("kind", ""))
		if rooms_later:  # furnished when you come near (world_gen._furnish)
			body.set_meta("room", func() -> void: SiteStyle.interior(self, body, half, room_name, ground_panes, room_kind))
		else:
			SiteStyle.interior(self, body, half, room_name, ground_panes, room_kind)
		if p.get("for_sale", false):
			var sign := _thing(body, "sign", Vector3(DOOR.x / 2.0 + 0.9, 0, half.z + 0.8), Vector3(0.9, 0.6, 0.1), "#d8c08a")
			sign.set_meta("island", p.get("island", ""))
			var label := Label3D.new()
			label.text = tr("FOR SALE")
			label.font_size = 40
			label.pixel_size = 0.005
			label.modulate = Color(0.25, 0.12, 0.05)
			label.position = Vector3(0, 0.3, 0.06)  # on the board
			sign.add_child(label)
	if p.type == "house":
		HouseStyle.dress(self, body, body.get_node("Top"), p)
		if p.has("culture") and body.has_meta("panes"):
			HouseStyle.Growth.dress(body, p, body.get_meta("half"), body.get_meta("panes"), p.culture, p.get("for_sale", false) or Facade.is_shop(p))
			body.remove_meta("panes")
		if p.has("wing"):
			_wing(body, p)
		if p.get("kind", "") == "marine":
			SiteStyle.marine(self, body, size)
		return
	if not StreetProps.stall_roof(body, String(p.get("name", "Stall")), size, Color(p.roof)):
		var roof := PrismMesh.new()
		roof.size = Vector3(size.x + 0.6, 0.6, size.z + 0.6)
		_mesh(body, roof, Vector3(0, size.y + 0.3, 0), p.roof, "Planks037A")
	SiteStyle.stall(self, body, size, String(p.get("name", "Stall")), str(p.get("trader", "")))
	_spot(body, "counter", Vector3(0, 0, -0.15), 0.0)  # whoever sells stands behind it
	for x: float in [-1.0, 0.1]:
		_spot(body, "stall", Vector3(x, 0, size.z / 2.0 + 1.25), PI)


## Phase 1.6 D6: a bed and a chest against the back wall (E uses them in YOUR house), a table if there's room.
func _furniture(house: Node3D, half: Vector3) -> void:
	var back := -half.z + WALL + 0.05
	var bed_x := -half.x + WALL + 0.55 if not house.has_node("Storey1") else 0.0  # the stairs run along the left wall
	_thing(house, "bed", Vector3(bed_x, 0.1, back + 1.0), Vector3(1.0, 0.5, 2.0), "#a03c3c")
	_thing(house, "chest", Vector3(half.x - WALL - 0.55, 0.1, back + 0.35), Vector3(0.9, 0.6, 0.6), "#6b4423")
	if half.x >= 3.0:
		if Props.has("table"):  # table, off the middle
			Props.put(house, "table", Vector3(half.x - WALL - 1.0, 0.1, 0.3), 0.0, true, 1.0)
		else:
			_box(house, Vector3(1.4, 0.8, 0.9), Vector3(half.x - WALL - 1.0, 0.5, 0.3), "#8a6a42", true)


## A solid piece of furniture you can use with E (src/view/errands.gd): bottom at `at`, its kind + house in meta.
func _thing(house: Node3D, kind: String, at: Vector3, size: Vector3, color: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = kind.capitalize()
	body.add_to_group("prop")  # furniture: walked round, never over
	house.add_child(body)
	body.position = at
	if kind == "chest" and Props.has("chest"):  # the real thing, as big as the box it was
		Props.put(body, "chest", Vector3.ZERO, 0.0, false, size.x / Props.size("chest").x)
		_shape(body, _box_shape(size), Vector3(0, size.y / 2.0, 0))
	elif kind == "bed":
		_bed(body, size)
	else:
		_box(body, size, Vector3(0, size.y / 2.0, 0), color, true, "Planks037A")
	if kind == "sign":
		_box(body, Vector3(0.1, 1.0, 0.1), Vector3(0, -0.2, 0), "#5c3a1e", false)
		body.position.y += 0.9
	body.add_to_group("interactable")
	body.set_meta("kind", kind)
	body.set_meta("house", house.name)
	return body


## A plank bed with a straw mattress, a linen sheet and a woollen blanket.
func _bed(body: Node3D, size: Vector3) -> void:
	for x: float in [-1.0, 1.0]:
		_box(body, Vector3(0.07, 0.26, size.z), Vector3(x * (size.x / 2.0 - 0.035), 0.28, 0), "#6b4423", false)
		for z: float in [-1.0, 1.0]:
			_box(body, Vector3(0.09, 0.62 if z < 0.0 else 0.46, 0.09), Vector3(x * (size.x / 2.0 - 0.045), 0.31 if z < 0.0 else 0.23, z * (size.z / 2.0 - 0.045)), "#6b4423", false)
	_box(body, Vector3(size.x, 0.34, 0.05), Vector3(0, 0.45, -size.z / 2.0 + 0.045), "#6b4423", false)
	_box(body, Vector3(size.x - 0.12, 0.17, size.z - 0.12), Vector3(0, 0.36, 0), "#c9bda3", false, "Canvas")
	_box(body, Vector3(size.x * 0.62, 0.10, 0.34), Vector3(0, 0.485, -size.z / 2.0 + 0.30), "#d5cebf", false, "Canvas")
	_box(body, Vector3(size.x - 0.06, 0.05, size.z * 0.62), Vector3(0, 0.46, size.z * 0.15), ["#7c3029", "#48607c", "#59603f", "#69665f"][posmod(hash(str(body.get_parent().name) + "blanket"), 4)], false, "Canvas")
	_shape(body, _box_shape(size), Vector3(0, size.y / 2.0, 0))


## Phase 1.6 D5: the town notice board. src/view/errands.gd writes the poster (WANTED, or nothing posted).
func _board(p: Dictionary) -> void:
	var body := _body(p.name, Vector3(p.pos[0], p.get("y", 0.0), p.pos[1]), deg_to_rad(p.get("rot", 0)))
	body.add_to_group("building")
	for side in [-1, 1]:
		_box(body, Vector3(0.15, 2.2, 0.15), Vector3(side * 0.9, 1.1, 0), "#5c3a1e", true)
	_box(body, Vector3(2.0, 1.2, 0.1), Vector3(0, 1.5, 0), "#c8b48a", true)
	StreetProps.board_top(body, p.name)
	var label := Label3D.new()
	label.name = "Poster"
	label.font_size = 64
	label.pixel_size = 0.0024
	label.width = 760.0  # (within the board: names ran out over its sides)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.line_spacing = -8.0
	label.font = preload("res://assets/fonts/CrimsonPro.ttf")
	label.outline_size = 0
	label.position = Vector3(0, 1.5, 0.07)
	label.text = "NOTICES"
	body.add_child(label)
	body.add_to_group("poster")
	body.set_meta("island", p.get("island", ""))
	body.add_to_group("interactable")  # E: read the notices (wanted posters, the order's news: src/view/errands.gd)
	body.set_meta("kind", "notice")
	for x: float in [-0.55, 0.45]:
		_spot(body, "board", Vector3(x, 0.0, 1.25), PI)


static func half_size(size: Vector3) -> Vector3:
	return size / 2.0


## What is left of a tower (or a fountain): its foot, and its stones round it.
func _felled_tower(p: Dictionary) -> void:
	var body := _body(p.name, Vector3(p.pos[0], p.get("y", 0.0), p.pos[1]), 0.0)
	body.add_to_group("building")
	var well := String(p.name).begins_with("GenWell")
	var r := 1.3 if well else float(p.radius)
	var foot := CylinderMesh.new()
	foot.top_radius = r * 0.92
	foot.bottom_radius = r
	foot.height = 0.4 if well else minf(float(p.height) * 0.22, 2.4)
	_mesh(body, foot, Vector3(0, foot.height / 2.0, 0), str(p.get("color", "#8d8576")), "Rock058")
	var col := CylinderShape3D.new()
	col.radius = r
	col.height = foot.height
	_shape(body, col, Vector3(0, foot.height / 2.0, 0))
	_rubble(body, Vector3.ZERO, Vector2.ONE * r * 3.4, 12 if well else 22, "#8d8576")


func _tower(p: Dictionary) -> void:
	var body := _body(p.name, Vector3(p.pos[0], p.get("y", 0.0), p.pos[1]), 0.0)
	body.add_to_group("building")
	if String(p.name).begins_with("GenWell"):  # the square's fountain, built in code (art pass 2026-12-14)
		var reach := SiteStyle.fountain(body, StreetProps.fountain_kind(p.name, int(p.get("houses", 30)), str(p.get("culture", ""))), StreetProps.town_of(p.name))
		for k in 4:
			var a := PI / 8.0 + float(k) * TAU / 4.0
			_spot(body, "well", Vector3(sin(a), 0, cos(a)) * reach, a + PI)
		return
	var cyl := CylinderMesh.new()
	cyl.top_radius = p.radius * 0.8
	cyl.bottom_radius = p.radius
	cyl.height = p.height
	_mesh(body, cyl, Vector3(0, p.height / 2.0, 0), p.color, "Rock058")
	var taper := ConvexPolygonShape3D.new()  # as it is drawn: narrower at the top (the straight drum stood 1 m out in the air up there)
	var ring := PackedVector3Array()
	for k in 24:
		var a := TAU * k / 24.0
		ring.append(Vector3(cos(a), 0, sin(a)) * float(p.radius))
		ring.append(Vector3(cos(a) * float(p.radius) * 0.8, p.height, sin(a) * float(p.radius) * 0.8))
	taper.points = ring
	_shape(body, taper, Vector3.ZERO)
	var foot := CylinderShape3D.new()
	foot.radius = float(p.radius) * 1.1
	foot.height = 1.0
	_shape(body, foot, Vector3(0, 0.5, 0))
	var gallery := CylinderShape3D.new()
	gallery.radius = float(p.radius) * 1.05
	gallery.height = 0.5
	_shape(body, gallery, Vector3(0, float(p.height) - 0.6, 0))
	var top := CylinderMesh.new()
	top.top_radius = 0.1
	top.bottom_radius = p.radius
	top.height = 1.5
	_mesh(body, top, Vector3(0, p.height + 0.75, 0), p.roof, "Planks037A")
	SiteStyle.tower(self, body, float(p.radius), float(p.height))


func _dock(p: Dictionary) -> void:
	var a := Vector3(p.from[0], 0, p.from[1])
	var b := Vector3(p.to[0], 0, p.to[1])
	var length := a.distance_to(b)
	var mid := (a + b) / 2.0
	var body := _body(p.name, mid, atan2(b.x - a.x, b.z - a.z))
	body.add_to_group("dock")  # boats moor here (player.gd)
	body.add_to_group("walkable")  # people walk on it (character._is_blocked)
	if str(p.name).begins_with("Gen") or str(p.name).begins_with("Start"):
		_boat_sign(body, float(p.width), length)
	body.set_meta("from", a)
	body.set_meta("to", b)
	body.set_meta("width", float(p.width))
	body.set_meta("long", length)
	var stands := _stretches(p, length)
	for s: Array in stands:
		_box(body, Vector3(p.width, 0.3, s[1]), Vector3(0, DOCK_TOP - 0.15, s[0]), "#6e4a2a", true, "Planks037A")  # (2026-12-16: was an untextured orange slab)
	_pole(body, Vector3(-p.width / 2.0 + 0.2, DOCK_TOP, -length / 2.0 + 0.6), 7.0, "")  # whose harbour this is (world_gen flies the flag)
	for k in 3:  # harbour clutter at the land end (data/assets.json "deco_dock"; none if no pack)
		if posmod(hash([p.name, k]), 3) != 0:
			Assets.place(body, "deco_dock", hash([p.name, k, 1]), Vector3(p.width / 2.0 - 0.35, DOCK_TOP, -length / 2.0 + 1.5 + k * 1.4), hash([p.name, k, 2]) % 360 * 0.0174)  # along one edge: the walkway stays clear
	_spot(body, "sea", Vector3(-0.5, DOCK_TOP, length / 2.0 - 0.7), 0.0)
	for k in 3:  # along the side away from the clutter: a rod over the edge, or just the view
		_spot(body, "fish" if k < 2 else "sea", Vector3(-p.width / 2.0 + 0.35, DOCK_TOP, length * (0.42 - 0.17 * k)), -PI / 2.0)
	for i in range(0, int(length) + 1, 3):  # posts down into the sea, as solid as they look
		for side in [-1, 1]:
			var post := CylinderMesh.new()
			post.top_radius = 0.15
			post.bottom_radius = 0.15
			post.height = 1.6
			var foot := Vector3(side * (p.width / 2.0 - 0.2), -0.8, -length / 2.0 + i)
			_mesh(body, post, foot, "#5c3a1e")
			var stick := CylinderShape3D.new()
			stick.radius = 0.15
			stick.height = 1.3
			_shape(body, stick, foot + Vector3(0, 0.0, 0))


## A bench with two places to sit (src/view/pastime.gd). No collider: people walk up to it and sit.
func _bench(p: Dictionary) -> void:
	var body := _body(p.name, Vector3(p.pos[0], float(p.get("y", 0.0)), p.pos[1]), deg_to_rad(float(p.get("rot", 0.0))))
	var other := StreetProps.bench(body, p.name)  # (other towns, other benches)
	for z: float in [] if other else [-0.155, 0.0, 0.155]:  # three boards to sit on, two across the back
		_box(body, Vector3(1.9, 0.045, 0.145), Vector3(0, 0.478, z), "#8b6a45", false, "Planks037A")
	for y: float in [] if other else [0.70, 0.90]:
		_box(body, Vector3(1.9, 0.13, 0.035), Vector3(0, y, -0.215), "#8b6a45", false, "Planks037A")
	for x: float in [] if other else [-0.8, 0.8]:
		for z: float in [-0.19, 0.17]:
			_box(body, Vector3(0.08, 0.46, 0.08), Vector3(x, 0.23, z), "#5c4430", false, "Wood")
		_box(body, Vector3(0.07, 0.07, 0.4), Vector3(x, 0.42, -0.01), "#5c4430", false, "Wood")
		_box(body, Vector3(0.07, 0.52, 0.06), Vector3(x, 0.74, -0.25), "#5c4430", false, "Wood")
	if not other:
		_box(body, Vector3(1.6, 0.06, 0.05), Vector3(0, 0.16, -0.01), "#5c4430", false, "Wood")
	if other:  # as it is drawn, back and all
		preload("res://src/view/assets.gd").fit_collision(body, body.get_child(body.get_child_count() - 1))
	else:
		_shape(body, _box_shape(Vector3(1.9, 0.5, 0.1)), Vector3(0, 0.72, -0.235))
	var low := _box_shape(Vector3(1.9, 0.5, 0.46))
	_shape(body, low, Vector3(0, 0.25, 0))
	body.add_to_group("prop")
	for x: float in [-0.45, 0.45]:
		_spot(body, "seat", Vector3(x, 0.0, 0.0), 0.0)


## A place where people do something (src/view/pastime.gd): `use` = seat, rail, sea, fish, stall, counter, board, well.
## They stand (or sit) at `at`, looking along the body's +z turned by `turn`.
func _spot(body: Node3D, use: String, at: Vector3, turn: float) -> void:
	var spot := Node3D.new()
	spot.name = "Spot"
	spot.position = at
	spot.rotation.y = turn + PI  # (the game looks along -z)
	spot.set_meta("use", use)
	spot.add_to_group("spot")
	body.add_child(spot, true)


## Every dock of the world sells boats: a sign at the land end (E = errands.boatshop).
func _boat_sign(body: Node3D, width: float, length: float) -> void:
	var sign := Node3D.new()
	sign.name = "BoatSign"
	sign.position = Vector3(-width / 2.0 + 0.15, DOCK_TOP, -length / 2.0 + 3.0)
	body.add_child(sign)
	sign.add_to_group("interactable")
	sign.set_meta("kind", "boatshop")
	sign.set_meta("dock", String(body.name))
	_box(sign, Vector3(0.1, 1.2, 0.1), Vector3(0, 0.6, 0), "#5c3a1e", false)
	_shape(body, _box_shape(Vector3(0.12, 1.75, 0.9)), sign.position + Vector3(0, 0.87, 0))
	var board := MeshInstance3D.new()
	board.name = "Board"
	var slab := BoxMesh.new()
	slab.size = Vector3(0.08, 0.5, 1.1)
	board.mesh = slab
	board.material_override = _material("#c9a56a", "")
	board.position = Vector3(0, 1.45, 0)
	sign.add_child(board)
	var text := Label3D.new()
	text.text = "BOATS\nFOR SALE"
	text.font_size = 48
	text.pixel_size = 0.0035
	text.modulate = Color("#2a1a0c")
	text.outline_size = 0
	text.position = Vector3(0.05, 1.45, 0)
	text.rotation.y = PI / 2.0
	text.visibility_range_end = 60.0
	sign.add_child(text)


## A street's bridge over a river in a town (worldgen._river_through): a plank deck level with the street (its ends rest
## on the ground: you walk straight on), railings both sides, posts down into the water.
func _bridge(p: Dictionary) -> void:
	var a := Vector3(p.from[0], p.y, p.from[1])
	var b := Vector3(p.to[0], p.y, p.to[1])
	var length := a.distance_to(b)
	var w := float(p.width)
	var body := _body(p.name, (a + b) / 2.0, atan2(b.x - a.x, b.z - a.z))
	body.add_to_group("walkable")  # people walk over it (character._is_blocked)
	body.set_meta("long", length)
	for s: Array in _stretches(p, length):
		_box(body, Vector3(w, 0.3, s[1]), Vector3(0, -0.12, s[0]), "#8b5a2b", true, "Planks037A")
	for side in [-1.0, 1.0]:
		for s: Array in _stretches(p, length):
			var long: float = float(s[1]) - (1.0 if s[1] == length else 0.5)
			_box(body, Vector3(0.15, 1.0, long), Vector3(side * (w / 2.0 - 0.08), 0.5, s[0]), "#6b4423", true, "Planks037A")
		for k in range(1, int(length / 4.0)):
			var post := CylinderMesh.new()
			post.top_radius = 0.18
			post.bottom_radius = 0.18
			post.height = 3.5
			_mesh(body, post, Vector3(side * (w / 2.0 - 0.3), -1.9, -length / 2.0 + k * 4.0), "#5c3a1e")
			var stick := CylinderShape3D.new()
			stick.radius = 0.18
			stick.height = 3.2
			_shape(body, stick, Vector3(side * (w / 2.0 - 0.3), -1.9, -length / 2.0 + k * 4.0))
	if p.get("street", "") != "":
		body.set_meta("street", p.street)
	for side: float in [-1.0, 1.0]:  # lean on the railing, look down at the water
		for k in range(1, maxi(int((length - 1.0) / 2.4), 1) + 1):
			_spot(body, "rail", Vector3(side * (w / 2.0 - 0.46), 0.03, -length / 2.0 + 0.5 + (length - 1.0) * (k - 0.5) / maxi(int((length - 1.0) / 2.4), 1)), side * PI / 2.0)


func _tree(p: Dictionary) -> void:
	var body := _body("Tree", Vector3(p.pos[0], p.get("y", 0.0) - 0.2, p.pos[1]), 0.0)  # a bit sunk: slopes leave no gap
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.25
	trunk.bottom_radius = 0.35
	trunk.height = 2.5
	_mesh(body, trunk, Vector3(0, 1.25, 0), "#6b4423")
	var shape := CylinderShape3D.new()
	shape.radius = 0.35
	shape.height = 2.5
	_shape(body, shape, Vector3(0, 1.25, 0))
	var crown := SphereMesh.new()
	crown.radius = 1.6
	crown.height = 2.8
	_mesh(body, crown, Vector3(0, 3.4, 0), "#2f7d32")
	preload("res://src/view/assets.gd").dress(body, "tree", hash(p.pos))  # a real tree model if a pack gives one


func _path(p: Dictionary) -> void:
	var a := Vector3(p.from[0], p.get("y", 0.0), p.from[1])
	var b := Vector3(p.to[0], p.get("y2", p.get("y", 0.0)), p.to[1])  # y2: on a hill the street slopes
	var node := Node3D.new()
	node.name = "Path"
	_put(node)
	node.position = (a + b) / 2.0
	node.rotation.y = atan2(b.x - a.x, b.z - a.z)
	node.rotation.x = -atan2(b.y - a.y, Vector2(b.x - a.x, b.z - a.z).length())
	if p.has("town"):
		pass  # a town street is painted on the terrain itself now (terrain_view.set_streets + terrain.gdshader)
	else:  # (any other path stays a flat object)
		var plane := PlaneMesh.new()
		plane.size = Vector2(p.width, a.distance_to(b))
		_mesh(node, plane, Vector3(0, 0.05, 0), p.get("color", "#a8865a"), "Ground054")
	if p.has("street"):
		node.name = p.name
		node.set_meta("street", p.street)


## A street's name on a post at its start (src/sim/town_plan.gd).
func _sign(p: Dictionary) -> void:
	var node := _body(p.name, Vector3(p.pos[0], p.get("y", 0.0), p.pos[1]), deg_to_rad(p.get("rot", 0.0)))
	node.add_to_group("prop")
	_box(node, Vector3(0.12, 2.6, 0.12), Vector3(0, 1.3, 0), "#5c3a1e", true)
	_box(node, Vector3(String(p.text).length() * 0.09 + 0.4, 0.36, 0.06), Vector3(0, 2.35, 0), "#d8c08a", false, "Planks037A")  # as wide as the name
	var label := Label3D.new()
	label.text = p.text
	label.font_size = 48
	label.pixel_size = 0.003
	label.modulate = Color(0.22, 0.12, 0.05)
	label.outline_size = 0
	label.position = Vector3(0, 2.35, 0.04)
	node.add_child(label)


## A stretch of town wall (src/sim/town_plan.gd): solid stone, sunk 2 m so it meets sloping ground.
func _wall(p: Dictionary) -> void:
	var a := Vector2(p.from[0], p.from[1])
	var b := Vector2(p.to[0], p.to[1])
	var mid := (a + b) / 2.0
	var body := _body(p.name, Vector3(mid.x, p.y, mid.y), atan2(b.x - a.x, b.y - a.y))
	body.add_to_group("building")
	var h: float = float(p.height) + 2.0
	var length := a.distance_to(b)
	body.set_meta("long", length)
	var stands := _stretches(p, length)
	for s: Array in stands:
		_box(body, Vector3(p.thick, h, s[1]), Vector3(0, h / 2.0 - 2.0, s[0]), p.color, true, "Rock058")
		_box(body, Vector3(float(p.thick) + 0.3, 0.4, s[1]), Vector3(0, h - 2.0 + 0.2, s[0]), p.color, false, "Rock058")  # the parapet
		SiteStyle.wall(self, body, s[1], float(p.height), float(p.thick), s[0])
	for k: int in broken.get(str(p.name), {}).get("gaps", []):  # a breach: a low sill of broken stone you can climb over
		var z := minf(k * 4.0 + 2.0, length) - length / 2.0
		_box(body, Vector3(p.thick, 2.45, 4.0), Vector3(0, -0.8, z), p.color, true, "Rubble")
		_rubble(body, Vector3(0, 0.2, z), Vector2(float(p.thick) + 3.5, 4.4), 14, p.color)


## A flagpole (ADR-005 sites, docks): world_gen hangs the right flag on it (its `flag_key` meta, else the island's ruler).
func _flag(p: Dictionary) -> void:
	var body := _body(p.name, Vector3(p.pos[0], p.y, p.pos[1]), 0.0)
	var h: float = p.height
	_pole(body, Vector3.ZERO, h, String(p.get("key", "")))
	var shape := CylinderShape3D.new()
	shape.radius = 0.2
	shape.height = h
	_shape(body, shape, Vector3(0, h / 2.0, 0))


## The pole alone (looks only; group "flagpole", meta "top" = its height, "flag_key" = whose flag, "" = the island ruler's).
func _pole(parent: Node3D, at: Vector3, h: float, key: String) -> Node3D:
	var pole := CylinderMesh.new()
	pole.top_radius = 0.08
	pole.bottom_radius = 0.14
	pole.height = h
	var holder := Node3D.new()
	holder.name = "Flagpole"
	holder.position = at
	holder.add_to_group("flagpole")
	holder.set_meta("top", h)
	holder.set_meta("flag_key", key)
	parent.add_child(holder)
	_mesh(holder, pole, Vector3(0, h / 2.0, 0), "#e8e8e8")
	if parent is CollisionObject3D:
		var stick := CylinderShape3D.new()
		stick.radius = 0.13
		stick.height = h
		_shape(parent, stick, at + Vector3(0, h / 2.0, 0))
	return holder


## A gun on a battery or a sea wall, facing the sea (data/assets.json "cannon"; a box barrel without a pack).
func _cannon(p: Dictionary) -> void:
	var body := _body(p.name, Vector3(p.pos[0], p.y, p.pos[1]), deg_to_rad(p.get("rot", 0.0)))
	body.add_to_group("building")
	var model: Node3D = Assets.dress(body, "cannon", hash(p.name))
	if model:
		Assets.fit_collision(body, model)  # what you see is what stops you
	else:
		_box(body, Vector3(0.5, 0.5, 2.2), Vector3(0, 0.7, 0.4), "#2a2a2a", false)
		_shape(body, _box_shape(Vector3(1.2, 1.2, 2.2)), Vector3(0, 0.6, 0.2))
	body.add_to_group("interactable")  # E: man it (src/view/player/land_gun.gd)
	body.set_meta("kind", "cannon")


func _box_shape(size: Vector3) -> BoxShape3D:
	var b := BoxShape3D.new()
	b.size = size
	return b


## A shipyard (ADR-005): a slipway running into the sea with the ship being built on it (src/view/shipyard.gd grows
## its ribs and planks as the work goes on), and a sign: E to deal with the shipwright.
func _shipyard(p: Dictionary) -> void:
	var yard: Node3D = preload("res://src/view/shipyard.gd").new()
	yard.name = p.name
	yard.length = float(p.get("length", 26.0))
	yard.island = int(p.get("island", -1))
	_put(yard)
	yard.position = Vector3(p.pos[0], p.y, p.pos[1])
	SiteStyle.yard(self, yard)
	yard.rotation.y = deg_to_rad(p.get("rot", 0.0))


## A walkable ramp (stairs) from `low` to `high` (body-local), `w` wide: its top surface runs exactly between them.
## The collider goes on `body`, the mesh under `vis` (an upper storey's node, so it hides with it).
func _ramp(body: Node3D, vis: Node3D, low: Vector3, high: Vector3, w: float, color: String) -> void:
	var along := high - low
	var xf := Transform3D(Basis.looking_at(along, Vector3.UP), (low + high) / 2.0)
	xf = xf.translated_local(Vector3(0, -0.1, 0))  # half its 0.2 thickness down: the top surface is the walk
	var mesh := BoxMesh.new()
	mesh.size = Vector3(w, 0.2, along.length())
	var mi := MeshInstance3D.new()
	mi.mesh = _share(mesh)
	mi.material_override = _material(color, "Planks037A")
	mi.transform = xf
	vis.add_child(mi)
	var shape := BoxShape3D.new()
	shape.size = mesh.size
	var col := CollisionShape3D.new()
	col.shape = _share(shape)
	col.transform = xf
	body.add_child(col)


func _body(node_name: String, where: Vector3, yaw: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	_put(body)
	body.position = where
	body.rotation.y = yaw
	return body


## shape_parent: where the collider goes when `parent` isn't the body (an upper storey's node: colliders must be
## the body's own children; the storey node has no offset of its own).
func _box(parent: Node3D, size: Vector3, offset: Vector3, color: String, solid: bool, tex := "", shape_parent: Node3D = null) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_mesh(parent, mesh, offset, color, tex)
	if solid:
		var shape := BoxShape3D.new()
		shape.size = size
		_shape(shape_parent if shape_parent else parent, shape, offset)


func _shape(parent: Node3D, shape: Shape3D, offset: Vector3) -> void:
	var col := CollisionShape3D.new()
	col.shape = _share(shape)
	col.position = offset
	parent.add_child(col)


func _mesh(parent: Node3D, mesh: Mesh, offset: Vector3, color: String, tex := "") -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _share(mesh)
	mi.position = offset
	var lying := false
	if mesh is BoxMesh:  # a beam or a plank on its side: longer along than up
		var sz: Vector3 = (mesh as BoxMesh).size
		lying = maxf(sz.x, sz.z) > sz.y * 1.6 and minf(sz.x, sz.z) < maxf(sz.x, sz.z) * 0.55 and sz.z <= sz.x
		if sz.z > sz.x and sz.y < sz.z * 0.4:  # (seen from above a plank running along z has its grain the right way already)
			lying = sz.y > sz.x * 0.8
	mi.material_override = _material(color, tex, lying)
	parent.add_child(mi)


static var _merged := {}  ## [material, shadows, parts] -> one mesh: identical houses share it


## One draw call per material per node instead of one per plank: a town was thousands of boxes. Only the plain
## unnamed pieces; anything with a name, a group (lamps), children or hidden stays as it was.
const DETAIL_SIZE := 1.3  ## metres: a plain box smaller than this is detail (world_gen draws it only near)


func merge_boxes(node: Node) -> void:
	var batches := {}
	for c: Node in node.get_children():
		var m := c as MeshInstance3D
		if m and m.visible and m.material_override and m.get_child_count() == 0 and m.get_groups().is_empty() \
				and str(m.name).begins_with("@") and m.mesh.get_surface_count() == 1:
			var box := m.mesh.get_aabb().size
			var fine := maxf(box.x, maxf(box.y, box.z)) < DETAIL_SIZE  # trim, shutters, jars: batched apart so they can stop early
			batches.get_or_add([m.material_override, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if fine else m.cast_shadow, fine], []).append(m)
		else:
			merge_boxes(c)
	for key: Array in batches:
		var parts: Array = batches[key]
		if parts.size() < 2:
			if key[2]:
				(parts[0] as MeshInstance3D).set_meta("fine", true)
				(parts[0] as MeshInstance3D).cast_shadow = key[1]
			continue
		var id: Array = key + parts.map(func(m: MeshInstance3D) -> Array: return [m.mesh, m.transform])
		if not _merged.has(id):
			_merged[id] = _joined(parts)
		var one := MeshInstance3D.new()
		one.mesh = _merged[id]
		one.material_override = key[0]
		one.cast_shadow = key[1]
		if key[2]:
			one.set_meta("fine", true)
		node.add_child(one)
		for m: MeshInstance3D in parts:
			node.remove_child(m)
			m.free()


## The parts as one surface. (Each shared primitive is asked for its triangles once: SurfaceTool.append_from
## read it again for every part, a good share of the time a town took to build.)
static var _arrays := {}  ## mesh -> its surface arrays


static func _joined(parts: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	for m: MeshInstance3D in parts:
		if not _arrays.has(m.mesh):
			_arrays[m.mesh] = preload("res://src/view/mesh_arrays.gd").of(m.mesh)
		var a: Array = _arrays[m.mesh]
		var base := verts.size()
		verts.append_array(m.transform * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		normals.append_array(Transform3D(m.transform.basis.orthonormalized(), Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		uvs.append_array(a[Mesh.ARRAY_TEX_UV])
		var from: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var n := index.size()
		index.resize(n + from.size())
		for i in from.size():
			index[n + i] = base + from[i]
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_TEX_UV] = uvs
	out[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	_arrays[mesh] = out  # (far_house.gd reads them again)
	return mesh


## The one shared copy of a primitive mesh or shape with these exact settings (anything else is kept as it is).
func _share(res: Resource) -> Resource:
	var key: Variant = null
	if res is BoxMesh:
		key = ["box", res.size, res.subdivide_width, res.subdivide_height, res.subdivide_depth, res.material]
	elif res is CylinderMesh:
		key = ["cyl", res.top_radius, res.bottom_radius, res.height, res.radial_segments, res.rings, res.cap_top, res.cap_bottom, res.material]
	elif res is SphereMesh:
		key = ["sph", res.radius, res.height, res.radial_segments, res.rings, res.is_hemisphere, res.material]
	elif res is PrismMesh:
		key = ["prism", res.left_to_right, res.size, res.material]
	elif res is PlaneMesh:
		key = ["plane", res.size, res.orientation, res.center_offset, res.subdivide_width, res.subdivide_depth, res.material]
	elif res is BoxShape3D:
		key = ["boxs", res.size, res.margin]
	elif res is CylinderShape3D:
		key = ["cyls", res.radius, res.height, res.margin]
	if key == null or (res is PrimitiveMesh and (res.flip_faces or res.add_uv2)):
		return res
	if not _shared.has(key):
		_shared[key] = res
	return _shared[key]


const Facade := preload("res://src/view/facade.gd")
const PropMaker := preload("res://src/view/prop_maker.gd")
const Props := preload("res://src/view/props.gd")
const PROP_SHADER := preload("res://src/view/prop.gdshader")
## Wood browns (docks, floors, posts, trunks) get planks unless a texture is named.
const WOOD := ["#7a5a3a", "#8a6a42", "#5c3a1e", "#8b5a2b", "#6b4423"]
## Texture name -> [surface layer (tools/surfaces.json "surface"), metres one picture covers, how much the colour tints it,
## roof mapping on slopes] (art pass, 2026-12-14: real PBR sets instead of colour-only pictures).
const TEX := {
	"Plaster007": [0, 2.8, 0.9, 0], "Plaster": [0, 2.8, 0.9, 0], "PaintedPlaster": [1, 3.2, 0.75, 0], "Brick": [2, 2.25, 0.25, 0],
	"Rock058": [13, 2.6, 0.35, 0], "Stone": [3, 2.4, 0.5, 0], "Tiles": [4, 5.98, 0.45, 1, 1.256], "Slate": [5, 3.74, 0.4, 1], "Siding": [6, 1.95, 0.35, 0],
	"Planks037A": [7, 1.35, 0.3, 1], "Wood": [8, 1.5, 0.3, 0], "Ground054": [11, 2.5, 0.3, 0], "Cobbles": [11, 2.5, 0.3, 0],
	"Thatch": [12, 1.7, 0.4, 1], "Rubble": [13, 2.6, 0.35, 0], "Ashlar": [14, 2.3, 0.35, 0], "DarkRubble": [15, 2.4, 0.45, 0], "Shingles": [16, 2.6, 0.45, 1], "Floor": [17, 2.0, 0.15, 0], "Canvas": [18, 0.6, 0.85, 0],
	# (2026-12-29) more to build with
	"OldBrick": [19, 2.2, 0.2, 0], "WarmBlocks": [20, 2.6, 0.3, 0], "OffBrick": [21, 3.0, 0.45, 0], "Layered": [22, 2.4, 0.3, 0], "GreyBoards": [23, 1.7, 0.3, 0], "PaintedPlanks": [24, 1.9, 0.35, 0],
	"MossyTiles": [25, 3.0, 0.3, 1], "YellowBrick": [26, 2.2, 0.2, 0], "TarredBoards": [27, 1.7, 0.25, 0], "BoardRoof": [27, 1.7, 0.25, 1], "Coral": [28, 2.6, 0.45, 0], "Terracotta": [29, 1.6, 0.25, 0],
	"Studded": [30, 1.3, 0.2, 0], "Turf": [31, 2.4, 0.0, 1], "EarthPlaster": [32, 3.0, 0.6, 0], "PaintedBoards": [6, 1.95, 0.85, 0], "PaintedWood": [7, 1.35, 0.85, 1],
}
## Limewash inside the houses.
const ROOMS := ["#c9bfab", "#c4b596", "#bdb6a6", "#c2ad8e", "#b9b9a6"]
## Beams and planks lying down: the grain runs along them (the pictures' grain stands upright).
const GRAINED := ["Wood", "Planks037A"]
static var _surface_albedo: TextureLayered
static var _surface_nrao: TextureLayered


func _material(color: String, tex := "", lying := false, uv_unit := Vector2.ZERO) -> ShaderMaterial:
	if tex == "" and color in WOOD:
		tex = "Wood"
	lying = lying and tex in GRAINED
	var key := color + tex + ("~" if lying else "") + ("uv" if uv_unit != Vector2.ZERO else "")
	if not _materials.has(key):
		var m := ShaderMaterial.new()  # prop.gdshader: matte, two-scale triplanar, ambient, wet in rain
		m.shader = PROP_SHADER
		var washed := Color(color)
		if tex in ["PaintedWood", "PaintedBoards"]:  # (paint covers the dark wood under it)
			washed = Color(minf(washed.r * 1.5, 1.0), minf(washed.g * 1.5, 1.0), minf(washed.b * 1.5, 1.0))
		m.set_shader_parameter("tint", washed)
		if tex != "" and TEX.has(tex):
			if _surface_albedo == null:
				_surface_albedo = load("res://assets/textures/baked/surface_albedo.webp")
				_surface_nrao = load("res://assets/textures/baked/surface_nrao.webp")
			var t: Array = TEX[tex]
			m.set_shader_parameter("albedo_tex", _surface_albedo)
			m.set_shader_parameter("nrao_tex", _surface_nrao)
			m.set_shader_parameter("layer", float(t[0]))
			m.set_shader_parameter("span", float(t[1]))
			m.set_shader_parameter("tint_amount", 0.15 if color in WOOD else float(t[2]))  # (wood keeps the picture's own brown)
			m.set_shader_parameter("roofing", float(t[3]))
			m.set_shader_parameter("squash", float(t[4]) if t.size() > 4 else 1.0)
			m.set_shader_parameter("lying", 1.0 if lying else 0.0)
			m.set_shader_parameter("uv_unit", uv_unit)
		elif tex == "Glass":
			m.set_shader_parameter("gloss", 1.0)
		if color == "#2e2a26":  # the dark iron of straps, hinges and handles
			m.set_shader_parameter("metal", 0.85)
		_materials[key] = m
	return _materials[key]


## A wall you bump into but don't see (its look is facade.gd's, with real holes for the windows).
func _wall_box(parent: Node3D, size: Vector3, offset: Vector3, shape_parent: Node3D = null) -> void:
	var left: Array = [AABB(offset - size / 2.0, size)]
	for cut: AABB in _shots:  # (what a ball went through is open for you too)
		var next: Array = []
		for b: AABB in left:
			next.append_array(_minus(b, cut))
		left = next
	for b: AABB in left:
		var shape := BoxShape3D.new()
		shape.size = b.size
		_shape(shape_parent if shape_parent else parent, shape, b.get_center())


var _shots: Array = []  ## AABBs: holes in the walls of the house being built


## A box with another cut out of it, as up to six boxes.
static func _minus(b: AABB, cut: AABB) -> Array:
	var c := b.intersection(cut)
	if not b.intersects(cut) or c.size.x < 0.02 or c.size.y < 0.02 or c.size.z < 0.02:
		return [b]
	var out: Array = []
	for box: AABB in [AABB(b.position, Vector3(b.size.x, c.position.y - b.position.y, b.size.z)), AABB(Vector3(b.position.x, c.end.y, b.position.z), Vector3(b.size.x, b.end.y - c.end.y, b.size.z)),
			AABB(Vector3(b.position.x, c.position.y, b.position.z), Vector3(c.position.x - b.position.x, c.size.y, b.size.z)), AABB(Vector3(c.end.x, c.position.y, b.position.z), Vector3(b.end.x - c.end.x, c.size.y, b.size.z)),
			AABB(Vector3(c.position.x, c.position.y, b.position.z), Vector3(c.size.x, c.size.y, c.position.z - b.position.z)), AABB(Vector3(c.position.x, c.position.y, c.end.z), Vector3(c.size.x, c.size.y, b.end.z - c.end.z))]:
		if box.size.x > 0.02 and box.size.y > 0.02 and box.size.z > 0.02:
			out.append(box)
	return out


## The holes of a shot house as boxes through its walls (facade.gd cuts the same places out of what you see).
static func _shot_boxes(p: Dictionary) -> Array:
	var half := Vector3(p.size[0], p.size[1], p.size[2]) / 2.0
	var out: Array = []
	for h: Array in p.get("holes", []):
		var r := float(h[3])
		var u := float(h[1])
		var mid := [Vector3(u, h[2], half.z), Vector3(-u, h[2], -half.z), Vector3(half.x, h[2], -u), Vector3(-half.x, h[2], u)][int(h[0])] as Vector3
		var wide := Vector3(r * 0.85, r * 0.75, 0.6) if int(h[0]) < 2 else Vector3(0.6, r * 0.75, r * 0.85)
		out.append(AABB(mid - wide, wide * 2.0))
	return out


## A house's wing (town_plan._wing): a lower, closed block joined to it, walls from the facade kit (no door), a roof
## along its long side, a stone foot down into the ground, its own hitbox and shadow. You can't go in (no door).
static func _wing_walls(p: Dictionary) -> Dictionary:
	var s: Array = p.wing.size
	return {"name": String(p.name) + "_wing", "size": [float(s[0]), float(s[1]), float(s[2])], "floors": int(p.wing.get("floors", 1)), "roof_style": p.get("roof_style", "pitched"), "nodoor": true, "kind": p.get("kind", "house"), "of": String(p.name)}


## Works a house's walls out ahead (they stay in building_cache.gd): two thirds of what a house costs. For worker threads.
static func walls_ahead(p: Dictionary) -> void:
	for f in int(p.get("floors", 1)):
		Facade.arrays(p, WALL, FLOOR_H, DOOR, f)
	if p.has("wing"):
		for f in int(p.wing.get("floors", 1)):
			Facade.arrays(_wing_walls(p), WALL, FLOOR_H, DOOR, f)


static var _unit_box: BoxMesh


## One metre each way, for the shadow boxes: stretched by their nodes they are one mesh, so the shadow map draws them together.
static func unit_box() -> BoxMesh:
	if _unit_box == null:
		_unit_box = BoxMesh.new()  # (a cube of 1 m unless told otherwise)
	return _unit_box


func _wing(body: Node3D, p: Dictionary) -> void:
	var ws := Vector3(p.wing.size[0], p.wing.size[1], p.wing.size[2])
	var off := Vector3(p.wing.off[0], 0.0, p.wing.off[1])
	var fl := int(p.wing.get("floors", 1))
	var holder := Node3D.new()
	holder.name = "Wing"
	holder.position = off
	body.add_child(holder)
	var wall := HouseStyle.wall_tex(p)
	var wp := _wing_walls(p)
	var paint := HouseStyle.shutter_of(p)
	var mats := {"wall": _material(p.color, wall), "stone": _material("#9a9286", "Stone"), "wood": _material("#5c3a1e", "Wood"),
		"paint": _material(paint, "PaintedWood" if p.has("culture") else "Planks037A"), "glass": _real_glass(), "iron": _material("#2e2a26"),
		"canvas": PropMaker.material("canvas"), "stripe": PropMaker.material("stripe"), "room": _material(ROOMS[0], "Plaster")}
	for f in fl:
		var arr: Dictionary = Facade.arrays(wp, WALL, FLOOR_H, DOOR, f)
		var fm := ArrayMesh.new()
		var kept: Array = []
		for s: String in mats:
			if arr.has(s) and not (arr[s] as Array).is_empty():
				if s != "room" and s != "glass":
					kept.append([arr[s], mats[s]])
				fm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr[s])
				fm.surface_set_material(fm.get_surface_count() - 1, mats[s])
		var fi := MeshInstance3D.new()
		fi.name = "Facade"
		_masonry_tag(fi, wp, f, wall, mats["wall"])
		fi.mesh = fm
		fi.set_meta("parts", kept)
		holder.add_child(fi)
		for pane: Array in arr.get("panes", []):
			var nrm: Vector3 = pane[1]
			var sz := Vector3(float(pane[2]), float(pane[3]), 0.03) if absf(nrm.z) > 0.5 else Vector3(0.03, float(pane[3]), float(pane[2]))
			SkyView.pane(holder, sz * 0.95, pane[0], false, true)
	_box(holder, Vector3(ws.x - WALL, 0.1, ws.z - WALL), Vector3(0, 0.05, 0), "#7a5a3a", false)  # a floor (seen through the windows)
	_box(holder, Vector3(ws.x - WALL, 0.1, ws.z - WALL), Vector3(0, ws.y - 0.05, 0), p.color, false, "Plaster")  # a ceiling
	_box(holder, Vector3(ws.x + 0.1, 1.6, ws.z + 0.1), Vector3(0, -0.8, 0), "#7d7466", false, "Stone")  # its foot, into the ground
	var col := BoxShape3D.new()
	col.size = ws
	_shape(body, col, off + Vector3(0, ws.y / 2.0, 0))
	var shade := MeshInstance3D.new()  # (its shadow: one box, like the house's)
	shade.mesh = unit_box()
	shade.scale = ws
	shade.position = Vector3(0, ws.y / 2.0, 0)
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	holder.add_child(shade)
	if p.get("roof_style", "pitched") == "flat":
		_box(holder, Vector3(ws.x + 0.3, 0.25, ws.z + 0.3), Vector3(0, ws.y + 0.12, 0), p.roof, false, "Plaster")
		return
	var along_x := ws.x > ws.z  # the ridge runs along its long side
	var span := (ws.z if along_x else ws.x) / 2.0
	var long := (ws.x if along_x else ws.z) / 2.0
	var rise := clampf(span * 0.7, 1.2, 3.0)
	var prism := PrismMesh.new()
	prism.size = Vector3(span * 2.0 + 0.6, rise, long * 2.0 + 0.4)
	var roof := MeshInstance3D.new()
	roof.mesh = _share(prism)
	roof.transform = Transform3D(Basis(Vector3.UP, PI / 2.0 if along_x else 0.0), Vector3(0, ws.y + rise / 2.0, 0))
	roof.material_override = _material(p.roof, HouseStyle.roof_tex(p))
	holder.add_child(roof)
	var pts := PackedVector3Array()  # what you stand on up there
	var turn := Basis(Vector3.UP, PI / 2.0 if along_x else 0.0)
	for z: float in [-long - 0.2, long + 0.2]:
		for c: Vector2 in [Vector2(-span - 0.3, 0.0), Vector2(span + 0.3, 0.0), Vector2(0.0, rise)]:
			pts.append(off + turn * Vector3(c.x, c.y, z) + Vector3(0, ws.y, 0))
	var roof_col := CollisionShape3D.new()
	var cs := ConvexPolygonShape3D.new()
	cs.points = pts
	roof_col.shape = cs
	body.add_child(roof_col)


## Every wall gets its real surface near you (masonry_view.gd builds it from what this leaves on the facade): bricks,
## stones, lapped boards, or a plaster skin broken here and there down to the rubble.
const RELIEF_OF := {"Brick": "brick", "Siding": "boards", "PaintedBoards": "boards", "Plaster": "plaster", "PaintedPlaster": "plaster", "EarthPlaster": "plaster"}


func _masonry_tag(fi: MeshInstance3D, p: Dictionary, f: int, wall: String, mat: Material) -> void:
	if RELIEF_OF.has(wall):
		fi.set_meta("masonry", [p, f, RELIEF_OF[wall], mat, _material("#9a9286", "Stone")])
		fi.add_to_group("masonry_wall")


static var _glass_mat: ShaderMaterial


## Window glass in the facades' real window holes (glass.gdshader): you see in, the sky is mirrored in it.
## (House_style's small glazed boxes on solid walls keep the dark glossy prop glass: there is no room behind them.)
static func _real_glass() -> ShaderMaterial:
	if _glass_mat == null:
		_glass_mat = ShaderMaterial.new()
		_glass_mat.shader = load("res://src/view/glass.gdshader")
	return _glass_mat
