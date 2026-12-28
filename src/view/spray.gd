extends Node3D
## Everything the water throws into the air (2026-12-28, developer: "readjust the water... particles and interactions with objects
## (and people)"): one set of particles for all of it, thrown one by one from here. Drops fly in an arc and are held back by the air,
## mist hangs and goes with the wind (spray_fly.gdshader). Who throws: waves that strike rocks, piers and hulls or break on the shore
## (csharp/Sim/Shore.cs), the wind off the crests, a ship's bow coming down, feet in the shallows, swimmers, and whatever falls in
## (splash.gd). Node "Spray" under Generated; static so nobody needs to find it.

const Waves := preload("res://src/sim/waves.gd")
const WaterSim := preload("res://src/view/water_sim.gd")
const SEA := -0.4
const MOST := 2600
const A_FRAME := 170  ## throws a frame at most

static var live: Node = null
static var thrown := 0  ## all throws so far (tests: headless draws nothing, but it counts)

var _p: GPUParticles3D
var _left := A_FRAME
var _bows := {}  ## ship -> [height of her bow, side]
var _feet := {}  ## person -> metres since their last splash, place


func _ready() -> void:
	live = self
	if DisplayServer.get_name() == "headless":
		return
	_p = GPUParticles3D.new()
	_p.amount = MOST
	_p.lifetime = 6.0
	_p.emitting = true
	_p.explosiveness = 0.0
	_p.local_coords = false
	_p.fixed_fps = 0
	_p.interpolate = false
	_p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_p.custom_aabb = AABB(Vector3(-4000, -400, -4000), Vector3(8000, 800, 8000))
	var fly := ShaderMaterial.new()
	fly.shader = preload("res://src/view/spray_fly.gdshader")
	_p.process_material = fly
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var look := ShaderMaterial.new()
	look.shader = preload("res://src/view/spray.gdshader")
	look.set_shader_parameter("drops", ImageTexture.create_from_image(Waves._sea.DropPictures()))
	look.render_priority = 2
	q.material = look
	_p.draw_pass_1 = q
	_p.top_level = true
	add_child(_p)
	throw(Vector3(0, -500, 0), Vector3.ZERO, 0.01, 0.1)  # (from the first one on it draws only what is thrown)


func _exit_tree() -> void:
	if live == self:
		live = null


## One picture of drops (mist 0) or mist (1): where, how fast, how big (m), how long (s).
static func throw(at: Vector3, v: Vector3, size: float, life: float, mist := 0.0, thick := 1.0) -> void:
	thrown += 1
	if live == null or live._p == null or live._left <= 0:
		return
	live._left -= 1
	live._p.emit_particle(Transform3D(Basis.from_scale(Vector3.ONE * size), at), v, Color(1, 1, 1, thick), Color(0.0, life, randf(), mist),
		GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_ROTATION_SCALE | GPUParticles3D.EMIT_FLAG_VELOCITY | GPUParticles3D.EMIT_FLAG_COLOR | GPUParticles3D.EMIT_FLAG_CUSTOM)


## Something falls in: a crown of drops, then the column that shoots up behind it. power 0.1 (a stone) .. 1.5 (a ball, a mast).
static func crown(at: Vector3, power: float) -> void:
	var r := 0.25 + 0.75 * power
	for k in int(7 + 13 * power):
		var a := randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		throw(at + out * r * randf_range(0.3, 0.9), out * randf_range(0.8, 2.4) * (0.6 + power) + Vector3.UP * randf_range(2.0, 4.2) * (0.55 + 0.75 * power), randf_range(0.3, 0.7) * (0.5 + power), randf_range(0.6, 1.1) * (0.7 + 0.5 * power))
	if power > 0.45:
		for k in int(9 * power):
			throw(at + Vector3(randf_range(-0.2, 0.2), 0.2 * k * power, randf_range(-0.2, 0.2)), Vector3.UP * randf_range(5.0, 9.5) * (0.4 + 0.6 * power) + Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.6, 0.6)), randf_range(0.5, 1.0) * power, randf_range(1.1, 1.8))
		for k in 3:
			throw(at + Vector3(randf_range(-0.5, 0.5), 0.6, randf_range(-0.5, 0.5)), Vector3.UP * randf_range(1.0, 2.5), 1.3 * power, 2.2, 1.0, 0.7)


## Water that strikes something hard, or a bow that strikes water: a fan of drops back and up, and mist. how: metres a second.
static func strike(at: Vector3, back: Vector3, how: float) -> void:
	var up := clampf(how * 1.7, 1.5, 11.0)
	for k in clampi(int(2.0 + how * 2.4), 3, 14):
		var side := Vector3(-back.z, 0, back.x) * randf_range(-1.0, 1.0)
		throw(at + side * 0.7 + Vector3.UP * 0.1, back * randf_range(0.2, 1.0) * how * 0.45 + side * how * 0.35 + Vector3.UP * up * randf_range(0.45, 1.0), randf_range(0.35, 0.8) * clampf(how * 0.35, 0.6, 1.8), randf_range(0.7, 1.3) * clampf(sqrt(up / 5.0), 0.7, 1.4))
	if how > 2.0:
		for k in 2:
			throw(at + Vector3.UP * 0.8, Vector3.UP * up * 0.45, clampf(how * 0.45, 0.8, 2.4), 2.4, 1.0, 0.6)


func _process(delta: float) -> void:
	_left = A_FRAME
	if delta <= 0.0:
		return
	var cam := get_viewport().get_camera_3d()
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if cam == null or player == null:
		return
	if _p:
		_p.global_position = cam.global_position.snapped(Vector3.ONE * 64.0)
	_shore()
	_crests(delta, cam)
	_look -= delta
	if _look <= 0.0:  # who is near enough to throw any
		_look = 0.3
		_near_ships = get_tree().get_nodes_in_group("hull").filter(func(s: Node3D) -> bool: return s.global_position.distance_squared_to(cam.global_position) < 28000.0)
		_near_people = get_tree().get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.is_physics_processing() and n.global_position.y < 2.2 and n.global_position.distance_squared_to(player.global_position) < 900.0)
		_near_people.append(player)
		for d: Dictionary in [_bows, _feet]:
			for s: Variant in d.keys():
				if not is_instance_valid(s):
					d.erase(s)
	_ships(delta)
	_people(delta)


## Waves on the shore: against rocks and posts, and where they break.
func _shore() -> void:
	var b: RefCounted = WaterSim.live.bridge if WaterSim.live else null
	if b == null:
		return
	var wind: Vector2 = get_node("/root/World").wind
	for h: Vector3 in b.Hits():
		var at := Vector3(h.x, SEA + maxf(WaterSim.height_at(Vector3(h.x, 0, h.z)), 0.0), h.z)
		if h.y > 0.0:  # something hard
			var run := WaterSim.run_at(at)
			strike(at, -Vector3(run.x, 0, run.z).limit_length(1.0), h.y)
		else:  # a wave that topples over: the wind takes the top of it
			var hard := -h.y
			throw(at + Vector3.UP * 0.1, Vector3(wind.x * 3.0, randf_range(1.0, 2.2) * (0.5 + hard), wind.y * 3.0), randf_range(0.5, 1.0), randf_range(0.6, 1.0), 0.0, 0.8)
			if hard > 0.9:
				throw(at + Vector3.UP * 0.4, Vector3(wind.x * 4.0, 0.8, wind.y * 4.0), 1.5, 2.0, 1.0, 0.45)


var _owed := 0.0
var _look := 0.0
var _near_ships: Array = []
var _near_people: Array = []


## In a fresh wind and more it tears the tops off the waves and blows them downwind (spindrift).
func _crests(delta: float, cam: Camera3D) -> void:
	var world: Node = get_node("/root/World")
	var wind: Vector2 = world.wind
	var hard := clampf((wind.length() - 0.55) / 0.45, 0.0, 1.0) * clampf(Waves.state / 1.2, 0.0, 1.5)
	if hard <= 0.02 or cam.global_position.y > 60.0:
		return
	_owed = minf(_owed + delta * 150.0 * hard, 30.0)
	var gen := get_parent()
	var look := -cam.global_basis.z
	var way := atan2(look.z, look.x)
	while _owed >= 1.0:
		_owed -= 1.0
		var a := way + randf_range(-0.95, 0.95)
		var p := cam.global_position + Vector3(cos(a), 0, sin(a)) * (4.0 + 75.0 * sqrt(randf()))
		var h := Waves.surface_at(p.x, p.z)
		var e := 1.2
		var slope := (Waves.surface_at(p.x + wind.x * e, p.z + wind.y * e) - h) / e
		if h < 0.38 * Waves.state or slope > 0.02:
			continue  # only from the top, where it begins to fall away downwind
		if gen.get("terrain") and gen.terrain.terrain and gen.terrain.terrain.height_fast(p.x, p.z) > -1.5:
			continue
		var at := Vector3(p.x, SEA + h + 0.1, p.z)
		throw(at, Vector3(wind.x * 5.0, randf_range(0.6, 1.8), wind.y * 5.0), randf_range(0.4, 0.8), randf_range(0.5, 0.9), 0.0, 0.7)
		if randf() < 0.45:
			throw(at + Vector3.UP * 0.2, Vector3(wind.x * 8.0, 0.5, wind.y * 8.0), randf_range(1.2, 2.4) * (0.6 + 0.5 * hard), randf_range(1.2, 2.2), 1.0, 0.35 + 0.3 * hard)


## A bow that comes down on a wave throws it aside; at speed she keeps two curls of white at her stem.
func _ships(delta: float) -> void:
	for each: Variant in _near_ships:
		if not is_instance_valid(each):
			continue
		var s: Node3D = each
		if s.has_meta("sinking"):
			continue
		var size := measure(s)
		var length: float = size.x
		var fwd := -s.global_basis.z
		var bow := s.global_position + fwd * length * 0.5
		var was: Array = _bows.get(s, [])
		var model := s.get_node_or_null("Model")
		var lift: float = (model.motion * (s.global_transform.affine_inverse() * bow)).y if model and "motion" in model else 0.0
		var sea := Waves.surface_at(bow.x, bow.z)
		_bows[s] = [lift - sea, bow]
		if was.is_empty() or was[1].distance_to(bow) > 6.0:
			continue
		var speed: float = (bow - was[1]).dot(fwd) / delta
		var down: float = clampf((float(was[0]) - (lift - sea)) / delta, 0.0, 6.0)  # how fast bow and water come together
		var how := maxf(speed - 2.5, 0.0) * 0.22 + down * clampf(speed * 0.35, 0.2, 1.6)
		if how < 0.35 or randf() > delta * (8.0 + 16.0 * how):
			continue
		# The sea lies still and the hull comes: her planks push it out of the way, square to themselves and up along them. So a drop leaves
		# the bow sideways and up with a part of her speed, hardly forward, and she sails past it while it falls (2026-12-28, developer: "they
		# are spitted to the front": it was given seven tenths of her speed ahead, and it began in front of her stem).
		for side: float in [-1.0, 1.0]:
			for k in clampi(int(1.0 + how * 1.5), 1, 5):
				var u := randf() * randf() * 0.30 + 0.01  # (from the stem back to her shoulder, thickest at the stem)
				var thrown_ := bow_drop(u, size.y / length, maxf(speed, 0.0), down)
				var at := Vector3(bow.x, SEA + sea + 0.05, bow.z) - fwd * u * length + s.global_basis.x * side * (size.y * 0.5 * plan(u) + 0.05)
				var v := s.global_basis.x * side * thrown_.x + fwd * thrown_.z + Vector3.UP * thrown_.y
				throw(at, v * randf_range(0.65, 1.1), randf_range(0.35, 0.8) * (0.8 + how * 0.25), randf_range(0.6, 1.1), 0.0, 0.9)
			if how > 1.6:
				var m := bow_drop(0.05, size.y / length, maxf(speed, 0.0), down)
				throw(Vector3(bow.x, SEA + sea + 0.5, bow.z) - fwd * 0.05 * length + s.global_basis.x * side * size.y * 0.3, s.global_basis.x * side * m.x * 0.6 + Vector3.UP * m.y * 0.5, 1.3, 1.6, 1.0, 0.38)


static var _sizes := {}


## A hull's true length and beam (the bow of a small boat was taken to be 70 cm ahead of itself).
static func measure(s: Node3D) -> Vector2:
	var id := s.get_instance_id()
	if not _sizes.has(id) or _sizes[id].z != float(s.get_child_count()):
		if _sizes.size() > 60:
			_sizes.clear()
		var ShipModel := preload("res://src/view/ship_model.gd")
		var m: Node3D = ShipModel.model_of(s)
		var length: float = float(m.get_meta("length")) if m and m.has_meta("length") else (float(s.hit_radius()) * 2.0 if s.has_method("hit_radius") else 8.0)
		var beam := length * (float(ShipModel.CLASSES[m.get_meta("kind")].beam) if m and m.has_meta("kind") and ShipModel.CLASSES.has(m.get_meta("kind")) else 0.28)
		_sizes[id] = Vector3(length, beam, float(s.get_child_count()))
	return Vector2(_sizes[id].x, _sizes[id].y)


## How wide she is at u = 0 the stem .. 1 the stern, as a share of her beam (Shipwright.Plan).
static func plan(u: float) -> float:
	return pow(sin(clampf(u, 0.0, 0.45) / 0.45 * PI / 2.0), 0.75) if u < 0.45 else 1.0


## The way water leaves her side at u (0 = the stem): (out, up, ahead) m/s, seen from the shore. beam_share = beam / length.
static func bow_drop(u: float, beam_share: float, speed: float, slam: float) -> Vector3:
	var wide := (plan(u + 0.03) - plan(maxf(u - 0.01, 0.0))) / 0.04 * beam_share * 0.5  # how fast her side goes outward along her: the tangent of her entry
	var entry := clampf(atan(wide), 0.05, 0.9)
	var push := speed * sin(entry)  # what of her speed meets the water squarely
	return Vector3(push * cos(entry) + slam * 0.55, push * 0.75 + slam * 0.6 + 0.35, push * sin(entry) * 0.6)


## Feet in the shallows kick water up in front of them at every step, swimmers' arms and legs throw a little.
func _people(delta: float) -> void:
	for each: Variant in _near_people:
		if not is_instance_valid(each):
			continue
		var n: Node3D = each
		var v: Vector3 = n.velocity if "velocity" in n else Vector3.ZERO
		var speed := Vector2(v.x, v.z).length()
		var had: Array = _feet.get(n, [0.0, false, 0.0])
		var p := n.global_position
		if (p.y > 1.8 or speed < 0.3 and v.y > -1.0) and not had[1]:
			continue
		var deep := deep_at(p)
		var in_: bool = deep > 0.04
		if in_ and not had[1] and v.y < -2.5:  # jumped in
			crown(Vector3(p.x, p.y + deep, p.z), clampf(-v.y * 0.09, 0.15, 0.9))
		had[0] += speed * delta
		if in_ and speed > 0.7 and had[0] > (0.85 if deep < 1.2 else 1.1):
			had[0] = 0.0
			had[2] = -signf(float(had[2]) if had[2] != 0.0 else 1.0)
			var fwd := Vector3(v.x, 0, v.z) / speed
			var side := Vector3(-fwd.z, 0, fwd.x) * float(had[2])
			var top := Vector3(p.x, p.y + deep, p.z)
			if deep < 1.0:
				for k in clampi(int(1.0 + speed * 0.9), 1, 6):
					throw(top + side * 0.14 + fwd * 0.2, fwd * speed * randf_range(0.5, 1.1) + side * randf_range(0.0, 0.8) + Vector3.UP * randf_range(0.5, 1.3) * (0.6 + speed * 0.22), randf_range(0.14, 0.3) * (0.7 + speed * 0.12), randf_range(0.3, 0.6))
			elif bool(n.get("swimming")):
				for k in 2:
					throw(top + side * 0.35 + fwd * 0.5, fwd * speed * 0.4 + side * 0.4 + Vector3.UP * randf_range(0.7, 1.5), randf_range(0.18, 0.34), randf_range(0.35, 0.6))
		had[1] = in_
		_feet[n] = had


## How deep somebody stands in the water at p (their feet), the running surf included.
static func deep_at(p: Vector3) -> float:
	if p.y > SEA + 0.05 and WaterSim.run_at(p).y < 0.03 and WaterSim.level_at(p) == SEA:
		return 0.0  # dry sand
	return load("res://src/view/player/player.gd").water_surface(p) - p.y
