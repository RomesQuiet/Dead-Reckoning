extends Node
## The shelter of the land (2026-12-26, developer: "water doesn't react to the world"): behind an island, away from where
## the sea comes from, the water lies flat and the wind leaves it smooth; on the weather side the swell rolls in full.
## A map of 64 x 64 squares of 80 m round you, worked out on a worker thread when you have sailed on or the sea has turned.
## Red = how much of the wind reaches the water, green = how much of the swell, blue = land close by (greener water).
## The shaders read it (lee.gdshaderinc), and so does all that rides the waves (Waves.lee). Node "Lee" under Generated.

const Waves := preload("res://src/sim/waves.gd")
const N := 64
const CELL := 80.0
const TURN := 0.14  ## radians the sea may turn before a new map
const FADE := 5.0  ## seconds from one map to the next

var _ground: RefCounted = null
var _task := -1
var _job := {}
var _land := PackedFloat32Array()  ## height of the land in each square (0 = sea)
var _corner := Vector2(INF, INF)
var _way := INF
var _left := 0.0


func _exit_tree() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
	Waves.lee_new = {}
	Waves.lee_old = {}
	RenderingServer.global_shader_parameter_set("lee_area", Vector4(0, 0, 0, 1))
	RenderingServer.global_shader_parameter_set("lee_was", Vector4(0, 0, 0, 1))


func _process(delta: float) -> void:
	if Waves.lee_mix < 1.0:
		Waves.lee_mix = minf(Waves.lee_mix + delta / FADE, 1.0)
	_left -= delta / maxf(Engine.time_scale, 1.0)
	if _left > 0.0:
		_tell()
		return
	_left = 0.3
	if _task != -1:
		if not WorkerThreadPool.is_task_completed(_task):
			_tell()
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_take(_job)
	_tell()
	var gen := get_parent()
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null or gen.get("terrain") == null or gen.terrain == null or gen.terrain.terrain == null:
		return
	if _ground != gen.terrain.terrain:
		_ground = gen.terrain.terrain
		_corner = Vector2(INF, INF)
	var at := Vector2(p.global_position.x, p.global_position.z)
	var mid := _corner + Vector2.ONE * N * CELL * 0.5
	var fresh := not _corner.is_finite() or absf(at.x - mid.x) > 900.0 or absf(at.y - mid.y) > 900.0
	if fresh:
		_corner = ((at / CELL).floor() - Vector2.ONE * N / 2) * CELL
	elif absf(wrapf(Waves.swell - _way, -PI, PI)) < TURN:
		return
	_way = Waves.swell
	_job = {"ground": _ground, "corner": _corner, "way": _way, "land": PackedFloat32Array() if fresh else _land}
	_task = WorkerThreadPool.add_task(_work.bind(_job), false, "shelter of the land")


## Takes a finished map: the old one fades into it. `at_once` (tests) = no fade.
func _take(job: Dictionary, at_once := false) -> void:
	_land = job.land
	var had: bool = not Waves.lee_new.is_empty()
	Waves.lee_old = Waves.lee_new if had else {}
	Waves.lee_new = {"corner": job.corner, "swell": job.swell}
	Waves.lee_mix = 0.0 if had and not at_once else 1.0
	RenderingServer.global_shader_parameter_set("lee_old", _tex)
	RenderingServer.global_shader_parameter_set("lee_was", _area)
	_tex = ImageTexture.create_from_image(Image.create_from_data(N, N, false, Image.FORMAT_RGB8, job.bytes))
	_area = Vector4(job.corner.x, job.corner.y, 1.0 / (N * CELL), 1.0)
	RenderingServer.global_shader_parameter_set("lee_tex", _tex)


var _tex: ImageTexture = null
var _area := Vector4(0, 0, 0, 1)


func _tell() -> void:
	var here := 1.0
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p:
		here = Waves.exposure(p.global_position.x, p.global_position.z)
	Waves.lee_here = maxf(here, 0.12)
	RenderingServer.global_shader_parameter_set("lee_area", Vector4(_area.x, _area.y, _area.z, Waves.lee_mix))
	RenderingServer.global_shader_parameter_set("lee_was_here", Waves.lee_here)


## For tests: the map for this place and this sea, now.
func work_now(ground: RefCounted, at: Vector2) -> void:
	var job := {"ground": ground, "corner": ((at / CELL).floor() - Vector2.ONE * N / 2) * CELL, "way": Waves.swell, "land": PackedFloat32Array()}
	_work(job)
	_corner = job.corner
	_way = job.way
	_ground = ground
	_take(job, true)
	_tell()


static func _work(job: Dictionary) -> void:
	var ground: RefCounted = job.ground
	var corner: Vector2 = job.corner
	var land: PackedFloat32Array = job.land
	if land.is_empty():
		land.resize(N * N)
		var near: Array = ground.islands.filter(func(i: Dictionary) -> bool:
			return Vector2(i.pos[0], i.pos[1]).distance_to(corner + Vector2.ONE * N * CELL * 0.5) < float(i.radius) * 1.7 + N * CELL * 0.75)
		for z in N:
			for x in N:
				var q := corner + Vector2(x + 0.5, z + 0.5) * CELL
				for i: Dictionary in near:
					if q.distance_squared_to(Vector2(i.pos[0], i.pos[1])) < pow(float(i.radius) * 1.7, 2.0):
						land[z * N + x] = maxf(ground.height(q.x, q.y) + 0.4, 0.0)
						break
		job.land = land
	var swell := PackedFloat32Array()
	swell.resize(N * N)
	var bytes := PackedByteArray()
	bytes.resize(N * N * 3)
	var ways := [[Vector2.from_angle(float(job.way) - 0.4), 0.27], [Vector2.from_angle(float(job.way)), 0.46], [Vector2.from_angle(float(job.way) + 0.4), 0.27]]
	const STEPS := [1.0, 2.0, 3.0, 4.5, 6.5, 9.0, 12.0, 16.0, 21.0]
	for z in N:
		for x in N:
			var sea := 1.0
			var wind := 1.0
			for w: Array in ways:
				var block := 0.0
				var still := 0.0
				for s: float in STEPS:
					var qx: float = x + 0.5 - w[0].x * s
					var qz: float = z + 0.5 - w[0].y * s
					if qx < 0.0 or qz < 0.0 or qx >= N or qz >= N:
						break
					var h := land[int(qz) * N + int(qx)]
					if h > 0.0:
						block = maxf(block, 1.0 - smoothstep(1.0, 22.0, s))  # (the sea takes a mile or so to get up again)
						still = maxf(still, clampf(1.0 - s * CELL / (h * 14.0 + 160.0), 0.0, 1.0))
				sea -= block * w[1] * 0.92
				wind -= still * w[1] * 0.85
			var close := 0.0
			for dz in range(-2, 3):
				for dx in range(-2, 3):
					if x + dx >= 0 and x + dx < N and z + dz >= 0 and z + dz < N and land[(z + dz) * N + x + dx] > 0.0:
						close = maxf(close, 1.0 - Vector2(dx, dz).length() / 3.2)
			var i := z * N + x
			swell[i] = maxf(sea, 0.08)
			bytes[i * 3] = int(clampf(wind, 0.0, 1.0) * 255.0)
			bytes[i * 3 + 1] = int(swell[i] * 255.0)
			bytes[i * 3 + 2] = int(close * 255.0)
	job.swell = swell
	job.bytes = bytes
