extends RefCounted
## What someone holds. The real thing where we have a model of it (data/assets.json "held_<look>"), else one made here.
## In the hand's own space (PersonBridge.HandNode): +Y runs up out of the fist, +Z along the fingers.

const IRON := Color("#8f959b")
const DARK := Color("#2f3235")
const WOOD := Color("#5b3f28")
const BRASS := Color("#8d6b2e")
## look -> parts [size, centre, colour] for what has no model; a blade or barrel runs along +Y (+Z = a pistol's top).
const LOOKS := {
	"knife": [[Vector3(0.035, 0.12, 0.035), Vector3(0, 0, 0), WOOD], [Vector3(0.012, 0.24, 0.045), Vector3(0, 0.18, 0), IRON]],
	"club": [[Vector3(0.05, 0.3, 0.05), Vector3(0, 0.08, 0), WOOD], [Vector3(0.1, 0.28, 0.1), Vector3(0, 0.36, 0), WOOD]],
	"cutlass": [[Vector3(0.04, 0.14, 0.04), Vector3(0, 0, 0), WOOD], [Vector3(0.05, 0.03, 0.17), Vector3(0, 0.09, 0), BRASS], [Vector3(0.016, 0.62, 0.08), Vector3(0, 0.41, 0), IRON]],
	"sabre": [[Vector3(0.04, 0.16, 0.04), Vector3(0, 0, 0), DARK], [Vector3(0.1, 0.03, 0.18), Vector3(0, 0.1, 0), BRASS], [Vector3(0.015, 0.88, 0.055), Vector3(0, 0.55, 0), IRON]],
	"hoe": [[Vector3(0.035, 1.05, 0.035), Vector3(0, 0.25, 0), WOOD], [Vector3(0.18, 0.03, 0.1), Vector3(0.06, 0.78, 0), DARK]],
	"axe": [[Vector3(0.04, 0.6, 0.04), Vector3(0, 0.18, 0), WOOD], [Vector3(0.2, 0.14, 0.035), Vector3(0.08, 0.43, 0), IRON]],
	"hammer": [[Vector3(0.035, 0.36, 0.035), Vector3(0, 0.1, 0), WOOD], [Vector3(0.16, 0.08, 0.08), Vector3(0, 0.3, 0), DARK]],
	"rod": [[Vector3(0.025, 1.7, 0.025), Vector3(0, 0.65, 0), WOOD], [Vector3(0.004, 0.004, 0.5), Vector3(0, 1.5, 0.25), DARK]],
	"basket": [[Vector3(0.26, 0.18, 0.2), Vector3(0, -0.04, 0), BRASS], [Vector3(0.02, 0.14, 0.2), Vector3(0, 0.1, 0), WOOD]],
	"pistol": [[Vector3(0.045, 0.05, 0.13), Vector3(0, 0, -0.015), WOOD], [Vector3(0.05, 0.28, 0.05), Vector3(0, 0.11, 0.045), WOOD], [Vector3(0.028, 0.3, 0.028), Vector3(0, 0.17, 0.075), DARK]],
}
## look -> [model, turn about the grip, slide along it, scale]: the scanned ones (src/view/props.gd).
const REAL := {"sabre": ["held_sabre", PI, 0.0, 1.0], "cutlass": ["held_cutlass", PI, 0.0, 1.0], "knife": ["held_knife", PI / 2.0, 0.0, 1.0], "axe": ["held_axe", PI, 0.0, 1.0], "hammer": ["held_hammer", PI / 2.0, 0.0, 1.0],
	"hoe": ["held_spade", 0.0, 0.0, 1.0], "pick": ["held_pick", PI / 2.0, 0.0, 1.0], "estoc": ["held_estoc", PI / 2.0, 0.0, 1.0], "goblet": ["goblet", 0.0, -0.02, 1.0], "basket": ["basket_open", 0.0, -0.36, 1.25], "lantern": ["lantern", 0.0, -0.50, 0.8]}
## look -> [how it is carried (csharp/Sim/Motion.cs "Carried"), how thick it is in the fist]: what isn't here is a blade or a short tool.
const CARRY := {"hoe": [2, 0.018], "pick": [4, 0.02], "axe": [4, 0.018], "warhammer": [4, 0.018], "rod": [2, 0.014], "pike": [2, 0.018], "harpoon": [2, 0.018], "boathook": [2, 0.018],
	"halberd": [2, 0.018], "musket": [3, 0.024], "carbine": [3, 0.024], "blunderbuss": [3, 0.026], "pistol": [5, 0.02], "double_pistol": [5, 0.022], "dragon": [5, 0.022],
	"lantern": [6, 0.006], "basket": [6, 0.012], "goblet": [6, 0.03], "grenade": [6, 0.04], "club": [1, 0.024], "throwing_knife": [1, 0.01]}
const Arms := preload("res://src/view/arms_maker.gd")
const HANGS := ["lantern", "basket"]  ## these hang straight down whatever the hand does
const Props := preload("res://src/view/props.gd")
const ALONG_FINGERS := Basis(Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0))  ## a barrel points where the fingers do


## Puts `look` in the right hand (or the left) of a body (src/view/rig.gd); "" = empty hand.
static func hold(rig: RefCounted, look: String, right := true) -> void:
	if rig == null or not is_instance_valid(rig.body):
		return
	var hand: Node3D = rig.body.HandNode(right)
	var old := hand.get_node_or_null("Held")
	if old:
		hand.remove_child(old)
		old.queue_free()
	if right:
		var how: Array = CARRY.get(look, [1, 0.018]) if look != "" else [0, 0.018]
		rig.body.Carry(how[0], how[1])
	if look == "":
		return
	var held := Node3D.new()
	held.name = "Held"
	if Arms.is_gun(look):
		held.basis = ALONG_FINGERS
	hand.add_child(held)
	fill(held, look)


## Where what you carry hangs while it isn't in your hand (ADR-023: weapons appeared in the hand and vanished out of it):
## socket -> [bone, place on the body at rest (x = their left, z = ahead), which way the blade or barrel points, which way its edge]
const SOCKETS := {
	"hip_l": ["pelvis", Vector3(0.185, 0.99, 0.02), Vector3(0.10, -0.86, -0.50), Vector3(1, 0, 0)],
	"hip_r": ["pelvis", Vector3(-0.185, 0.99, -0.02), Vector3(-0.10, -0.90, -0.42), Vector3(-1, 0, 0)],
	"belt_r": ["pelvis", Vector3(-0.12, 1.02, 0.145), Vector3(0.28, -0.95, 0.05), Vector3(0, 0, 1)],
	"belt_l": ["pelvis", Vector3(0.12, 1.02, 0.145), Vector3(-0.28, -0.95, 0.05), Vector3(0, 0, 1)],
	"back_a": ["spine_02", Vector3(-0.16, 0.92, -0.17), Vector3(0.38, 0.92, 0.02), Vector3(0, 0, -1)],
	"back_b": ["spine_02", Vector3(0.16, 0.92, -0.19), Vector3(-0.38, 0.92, 0.02), Vector3(0, 0, -1)],
}


## The sockets a thing like this may hang from: long ones on the back, blades at the hip, pistols in the belt. [] = it goes in a pocket.
static func places(look: String) -> Array:
	if look == "":
		return []
	match int(CARRY.get(look, [1])[0]):
		1:
			return ["hip_l", "hip_r"]
		5:
			return ["belt_r", "belt_l", "hip_r"]
		2, 3, 4:
			return ["back_a", "back_b"]
	return []


## Everything in `looks` hangs where it belongs, the rest of the body carries nothing. Only what changed is touched.
static func wear(rig: RefCounted, looks: Array) -> void:
	if rig == null or not is_instance_valid(rig.body):
		return
	var want := {}
	for look: String in looks:
		for s: String in places(look):
			if not want.has(s):
				want[s] = look
				break
	for s: String in SOCKETS:
		var on: Node3D = rig.body.Bones.get_node_or_null(s + "/On") if rig.body.Bones else null
		var has: String = on.get_meta("look", "") if on else ""
		var look: String = want.get(s, "")
		if has == look:
			continue
		if on == null:
			var how: Array = SOCKETS[s]
			var along: Vector3 = (how[2] as Vector3).normalized()
			var side: Vector3 = (how[3] as Vector3)
			side = (side - along * side.dot(along)).normalized()
			on = rig.body.Socket(how[0], s, how[1], Basis(along.cross(side), along, side))
			if on == null:
				continue
		for c: Node in on.get_children():
			on.remove_child(c)
			c.queue_free()
		on.set_meta("look", look)
		if look != "":
			var thing := Node3D.new()
			on.add_child(thing)
			fill(thing, look)
			if places(look)[0] == "back_a" and int(CARRY.get(look, [1])[0]) == 2:
				thing.position.y = -0.25  # (a pole rides a little lower)
			for g: Node in thing.find_children("*", "GeometryInstance3D", true, false):
				(g as GeometryInstance3D).visibility_range_end = 32.0
				(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


const REACH := 0.16  ## seconds until the hand is at the belt or over the shoulder


## From the belt into the hand, or back: the hand goes there first, then the thing changes places. At once where nobody looks.
static func draw(rig: RefCounted, look: String, worn: Array, quick := false) -> void:
	if rig == null or not is_instance_valid(rig.body):
		return
	var old: Node = rig.body.HandNode(true).get_node_or_null("Held")
	if quick or DisplayServer.get_name() == "headless" or look == "" and old == null or not rig.body.is_inside_tree():
		hold(rig, look)
		wear(rig, worn)
		return
	rig.upper("weapon_draw", 0.55)
	var body: Node = rig.body
	body.set_meta("draws", look)
	body.get_tree().create_timer(REACH, false).timeout.connect(func() -> void:
		if is_instance_valid(body) and body.get_meta("draws", "?") == look:
			hold(rig, look)
			wear(rig, worn))


## The thing itself, under `into`.
static func fill(into: Node3D, look: String) -> void:
	if Arms.has(look):
		var made := MeshInstance3D.new()
		made.mesh = Arms.mesh(look)
		into.add_child(made)
		return
	if REAL.has(look) and Props.has(REAL[look][0]):
		var how: Array = REAL[look]
		var it := Props.make(how[0])
		it.scale = Vector3.ONE * float(how[3])
		it.rotation.y = float(how[1])
		it.position.y = float(how[2])
		if look in HANGS:  # from a node that never tilts
			var hang := Hang.new()
			into.add_child(hang)
			hang.add_child(it)
			if look == "lantern":
				hang.add_child(_flame(float(how[2]) + 0.16))
		else:
			into.add_child(it)
		return
	for part: Array in LOOKS.get(look, []):
		var m := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[0]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = part[2]
		mat.roughness = 1.0
		box.material = mat
		m.mesh = box
		m.position = part[1]
		into.add_child(m)


## A candle's glow inside the lantern, and one of the few real lights when you are near it (sky.gd "lamp").
static func _flame(y: float) -> Node3D:
	var m := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.028
	ball.height = 0.085
	ball.radial_segments = 8
	ball.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.72, 0.32) * 2.2
	ball.material = mat
	m.mesh = ball
	m.position.y = y
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.add_to_group("lamp")
	return m


## Keeps upright under a moving hand, with a little swing.
class Hang extends Node3D:
	var _tilt := Vector2.ZERO
	var _vel := Vector2.ZERO
	var _was := Vector3.INF

	func _process(delta: float) -> void:
		var at := global_position
		if _was.is_finite() and delta > 0.0:
			var push := (at - _was) / delta
			_vel += (Vector2(-push.x, -push.z) * 0.9 - _tilt * 46.0 - _vel * 3.2) * minf(delta, 0.05)
			_tilt = (_tilt + _vel * minf(delta, 0.05)).limit_length(0.5)
		_was = at
		global_basis = Basis(Vector3.RIGHT, _tilt.y) * Basis(Vector3.BACK, -_tilt.x) * Basis(Vector3.UP, 0.0)
