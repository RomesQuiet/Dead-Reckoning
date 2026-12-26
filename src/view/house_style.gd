extends RefCounted
## What makes a house look built (developer, 2026-12-10: "better architecture"): roofs with real eaves and gables,
## framed windows on every side, a door, stonework, timber framing, balconies, chimneys. Looks only: no colliders,
## so walking and the camera are as before. Which a house gets comes from its name (no random draws: the world a
## seed makes stays the same). Plain unnamed boxes, so island_builder.merge_boxes folds them into a few draw calls.

const SkyView := preload("res://src/view/sky.gd")
const Facade := preload("res://src/view/facade.gd")

const TRIM := "#5c3a1e"
const STONE := "#7d7466"
const SHUTTERS := ["#556b5c", "#7a4a40", "#4d6075", "#6b5038", "#857052"]


static func _roll(p: Dictionary, what: String, n: int) -> int:
	return posmod(hash([String(p.get("name", "House")), what]), n)


## What the walls are made of (island_builder TEX): flat-roofed (dry) cultures plaster, the rest a mix of plaster,
## painted plaster, brick, stone and boarding. Picked from the name, like everything else here.
static func wall_tex(p: Dictionary) -> String:
	var r := _roll(p, "wall", 20)
	for kind: Array in WALLS_OF.get(culture(p), WALLS_OF.harbour):
		r -= int(kind[1])
		if r < 0:
			return kind[0]
	return "Plaster"


## What each island culture builds with (docs/STYLE.md): [wall, how many of 20].
const WALLS_OF := {
	"harbour": [["Plaster", 7], ["PaintedPlaster", 4], ["Brick", 5], ["Rubble", 3], ["Siding", 1]],
	"whitewash": [["Plaster", 13], ["PaintedPlaster", 7]],
	"thatch": [["Plaster", 9], ["PaintedPlaster", 6], ["Siding", 5]],
	"northern": [["Siding", 12], ["Rubble", 5], ["Plaster", 3]],
	"adobe": [["Plaster", 16], ["PaintedPlaster", 4]],
	"blackstone": [["DarkRubble", 10], ["Ashlar", 4], ["Plaster", 6]],
}
static var _cultures := {}


## The culture that built this house: its wall colour says so (every culture has its own palette).
static func culture(p: Dictionary) -> String:
	if _cultures.is_empty():
		var all: Dictionary = preload("res://src/sim/data.gd").load_json("res://data/worldgen.json").cultures
		for c: String in all:
			if all[c] is Dictionary:
				for w: String in all[c].walls:
					_cultures[w] = c
	return _cultures.get(String(p.get("color", "")), "harbour")


## Clay tiles or slate.
static func roof_tex(p: Dictionary) -> String:
	match culture(p):
		"thatch":
			return "Thatch"
		"northern":
			return "Shingles" if _roll(p, "rooftex", 5) < 4 else "Slate"
		"blackstone":
			return "Slate" if _roll(p, "rooftex", 5) < 2 else "Tiles"
		"adobe", "whitewash":
			return "Tiles"
	return ["Tiles", "Tiles", "Slate", "Shingles", "Tiles"][_roll(p, "rooftex", 5)]


## "flat" (the culture's own), "hip" (four slopes) or "gable", with the ridge along or across the street.
static func roof_kind(p: Dictionary) -> String:
	if p.get("roof_style", "pitched") == "flat":
		return "flat"
	return "hip" if _roll(p, "roof", 4) == 0 else "gable"


## `b` is the island builder; `body` the house; `top` the node holding what is hidden while you're inside.
static func dress(b: Node3D, body: Node3D, top: Node3D, p: Dictionary) -> void:
	var size := Vector3(p.size[0], p.size[1], p.size[2])
	var half := size / 2.0
	var floors := maxi(int(p.get("floors", 1)), 1)
	var flat := roof_kind(p) == "flat"
	var framed := not flat and _roll(p, "frame", 5) < 2
	var shutter: String = SHUTTERS[_roll(p, "shutter", SHUTTERS.size())]

	# (windows, timber framing, corner stones, sills, bands, cornices: the facade kit builds them, facade.gd, from the
	# house's seed; here only the door, the roof and the bigger pieces)
	_door(b, body, half, shutter)
	if floors > 1 and _roll(p, "balcony", 3) == 0:
		_balcony(b, body.get_node("Storey1"), half, b.FLOOR_H)

	if flat:
		_parapet(b, top, p, half)
	elif roof_kind(p) == "hip":
		_hip(b, top, p, half)
	else:
		_gable(b, top, p, half)
	_roof_solid(top, p, half)
	if not flat and _roll(p, "chimney", 5) < 3:
		_chimney(b, top, half, _roll(p, "chimney_side", 2) * 2 - 1, Facade.style_of(p), p)
	_shapes(b, body, top, p, half, floors)  # turrets, bay windows, dormers, a front gable (2026-12-14)


## A stone footing round the walls and cornerstones up the ground floor.
static func _stonework(b: Node3D, body: Node3D, half: Vector3) -> void:
	for side in [-1.0, 1.0]:
		b._box(body, Vector3(0.12, 0.45, half.z * 2.0 + 0.16), Vector3(side * (half.x + 0.02), 0.22, 0), STONE, false, "Rock058")
		b._box(body, Vector3(half.x - 0.8, 0.45, 0.12), Vector3(side * (half.x + 0.8) / 2.0 + side * 0.04, 0.22, half.z + 0.02), STONE, false, "Rock058")
		for z in [-1.0, 1.0]:
			for k in 5:  # long, short, long...
				var w := 0.55 if k % 2 == 0 else 0.35
				b._box(body, Vector3(w, 0.32, w), Vector3(side * (half.x - w / 2.0 + 0.06), 0.62 + 0.45 * k, z * (half.z - w / 2.0 + 0.06)), STONE, false, "Rock058")
	b._box(body, Vector3(half.x * 2.0 + 0.16, 0.45, 0.12), Vector3(0, 0.22, -half.z - 0.02), STONE, false, "Rock058")


## A frame, a hood on two brackets, a doorstep and the door itself, standing open against the wall.
static func _door(b: Node3D, body: Node3D, half: Vector3, paint: String) -> void:
	var w: float = b.DOOR.x
	var h: float = b.DOOR.y
	var z := half.z + 0.06
	for side in [-1.0, 1.0]:
		b._box(body, Vector3(0.16, h, 0.16), Vector3(side * (w / 2.0 + 0.08), h / 2.0, z), TRIM, false)
		b._box(body, Vector3(0.1, 0.4, 0.5), Vector3(side * (w / 2.0 - 0.05), h + 0.22, half.z + 0.25), TRIM, false)  # bracket
	b._box(body, Vector3(w + 0.5, 0.2, 0.2), Vector3(0, h + 0.1, z), TRIM, false)
	b._box(body, Vector3(w + 0.9, 0.12, 0.85), Vector3(0, h + 0.48, half.z + 0.4), TRIM, false)  # the hood
	b._box(body, Vector3(w + 0.4, 0.08, 0.55), Vector3(0, 0.04, half.z + 0.28), STONE, false, "Rock058")  # step
	# The door itself (art pass, 2026-12-14): boards with two iron straps, a ring handle, hung on a hinge node that
	# door_swing.gd turns: shut, it swings inward when someone walks up. No collider (the doorway never had one).
	var hinge := Node3D.new()
	hinge.name = "DoorHinge"
	hinge.position = Vector3(-w / 2.0, 0.0, half.z - b.WALL * 0.5)
	hinge.add_to_group("door_hinge")
	hinge.set_meta("width", w)
	body.add_child(hinge)
	var leaf_h := h - 0.06
	b._box(hinge, Vector3(w - 0.04, leaf_h, 0.07), Vector3(w / 2.0, leaf_h / 2.0, 0), paint, false, "Planks037A")
	for y: float in [0.35, leaf_h - 0.45]:
		b._box(hinge, Vector3(w * 0.8, 0.07, 0.03), Vector3(w * 0.42, y, 0.05), "#2e2a26", false)  # iron straps
		b._box(hinge, Vector3(w * 0.8, 0.07, 0.03), Vector3(w * 0.42, y, -0.05), "#2e2a26", false)
	b._box(hinge, Vector3(0.05, 0.5, 0.05), Vector3(w * 0.5, leaf_h * 0.5, 0.0), "#5c3a1e", false)  # a brace across the boards (seen in the gap)
	b._box(hinge, Vector3(0.1, 0.1, 0.1), Vector3(w - 0.2, 1.05, 0.09), "#2e2a26", false)  # ring handle, both sides
	b._box(hinge, Vector3(0.1, 0.1, 0.1), Vector3(w - 0.2, 1.05, -0.09), "#2e2a26", false)


## Frame, sill, a cross of glazing bars and two shutters thrown back. `at` is on the wall face; yaw turns +Z outward.
static func _window(b: Node3D, parent: Node3D, at: Vector3, yaw: float, shutter: String) -> void:
	var turn := Basis(Vector3.UP, yaw)
	var piece := func(size: Vector3, offset: Vector3, color: String) -> void:
		var abs_size := (turn * size).abs()
		b._box(parent, abs_size, at + turn * offset, color, false)
	piece.call(Vector3(1.1, 0.1, 0.12), Vector3(0, 0.55, 0.05), TRIM)
	# (the sill is stone now, facade.gd; the glass and its bars sit back in the hole)
	piece.call(Vector3(0.05, 1.0, 0.05), Vector3(0, 0, -0.17), TRIM)
	piece.call(Vector3(0.9, 0.05, 0.05), Vector3(0, 0.05, -0.17), TRIM)
	var glass := func(size: Vector3, offset: Vector3) -> void:  # glazing: dark glass that mirrors the sky
		b._box(parent, (turn * size).abs(), at + turn * offset, "#2a3038", false, "Glass")
	glass.call(Vector3(0.92, 1.02, 0.03), Vector3(0, 0, -0.2))
	for side in [-1.0, 1.0]:
		piece.call(Vector3(0.1, 1.2, 0.12), Vector3(side * 0.5, 0, 0.05), TRIM)
		piece.call(Vector3(0.42, 1.06, 0.07), Vector3(side * 0.78, 0, 0.06), shutter)


## Half-timbering: posts, rails and a brace in each corner bay.
static func _timber(b: Node3D, storey: Node3D, half: Vector3, base: float, high: float, f: int) -> void:
	var mid := base + high / 2.0
	var from := 0.45 if f == 0 else 0.0
	for z in [-1.0, 1.0]:
		var face: float = z * (half.z + 0.025)
		b._box(storey, Vector3(half.x * 2.0 + 0.1, 0.18, 0.06), Vector3(0, base + high - 0.09, face), TRIM, false)
		for x in [-1.0, -0.12, 0.12, 1.0]:
			if f == 0 and z > 0.0 and absf(x) < 0.5:
				continue  # the doorway
			b._box(storey, Vector3(0.17, high - from, 0.06), Vector3(x * (half.x - 0.08), mid + from / 2.0, face), TRIM, false)
		for side in [-1.0, 1.0]:
			_brace(b, storey, Vector3(side * (half.x - 0.2), base + from + 0.2, face), Vector3(side * (half.x - 1.1), base + high - 0.2, face))
	for side in [-1.0, 1.0]:
		var face: float = side * (half.x + 0.025)
		b._box(storey, Vector3(0.06, 0.18, half.z * 2.0 + 0.1), Vector3(face, base + high - 0.09, 0), TRIM, false)
		for z in [-1.0, 1.0]:
			b._box(storey, Vector3(0.06, high - from, 0.17), Vector3(face, mid + from / 2.0, z * (half.z - 0.08)), TRIM, false)
			_brace(b, storey, Vector3(face, base + from + 0.2, z * (half.z - 0.2)), Vector3(face, base + high - 0.2, z * (half.z - 1.1)))


## A beam from one point to another on a wall.
static func _brace(b: Node3D, parent: Node3D, low: Vector3, high: Vector3) -> void:
	var along := high - low
	var box := BoxMesh.new()
	box.size = Vector3(0.12, 0.12, along.length())
	_slab(b, parent, box, Transform3D(Basis.looking_at(along, Vector3.UP), (low + high) / 2.0), TRIM, "Planks037A")


static func _slab(b: Node3D, parent: Node3D, mesh: Mesh, xf: Transform3D, color: String, tex: String) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = b._share(mesh)
	mi.transform = xf
	mi.material_override = b._material(color, tex)
	parent.add_child(mi)


static func _balcony(b: Node3D, storey: Node3D, half: Vector3, base: float) -> void:
	var w := minf(half.x * 1.1, 4.0)
	var z := half.z + 0.5
	b._box(storey, Vector3(w, 0.14, 1.0), Vector3(0, base + 0.05, z), TRIM, false)
	b._box(storey, Vector3(w, 0.09, 0.09), Vector3(0, base + 1.05, z + 0.46), TRIM, false)
	var posts := int(w / 0.4)
	for i in posts + 1:
		b._box(storey, Vector3(0.06, 1.0, 0.06), Vector3(-w / 2.0 + w * i / posts, base + 0.55, z + 0.46), TRIM, false)
	for side in [-1.0, 1.0]:
		b._box(storey, Vector3(0.09, 0.09, 1.0), Vector3(side * w / 2.0, base + 1.05, z), TRIM, false)


## Two slopes with eaves, the gable ends in the wall's own colour, a ridge beam and boards along the edges.
static func _gable(b: Node3D, top: Node3D, p: Dictionary, half: Vector3) -> void:
	var across := _roll(p, "ridge", 3) == 0  # ridge along the street instead of toward it
	var span := half.z if across else half.x
	var long := half.x if across else half.z
	var rise := clampf(span * 0.65, 1.6, 4.2)
	var roof := Node3D.new()
	roof.position.y = half.y * 2.0
	roof.rotation.y = PI / 2.0 if across else 0.0
	top.add_child(roof)
	var end := PrismMesh.new()
	end.size = Vector3(span * 2.0, rise, long * 2.0)
	_slab(b, roof, end, Transform3D(Basis(), Vector3(0, rise / 2.0, 0)), p.color, wall_tex(p))
	var over := 0.5  # eaves
	var eave := Vector2(span + over, -over * rise / span)
	var ridge := Vector2(0.0, rise + 0.1)
	var run := ridge - eave
	for side in [-1.0, 1.0]:
		var tilt: float = -side * atan2(run.y, -run.x)  # up toward the ridge from either side
		var mid := Vector3(side * (eave.x + ridge.x) / 2.0, (eave.y + ridge.y) / 2.0, 0)
		b_slab(b, roof, Vector3(run.length(), thick(p), long * 2.0 + over * 1.6), mid + Vector3(0, (thick(p) - 0.16) * 0.4, 0), tilt, p.roof, roof_tex(p))
		var bas := Basis(Vector3.BACK, tilt)  # (its +x runs down the slope on the right-hand side: turned so +x goes up)
		if side > 0.0:
			bas = bas * Basis(Vector3.UP, PI)
		var w := long * 2.0 + over * 1.6
		_tiles_over(b, roof, tile_face(run.length(), w, w, roof_tex(p) == "Tiles"), Transform3D(bas, mid + bas * Vector3(-run.length() / 2.0, 0.08, 0.0)), p)
		for z in [-1.0, 1.0]:  # bargeboards
			b_slab(b, roof, Vector3(run.length(), 0.24, 0.1), mid + Vector3(0, -0.04, z * (long + over * 0.8)), tilt, TRIM, "Planks037A")
	b._box(roof, Vector3(0.26, 0.2, long * 2.0 + over * 1.8), Vector3(0, rise + 0.17, 0), TRIM, false)
	for z in [-1.0, 1.0]:  # a little window up in the gable
		if rise > 2.2:
			b._box(roof, Vector3(0.7, 0.6, 0.08), Vector3(0, rise * 0.35, z * (long + 0.03)), "#2e2a26", false)
			b._box(roof, Vector3(0.9, 0.1, 0.16), Vector3(0, rise * 0.35 - 0.35, z * (long + 0.05)), TRIM, false)


## A small window on a turret or a dormer (the walls' own are facade.gd's): glass in a wooden frame, a bar each way, a
## stone sill. `xf`: its middle on the wall, looking along +z.
static func little_window(b: Node3D, parent: Node3D, xf: Transform3D, w: float, h: float) -> void:
	for bit: Array in [[Vector3(w, h, 0.02), Vector3(0, 0, 0.0), "#2a3038", "Glass"], [Vector3(0.07, h + 0.12, 0.09), Vector3(-w / 2.0 - 0.03, 0, 0.02), TRIM, "Wood"], [Vector3(0.07, h + 0.12, 0.09), Vector3(w / 2.0 + 0.03, 0, 0.02), TRIM, "Wood"],
			[Vector3(w + 0.13, 0.08, 0.1), Vector3(0, h / 2.0 + 0.04, 0.02), TRIM, "Wood"], [Vector3(w + 0.26, 0.09, 0.17), Vector3(0, -h / 2.0 - 0.05, 0.05), STONE, "Stone"],
			[Vector3(0.03, h, 0.03), Vector3(0, 0, 0.02), TRIM, "Wood"], [Vector3(w, 0.03, 0.03), Vector3(0, h * 0.12, 0.02), TRIM, "Wood"]]:
		var box := BoxMesh.new()
		box.size = bit[0]
		_slab(b, parent, box, xf * Transform3D(Basis(), bit[1]), bit[2], bit[3])


static func b_slab(b: Node3D, parent: Node3D, size: Vector3, at: Vector3, tilt: float, color: String, tex: String) -> void:
	var box := BoxMesh.new()
	box.size = size
	_slab(b, parent, box, Transform3D(Basis(Vector3.BACK, tilt), at), color, tex)


## Four slopes meeting in a short top.
static func _hip(b: Node3D, top: Node3D, p: Dictionary, half: Vector3) -> void:
	var rise := clampf(minf(half.x, half.z) * 0.6, 1.5, 3.6)
	var cone := CylinderMesh.new()
	cone.radial_segments = 4
	cone.rings = 1
	cone.bottom_radius = sqrt(2.0)  # turned 45 degrees: a square of side 2
	cone.top_radius = 0.28
	cone.height = rise
	var spread := Basis.from_scale(Vector3(half.x + 0.55, 1.0, half.z + 0.55))
	_slab(b, top, cone, Transform3D(spread * Basis(Vector3.UP, PI / 4.0), Vector3(0, half.y * 2.0 + rise / 2.0, 0)), p.roof, roof_tex(p))
	# tiles on its four faces (the cone's faces: eave rectangle half.x+0.55 by half.z+0.55, top at 0.198 of it)
	var y0 := half.y * 2.0
	var e := Vector2(half.x + 0.55, half.z + 0.55)
	var tt := e * (0.28 / sqrt(2.0))
	for d: Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT]:
		var c := Vector3.UP.cross(d)
		var ed := e.y if absf(d.z) > 0.5 else e.x
		var ec := e.x if absf(d.z) > 0.5 else e.y
		var td := tt.y if absf(d.z) > 0.5 else tt.x
		var tc := tt.x if absf(d.z) > 0.5 else tt.y
		var low := d * ed + Vector3(0, y0, 0)
		var high := d * td + Vector3(0, y0 + rise, 0)
		var x := (high - low).normalized()
		var bas := Basis(x, c.cross(x), c)
		_tiles_over(b, top, tile_face(low.distance_to(high), ec * 2.0, tc * 2.0, roof_tex(p) == "Tiles"), Transform3D(bas, low + bas.y * 0.03), p)
	b._box(top, Vector3(half.x * 2.0 + 1.0, 0.18, half.z * 2.0 + 1.0), Vector3(0, half.y * 2.0 - 0.02, 0), TRIM, false)  # eaves board


## What you stand on up there (2026-12-10: climbing), shaped like the roof you see.
static func _roof_solid(top: Node3D, p: Dictionary, half: Vector3) -> void:
	var points := PackedVector3Array()
	var y := half.y * 2.0
	var kind := roof_kind(p)
	if kind == "flat":
		for x in [-1.0, 1.0]:
			for z in [-1.0, 1.0]:
				for h: float in [-0.1, 0.25]:
					points.append(Vector3(x * (half.x + 0.15), y + h, z * (half.z + 0.15)))
	elif kind == "hip":
		var rise := clampf(minf(half.x, half.z) * 0.6, 1.5, 3.6)
		for x in [-1.0, 1.0]:
			for z in [-1.0, 1.0]:
				points.append(Vector3(x * (half.x + 0.5), y - 0.1, z * (half.z + 0.5)))
				points.append(Vector3(x * 0.2 * half.x, y + rise, z * 0.2 * half.z))
	else:
		var across := _roll(p, "ridge", 3) == 0
		var span := half.z if across else half.x
		var long := half.x if across else half.z
		var rise := clampf(span * 0.65, 1.6, 4.2)
		var turn := Basis(Vector3.UP, PI / 2.0 if across else 0.0)
		for z in [-1.0, 1.0]:
			for corner: Vector2 in [Vector2(-span - 0.5, -0.1), Vector2(span + 0.5, -0.1), Vector2(0.0, rise + 0.15)]:
				points.append(turn * Vector3(corner.x, corner.y, z * (long + 0.4)) + Vector3(0, y, 0))
	var body := StaticBody3D.new()
	body.name = "Roof"
	var col := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	col.shape = shape
	body.add_child(col)
	top.add_child(body)


## A flat roof with a walled edge and teeth on it.
static func _parapet(b: Node3D, top: Node3D, p: Dictionary, half: Vector3) -> void:
	var y := half.y * 2.0
	# (2026-12-17) the deck is plastered earth, a shade darker than the walls (it was the culture's paint colour: flat plates)
	b._box(top, Vector3(half.x * 2.0 + 0.3, 0.25, half.z * 2.0 + 0.3), Vector3(0, y + 0.12, 0), (Color(p.color) * 0.82).to_html(false), false, "Plaster007")
	for k in 3:  # rain spouts through the parapet
		b._box(top, Vector3(0.14, 0.12, 0.55), Vector3(-half.x * 0.6 + half.x * 0.6 * k, y + 0.3, half.z + 0.3), "#8a6a4a", false)
	for side in [-1.0, 1.0]:
		b._box(top, Vector3(half.x * 2.0 + 0.3, 0.45, 0.22), Vector3(0, y + 0.45, side * half.z), p.color, false, "Plaster007")
		b._box(top, Vector3(0.22, 0.45, half.z * 2.0), Vector3(side * half.x, y + 0.45, 0), p.color, false, "Plaster007")
		var teeth := int(half.x * 2.0 / 1.2)
		for i in teeth + 1:
			b._box(top, Vector3(0.45, 0.35, 0.26), Vector3(-half.x + half.x * 2.0 * i / maxi(teeth, 1), y + 0.85, side * half.z), p.color, false, "Plaster007")
	for i in 4:  # beam ends under the roof
		b._box(top, Vector3(0.16, 0.16, 0.4), Vector3(-half.x * 0.75 + half.x * 0.5 * i, y - 0.28, half.z + 0.15), TRIM, false)


static func _chimney(b: Node3D, top: Node3D, half: Vector3, side: int, style := "plain", p: Dictionary = {}) -> void:
	var rise := clampf(half.x * 0.65, 1.6, 4.2)
	var h := rise + 0.7
	var at := Vector3(side * half.x * 0.55, half.y * 2.0 + h / 2.0, -half.z * 0.45)
	# by the house's style (2026-12-14): brick with clay pots, plastered with a wooden cap, or rough stone
	match style:
		"classical", "townhouse":
			b._box(top, Vector3(0.8, h, 0.55), at, "#9a5a44", false, "Brick")
			b._box(top, Vector3(0.95, 0.12, 0.7), at + Vector3(0, h / 2.0 - 0.25, 0), "#9a9286", false, "Stone")
			b._box(top, Vector3(0.95, 0.12, 0.7), at + Vector3(0, h / 2.0 - 0.02, 0), "#9a9286", false, "Stone")
			for k in 2:  # clay chimney pots
				var pot := CylinderMesh.new()
				pot.top_radius = 0.09
				pot.bottom_radius = 0.13
				pot.height = 0.45
				pot.radial_segments = 8
				b._mesh(top, pot, at + Vector3(-0.2 + 0.4 * k, h / 2.0 + 0.27, 0), "#a5583a", "Tiles")
		"timber":
			b._box(top, Vector3(0.75, h, 0.75), at, String(p.get("color", "#c9b79a")), false, wall_tex(p))
			b._box(top, Vector3(1.0, 0.1, 1.0), at + Vector3(0, h / 2.0 + 0.35, 0), TRIM, false, "Wood")  # a little roof on posts
			for x: float in [-0.4, 0.4]:
				b._box(top, Vector3(0.07, 0.35, 0.07), at + Vector3(x, h / 2.0 + 0.17, x), TRIM, false, "Wood")
		_:
			b._box(top, Vector3(0.7, h, 0.7), at, STONE, false, "Rock058")
			b._box(top, Vector3(0.9, 0.2, 0.9), at + Vector3(0, h / 2.0, 0), STONE, false, "Rock058")
	_solid(top, Vector3(0.7, h, 0.7), at)
	var mouth := Marker3D.new()  # where its smoke comes out (src/view/ambience_view.gd)
	mouth.position = at + Vector3(0, h / 2.0 + 0.2, 0)
	mouth.add_to_group("chimney")
	top.add_child(mouth)


## More than a box (developer, 2026-12-14: "house shapes"): on the same footprint, so streets, doors and rooms are
## untouched. A corner turret hanging off the upper floors with a cone roof, a bay window over the door, dormers in a
## gable roof, a front gable over the door. Looks only (no colliders), each picked by the name like everything here.
static func _shapes(b: Node3D, body: Node3D, top: Node3D, p: Dictionary, half: Vector3, floors: int) -> void:
	var size := half * 2.0
	var wall := wall_tex(p)
	var rtex := roof_tex(p)
	var flat := roof_kind(p) == "flat"
	var balcony := floors > 1 and _roll(p, "balcony", 3) == 0
	# a turret on a front corner, from the first upper floor to above the eaves
	if floors >= 2 and _roll(p, "turret", 4) == 0:
		var side := 1.0 if _roll(p, "turret_side", 2) == 0 else -1.0
		var r := clampf(minf(half.x, half.z) * 0.32, 0.9, 1.5)
		var at := Vector3(side * (half.x - r * 0.35), 0, half.z - r * 0.35)
		var y0: float = b.FLOOR_H
		var y1 := size.y + 1.6
		var tube := CylinderMesh.new()
		tube.top_radius = r
		tube.bottom_radius = r
		tube.height = y1 - y0
		tube.radial_segments = 14
		b._mesh(top, tube, at + Vector3(0, (y0 + y1) / 2.0, 0), p.color, wall)
		var corbel := CylinderMesh.new()  # it rests on a stone cone
		corbel.top_radius = r
		corbel.bottom_radius = 0.2
		corbel.height = 1.0
		corbel.radial_segments = 14
		b._mesh(top, corbel, at + Vector3(0, y0 - 0.5, 0), STONE, "Stone")
		var cap := CylinderMesh.new()
		cap.top_radius = 0.0
		cap.bottom_radius = r + 0.25
		cap.height = r * 2.4
		cap.radial_segments = 14
		b._mesh(top, cap, at + Vector3(0, y1 + r * 1.2, 0), p.roof, rtex)
		var tower := CylinderShape3D.new()
		tower.radius = r
		tower.height = y1 - y0 + 1.0
		b._shape(body, tower, at + Vector3(0, (y0 + y1) / 2.0 - 0.5, 0))
		var cone := PackedVector3Array([at + Vector3(0, y1 + r * 2.4, 0)])
		for k in 8:
			cone.append(at + Vector3(cos(k * TAU / 8.0) * (r + 0.25), y1, sin(k * TAU / 8.0) * (r + 0.25)))
		_solid_points(top, cone)
		for floor_up in range(1, floors):  # tall narrow windows round it, on every floor it passes
			for k in 3:
				var a := (float(k) - 1.0) * 1.15 + side * 0.55
				var w := Basis(Vector3.UP, a)
				little_window(b, top, Transform3D(w, at + w * Vector3(0, float(floor_up) * float(b.FLOOR_H) + 1.55, r)), 0.42, 1.15)
		var band := CylinderMesh.new()  # a moulding under its roof
		band.top_radius = r + 0.12
		band.bottom_radius = r + 0.02
		band.height = 0.22
		band.radial_segments = 14
		b._mesh(top, band, at + Vector3(0, y1 - 0.1, 0), STONE, "Stone")
	# a bay window over the door on the first upper floor
	if floors >= 2 and not balcony and _roll(p, "oriel", 2) == 0:
		var storey: Node3D = body.get_node_or_null("Storey1")
		if storey:
			var y: float = b.FLOOR_H + 1.5
			var bay := Vector3(1.8, 1.7, 0.6)
			b._box(storey, Vector3(bay.x, 0.25, bay.z), Vector3(0, y - bay.y / 2.0 - 0.12, half.z + bay.z / 2.0), STONE, false, "Stone")  # its sill
			for sx: float in [-1.0, 1.0]:  # corner posts
				b._box(storey, Vector3(0.14, bay.y, 0.14), Vector3(sx * (bay.x / 2.0 - 0.07), y, half.z + bay.z - 0.07), TRIM, false)
				b._box(storey, Vector3(0.06, bay.y - 0.2, bay.z - 0.1), Vector3(sx * (bay.x / 2.0 - 0.03), y, half.z + bay.z / 2.0), "#2a3038", false, "Glass")  # side panes
			b._box(storey, Vector3(bay.x - 0.25, bay.y - 0.2, 0.05), Vector3(0, y, half.z + bay.z - 0.03), "#2a3038", false, "Glass")
			b._box(storey, Vector3(0.06, bay.y, 0.06), Vector3(0, y, half.z + bay.z - 0.01), TRIM, false)  # the middle bar
			var bay_box := BoxShape3D.new()
			bay_box.size = Vector3(bay.x, bay.y + 0.4, bay.z)
			b._shape(body, bay_box, Vector3(0, y, half.z + bay.z / 2.0))
			b_slab(b, storey, Vector3(bay.x + 0.2, 0.1, bay.z + 0.35), Vector3(0, y + bay.y / 2.0 + 0.1, half.z + bay.z / 2.0), 0.0, p.roof, rtex)  # its little roof
			var corbel := CylinderMesh.new()  # held up by a stone bracket
			corbel.top_radius = 0.5
			corbel.bottom_radius = 0.1
			corbel.height = 0.6
			corbel.radial_segments = 8
			b._mesh(storey, corbel, Vector3(0, y - bay.y / 2.0 - 0.55, half.z + 0.3), STONE, "Stone")
	if flat:
		return
	# a front gable over the door (gable roofs whose ridge runs along the street)
	if roof_kind(p) == "gable" and _roll(p, "ridge", 3) == 0 and _roll(p, "frontgable", 2) == 0:
		var rise := clampf(half.z * 0.65, 1.6, 4.2) * 0.85
		var w := minf(size.x * 0.4, 4.0)
		var prism := PrismMesh.new()
		prism.size = Vector3(w + 0.6, rise, half.z + 0.6)
		b._mesh(top, prism, Vector3(0, size.y + rise / 2.0, half.z / 2.0 + 0.3), p.roof, rtex)
		var face := PrismMesh.new()  # its wall-coloured end
		face.size = Vector3(w, rise * 0.92, 0.12)
		b._mesh(top, face, Vector3(0, size.y + rise * 0.46, half.z + 0.02), p.color, wall)
		little_window(b, top, Transform3D(Basis(), Vector3(0, size.y + rise * 0.32, half.z + 0.08)), 0.7, 0.85)
		_solid_prism(top, Vector3(0, size.y + rise / 2.0, half.z / 2.0 + 0.3), Basis(), Vector3(w + 0.6, rise, half.z + 0.6))
	# dormers: little windowed gables poking out of a gable roof's slopes
	elif roof_kind(p) == "gable" and _roll(p, "dormer", 3) == 0:
		var across := _roll(p, "ridge", 3) == 0
		var span := half.z if across else half.x
		var rise := clampf(span * 0.65, 1.6, 4.2)
		var turn := Basis(Vector3.UP, PI / 2.0 if across else 0.0)
		for s: float in [-1.0, 1.0]:
			var x := s * span * 0.5
			var base := size.y + rise * 0.5
			var c := turn * Vector3(x, 0, 0) + Vector3(0, base + 0.45, 0)
			var out := turn * Vector3(s, 0, 0)
			b._box(top, (turn * Vector3(1.2, 1.0, 1.3)).abs(), c, p.color, false, wall)
			little_window(b, top, Transform3D(turn * Basis(Vector3.UP, s * PI / 2.0), c + out * 0.6 + Vector3(0, 0.05, 0)), 0.72, 0.7)
			var cap := PrismMesh.new()
			cap.size = Vector3(1.6, 0.6, 1.4)
			var mi := MeshInstance3D.new()
			mi.mesh = b._share(cap)
			mi.transform = Transform3D(turn * Basis(Vector3.UP, PI / 2.0), c + Vector3(0, 0.8, 0))
			mi.material_override = b._material(p.roof, rtex)
			top.add_child(mi)
			_solid(top, (turn * Vector3(1.2, 1.0, 1.3)).abs(), c)  # (hitboxes: what you see stops you, 2026-12-14)
			_solid_prism(top, c + Vector3(0, 0.8, 0), turn * Basis(Vector3.UP, PI / 2.0), Vector3(1.6, 0.6, 1.4))


## Hitboxes on the roof's own body (Top/Roof, made by _roof_solid): what you see on a roof is what you stand on or
## bump into (developer, 2026-12-14: "every plan drawn must match the hitboxes").
static func _roof_body(top: Node3D) -> StaticBody3D:
	return top.get_node_or_null("Roof") as StaticBody3D


static func _solid(top: Node3D, size: Vector3, at: Vector3) -> void:
	var body := _roof_body(top)
	if body == null:
		return
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position = at
	body.add_child(col)


## A prism like PrismMesh (`size`, the ridge along its z), turned by `basis`, centred at `at`.
static func _solid_prism(top: Node3D, at: Vector3, basis: Basis, size: Vector3) -> void:
	var h := size / 2.0
	var pts := PackedVector3Array()
	for z: float in [-h.z, h.z]:
		pts.append(at + basis * Vector3(-h.x, -h.y, z))
		pts.append(at + basis * Vector3(h.x, -h.y, z))
		pts.append(at + basis * Vector3(0, h.y, z))
	_solid_points(top, pts)


static func _solid_points(top: Node3D, pts: PackedVector3Array) -> void:
	var body := _roof_body(top)
	if body == null:
		return
	var col := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	col.shape = shape
	body.add_child(col)


# ---------------------------------------------------------------- tiled roofs (2026-12-17, developer: "rebuild the building parts,
# way more realistic, with many more triangles, less blocky")
## A roof face as real tiles: courses that step down over the one below (a shadow line each), and on clay roofs rows of
## half-round barrel tiles. Local frame: +x up the slope from 0 (eave) to `run` (top), z across, the face's width going
## from w0 at the eave to w1 at the top (a hip's end is a triangle or trapezoid). Built once per size, shared by every
## house with that roof. Drawn within TILE_RANGE; beyond, the old smooth slab.
const TILE_RANGE := 40.0
const COURSE := 0.34
const BARREL := 0.26
static var _tile_faces := {}
## How much of the picture one course covers (its columns, its rows): tools/surfaces.json.
const TILE_UV := {"Tiles": Vector2(0.34 / (0.26 * 23.0), 1.0 / 14.0), "Slate": Vector2(1.0 / 11.0, 1.0 / 11.0), "Shingles": Vector2(1.0 / 13.0, 1.0 / 13.0)}


static func tile_face(run: float, w0: float, w1: float, barrel: bool) -> ArrayMesh:
	run = snappedf(run, 0.5)  # (half-metre steps: fewer different roofs to build while you walk)
	w0 = snappedf(w0, 0.5)
	w1 = snappedf(w1, 0.5)
	var key := "%d_%d_%d_%s" % [roundi(run * 2.0), roundi(w0 * 2.0), roundi(w1 * 2.0), barrel]
	if _tile_faces.has(key):
		return _tile_faces[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lip := 0.045
	var courses := maxi(1, int(run / COURSE))
	var cl := run / courses
	for i in courses:
		var x0 := i * cl
		var x1 := x0 + cl
		var h0 := lerpf(w0, w1, x0 / run) * 0.5
		var h1 := lerpf(w0, w1, x1 / run) * 0.5
		if h0 < 0.02 and h1 < 0.02:
			continue
		# the course: from its raised lower edge (it lies over the course below) down to the next one up
		_tq(st, Vector3(x0, lip, -h0), Vector3(x0, lip, h0), Vector3(x1, 0.0, h1), Vector3(x1, 0.0, -h1))
		_tq(st, Vector3(x0, 0.0, -h0), Vector3(x0, 0.0, h0), Vector3(x0, lip, h0), Vector3(x0, lip, -h0))  # its edge
		if barrel:  # half-round tiles running up the slope, each course's own row
			var n := int(h0 * 2.0 / BARREL)
			for k in n:
				var z := -h0 + (k + 0.5) * (h0 * 2.0 / n)
				if absf(z) > h1 + 0.05:
					continue
				var r := BARREL * 0.42
				const SEG := 3
				for s in SEG:
					var a0 := PI * float(s) / SEG
					var a1 := PI * float(s + 1) / SEG
					var p0 := Vector3(0, sin(a0) * r, cos(a0) * r)
					var p1 := Vector3(0, sin(a1) * r, cos(a1) * r)
					_tq(st, Vector3(x0, lip, z) + p0, Vector3(x0, lip, z) + p1, Vector3(x1, 0.0, z) + p1, Vector3(x1, 0.0, z) + p0)
					st.set_normal(Vector3(-1, 0, 0))
					st.set_uv(Vector2(z, -x0) / COURSE)
					st.add_vertex(Vector3(x0, lip, z))  # the open end you see from below the eave
					st.add_vertex(Vector3(x0, lip, z) + p1)
					st.add_vertex(Vector3(x0, lip, z) + p0)
	# (normals written per face in _tq)
	var m := st.commit()
	_tile_faces[key] = m
	return m


static func _tq(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	# the face's own normal, written here (generate_normals on every new roof size cost frames while walking): up the
	# roof, or down the slope for the course edges and tile ends
	var n := (c - a).cross(b - a).normalized()
	if n.y < -0.01 or (absf(n.y) <= 0.01 and n.x > 0.0):
		n = -n
	st.set_normal(n)
	for v: Vector3 in [a, c, b, a, d, c]:
		st.set_uv(Vector2(v.z, -v.x - v.y) / COURSE)  # (counted in tiles: the picture's own tiles lie on these)
		st.add_vertex(v)


## Thatch lies a foot thick and has no tiles.
static func thick(p: Dictionary) -> float:
	return 0.36 if roof_tex(p) == "Thatch" else 0.16


## Puts a tiled face on a roof slope (named, so the house's box merging leaves it alone); the slab stays under it.
static func _tiles_over(b: Node3D, parent: Node3D, mesh: ArrayMesh, xf: Transform3D, p: Dictionary) -> void:
	if roof_tex(p) == "Thatch":
		return
	var mi := MeshInstance3D.new()
	mi.name = "Tiles%d" % parent.get_child_count()  # (unique: a repeated name becomes an "@" name, and those get merged)
	mi.mesh = mesh
	mi.transform = xf
	mi.material_override = b._material(p.roof, roof_tex(p), false, TILE_UV.get(roof_tex(p), Vector2.ZERO))
	mi.visibility_range_end = TILE_RANGE
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # (the slab under it casts the roof's shadow)
	parent.add_child(mi)
