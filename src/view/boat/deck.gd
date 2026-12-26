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


## Rebuilt for the ship the boat now is.
func fit(cls: String, gun_count: int, wheel_at: Vector3) -> void:
	var length := float(Order.ship(cls).length)
	helm = wheel_at
	half_beam = maxf(2.8, length * 0.25) / 2.0
	half_length = maxf(length * 0.35, helm.z)
	for g: Dictionary in guns:
		g.node.queue_free()
	guns = []
	var per_side := clampi(gun_count / 2, 1, GUNS_SHOWN)
	for side: float in [-1.0, 1.0]:
		for k in per_side:
			var z := lerpf(-half_length * 0.65, half_length * 0.25, (k + 0.5) / per_side)
			var at := Vector3(side * (half_beam - 0.45), helm.y, z)
			guns.append({"at": at, "side": side, "left": 0.0, "node": _cannon(at, side)})
	for n: Node3D in _gunners:
		n.queue_free()
	_gunners = []


## Where you may stand: the deck, kept off the rails, and round what stands on it (hatches, capstan, masts).
func clamp_to_deck(p: Vector3) -> Vector3:
	var out := Vector3(clampf(p.x, -(half_beam - 0.35), half_beam - 0.35), helm.y, clampf(p.z, -half_length, helm.z + 0.3))
	var model := preload("res://src/view/ship_model.gd").model_of(get_parent())
	for s: Vector4 in model.get_meta("solids", []) if model else []:
		var off := Vector2(out.x - s.x, out.z - s.z)
		var r := s.w + 0.22
		if off.length() < r:
			off = off.normalized() * r if off.length() > 0.01 else Vector2(r, 0.0)
			out.x = clampf(s.x + off.x, -(half_beam - 0.35), half_beam - 0.35)
			out.z = s.z + off.y
	return out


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
func man(count: int) -> void:
	count = mini(count, guns.size())
	if count == _gunners.size():
		return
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
		var rig := Rig.attach(man_node, Looks.person("gunner %d" % k, {"role": "fisher"}))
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
