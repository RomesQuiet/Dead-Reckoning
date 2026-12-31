extends RefCounted
## Sailing ships built in code: which ship, in what colours, and its place in the scene. The carpentry is C#
## (csharp/Sim/Shipwright.cs through src/bridge/ShipBridge.cs, 2026-12-26): a round planked hull with wales and rails,
## decks with hatches, capstan, ladders and pin rails, a glazed stern, a figurehead, anchors, masts with tops, shrouds,
## ratlines and running rigging, sails with reefs. Far away a lighter copy; the fine one is worked out on another thread
## when somebody comes near. No model files. Bow towards -Z, y = 0 is the waterline. One shared mesh per kind of ship and
## colours; each sail is its own node so the helmsman's trim can swing it. A `style` (src/sim/ship_style.gd) = your own
## colours, sails, figurehead, name.

const Floating := preload("res://src/view/floating.gd")
const Cloth := preload("res://src/view/cloth.gd")
const Bridge := preload("res://src/bridge/ShipBridge.cs")
const FINE := 150.0  ## metres: nearer than this every rope and pin is drawn

## beam / draft as shares of the length; deck = height of the main deck over the water (m); fore / aft = how much the
## fo'c'sle and quarterdeck stand above it. masts: [place along the hull (0 bow..1 stern), height share, rig].
const CLASSES := {
	"dinghy": {"beam": 0.36, "draft": 0.08, "deck": 0.3, "rail": 0.35, "fore": 0.0, "aft": 0.0, "open": true, "sprit": 0.0, "masts": [[0.38, 0.75, "gaff"]]},
	"boat": {"beam": 0.37, "draft": 0.09, "deck": 0.4, "rail": 0.45, "fore": 0.0, "aft": 0.0, "open": true, "sprit": 0.2, "masts": [[0.4, 0.95, "gaff"]]},
	"sloop": {"beam": 0.28, "draft": 0.09, "deck": 1.9, "rail": 0.8, "fore": 0.0, "aft": 0.7, "sprit": 0.32, "masts": [[0.42, 1.05, "sloop"]]},
	"cutter": {"beam": 0.26, "draft": 0.1, "deck": 1.8, "rail": 0.7, "fore": 0.0, "aft": 0.45, "sprit": 0.4, "masts": [[0.44, 1.12, "sloop"]]},
	"merchant": {"beam": 0.31, "draft": 0.09, "deck": 2.2, "rail": 0.9, "fore": 0.9, "aft": 1.4, "sprit": 0.22, "masts": [[0.3, 0.78, "square"], [0.64, 0.86, "brig"]]},
	"brig": {"beam": 0.27, "draft": 0.09, "deck": 2.2, "rail": 0.9, "fore": 0.6, "aft": 1.0, "sprit": 0.3, "masts": [[0.31, 0.88, "square"], [0.62, 0.96, "brig"]]},
	"frigate": {"beam": 0.26, "draft": 0.09, "deck": 2.3, "rail": 1.1, "fore": 0.7, "aft": 1.2, "sprit": 0.28, "masts": [[0.22, 0.72, "square"], [0.5, 0.84, "square"], [0.76, 0.62, "mizzen"]]},
	"warship": {"beam": 0.28, "draft": 0.1, "deck": 2.4, "rail": 1.2, "fore": 1.0, "aft": 1.9, "sprit": 0.27, "masts": [[0.22, 0.7, "square"], [0.5, 0.82, "square"], [0.76, 0.6, "mizzen"]]},
	"galleon": {"beam": 0.31, "draft": 0.1, "deck": 2.2, "rail": 1.1, "fore": 2.0, "aft": 3.4, "sprit": 0.26, "masts": [[0.24, 0.66, "square"], [0.5, 0.78, "square"], [0.74, 0.55, "lateen"]]},
	"man_of_war": {"beam": 0.27, "draft": 0.1, "deck": 2.4, "rail": 1.4, "fore": 1.4, "aft": 2.8, "sprit": 0.26, "masts": [[0.21, 0.7, "square"], [0.49, 0.82, "square"], [0.75, 0.6, "mizzen"]]},
}
const LIVERIES := {
	"player": {"hull": "#5f4530", "low": "#2a221c", "wale": "#2b211a", "strake": "#93703f", "trim": "#b39254", "sail": "#e6dcc4"},
	"pirate": {"hull": "#3a2a22", "low": "#1d1815", "wale": "#14100e", "strake": "#6e2a20", "trim": "#8d7a55", "sail": "#c4bba6"},
	"navy": {"hull": "#22201f", "low": "#9a5f3c", "wale": "#111010", "strake": "#d9ad45", "trim": "#e8e2d0", "sail": "#f2ecdb"},
	"merchant": {"hull": "#74502f", "low": "#35261b", "wale": "#3f2b1b", "strake": "#b9975e", "trim": "#cdb78a", "sail": "#e6dbbd"},
	"fishing": {"hull": "#5f7268", "low": "#2b2a24", "wale": "#3b3a30", "strake": "#c9c0a2", "trim": "#8a6a44", "sail": "#b9855a"},
}

static var _made := {}  ## plan -> {"far": meshes, "near": meshes or absent}
static var _tried: Array[String] = []
static var _mat: ShaderMaterial
static var _canvas: ShaderMaterial


## What the shipwright is told: the class, its size, the paint, what has been fitted.
static func plan(kind: String, length: float, livery: String, gun_decks: int, style: Dictionary, lost: Array = []) -> Dictionary:
	var c: Dictionary = CLASSES[kind].duplicate(true)
	for i: int in lost:  # (masts that went over the side: ship_wounds.gd)
		if i < c.masts.size():
			c.masts[i][2] = "stub"
	var paint: Dictionary = LIVERIES.get(livery, LIVERIES.pirate)
	c.merge({"kind": kind, "length": length, "gun_decks": gun_decks, "figure": "scroll" if length >= 17.0 else ""})
	for part: String in ["hull", "low", "wale", "strake", "trim"]:
		c[part] = str(style.get(part, paint[part]))
	c.inside = str(style.get("inside", {"navy": "#7c2b22", "merchant": "#8a6b45", "player": "#8a5a35"}.get(livery, "#6b4a30")))
	for part: String in ["figure", "plating", "sails_up", "rigging", "rudder"]:
		if style.has(part):
			c[part] = style[part]
	return c


## A new "Model" node for one ship. Its meta "helm" is where the helmsman stands (ship space).
static func make(kind: String, length: float, livery: String, gun_decks: int = 0, style: Dictionary = {}, lost: Array = []) -> Node3D:
	if not CLASSES.has(kind):
		kind = "sloop"
	var p := plan(kind, length, livery, gun_decks, style, lost)
	var key := JSON.stringify(p)
	if not _made.has(key):
		_made[key] = {"far": Bridge.Build(p, false), "plan": p}
		if not style.is_empty():  # (your own ship in every paint you try: only the last few are kept)
			_tried.append(key)
			if _tried.size() > 6:
				_made.erase(_tried.pop_front())
	var parts: Dictionary = _made[key].far
	var root := Floating.new()
	root.name = "Model"
	root.length = length
	root.beam = length * float(CLASSES[kind].beam)
	root.position.y = -0.1  # the ship node sits at -0.3; the sea at -0.4
	root.set_meta("plan", key)
	root.set_meta("made_of", [kind, length, livery, gun_decks, style])  # (to make her again without a mast)
	var hull := Node3D.new()
	hull.name = "HullMesh"
	root.add_child(hull)
	_instance(hull, parts.hull, false)
	var canvas := _canvas_for(style)
	var tone := Color(str(style.get("sail", LIVERIES.get(livery, LIVERIES.pirate).sail)))
	var second := Color(str(style.get("sail2", "#7c3029")))
	var looks: int = maxi(["plain", "stripes", "bands", "flag"].find(str(style.get("sail_look", "plain"))), 0)
	root.set_meta("sail_tone", [Vector4(tone.r, tone.g, tone.b, 0.5 if livery == "pirate" and style.is_empty() else 1.0), Vector4(second.r, second.g, second.b, looks), canvas])
	for i in parts.sails.size():
		var s: Dictionary = parts.sails[i]
		var sail := Node3D.new()
		sail.name = "Sail%d" % i
		sail.position = s.at
		sail.set_meta("swing", s.swing)
		root.add_child(sail)
		_dress_sail(root, _instance(sail, s.mesh, false))
	if gun_decks > 0:
		var ports := MultiMeshInstance3D.new()
		ports.name = "GunPorts"
		ports.multimesh = _gun_ports(CLASSES[kind], length, gun_decks, p)
		ports.material_override = _material()
		root.add_child(ports)
	if length >= 17.0 or kind == "boat":  # the lantern on her stern
		const Props := preload("res://src/view/props.gd")
		var c: Dictionary = CLASSES[kind]
		var foot := Vector3(0, _deck(c, length, 1.0) + float(c.rail) + (0.30 if length >= 17.0 else 0.03), length * 0.5 - 0.06)
		if Props.has("lantern"):
			Props.put(root, "lantern", foot, 0.0, false, 1.1 if length >= 17.0 else 0.6)
		preload("res://src/view/sky.gd").pane(root, Vector3(0.11, 0.19, 0.11) if length >= 17.0 else Vector3(0.06, 0.10, 0.06), foot + Vector3(0, 0.21 if length >= 17.0 else 0.115, 0), true, true)
	if str(style.get("name", "")) != "":
		var l := Label3D.new()  # her name, in gold across the stern
		l.name = "ShipName"
		l.text = str(style.name).to_upper()
		l.font_size = 64
		l.outline_size = 8
		l.modulate = Color("#e0b45a")
		l.outline_modulate = Color("#1c140c")
		l.shaded = true
		l.pixel_size = minf(float(parts.name_wide) / maxf(l.text.length() * 42.0, 60.0), length * 0.00016 + 0.0012)
		l.position = parts.name_at
		l.visibility_range_end = 120.0
		root.add_child(l)
	root.set_meta("helm", parts.helm)
	root.set_meta("kind", kind)  # (ship_life.gd stands the crew on this deck)
	root.set_meta("length", length)
	var masts: Array = []  # [foot of the mast (model space), how high you can climb it]
	var high := Vector3.ZERO
	for m: Array in p.masts:
		masts.append([Vector3(0, float(CLASSES[kind].deck), (float(m[0]) - 0.5) * length), length * float(m[1]) * (0.8 if m[2] != "stub" else 0.2)])
		if m[2] == "stub" and p.masts.size() > lost.size():
			continue
		var tip := Vector3(0, float(CLASSES[kind].deck) + length * float(m[1]) * (1.01 if m[2] != "stub" else 0.2), (float(m[0]) - 0.5) * length)
		high = tip if tip.y > high.y else high
	root.set_meta("masts", masts)
	root.set_meta("top", high)  # (where the flag flies)
	if _made[key].has("near"):
		_put_near(root, _made[key].near)
	elif DisplayServer.get_name() != "headless":
		root.coarse = true  # floating.gd asks for the fine one when somebody comes near
	return root


## The fine ship, when it is ready. True once `root` wears it.
static func refine(root: Node3D) -> bool:
	var key: String = root.get_meta("plan")
	if not _made.has(key):
		return true
	if not _made[key].has("near"):
		Bridge.Ask(key, _made[key].plan)
		var got: Dictionary = Bridge.Take(key)
		if got.is_empty():
			return false
		_made[key].near = got
	_put_near(root, _made[key].near)
	return true


static func _put_near(root: Node3D, parts: Dictionary) -> void:
	_instance(root.get_node("HullMesh"), parts.hull, true)
	for i in parts.sails.size():
		_dress_sail(root, _instance(root.get_node("Sail%d" % i), parts.sails[i].mesh, true))
	root.set_meta("solids", parts.solids)
	for far: Node in root.find_children("Far", "MeshInstance3D", true, false):
		(far as MeshInstance3D).visibility_range_begin = FINE
	root.remove_meta("hull_meshes")  # (water_life.gd wets the new ones too)


static func _instance(into: Node3D, mesh: ArrayMesh, fine: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Near" if fine else "Far"
	mi.mesh = mesh
	for i in mesh.get_surface_count():
		mi.set_surface_override_material(i, _material())
	mi.visibility_range_end = FINE if fine else 2500.0
	into.add_child(mi)
	return mi


## The first surface of a sail is its canvas, the second its yards and ropes.
static func _dress_sail(root: Node3D, mi: MeshInstance3D) -> void:
	var how: Array = root.get_meta("sail_tone")
	mi.set_surface_override_material(0, how[2])
	mi.set_instance_shader_parameter("sail_tone", how[0])
	mi.set_instance_shader_parameter("sail_two", how[1])
	mi.extra_cull_margin = 1.0


static func _canvas_for(style: Dictionary) -> ShaderMaterial:
	if _canvas == null:
		_canvas = _new_canvas()
	if style.get("emblem") is Texture2D and str(style.get("sail_look", "")) == "flag":  # your own flag, painted on
		var own := _new_canvas()
		own.set_shader_parameter("image", style.emblem)
		return own
	return _canvas


static func _new_canvas() -> ShaderMaterial:
	var m := Cloth.material(Cloth.SAIL)
	m.set_shader_parameter("weave", Cloth.weave_texture())
	m.set_shader_parameter("woven", true)
	return m


static func _material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://src/view/hull.gdshader")
	return _mat


## Rows of gun ports along both sides: a frame, the lid triced up, the muzzle run out.
static func _gun_ports(c: Dictionary, length: float, decks: int, paint: Dictionary) -> MultiMesh:
	var at: Array[Transform3D] = []
	var each := int(length / 4.2)
	for d in decks:
		for k in each:
			var u := lerpf(0.2, 0.84, k / float(each - 1))
			var y := float(c.deck) * (0.76 - 0.27 * d) + pow(u - 0.5, 2.0) * length * 0.045
			var x := length * float(c.beam) * 0.5 * _plan(u) * 0.985
			for side: float in [-1.0, 1.0]:
				at.append(Transform3D(Basis(Vector3.UP, 0.0 if side > 0.0 else PI), Vector3(side * x, y, (u - 0.5) * length)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = Bridge.Port(minf(length * 0.0085, 0.46), minf(length * 0.0072, 0.40), str(paint.strake), str(paint.hull))
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, at[i])
	return mm


# ---------------------------------------------------------------- the shape of a hull

## Half the beam at u (0 bow .. 1 stern), as a share: a sharp bow, a full middle, a narrower square stern.
static func _plan(u: float) -> float:
	if u < 0.45:
		return maxf(pow(sin(u / 0.45 * PI / 2.0), 0.75), 0.03)
	return 1.0 - 0.36 * pow(maxf(u - 0.55, 0.0) / 0.45, 2.0)


## Height of the deck at u: the sheer line's curve, plus the raised ends.
static func _deck(c: Dictionary, length: float, u: float) -> float:
	var y := float(c.deck) + pow(u - 0.5, 2.0) * length * 0.045
	if u < 0.2:
		y += float(c.fore)
	if u > 0.7:
		y += float(c.aft)
	return y


# ---------------------------------------------------------------- the hull as a solid thing

## The built hull under a ship node (its "Model", a boat's "Model/Model", a fleet's "Hull0/Model"), or null.
static func model_of(ship: Node) -> Node3D:
	for path: String in ["Model/Model", "Model", "Hull0/Model"]:
		var m := ship.get_node_or_null(path) as Node3D
		if m and m.has_meta("kind"):
			return m
	return null


## Highest point of the masts above the ship node (0 = not a built hull).
static func top(ship: Node) -> float:
	var m := model_of(ship)
	if m == null:
		return 0.0
	var best := 0.0
	for mast: Array in m.get_meta("masts", []):
		best = maxf(best, (mast[0] as Vector3).y + float(mast[1]))
	return best - 0.1


## A solid shaped like the hull seen from above (sharp bow, full middle, narrower stern), from `low` to `high`.
static func hull_shape(kind: String, length: float, low: float = -0.8, high: float = -1.0) -> ConvexPolygonShape3D:
	var c: Dictionary = CLASSES[kind]
	if high < low:
		high = float(c.deck)
	var half := length * float(c.beam) * 0.5
	var points := PackedVector3Array()
	for u: float in [0.0, 0.1, 0.22, 0.45, 0.6, 0.75, 0.9, 1.0]:
		var w := half * _plan(u)
		var z := (u - 0.5) * length
		for y: float in [low, high]:
			points.append(Vector3(-w, y, z))
			points.append(Vector3(w, y, z))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	return shape


static var _solids := {}  ## plan -> her solid shape (one for every ship built to it)


## Gives a collision shape node the hull you see: her sides, decks, rails and ladders (a ship that stands or sails by
## itself), or, for a boat that has to push others about, the same hull without hollows. Nothing changes if the ship has
## no built model. (2026-12-26: it was a level block, flat on top, that did not roll with her.)
static func fit(col: CollisionShape3D, ship: Node, low: float = -0.8, above_deck: float = 0.0) -> void:
	var m := model_of(ship)
	if col == null or m == null:
		return
	if col.get_parent() is CharacterBody3D:
		var round_ := ConvexPolygonShape3D.new()
		round_.points = Bridge.Round(_made[m.get_meta("plan")].plan if _made.has(m.get_meta("plan")) else JSON.parse_string(m.get_meta("plan")), low, above_deck)
		col.shape = round_
		col.position = Vector3.ZERO
		return
	col.shape = solid(m)
	col.position = Vector3.ZERO
	(m as Floating).solid = col.get_parent()


## What stands on her deck and is as solid as it looks: hatches, capstan, companion, pumps (place, radius), and the wheel.
static func things_on_deck(m: Node3D) -> Array:
	var out: Array = m.get_meta("solids", []).duplicate()
	if float(m.get_meta("length")) >= 17.0:
		var h: Vector3 = m.get_meta("helm", Vector3.ZERO)
		out.append(Vector4(h.x, h.y, h.z - 0.55, 0.3))
	return out


static func mast_radius(m: Node3D) -> float:
	return clampf(float(m.get_meta("length")) * 0.009, 0.08, 0.4)


## An eight-sided post added to a list of triangles.
static func _post(faces: PackedVector3Array, foot: Vector3, r: float, high: float) -> void:
	var up := Vector3.UP * high
	for k in 8:
		var a := foot + Vector3(cos(k * TAU / 8.0), 0.0, sin(k * TAU / 8.0)) * r
		var b := foot + Vector3(cos((k + 1) * TAU / 8.0), 0.0, sin((k + 1) * TAU / 8.0)) * r
		faces.append_array(PackedVector3Array([a, b, b + up, a, b + up, a + up, a + up, b + up, foot + up]))


## The touchable ship under a model.
static func solid(m: Node3D) -> ConcavePolygonShape3D:
	var key: String = m.get_meta("plan")
	if not _solids.has(key):
		var s := ConcavePolygonShape3D.new()
		s.backface_collision = true
		var faces: PackedVector3Array = Bridge.Solid(JSON.parse_string(key))
		for t: Vector4 in things_on_deck(m):
			_post(faces, Vector3(t.x, t.y, t.z), t.w, 0.95)
		for mast: Array in m.get_meta("masts", []):
			_post(faces, mast[0], mast_radius(m), float(mast[1]))
		s.set_faces(faces)
		if _solids.size() > 60:
			_solids.clear()
		_solids[key] = s
	return _solids[key]


## A place on her deck: `across` -1..1 of the room there is, u = 0 bow .. 1 stern (world).
static func on_deck(ship: Node, across: float, u: float) -> Vector3:
	var m := model_of(ship)
	if m == null:
		return (ship as Node3D).global_transform * Vector3(across * 1.5, 1.8, (u - 0.5) * float(ship.hit_radius()) * 1.6)
	var room: Vector2 = Bridge.Room(JSON.parse_string(m.get_meta("plan")), u)
	return m.global_transform * Vector3(across * maxf(room.x - 0.4, 0.1), room.y + 0.08, (u - 0.5) * float(m.get_meta("length")))


## Does a ball at `point` strike this ship: inside her outline, between keel and lower rigging. No built hull: a
## circle of hit_radius().
static func hits(ship: Node3D, point: Vector3) -> bool:
	var p := ship.global_transform.affine_inverse() * point
	var m := model_of(ship)
	if m == null:
		return Vector2(p.x, p.z).length() < ship.hit_radius() and p.y < 4.0 and p.y > -1.5
	var kind: String = m.get_meta("kind")
	var c: Dictionary = CLASSES[kind]
	var length: float = m.get_meta("length")
	var u := p.z / length + 0.5
	if u < 0.0 or u > 1.0 or p.y < -1.5 or p.y > float(c.deck) + float(c.rail) + float(c.aft) + 2.5:
		return false
	return absf(p.x) <= length * float(c.beam) * 0.5 * _plan(u) + 0.25  # (the ball's own size)
