extends RefCounted
## Shooting (2026-12-27, developer: "the guns' aim doesn't make any sense"). The ball goes where the ring in the middle of the
## screen is, nowhere else: somewhere inside it. The ring is wide on the move and from the hip; hold {aim} (right mouse) and it
## closes while you stand steady, the view draws in. What the ball meets first on that line, it hits: a head, a body, a wall.
## Further than the gun was made for it loses force. A blunderbuss throws a handful, two barrels shoot twice. player.gunplay.

const Trade := preload("res://src/sim/trade.gd")
const Progression := preload("res://src/sim/progression.gd")
const FloatText := preload("res://src/view/float_text.gd")
const Sfx := preload("res://src/view/sfx.gd")
const Reach := preload("res://src/view/reach.gd")
const Force := preload("res://src/view/force.gd")
const BODY := 0.33  ## half as wide as somebody is
const HEAD := 0.17
const STEADY_IN := 0.8  ## seconds of standing still, aiming, until your hand is as steady as it gets

var me: CharacterBody3D
var aiming := false
var steady := 0.0
var kick := 0.0  ## degrees the ring is still thrown open by your last shot
var loaded := {}  ## gun item -> shots left in it (those with more than one barrel)
var _zoom := 0.0


func _init(player: CharacterBody3D) -> void:
	me = player


func gun() -> Dictionary:
	var it: Dictionary = me.held()
	return it if it.get("kind") == "gun" else {}


func tick(delta: float) -> void:
	var g := gun()
	aiming = not g.is_empty() and me._boat == null and not me.swimming and not me.blocking and me.stunned_left <= 0.0 and Input.is_action_pressed("aim")
	var speed := Vector2(me.velocity.x, me.velocity.z).length()
	steady = move_toward(steady, 1.0 if aiming and speed < 3.0 else (0.25 if not g.is_empty() and speed < 0.4 else 0.0), delta / (STEADY_IN if aiming else 0.4))
	kick = move_toward(kick, 0.0, delta * 9.0)
	_zoom = move_toward(_zoom, 1.0 if aiming else 0.0, delta * 6.0)
	if aiming:
		me._face(-Basis(Vector3.UP, me._yaw).z, 1.0 - exp(-16.0 * delta))


## Seen through the camera: how much of the usual view is left.
func fov_mult() -> float:
	return lerpf(1.0, float(gun().get("zoom", 0.72)), smoothstep(0.0, 1.0, _zoom)) if _zoom > 0.0 else 1.0


## Half the angle of the cone the ball may leave in, degrees: what the ring shows.
func spread() -> float:
	var g := gun()
	if g.is_empty():
		return 0.0
	var speed := Vector2(me.velocity.x, me.velocity.z).length()
	return lerpf(float(g.get("loose", 3.0)), float(g.get("tight", 0.4)), smoothstep(0.0, 1.0, steady)) * (0.75 if me.stealth.crouched else 1.0) * (1.0 - 0.03 * me.fight.level("guns")) + speed * 0.32 + (2.5 if not me.is_on_floor() else 0.0) + kick


## The line from the eye through the middle of the screen, `off` = where inside the ring (-1..1 each way).
func line(off := Vector2.ZERO) -> Array:
	var cam: Camera3D = me._pivot.get_node("SpringArm3D/Camera3D")
	var middle := me.get_viewport().get_visible_rect().size / 2.0
	var dir := cam.project_ray_normal(middle)
	if off != Vector2.ZERO:
		var a := deg_to_rad(spread())
		dir = dir.rotated(cam.global_basis.y.normalized(), off.x * a).rotated(cam.global_basis.x.normalized(), off.y * a).normalized()
	return [cam.project_ray_origin(middle), dir]


## What a ball on that line meets first: {at, npc (or null), head}. `reach` from the muzzle.
func meets(from: Vector3, dir: Vector3, reach: float) -> Dictionary:
	var near := maxf((me.global_position - from).dot(dir) + 0.35, 0.0)  # (nothing between the camera and you)
	var far := near + reach
	var out := {"at": from + dir * far, "npc": null, "head": false, "wall": {}}
	var mine: Array = [me] + ([me._boat] if me._boat else [])  # (over your own rail)
	var wall := Reach.first(me, from + dir * near, from + dir * far, mine)
	if not wall.is_empty():
		far = (wall.position - from).dot(dir)
		out.at = wall.position
		out.wall = wall
	for n: Node3D in me.get_tree().get_nodes_in_group("npc"):
		if n.knocked_out or not n.visible or n.aboard or n.id in me.crew or n.global_position.distance_squared_to(me.global_position) > (reach + 2.0) * (reach + 2.0):
			continue
		var skull: Vector3 = n.global_position + Vector3.UP * float(me.HEAD_HEIGHT)
		var t := (skull - from).dot(dir)
		if t > near and t < far + 0.2 and (from + dir * t).distance_to(skull) <= HEAD:
			far = t
			out = {"at": from + dir * t, "npc": n, "head": true, "wall": {}}
			continue
		var pts := Geometry3D.get_closest_points_between_segments(from + dir * near, from + dir * (far + 0.3), n.global_position + Vector3.UP * 0.2, n.global_position + Vector3.UP * 1.45)
		if pts[0].distance_to(pts[1]) <= BODY:
			t = (pts[0] - from).dot(dir) - 0.2
			if t < far:
				far = t
				out = {"at": pts[0], "npc": n, "head": false, "wall": {}}
	# the barrel is not the eye: a wall between the muzzle and there takes the ball
	var muzzle: Vector3 = muzzle_at()
	var to: Vector3 = out.at
	if muzzle.distance_to(to) > 0.6:
		var hit := Reach.first(me, muzzle, to - (to - muzzle).normalized() * 0.25, mine)
		if not hit.is_empty():
			out = {"at": hit.position, "npc": null, "head": false, "wall": hit}
	return out


func muzzle_at() -> Vector3:
	return me.global_position + Vector3.UP * (0.95 if me.stealth.crouched else 1.42)


## Is somebody under the ring now? (the HUD colours it) A look five times a second is enough.
var _on := false
var _on_ms := 0
func on_target() -> bool:
	if Time.get_ticks_msec() - _on_ms > 160:
		_on_ms = Time.get_ticks_msec()
		var l := line()
		_on = meets(l[0], l[1], float(gun().get("range", 0.0))).npc != null
	return _on


## Pulls the trigger.
func shoot() -> void:
	var g := gun()
	if me.reload_left > 0.0 or g.is_empty():
		return
	if int(me.bag.get("shot", 0)) <= 0:
		me.get_node("/root/SaveGame").say(me.tr("No powder and shot left. Traders sell them."))
		Sfx.play(me, "guard", -10.0, 1.6)
		me.reload_left = 0.5
		return
	Trade.take(me.bag, "shot")
	Matter.left_item(me.get_tree(), me.global_position, "shot")
	var barrels := int(g.get("barrels", 1))
	var left := int(loaded.get(me.weapon, barrels)) - 1
	if left > 0:
		loaded[me.weapon] = left
		me.reload_left = 0.35
	else:
		loaded.erase(me.weapon)
		me.reload_left = float(g.reload) * me.fight.reload_mult()
	me._attack_recent_left = 0.6
	preload("res://src/view/people/attention.gd").alarm(me.get_tree(), "shot", me.global_position, 60.0, me)
	var hurt := {}  # person -> [damage, head]
	var far := Vector3.ZERO
	for k in int(g.get("pellets", 1)):
		var r := sqrt(randf()) if g.has("pellets") else sqrt(randf()) * randf()  # (one ball: more often near the middle)
		var l := line(Vector2.from_angle(randf() * TAU) * r)
		var hit := meets(l[0], l[1], float(g.range))
		far = hit.at
		if hit.npc:
			var d: float = me.global_position.distance_to(hit.npc.global_position)
			var force := lerpf(1.0, 0.45, clampf((d / float(g.range) - 0.45) / 0.55, 0.0, 1.0))
			var had: Array = hurt.get(hit.npc, [0.0, false])
			hurt[hit.npc] = [had[0] + float(g.damage) * force * (float(g.head) if hit.head else 1.0), had[1] or hit.head]
		elif not hit.wall.is_empty():
			_into(hit.wall, l[1], energy(g), g, hurt, float(g.range) - me.global_position.distance_to(hit.at))
		me.shot_effect(muzzle_at() + (far - muzzle_at()).normalized() * 0.6, far)
	me._face(far - me.global_position, 1.0)
	if hurt.is_empty():
		preload("res://src/view/cannonball.gd").puff(me.get_parent(), far, Vector3.UP * 1.5, Color(0.5, 0.45, 0.38, 0.8), 0.25)  # where it struck
	for n: Node3D in hurt:
		_strike(n, hurt[n][0], hurt[n][1], g)
	kick = float(g.get("kick", 2.5))
	me._pitch = clampf(me._pitch + deg_to_rad(float(g.get("kick", 2.5)) * 0.5), -1.2, 1.2)
	me._yaw += deg_to_rad(randf_range(-0.5, 0.5))
	me._apply_camera_rotation()
	me._shake_left = 0.12
	if me._rig:
		me._rig.once("rifle_fire" if g.get("long", false) else "Pistol_Shoot", 0.5)
	Sfx.play(me, "pistol", 3.0 if g.get("long", false) else 0.0, float(g.get("pitch", 1.0)))


## A ball's energy at the muzzle, in joules: a flintlock pistol some 600, a musket some 3000; pellets share it.
static func energy(g: Dictionary) -> float:
	return clampf(float(g.damage) * 34.0, 120.0, 3200.0)


## The ball meets something solid: it leaves its mark, and through thin boards it goes on to whoever is behind them.
func _into(wall: Dictionary, dir: Vector3, joules: float, g: Dictionary, hurt: Dictionary, left: float) -> void:
	var v: Dictionary = Force.hit(wall.collider, wall.position, dir, joules, "player", "ball", int(wall.shape))
	if float(v.through) < 200.0 or left < 0.5:
		return
	var from: Vector3 = wall.position + dir * 0.12
	var next := Reach.first(me, from, from + dir * left, [me, wall.collider])
	var far := left if next.is_empty() else from.distance_to(next.position)
	for n: Node3D in me.get_tree().get_nodes_in_group("npc"):
		if n.knocked_out or not n.visible or n.aboard or n.id in me.crew or n.global_position.distance_squared_to(from) > (far + 2.0) * (far + 2.0):
			continue
		var pts := Geometry3D.get_closest_points_between_segments(from, from + dir * far, n.global_position + Vector3.UP * 0.2, n.global_position + Vector3.UP * 1.7)
		if pts[0].distance_to(pts[1]) <= BODY:
			var had: Array = hurt.get(n, [0.0, false])
			hurt[n] = [had[0] + float(g.damage) * 0.8 * float(v.through) / joules, had[1]]
			return


func _strike(n: Node3D, damage: float, head: bool, g: Dictionary) -> void:
	if me.fight.deadeye_left > 0.0 and not head:
		head = true
		me.fight.deadeye_left = 0.0
		damage *= float(g.head)
	damage *= Progression.damage_mult(me.stats) * me.fight.damage_mult("guns")
	me.fight.landed("guns")  # (before the blow: a fight won teaches guns)
	if head:
		FloatText.at(me.get_parent(), n.global_position + Vector3.UP * 2.5, me.tr("Head shot!"), Color("#ff5040"))
	n.take_hit(int(round(damage)), me.global_position, float(g.get("knockback", 4.0)), "player", true)

	me._hit_stop(0.05)


const Matter := preload("res://src/view/matter.gd")


# ---------------------------------------------------------------- what is thrown: knives, grenades

const THROW_SPEED := 17.0

func throw() -> void:
	var it: Dictionary = me.held()
	if it.get("kind") != "thrown" or me.reload_left > 0.0 or int(me.bag.get(me.weapon, 0)) <= 0:
		return
	var id: String = me.weapon
	me.reload_left = float(it.reload)
	me._attack_recent_left = 0.6
	var l := line()
	var goal: Dictionary = meets(l[0], l[1], float(it.range))
	me._face(goal.at - me.global_position, 1.0)
	if me._rig:
		me._rig.once("overhandthrow" if it.has("blast") else "knife_throw", 0.6)
	Sfx.play(me, "swing")
	Trade.take(me.bag, id)
	var thing: Node3D = load("res://src/view/player/thrown.gd").new()
	me.get_parent().add_child(thing)
	thing.fly(me, id, it, muzzle_at() + Vector3.UP * 0.2, goal.at)
