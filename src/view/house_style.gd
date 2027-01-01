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
	"harbour": [["Plaster", 4], ["PaintedPlaster", 2], ["Brick", 3], ["OldBrick", 3], ["OffBrick", 3], ["Rubble", 2], ["YellowBrick", 1], ["PaintedBoards", 2]],
	"whitewash": [["Plaster", 9], ["PaintedPlaster", 4], ["Coral", 4], ["WarmBlocks", 2], ["OffBrick", 1]],
	"thatch": [["Plaster", 6], ["PaintedPlaster", 3], ["PaintedPlanks", 4], ["EarthPlaster", 3], ["GreyBoards", 2], ["Siding", 2]],
	"northern": [["PaintedBoards", 7], ["GreyBoards", 4], ["TarredBoards", 3], ["Rubble", 3], ["Layered", 3]],
	"adobe": [["EarthPlaster", 9], ["Plaster", 5], ["WarmBlocks", 3], ["PaintedPlaster", 3]],
	"blackstone": [["DarkRubble", 7], ["Layered", 4], ["Ashlar", 3], ["OldBrick", 3], ["Plaster", 3]],
}
## ... and roofs with (pitched ones; the dry lands' flat roofs are _parapet's).
const ROOFS_OF := {
	"harbour": [["Tiles", 7], ["Slate", 4], ["Shingles", 4], ["MossyTiles", 5]], "whitewash": [["Tiles", 14], ["MossyTiles", 6]], "thatch": [["Thatch", 17], ["Shingles", 3]],
	"northern": [["Shingles", 8], ["Slate", 4], ["Turf", 5], ["BoardRoof", 3]], "adobe": [["Tiles", 20]], "blackstone": [["Slate", 9], ["Tiles", 6], ["MossyTiles", 5]],
}
## The colours they wash and paint their walls with (natural pigments: docs/STYLE.md).
const PAINTS_OF := {
	"harbour": ["#cdbd9e", "#c2a878", "#b98a6a", "#9fa58c", "#a4aeb0", "#c9a79a", "#d6cbb4", "#b9a06a", "#8f9a9c", "#a8604a"],
	"whitewash": ["#e6dfd0", "#eae4d6", "#ddd4c2", "#e2cfa8", "#d9b89a", "#bfcbd0", "#dccaa0", "#e6dfd0"],
	"thatch": ["#b59a72", "#c4aa7c", "#a8855a", "#9a9468", "#b8794e", "#cbb68c", "#a68c68"],
	"northern": ["#7c3a2c", "#8a7a4a", "#55606a", "#4f5a48", "#6a5644", "#8a8478", "#8f4a34", "#3f4a54"],
	"adobe": ["#c4a07c", "#b5764e", "#cfae8a", "#a8583c", "#c99a5e", "#d8bd98", "#b98f7a"],
	"blackstone": ["#504f54", "#5c5a58", "#6a5a50", "#46454a", "#7a6f66", "#5f5248"],
}
## ... and their doors and shutters.
const SHUTTERS_OF := {
	"harbour": ["#4d6075", "#556b5c", "#7a4a40", "#6b5038", "#857052", "#3f4a54", "#8a5a34"], "whitewash": ["#4a6a86", "#5c7c93", "#6f8f86", "#3f5f7a", "#8a6a42", "#a8683c"],
	"thatch": ["#7a5a38", "#8a6a42", "#6d7a4c", "#a0643a", "#5f6f62"], "northern": ["#7a2f24", "#3f5548", "#b08a3a", "#46586a", "#5c4a3a"],
	"adobe": ["#5f7a78", "#8a5a34", "#6b4a34", "#a06a3a", "#4f6a74"], "blackstone": ["#6b2f2a", "#4a4038", "#5a4a3a", "#7a5a34", "#3f4a48"],
}


## The house as its people finished it: culture, wall colour and paint chosen from its name (2026-12-29). What the world plan
## says of it (its colour there tells who built it) stays as it was, so no seed's world changes.
static func skin(p: Dictionary) -> Dictionary:
	var c := culture(p)
	if p.has("culture") or p.get("kind", "") == "marine" or not (_cultures.has(String(p.get("color", ""))) or str(p.get("name", "")).begins_with("GenHouse")):
		return p
	var out := p.duplicate()
	out.culture = c
	var paints: Array = PAINTS_OF[c]
	out.color = paints[_roll(p, "paint", paints.size())]
	return out


static func shutter_of(p: Dictionary) -> String:
	var l: Array = SHUTTERS_OF.get(p.get("culture", ""), SHUTTERS)
	return l[_roll(p, "shutter", l.size())]


static var _cultures := {}


## The culture that built this house: its wall colour says so (every culture has its own palette).
static func culture(p: Dictionary) -> String:
	if p.has("culture"):
		return p.culture
	if _cultures.is_empty():
		var all: Dictionary = preload("res://src/sim/data.gd").load_json("res://data/worldgen.json").cultures
		for c: String in all:
			if all[c] is Dictionary:
				for w: String in all[c].walls:
					_cultures[w] = c
	return _cultures.get(String(p.get("color", "")), "harbour")


## Clay tiles or slate.
static func roof_tex(p: Dictionary) -> String:
	var r := _roll(p, "rooftex", 20)
	for kind: Array in ROOFS_OF.get(culture(p), ROOFS_OF.harbour):
		r -= int(kind[1])
		if r < 0:
			return kind[0]
	return "Tiles"


## "flat" (the culture's own), "hip" (four slopes) or "gable", with the ridge along or across the street.
static func roof_kind(p: Dictionary) -> String:
	if p.get("roof_style", "pitched") == "flat":
		if p.get("kind", "") == "marine" or _roll(p, "pitched", 10) >= {"whitewash": 4, "adobe": 2}.get(culture(p), 0):
			return "flat"
	return "hip" if _roll(p, "roof", 4) == 0 else "gable"


## `b` is the island builder; `body` the house; `top` the node holding what is hidden while you're inside.
## How steep this house's roof is: from squat to sharp, so no two ridges along a street run alike.
static func pitch(p: Dictionary) -> float:
	return 0.4 + 0.01 * _roll(p, "pitch", 81)


static func dress(b: Node3D, body: Node3D, top: Node3D, p: Dictionary) -> void:
	var size := Vector3(p.size[0], p.size[1], p.size[2])
	var half := size / 2.0
	var floors := maxi(int(p.get("floors", 1)), 1)
	var flat := roof_kind(p) == "flat"
	var framed := not flat and _roll(p, "frame", 5) < 2
	var shutter := shutter_of(p)

	# (windows, timber framing, corner stones, sills, bands, cornices: the facade kit builds them, facade.gd, from the
	# house's seed; here only the door, the roof and the bigger pieces)
	_door(b, body, half, shutter, p)
	if floors > 1 and _roll(p, "balcony", 3) == 0:
		_balcony(b, body.get_node("Storey1"), half, b.FLOOR_H, body)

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


## Which doors and which dress round them each people like (2026-12-29: every house of the world had the one same door).
const DOORS_OF := {"harbour": ["plank", "panel", "panel", "stud", "brace", "dutch"], "whitewash": ["plank", "panel", "brace", "panel", "slat"], "thatch": ["plank", "brace", "slat", "dutch"],
	"northern": ["plank", "brace", "panel", "dutch"], "adobe": ["stud", "plank", "slat", "panel"], "blackstone": ["stud", "panel", "stud", "plank"]}
const FRAMES_OF := {"harbour": ["hood", "stone", "pediment", "awning", "tiles", "stone", "plain"], "whitewash": ["border", "arch", "vine", "awning", "stone", "tiles"], "thatch": ["porch", "hood", "vine", "plain"],
	"northern": ["porch", "hood", "gable", "gable"], "adobe": ["beam", "arch", "awning", "border", "vine", "beam"], "blackstone": ["stone", "pediment", "arch", "stone", "hood"]}


## The dress round a door, the doorstep, and the door itself, standing shut in its frame.
static func _door(b: Node3D, body: Node3D, half: Vector3, paint: String, p: Dictionary) -> void:
	var w: float = b.DOOR.x
	var h: float = b.DOOR.y
	var z := half.z + 0.06
	var folk: String = p.get("culture", "")
	var kinds: Array = FRAMES_OF.get(folk, ["hood"])
	var kind: String = kinds[_roll(p, "doorframe", kinds.size())]
	var stone: String = {"adobe": "#b39a78", "whitewash": "#c9bfa8", "blackstone": "#5f5c5c"}.get(folk, "#9a9286")
	b._box(body, Vector3(w + 0.4, 0.08, 0.55), Vector3(0, 0.04, half.z + 0.28), STONE, false, "Rock058")  # step
	if kind in ["hood", "gable", "porch", "vine", "tiles", "awning", "plain"]:  # a wooden frame
		for side in [-1.0, 1.0]:
			b._box(body, Vector3(0.16, h, 0.16), Vector3(side * (w / 2.0 + 0.08), h / 2.0, z), TRIM, false)
		b._box(body, Vector3(w + 0.5, 0.2, 0.2), Vector3(0, h + 0.1, z), TRIM, false)
	else:  # dressed stone, or a painted band
		var wide := 0.24 if kind != "border" else 0.3
		var deep := 0.12 if kind != "border" else 0.05
		var color := stone if kind != "border" else paint
		var tex := "Stone" if kind != "border" else "PaintedPlaster"
		for side in [-1.0, 1.0]:
			b._box(body, Vector3(wide, h, deep), Vector3(side * (w + wide) / 2.0, h / 2.0, half.z + deep / 2.0), color, false, tex)
			if kind in ["stone", "pediment"]:  # their feet and shoulders
				b._box(body, Vector3(wide + 0.1, 0.3, deep + 0.06), Vector3(side * (w + wide) / 2.0, 0.15, half.z + deep / 2.0 + 0.02), color, false, tex)
				b._box(body, Vector3(wide + 0.1, 0.12, deep + 0.06), Vector3(side * (w + wide) / 2.0, h - 0.06, half.z + deep / 2.0 + 0.02), color, false, tex)
		if kind != "beam":
			b._box(body, Vector3(w + wide * 2.0, 0.26, deep), Vector3(0, h + 0.13, half.z + deep / 2.0), color, false, tex)
	match kind:
		"hood":
			_brackets(b, body, half, w, h, 0.5)
			b._box(body, Vector3(w + 0.9, 0.12, 0.85), Vector3(0, h + 0.48, half.z + 0.4), TRIM, false)
		"stone":
			b._box(body, Vector3(0.26, 0.4, 0.2), Vector3(0, h + 0.16, half.z + 0.1), stone, false, "Stone")  # keystone
			b._box(body, Vector3(w + 0.8, 0.1, 0.3), Vector3(0, h + 0.36, half.z + 0.15), stone, false, "Stone")
		"pediment":
			b._box(body, Vector3(w + 0.9, 0.1, 0.32), Vector3(0, h + 0.32, half.z + 0.16), stone, false, "Stone")
			var prism := PrismMesh.new()
			prism.size = Vector3(w + 0.9, 0.55, 0.24)
			_slab(b, body, prism, Transform3D(Basis(), Vector3(0, h + 0.64, half.z + 0.12)), stone, "Stone")
			prism = PrismMesh.new()
			prism.size = Vector3(w + 0.4, 0.36, 0.05)
			_slab(b, body, prism, Transform3D(Basis(), Vector3(0, h + 0.58, half.z + 0.255)), Color(stone).darkened(0.25).to_html(false).insert(0, "#"), "Stone")
		"arch":  # wedge stones in a half ring over the lintel, the field in it painted
			var r := w / 2.0 + 0.12
			for k in 9:
				var a := PI * (k + 0.5) / 9.0
				var box := BoxMesh.new()
				box.size = Vector3(0.28, r * PI / 9.0 * 1.02, 0.16 if k != 4 else 0.24)
				_slab(b, body, box, Transform3D(Basis(Vector3.BACK, a), Vector3(cos(a) * r, h + 0.26 + sin(a) * r, half.z + 0.06)), stone, "Stone")
		"beam":  # one heavy timber, its ends well past the opening
			b._box(body, Vector3(w + 1.1, 0.3, 0.34), Vector3(0, h + 0.15, half.z + 0.08), TRIM, false)
			for side in [-1.0, 1.0]:
				b._box(body, Vector3(0.2, 0.2, 0.5), Vector3(side * (w / 2.0 + 0.3), h + 0.4, half.z + 0.14), TRIM, false)
		"border":
			b._box(body, Vector3(0.5, 0.16, 0.05), Vector3(0, h + 0.33, half.z + 0.025), paint, false, "PaintedPlaster")
			b._box(body, Vector3(0.22, 0.14, 0.05), Vector3(0, h + 0.47, half.z + 0.025), paint, false, "PaintedPlaster")
		"tiles", "gable", "porch":
			var out := 1.15 if kind == "porch" else 0.95
			_brackets(b, body, half, w, h, out * 0.8)
			var tex := roof_tex(p)
			if kind == "tiles":  # one slope down from the wall
				var tilt := Basis(Vector3.RIGHT, 0.5)
				var box := BoxMesh.new()
				box.size = Vector3(w + 1.1, 0.07, out + 0.15)
				_slab(b, body, box, Transform3D(tilt, Vector3(0, h + 0.62, half.z + out * 0.45)), p.roof, tex)
				_tiles_over(b, body, tile_face(out + 0.15, w + 1.1, w + 1.1, tex in ["Tiles", "MossyTiles"], tex == "Thatch"), Transform3D(tilt * Basis(Vector3.UP, PI / 2.0), Vector3(0, h + 0.62, half.z + out * 0.45) + tilt * Vector3(0, 0.04, (out + 0.15) / 2.0)), p)
			else:  # a little gable
				var span := w / 2.0 + 0.45
				var rise := 0.62
				for side: float in [-1.0, 1.0]:
					var box := BoxMesh.new()
					box.size = Vector3(sqrt(span * span + rise * rise) + 0.12, 0.09 if tex != "Thatch" else 0.2, out + 0.2)
					_slab(b, body, box, Transform3D(Basis(Vector3.BACK, -side * atan2(rise, span)), Vector3(side * span / 2.0, h + 0.36 + rise / 2.0, half.z + out / 2.0)), p.roof, tex)
				b._box(body, Vector3(span * 2.0, 0.12, 0.1), Vector3(0, h + 0.38, half.z + out - 0.05), TRIM, false)
				b._box(body, Vector3(0.1, rise, 0.08), Vector3(0, h + 0.38 + rise / 2.0, half.z + out - 0.05), TRIM, false)
				if folk == "northern":  # the bargeboards run on past the ridge and cross
					for side: float in [-1.0, 1.0]:
						var beam := BoxMesh.new()
						beam.size = Vector3(0.12, sqrt(span * span + rise * rise) + 0.75, 0.05)
						_slab(b, body, beam, Transform3D(Basis(Vector3.BACK, side * atan2(span, rise)), Vector3(side * (span / 2.0 - 0.16), h + 0.46 + rise / 2.0 + 0.12, half.z + out + 0.11)), TRIM, "Wood")
		"awning":  # striped canvas on iron arms
			var n := 6
			var tilt := Basis(Vector3.RIGHT, 0.42)
			for k in n:
				var box := BoxMesh.new()
				box.size = Vector3((w + 0.8) / n, 0.025, 1.25)
				var mi := MeshInstance3D.new()
				mi.mesh = b._share(box)
				mi.transform = Transform3D(tilt, Vector3(-(w + 0.8) / 2.0 + (k + 0.5) * (w + 0.8) / n, h + 0.42, half.z + 0.6))
				mi.material_override = b.PropMaker.material("canvas") if k % 2 == 0 else b._material(paint, "Canvas")
				body.add_child(mi)
			for side: float in [-1.0, 1.0]:
				b._box(body, Vector3(0.03, 0.03, 1.15), Vector3(side * (w / 2.0 + 0.36), h + 0.15, half.z + 0.58), "#2e2a26", false)
		"vine":  # beams out from the wall, a vine lying over them
			_brackets(b, body, half, w, h, 1.0)
			for side: float in [-1.0, 1.0]:
				b._box(body, Vector3(0.1, 0.12, 1.4), Vector3(side * (w / 2.0 + 0.2), h + 0.5, half.z + 0.7), TRIM, false)
			for k in 5:
				b._box(body, Vector3(w + 0.9, 0.07, 0.07), Vector3(0, h + 0.59, half.z + 0.2 + k * 0.28), TRIM, false)
			Growth._put(body, "Vine", Growth.mesh("vine:", 0), [Transform3D(Basis(), Vector3(0, h + 0.66, half.z + 0.05))])
	_door_leaf(b, body, half, paint, p)


static func _brackets(b: Node3D, body: Node3D, half: Vector3, w: float, h: float, out: float) -> void:
	for side: float in [-1.0, 1.0]:
		_brace(b, body, Vector3(side * (w / 2.0 + 0.2), h - 0.35, half.z + 0.08), Vector3(side * (w / 2.0 + 0.2), h + 0.4, half.z + out))


const Growth := preload("res://src/view/house_growth.gd")


## The door itself (art pass, 2026-12-14), on a hinge node that door_swing.gd turns: shut, it swings inward when someone
## walks up. No collider (the doorway never had one). plank: boards and iron straps; panel: a frame and four fields; brace:
## boards and a Z of timber; stud: oak with rows of nails; dutch: cut in two at the waist; slat: laths, air between them.
static func _door_leaf(b: Node3D, body: Node3D, half: Vector3, paint: String, p: Dictionary) -> void:
	var w: float = b.DOOR.x
	var hinge := Node3D.new()
	hinge.name = "DoorHinge"
	hinge.position = Vector3(-w / 2.0, 0.0, half.z - b.WALL * 0.5)
	hinge.add_to_group("door_hinge")
	hinge.set_meta("width", w)
	body.add_child(hinge)
	var lh: float = b.DOOR.y - 0.06
	var mid := w / 2.0
	var kinds: Array = DOORS_OF.get(p.get("culture", ""), ["plank"])
	var kind: String = kinds[_roll(p, "doorleaf", kinds.size())]
	var painted := kind != "stud" and _roll(p, "bare", 5) > 0  # (one in five is left as wood)
	var tex := "PaintedWood" if painted else "Planks037A"
	var color := paint if painted else "#7a5a3a"
	var dark := Color(color).darkened(0.22).to_html(false).insert(0, "#")
	const IRON := "#2e2a26"
	match kind:
		"stud":
			b._box(hinge, Vector3(w - 0.04, lh, 0.08), Vector3(mid, lh / 2.0, 0), "#7a5a3a", false, "Studded")
			for y: float in [0.3, lh / 2.0, lh - 0.3]:
				b._box(hinge, Vector3(w * 0.9, 0.09, 0.03), Vector3(w * 0.47, y, 0.055), IRON, false)
		"panel":
			b._box(hinge, Vector3(w - 0.04, lh, 0.045), Vector3(mid, lh / 2.0, 0), dark, false, tex)
			for face: float in [-1.0, 1.0]:
				for x: float in [0.09, mid, w - 0.09]:
					b._box(hinge, Vector3(0.14, lh, 0.03), Vector3(x, lh / 2.0, face * 0.035), color, false, tex)
				for y: float in [0.11, lh * 0.42, lh - 0.09]:
					b._box(hinge, Vector3(w - 0.04, 0.17, 0.028), Vector3(mid, y, face * 0.035), color, false, tex)
				for x: float in [w * 0.27, w * 0.73]:  # raised fields
					b._box(hinge, Vector3(w * 0.26, lh * 0.18, 0.022), Vector3(x, lh * 0.235, face * 0.028), color, false, tex)
					b._box(hinge, Vector3(w * 0.26, lh * 0.36, 0.022), Vector3(x, lh * 0.69, face * 0.028), color, false, tex)
		"slat":
			for x: float in [0.07, w - 0.07]:
				b._box(hinge, Vector3(0.11, lh, 0.07), Vector3(x, lh / 2.0, 0), color, false, tex)
			for y: float in [0.1, lh * 0.5, lh - 0.08]:
				b._box(hinge, Vector3(w - 0.04, 0.13, 0.06), Vector3(mid, y, 0), color, false, tex)
			var n := 17
			for k in n:
				var y := 0.2 + (lh - 0.36) * k / (n - 1)
				b._box(hinge, Vector3(w - 0.2, 0.075, 0.03), Vector3(mid, y, 0.012), color, false, tex)
			b._box(hinge, Vector3(w - 0.2, lh - 0.2, 0.012), Vector3(mid, lh / 2.0, -0.015), "#1f1a15", false)
		_:
			b._box(hinge, Vector3(w - 0.04, lh, 0.06), Vector3(mid, lh / 2.0, 0), color, false, tex)
			if kind == "brace" or kind == "dutch":
				for face: float in [-1.0, 1.0]:
					for y: float in [0.28, lh * 0.5 - (0.12 if kind == "dutch" else 0.0), lh - 0.26] + ([lh * 0.5 + 0.12] if kind == "dutch" else []):
						b._box(hinge, Vector3(w - 0.12, 0.15, 0.035), Vector3(mid, y, face * 0.045), dark, false, tex)
				for part: Array in ([[0.28, lh * 0.5]] if kind == "dutch" else [[0.28, lh * 0.5], [lh * 0.5, lh - 0.26]]):
					var along := Vector2(w - 0.3, float(part[1]) - float(part[0]) - 0.1)
					var beam := BoxMesh.new()
					beam.size = Vector3(along.length(), 0.13, 0.034)
					_slab(b, hinge, beam, Transform3D(Basis(Vector3.BACK, atan2(along.y, along.x)), Vector3(mid, (float(part[0]) + float(part[1])) / 2.0, 0.045)), dark, tex)
				if kind == "dutch":
					b._box(hinge, Vector3(w - 0.03, 0.02, 0.075), Vector3(mid, lh * 0.5, 0), "#1f1a15", false)
			for y: float in [0.35, lh - 0.45]:
				b._box(hinge, Vector3(w * 0.8, 0.07, 0.03), Vector3(w * 0.42, y, 0.075 if kind != "plank" else 0.045), IRON, false)  # iron straps
				b._box(hinge, Vector3(w * 0.8, 0.07, 0.03), Vector3(w * 0.42, y, -0.075 if kind != "plank" else -0.045), IRON, false)
	b._box(hinge, Vector3(0.1, 0.1, 0.1), Vector3(w - 0.2, 1.05, 0.09), IRON, false)  # ring handle, both sides
	b._box(hinge, Vector3(0.1, 0.1, 0.1), Vector3(w - 0.2, 1.05, -0.09), IRON, false)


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


static func _balcony(b: Node3D, storey: Node3D, half: Vector3, base: float, body: Node3D) -> void:
	var wide := minf(half.x * 1.1, 4.0)
	for s: Array in [[Vector3(wide, 0.14, 1.0), Vector3(0, base + 0.05, half.z + 0.5)], [Vector3(wide, 1.05, 0.09), Vector3(0, base + 0.57, half.z + 0.96)],
			[Vector3(0.09, 1.05, 1.0), Vector3(-wide / 2.0, base + 0.57, half.z + 0.5)], [Vector3(0.09, 1.05, 1.0), Vector3(wide / 2.0, base + 0.57, half.z + 0.5)]]:  # floor and rails stop you
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = s[0]
		col.shape = shape
		col.position = s[1]
		body.add_child(col)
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
	var rise := clampf(span * pitch(p), 1.4, 5.5)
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
		_tiles_over(b, roof, tile_face(run.length(), w, w, roof_tex(p) in ["Tiles", "MossyTiles"], roof_tex(p) == "Thatch"), Transform3D(bas, mid + bas * Vector3(-run.length() / 2.0, 0.08, 0.0)), p)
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
		_tiles_over(b, top, tile_face(low.distance_to(high), ec * 2.0, tc * 2.0, roof_tex(p) in ["Tiles", "MossyTiles"], roof_tex(p) == "Thatch"), Transform3D(bas, low + bas.y * 0.03), p)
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
		var rise := clampf(span * pitch(p), 1.4, 5.5)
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


## A flat roof and what stands round its edge (2026-12-29: every one of them had the same teeth): a low wall, teeth, stepped
## corners, a stone balustrade, a curved front, a dome, or a terrace with beams and a vine.
const TOPS_OF := {"whitewash": ["low", "dome", "rail", "terrace", "mission", "low", "terrace"], "adobe": ["steps", "low", "steps", "teeth", "terrace", "mission"]}


static func _parapet(b: Node3D, top: Node3D, p: Dictionary, half: Vector3) -> void:
	var y := half.y * 2.0
	var c := String(p.color)
	var tex := wall_tex(p) if wall_tex(p) in ["Plaster", "PaintedPlaster", "EarthPlaster"] else "Plaster007"
	# (2026-12-17) the deck is plastered earth, a shade darker than the walls (it was the culture's paint colour: flat plates)
	b._box(top, Vector3(half.x * 2.0 + 0.3, 0.25, half.z * 2.0 + 0.3), Vector3(0, y + 0.12, 0), (Color(c) * 0.82).to_html(false), false, "Plaster007")
	for k in 3:  # rain spouts through the parapet
		b._box(top, Vector3(0.14, 0.12, 0.55), Vector3(-half.x * 0.6 + half.x * 0.6 * k, y + 0.3, half.z + 0.3), "#8a6a4a", false)
	var kinds: Array = TOPS_OF.get(p.get("culture", ""), ["teeth"])
	var kind: String = kinds[_roll(p, "top", kinds.size())]
	var tall := {"rail": 0.18, "dome": 0.3}.get(kind, 0.45) as float
	for side in [-1.0, 1.0]:
		b._box(top, Vector3(half.x * 2.0 + 0.3, tall, 0.22), Vector3(0, y + 0.22 + tall / 2.0, side * half.z), c, false, tex)
		b._box(top, Vector3(0.22, tall, half.z * 2.0), Vector3(side * half.x, y + 0.22 + tall / 2.0, 0), c, false, tex)
		if kind in ["low", "terrace", "mission"]:  # a coping of flat stones or squares of baked clay
			b._box(top, Vector3(half.x * 2.0 + 0.42, 0.07, 0.36), Vector3(0, y + 0.25 + tall, side * half.z), "#a8694a", false, "Terracotta")
			b._box(top, Vector3(0.36, 0.07, half.z * 2.0), Vector3(side * half.x, y + 0.25 + tall, 0), "#a8694a", false, "Terracotta")
	match kind:
		"teeth":
			var teeth := int(half.x * 2.0 / 1.2)
			for side in [-1.0, 1.0]:
				for i in teeth + 1:
					b._box(top, Vector3(0.45, 0.35, 0.26), Vector3(-half.x + half.x * 2.0 * i / maxi(teeth, 1), y + 0.85, side * half.z), c, false, tex)
		"steps":
			for x: float in [-1.0, 1.0]:
				for z: float in [-1.0, 1.0]:
					for k in 3:
						b._box(top, Vector3(1.5 - k * 0.45, 0.24, 0.24), Vector3(x * (half.x - (1.5 - k * 0.45) / 2.0 + 0.12), y + 0.67 + 0.12 + k * 0.24, z * half.z), c, false, tex)
						b._box(top, Vector3(0.24, 0.24, 1.5 - k * 0.45), Vector3(x * half.x, y + 0.67 + 0.12 + k * 0.24, z * (half.z - (1.5 - k * 0.45) / 2.0 + 0.12)), c, false, tex)
		"rail":
			var post := CylinderMesh.new()
			post.top_radius = 0.055
			post.bottom_radius = 0.085
			post.height = 0.55
			post.radial_segments = 7
			post.rings = 1
			for w: Array in [[Vector3(0, 0, half.z), Vector3.RIGHT, half.x], [Vector3(0, 0, -half.z), Vector3.RIGHT, half.x], [Vector3(half.x, 0, 0), Vector3.BACK, half.z], [Vector3(-half.x, 0, 0), Vector3.BACK, half.z]]:
				var n := int(float(w[2]) * 2.0 / 0.42)
				for i in range(1, n):
					b._mesh(top, post, w[0] + w[1] * (-float(w[2]) + float(w[2]) * 2.0 * i / n) + Vector3(0, y + 0.67, 0), "#c9bfa8", "Stone")
				b._box(top, (w[1] as Vector3).abs() * (float(w[2]) * 2.0 + 0.2) + Vector3(0.24, 0.12, 0.24) * (Vector3.ONE - (w[1] as Vector3).abs()), w[0] + Vector3(0, y + 1.0, 0), "#c9bfa8", false, "Stone")
			for x: float in [-1.0, 1.0]:
				for z: float in [-1.0, 1.0]:
					b._box(top, Vector3(0.34, 0.95, 0.34), Vector3(x * half.x, y + 0.7, z * half.z), "#c9bfa8", false, "Stone")
					b._box(top, Vector3(0.44, 0.1, 0.44), Vector3(x * half.x, y + 1.2, z * half.z), "#c9bfa8", false, "Stone")
		"mission":  # the front wall rises in a curve, a small window in it
			var pts: Array = []
			var wide := half.x + 0.12
			for k in 25:
				var u := -1.0 + k / 12.0
				var a := absf(u)
				pts.append(Vector2(u * wide, 0.05 + (1.75 * sqrt(maxf(1.0 - pow(a / 0.42, 2.0), 0.0)) if a < 0.42 else 0.0) + 0.75 * (1.0 - smoothstep(0.38, 0.86, a))))
			_slab(b, top, _profile(pts, 0.3), Transform3D(Basis(), Vector3(0, y + 0.6, half.z)), c, tex)
			little_window(b, top, Transform3D(Basis(), Vector3(0, y + 1.6, half.z + 0.16)), 0.45, 0.6)
			_solid(top, Vector3(half.x * 0.8, 2.4, 0.3), Vector3(0, y + 1.7, half.z))
		"dome":
			var r := minf(half.x, half.z) * 0.62
			var drum := CylinderMesh.new()
			drum.top_radius = r
			drum.bottom_radius = r
			drum.height = 0.7
			drum.radial_segments = 20
			b._mesh(top, drum, Vector3(0, y + 0.55, 0), c, tex)
			var dome := SphereMesh.new()
			dome.radius = r
			dome.height = r * 0.95
			dome.is_hemisphere = true
			dome.radial_segments = 24
			dome.rings = 9
			b._mesh(top, dome, Vector3(0, y + 0.9, 0), (["#e6dfd0", "#5c7c93", "#a8694a"] as Array)[_roll(p, "domecolor", 3)], "Plaster")
			b._box(top, Vector3(0.1, 0.6, 0.1), Vector3(0, y + 0.9 + r * 0.95 + 0.25, 0), "#2e2a26", false)
			var solid := PackedVector3Array()
			for ring: Array in [[1.0, 0.2], [1.0, 0.9], [0.75, 0.9 + r * 0.63], [0.3, 0.9 + r * 0.9]]:
				for k in 10:
					solid.append(Vector3(cos(k * TAU / 10.0) * r * float(ring[0]), y + float(ring[1]), sin(k * TAU / 10.0) * r * float(ring[0])))
			_solid_points(top, solid)
		"terrace":  # somewhere to sit in the evening
			var at := Vector3(-half.x * 0.35, y + 0.25, half.z * 0.25)
			for x: float in [-1.0, 1.0]:
				for z: float in [-0.7, 0.7]:
					b._box(top, Vector3(0.12, 2.2, 0.12), at + Vector3(x, 1.1, z), TRIM, false)
				b._box(top, Vector3(0.1, 0.12, 2.0), at + Vector3(x, 2.25, 0), TRIM, false)
			for k in 6:
				b._box(top, Vector3(2.6, 0.07, 0.07), at + Vector3(0, 2.34, -0.75 + k * 0.3), TRIM, false)
			Growth._put(top, "TerraceVine", Growth.mesh("vine:", 0), [Transform3D(Basis(), at + Vector3(0, 2.42, -0.7))])
			for k in 4:  # pots with something in them
				var spot := Vector3([half.x - 0.5, half.x - 0.5, -half.x + 0.5, 0.4][k], y + 0.25, [half.z - 0.5, -half.z * 0.2, half.z - 0.5, half.z - 0.45][k])
				var pot := CylinderMesh.new()
				pot.top_radius = 0.2
				pot.bottom_radius = 0.13
				pot.height = 0.36
				pot.radial_segments = 10
				b._mesh(top, pot, spot + Vector3(0, 0.18, 0), "#a5583a", "EarthPlaster")
				Growth._put(top, "Pot%d" % k, Growth.mesh("weeds:tropical", k % 3), [Transform3D(Basis(Vector3.UP, k * 1.3), spot + Vector3(0, 0.34, 0))])


## A flat shape (its upper edge given, from left to right, down to 0) as thick as a wall, standing up.
static func _profile(edge: Array, thick_: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_uv(Vector2.ZERO)
	var quad := func(a: Vector3, b2: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
		st.set_normal(n)
		for v: Vector3 in ([a, c, b2, a, d, c] if (b2 - a).cross(c - a).dot(n) > 0.0 else [a, b2, c, a, c, d]):
			st.add_vertex(v)
	for k in edge.size() - 1:
		var p0: Vector2 = edge[k]
		var p1: Vector2 = edge[k + 1]
		for s: float in [-1.0, 1.0]:
			var z := s * thick_ / 2.0
			quad.call(Vector3(p0.x, 0, z), Vector3(p1.x, 0, z), Vector3(p1.x, p1.y, z), Vector3(p0.x, p0.y, z), Vector3(0, 0, s))
		var d2 := (p1 - p0).normalized()
		quad.call(Vector3(p0.x, p0.y, -thick_ / 2.0), Vector3(p1.x, p1.y, -thick_ / 2.0), Vector3(p1.x, p1.y, thick_ / 2.0), Vector3(p0.x, p0.y, thick_ / 2.0), Vector3(-d2.y, d2.x, 0))
	st.index()
	return st.commit()


static func _chimney(b: Node3D, top: Node3D, half: Vector3, side: int, style := "plain", p: Dictionary = {}) -> void:
	var rise := clampf(half.x * pitch(p), 1.4, 5.5)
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
		var r := clampf(minf(half.x, half.z) * (0.24 + 0.01 * _roll(p, "turret_wide", 20)), 0.8, 1.8)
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
		var rise := clampf(half.z * pitch(p), 1.4, 5.5) * 0.85
		var w := minf(size.x * 0.4, 4.0)
		var prism := PrismMesh.new()
		prism.size = Vector3(w + 0.6, rise, half.z + 0.6)
		b._mesh(top, prism, Vector3(0, size.y + rise / 2.0, half.z / 2.0 + 0.3), p.roof, rtex)
		var face := PrismMesh.new()  # its wall-coloured end
		face.size = Vector3(w + 0.2, rise * 0.9, 0.08)  # (in front of the roof's own end: that showed tiles standing upright)
		b._mesh(top, face, Vector3(0, size.y + rise * 0.45, half.z + 0.62), p.color, wall)
		little_window(b, top, Transform3D(Basis(), Vector3(0, size.y + rise * 0.32, half.z + 0.68)), 0.7, 0.85)
		_solid_prism(top, Vector3(0, size.y + rise / 2.0, half.z / 2.0 + 0.3), Basis(), Vector3(w + 0.6, rise, half.z + 0.6))
	# dormers: little windowed gables poking out of a gable roof's slopes
	elif roof_kind(p) == "gable" and _roll(p, "dormer", 3) == 0:
		var across := _roll(p, "ridge", 3) == 0
		var span := half.z if across else half.x
		var rise := clampf(span * pitch(p), 1.4, 5.5)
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
const TILE_UV := {"MossyTiles": Vector2(0.34 / (0.26 * 15.0), 1.0 / 10.0), "Tiles": Vector2(0.34 / (0.26 * 23.0), 1.0 / 14.0), "Slate": Vector2(1.0 / 11.0, 1.0 / 11.0), "Shingles": Vector2(1.0 / 13.0, 1.0 / 13.0)}


static func tile_face(run: float, w0: float, w1: float, barrel: bool, thatch := false) -> ArrayMesh:
	run = snappedf(run, 0.5)  # (half-metre steps: fewer different roofs to build while you walk)
	w0 = snappedf(w0, 0.5)
	w1 = snappedf(w1, 0.5)
	var key := "%d_%d_%d_%s_%s" % [roundi(run * 2.0), roundi(w0 * 2.0), roundi(w1 * 2.0), barrel, thatch]
	if _tile_faces.has(key):
		return _tile_faces[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lip := 0.075 if thatch else 0.045
	var courses := maxi(1, int(run / COURSE))
	var cl := run / courses
	for i in courses:
		var x0 := i * cl
		var x1 := x0 + cl
		var h0 := lerpf(w0, w1, x0 / run) * 0.5
		var h1 := lerpf(w0, w1, x1 / run) * 0.5
		if h0 < 0.02 and h1 < 0.02:
			continue
		# the course: tile by tile, each its own height and a little out of line, over the course below
		var wide := 0.09 if thatch else (BARREL if barrel else 0.24)
		var z0 := -h0 - wide * 0.5 * (i % 2)
		var k0 := 0
		while z0 < h0:
			var knock := sin(i * 12.9898 + k0 * 78.233)
			var a := maxf(z0 + (0.002 if thatch else 0.006), -h0)
			var b := minf(z0 + wide, h0)
			z0 += wide
			k0 += 1
			if b - a < 0.02:
				continue
			var low := x0 - (0.07 + 0.07 * knock if thatch else 0.012 * knock)
			var high := lip * (1.0 + (0.55 if thatch else 0.35) * sin(i * 39.34 + k0 * 11.13))
			var c := clampf(a, -h1, h1)
			var d := clampf(b, -h1, h1)
			_tq(st, Vector3(low, high, a), Vector3(low, high, b), Vector3(x1, 0.0, d), Vector3(x1, 0.0, c))
			_tq(st, Vector3(low, 0.0, a), Vector3(low, 0.0, b), Vector3(low, high, b), Vector3(low, high, a))  # its edge
		if barrel:  # half-round tiles running up the slope, each course's own row
			var n := int(h0 * 2.0 / BARREL)
			for k in n:
				var z := -h0 + (k + 0.5) * (h0 * 2.0 / n)
				if absf(z) > h1 + 0.05:
					continue
				var r := BARREL * 0.42
				const SEG := 6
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
	return {"Thatch": 0.36, "Turf": 0.30}.get(roof_tex(p), 0.16)


## Puts a tiled face on a roof slope (named, so the house's box merging leaves it alone); the slab stays under it.
static func _tiles_over(b: Node3D, parent: Node3D, mesh: ArrayMesh, xf: Transform3D, p: Dictionary) -> void:
	if roof_tex(p) in ["Turf", "BoardRoof"]:
		return
	var mi := MeshInstance3D.new()
	mi.name = "Tiles%d" % parent.get_child_count()  # (unique: a repeated name becomes an "@" name, and those get merged)
	mi.mesh = mesh
	mi.transform = xf
	mi.material_override = b._material(p.roof, roof_tex(p), false, TILE_UV.get(roof_tex(p), Vector2.ZERO))
	mi.visibility_range_end = TILE_RANGE
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # (the slab under it casts the roof's shadow)
	parent.add_child(mi)
