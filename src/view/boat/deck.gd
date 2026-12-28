extends Node3D
## Your boat's deck (developer, 2026-12-10): you walk it freely, the cannons stand along both rails, and your crew
## (when you have one) mans them. Rides the waves with the hull (boat.gd moves this node). Child "Deck" of the boat.

const Order := preload("res://src/sim/order.gd")
const Rig := preload("res://src/view/rig.gd")
const Looks := preload("res://src/view/people/looks.gd")
const REACH := 1.3  ## how close you stand to use the helm or a gun
const GUNS_SHOWN := 4  ## per side at most (a man-of-war's hundred would be a wall of boxes)

var guns: Array = []  ## {at: Vector3 (deck-local), side: -1 port / 1 starboard, left: seconds until loaded, node}
var helm := Vector3(0, 0.3, 2.3)
var half_beam := 1.4
var half_length := 2.4
var _gunners: Array = []
var _arc: Array = []  ## dots along the path a ball would take


## Draws the ball's path from `start` until it meets the sea ({} = nothing to aim).
func show_arc(shot: Dictionary) -> void:
	if _arc.is_empty():
		var dot := SphereMesh.new()
		dot.radius = 0.08
		dot.height = 0.16
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.92, 0.6)
		mat.no_depth_test = true  # (seen through your own sails)
		dot.material = mat
		for k in 30:
			var m := MeshInstance3D.new()
			m.mesh = dot
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.top_level = true
			add_child(m)
			_arc.append(m)
	var flight := 0.0  # seconds until it meets the sea
	if not shot.is_empty():
		var up: float = shot.velocity.y
		flight = (up + sqrt(up * up + 19.6 * maxf(shot.start.y + 0.4, 0.0))) / 9.8
	for k in _arc.size():
		var m: MeshInstance3D = _arc[k]
		m.visible = not shot.is_empty()
		if m.visible:
			var t := flight * (k + 1) / _arc.size()
			m.global_position = shot.start + shot.velocity * t + Vector3.DOWN * 4.9 * t * t


const STATIONS := 40
var _rooms: PackedVector2Array = []  ## at each station from bow to stern: half the room on deck, how high it lies
var _length := 7.0
var _steps: Array = []  ## the ladders between two decks: [z, way they run (+1 aft), x off the middle, how high, how long]
var _things: Array = []  ## [x, z, radius] of what stands on deck


## Rebuilt for the ship the boat now is: where you may stand is read from the ship you see (2026-12-27: it was a flat rectangle).
func fit(cls: String, gun_count: int, wheel_at: Vector3) -> void:
	const ShipModel := preload("res://src/view/ship_model.gd")
	_length = float(Order.ship(cls).length)
	helm = wheel_at
	half_length = _length * 0.5
	_rooms = []
	_steps = []
	_things = [[helm.x, helm.z - 0.55, 0.16]]
	var model := ShipModel.model_of(get_parent())
	if model:
		var plan: Dictionary = JSON.parse_string(model.get_meta("plan"))
		for k in STATIONS + 1:
			var room: Vector2 = ShipModel.Bridge.Room(plan, float(k) / STATIONS)
			_rooms.append(Vector2(room.x, room.y + model.position.y))
		var c: Dictionary = ShipModel.CLASSES[model.get_meta("kind")]
		for one: Array in [[0.2, float(c.fore), 1.0], [0.7, float(c.aft), -1.0]]:
			if one[1] > 0.05:
				_steps.append([(one[0] - 0.5) * _length, one[2], _room_at((one[0] - 0.5) * _length + one[2] * 0.4).x * 0.74, one[1], one[1] * 1.25])
		for s: Vector4 in model.get_meta("solids", []):
			_things.append([s.x, s.z, s.w])
		for mast: Array in model.get_meta("masts", []):
			_things.append([mast[0].x, mast[0].z, ShipModel.mast_radius(model)])
	else:
		for k in STATIONS + 1:
			_rooms.append(Vector2(1.4, helm.y))
	half_beam = 0.0
	for r: Vector2 in _rooms:
		half_beam = maxf(half_beam, r.x)
	for g: Dictionary in guns:
		g.node.queue_free()
	guns = []
	var per_side := clampi(gun_count / 2, 1, GUNS_SHOWN)
	for side: float in [-1.0, 1.0]:
		for k in per_side:
			var z := lerpf(-_length * 0.23, _length * 0.09, (k + 0.5) / per_side)
			var room := _room_at(z)
			var at := Vector3(side * (room.x - 0.5), room.y, z)
			_things.append([at.x, at.z, 0.18 if _length < 12.0 else 0.36])  # (on a launch you squeeze past them)
			guns.append({"at": at, "side": side, "left": 0.0, "node": _cannon(at, side)})
	for n: Node3D in _gunners:
		n.queue_free()
	_gunners = []


func _room_at(z: float) -> Vector2:
	var k := clampf((z / _length + 0.5) * STATIONS, 0.0, STATIONS - 0.001)
	return _rooms[int(k)].lerp(_rooms[int(k) + 1], k - int(k)) if absf(_rooms[int(k)].y - _rooms[int(k) + 1].y) < 0.25 else _rooms[roundi(k)]


## How high the planks lie there: the deck, or a rung of the ladder between two of them.
func height(x: float, z: float) -> float:
	var y := _room_at(z).y
	for s: Array in _steps:
		var along: float = (z - float(s[0])) * float(s[1])
		if along > -0.05 and along < float(s[4]) and absf(absf(x) - float(s[2])) < 0.5:
			y = maxf(y, _room_at(float(s[0]) + float(s[1]) * 0.3).y + float(s[3]) * (1.0 - along / float(s[4])))
	return y


## One step over the deck: where you come to stand if you want to go from `from` to `to`. A deck higher than your knee needs its
## ladder; from a higher one you can drop down.
func walk(from: Vector3, to: Vector3) -> Vector3:
	var now := height(from.x, from.z)
	for way: Vector3 in [to, Vector3(to.x, to.y, from.z), Vector3(from.x, to.y, to.z)]:
		var out := clamp_to_deck(way)
		if out.y - now < 0.5:
			return out
	return clamp_to_deck(from)


## Where you may stand: the deck, kept off the rails, and round what stands on it (hatches, capstan, masts, guns, the wheel).
func clamp_to_deck(p: Vector3) -> Vector3:
	var out := _on_planks(p)
	for turn in 2:  # (pushed off one thing you may touch the next)
		for s: Array in _things:
			var off := Vector2(out.x - s[0], out.z - s[1])
			var r: float = s[2] + (0.2 if _length < 12.0 else 0.24)
			if off.length() < r:
				off = off.normalized() * r if off.length() > 0.01 else Vector2(0.0, r)
				out = _on_planks(Vector3(s[0] + off.x, 0.0, s[1] + off.y))
	out.y = height(out.x, out.z)
	return out


func _on_planks(p: Vector3) -> Vector3:
	var z := clampf(p.z, -_length * 0.42, _length * 0.465)
	var side := maxf(_room_at(z).x - 0.3, 0.0)
	return Vector3(clampf(p.x, -side, side), p.y, z)


func near_helm(p: Vector3) -> bool:
	return Vector2(p.x - helm.x, p.z - (helm.z - 0.3)).length() < REACH


## The gun you are standing at, or {}.
func gun_near(p: Vector3) -> Dictionary:
	var best: Dictionary = {}
	for g: Dictionary in guns:
		if Vector2(p.x - g.at.x, p.z - g.at.z).length() < REACH and (best.is_empty() or p.distance_to(g.at) < p.distance_to(best.at)):
			best = g
	return best


## Your crew stand by the guns (looks only): as many as you have, up to one a gun.
var _for := ""  ## the crew they were made for


func man(count: int) -> void:
	count = mini(count, guns.size())
	if count == _gunners.size() and _for == str(get_node("/root/Errands")._player().crew if get_node("/root/Errands")._player() else []):
		return
	_for = str(get_node("/root/Errands")._player().crew)
	for n: Node3D in _gunners:
		n.queue_free()
	_gunners = []
	for k in count:
		var g: Dictionary = guns[(k / 2) + (k % 2) * (guns.size() / 2)]  # (alternate sides)
		var man_node := Node3D.new()
		man_node.name = "Gunner%d" % k
		add_child(man_node)
		man_node.position = g.at + Vector3(-g.side * 0.55, 0.0, 0.35)
		man_node.rotation.y = -g.side * PI / 2.0  # (a person's front is +z before the model's own turn)
		# your own people, as you know them, not strangers in their place (2026-12-28)
		var mates: Array = get_node("/root/Errands").crew_mates().filter(func(n: Node) -> bool: return n.aboard)
		var gen := get_tree().get_first_node_in_group("world_gen")
		var look: Dictionary = Looks.of_stats(mates[k]._stats, gen.culture_of(mates[k].home_island) if gen and gen.has_method("culture_of") else "", gen.ways_of(mates[k].home_island) if gen and gen.has_method("ways_of") else {}) if k < mates.size() else Looks.person("gunner %d" % k, {"role": "fisher"})
		if k < mates.size():
			man_node.set_meta("mate", mates[k].id)
		var rig := Rig.attach(man_node, look)
		if rig:
			rig.loop("Unarmed_Idle")
		_gunners.append(man_node)


func _process(delta: float) -> void:
	for g: Dictionary in guns:
		g.left = maxf(float(g.left) - delta, 0.0)


func _cannon(at: Vector3, side: float) -> Node3D:
	var c := Node3D.new()
	c.position = at
	add_child(c)
	var gun: Node3D = preload("res://src/view/props.gd").make("cannon")
	gun.scale = Vector3.ONE * 0.5
	gun.rotation.y = side * PI / 2.0
	c.add_child(gun)
	return c
