extends Node3D
## What fills the world between the houses and the trees (developer, 2026-12-31: "that parallax thing didn't solve the everything
## plain. The world needs to be fuller. With triangles. Models"): stacks and stores against the walls, gardens, fences and hen
## houses in the yards, bushes, fallen logs, stumps and mossy boulders in the wild, and real stones in the streets near you.
## Worked out per square on worker threads from the world's plan and the seed (nothing is saved, the same place always looks the
## same), one MultiMesh for each kind in a square. What could stop you has a body (group "prop").
## Law of the world: these are looks of the place, like its plants: nobody can take or sell them.

const YardMaker := preload("res://src/view/yard_maker.gd")
const PropMaker := preload("res://src/view/prop_maker.gd")
const Props := preload("res://src/view/props.gd")
const FloraView := preload("res://src/view/flora_view.gd")
const CELL := 32.0
const RADIUS := 104.0
const STONE_CELL := 16.0
const STONE_RADIUS := 24.0
const FINE_TO := 18.0  ## metres to a square's middle: nearer, its stones are the round ones
const SMALL := 34.0   ## metres: how far a small thing is drawn
const SCANNED := ["barrel_a", "barrel_b", "barrel_c", "barrel_broken", "crate_a", "crate_b", "crate_open", "basket_a", "basket_b", "bucket_a", "tub", "stool", "ladder", "wheel", "broom", "log", "log_big", "stump", "branch_a", "branch_b", "branch_c", "moss_a", "moss_b", "moss_c", "moss_d", "moss_e", "moss_f", "rock_a", "rock_b", "rock_c", "rock_d", "rock_e", "vase", "pot"]
const NEAR_HOUSES := ["cabbages", "firewood", "sacks", "logs_cut"]
const TRADE := ["firewood", "flower_pots", "pot_stack", "hive", "herb_rack", "trough", "hay_heap", "laundry"]
const LOOKS_ONLY := ["basket_a", "basket_b", "broom", "branch_a", "branch_b", "branch_c", "vase", "pot", "cabbages", "leeks", "brushwood", "tools", "flower_pots", "stool", "bucket_a", "laundry"]  ## you walk through or over these
## What stands along a wall: [[thing, along, out from the wall, up, turn, size], ...]; `far` = how deep the first one is.
const STACKS := [
	[["barrel_a", 0.0, 0.45, 0.0, 0.3, 1.0], ["barrel_b", 0.82, 0.48, 0.0, 1.7, 0.95]],
	[["barrel_c", 0.0, 0.45, 0.0, 0.9, 1.0], ["bucket_a", 0.66, 0.4, 0.0, 0.2, 0.9]],
	[["crate_b", 0.0, 0.4, 0.0, 1.57, 1.0], ["crate_a", 0.05, 0.38, 0.46, 0.1, 1.0], ["crate_a", 1.05, 0.4, 0.0, 0.25, 1.0]],
	[["crate_open", 0.0, 0.42, 0.0, 1.5, 1.0], ["basket_b", 0.95, 0.35, 0.0, 0.6, 1.5]],
	[["sacks", 0.2, 0.45, 0.0, 0.0, 1.0]],
	[["sacks", 0.0, 0.45, 0.0, 0.0, 0.95], ["barrel_a", 1.3, 0.46, 0.0, 2.0, 0.9]],
	[["firewood", 0.0, 0.42, 0.0, 0.0, 1.0]],
	[["logs_cut", 0.0, 0.42, 0.0, 0.0, 1.0], ["brushwood", 1.1, 0.35, 0.0, 1.45, 1.0]],
	[["tools", 0.0, 0.2, 0.0, 0.0, 1.0], ["bucket_a", 0.75, 0.4, 0.0, 1.0, 0.85]],
	[["ladder", 0.0, 0.35, 0.0, 1.57, 1.0]],
	[["wheel", 0.0, 0.3, 0.0, 0.0, 1.0], ["tub", 0.85, 0.42, 0.0, 0.4, 1.0]],
	[["flower_pots", 0.0, 0.35, 0.0, 0.0, 1.0]],
	[["pot_stack", 0.0, 0.4, 0.0, 0.0, 1.0]],
	[["tub", 0.0, 0.42, 0.0, 0.0, 1.0], ["broom", 0.55, 0.14, 0.0, 1.57, 1.0], ["stool", 0.95, 0.4, 0.0, 0.7, 1.0]],
	[["trough", 0.0, 0.42, 0.0, 0.0, 1.0]],
	[["brushwood", 0.0, 0.32, 0.0, 0.0, 1.0], ["brushwood", 0.1, 0.3, 0.34, 0.1, 0.9]],
	[["herb_rack", 0.0, 0.5, 0.0, 0.0, 1.0]],
]
## The wild: for each kind of land, [thing, how many in a square of 32 m, smallest, biggest]. "bush" etc. are plants.
const WILD := {
	"temperate": [["bush", 12.0, 0.5, 1.25], ["moss_c", 0.35, 0.4, 0.8], ["moss_a", 0.25, 0.3, 0.7], ["rock_d", 1.1, 0.5, 1.1], ["rock_e", 0.9, 0.5, 1.1], ["log", 0.45, 0.7, 1.1], ["log_big", 0.18, 0.6, 1.0], ["stump", 0.45, 0.45, 0.8], ["branch_a", 2.4, 0.8, 1.4], ["branch_b", 1.6, 0.8, 1.4]],
	"autumn": [["bush", 7.0, 0.5, 1.1], ["drybush", 5.0, 0.6, 1.2], ["moss_b", 0.5, 0.35, 0.8], ["moss_d", 0.4, 0.4, 0.9], ["log_big", 0.45, 0.6, 1.0], ["log", 0.8, 0.7, 1.2], ["stump", 0.8, 0.45, 0.85], ["branch_a", 4.0, 0.8, 1.5], ["branch_c", 3.0, 0.8, 1.5], ["rock_e", 0.8, 0.5, 1.1]],
	"snowy": [["drybush", 4.0, 0.5, 1.1], ["rock_a", 0.8, 0.5, 1.2], ["rock_c", 0.3, 0.4, 0.9], ["log", 0.6, 0.7, 1.1], ["stump", 0.7, 0.45, 0.8], ["branch_b", 2.0, 0.8, 1.4], ["rock_d", 1.4, 0.5, 1.2]],
	"desert": [["drybush", 8.0, 0.4, 1.1], ["cactus", 1.2, 0.4, 0.9], ["rock_a", 1.2, 0.4, 1.3], ["rock_b", 0.9, 0.4, 1.1], ["rock_d", 4.5, 0.3, 1.2], ["rock_e", 1.6, 0.3, 1.0], ["branch_c", 1.6, 0.8, 1.4], ["log", 0.4, 0.6, 1.0]],
	"badlands": [["drybush", 9.0, 0.4, 1.1], ["rock_a", 1.1, 0.4, 1.3], ["rock_b", 0.9, 0.4, 1.2], ["rock_d", 2.6, 0.4, 1.2], ["branch_c", 1.4, 0.8, 1.3]],
	"savanna": [["drybush", 13.0, 0.5, 1.2], ["rock_b", 0.7, 0.4, 1.1], ["rock_d", 1.3, 0.5, 1.2], ["log", 0.4, 0.7, 1.1], ["stump", 0.35, 0.4, 0.7], ["branch_a", 2.2, 0.8, 1.4]],
	"highland": [["bush", 6.0, 0.4, 0.8], ["drybush", 6.0, 0.4, 0.9], ["moss_e", 0.6, 0.35, 0.9], ["moss_f", 0.5, 0.35, 0.9], ["rock_a", 1.0, 0.5, 1.2], ["rock_d", 2.0, 0.5, 1.2]],
	"volcanic": [["drybush", 5.0, 0.4, 0.9], ["rock_c", 0.5, 0.4, 0.9], ["rock_a", 1.4, 0.4, 1.2], ["rock_d", 2.6, 0.5, 1.2], ["branch_c", 1.6, 0.8, 1.4]],
	"swamp": [["bush", 14.0, 0.5, 1.4], ["reeds", 8.0, 0.7, 1.3], ["log_big", 0.7, 0.6, 1.1], ["log", 1.0, 0.7, 1.2], ["stump", 1.0, 0.5, 0.9], ["moss_d", 0.6, 0.35, 0.8], ["branch_a", 4.0, 0.8, 1.5]],
	"jungle": [["bush", 26.0, 0.6, 1.7], ["moss_a", 0.8, 0.35, 0.9], ["moss_f", 0.6, 0.35, 0.9], ["log_big", 0.8, 0.6, 1.1], ["log", 0.9, 0.7, 1.2], ["stump", 0.6, 0.5, 0.9], ["branch_a", 5.0, 0.8, 1.5]],
	"tropical": [["bush", 15.0, 0.5, 1.4], ["rock_e", 0.9, 0.5, 1.1], ["moss_c", 0.35, 0.4, 0.8], ["log", 0.7, 0.7, 1.1], ["branch_b", 2.4, 0.8, 1.4]],
	"blossom": [["bush", 13.0, 0.5, 1.2], ["moss_b", 0.4, 0.35, 0.8], ["stump", 0.4, 0.45, 0.75], ["rock_d", 1.0, 0.5, 1.1], ["branch_b", 2.0, 0.8, 1.4]],
}
const FULLER := 2.2  ## how many times those numbers really stand there
const PAVING_PHOTO := [11, 11, 21, 20, 22, 20, 22, 11]  ## terrain.gdshader PAVED
const PAVING_LIFT := {11: 0.95, 20: 0.85, 21: 0.75, 22: 0.58}
const PAVING_SPAN := {11: 2.9, 20: 2.9, 21: 2.6, 22: 7.1}

var terrain_view: Node3D
var grass: Node3D  ## knows where houses and streets are, and the noise of the ground shader
var _houses := {}  ## square -> [house, ...]
var _rounds := {}  ## square -> [town square: middle and radius]
var _cells := {}
var _stones := {}
var _tasks := {}
var _wait := 0.0
var _wanted: Array = []
var _box := {}     ## thing -> its AABB
var _stone_mat: ShaderMaterial
static var _mesh := {}
static var _outline := {}  ## a stone -> some points of its skin


func setup(view: Node3D, meadow: Node3D, props: Array) -> void:
	terrain_view = view
	grass = meadow
	for p: Dictionary in props:
		if p.type == "house" and p.has("size"):
			var key := Vector2i(floori(float(p.pos[0]) / CELL), floori(float(p.pos[1]) / CELL))
			if not _houses.has(key):
				_houses[key] = []
			_houses[key].append(p)
	for isl: Dictionary in terrain_view.terrain.islands:
		for town: Dictionary in isl.get("towns", []):
			var wide := float(town.get("square_r", 0.0))
			if wide > 5.0:
				for k in int(wide * 1.1):  # what stands about at the edge of a market place
					var a := TAU * k / int(wide * 1.1) + 0.3 * sin(k * 7.3)
					var at := Vector2(town.pos[0], town.pos[1]) + Vector2.from_angle(a) * wide * (0.93 + 0.08 * sin(k * 3.1))
					var cell := Vector2i(floori(at.x / CELL), floori(at.y / CELL))
					if not _rounds.has(cell):
						_rounds[cell] = []
					_rounds[cell].append([at, a, hash([town.get("name", ""), k])])
	_stone_mat = ShaderMaterial.new()
	_stone_mat.shader = preload("res://src/view/cobble.gdshader")
	for k: String in ["albedo_tex", "nrao_tex"]:
		_stone_mat.set_shader_parameter(k, terrain_view._material.get_shader_parameter(k) if terrain_view._material else null)


## Every model once, while the loading screen is up.
func warm() -> void:
	for k: String in YardMaker.KINDS:
		for v in YardMaker.VARIANTS:
			_model(k, v)
	for k: String in TRADE:
		for v in 3:
			_model(k, v)
	for k: String in SCANNED:
		_model(k, 0)


func _model(kind: String, v: int) -> Mesh:
	var key := "%s#%d" % [kind, v]
	if not _mesh.has(key):
		if kind in SCANNED:
			_mesh[key] = Props.mesh(kind) if Props.has(kind) else null
		elif kind in TRADE:
			var node := PropMaker.make(kind, v)
			_mesh[key] = (node as MeshInstance3D).mesh if node is MeshInstance3D else null
			node.free()
		else:
			var m := YardMaker.new(hash([kind, v]))
			m.call(kind)
			_mesh[key] = m.commit()
	if _mesh[key] != null and not _box.has(key):
		_box[key] = (_mesh[key] as Mesh).get_aabb()
	if _mesh[key] != null and (kind.begins_with("rock") or kind.begins_with("moss")) and not _outline.has(key):  # (read once, behind the loading screen)
		var all: PackedVector3Array = preload("res://src/view/mesh_arrays.gd").of(_mesh[key], 0)[Mesh.ARRAY_VERTEX]
		var some := PackedVector3Array()
		for n in range(0, all.size(), maxi(all.size() / 60, 1)):
			some.append(all[n])
		_outline[key] = some
	return _mesh[key]


static func variants(kind: String) -> int:
	return 1 if kind in SCANNED else 3


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or terrain_view == null or grass == null:
		return
	var here := Vector2(camera.global_position.x, camera.global_position.z)
	_wait -= delta / maxf(Engine.time_scale, 1.0)
	if _wait <= 0.0:
		_wait = 0.4
		_scan(here)
	for k: Array in _tasks:
		if WorkerThreadPool.is_task_completed(_tasks[k][0]):
			WorkerThreadPool.wait_for_task_completion(_tasks[k][0])
			var made: Dictionary = _tasks[k][1]
			_tasks.erase(k)
			if k[1]:
				_lay(k[0], made)
			else:
				_set_out(k[0], made)
			break  # (one a frame)
	while _tasks.size() < (4 if _wanted.size() > 24 else 2) and not _wanted.is_empty():  # (just arrived somewhere: more hands)
		var w: Array = _wanted.pop_front()
		if _tasks.has(w):
			continue
		if grass._nbytes.is_empty():
			grass._earth(Vector2.ZERO)
			if grass._nbytes.is_empty():  # (the noise is still being made)
				_wait = 0.2
				return
		var made := {}
		_tasks[w] = [WorkerThreadPool.add_task(func() -> void: made.merge(stones(w[0]) if w[1] else plan(w[0])), false, "dressing"), made]


func _exit_tree() -> void:
	for k: Array in _tasks:
		WorkerThreadPool.wait_for_task_completion(_tasks[k][0])
	_tasks.clear()


func _reach() -> float:
	var settings := get_node_or_null("/root/Settings")
	return clampf(settings.effects_distance() / 400.0, 0.35, 1.25) if settings else 1.0


func _scan(here: Vector2) -> void:
	_wanted.clear()
	var scale := _reach()
	terrain_view._material.set_shader_parameter("stones_to", minf(STONE_RADIUS * scale, STONE_RADIUS))
	_stone_mat.set_shader_parameter("gone", minf(STONE_RADIUS * scale, STONE_RADIUS))
	for set_: Array in [[_stones, STONE_CELL, minf(STONE_RADIUS * scale, STONE_RADIUS), true], [_cells, CELL, RADIUS * scale, false]]:
		var cells: Dictionary = set_[0]
		var size: float = set_[1]
		var far: float = set_[2]
		for key: Vector2i in cells.keys():
			if ((Vector2(key) + Vector2(0.5, 0.5)) * size).distance_to(here) > far + size * 1.3:
				if cells[key]:
					cells[key].queue_free()
				cells.erase(key)
		var list: Array = []
		var span := int(ceilf(far / size))
		var c := Vector2i(floori(here.x / size), floori(here.y / size))
		for x in range(-span, span + 1):
			for z in range(-span, span + 1):
				var key := c + Vector2i(x, z)
				var d := ((Vector2(key) + Vector2(0.5, 0.5)) * size).distance_to(here)
				if d < far + size * 0.5 and not cells.has(key) and not _tasks.has([key, set_[3]]):
					list.append([d, key])
		list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for l: Array in list:
			_wanted.append([l[1], set_[3]])


## Are the paving stones right round here in place? (The loading screen waits for them after a jump.)
func laid(p: Vector2) -> bool:
	for d: Vector2 in [Vector2.ZERO, Vector2(9, 0), Vector2(-9, 0), Vector2(0, 9), Vector2(0, -9)]:
		if not _stones.has(Vector2i(floori((p.x + d.x) / STONE_CELL), floori((p.y + d.y) / STONE_CELL))):
			return false
	return true


func _height(p: Vector2) -> float:
	return terrain_view.terrain.height(p.x, p.y)


func _island(p: Vector2) -> int:
	return terrain_view.terrain.island_at(p.x, p.y)


## What stands in a square: {thing#variant: [[Transform3D, solid], ...], "plants": [...]}. On a worker thread: touches no node.
func plan(key: Vector2i) -> Dictionary:
	var out := {"v": absi(hash(key))}  # (one shape of each kind to a square: every other shape is another draw)
	var plants: Array = []
	var origin := Vector2(key) * CELL
	var i := _island(origin + Vector2.ONE * CELL / 2.0)
	if i < 0:
		return {}
	if grass._nbytes.is_empty():
		grass._earth(Vector2.ZERO)
	if grass._nbytes.is_empty():
		return {}
	for h: Dictionary in _houses.get(key, []):
		_by_house(h, out)
	for e: Array in _rounds.get(key, []):
		_at_the_market(e[0], e[1], e[2], out)
	var isl: Dictionary = terrain_view.terrain.islands[i]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(isl.seed), "wild", key.x, key.y])
	var thick: float = 0.35 + 1.5 * grass._sample(origin * 0.0061 + Vector2(0.31, 0.77))  # (whole stretches fuller, others open)
	for w: Array in WILD.get(terrain_view.kind_of(isl), WILD.temperate):
		var many: float = float(w[1]) * thick * FULLER
		for k in int(many) + int(rng.randf() < many - int(many)):
			var p := origin + Vector2(rng.randf(), rng.randf()) * CELL
			var size := rng.randf_range(w[2], w[3])
			var yaw := rng.randf() * TAU
			var v := rng.randi()
			var y := _height(p)
			if y < 2.3 or _taken(p, 1.6) or _island(p) != i or (isl.has("rivers") and terrain_view.terrain.water_at(p.x, p.y) > y - 0.3):
				continue
			var up := _up(p)
			if up.y < 0.82 or _in_the_way(isl, p):
				continue
			if w[0] in ["bush", "drybush", "reeds", "cactus"]:  # they stand in company
				for j in 1 + v % 3:
					var q := p + Vector2.from_angle(yaw + j * 2.2) * (0.0 if j == 0 else 0.9 + 0.5 * size)
					if not _taken(q, 0.8):
						plants.append({"kind": w[0], "x": q.x, "z": q.y, "y": _height(q), "scale": size * (1.0 if j == 0 else 0.65), "yaw": yaw + j})
				continue
			var box: AABB = _box.get("%s#0" % w[0], AABB())
			var sink: float = box.size.y * size * (0.22 if str(w[0]).begins_with("rock") or str(w[0]).begins_with("moss") else 0.08)
			var turn := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, yaw)
			_put(out, str(w[0]), 0, Transform3D(turn.scaled(Vector3.ONE * size), Vector3(p.x, y - sink - box.position.y * size, p.y)))
	if not plants.is_empty():
		out.plants = plants
	return out


func _up(p: Vector2) -> Vector3:
	return Vector3(_height(p - Vector2(0.8, 0)) - _height(p + Vector2(0.8, 0)), 1.6, _height(p - Vector2(0, 0.8)) - _height(p + Vector2(0, 0.8))).normalized()


## A house, a street or a stall within `room` of here?
func _taken(p: Vector2, room: float) -> bool:
	for d: Vector2 in [Vector2.ZERO, Vector2(room, 0), Vector2(-room, 0), Vector2(0, room), Vector2(0, -room)]:
		if grass.is_blocked(p + d):
			return true
	return false


func _in_the_way(isl: Dictionary, p: Vector2) -> bool:
	for pad: Dictionary in isl.get("pads", []):
		if p.distance_to(Vector2(pad.pos[0], pad.pos[1])) < float(pad.radius) * 1.15:
			return true
	for t: Dictionary in isl.get("towns", []):  # (in a town the wild keeps to the edges: the yards are planned house by house)
		if p.distance_to(Vector2(t.pos[0], t.pos[1])) < float(t.radius) * 0.9:
			return true
	return isl.has("dock") and p.distance_to(Vector2(isl.dock[0], isl.dock[1])) < 16.0


func _put(out: Dictionary, kind: String, _v: int, at: Transform3D) -> void:
	var key := "%s#%d" % [kind, (int(out.v) + hash(kind)) % variants(kind)]
	if not out.has(key):
		out[key] = []
	out[key].append(at)


## The stores round a house and its yard. `h` = the house in the world's plan.
func _by_house(h: Dictionary, out: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([str(h.get("name", "")), "yard"])
	var yaw := deg_to_rad(float(h.get("rot", 0.0)))
	var turn := Basis(Vector3.UP, yaw)
	var mid := Vector3(h.pos[0], 0.0, h.pos[1])
	var half := Vector3(h.size[0], 0.0, h.size[2]) / 2.0
	var busy := rng.randf_range(0.35, 0.85)
	# along the back and the two sides (the front belongs to the street and to those who live there)
	for wall: Array in [[Vector3(0, 0, -1), half.z, half.x, -half.x + 0.7, half.x - 0.7], [Vector3(1, 0, 0), half.x, half.z, -half.z + 0.7, half.z - 3.4], [Vector3(-1, 0, 0), half.x, half.z, -half.z + 0.7, half.z - 3.4]]:
		var n: Vector3 = wall[0]
		var along := Vector3(-n.z, 0, n.x) if n.z != 0.0 else Vector3(0, 0, 1)
		var s: float = wall[3] + rng.randf() * 0.6
		while s < float(wall[4]):
			if rng.randf() > busy:
				s += rng.randf_range(1.0, 2.4)
				continue
			var stack: Array = STACKS[rng.randi() % STACKS.size()]
			for it: Array in stack:
				var local: Vector3 = n * (float(wall[1]) + float(it[2]) + 0.06) + along * (s + float(it[1]))
				if absf((s + float(it[1]))) > float(wall[2]) - 0.2:
					continue
				var w := mid + turn * local
				var p := Vector2(w.x, w.z)
				var outward := turn * n
				if grass.is_blocked(p + Vector2(outward.x, outward.z) * 0.35):  # a wing, a street, the neighbour's wall
					continue
				var y := _height(p)
				if y < 1.0 or absf(y - _height(p - Vector2(outward.x, outward.z) * 0.6)) > 0.35 or float(h.get("plinth", 0.0)) > 0.6:
					continue
				# every model's own long side lies along Z, its back to -X
				var facing := Basis(Vector3.UP, atan2(outward.x, outward.z) - PI / 2.0 + (float(it[4]) if str(it[0]) in SCANNED else 0.0) + rng.randf_range(-0.08, 0.08))
				_put(out, it[0], rng.randi(), Transform3D(facing.scaled(Vector3.ONE * float(it[5]) * rng.randf_range(0.94, 1.05)), Vector3(p.x, y + float(it[3]), p.y)))
			s += rng.randf_range(1.9, 3.4)
	if not _crowded(h):
		_yard(rng, turn, _yard_at(h), out)


## A heap of goods at the edge of the square, its back to the houses.
func _at_the_market(at: Vector2, a: float, seed_: int, out: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	if rng.randf() < 0.3 or _taken(at, 0.9):
		return
	var roll := rng.randf()
	var stack: Array = [["handcart", 0.0, 0.0, 0.0, 0.0, 0.9]] if roll < 0.16 else ([["hay_heap", 0.0, 0.0, 0.0, 0.0, 0.7]] if roll < 0.26 else STACKS[[0, 1, 2, 3, 4, 5, 13][rng.randi() % 7]])
	var inward := -Vector2.from_angle(a)
	var side := inward.orthogonal()
	for it: Array in stack:
		var p := at + side * float(it[1]) + inward * (float(it[2]) - 0.4)
		if grass.is_blocked(p):
			continue
		var turn := Basis(Vector3.UP, atan2(inward.x, inward.y) - PI / 2.0 + (float(it[4]) if str(it[0]) in SCANNED else 0.0) + rng.randf_range(-0.2, 0.2))
		_put(out, it[0], rng.randi(), Transform3D(turn.scaled(Vector3.ONE * float(it[5])), Vector3(p.x, _height(p) + float(it[3]), p.y)))


## Behind the house, where there is room: a garden with its fence, or the place where things get done.
func _yard_at(h: Dictionary) -> Vector3:
	var shift := float(posmod(hash([str(h.get("name", "")), "shift"]), 200)) / 100.0 - 1.0
	return Vector3(h.pos[0], 0.0, h.pos[1]) + Basis(Vector3.UP, deg_to_rad(float(h.get("rot", 0.0)))) * Vector3(shift, 0, -float(h.size[2]) / 2.0 - 4.6)


## Would a neighbour's yard lie across this one? The one whose name comes first has it.
func _crowded(h: Dictionary) -> bool:
	var c := _yard_at(h)
	var key := Vector2i(floori(float(h.pos[0]) / CELL), floori(float(h.pos[1]) / CELL))
	for x in range(-1, 2):
		for z in range(-1, 2):
			for o: Dictionary in _houses.get(key + Vector2i(x, z), []):
				if str(o.name) < str(h.name) and _yard_at(o).distance_to(c) < 6.2:
					return true
	return false


func _yard(rng: RandomNumberGenerator, turn: Basis, c: Vector3, out: Dictionary) -> void:
	var flat: Array = []
	for d: Vector3 in [Vector3(-2.4, 0, -2.4), Vector3(2.4, 0, -2.4), Vector3(-2.4, 0, 2.2), Vector3(2.4, 0, 2.2), Vector3.ZERO]:
		var w := c + turn * d
		if grass.is_blocked(Vector2(w.x, w.z)):
			return
		flat.append(_height(Vector2(w.x, w.z)))
	if flat.min() < 1.6 or float(flat.max()) - float(flat.min()) > 1.2:
		return
	var roll := rng.randf()
	var place := func(kind: String, d: Vector3, more: float, size := 1.0) -> void:
		var w := c + turn * d
		_put(out, kind, rng.randi(), Transform3D((turn * Basis(Vector3.UP, more)).scaled(Vector3.ONE * size), Vector3(w.x, _height(Vector2(w.x, w.z)), w.z)))
	if roll < 0.55:
		var kinds := ["cabbages", "leeks", "beans"]
		place.call(kinds[rng.randi() % 3], Vector3(-0.1, 0, 0), 0.0)
		var fence: String = "wattle" if rng.randf() < 0.5 else "rail_fence"
		for k in 2:  # three sides of it, the fourth lets them in
			place.call(fence, Vector3(-1.9, 0, -1.0 + k * 2.0), 0.0)
			place.call(fence, Vector3(1.9, 0, -1.0 + k * 2.0), PI)
			place.call(fence, Vector3(-1.0 + k * 2.0, 0, -2.0), PI / 2.0)
		if rng.randf() < 0.5:
			place.call("bucket_a", Vector3(1.3, 0, 2.3), rng.randf() * TAU, 0.9)
	elif roll < 0.72:
		place.call("stump", Vector3(0.4, 0, 0.3), rng.randf() * TAU, 0.55)
		place.call("logs_cut", Vector3(-1.5, 0, -0.5), 0.2)
		place.call("firewood", Vector3(1.9, 0, -0.8), PI)
		place.call("branch_a", Vector3(-0.4, 0, 1.4), rng.randf() * TAU)
	elif roll < 0.86:
		place.call("hen_house", Vector3(-0.8, 0, -0.9), rng.randf_range(-0.4, 0.4))
		place.call("trough", Vector3(1.2, 0, 0.4), 0.7)
		place.call("rail_fence", Vector3(-1.0, 0, -2.2), PI / 2.0)
		place.call("rail_fence", Vector3(1.0, 0, -2.2), PI / 2.0)
	else:
		place.call("laundry", Vector3(0.2, 0, -0.4), PI / 2.0)
		place.call("hay_heap", Vector3(-1.4, 0, -1.7), 0.0, 0.6)
		place.call("tub", Vector3(1.1, 0, 0.9), 0.0)


## The square becomes nodes.
func _set_out(key: Vector2i, made: Dictionary) -> void:
	if made.size() < 2:
		_cells[key] = null
		return
	var origin := Vector2(key) * CELL
	var body := StaticBody3D.new()
	body.name = "Dressing_%d_%d" % [key.x, key.y]
	body.add_to_group("prop")
	body.position = Vector3(origin.x, 0, origin.y)
	for k: String in made:
		if k in ["plants", "v"]:
			continue
		var kind := k.get_slice("#", 0)
		var mesh := _model(kind, int(k.get_slice("#", 1)))
		if mesh == null:
			continue
		var list: Array = made[k]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = list.size()
		var box: AABB = _box[k]
		for n in list.size():
			var t: Transform3D = list[n]
			t.origin -= body.position
			mm.set_instance_transform(n, t)
			if kind in LOOKS_ONLY or box.size.y * t.basis.x.length() < 0.3:
				continue
			var shape := CollisionShape3D.new()
			shape.shape = _shape(k, box, t.basis.x.length())
			shape.transform = Transform3D(t.basis.orthonormalized(), t * box.get_center())
			body.add_child(shape)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = k.replace("#", "_")
		mmi.multimesh = mm
		var big := maxf(box.size.y, maxf(box.size.x, box.size.z))
		mmi.visibility_range_end = SMALL if big < 0.7 else (50.0 if big < 1.6 else 85.0)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if box.size.y > 0.85 or kind in NEAR_HOUSES or kind.begins_with("moss") else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(mmi)
	add_child(body)
	_cells[key] = body
	var by := {}
	for p: Dictionary in made.get("plants", []):
		if not by.has(p.kind):
			by[p.kind] = []
		by[p.kind].append(p)
	for kind: String in by:
		var v := (int(made.v) + hash(kind)) % FloraView.TreeMaker.VARIANTS
		var list: Array = by[kind]
		var dry: float = FloraView.TreeMaker.dryness(kind)
		for lod in 2:  # the full bush near you, the light one from there on
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = FloraView.TreeMaker.mesh(kind, v, lod)
			mm.instance_count = list.size()
			for n in list.size():
				var p: Dictionary = list[n]
				mm.set_instance_transform(n, Transform3D(Basis(Vector3.UP, p.yaw).scaled(Vector3.ONE * p.scale), Vector3(p.x - origin.x, p.y - 0.15, p.z - origin.y)))
				var vary := fposmod(p.yaw * 7.13, 1.0)
				mm.set_instance_custom_data(n, Color(vary, clampf(dry + (vary - 0.5) * 0.15, 0.0, 1.0), 0.0, 0.0))
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Bush_%s_%d" % [kind, lod]
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_begin = 0.0 if lod == 0 else 36.0
			mmi.visibility_range_end = 36.0 if lod == 0 else 110.0
			body.add_child(mmi)


static var _shapes := {}


func _shape(k: String, box: AABB, scale: float) -> Shape3D:
	var size := snappedf(scale, 0.05)
	var name_ := "%s@%.2f" % [k, size]
	if not _shapes.has(name_):
		var s := box.size * size
		if k.begins_with("barrel") or k.begins_with("tub") or k.begins_with("stump"):
			var c := CylinderShape3D.new()
			c.radius = maxf(s.x, s.z) * 0.46
			c.height = s.y
			_shapes[name_] = c
		elif k.begins_with("rock") or k.begins_with("moss"):  # its own outline, a little inside the stone
			var c := ConvexPolygonShape3D.new()
			var pts := PackedVector3Array()
			for q: Vector3 in _outline[k]:
				pts.append((q - box.get_center()) * size * 0.97)
			c.points = pts
			_shapes[name_] = c
		else:
			var b := BoxShape3D.new()
			b.size = Vector3(maxf(s.x, 0.06), s.y, maxf(s.z, 0.06)) * Vector3(0.94, 1.0, 0.97)
			_shapes[name_] = b
	return _shapes[name_]


# ------------------------------------------------------------------ the paving

## Real stones where the ground shader paints paving (the same noise, the same sums: terrain.gdshader "streets").
func stones(key: Vector2i) -> Dictionary:
	var origin := Vector2(key) * STONE_CELL
	var i := _island(origin + Vector2.ONE * STONE_CELL / 2.0)
	if i < 0:
		return {}
	var m := 17
	var step := STONE_CELL / (m - 1)
	var road: PackedFloat32Array = terrain_view._road_field(m - 1, step, origin)
	if road.is_empty():
		return {}
	var ground := PackedFloat32Array()
	for iz in m:
		for ix in m:
			ground.append(_height(origin + Vector2(ix, iz) * step))
	var snowy: bool = terrain_view.kind_of(terrain_view.terrain.islands[i]) == "snowy"
	var folk := clampi(int(terrain_view.land_of(i)) / 16, 0, 7)
	var photo: int = PAVING_PHOTO[folk]
	var bright: float = PAVING_LIFT[photo]
	var span: float = PAVING_SPAN[photo]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([key.x, key.y, "stones"])
	var pts := PackedVector3Array()
	var nor := PackedVector3Array()
	var col := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	var fpts := PackedVector3Array()  # the same stones, round and rough, for those at your feet
	var fnor := PackedVector3Array()
	var fcol := PackedColorArray()
	var fuv := PackedVector2Array()
	var fuv2 := PackedVector2Array()
	var fidx := PackedInt32Array()
	var gap := 0.40 if folk in [2, 5] else 0.34
	var rows := int(STONE_CELL / (gap * 0.87))
	var cols := int(STONE_CELL / gap)
	for row in rows:
		for c in cols:
			var l := Vector2((c + 0.5 * (row % 2) + 0.25 + rng.randf_range(-0.13, 0.13)) * gap, (row + 0.5 + rng.randf_range(-0.12, 0.12)) * STONE_CELL / rows)
			var size := gap * rng.randf_range(0.51, 0.60)
			var turn := rng.randf() * TAU
			var tone := rng.randf_range(0.78, 1.2)
			var proud := rng.randf_range(0.018, 0.05)
			var tip := Vector2(rng.randf_range(-0.06, 0.06), rng.randf_range(-0.06, 0.06))
			var g := l / step
			var gx := clampi(int(g.x), 0, m - 2)
			var gz := clampi(int(g.y), 0, m - 2)
			var f := g - Vector2(gx, gz)
			var edge := lerpf(lerpf(road[gz * m + gx], road[gz * m + gx + 1], f.x), lerpf(road[(gz + 1) * m + gx], road[(gz + 1) * m + gx + 1], f.x), f.y)
			if edge > 0.2:
				continue
			var p := origin + l
			var fine: float = grass._sample(p * 0.11)
			var patch: float = grass._sample(p * 0.017 + Vector2(0.37, 0.11))
			var wide: float = grass._sample(p * 0.0031)
			var jit: float = (grass._sample(p * 0.33) - 0.5) * 1.5 + (fine - 0.5) * 0.7 + (patch - 0.5) * 0.8
			var laid := lerpf(0.30, 0.56, smoothstep(0.35, 0.65, wide))
			var cobble: float = smoothstep(laid - 0.07, laid + 0.07, grass._sample(p * 0.037 + Vector2(0.7, 0.2)) + (fine - 0.5) * 0.22) * (1.0 - smoothstep(-0.9, 0.1, edge + jit * 0.8))
			if cobble < 0.24 or (snowy and grass._snowed(p, ground[gz * m + gx]) > 0.5):
				continue
			proud *= clampf(0.35 + cobble, 0.5, 1.0)  # (at the edge of the paving they lie deeper)
			var h00 := ground[gz * m + gx]
			var h10 := ground[gz * m + gx + 1]
			var h01 := ground[(gz + 1) * m + gx]
			var h11 := ground[(gz + 1) * m + gx + 1]
			var y := h00 + (h10 - h00) * f.x + (h01 - h00) * f.y if f.x + f.y <= 1.0 else h11 + (h01 - h11) * (1.0 - f.x) + (h10 - h11) * (1.0 - f.y)
			var slope := Vector2(h10 - h00, h01 - h00) / step
			var first := pts.size()
			var where := p / span
			tone *= bright * (0.86 + 0.28 * wide) * (0.93 + 0.14 * fine)
			const SIDES := 7
			pts.append(Vector3(l.x, y + proud + 0.006, l.y))
			nor.append(Vector3(-tip.x - slope.x, 1.0, -tip.y - slope.y).normalized())
			col.append(Color(tone * 0.5, 1.0, fposmod(turn, 1.0), photo / 40.0))
			uv.append(l)
			uv2.append(where)
			for ring in 3:  # the flat of it, its worn shoulder, its foot in the earth
				for s in SIDES:
					var a := turn + TAU * (s + 0.5 * sin(turn * 3.0 + s * 2.4) * 0.6) / SIDES
					var out := Vector2(cos(a), sin(a) * (0.86 + 0.14 * sin(turn * 5.0)))
					var rad: float = size * (0.78 if ring == 0 else (0.98 if ring == 1 else 1.03))
					var o := out * rad
					var up: float = proud + (o.x * tip.x + o.y * tip.y) * 0.5 if ring == 0 else (proud * 0.45 if ring == 1 else -0.05)
					pts.append(Vector3(l.x + o.x, y + up + o.x * slope.x + o.y * slope.y, l.y + o.y))
					var tilt: float = 0.12 if ring == 0 else (0.9 if ring == 1 else 3.0)
					nor.append(Vector3(out.x * tilt - slope.x, 1.0, out.y * tilt - slope.y).normalized())
					col.append(Color(tone * 0.5, 1.0 if ring == 0 else (0.72 if ring == 1 else 0.15), fposmod(turn, 1.0), photo / 40.0))
					uv.append(l + o)
					uv2.append(where)
			# the fine stone: 14 sides, 5 rings of a worn dome, each point knocked about a little
			const ROUND := 14
			const RINGS := [[0.34, 1.12, 1.0], [0.6, 1.02, 1.0], [0.8, 0.82, 0.9], [0.96, 0.45, 0.68], [1.05, -0.5, 0.12]]  # radius, height, light
			var ff := fpts.size()
			var ring_pts := PackedVector3Array([Vector3(l.x, y + proud * 1.15 + 0.006, l.y)])
			var shade := PackedFloat32Array([1.0])
			for ring: Array in RINGS:
				for s in ROUND:
					var a := turn + TAU * (s + 0.35 * sin(turn * 3.0 + s * 2.4)) / ROUND
					var out := Vector2(cos(a), sin(a) * (0.86 + 0.14 * sin(turn * 5.0)))
					var knock := sin(turn * 91.0 + s * 12.9898 + float(ring[0]) * 78.233)
					var o: Vector2 = out * size * float(ring[0]) * (1.0 + 0.13 * sin(turn * 7.0 + s * TAU * 3.0 / ROUND) + 0.035 * knock)
					var up: float = proud * float(ring[1]) * (1.0 + 0.22 * sin(turn * 53.0 + s * 4.1 + float(ring[0]) * 9.0)) + (o.x * tip.x + o.y * tip.y) * 0.5 * float(ring[2])
					ring_pts.append(Vector3(l.x + o.x, y + up + o.x * slope.x + o.y * slope.y, l.y + o.y))
					shade.append(ring[2])
			var tris := PackedInt32Array()
			for s in ROUND:
				var n := (s + 1) % ROUND
				tris.append_array([0, 1 + s, 1 + n])
				for ring in RINGS.size() - 1:
					var a0 := 1 + ring * ROUND
					var b0 := a0 + ROUND
					tris.append_array([a0 + s, b0 + s, b0 + n, a0 + s, b0 + n, a0 + n])
			var smooth := PackedVector3Array()
			smooth.resize(ring_pts.size())
			for t in range(0, tris.size(), 3):
				var face := (ring_pts[tris[t + 2]] - ring_pts[tris[t]]).cross(ring_pts[tris[t + 1]] - ring_pts[tris[t]])
				if face.y < 0.0:
					face = -face
				for k in 3:
					smooth[tris[t + k]] += face
			for v in ring_pts.size():
				var q := ring_pts[v]
				fpts.append(q)
				fnor.append(smooth[v].normalized())
				fcol.append(Color(tone * 0.5, shade[v], fposmod(turn, 1.0), photo / 40.0))
				fuv.append(Vector2(q.x, q.z))
				fuv2.append(where)
			for t in tris:
				fidx.append(ff + t)
			for s in SIDES:
				var n := (s + 1) % SIDES
				idx.append_array([first, first + 1 + s, first + 1 + n])
				for ring in 2:
					var a0 := first + 1 + ring * SIDES
					var b0 := a0 + SIDES
					idx.append_array([a0 + s, b0 + s, b0 + n, a0 + s, b0 + n, a0 + n])
	if pts.is_empty():
		return {}
	return {"stones": _arrays(fpts, fnor, fcol, fuv, fuv2, fidx), "far": _arrays(pts, nor, col, uv, uv2, idx)}


static func _arrays(pts: PackedVector3Array, nor: PackedVector3Array, col: PackedColorArray, uv: PackedVector2Array, uv2: PackedVector2Array, idx: PackedInt32Array) -> Array:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pts
	arr[Mesh.ARRAY_NORMAL] = nor
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	return arr


func _lay(key: Vector2i, made: Dictionary) -> void:
	if made.is_empty():
		_stones[key] = null
		return
	var mi := _stone_node(made.stones)
	mi.name = "Stones_%d_%d" % [key.x, key.y]
	mi.visibility_range_end = FINE_TO
	var far := _stone_node(made.far)
	far.visibility_range_begin = FINE_TO
	mi.add_child(far)
	mi.position = Vector3(key.x * STONE_CELL, 0.0, key.y * STONE_CELL)
	add_child(mi)
	_stones[key] = mi


func _stone_node(arrays: Array) -> MeshInstance3D:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _stone_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
