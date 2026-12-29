extends Node3D
## Birds in the air that belong to where you are (node Generated/Birds): gulls along the shore and round your ship near land, doves over
## towns, crows over old battlefields and graves, kites over dry country, parrots over jungle, swallows over fields, eagles
## over heights. A flock is one draw and flies in its shader; here it is only decided, every few seconds, which flock is where.
## By night and in heavy rain they are gone.

## kind -> [round, height, beats a second, speed, glide, how many, size, colours: back, wing tip, belly]
const KINDS := {
	"gull": [26.0, 11.0, 2.6, 8.0, 0.55, 9, 0.62, "#c9ccd0", "#3a3d42", "#eeeeea"], "dove": [17.0, 13.0, 5.5, 10.0, 0.12, 14, 0.34, "#8e8a8c", "#55525a", "#a9a3a5"],
	"crow": [22.0, 12.0, 3.4, 7.0, 0.3, 8, 0.46, "#1b1b1f", "#111114", "#222226"], "kite": [46.0, 38.0, 1.6, 9.0, 0.88, 4, 1.05, "#5a3f28", "#2a1e16", "#8a6a48"],
	"parrot": [18.0, 10.0, 6.0, 11.0, 0.08, 7, 0.4, "#2f8a3a", "#c4442e", "#d8b430"], "swallow": [20.0, 6.0, 7.0, 14.0, 0.45, 12, 0.24, "#23304a", "#1a2230", "#d8cbb8"],
	"eagle": [60.0, 55.0, 1.3, 11.0, 0.92, 2, 1.35, "#3f2f22", "#1f1712", "#6a543c"], "egret": [30.0, 8.0, 2.4, 7.0, 0.35, 6, 0.75, "#f0efe8", "#e2e0d6", "#f4f3ec"],
}
const LAND := {"desert": "kite", "savanna": "swallow", "badlands": "kite", "jungle": "parrot", "tropical": "parrot", "swamp": "egret", "highland": "eagle", "snowy": "eagle", "temperate": "swallow", "autumn": "crow", "blossom": "swallow", "volcanic": "kite"}

var gen: Node
var flocks: Array[MultiMeshInstance3D] = []  ## three: they come and go one after the other
var kinds: Array[String] = ["", "", ""]
var _here := [0.0, 0.0, 0.0]
var _wait := 0.0
var _turn := 0
static var _meshes := {}


func _ready() -> void:
	for k in 3:
		var mi := MultiMeshInstance3D.new()
		mi.name = "Flock%d" % k
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-90, 0, -90), Vector3(180, 90, 180))
		mi.visible = false
		add_child(mi)
		flocks.append(mi)


func _process(delta: float) -> void:
	for k in 3:
		var want := 1.0 if kinds[k] != "" else 0.0
		if _here[k] != want:
			_here[k] = move_toward(_here[k], want, delta * 0.5)
			flocks[k].set_instance_shader_parameter("here", _here[k])
			flocks[k].visible = _here[k] > 0.0
	_wait -= delta / maxf(Engine.time_scale, 1.0)
	if _wait > 0.0 or gen == null or gen.world.is_empty():
		return
	_wait = 2.0
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player:
		_turn = (_turn + 1) % 3
		look(player, _turn)


## One flock's turn: is it still where it should be, and the right kind? If not it leaves, and comes again elsewhere.
func look(player: Node3D, k: int) -> void:
	var at := flocks[k].global_position
	var here := player.global_position
	var away := Vector2(at.x - here.x, at.z - here.z).length()
	var want := kind_for(here, k)
	if kinds[k] != "" and (want != kinds[k] or away > 190.0):
		kinds[k] = ""
		return
	if kinds[k] == "" and _here[k] <= 0.0 and want != "":
		var a := randf() * TAU
		var spot := here + Vector3(cos(a), 0, sin(a)) * randf_range(45.0, 95.0)
		var h: float = gen.terrain.terrain.height_fast(spot.x, spot.z)
		_dress(k, want)
		flocks[k].global_position = Vector3(spot.x, maxf(h, 0.0), spot.z)
		kinds[k] = want


## What flies here: "" = nothing. slot 0 = what the land has, 1 = shore or town, 2 = what a place nearby draws.
func kind_for(at: Vector3, slot: int) -> String:
	var world := get_node("/root/World")
	var hour: float = world.clock.hour()
	if hour < 5.5 or hour > 20.0 or (gen.get("sky") and float(gen.sky.rain_now) > 0.45) or world.storm > 0.6:
		return ""
	var i: int = gen.island_index(gen.island_near(at))
	if i < 0:
		return ""
	var isl: Dictionary = gen.world.islands[i]
	var from := Vector2(at.x - isl.pos[0], at.z - isl.pos[1]).length() - float(isl.radius)
	if from > 450.0:
		return ""  # (the open sea has none: the first gull means land)
	match slot:
		0:
			return LAND.get(str(isl.get("biome", "")), "swallow") if from < 0.0 else ("gull" if from < 250.0 else "")
		1:
			if not gen.town_at(at).is_empty():
				return "dove"
			for k in 6:
				if gen.terrain.terrain.height_fast(at.x + cos(k * TAU / 6.0) * 90.0, at.z + sin(k * TAU / 6.0) * 90.0) < -0.4:
					return "gull"
			return ""
	var places: Node = gen.get_node_or_null("Places")
	if places:
		for id: String in places.up:
			var p: Dictionary = places.up[id].place
			if p.pos.distance_to(at) < 110.0 and p.kind in ["graves", "gallows", "old_guns", "palisade", "whale_ribs", "scarecrow", "chapel"]:
				return "crow" if p.kind != "whale_ribs" else "gull"
	return ""


func _dress(k: int, kind: String) -> void:
	var s: Array = KINDS[kind]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _bird(kind)
	mm.instance_count = int(s[5])
	for n in mm.instance_count:
		mm.set_instance_transform(n, Transform3D.IDENTITY)
		mm.set_instance_custom_data(n, Color(randf(), randf(), randf(), randf()))
	flocks[k].multimesh = mm


static func _bird(kind: String) -> ArrayMesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var s: Array = KINDS[kind]
	var z: float = s[6]
	var back := Color(str(s[7])).srgb_to_linear()
	var tip := Color(str(s[8])).srgb_to_linear()
	var belly := Color(str(s[9])).srgb_to_linear()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := [[-0.52, 0.0, 0.0], [-0.42, 0.045, 0.02], [-0.3, 0.075, 0.03], [-0.05, 0.10, 0.0], [0.25, 0.07, 0.0], [0.45, 0.035, 0.0], [0.72, 0.012, 0.0]]  # along z: head first (-z), [z, radius, y]
	for q in body.size() - 1:
		for i in 7:
			for c: Array in [[q, i], [q + 1, i], [q + 1, i + 1], [q, i], [q + 1, i + 1], [q, i + 1]]:
				var b: Array = body[c[0]]
				var a: float = TAU * c[1] / 7.0
				var col: Color = back if sin(a) > -0.2 else belly
				st.set_color(Color(col.r, col.g, col.b, 0.0))
				st.add_vertex(Vector3(cos(a) * b[1] * (2.4 if q >= 5 else 1.0), sin(a) * b[1] * 0.8 + b[2], b[0]) * z)
	for side: float in [-1.0, 1.0]:  # a wing: shoulder, wrist, tip
		var lead := [Vector3(0.05, 0.03, -0.2), Vector3(0.45, 0.05, -0.3), Vector3(0.85, 0.04, -0.17), Vector3(1.2, 0.02, 0.1)]
		var trail := [Vector3(0.05, 0.02, 0.18), Vector3(0.42, 0.03, 0.12), Vector3(0.8, 0.03, 0.12), Vector3(1.2, 0.02, 0.12)]
		for q in 3:
			for c: Array in [[lead, q], [lead, q + 1], [trail, q + 1], [lead, q], [trail, q + 1], [trail, q]]:
				var v: Vector3 = c[0][c[1]]
				var col := back.lerp(tip, pow(float(c[1]) / 3.0, 1.6))
				st.set_color(Color(col.r, col.g, col.b, float(c[1]) / 3.0))
				st.add_vertex(Vector3(v.x * side, v.y, v.z) * z)
	st.generate_normals()
	var mesh := st.commit()
	var m := ShaderMaterial.new()
	m.shader = preload("res://src/view/birds.gdshader")
	m.set_shader_parameter("look", Vector4(s[0], s[1], s[2], s[3]))
	m.set_shader_parameter("glide", float(s[4]))
	mesh.surface_set_material(0, m)
	_meshes[kind] = mesh
	return mesh
