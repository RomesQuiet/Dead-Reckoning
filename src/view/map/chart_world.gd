extends Node2D
## What is drawn in world metres on the chart: each visited island's ground (tiles worked out on worker threads,
## sim/chart_tiles.gd) with its rivers, lakes, streets, walls and houses on top. Each island is one node moved and
## scaled by the camera, so panning and zooming redraw nothing that hasn't changed.
## It works only while the chart is open: stop() ends it, and only each island's whole picture is kept.

const Tiles := preload("res://src/sim/chart_tiles.gd")
const Cache := preload("res://src/view/terrain_cache.gd")
const Island := preload("res://src/view/map/chart_island.gd")
const KEEP := 360  ## tile pictures held while the chart is open (~70 KB each)
const TOWN_BELOW := 16.0  ## m/px: streets and houses show from here

var _gen: Node
var _isles := {}  ## island index -> chart_island node
var _tex := {}  ## Vector4i(island, depth, x, y) -> [ImageTexture, last used]
var _jobs := {}  ## same key -> {task, stop, out}
var _want: Array = []  ## keys wanted and not yet worked on, most wanted first
var _seed := -2
var _tick := 0
var _stop := {"now": false}
var workers := clampi(OS.get_processor_count() - 2, 1, 6)


## Forget everything (another world).
func reset(gen: Node, seed: int) -> void:
	if seed == _seed and gen == _gen:
		return
	stop()
	for n: Node in _isles.values():
		n.queue_free()
	_isles = {}
	_tex = {}
	_gen = gen
	_seed = seed


## One frame while the chart is open. `known` = indices of the islands you have been to; `view` = the chart's camera.
func step(known: Array, view: RefCounted, options: Dictionary) -> void:
	if _gen == null or _gen.terrain == null:
		return
	_tick += 1
	_collect()
	var scale: float = view.scale()
	var seen: Rect2 = view.world_rect()
	var pixels := maxf(get_viewport().get_screen_transform().get_scale().x, 1.0)  # a bigger window than the drawing: finer tiles
	var wanted: float = view.mpp / pixels * 1.35
	var order: Array = []  # [depth, distance, key]
	var islands: Array = _gen.world.islands
	for i: int in known:
		if i < 0 or i >= islands.size():
			continue
		var isl: Dictionary = islands[i]
		var rad := float(isl.radius)
		var c := Vector2(isl.pos[0], isl.pos[1])
		var node: Node2D = _island(i)
		var root := Vector4i(i, 0, 0, 0)
		if not _tex.has(root) and not _jobs.has(root):
			order.append([0, c.distance_to(view.center), root])
		var on := seen.grow(rad * 1.3).has_point(c)
		node.visible = on
		if not on:
			continue
		node.position = view.to_screen(c)
		node.scale = Vector2(scale, scale)
		var depth := Tiles.depth_for(rad, wanted)
		var draw: Array = []
		var local := Rect2(seen.position - c, seen.size)
		for key: Vector3i in Tiles.visible(rad, depth, local):
			var up := 0
			while up <= key.x:
				var a := Tiles.ancestor(key, up)
				var found: Variant = _tex.get(Vector4i(i, a.x, a.y, a.z))
				if found != null:
					found[1] = _tick
					draw.append([found[0], Tiles.rect(rad, key), Tiles.region(key, up)])
					break
				up += 1
			if up > 0:  # wanted: the tile itself, and first a rough one two levels up
				for want: Vector3i in [Tiles.ancestor(key, mini(2, key.x)), key]:
					var k := Vector4i(i, want.x, want.y, want.z)
					if not _tex.has(k) and not _jobs.has(k):
						order.append([want.x, (c + Tiles.rect(rad, want).get_center()).distance_to(view.center), k])
		node.show_tiles(draw)
		node.look(view.mpp, options)
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	_want = []
	var listed := {}
	for o: Array in order:
		if not listed.has(o[2]):
			listed[o[2]] = true
			_want.append(o[2])
	_start()
	_trim()


## Tiles still being worked out or waiting for it (0 = the chart is complete).
func pending() -> int:
	return _jobs.size() + _want.size()


func has_island(i: int) -> bool:
	return _tex.has(Vector4i(i, 0, 0, 0))


## The island's whole picture for a small view of it (null until it has been worked out).
func picture(i: int) -> Texture2D:
	var found: Variant = _tex.get(Vector4i(i, 0, 0, 0))
	return null if found == null else found[0]


## The chart closed: nothing keeps working, and only the whole-island pictures are kept.
func stop() -> void:
	_stop.now = true
	for key: Vector4i in _jobs.keys():
		WorkerThreadPool.wait_for_task_completion(_jobs[key].task)
	_jobs = {}
	_want = []
	_stop = {"now": false}
	for key: Vector4i in _tex.keys():
		if key.y > 0:
			_tex.erase(key)
	for n: Node2D in _isles.values():
		n.show_tiles([])


func _exit_tree() -> void:
	stop()


func _island(i: int) -> Node2D:
	if not _isles.has(i):
		var node: Node2D = Island.new()
		node.setup(_gen, i)
		add_child(node)
		_isles[i] = node
	return _isles[i]


func _collect() -> void:
	for key: Vector4i in _jobs.keys():
		var job: Dictionary = _jobs[key]
		if not WorkerThreadPool.is_task_completed(job.task):
			continue
		WorkerThreadPool.wait_for_task_completion(job.task)
		_jobs.erase(key)
		if job.out.has("image"):
			_tex[key] = [ImageTexture.create_from_image(job.out.image), _tick]


func _start() -> void:
	while _jobs.size() < workers and not _want.is_empty():
		var key: Vector4i = _want.pop_front()
		var out := {}
		var biome: Dictionary = _gen.terrain._biomes[key.x] if key.x < _gen.terrain._biomes.size() else {}
		var task := WorkerThreadPool.add_task(_work.bind(_gen.terrain.terrain, key, biome, _stop, out), false, "chart tile")
		_jobs[key] = {"task": task, "out": out}


## On a worker thread. Whole-island pictures are kept with the rest of the ground (saved when you save).
static func _work(terrain: RefCounted, key: Vector4i, biome: Dictionary, stop_flag: Dictionary, out: Dictionary) -> void:
	var samples: Variant = Cache.fetch(Cache.Kind.CHART, key.x) if key.y == 0 else null
	if not samples is PackedFloat32Array or samples.size() != Tiles.SIDE * Tiles.SIDE * 2:
		samples = Tiles.sample(terrain, key.x, Vector3i(key.y, key.z, key.w), biome, stop_flag)
		if samples.is_empty():
			return
		if key.y == 0:
			Cache.keep(Cache.Kind.CHART, key.x, 0, samples)
	out.image = Tiles.image(samples)


func _trim() -> void:
	if _tex.size() <= KEEP:
		return
	var old: Array = _tex.keys().filter(func(k: Vector4i) -> bool: return k.y > 0)
	old.sort_custom(func(a: Vector4i, b: Vector4i) -> bool: return _tex[a][1] < _tex[b][1])
	for k: Vector4i in old.slice(0, _tex.size() - KEEP):
		if _tex[k][1] < _tick:
			_tex.erase(k)
