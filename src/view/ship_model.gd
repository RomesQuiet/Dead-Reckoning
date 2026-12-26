extends RefCounted
## Sailing ships built in code (developer, 2026-12-10: "remake many boats so they're realistic"): a planked hull with
## sheer, tumblehome, a raised fo'c'sle and quarterdeck, wales and painted gun strakes, a transom with stern windows,
## rudder, bowsprit, masts, yards, curved sails and standing rigging. No model files. Bow towards -Z, y = 0 is the
## waterline. One shared mesh per kind of ship; each sail is its own node so the helmsman's trim can swing it.

const Floating := preload("res://src/view/floating.gd")
const Cloth := preload("res://src/view/cloth.gd")
const STATIONS := 44  ## hull cross-cuts (was 26: smoother curves, more planking)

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
	"player": {"hull": "#7a4a26", "low": "#2c211a", "wale": "#33241a", "strake": "#a8793f", "trim": "#c9a45a", "sail": "#e9dfc4"},
	"pirate": {"hull": "#3a2a22", "low": "#1d1815", "wale": "#14100e", "strake": "#6e2a20", "trim": "#8d7a55", "sail": "#c4bba6"},
	"navy": {"hull": "#22201f", "low": "#9a5f3c", "wale": "#111010", "strake": "#d9ad45", "trim": "#e8e2d0", "sail": "#f2ecdb"},
	"merchant": {"hull": "#74502f", "low": "#35261b", "wale": "#3f2b1b", "strake": "#b9975e", "trim": "#cdb78a", "sail": "#e6dbbd"},
	"fishing": {"hull": "#5f7268", "low": "#2b2a24", "wale": "#3b3a30", "strake": "#c9c0a2", "trim": "#8a6a44", "sail": "#b9855a"},
}
const WOOD := Color("#6d4a2c")
const DECK_A := Color("#a98255")
const DECK_B := Color("#97724a")
const ROPE := Color("#2a231c")

static var _made := {}  ## "class|livery|length|gundecks" -> the shared meshes
static var _mat: ShaderMaterial
static var _grain: ImageTexture
static var _canvas: ShaderMaterial


## A new "Model" node for one ship. Its meta "helm" is where the helmsman stands (ship space).
static func make(kind: String, length: float, livery: String, gun_decks: int = 0) -> Node3D:
	if not CLASSES.has(kind):
		kind = "sloop"
	var key := "%s|%s|%.1f|%d" % [kind, livery, length, gun_decks]
	if not _made.has(key):
		_made[key] = _build(CLASSES[kind], length, LIVERIES.get(livery, LIVERIES.pirate), gun_decks, livery == "pirate")
	var parts: Dictionary = _made[key]
	var root := Floating.new()
	root.name = "Model"
	root.length = length
	root.beam = length * float(CLASSES[kind].beam)
	root.position.y = -0.1  # the ship node sits at -0.3; the sea at -0.4
	var hull := _instance(parts.hull, "HullMesh")
	root.add_child(hull)
	for i in parts.sails.size():
		var s: Dictionary = parts.sails[i]
		var sail := _instance(s.mesh, "Sail%d" % i)
		if _canvas == null:
			_canvas = Cloth.material(Cloth.SAIL)
			_canvas.set_shader_parameter("weave", Cloth.weave_texture())
			_canvas.set_shader_parameter("woven", true)
		sail.material_override = _canvas
		sail.extra_cull_margin = 1.0
		sail.position = s.at
		sail.set_meta("swing", s.swing)
		sail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # canvas shading itself made dark smears
		root.add_child(sail)
	if parts.ports != null:
		var ports := MultiMeshInstance3D.new()
		ports.name = "GunPorts"
		ports.multimesh = parts.ports
		root.add_child(ports)
	if length >= 17.0 or kind == "boat":  # the lantern on her stern
		const Props := preload("res://src/view/props.gd")
		var c: Dictionary = CLASSES[kind]
		var foot := Vector3(0, _deck(c, length, 1.0) + float(c.rail) + 0.05, length * 0.5 - 0.12)
		if Props.has("lantern"):
			Props.put(root, "lantern", foot, 0.0, false, 1.5 if length >= 17.0 else 0.8)
		preload("res://src/view/sky.gd").pane(root, Vector3(0.15, 0.26, 0.15) if length >= 17.0 else Vector3(0.08, 0.13, 0.08), foot + Vector3(0, 0.29 if length >= 17.0 else 0.15, 0), true, true)
	root.set_meta("helm", parts.helm)
	root.set_meta("kind", kind)  # (ship_life.gd stands the crew on this deck)
	root.set_meta("length", length)
	var masts: Array = []  # [foot of the mast (model space), how high you can climb it]
	for m: Array in CLASSES[kind].masts:
		masts.append([Vector3(0, float(CLASSES[kind].deck), (float(m[0]) - 0.5) * length), length * float(m[1]) * 0.8])
	root.set_meta("masts", masts)
	return root


static func _instance(mesh: ArrayMesh, node_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = _material()
	mi.visibility_range_end = 2500.0
	return mi


static func _material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://src/view/hull.gdshader")  # wood: planks from three sides, wet waterline, grime, rim
		_mat.set_shader_parameter("planks", _planks())
	return _mat


## A procedural plank texture (light, so the livery colours still lead): seams every 16 px, grain streaks, butt joints.
static func _planks() -> ImageTexture:
	if _grain == null:
		var n := 128
		var img := Image.create(n, n, true, Image.FORMAT_RGB8)
		var noise := FastNoiseLite.new()
		noise.frequency = 0.045
		noise.seed = 11
		for y in n:
			var plank := y / 16
			var tone := 0.88 + 0.1 * sin(plank * 12.9898 * 43758.5453)
			for x in n:
				var g := 0.5 + 0.5 * noise.get_noise_2d(x * 0.35 + plank * 37.0, y * 3.2)
				var v := tone * (0.82 + 0.18 * g)
				if y % 16 == 0:
					v *= 0.62
				elif (x + plank * 41) % 128 == 0:
					v *= 0.84  # (a butt joint is a hair line: dark and close together they read as bricks)
				img.set_pixel(x, y, Color(v, v * 0.97, v * 0.93))
		img.generate_mipmaps()
		_grain = ImageTexture.create_from_image(img)
	return _grain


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


## The (u) places the hull is cut at: even, plus both sides of each deck step so the steps stay sharp.
static func _cuts(c: Dictionary) -> Array:
	var out: Array = []
	for i in STATIONS + 1:
		out.append(i / float(STATIONS))
	if float(c.fore) > 0.0:
		out.append_array([0.199, 0.201])
	if float(c.aft) > 0.0:
		out.append_array([0.699, 0.701])
	out.sort()
	return out


## One side's cross-section at u, keel to rail top: [Vector3, ...] (x >= 0).
static func _section(c: Dictionary, length: float, u: float) -> Array:
	var half := length * float(c.beam) * 0.5 * _plan(u)
	var z := (u - 0.5) * length
	var deep := length * float(c.draft) * (0.35 + 0.65 * sqrt(_plan(u)))
	var top := _deck(c, length, u)
	var low := float(c.deck) + pow(u - 0.5, 2.0) * length * 0.045  # strakes follow the sheer, not the castles
	return [Vector3(0.0, -deep, z), Vector3(half * 0.66, -deep * 0.78, z), Vector3(half * 0.93, -deep * 0.25, z),
		Vector3(half * 0.985, 0.12, z), Vector3(half, low * 0.34, z), Vector3(half, low * 0.46, z),
		Vector3(half * 0.975, low * 0.66, z), Vector3(half * 0.955, low * 0.86, z), Vector3(half * 0.93, top, z),
		Vector3(half * 0.92, top + float(c.rail), z)]


static func _build(c: Dictionary, length: float, paint: Dictionary, gun_decks: int, patched: bool) -> Dictionary:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)  # flat faces: planks, not putty
	var band := [Color(paint.low), Color(paint.low), Color(paint.low), Color(paint.hull), Color(paint.wale), Color(paint.hull), Color(paint.strake), Color(paint.hull), Color(paint.trim)]
	var cuts := _cuts(c)
	var open: bool = c.get("open", false)
	var half_beam := length * float(c.beam) * 0.5
	for i in cuts.size() - 1:
		var a := _section(c, length, cuts[i])
		var b := _section(c, length, cuts[i + 1])
		for side: float in [-1.0, 1.0]:
			var flip := Vector3(side, 1, 1)
			for k in a.size() - 1:
				_quad(st, a[k] * flip, b[k] * flip, b[k + 1] * flip, a[k + 1] * flip, (band[k] as Color).darkened(0.07 if i % 3 == 0 else 0.0))
			var ra: Vector3 = a[a.size() - 1] * flip
			var rb: Vector3 = b[b.size() - 1] * flip
			_spar(st, ra, rb, maxf(length * 0.004, 0.05), maxf(length * 0.004, 0.05), WOOD, 4)  # the rail's cap
		# the deck (or an open boat's floor)
		var da: float = float(c.deck) if open else _deck(c, length, cuts[i])
		var db: float = float(c.deck) if open else _deck(c, length, cuts[i + 1])
		var wa := half_beam * _plan(cuts[i]) * (0.86 if open else 0.92)
		var wb := half_beam * _plan(cuts[i + 1]) * (0.86 if open else 0.92)
		var za: float = (cuts[i] - 0.5) * length
		var zb: float = (cuts[i + 1] - 0.5) * length
		var planks := 10
		for p in planks:
			var l := -1.0 + 2.0 * p / planks
			var r := -1.0 + 2.0 * (p + 1) / planks
			_quad(st, Vector3(l * wa, da, za), Vector3(l * wb, db, zb), Vector3(r * wb, db, zb), Vector3(r * wa, da, za), DECK_A if p % 2 == 0 else DECK_B)
		if not open and absf(db - da) > 0.3 and zb - za < 0.1 * length:  # the face of a raised deck
			_quad(st, Vector3(-wa, da, za), Vector3(wa, da, za), Vector3(wb, db, zb), Vector3(-wb, db, zb), WOOD)
	# rail stanchions: posts along both sides, every couple of metres
	if float(c.rail) > 0.0:
		var posts := int(length / 2.4)
		for k in posts + 1:
			var u := lerpf(0.06, 0.97, k / float(maxi(posts, 1)))
			var sec := _section(c, length, u)
			var px: float = (sec[8] as Vector3).x
			var py: float = (sec[8] as Vector3).y
			var pz: float = (sec[8] as Vector3).z
			var w := maxf(length * 0.004, 0.05)
			for side: float in [-1.0, 1.0]:
				_box(st, Vector3(side * px - w, py, pz - w), Vector3(side * px + w, py + float(c.rail), pz + w), WOOD.darkened(0.1))
	# the transom, with stern windows on the bigger ships
	var end := _section(c, length, 1.0)
	for k in end.size() - 1:
		var p: Vector3 = end[k]
		var q: Vector3 = end[k + 1]
		_quad(st, Vector3(-p.x, p.y, p.z), p, q, Vector3(-q.x, q.y, q.z), (band[k] as Color).darkened(0.12))
	var stern_z := length * 0.5
	var stern_x: float = (end[8] as Vector3).x
	if length >= 17.0:
		var rows := 1 if float(c.aft) < 1.5 else 2
		for row in rows:
			var y := float(c.deck) * 0.72 + row * 1.1
			var count := int(stern_x * 2.0 / 0.9)
			for k in count:
				var x := (k - (count - 1) / 2.0) * 0.85
				_quad(st, Vector3(x - 0.28, y, stern_z + 0.03), Vector3(x + 0.28, y, stern_z + 0.03), Vector3(x + 0.28, y + 0.6, stern_z + 0.03), Vector3(x - 0.28, y + 0.6, stern_z + 0.03), Color("#e2c36a"))
	# rudder and tiller
	_quad(st, Vector3(0, -length * float(c.draft), stern_z), Vector3(0, -length * float(c.draft) * 0.8, stern_z + length * 0.045),
		Vector3(0, float(c.deck) * 0.5, stern_z + length * 0.02), Vector3(0, float(c.deck) * 0.5, stern_z), Color(paint.wale))
	if open:  # thwarts to sit on
		for u: float in [0.3, 0.52]:
			var w := half_beam * _plan(u) * 0.9
			var z := (u - 0.5) * length
			_box(st, Vector3(-w, float(c.deck) + 0.18, z - 0.12), Vector3(w, float(c.deck) + 0.26, z + 0.12), WOOD)
	else:  # hatches, so a deck isn't a bare floor
		for u: float in [0.4, 0.58]:
			var z := (u - 0.5) * length
			var s := length * 0.035
			var y := _deck(c, length, u)
			_box(st, Vector3(-s, y, z - s), Vector3(s, y + 0.3, z + s), WOOD.darkened(0.25))
	var thick := clampf(length * 0.011, 0.07, 0.65)
	# bowsprit
	var bow := Vector3(0, _deck(c, length, 0.03) + float(c.rail) * 0.5, -length * 0.47)
	var sprit := bow + Vector3(0, length * float(c.sprit) * 0.35, -length * float(c.sprit))
	if float(c.sprit) > 0.0:
		_spar(st, bow + Vector3(0, -0.2, length * 0.05), sprit, thick * 0.8, thick * 0.35, WOOD)
	# masts, yards, rigging and sails
	var sails: Array = []
	var cloth := Color(paint.sail)
	var masts: Array = c.masts
	var heads := SurfaceTool.new()  # headsails are canvas too: their own mesh, so they get the cloth shader, not the wood one
	heads.begin(Mesh.PRIMITIVE_TRIANGLES)
	heads.set_smooth_group(-1)
	var head_count := 0
	for m in masts.size():
		var u := float(masts[m][0])
		var rig: String = masts[m][2]
		var z := (u - 0.5) * length
		var foot := Vector3(0, float(c.deck) - 0.3, z)
		var tall := length * float(masts[m][1])
		var top := Vector3(0, float(c.deck) + tall, z)
		_spar(st, foot, top, thick, thick * 0.4, WOOD, 8)
		# shrouds with ratlines, a forestay and a backstay
		var rail_y := _deck(c, length, u) + float(c.rail)
		var rail_x := half_beam * _plan(u) * 0.92
		for side: float in [-1.0, 1.0]:
			var head := foot.lerp(top, 0.72)
			var feet: Array[Vector3] = []
			for k in 3:
				feet.append(Vector3(side * rail_x, rail_y, z + (0.2 + k * 0.45) * minf(length * 0.045, 1.6)))
				_rope(st, head, feet[k], thick * 0.14)
			if length >= 17.0:
				for step in range(1, 9):
					var f := step / 9.0
					_rope(st, feet[0].lerp(head, f), feet[2].lerp(head, f), thick * 0.07)
			_rope(st, top, Vector3(side * rail_x * 0.8, rail_y, z + length * 0.2), thick * 0.1)
		_rope(st, top, sprit if m == 0 and float(c.sprit) > 0.0 else Vector3(0, float(c.deck) + float(masts[maxi(m - 1, 0)][1]) * length * 0.5, (float(masts[maxi(m - 1, 0)][0]) - 0.5) * length), thick * 0.1)
		var span := half_beam * 1.55
		match rig:
			"square", "brig", "mizzen":
				var levels := [[0.2, 0.46, 1.0], [0.48, 0.7, 0.8], [0.72, 0.9, 0.6]] if length >= 28.0 else [[0.24, 0.56, 1.0], [0.6, 0.86, 0.7]]
				if rig == "mizzen":
					levels = levels.slice(1)
				var square := SurfaceTool.new()
				square.begin(Mesh.PRIMITIVE_TRIANGLES)
				square.set_smooth_group(-1)
				for level: Array in levels:
					var low := tall * float(level[0])
					var high := tall * float(level[1])
					var w: float = span * float(level[2])
					var yard := -thick * 1.6
					_spar(square, Vector3(-w * 1.08, high, yard), Vector3(w * 1.08, high, yard), thick * 0.35, thick * 0.35, WOOD)
					_sail(square, Vector3(-w * 0.86, high, yard), Vector3(w * 0.86, high, yard), Vector3(w, low, yard), Vector3(-w, low, yard),
						Vector3(0, 0, -w * 0.28), cloth, patched)
				sails.append({"mesh": square.commit(), "at": Vector3(0, float(c.deck), z), "swing": 0.45})
				if rig != "square":  # a fore-and-aft sail abaft the mast too
					sails.append(_gaff(foot, c, tall * 0.42, minf(length * 0.2, half_beam * 2.4), thick, cloth, patched))
			"lateen":
				var lateen := SurfaceTool.new()
				lateen.begin(Mesh.PRIMITIVE_TRIANGLES)
				lateen.set_smooth_group(-1)
				var low := Vector3(0, tall * 0.18, -length * 0.07)
				var high := Vector3(0, tall * 0.98, length * 0.14)
				_spar(lateen, low, high, thick * 0.4, thick * 0.25, WOOD)
				_sail(lateen, low, high, Vector3(0, tall * 0.2, length * 0.17), Vector3(0, tall * 0.2, length * 0.17).lerp(low, 0.98), Vector3(length * 0.03, 0, 0), cloth, patched)
				sails.append({"mesh": lateen.commit(), "at": Vector3(0, float(c.deck), z), "swing": 1.0})
			"gaff":
				sails.append(_gaff(foot, c, tall * 0.74, length * 0.36, thick, cloth, patched))
			"sloop":  # a big gaff mainsail and a square topsail over it
				sails.append(_gaff(foot, c, tall * 0.56, length * 0.34, thick, cloth, patched))
				var upper := SurfaceTool.new()
				upper.begin(Mesh.PRIMITIVE_TRIANGLES)
				upper.set_smooth_group(-1)
				_spar(upper, Vector3(-span * 0.9, tall * 0.88, -thick * 1.6), Vector3(span * 0.9, tall * 0.88, -thick * 1.6), thick * 0.35, thick * 0.35, WOOD)
				_sail(upper, Vector3(-span * 0.7, tall * 0.88, -thick * 1.6), Vector3(span * 0.7, tall * 0.88, -thick * 1.6),
					Vector3(span * 0.85, tall * 0.64, -thick * 1.6), Vector3(-span * 0.85, tall * 0.64, -thick * 1.6), Vector3(0, 0, -span * 0.25), cloth, patched)
				sails.append({"mesh": upper.commit(), "at": Vector3(0, float(c.deck), z), "swing": 0.45})
		if m == 0 and float(c.sprit) > 0.0:  # headsails to the bowsprit
			var count := 2 if length >= 17.0 else 1
			for j in count:
				var tack := bow.lerp(sprit, 1.0 - j * 0.42)
				var head := foot.lerp(top, 0.82 - j * 0.14)
				var clew := Vector3(half_beam * 0.25, float(c.deck) + float(c.rail) + 0.4, z - length * (0.05 + j * 0.07))
				_sail(heads, tack, head, clew, clew.lerp(tack, 0.97), Vector3(length * 0.025, 0, 0), cloth.darkened(0.05), patched)
				head_count += 1
	if head_count > 0:
		sails.append({"mesh": heads.commit(), "at": Vector3.ZERO, "swing": 0.0})
	st.generate_normals()
	for s: Dictionary in sails:
		var again := SurfaceTool.new()
		again.create_from(s.mesh, 0)
		again.generate_normals()
		s.mesh = again.commit()
	var helm_u := 0.83
	var helm_y: float = float(c.deck) if open else _deck(c, length, helm_u)
	return {"hull": st.commit(), "sails": sails, "ports": _gun_ports(c, length, gun_decks),
		"helm": Vector3(0, helm_y - 0.1, (helm_u - 0.5) * length)}


## A fore-and-aft sail on a boom and gaff, behind its mast; swings round the mast.
static func _gaff(foot: Vector3, c: Dictionary, height: float, boom: float, thick: float, cloth: Color, patched: bool) -> Dictionary:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var low := 1.5 if boom > 3.0 else 0.9
	if not c.get("open", false):
		low = float(c.rail) + 1.0
	var tack := Vector3(0, low, thick)
	var clew := Vector3(0, low + boom * 0.06, boom)
	var throat := Vector3(0, height * 0.82, thick)
	var peak := Vector3(0, height, boom * 0.68)
	_spar(st, tack, clew, thick * 0.45, thick * 0.3, WOOD)
	_spar(st, throat, peak, thick * 0.4, thick * 0.25, WOOD)
	_sail(st, throat, peak, clew, tack, Vector3(boom * 0.09, 0, 0), cloth, patched)
	return {"mesh": st.commit(), "at": Vector3(0, float(c.deck), foot.z), "swing": 1.0}


## Rows of gun ports with their red lids along both sides.
static func _gun_ports(c: Dictionary, length: float, decks: int) -> MultiMesh:
	if decks <= 0:
		return null
	var at: Array[Vector3] = []
	var each := int(length / 4.2)
	for d in decks:
		for k in each:
			var u := lerpf(0.2, 0.84, k / float(each - 1))
			var section := _section(c, length, u)
			var y := float(c.deck) * (0.76 - 0.27 * d) + pow(u - 0.5, 2.0) * length * 0.045
			var x: float = (section[5] as Vector3).x
			for side: float in [-1.0, 1.0]:
				at.append(Vector3(side * (x + 0.02), y, (u - 0.5) * length))
	var port := BoxMesh.new()
	port.size = Vector3(0.16, minf(length * 0.014, 0.8), minf(length * 0.017, 0.95))
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.05, 0.035, 0.03)
	black.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	port.material = black
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = port
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, at[i]))
	return mm


# ---------------------------------------------------------------- pieces

## `free`: how loose each corner is (canvas only; cloth.gdshader flutters it).
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, free: Array = [0.0, 0.0, 0.0, 0.0], size: float = 0.0, uv2: Array = []) -> void:
	var corner := [a, b, c, d]
	for tri: Array in [[0, 1, 2], [0, 2, 3]]:
		if (corner[tri[1]] - corner[tri[0]]).cross(corner[tri[2]] - corner[tri[0]]).length_squared() < 1.0e-9:
			continue
		for k: int in tri:
			st.set_color(color)
			st.set_uv(Vector2(free[k], size))  # (canvas: x = how loose, y = how big a belly it can take)
			st.set_uv2(uv2[k] if not uv2.is_empty() else Vector2(-1, -1))  # (canvas: metres along the cloth; -1 = wood or rope)
			st.add_vertex(corner[k])


## A round spar from a to b, tapering.
static func _spar(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, color: Color, sides: int = 6) -> void:
	var along := (b - a).normalized()
	var u := along.cross(Vector3.RIGHT if absf(along.x) < 0.9 else Vector3.UP).normalized()
	var v := along.cross(u)
	for i in sides:
		var p := u * cos(TAU * i / sides) + v * sin(TAU * i / sides)
		var q := u * cos(TAU * (i + 1) / sides) + v * sin(TAU * (i + 1) / sides)
		_quad(st, a + p * ra, a + q * ra, b + q * rb, b + p * rb, color)
	_quad(st, b + u * rb, b + v * rb, b - u * rb, b - v * rb, color.darkened(0.2))


static func _rope(st: SurfaceTool, a: Vector3, b: Vector3, r: float) -> void:
	_spar(st, a, b, r, r, ROPE, 3)


static func _box(st: SurfaceTool, lo: Vector3, hi: Vector3, color: Color) -> void:
	_quad(st, Vector3(lo.x, hi.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z), color)
	for e: Array in [[lo.x, lo.z, hi.x, lo.z], [hi.x, lo.z, hi.x, hi.z], [hi.x, hi.z, lo.x, hi.z], [lo.x, hi.z, lo.x, lo.z]]:
		_quad(st, Vector3(e[0], lo.y, e[1]), Vector3(e[2], lo.y, e[3]), Vector3(e[2], hi.y, e[3]), Vector3(e[0], hi.y, e[1]), color.darkened(0.15))


## Canvas between four corners (top left, top right, bottom right, bottom left), bellied out by `belly`.
static func _sail(st: SurfaceTool, tl: Vector3, tr: Vector3, br: Vector3, bl: Vector3, belly: Vector3, cloth: Color, patched: bool) -> void:
	const COLS := 12
	const ROWS := 9
	var wide := tl.distance_to(tr)
	var tall := tl.distance_to(bl)
	var metres := func(i: int, j: int) -> Vector2:
		return Vector2(i / float(COLS) * wide, j / float(ROWS) * tall)
	var point := func(i: int, j: int) -> Vector3:
		var s := i / float(COLS)
		var t := j / float(ROWS)
		return tl.lerp(tr, s).lerp(bl.lerp(br, s), t) + belly * sin(PI * clampf(s, 0.06, 0.94)) * sin(PI * clampf(t, 0.05, 0.85))
	var loose := func(i: int, j: int) -> float:
		return sin(PI * i / float(COLS)) * sin(PI * clampf(j / float(ROWS), 0.0, 0.92))
	for i in COLS:
		for j in ROWS:
			var color := cloth
			if patched:
				color.a = 0.5  # (the canvas shader sews patches and tears holes in these)
			_quad(st, point.call(i, j), point.call(i + 1, j), point.call(i + 1, j + 1), point.call(i, j + 1), color,
				[loose.call(i, j), loose.call(i + 1, j), loose.call(i + 1, j + 1), loose.call(i, j + 1)], belly.length(),
				[metres.call(i, j), metres.call(i + 1, j), metres.call(i + 1, j + 1), metres.call(i, j + 1)])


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


## Gives a collision shape node the hull's own outline. Nothing changes if the ship has no built model.
static func fit(col: CollisionShape3D, ship: Node, low: float = -0.8, above_deck: float = 0.0) -> void:
	var m := model_of(ship)
	if col == null or m == null:
		return
	var kind: String = m.get_meta("kind")
	col.shape = hull_shape(kind, float(m.get_meta("length")), low, float(CLASSES[kind].deck) + above_deck)
	col.position = Vector3.ZERO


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
