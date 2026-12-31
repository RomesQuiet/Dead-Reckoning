extends Node3D
## The landmarks of src/sim/places.gd in the world (node Generated/Places): worked out and shaped on worker threads as you come
## near an island, put down one at a time, taken away behind you. Coming upon one names it (a little experience, a mark on
## your map); E looks at it and tells what it is. The solid shape is the very stones you see.

const Places := preload("res://src/sim/places.gd")
const PlaceMaker := preload("res://src/view/place_maker.gd")
const PropMaker := preload("res://src/view/prop_maker.gd")
const NEAR := 430.0
const GONE := 560.0
const SEEN := 420.0
const FOUND := 11.0  ## metres from its edge at which you have found it

var gen: Node
var of := {}  ## island index -> [places] (null while worked out)
var up := {}  ## place id -> {place, body, reach}
var _wait := 0.0
var _jobs: Array = []  ## [task, out dictionary]


func _exit_tree() -> void:
	for j: Array in _jobs:
		WorkerThreadPool.wait_for_task_completion(j[0])
	_jobs.clear()


func _process(delta: float) -> void:
	for k in range(_jobs.size() - 1, -1, -1):
		if WorkerThreadPool.is_task_completed(_jobs[k][0]):
			WorkerThreadPool.wait_for_task_completion(_jobs[k][0])
			var out: Dictionary = _jobs[k][1]
			_jobs.remove_at(k)
			if out.has("places"):
				of[out.island] = out.places
			elif up.has(out.place.id):
				_put(out)
			return  # (one a frame)
	_wait -= delta / maxf(Engine.time_scale, 1.0)
	if _wait > 0.0 or gen == null or gen.world.is_empty():
		return
	_wait = 0.25
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player:
		look_round(player)


func look_round(player: Node3D) -> void:
	var here := Vector2(player.global_position.x, player.global_position.z)
	for i in gen.world.islands.size():
		var isl: Dictionary = gen.world.islands[i]
		var far := here.distance_to(Vector2(isl.pos[0], isl.pos[1])) - float(isl.radius) * 1.25
		if far > NEAR:
			continue
		if not of.has(i):
			of[i] = []
			var job := {"island": i}
			var seed: int = int(gen.world.seed)
			var ground: RefCounted = gen.terrain.terrain
			var names := family_names(isl)
			_jobs.append([WorkerThreadPool.add_task(func() -> void: job.places = Places.make(seed, i, isl, ground, names), false, "places of an island"), job])
			return
		for p: Dictionary in of[i]:
			var d := here.distance_to(Vector2(p.pos.x, p.pos.z))
			if d < NEAR and not up.has(p.id) and _jobs.size() < 2:
				up[p.id] = {"place": p, "body": null, "reach": 3.0}
				var out := {"place": p}
				_jobs.append([WorkerThreadPool.add_task(func() -> void: out.parts = PlaceMaker.work(p.kind, p.seed), false, "a landmark"), out])
	for id: String in up.keys():
		var u: Dictionary = up[id]
		var d := here.distance_to(Vector2(u.place.pos.x, u.place.pos.z))
		if d > GONE and u.body != null:
			u.body.queue_free()
			up.erase(id)
		elif u.body != null and d < float(u.reach) + FOUND and absf(player.global_position.y - u.place.pos.y) < 14.0 and player.get("places") != null and not id in player.places:
			_find(player, u.place)


## The families that live there, for its graves and stories.
func family_names(isl: Dictionary) -> Array:
	var out := {}
	for p: Dictionary in gen.world.get("people", []):
		if str(p.get("stats", p).get("island", "")) == str(isl.name):
			out[str(p.get("stats", p).get("name", "")).get_slice(" ", 1)] = true
	out.erase("")
	if out.size() < 4:
		var all: Array = gen._config.last_names
		for k in 6:
			out[str(all[posmod(hash([str(isl.name), k]), all.size())])] = true
	return out.keys()


func _put(out: Dictionary) -> void:
	var p: Dictionary = out.place
	var mesh := ArrayMesh.new()
	var kept: Array = []
	for what: String in out.parts:
		if (out.parts[what][Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
			continue
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out.parts[what])
		mesh.surface_set_material(mesh.get_surface_count() - 1, PropMaker.material(what))
		kept.append(out.parts[what])
	var body := StaticBody3D.new()
	body.name = "Place_%s" % p.id
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_to_group("building")  # (nothing is dropped on it, people walk round it)
	add_child(body)
	var box := mesh.get_aabb()
	_lay(body, p, maxf(box.size.x, box.size.z) * 0.38)
	var mi := MeshInstance3D.new()
	mi.name = "Look"
	mi.mesh = mesh
	mi.visibility_range_end = SEEN
	body.add_child(mi)
	var faces := PackedVector3Array()
	for a: Array in kept:
		faces.append_array(a[Mesh.ARRAY_VERTEX])
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	if p.kind == "beacon" or p.kind == "try_pots":
		body.add_to_group("sound_spot")
		body.set_meta("sound", "still")
	up[p.id].body = body
	up[p.id].reach = maxf(box.size.x, box.size.z) * 0.5


## What stands upright stands level, deep enough on its low side; everything else lies as the ground lies.
const UPRIGHT := ["lookout", "windmill", "gallows", "bell", "statue", "arch", "shrine", "pit_head", "chapel", "hut", "beacon", "cairn", "message_stone"]
func _lay(body: Node3D, p: Dictionary, wide: float) -> void:
	var g: RefCounted = gen.terrain.terrain
	var ex: float = g.height(p.pos.x + wide, p.pos.z)
	var wx: float = g.height(p.pos.x - wide, p.pos.z)
	var sz: float = g.height(p.pos.x, p.pos.z + wide)
	var nz: float = g.height(p.pos.x, p.pos.z - wide)
	if p.kind in UPRIGHT:
		body.global_position = p.pos - Vector3(0, clampf(p.pos.y - minf(minf(ex, wx), minf(sz, nz)), 0.0, 0.9) * 0.7, 0)
		body.rotation.y = float(p.yaw)
		return
	var n := Vector3(wx - ex, 2.0 * wide, nz - sz).normalized()
	var turn := Basis(Vector3.UP, float(p.yaw))
	var axis := Vector3.UP.cross(n)
	if axis.length() > 0.001:
		turn = Basis(axis.normalized(), minf(Vector3.UP.angle_to(n), 0.35)) * turn
	body.global_transform = Transform3D(turn, Vector3(p.pos.x, lerpf(p.pos.y, (ex + wx + sz + nz) / 4.0, 0.5) - 0.06, p.pos.z))


func _find(player: Node3D, p: Dictionary) -> void:
	player.places.append(p.id)
	for f: Array in player.found_places.duplicate():  # (somebody had told you of it)
		if f.size() > 3 and str(f[3]) == str(p.id) or f[0] == p.name and Vector2(f[1] - p.pos.x, f[2] - p.pos.z).length() < 30.0:
			player.found_places.erase(f)
	player.found_places.append([p.name, p.pos.x, p.pos.z, str(p.id), true])
	get_node("/root/Errands").known._touch()
	player.gain_xp("place")
	get_node("/root/SaveGame").announce(tr(p.name), tr("You have found a place. (E: look at it)"))


## The place you stand at (or in), {} = none.
func near(at: Vector3) -> Dictionary:
	for id: String in up:
		var u: Dictionary = up[id]
		if u.body != null and Vector2(at.x - u.place.pos.x, at.z - u.place.pos.z).length() < float(u.reach) + 1.6 and absf(at.y - u.place.pos.y) < 9.0:
			return u.place
	return {}


## E: what it is.
func look(p: Dictionary) -> void:
	var box: Node = get_tree().get_first_node_in_group("dialogue_box")
	box.menu("%s\n%s" % [p.name, p.text], [{"text": "Close", "call": box.close}])
