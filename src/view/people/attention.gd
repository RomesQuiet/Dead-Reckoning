extends RefCounted
## What someone takes notice of (2026-12-25, developer: "so it looks a lot less like NPC"). You are not the middle of
## their world: they glance at you when you come by and go back to their own business; they watch whoever is talking,
## what their hands are doing, somebody walking past. They start at a shot (each after their own moment), keep an eye on
## a drawn blade, step out of your way, ask what you want when you stand in front of them.
## Information rule: only what is close, in front of them and not behind a wall (or loud). Distances: data/pastimes.json "notice".

const Traits := preload("res://src/sim/traits.gd")
const Pastime := preload("res://src/view/pastime.gd")

var at: Node3D  ## who they look at (or null)
var point := Vector3.INF  ## or where
var pull := 1.0
var left := 0.0  ## seconds they go on looking
var aside := Vector3.ZERO  ## a step out of the way
var wary := 0.0  ## seconds they keep an eye on you
var asked := false
var _again := 0.0  ## until the next glance at you
var _before := 0.0  ## how long you have been standing in front of them
var _starting := 0.0  ## a moment before they react to `_what`
var _what := ""
var _where := Vector3.ZERO
var _by: Node3D
var _aside_left := 0.0
var _company := 0.0  ## how long a friend has been keeping you company
var _n := 0


func _roll(who: Node, what: String) -> float:
	return posmod(hash("%s/%s%d" % [who.name, what, _n]), 1000) / 1000.0


## Look at someone or somewhere for a while.
func look(target: Variant, seconds: float, how := 1.0) -> void:
	at = target as Node3D if target is Node3D else null
	point = target if target is Vector3 else Vector3.INF
	left = seconds
	pull = how


## Where their eyes go right now (INF = where they like).
func eyes(who: Node3D) -> Vector3:
	if left > 0.0:
		if is_instance_valid(at):
			var up: float = at._rig.body.BoneAt("Head").y - at.global_position.y if at.get("_rig") != null and at._rig else 1.6
			return at.global_position + Vector3(0.0, clampf(up, 0.4, 1.9), 0.0)
		if point.is_finite():
			return point
	var p: RefCounted = who.pastime
	if p.kind == "chat" and is_instance_valid(p.partner) and p.there(who):
		return p.partner.global_position + Vector3(0.0, 1.55, 0.0)
	if p.at_work and p._site != null and p.there(who):
		return who.global_position - who.global_basis.z * 0.65 + Vector3(0.0, 0.55, 0.0)
	return Vector3.INF


## Something sudden. They react after their own moment (tick).
func startle(who: Node3D, what: String, where: Vector3, by: Node3D = null) -> void:
	if who.knocked_out or who.doing == "sleep" and what != "shot":
		return
	var span: Array = Pastime.data().notice.react
	_n += 1
	_starting = lerpf(float(span[0]), float(span[1]), _roll(who, "start")) + who.global_position.distance_to(where) / 340.0
	_what = what
	_where = where
	_by = by


## Everyone who can hear or see it (`reach` metres).
static func alarm(tree: SceneTree, what: String, where: Vector3, reach: float, by: Node3D = null) -> void:
	for n: Node in tree.get_nodes_in_group("npc"):
		if n != by and n.is_physics_processing() and n.global_position.distance_squared_to(where) < reach * reach:
			n.attention.startle(n, what, where, by)


## Each physics frame (nearly always nothing to do).
func tick(who: Node3D, delta: float) -> void:
	left = maxf(left - delta, 0.0)
	_aside_left -= delta
	if _aside_left <= 0.0:
		aside = Vector3.ZERO
	if _starting > 0.0:
		_starting -= delta
		if _starting <= 0.0:
			_react(who)


func _react(who: Node3D) -> void:
	var brave := Traits.of(who.traits, "bravery")
	look(_where + Vector3.UP * 1.3, 2.5 + 2.0 * _roll(who, "gape"))
	match _what:
		"shot":
			if who._rig:
				who._rig.flinch((who.global_position - _where).normalized(), 0.35 + 0.5 * (1.0 - brave))
			if brave < 0.45 and who.role != "soldier" and not who.following:
				if who._rig and brave < 0.25 and who.pastime.seated == false:
					who._rig.once("Crouch_Idle", 1.1)
				if is_instance_valid(_by) and _by != who:
					who.scare(_by, 5.0 + 4.0 * _roll(who, "run"))
			elif _roll(who, "say") < 0.3:
				who.remark("startled")
		"blade":
			wary = 6.0
			look(_by, 3.0)
			if brave < 0.4 and is_instance_valid(_by) and who.global_position.distance_to(_by.global_position) < 3.5:
				step_aside(who, who.global_position - _by.global_position, 0.8)
			if _roll(who, "say") < 0.35:
				who.remark("blade")
		"shove":
			look(_by, 1.6)
			who.remark("shoved")


func step_aside(who: Node3D, away: Vector3, seconds: float) -> void:
	away.y = 0.0
	if away.length() < 0.05:
		away = who.global_basis.x
	aside = away.normalized()
	_aside_left = seconds


## A friend walks up to you once in a while; they don't stay glued to you.
func company_enough(delta: float) -> bool:
	_company += delta
	if _company > 60.0:
		_company = 0.0
	return _company > 7.0


## Twice a second.
func think(who: Node3D, delta: float, me: Node3D) -> void:
	wary = maxf(wary - delta, 0.0)
	_again -= delta
	if who.knocked_out or who.doing == "sleep" and who.action == "idle":
		return
	var cfg: Dictionary = Pastime.data().notice
	var to_me: Vector3 = me.global_position - who.global_position
	var d := to_me.length()
	to_me.y = 0.0
	if who.action in ["attack_player", "fight_foe", "block"]:
		look(who.foe if who.action == "fight_foe" and is_instance_valid(who.foe) else me, 1.0)
		return
	if wary > 0.0 and d < 10.0:
		look(me, 0.7)
	var ahead: Vector3 = -who.global_basis.z
	var in_front := d < 0.6 or ahead.dot(to_me.normalized()) > -0.25
	var speed: float = Vector2(me.velocity.x, me.velocity.z).length() if me.get("velocity") != null else 0.0
	# you walk at them: they give way
	if d < 1.5 and speed > 0.8 and me.velocity.normalized().dot(-to_me.normalized()) > 0.6 and not who.pastime.seated and _aside_left <= 0.0:
		var right := Vector3(-me.velocity.z, 0.0, me.velocity.x).normalized()
		var side := signf(right.dot(who.global_position - me.global_position))
		step_aside(who, right * (side if side != 0.0 else 1.0), 0.45)
		look(me, 0.9)
		if d < 0.95 and speed > 3.0:
			startle(who, "shove", me.global_position, me)
	# you stand in front of them: they turn to you, and after a while ask
	if d < float(cfg.close) and speed < 0.4 and in_front:
		_before += delta
		if _before > 0.8:
			look(me, 1.0)
			if who.action == "idle" and who.pastime.kind != "chat" and not who.pastime.seated and not (who.pastime.at_work and _before < 2.5):
				who.face_towards(me.global_position)
		if _before > 3.2 and not asked:
			asked = true
			if who._rig:
				who._rig.gesture("shrug" if _roll(who, "ask") < 0.3 else "agree_1")
			who.remark("approached")
	elif d > 4.0:
		_before = 0.0
		asked = false
	# passing by: one glance, sometimes a nod or a word, then back to what they were doing
	if _again <= 0.0 and d < float(cfg.see) and in_front and left <= 0.0 and who.sees(me.global_position):
		_n += 1
		var span: Array = cfg.glance
		var like: float = who.memory.opinion_of("player")
		var secs := lerpf(float(span[0]), float(span[1]), _roll(who, "long")) * (1.0 + 0.6 * Traits.of(who.traits, "curiosity") + (0.8 if absf(like) > 25.0 else 0.0))
		look(me, secs, 0.75 if Traits.of(who.traits, "sociability") < 0.35 else 1.0)
		var again: Array = cfg.again
		_again = lerpf(float(again[0]), float(again[1]), _roll(who, "again"))
		who.greet_passing(like, d, _roll(who, "greet"))
	elif left <= 0.0 and who.pastime.kind != "chat" and _roll(who, "idle%d" % int(Time.get_ticks_msec() / 500)) < 0.10:
		var other := _passer_by(who)
		if other:
			look(other, 0.6 + 0.8 * _roll(who, "other"), 0.7)


func _passer_by(who: Node3D) -> Node3D:
	for o: Node3D in who.neighbours(4.5):
		if Vector2(o.velocity.x, o.velocity.z).length() > 0.6 and (-who.global_basis.z).dot((o.global_position - who.global_position).normalized()) > 0.1:
			return o
	return null
