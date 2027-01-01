extends Node3D
## The square on a feast day (src/sim/customs.gd): poles with strings of pennants in the island's colours, taken down the day
## after. One mesh of cloth and one of wood a square, only for the town you are near.

const Customs := preload("res://src/sim/customs.gd")
const Cloth := preload("res://src/view/cloth.gd")
const Looks := preload("res://src/view/people/looks.gd")
const NEAR := 320.0
const POLES := 8
const HIGH := 4.3

var gen: Node
var _wait := 0.0
var _up: Node3D
var _where := ""


func _process(delta: float) -> void:
	_wait -= delta / maxf(Engine.time_scale, 1.0)
	if _wait > 0.0 or gen == null or gen.world.is_empty():
		return
	_wait = 2.0
	var me := get_tree().get_first_node_in_group("player") as Node3D
	if me:
		look(me.global_position)


func look(at: Vector3) -> void:
	var want := ""
	var found := {}
	var now: float = get_node("/root/World").clock.minutes
	for i in gen.world.islands.size():
		var isl: Dictionary = gen.world.islands[i]
		if isl.get("towns", []).is_empty() or isl.towns[0].get("houses", []) is Array and isl.towns[0].get("houses", []).is_empty():
			continue
		var t: Dictionary = isl.towns[0]
		if Vector2(at.x - t.pos[0], at.z - t.pos[1]).length() < NEAR + float(t.radius) and Customs.days_to(gen.ways_of(str(isl.name)), int(now / 1440.0)) == 0 and gen.ground_ready(t.pos[0], t.pos[1]):
			want = str(isl.name)
			found = t
	if want == _where:
		return
	if _up and not _unseen(_up.global_position) or want != "" and not _unseen(Vector3(found.pos[0], 0.0, found.pos[1])):
		return  # (put up and taken down while you aren't there to see it done: they don't stand there out of nothing at midnight)
	_where = want
	if _up:
		_up.queue_free()
		_up = null
	if want != "":
		_up = dress(gen.ways_of(want), Vector3(found.pos[0], float(found.get("height", 0.0)), found.pos[1]), _reach(found))
		add_child(_up)


func _unseen(at: Vector3) -> bool:
	var me := get_tree().get_first_node_in_group("player") as Node3D
	return DisplayServer.get_name() == "headless" or me == null or me.global_position.distance_to(at) > 150.0 or gen._out_of_sight(Vector2(at.x, at.z), get_viewport().get_camera_3d())


## Metres from the middle to the poles: inside the stalls and benches (worldgen._square).
func _reach(_town: Dictionary) -> float:
	return float(gen._config.towns.square_radius) * 0.94


func dress(ways: Dictionary, middle: Vector3, r: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Feast"
	root.position = middle
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("#6b4f36")
	wood.roughness = 0.9
	var pole := CylinderMesh.new()
	pole.top_radius = 0.045
	pole.bottom_radius = 0.07
	pole.height = HIGH
	pole.radial_segments = 8
	pole.rings = 0
	pole.material = wood
	var tops: Array = []
	for k in POLES:
		var a := TAU * (k + 0.5) / POLES
		var p := Vector3(cos(a) * r, 0.0, sin(a) * r)
		if gen.terrain and gen.terrain.terrain:
			p.y = gen.terrain.terrain.height(middle.x + p.x, middle.z + p.z) - middle.y
		var body := StaticBody3D.new()
		body.add_to_group("prop")
		body.position = p + Vector3.UP * HIGH * 0.5
		var mi := MeshInstance3D.new()
		mi.mesh = pole
		body.add_child(mi)
		var c := CollisionShape3D.new()
		c.shape = CylinderShape3D.new()
		c.shape.radius = 0.08
		c.shape.height = HIGH
		body.add_child(c)
		root.add_child(body)
		tops.append(p + Vector3.UP * (HIGH - 0.08))
	var names: Array = [str(ways.token.dye)] + Array(str(ways.dyes).split(" ", false))
	var hues: Array = names.slice(0, 3).map(func(n: String) -> Color: return Color(str(Looks.cfg().dyes.get(n, ["#c9bda3"])[0])).lightened(0.12))
	var cloths: Array = []
	for h in hues.size():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		cloths.append(st)
	var rope := SurfaceTool.new()
	rope.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 0
	for k in POLES:
		n = _string(cloths, rope, tops[k], tops[(k + 1) % POLES], 0.55, n)
		if k < POLES / 2:
			n = _string(cloths, rope, tops[k], tops[k + POLES / 2], 0.9, n)
	for h in hues.size():
		var mi := MeshInstance3D.new()
		mi.mesh = cloths[h].commit()
		mi.material_override = Cloth.plain(Cloth.HANG, hues[h])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 220.0
		root.add_child(mi)
	var line := MeshInstance3D.new()
	line.mesh = rope.commit()
	line.material_override = wood
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line.visibility_range_end = 120.0
	root.add_child(line)
	return root


## A sagging rope from a to b with a pennant every half metre.
static func _string(cloths: Array, rope: SurfaceTool, a: Vector3, b: Vector3, sag: float, n: int) -> int:
	var many := int(a.distance_to(b) / 0.52)
	var side := (b - a).normalized()
	var out := side.cross(Vector3.UP).normalized()
	var at := func(u: float) -> Vector3: return a.lerp(b, u) + Vector3.DOWN * sag * 4.0 * u * (1.0 - u)
	for k in many:
		var p: Vector3 = at.call(k / float(many))
		var q: Vector3 = at.call((k + 1) / float(many))
		for v: Vector3 in [p, q, q + Vector3.UP * 0.018, p, q + Vector3.UP * 0.018, p + Vector3.UP * 0.018]:
			rope.set_normal(out)
			rope.add_vertex(v)
		var st: SurfaceTool = cloths[n % cloths.size()]
		n += 1
		var m := (p + q) * 0.5
		for c: Array in [[m - side * 0.17, Vector2(0, 0)], [m + side * 0.17, Vector2(1, 0)], [m + Vector3.DOWN * 0.42, Vector2(0.5, 1)]]:
			st.set_normal(out)
			st.set_uv(c[1])
			st.add_vertex(c[0])
	return n
