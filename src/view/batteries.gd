extends Node
## The Marines fire their own batteries (law 6, ADR-023: what you can do with a land cannon they can), node Generated/Batteries. A gun
## is served by a soldier who really stands there: he walks to the breech when a pirate ship, or you with a price on your head, comes
## into range, lays it (land_gun.gd: the same swing, arc and ball), and fires. No man, no shot. The first ball is a warning. Only near you,
## once a second.

const LandGun := preload("res://src/view/player/land_gun.gd")
const Combat := preload("res://src/sim/combat.gd")
const Progression := preload("res://src/sim/progression.gd")
const NEAR := 300.0
const COMES := 45.0  ## metres a soldier runs to a gun
const LOADS := 8.0  ## seconds between two shots of a gun (yours takes you 4: you are in a hurry)
const SCATTER := 0.05  ## of the range
const GUNNERS := 3  ## guns served at once
const STANDS_DOWN := 15.0

var gen: Node
var crews := {}  ## gun -> {npc, t: seconds without a target}
var warned := {}  ## whom they have fired a warning at: key -> ms
var _wait := 0.0


func _process(delta: float) -> void:
	_wait -= delta / maxf(Engine.time_scale, 1.0)
	if _wait > 0.0 or gen == null or gen.world.is_empty():
		return
	_wait = 1.0
	var me := get_tree().get_first_node_in_group("player") as Node3D
	if me:
		look_out(me)


func look_out(me: Node3D) -> void:
	var foes := targets(me)
	if foes.is_empty() and crews.is_empty():
		return  # (nearly always)
	var guns: Array = get_tree().get_nodes_in_group("interactable").filter(func(g: Node3D) -> bool:
		return g.get_meta("kind", "") == "cannon" and g.global_position.distance_to(me.global_position) < NEAR and not g == me.land_gun.post)
	for g: Variant in crews.keys():
		var c: Dictionary = crews[g]
		if not is_instance_valid(g) or not is_instance_valid(c.npc) or c.npc.out_of_it() or c.npc.action in ["fight_foe", "attack_player", "flee"] or not (g in guns):
			_dismiss(g)
			continue
		var at := pick(g, foes)
		c.t = 0.0 if at else float(c.t) + 1.0
		if at == null:
			if c.t > STANDS_DOWN:
				_dismiss(g)
			continue
		serve(g, c.npc, at, me)
	for g: Node3D in guns:
		if crews.size() >= GUNNERS or foes.is_empty():
			return
		if not crews.has(g) and pick(g, foes):
			var n := gunner(g)
			if n:
				crews[g] = {"npc": n, "t": 0.0}
				n.set_meta("order_at", breech(g))
				n.set_meta("order_run", true)
				n._think_left = 0.0


static func breech(g: Node3D) -> Vector3:
	var back := Vector3(sin(LandGun.faces(g)), 0.0, cos(LandGun.faces(g)))
	return g.global_position - back * 1.7


func _dismiss(g: Variant) -> void:
	var n: Variant = crews[g].npc
	if is_instance_valid(n):
		for m: String in ["order_at", "order_run", "order_face"]:
			n.remove_meta(m)
	crews.erase(g)


## The nearest soldier of the Marines who has nothing more urgent (null = nobody: the gun stays silent).
func gunner(g: Node3D) -> Node3D:
	var best: Node3D = null
	for n: Node3D in get_tree().get_nodes_in_group("npc"):
		if n.role != "soldier" or n.faction != "navy" or n.out_of_it() or not n.is_physics_processing() or n.following or n.aboard or n.has_meta("on_ship") or n.has_meta("order_at") or n.has_meta("on_you") or n.has_meta("search") or n.has_meta("unit") or not n.action in ["idle", "watch"]:
			continue
		var d := n.global_position.distance_to(g.global_position)
		if d < COMES and absf(n.global_position.y - g.global_position.y) < 6.0 and (best == null or d < best.global_position.distance_to(g.global_position)):
			best = n
	return best


## Who is an enemy of this shore, as far as the Marines here know: [node].
func targets(me: Node3D) -> Array:
	var out: Array = []
	for s: Node3D in get_tree().get_nodes_in_group("order_ship") + get_tree().get_nodes_in_group("pirate_ship"):
		if s.is_queued_for_deletion() or s.has_method("disabled") and s.disabled() or s.global_position.distance_to(me.global_position) > NEAR + LandGun.RANGE:
			continue
		if s.is_in_group("pirate_ship") or s.entry.kind == "pirate" and not s.entry.get("corsair", false):
			out.append(s)
	if me._boat and not "navy" in me.member_of and me._boat.sinking < 0.0:
		var known: Dictionary = gen.known_at(gen.island_near(me.global_position))
		if float(known.bounty.get("navy", 0.0)) >= float(gen.faction_config.patrol.bounty) and not (me.corsair and "corsair" in known.members):
			out.append(me._boat)
	return out


## The nearest of them this gun can be laid on (null = none).
func pick(g: Node3D, foes: Array) -> Node3D:
	var best: Node3D = null
	for s: Node3D in foes:
		if not is_instance_valid(s):
			continue
		var to := s.global_position - g.global_position
		var d := Vector2(to.x, to.z).length()
		if d < 14.0 or d > LandGun.RANGE or absf(angle_difference(LandGun.faces(g), atan2(to.x, to.z))) > LandGun.SWING:
			continue
		if best == null or d < best.global_position.distance_to(g.global_position):
			best = s
	return best


## He is at the breech, it is loaded: where she will be when the ball gets there, as well as he can judge it.
func serve(g: Node3D, n: Node3D, s: Node3D, me: Node3D) -> bool:
	n.set_meta("order_at", breech(g))
	n.set_meta("order_face", s.global_position)
	if Vector2(n.global_position.x - breech(g).x, n.global_position.z - breech(g).z).length() > 1.8 or float(g.get_meta("ready_at", 0.0)) > Time.get_ticks_msec() / 1000.0:
		return false
	var d := g.global_position.distance_to(s.global_position)
	var yours: bool = s == me._boat
	if not LandGun.ball_ready(g):
		return false  # (the heap by the gun is empty till tomorrow)
	var ease := Combat.ease_at(Progression.level_for(me.xp)) if yours else 1.0
	var at: Vector3 = s.global_position + Vector3.UP * 0.8 + (s.lead() * (d / LandGun.SPEED) if s.has_method("lead") else Vector3.ZERO)
	var off := d * SCATTER * ease
	at += Vector3(randf_range(-off, off), randf_range(-0.3, 0.5) * off, randf_range(-off, off))
	var key := "you" if yours else str(s.name)
	if Time.get_ticks_msec() - int(warned.get(key, -600000)) > 300000:  # across her bow first
		at += -s.global_basis.z * (s.hit_radius() + 9.0)
		if yours:
			get_node("/root/SaveGame").say(tr("A shot across your bow: the battery knows your face. Get out of its range (%d m).") % int(LandGun.RANGE))
	warned[key] = Time.get_ticks_msec()
	if n._rig:
		n._rig.once("point" if n._rig.body.Has("point") else "Throw", 0.5)
	LandGun.touch_off(g, at, false, LOADS * ease, gen)
	return true
