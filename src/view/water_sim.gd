extends Node
## The real water near you (developer, 2026-12-12: "real fluid physics... the interaction of the player, NPCs and waves").
## A simulated surface (csharp/Sim/Ripples.cs) on a square of cells that follows the player: you, the people swimming,
## the hulls, the floating things, the rain, cannonballs and waterfalls push it; the rings spread, bounce off the shore
## and die away. Every water shader reads it (global uniforms ripple_tex / ripple_area), and what floats reads it back
## (height_at, slope_at: the wake of a passing ship rocks a swimmer). Beyond its edge the sea is wave maths only
## (src/sim/waves.gd). Node "WaterSim" under Generated (world_gen) or the test world; group "water_sim".
## Settings "water": how big and fine the square is (off = none).

const Waves := preload("res://src/sim/waves.gd")
const QUALITY := {"off": [0, 0.0], "low": [128, 0.55], "medium": [192, 0.5], "high": [256, 0.45], "ultra": [320, 0.42]}
const FILL_BUDGET_USEC := 2500  ## time a frame may spend asking the terrain about new cells
const SEA := -0.4

static var live: Node = null  ## the one running now (static helpers read it)

var bridge: RefCounted = null
var quality := ""
var _tex: ImageTexture = null
var _depth_tex: ImageTexture = null
var _bodies := {}  ## node id -> [last position, dip] (the hollow each one makes in the water, moved along with it)
var _gen: Node = null
var _fill_task := -1
var _fill_job := {}
const BIG_REFILL := 3000  ## more cells than this waiting = a jump: refill them on worker threads


func _ready() -> void:
	add_to_group("water_sim")
	live = self
	_apply_quality()


func _exit_tree() -> void:
	if _fill_task != -1:
		WorkerThreadPool.wait_for_group_task_completion(_fill_task)
		_fill_task = -1
	if live == self:
		live = null
		RenderingServer.global_shader_parameter_set("ripple_area", Vector4(1.0, 1.0, 0.0, 0.0))
		if bridge:
			bridge.Finish()


func _apply_quality() -> void:
	var settings := get_node_or_null("/root/Settings")
	var q: String = str(settings.values.get("water", "high")) if settings and "values" in settings else "high"
	if not QUALITY.has(q):
		q = "high"
	if q == quality:
		return
	quality = q
	_bodies.clear()
	var spec: Array = QUALITY[q]
	if int(spec[0]) == 0:
		bridge = null
		RenderingServer.global_shader_parameter_set("ripple_area", Vector4(1.0, 1.0, 0.0, 0.0))
		return
	if bridge:
		bridge.Finish()
	bridge = load("res://src/bridge/RipplesBridge.cs").new()
	bridge.Setup(int(spec[0]), float(spec[1]))
	_tex = null
	_depth_tex = null


## Once a drawn frame (not every physics tick: when the game falls behind, physics runs several ticks a frame and the
## water would fall further behind with it). The pushes are gathered here too; the step runs on a worker thread.
func _process(delta: float) -> void:
	_step(delta)
	_show()


func _physics_process(_delta: float) -> void:
	pass


func _step(delta: float) -> void:
	_apply_quality()
	if bridge == null:
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	if _gen == null or not is_instance_valid(_gen):
		_gen = get_tree().get_first_node_in_group("world_gen")
	var here := player.global_position
	bridge.Recenter(here.x, here.z)
	_fill()
	_tell_place()
	if not bridge.AnyWater():  # inland: nothing to work out, nothing to send to the graphics card
		return
	_look_left -= delta
	if _look_left <= 0.0:
		_look_left = 0.05
		_what_stands()
	var w := Waves.uniforms_at(here.x, here.z)
	bridge.Swell(w[0], w[1], w[2], w[3])
	_disturb(delta)
	bridge.StepAsync(delta)  # (on a worker thread: the game goes on meanwhile)


func _show() -> void:
	if bridge == null or DisplayServer.get_name() == "headless":
		return
	var img: Image = bridge.Picture()
	if img == null:
		return  # (nothing new since the last frame)
	if _tex == null or _tex.get_width() != img.get_width():
		_tex = ImageTexture.create_from_image(img)
		RenderingServer.global_shader_parameter_set("ripple_tex", _tex)
	else:
		_tex.update(img)
	var depth: Image = bridge.DepthPicture()
	if depth:
		if _depth_tex == null or _depth_tex.get_width() != depth.get_width():
			_depth_tex = ImageTexture.create_from_image(depth)
			RenderingServer.global_shader_parameter_set("ripple_depth", _depth_tex)
		else:
			_depth_tex.update(depth)


## Where the square lies now (it goes with you, also over dry land where nothing is worked out).
func _tell_place() -> void:
	if _tex == null:
		return
	var c: Vector2i = bridge.Center()
	var cell: float = bridge.Cell()
	RenderingServer.global_shader_parameter_set("ripple_area", Vector4(cell, float(bridge.Size()), 1.0, 0.0))
	RenderingServer.global_shader_parameter_set("ripple_center", Vector2((c.x + 0.5) * cell, (c.y + 0.5) * cell))


## Rocks, piers and walls in the shallows: a few cells a frame, round and round, so the swell breaks on them. (Out at sea
## there are no shallow cells and this costs nothing.)
var _probe := PhysicsPointQueryParameters3D.new()


var _look_left := 0.0


func _what_stands() -> void:
	var space := (get_viewport() as Viewport).world_3d.direct_space_state if get_viewport() else null
	if space == null:
		return
	_probe.collision_mask = 1
	var posts := get_tree().get_nodes_in_group("dock")
	var cells: PackedVector4Array = bridge.Shallows(120, 9.0)
	if cells.is_empty():
		return
	var on := PackedByteArray()
	on.resize(cells.size())
	posts = posts.filter(func(d: Node3D) -> bool: return absf(d.global_position.x - cells[0].x) < 220.0 and absf(d.global_position.z - cells[0].z) < 220.0)
	for k in cells.size():
		var c := cells[k]
		_probe.position = Vector3(c.x, c.y - 0.12, c.z)
		var hit := space.intersect_point(_probe, 1)
		if hit.is_empty():
			var post := false
			for d: Node3D in posts:  # (a pier's posts have no body: their places are known)
				if d.global_position.distance_squared_to(_probe.position) < 10000.0 and _is_post(d, _probe.position, float(bridge.Cell()) * 0.5):
					post = true
					break
			on[k] = 1 if post else 0
		else:
			on[k] = 1
	bridge.SetSolids(cells, on)


## Is there a post of this pier within `near` of p? (island_builder._dock: a pair every 3 m)
static func _is_post(dock: Node3D, p: Vector3, near: float) -> bool:
	if not dock.has_meta("width"):
		return false
	var length: float = (dock.get_meta("from") as Vector3).distance_to(dock.get_meta("to"))
	var at := dock.global_transform.affine_inverse() * p
	if absf(at.z) > length * 0.5 + 0.3 or absf(absf(at.x) - (float(dock.get_meta("width")) * 0.5 - 0.2)) > near:
		return false
	return absf(fposmod(at.z + length * 0.5 + 1.5, 3.0) - 1.5) <= near


## What lies under the cells that came into the square: the water's resting level (sea, lake, river; NaN = dry), how
## deep it is, and a river's flow. A few thousand a frame (nearest first), so a jump across the map never stalls.
func _fill() -> void:
	if _fill_task != -1:  # a big refill (after a jump) is being worked out on every core: hand it over once done
		if not WorkerThreadPool.is_group_task_completed(_fill_task):
			return
		WorkerThreadPool.wait_for_group_task_completion(_fill_task)
		_fill_task = -1
		_hand_over(_fill_job)
	if int(bridge.Waiting()) == 0:
		return
	if _gen == null or not is_instance_valid(_gen):
		_gen = get_tree().get_first_node_in_group("world_gen")
	var ground: RefCounted = _gen.terrain.terrain if _gen and _gen.get("terrain") and _gen.terrain.terrain else null
	var world := get_node_or_null("/root/World")
	var wind: Vector2 = world.wind if world else Vector2.ZERO
	var cell: float = bridge.Cell()
	var start := Time.get_ticks_usec()
	var near_land := _islands_near(ground)
	if near_land and ground and int(bridge.Waiting()) > BIG_REFILL:  # after a jump: every core at once (2026-12-14: the water
		_start_refill(ground, wind, cell)                         # was wrong for many seconds after a teleport)
		return
	while Time.get_ticks_usec() - start < FILL_BUDGET_USEC or not near_land:
		var want: PackedInt32Array = bridge.Wanted(48 if near_land else 4096)  # (small batches near land: the time budget holds)
		if want.is_empty():
			break
		var n := want.size() / 3
		var idx := PackedInt32Array()
		var level := PackedFloat32Array()
		var depth := PackedFloat32Array()
		var fx := PackedFloat32Array()
		var fz := PackedFloat32Array()
		idx.resize(n)
		level.resize(n)
		depth.resize(n)
		fx.resize(n)
		fz.resize(n)
		for k in n:
			var x := (want[k * 3] + 0.5) * cell
			var z := (want[k * 3 + 1] + 0.5) * cell
			idx[k] = want[k * 3 + 2]
			if ground == null:  # the hand-made test world: a flat sea floor at -1.2
				level[k] = SEA
				depth[k] = 0.8
				continue
			if not near_land:  # the open sea, no island anywhere near: deep water (nothing to ask)
				level[k] = SEA
				depth[k] = 30.0
				continue
			var lv := SEA
			var f := Vector2.ZERO
			if near_land:
				lv = ground.water_at(x, z)
				if lv > SEA + 0.01:
					f = ground.flow_at(x, z, wind)
			var h: float = ground.height_fast(x, z)
			if h > lv - 0.03:
				level[k] = NAN
				depth[k] = 0.0
			else:
				level[k] = lv
				depth[k] = lv - h
				fx[k] = f.x
				fz[k] = f.y
		bridge.SetCells(idx, level, depth, fx, fz)


## Is any island close enough to the square that its shore, lakes or rivers could be in it?
func _islands_near(ground: RefCounted) -> bool:
	if ground == null:
		return false
	var c: Vector2i = bridge.Center()
	var at := Vector2(c.x, c.y) * float(bridge.Cell())
	var reach := float(bridge.Size()) * float(bridge.Cell())
	for isl: Dictionary in ground.islands:
		if at.distance_to(Vector2(isl.pos[0], isl.pos[1])) < float(isl.radius) * 1.6 + reach:
			return true
	return false


## Everything in the water within the square pushes it: a body makes a hollow, and moving the hollow along makes the
## bow wave and the wake (the field does the rest). Falls churn their pools; rain pocks the surface.
func _disturb(delta: float) -> void:
	var half: float = float(bridge.Size()) * float(bridge.Cell()) * 0.5 - 2.0
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var mid := player.global_position
	var seen := {}
	for n: Node3D in get_tree().get_nodes_in_group("water_body"):
		_touch(n, mid, half, seen)
	for n: Node3D in [player]:
		_touch(n, mid, half, seen)
	for n: Node3D in get_tree().get_nodes_in_group("npc"):
		if n.get("swimming") and absf(n.global_position.x - mid.x) < half and absf(n.global_position.z - mid.z) < half:
			_touch(n, mid, half, seen)
	for s: Node3D in get_tree().get_nodes_in_group("hull"):
		_touch(s, mid, half, seen)
	for id: int in _bodies.keys():
		if not seen.has(id):  # gone, or out of the water: its hollow fills in (a last ring)
			var b: Array = _bodies[id]
			_hollow(b[0], b[2], b[1], -1.0, b[3])
			_bodies.erase(id)
			_climb.erase(id)
	# Falls churn the water at their feet.
	var tv := _gen.get_node_or_null("Terrain") if _gen else null
	if tv and "falls" in tv:
		for f: Dictionary in tv.falls:
			var foot: Vector3 = f.foot
			if absf(foot.x - mid.x) < half and absf(foot.z - mid.z) < half:
				var across: Vector3 = f.across
				for k in 3:
					var p: Vector3 = foot + across * randf_range(-0.5, 0.5) + Vector3(f.out.x, 0, f.out.z) * randf_range(0.0, 1.5)
					bridge.Poke(p.x, p.z, 0.9, -0.05 * float(f.power), 1.2)
	var sky := _gen.get_node_or_null("Sky") if _gen else null
	var rain: float = float(sky.get("rain_now")) if sky and sky.get("rain_now") != null else 0.0
	if rain > 0.0:
		bridge.Rain(rain * 2.5, delta, 0.012)


## One body: what it is, where it is, how deep it sits. Returns nothing; keeps its record in _bodies.
func _touch(n: Node3D, mid: Vector3, half: float, seen: Dictionary) -> void:
	if not is_instance_valid(n):
		return
	var p := n.global_position
	if absf(p.x - mid.x) > half or absf(p.z - mid.z) > half:
		return
	var spec := _shape_of(n)
	if spec.is_empty():
		return
	var id := n.get_instance_id()
	seen[id] = true
	var dip: float = spec.dip
	var pts: Array = spec.points
	var before: Array = _bodies.get(id, [])
	if before.is_empty():
		_hollow(pts, spec.r, dip, 1.0, spec.foam)  # it went in: a splash ring
	else:
		var moved: float = (pts[0] as Vector3).distance_to(before[0][0])
		if moved > 3.0:  # it jumped (teleport, boarding): no stripe of waves across the sea
			_hollow(before[0], before[2], before[1], -1.0, 0.0)
			_hollow(pts, spec.r, dip, 1.0, 0.0)
		elif moved > 0.002 or absf(dip - float(before[1])) > 0.002:
			_hollow(before[0], before[2], before[1], -1.0, 0.0)
			_hollow(pts, spec.r, dip, 1.0, spec.foam * 0.04 * clampf(moved / maxf(get_physics_process_delta_time(), 0.001) / 6.0, 0.0, 1.0))  # (a little a step: it adds up along the way)
	if n.is_in_group("hull"):
		_slap(n, pts, spec.r)
	_bodies[id] = [pts, dip, spec.r, spec.foam]


## The swell lifts a hull late and less than the water round it: the difference is pushed aside, and where it climbs her
## side fast it breaks white.
var _climb := {}


func _slap(ship: Node3D, pts: Array, r: float) -> void:
	var model := ship.get_node_or_null("Model")
	var motion: Transform3D = model.get("motion") if model and model.get("motion") != null else Transform3D.IDENTITY
	var id := ship.get_instance_id()
	var was: Array = _climb.get(id, [])
	var now := []
	var dt := maxf(get_process_delta_time(), 0.001)
	for k in pts.size():
		var p: Vector3 = pts[k]
		var up: float = Waves.surface_at(p.x, p.z) - (motion * (ship.global_transform.affine_inverse() * p)).y
		now.append(up)
		if was.size() == pts.size():
			var step := clampf(up - float(was[k]), -0.05, 0.05)
			bridge.Poke(p.x, p.z, r * 0.8, step * 0.55, clampf(step / dt - 0.4, 0.0, 1.0) * 1.6 * dt)
	_climb[id] = now


## Press (way 1) or lift (way -1) the hollow made by points `pts` of radius `r`, `dip` metres deep.
func _hollow(pts: Array, r: float, dip: float, way: float, foam: float) -> void:
	for p: Vector3 in pts:
		bridge.Poke(p.x, p.z, r, -dip * way / sqrt(float(pts.size())), foam)


## How a thing sits in the water: points along it, their radius, how deep a hollow it makes, how much foam it throws.
## {} = not in the water.
func _shape_of(n: Node3D) -> Dictionary:
	var p := n.global_position
	if n.is_in_group("hull"):
		var length := float(n.hit_radius()) * 2.0 / 0.9 if n.has_method("hit_radius") else 10.0
		length = clampf(length * 0.9, 5.0, 70.0)
		var fwd := -n.global_basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		var pts := []
		var count := clampi(int(length / 6.0), 2, 7)
		for k in count:
			pts.append(p + fwd * length * (float(k) / (count - 1) - 0.5) * 0.85)
		return {"points": pts, "r": clampf(length * 0.14, 1.5, 6.0), "dip": clampf(length * 0.012, 0.08, 0.5), "foam": 1.0}
	if n.is_in_group("water_body"):  # floating things (floater.gd)
		var under: float = n.submerged() if n.has_method("submerged") else 0.0
		if under <= 0.0:
			return {}
		return {"points": [p], "r": float(n.get("size")) * 0.8 if n.get("size") != null else 0.6, "dip": 0.06 * under, "foam": 0.3}
	# a person: in the water when the feet are under the surface
	var surface := level_at(p)
	var deep := surface - p.y
	if deep < 0.15:
		return {}
	var swimming := bool(n.get("swimming"))
	return {"points": [p], "r": 0.7 if swimming else 0.5, "dip": clampf(deep, 0.0, 1.3) * (0.09 if swimming else 0.05), "foam": 0.5 if swimming else 0.25}


## The water's resting level at p (sea, lake or river), without the swell or the ripples.
static func level_at(p: Vector3) -> float:
	var tree := Engine.get_main_loop() as SceneTree
	var gen: Node = tree.get_first_node_in_group("world_gen") if tree else null
	if gen and gen.get("terrain") and gen.terrain.terrain:
		return gen.terrain.terrain.water_at(p.x, p.z)
	return SEA


# --- What the rest of the game asks (all 0 when the water is off or the point is outside the square) ---

## Height of the simulated ripples at p (m above the water's resting level + swell).
static func height_at(p: Vector3) -> float:
	return float(live.bridge.Height(p.x, p.z)) if live and live.bridge else 0.0


## Slope of the simulated surface at p: the water pushes floating things down it.
static func slope_at(p: Vector3) -> Vector2:
	return live.bridge.Slope(p.x, p.z) if live and live.bridge else Vector2.ZERO


static func foam_at(p: Vector3) -> float:
	return float(live.bridge.Foam(p.x, p.z)) if live and live.bridge else 0.0


## Push the water at p: a bump (height > 0) or a hollow (< 0), `radius` m wide, with foam. Splashes, cannonballs.
static func poke(p: Vector3, radius: float, height: float, foam := 0.0) -> void:
	if live and live.bridge:
		live.bridge.Poke(p.x, p.z, radius, height, foam)


## All waiting cells at once, split over the worker threads (ground.height, not height_fast: its cache is not for
## threads). The cells keep their world coordinates, so the ones the square has moved past meanwhile are dropped.
func _start_refill(ground: RefCounted, wind: Vector2, cell: float) -> void:
	var want: PackedInt32Array = bridge.Wanted(int(bridge.Waiting()))
	var n := want.size() / 3
	if n == 0:
		return
	var job := {"want": want, "n": n, "ground": ground, "wind": wind, "cell": cell, "level": PackedFloat32Array(), "depth": PackedFloat32Array(), "fx": PackedFloat32Array(), "fz": PackedFloat32Array(), "parts": 32}
	job.level.resize(n)  # (packed arrays are copied on assignment: always write through the job itself)
	job.depth.resize(n)
	job.fx.resize(n)
	job.fz.resize(n)
	_fill_job = job
	_fill_task = WorkerThreadPool.add_group_task(_refill_part.bind(job), 32, -1, false, "water refill")


func _refill_part(part: int, job: Dictionary) -> void:
	var n: int = job.n
	var per := ceili(float(n) / 32.0)
	var ground: RefCounted = job.ground
	var want: PackedInt32Array = job.want
	var cell: float = job.cell
	for k in range(part * per, mini((part + 1) * per, n)):
		var x := (want[k * 3] + 0.5) * cell
		var z := (want[k * 3 + 1] + 0.5) * cell
		var lv: float = ground.water_at(x, z)
		var f := Vector2.ZERO
		if lv > SEA + 0.01:
			f = ground.flow_at(x, z, job.wind)
		var h: float = ground.height(x, z)
		if h > lv - 0.03:
			job.level[k] = NAN
			job.depth[k] = 0.0
		else:
			job.level[k] = lv
			job.depth[k] = lv - h
			job.fx[k] = f.x
			job.fz[k] = f.y


func _hand_over(job: Dictionary) -> void:
	var size: int = bridge.Size()
	var c: Vector2i = bridge.Center()
	var x0 := c.x - size / 2
	var z0 := c.y - size / 2
	var want: PackedInt32Array = job.want
	var idx := PackedInt32Array()
	var level := PackedFloat32Array()
	var depth := PackedFloat32Array()
	var fx := PackedFloat32Array()
	var fz := PackedFloat32Array()
	for k in int(job.n):
		var i := want[k * 3 + 2]
		var wx := x0 + posmod(i % size - x0, size)
		var wz := z0 + posmod(i / size - z0, size)
		if wx != want[k * 3] or wz != want[k * 3 + 1]:
			continue  # the square moved on: this slot holds another cell now (it is queued again)
		idx.append(i)
		level.append(job.level[k])
		depth.append(job.depth[k])
		fx.append(job.fx[k])
		fz.append(job.fz[k])
	bridge.SetCells(idx, level, depth, fx, fz)
