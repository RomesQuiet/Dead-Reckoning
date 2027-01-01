extends RefCounted
## Can you see that spot? (ADR-023, law 3: nothing appears or vanishes in sight.) For ships and big things out on the water: in the
## camera's view, nearer than the haze, and no land in between. For people in a town ask world_gen._out_of_sight (walls count there).

const HAZY := 1450.0  ## metres: beyond this a ship is a speck in the haze


static func watched(who: Node, at: Vector3, high := 9.0, far := HAZY) -> bool:
	var cam := who.get_viewport().get_camera_3d() if who.is_inside_tree() else null
	if cam == null:
		return false
	var from := cam.global_position
	if from.distance_to(at) > far:
		return false
	var seen := false
	for up: float in [0.0, high]:
		seen = seen or cam.is_position_in_frustum(at + Vector3.UP * up)
	return seen and not behind_land(who, from, at + Vector3.UP * high)


static var _from := Vector3(INF, INF, INF)
static var _open := 0


## You have just come here (a new game, a load, fast travel): what lies or sails here has been here all along, and may be drawn at once.
static func just_arrived(at: Vector3) -> bool:
	if at.distance_to(_from) > 400.0:
		_open = Time.get_ticks_msec() + 4000
	_from = at
	return Time.get_ticks_msec() < _open


## Does the ground stand between the two?
static func behind_land(who: Node, from: Vector3, to: Vector3) -> bool:
	var gen := who.get_tree().get_first_node_in_group("world_gen")
	if gen == null or gen.get("terrain") == null or gen.terrain.terrain == null:
		return false
	var ground: RefCounted = gen.terrain.terrain
	for k in range(1, 16):
		var p := from.lerp(to, float(k) / 16.0)
		if ground.height_fast(p.x, p.z) > p.y + 1.5:
			return true
	return false


## A spot on open water round `about` (between `near` and `far` metres off) from where something can come in, or where it can leave,
## unseen by you. The nearest that will do; Vector2.INF = nowhere.
static func off_stage(who: Node, about: Vector2, near: float, far: float) -> Vector2:
	var gen := who.get_tree().get_first_node_in_group("world_gen")
	var ground: RefCounted = gen.terrain.terrain if gen and gen.get("terrain") else null
	var turn := randf() * TAU
	var r := near
	while r <= far:
		for k in 16:
			var p := about + Vector2.from_angle(turn + k * TAU / 16.0) * r
			if ground and ground.height(p.x, p.y) > -3.0:
				continue
			if not watched(who, Vector3(p.x, 0.0, p.y)):
				return p
		r += maxf(near * 0.35, 60.0)
	return Vector2.INF
