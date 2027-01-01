extends RefCounted
## How one person fights (2026-12-26, developer: "NPCs don't understand the world around them while combating, they also
## don't have their specific style"). character.gd asks this what to do with its feet and when to strike; the blow itself
## (damage, parries, guard) stays there. Numbers and moves: data/combat.json "fighting".
## Everyone has a style by what they are and what they hold, coloured by their character. They keep the distance of their
## weapon, circle, take turns (a few press you, the others wait for an opening, spread out round you), never strike or
## shoot through a friend, look where they step (no walls, no edges, no water), kick you off a quay when you stand on one,
## punish a stumble, a turned back or an endless guard, get out of the way of a heavy blow, and some lose their nerve.

const Combat := preload("res://src/sim/combat.gd")
const Traits := preload("res://src/sim/traits.gd")
const Glint := preload("res://src/view/glint.gd")
const Progression := preload("res://src/sim/progression.gd")
const Bag := preload("res://src/view/npcs/bag.gd")

static var _on := {}  ## who is fought (instance id) -> {who presses them (instance id): until when (ms)}

var me: CharacterBody3D  ## the character
var style := ""
var how: Dictionary = {}  ## the style's row
var left_in_chain := 0
var guard_left := 0.0  ## holding a guard up by their own choice
var hop_left := 0.0  ## stepping out of the way
var _hop := Vector3.ZERO
var _side := 1.0  ## which way they circle
var _side_left := 0.0
var _look_left := 0.0  ## time to the next look round
var _step := Vector3.ZERO  ## what the last look decided
var _seen_blow := false  ## they have already answered this blow of yours
var _guarded_for := 0.0  ## how long the other has been hiding behind a guard
var _drive := Vector3.ZERO  ## the step into a blow
var _taunt_wait := 4.0
var _blow: Array = []
var _for := "?"  ## the weapon their style was chosen for
var _roll := RandomNumberGenerator.new()
var moves: Array = []  ## the techniques they know: none for ordinary people, more the stronger they are (data/combat.json npc.moves)
var move_wait := 2.5
var _winded := false  ## had their second wind already
var _dash := Vector3.ZERO
var _dash_left := 0.0
var _dash_hits := 0.0  ## what the lunge under way does to whoever it meets
var dash_at: Node3D = null


func _init(who: CharacterBody3D) -> void:
	me = who
	_roll.seed = hash(str(who.name) + "/fight")
	_side = 1.0 if _roll.randf() < 0.5 else -1.0


static func cfg() -> Dictionary:
	return Combat.cfg().fighting


## What someone like this fights like, always the same for the same person. Pure (tests).
static func style_of(weapon: String, look: String, role: String, traits: Dictionary, power: float, name: String) -> String:
	if weapon == "pistol" or not Combat.cfg().npc.guns.get(weapon.get_slice("+", 0), {}).is_empty():
		return "gunner"
	if look == "":
		if power >= 9.0 and Traits.of(traits, "aggression") >= 0.5:
			return "bruiser"
		return "brawler" if Traits.of(traits, "aggression") >= 0.6 or role in ["pirate", "thug", "brute"] else "scrapper"
	if look == "knife":
		return "cutthroat"
	if role in ["captain", "officer", "navigator"] or look in ["sabre", "estoc"]:
		return "duelist"
	if role == "soldier":
		return "drilled"
	return "duelist" if Traits.of(traits, "pride") > 0.72 and posmod(hash(name), 3) != 0 else "hacker"


func pick() -> void:
	var item: Dictionary = me._blade()
	var s := style_of(me.weapon, str(item.get("look", "")), str(me.role if me.role != "" else me._stats.get("role", "")), me._stats.traits, me.power, str(me.name))
	if s != style:
		style = s
		how = cfg().styles[s].duplicate(true)
		moves = Combat.moves_of(Combat.rank_index(me.power), s, str(me.name))
		var own: Dictionary = cfg().tempers.get(me.temper, {})  # the hot-headed press on, the timid keep away, the calm wait behind a guard
		for k: String in own:
			if k == "patience":
				how.patience = [float(how.patience[0]) * float(own[k]), float(how.patience[1]) * float(own[k])]
			else:
				how[k] = float(how.get(k, 0.0)) * float(own[k]) if k != "keep" else float(how.keep) + float(own[k])


func t(trait_: String) -> float:
	return Traits.of(me._stats.traits, trait_)


## How much longer their blows and rests take against this one: 1 unless it is you, and new to this.
func ease_for(target: Variant) -> float:
	if not is_instance_valid(target) or target.get("xp") == null:
		return 1.0
	return Combat.ease_at(Progression.level_for(target.xp)) * (1.25 if drill() != "" else 1.0)


## What the teacher shows you now (src/view/guide.gd): "" | hit (they only take it) | gold | red.
func drill() -> String:
	return str(me.get_meta("drill", "")) if me.sparring else ""


func busy_guard() -> bool:
	return guard_left > 0.0


# ---------------------------------------------------------------- taking turns

func _pressing(target: Node3D) -> Dictionary:
	var id := target.get_instance_id()
	if not _on.has(id):
		if _on.size() > 40:
			_on.clear()
		_on[id] = {}
	var now := Time.get_ticks_msec()
	var all: Dictionary = _on[id]
	for k: int in all.keys():
		if int(all[k]) < now or not is_instance_id_valid(k):
			all.erase(k)
	return all


## May they go in now? Two at a time on you (three on somebody mighty); the rest wait their turn.
func claim(target: Node3D) -> bool:
	var all := _pressing(target)
	var mine := me.get_instance_id()
	var most := (1 if target.get("xp") != null and Progression.level_for(target.xp) < 3 else int(cfg().at_once)) + (1 if float(target.get("power") if target.get("power") is float else (target.power() if target.has_method("power") else 1.0)) > 3.0 * me.power + 12.0 else 0)
	if not all.has(mine) and all.size() >= most:
		return false
	all[mine] = Time.get_ticks_msec() + int(2600 * ease_for(target))  # (slower blows, longer turns)
	return true


func let_go(target: Variant) -> void:  # (untyped: they may be gone)
	if is_instance_valid(target):
		_pressing(target).erase(me.get_instance_id())


# ---------------------------------------------------------------- the ground they fight on

## Ground they would not put a foot on: a wall, a crate, water, a drop.
func bad(at: Vector3) -> bool:
	return me._is_blocked_shared(Vector2(at.x, at.z)) if me.is_on_floor() else false


## Nothing under that spot for a good way down, or only water: a quay, a cliff, a ship's side.
func drop_at(at: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.8, at + Vector3.DOWN * 2.2, 1 | 4 | 32)  # (land, a ship, your own deck: on board every step used to look like an edge)
	var hit := me.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return true
	return float(me.Player.water_surface(at)) > float(hit.position.y) + 0.6


var _walled := false
var _walled_at := 0


## Something solid between them (asked five times a second).
func _wall_between(target: Node3D) -> bool:
	if Time.get_ticks_msec() > _walled_at:
		_walled_at = Time.get_ticks_msec() + 200
		_walled = not me.Reach.hand(me, me.global_position, target.global_position)
	return _walled


## Somebody else stands in the way of a blow or a shot.
func friend_between(target: Node3D) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(me.global_position + Vector3.UP * 1.1, target.global_position + Vector3.UP * 1.1, 8, [me.get_rid(), target.get_rid()])
	return not me.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


# ---------------------------------------------------------------- one physics step

## What they do with their feet now (m/s, world). Starts blows by itself.
func act(target: Node3D, delta: float) -> Vector3:
	if _for != me.weapon or style == "":
		_for = me.weapon
		pick()
	var to: Vector3 = me._flat(target.global_position - me.global_position)
	var d := to.length()
	var dir := to / maxf(d, 0.01)
	var speed: float = me._stats.move_speed
	var reach: float = me._reach()
	_side_left -= delta
	_look_left -= delta
	_taunt_wait -= delta
	guard_left = maxf(guard_left - delta, 0.0)
	turn(dir, delta)
	if hop_left > 0.0:
		hop_left -= delta
		return _hop * clampf(hop_left / 0.18, 0.0, 1.0)
	move_wait -= delta
	if _dash_left > 0.0:
		return _dashing(target, delta)
	if move_wait <= 0.0 and drill() == "" and not me.winded and _technique(target, d, dir):
		return Vector3.ZERO
	_throw_wait -= delta
	if _throw_wait <= 0.0 and drill() == "" and _throws(target, d, dir):
		return Vector3.ZERO
	var keep := maxf(float(how.keep) + (0.5 - t("bravery")) * 0.7, reach + 0.25) if style != "gunner" else float(how.keep)
	_watch(target, d, dir, delta)
	if hop_left > 0.0:
		return _hop
	if style == "gunner":
		var walk := _gunplay(target, d, dir, speed)
		if walk.is_finite():
			return walk
		keep = reach + 0.6  # (out of powder and nowhere to load it: with the butt)
	if me.hunts and me._unseen and d > 4.0 and d < 18.0 and ease_for(target) <= 1.0 and not target.get("_attack_recent_left") and target == me._player():  # you look the other way: down low, and quietly (they can hide too)
		me.creeps(true)
		return me._toward(target.global_position) * speed * 0.55
	elif me.crouched:
		me.creeps(false)
	if d > keep + 2.8:
		return me._toward(target.global_position) * speed * (1.25 if d > 7.0 else 1.0)
	var free: bool = me._cooldown_left == 0.0 and guard_left == 0.0
	var open: bool = _is_open(target, dir)
	if open and me._cooldown_left < 0.9 and guard_left == 0.0:
		free = true  # a stumble, a turned back: now
	if drill() == "hit":
		free = false
	if free and claim(target):  # (also in the middle of a run: a turn that ran out is asked for again)
		if d <= reach * 0.96 + (0.7 if me._rig else 0.0) and not friend_between(target):
			if _wall_between(target):
				return me._toward(target.global_position) * speed  # (round it, not through it)
			strike(target, d, dir)
			return Vector3.ZERO
		return _tread(dir * speed * (0.95 if d < keep else 1.1), dir)  # in
	return _wait(target, d, dir, keep, speed)


## Not their moment: keep the distance, circle, spread out, now and then a feint or a word.
func _wait(target: Node3D, d: float, dir: Vector3, keep: float, speed: float) -> Vector3:
	var waiting: bool = not _pressing(target).has(me.get_instance_id())
	var want := keep + (float(cfg().wait_back) if waiting else 0.0)
	if _look_left <= 0.0:
		_look_left = 0.14 + _roll.randf() * 0.08
		var across := Vector3(-dir.z, 0.0, dir.x)
		var push := 0.0
		for n: Node3D in me.neighbours(5.0):  # room between them: nobody stands in another's lap
			if n == me or n.out_of_it() or not n.action in ["attack_player", "fight_foe"]:
				continue
			var o: Vector3 = me._flat(n.global_position - me.global_position)
			var side := across.dot(o)
			if o.length() < 2.6:
				push -= signf(side if absf(side) > 0.05 else _side) * (2.6 - o.length()) * 0.7
		if _side_left <= 0.0:
			_side_left = _roll.randf_range(1.2, 3.6)
			if _roll.randf() < 0.45:
				_side = -_side
		var round_ := float(how.circle) * (1.35 if waiting else 1.0)
		if how.get("flank", false) and target.has_method("fighting_way"):  # toward your back, the way you aren't looking
			var facing: Vector3 = target.fighting_way()
			var behind := facing.cross(-dir).y
			if facing.dot(-dir) > -0.4 and absf(behind) > 0.02:
				_side = -signf(behind)
				round_ = maxf(round_, 0.8)
		_step = dir * clampf((d - want) * 1.5, -0.62, 0.75) + across * clampf(_side * round_ * 0.5 + push, -0.8, 0.8)
		if absf(d - want) < 0.25 and absf(push) < 0.1 and _roll.randf() < 0.35 * (1.0 - float(how.circle)):
			_step = Vector3.ZERO  # stands, and watches
		_step = _tread(_step * speed * 0.62, dir)
	if _taunt_wait <= 0.0 and d < 7.0:
		_taunt_wait = _roll.randf_range(6.0, 15.0)
		if _roll.randf() < 0.5 + 0.4 * t("pride") and me._rig and _step.length() < 1.2:
			me._rig.upper(["insult", "angry", "cheer_one_arms"][_roll.randi() % 3], 1.5)
			me.shout("fight_taunt")
	return _step


## The same step, but not into a wall, off an edge or into the water: then along it, or not at all.
func _tread(v: Vector3, dir: Vector3) -> Vector3:
	if v.length_squared() < 0.01:
		return v
	if not bad(me.global_position + v.normalized() * 0.85):
		return v
	var across := Vector3(-dir.z, 0.0, dir.x)
	for s: float in [_side, -_side]:
		if not bad(me.global_position + across * s * 0.85):
			_side = s
			_side_left = 1.5
			return across * s * v.length() * 0.7
	return Vector3.ZERO if bad(me.global_position + dir * 0.85) else dir * v.length() * 0.4


## Their eyes on the other: a heavy blow coming is stepped out of, a quick one met with the guard, once for each blow.
func _watch(target: Node3D, d: float, dir: Vector3, delta: float) -> void:
	var guarding: bool = target.get("blocking") == true or (target.get("action") == "block")
	_guarded_for = _guarded_for + delta if guarding else maxf(_guarded_for - delta * 2.0, 0.0)
	var coming: bool = target.is_attacking() if target.has_method("is_attacking") else float(target.get("_windup_left") if target.get("_windup_left") != null else 0.0) > 0.0
	if not coming:
		_seen_blow = false
		return
	if _seen_blow or d > 3.6 or me._windup_left > 0.0 or drill() != "":
		return
	_seen_blow = true
	if str(target.get("_attack_kind")) == "quake" and not me.winded and _roll.randf() < 0.35 + 0.5 * t("cunning"):  # the ground will shake: off it, just in time (as you would)
		var wait := maxf(float(target.get("_windup_left")) - 0.22, 0.01)
		me.get_tree().create_timer(wait, false, true).timeout.connect(func() -> void:
			if is_instance_valid(me) and not me.out_of_it():
				me.leap(me.global_position + Vector3(dir.x, 0.0, dir.z) * -0.4))
		return
	var heavy: bool = float(target.get("_heavy_left") if target.get("_heavy_left") != null else 0.0) > 0.0 or str(target.get("_attack_kind")) in ["heavy", "knockdown"]
	var quick := (0.55 + 0.7 * t("cunning")) * (1.0 - 0.35 * (1.0 - float(me.health.current) / float(me.health.maximum)))
	if me.winded:
		quick *= 0.3  # (out of breath: they see it coming, and that is all)
	var r: Dictionary = Bag.cfg().roll
	if heavy and not me.winded and Combat.rank_index(me.power) >= int(r.from_rank) and _roll.randf() < float(r.chance) * quick * (0.4 + float(how.dodge) * 2.0):
		roll(dir)
	elif _roll.randf() < float(how.dodge) * quick * (1.8 if heavy else 1.0):
		hop(dir, _roll.randf() < 0.5)
	elif not heavy and me.sparring == false and _roll.randf() < float(how.guard) * quick * 1.4 and me._guard_used < float(Combat.rank(me.power).guard) * 0.7:
		guard_left = _roll.randf_range(0.5, 1.1)


## A quick step out of reach: back, or to a side.
func hop(dir: Vector3, back: bool) -> void:
	var across := Vector3(-dir.z, 0.0, dir.x) * _side
	for way: Vector3 in ([-dir, across, -across] if back else [across, -across, -dir]):
		if not bad(me.global_position + way * 1.4):
			_hop = way * 6.2
			hop_left = 0.30
			guard_left = 0.0
			me.tire(float(Bag.cfg().wind.hop))
			if me._rig:
				var right: float = me.global_basis.x.dot(way)
				me._rig.once("dodge_back" if way == -dir else ("dodge_right" if right > 0.0 else "dodge_left"), 0.62)
			me._cooldown_left = minf(me._cooldown_left, 0.25)  # and comes back at once
			return


## Over the shoulder, past the blow: nothing touches them in the middle of it (the same rule as yours: data/combat.json dodge).
func roll(dir: Vector3) -> void:
	var r: Dictionary = Bag.cfg().roll
	var across := Vector3(-dir.z, 0.0, dir.x) * _side
	for way: Vector3 in [across, -across, -dir]:
		if bad(me.global_position + way * 2.2) or bad(me.global_position + way * 1.1):
			continue
		_hop = way * float(r.speed)
		hop_left = float(r.seconds)
		guard_left = 0.0
		me.tire(float(Bag.cfg().wind.roll))
		me._face(way)
		if me._rig:
			me._rig.once("Dodge_Forward", float(r.seconds) + 0.1)
		me.get_tree().create_timer(float(r.safe[0]), false, true).timeout.connect(func() -> void:
			if is_instance_valid(me) and not me.out_of_it():
				me.health.invulnerable = true)
		me.get_tree().create_timer(float(r.safe[1]), false, true).timeout.connect(func() -> void:
			if is_instance_valid(me) and me._down_left <= 0.0:
				me.health.invulnerable = false)
		return


## Is this the moment? They reel, lie down, load, climb, or look the other way.
func _is_open(target: Node3D, dir: Vector3) -> bool:
	if float(target.get("stunned_left") if target.get("stunned_left") != null else 0.0) > 0.25 or float(target.get("_stagger_left") if target.get("_stagger_left") != null else 0.0) > 0.35:
		return true
	if target.has_method("fighting_way"):
		return target.fighting_way().dot(dir) > 0.55 and t("honesty") < 0.72  # (the honourable don't strike a turned back)
	return false


# ---------------------------------------------------------------- blows

## Chooses a blow for this moment and begins it.
func strike(target: Node3D, d: float, dir: Vector3) -> void:
	var rows: Array = how.blows
	var choice: Array = rows[0]
	var tough := float(Combat.rank(me.power).heavy)
	var edge: bool = drop_at(target.global_position + dir * 1.9)
	var best := -1.0
	for b: Array in rows:  # [clip, kind, wind-up x, damage x, how often]
		var want := float(b[4]) * _roll.randf_range(0.35, 1.0)
		if drill() != "" and (str(b[1]) == "punch") != (drill() == "gold"):
			continue
		match str(b[1]):
			"heavy", "shove", "knockdown", "grab":
				if me.sparring and drill() == "":
					continue
				want *= 0.55 + tough * 2.2
				if _guarded_for > 0.9:
					want *= 5.0  # a guard that never comes down is kicked in
				if b[1] == "shove":
					want *= 9.0 if edge else 0.5
				if b[1] in ["grab", "knockdown"] and t("aggression") < 0.6:
					continue
		if want > best:
			best = want
			choice = b
	_blow = choice
	left_in_chain -= 1
	if drill() != "":
		left_in_chain = 0
	elif left_in_chain < 0:  # the first of a run: how many more?
		left_in_chain = 0
		while not me.winded and left_in_chain < int(how.get("most", 2)) and _roll.randf() < float(how.chain) * (0.7 + 0.6 * t("aggression")):
			left_in_chain += 1
	var red: bool = str(choice[1]) in ["heavy", "shove", "knockdown", "grab"]
	var wind: float = maxf(float(me._stats.attack_windup) * float(choice[2]), float(cfg().see_red if red else cfg().see_gold)) * ease_for(target)  # (never quicker than an eye can follow)
	me._swing_at = target
	me._attack_kind = str(choice[1])
	me._blow_mult = float(choice[3]) * float(Combat.cfg().fighting.damage) * (0.3 if drill() != "" else 1.0)
	me._windup_left = wind
	guard_left = 0.0
	_drive = dir * clampf((d - 1.15) / maxf(wind * 0.55, 0.1), 0.0, 5.0)  # a step into it, on the way down
	me._begin_blow(str(choice[0]), wind, red)
	if red:
		me.shout("fight_heavy")


## Between lifting the blade and bringing it down: they step into it, and follow you with it until it falls.
func during(delta: float) -> Vector3:
	if me._attack_kind == "shot" or Combat.cfg().npc.moves.has(me._attack_kind) or not is_instance_valid(me._swing_at):
		return Vector3.ZERO
	var to: Vector3 = me._flat(me._swing_at.global_position - me.global_position)
	if me._windup_left > 0.14:
		turn(to.normalized(), delta * 0.55)
	if me._windup_left < 0.6 * float(me._stats.attack_windup) and to.length() > 1.1:
		var v := _drive
		return Vector3.ZERO if bad(me.global_position + v.normalized() * 0.7) and v.length() > 0.1 else v
	return Vector3.ZERO


## The blow has fallen. Hit or not, what then?
func after(hit: bool) -> void:
	var rest := float(me._stats.attack_cooldown)
	if left_in_chain > 0 and hit:
		me._cooldown_left = 0.10 + 0.12 * _roll.randf() + 0.5 * (ease_for(me._swing_at) - 1.0)
		return
	left_in_chain = 0
	let_go(me._swing_at)
	if drill() == "red" and not hit and is_instance_valid(me._swing_at) and me._swing_at.get("fight") != null:
		me._swing_at.fight.did.dodge += 1
	me._cooldown_left = rest * _roll.randf_range(float(how.patience[0]), float(how.patience[1])) * lerpf(0.8, 1.25, t("patience")) + (0.0 if hit else 0.45)
	me._cooldown_left *= ease_for(me._swing_at)  # a miss leaves them off balance
	if hit and _roll.randf() < float(how.get("out", 0.0)) and is_instance_valid(me._swing_at):  # in, and out again
		hop(me._flat(me._swing_at.global_position - me.global_position).normalized(), true)


## They were hit: a run of blows ends there, and some have had enough.
func hurt(by: Node3D) -> void:
	left_in_chain = 0
	if by != null:
		_side = -_side
		if me.is_on_floor() and _roll.randf() < float(how.get("dodge", 0.0)) * 0.6 and me.health.current > 0:
			me._cooldown_left = maxf(me._cooldown_left, 0.3)
	# (whether they have had enough: src/view/npcs/mortal.gd after_blow)


func turn(dir: Vector3, delta: float) -> void:
	if dir.length_squared() > 0.001:
		me.rotation.y = lerp_angle(me.rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-11.0 * delta))


# ---------------------------------------------------------------- the techniques of the strong (2026-12-27)

## Is this the moment for one of theirs? Then it begins: a red glint, its name over their head, and time enough to get away.
func _technique(target: Node3D, d: float, dir: Vector3) -> bool:
	if moves.is_empty() or me.sparring or me._cooldown_left > 0.5 or guard_left > 0.0:
		return false
	var rows: Dictionary = Combat.cfg().npc.moves
	var life := float(me.health.current) / float(me.health.maximum)
	for id: String in moves:
		var m: Dictionary = rows[id]
		match id:
			"wind":
				if _winded or life > float(m.below):
					continue
				_winded = true
				me._parries_used = 0  # (a breath and their feet under them again; wounds don't close in a fight, but for the masters)
				me._guard_used = 0.0
				me._cooldown_left = 0.0
				if Combat.master(me.power):
					me.health.current = mini(me.health.current + int(me.health.maximum * float(m.heal)), me.health.maximum)
			"rally":
				var mates: Array = me.neighbours(10.0).filter(func(o: Node3D) -> bool: return o != me and not o.out_of_it() and o.action in ["attack_player", "fight_foe"])
				if mates.size() < int(m.friends):
					continue
				for o: Node3D in mates:
					o._cooldown_left = 0.0
					o._guard_used = 0.0
					if Combat.master(me.power):
						o.health.current = mini(o.health.current + int(o.health.maximum * 0.15), o.health.maximum)
					if o.fighter:
						o.fighter.left_in_chain = maxi(o.fighter.left_in_chain, 1)
			"snap":
				if me._gun_wait < 1.5:
					continue
				me._gun_wait = 0.0
			_:
				if d < float(m.from) or d > float(m.to) or friend_between(target) or not claim(target) or id == "lunge" and bad(me.global_position + dir * minf(d, 3.0)):
					continue
				me._swing_at = target
				me._attack_kind = id
				me._blow_mult = float(m.damage if m.has("damage") else 0.0) * float(Combat.cfg().fighting.damage)
				me._windup_left = float(m.tell)
				left_in_chain = 0
				me._begin_blow(str(m.clip), float(m.tell), true)
		_named(str(m.name))
		move_wait = float(Combat.cfg().npc.moves_wait[Combat.rank_index(me.power)]) * _roll.randf_range(0.8, 1.3)
		return m.has("tell")
	move_wait = 0.4  # (nothing fits now: look again in a moment)
	return false


func _named(what: String) -> void:
	preload("res://src/view/float_text.gd").at(me.get_parent(), me.global_position + Vector3.UP * 2.6, me.tr(what), Color("#ff8a5c"))


## The wind-up is over (character._finish_attack): what the technique does. blow = its damage. True if it hit.
func finish(id: String, target: Node3D, blow: float) -> bool:
	var m: Dictionary = Combat.cfg().npc.moves[id]
	if _spared(target):
		return false
	match id:
		"lunge":
			var to: Vector3 = me._flat(target.global_position - me.global_position)
			_dash = to.normalized() * float(m.speed)
			_dash_left = clampf((to.length() + 0.6) / float(m.speed), 0.15, 0.6)
			_dash_hits = blow
			dash_at = target
			return false
		"whirl", "quake":
			var got := false
			for o: Node3D in _foes(target):
				if me._flat(o.global_position - me.global_position).length() > float(m.radius) or absf(o.global_position.y - me.global_position.y) > 1.1:
					continue  # (in the air, a jump clears it)
				if id == "whirl" and not me.Reach.hand(me, me.global_position, o.global_position):
					continue
				if id == "quake" and o.has_method("is_on_floor") and not o.is_on_floor():
					continue
				if _hurt(o, blow, 9.0):
					got = true
					if m.get("floors", false) and o.has_method("knock_down"):
						o.knock_down()
			if id == "quake" and Combat.rank_index(me.power) >= 4:  # (a master's: things feel it too)
				me.Force.blast(me.global_position + Vector3.UP * 0.5, float(m.radius), 60000.0, 0.0, str(me.name), me, Callable(), "ram", [me])
			if id == "quake":
				preload("res://src/view/cannonball.gd").puff(me.get_parent(), me.global_position + Vector3.UP * 0.2, Vector3.UP * 3.0, Color(0.55, 0.48, 0.38, 0.8), 1.0)
				preload("res://src/view/sfx.gd").play(me, "splinter", 2.0, 0.6)
			return got
		"dust":
			if me._flat(target.global_position - me.global_position).length() > float(m.to) + 0.5 or target.get("blocking") == true or not me.Reach.hand(me, me.global_position, target.global_position):
				return false  # (a raised guard covers your eyes)
			preload("res://src/view/cannonball.gd").puff(me.get_parent(), target.global_position + Vector3.UP * 1.5, Vector3.UP, Color(0.6, 0.52, 0.4, 0.8), 0.6)
			if target.has_method("thrown_off"):
				if target.health.invulnerable:
					return false
				target.thrown_off(float(m.stun))
			else:
				target._stagger_left = maxf(float(target._stagger_left), float(m.stun))
			return true
	return false


func _foes(target: Node3D) -> Array:
	var out: Array = [target]
	for o: Node3D in me.neighbours(5.0):
		if o != me and o != target and not o.out_of_it() and (o.foe == me or o.following and target == me._player()):
			out.append(o)
	return out


## They have given in, and this one doesn't strike people on their knees.
func _spared(o: Node3D) -> bool:
	return o.has_method("out_of_it") and o.out_of_it() and not (o.given_up and me._no_quarter(o))


func _hurt(o: Node3D, blow: float, push: float) -> bool:
	if _spared(o):
		return false
	if o == me._player():
		return o.take_hit(int(round(blow)), me.global_position, push, me, true)
	return o.take_hit(maxi(1, int(round(blow * me.Order.fight_factor(me.power, o.power)))), me.global_position, push, str(me.name), true)


func _dashing(target: Node3D, delta: float) -> Vector3:
	_dash_left -= delta
	if _dash_hits > 0.0 and me._flat(target.global_position - me.global_position).length() < 1.5 and me.Reach.hand(me, me.global_position, target.global_position):
		_hurt(target, _dash_hits, 7.0)
		_dash_hits = 0.0
		_dash_left = minf(_dash_left, 0.05)
	return Vector3.ZERO if bad(me.global_position + _dash.normalized() * 0.8) else _dash


# ---------------------------------------------------------------- knives and grenades out of the bag

var _throw_wait := 3.0
var _throwing := ""


## Something to throw, room to throw it, nobody of theirs in the way or too near where it goes off. Somebody new to this is spared.
func _throws(target: Node3D, d: float, dir: Vector3) -> bool:
	var c: Dictionary = Bag.cfg().throw
	_throw_wait = 1.0
	if d < float(c.from) or d > float(c.to) or me.sparring or me._cooldown_left > 0.4 or guard_left > 0.0 or me.swimming or me.on_a_deck() or ease_for(target) > 1.0:
		return false
	Bag.open(me)
	var id := ""
	if Bag.count(me, "grenade") > 0 and d > float(c.apart) and not me.neighbours(4.0).any(func(o: Node3D) -> bool: return o.global_position.distance_to(target.global_position) < float(c.apart) and o.faction == me.faction) and me.get_tree().get_nodes_in_group("npc").all(func(o: Node3D) -> bool: return o == target or o == me or o.foe != target or o.global_position.distance_to(target.global_position) > float(c.apart)):
		id = "grenade"
	elif Bag.count(me, "throwing_knife") > 0:
		id = "throwing_knife"
	if id == "" or _roll.randf() > float(c.chance) or friend_between(target) or not me._clear_shot(target) or not claim(target):
		return false
	_throw_wait = float(c.wait) * _roll.randf_range(0.8, 1.4)
	_throwing = id
	me._swing_at = target
	me._attack_kind = "throw"
	me._windup_left = float(c.tell)
	left_in_chain = 0
	turn(dir, 1.0)
	me._begin_blow("overhandthrow" if id == "grenade" else "knife_throw", float(c.tell), true)
	return true


func throw_now(target: Node3D) -> void:
	if not Bag.use(me, _throwing):
		return
	var c: Dictionary = Bag.cfg().throw
	var it: Dictionary = Bag.items(me).items[_throwing].duplicate()
	it.damage = float(it.damage) * float(c.blast_damage if it.has("blast") else c.knife_damage)
	var from: Vector3 = me.global_position + Vector3.UP * 1.55
	var to: Vector3 = target.global_position + Vector3.UP * (0.2 if it.has("blast") else 1.1)
	to += me._flat(target.velocity) * (from.distance_to(to) / float(it.speed)) * 0.7 if "velocity" in target else Vector3.ZERO
	var thing: Node3D = load("res://src/view/player/thrown.gd").new()
	me.get_parent().add_child(thing)
	thing.fly(me, _throwing, it, from, to)


# ---------------------------------------------------------------- pistols

## Keeps their range, looks for a clear line (not through a friend), loads behind something. INF = nothing left but fists.
func _gunplay(target: Node3D, d: float, dir: Vector3, speed: float) -> Vector3:
	var gun: Dictionary = Combat.npc_gun(me.weapon)
	Bag.open(me)
	if Bag.count(me, "shot") <= 0:  # (nothing left to load: steel out of the bag, else the butt)
		return Vector3.ZERO if Bag.rearm(me) else Vector3.INF
	if me._gun_wait > 0.0:
		if d < 2.2 and me._gun_wait > 1.0:
			return Vector3.INF
		if _look_left <= 0.0:
			_look_left = 0.8
			_step = -dir * speed * 0.7 if d < float(how.keep) else Vector3.ZERO
			if me._clear_shot(target):  # somewhere they can't be got at while they load
				for i in 8:
					var a := TAU * i / 8.0
					var at := me.global_position + Vector3(cos(a), 0.0, sin(a)) * 3.2
					if (at - target.global_position).length() < d - 0.8 or bad(at) or bad((at + me.global_position) * 0.5):
						continue
					if not me._clear_line(at, target.global_position):
						_step = me._flat(at - me.global_position).normalized() * speed * 0.95
						break
			_step = _tread(_step, dir)
		return _step
	if d < float(gun.min):
		return _tread(-dir * speed * 0.8, dir) if d > 1.9 else Vector3.INF
	if d <= float(gun.range):
		var line: bool = me._clear_shot(target)
		if line and not friend_between(target):
			if me._cooldown_left == 0.0:
				me.aim_at(target)
			return Vector3.ZERO
		if _look_left <= 0.0:  # step aside until there is one
			_look_left = 0.5
			var across := Vector3(-dir.z, 0.0, dir.x)
			for s: float in [_side, -_side]:
				var at := me.global_position + across * s * 2.0
				if not bad(at) and me._clear_line(at, target.global_position):
					_side = s
					break
			_step = _tread(across * _side * speed * 0.8, dir)
		return _step
	return me._toward(target.global_position) * speed
