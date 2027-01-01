extends RefCounted
## Going unseen (ADR-012; rules: src/sim/stealth.gd). One for the player (`player.stealth`): crouching, how well each person near
## makes you out, who is suspicious and where they look, and what you can do from behind: lift a purse, tie and gag
## somebody (a blade kills: law 11, nobody is "knocked out"), carry them off, open a chest that isn't yours, take from a counter. Looks at people five times a second, in turns, and
## casts a ray only for those who face you and are near enough to make anything out.

const Stealth := preload("res://src/sim/stealth.gd")
const Sfx := preload("res://src/view/sfx.gd")
const Traits := preload("res://src/sim/traits.gd")
const Reach := preload("res://src/view/reach.gd")
const NEAR := 30.0
const HAND := 1.55  ## metres from which you reach a purse or a neck
const SEARCH_SECONDS := 13.0
const OUT_SECONDS := 7.0  ## to leave a house once you are told to

var me: CharacterBody3D
var crouched := false
var carrying: Node3D = null
var minds := {}  ## person -> {a: how sure (0..1), sees: 0..1 now, at: where you were last made out, mode: "" | look | search, left: seconds}
var seen_best := 0.0  ## by whoever makes you out best (the eye on the screen)
var light := 1.0
var practice := 0  ## purses lifted and people tied up so far (saved)
var wrong := ""  ## what you are at that nobody should see: "" | house | fort | hands | body
var hands_left := 0.0  ## seconds during which what your hands did counts as wrong
var told_out := -1.0  ## seconds left to leave the house
var _look := 0.0
var _slow := 0.0
var _cover := 0.0
var _ground := "dirt"
var tricks: RefCounted  ## hiding, luring, marking, dropping on people, disguise, bells (tricks.gd)
var _night := 0.0
var _names := {}  ## who has been robbed or relieved today -> day


func _init(player: CharacterBody3D) -> void:
	me = player
	tricks = load("res://src/view/tricks.gd").new(self)


func _world() -> Node:
	return me.get_node("/root/World")


func _gen() -> Node:
	return me.get_tree().get_first_node_in_group("world_gen")


# ---------------------------------------------------------------- every physics step

func tick(delta: float) -> void:
	if Input.is_action_just_pressed("crouch") and me._boat == null and not me.swimming and me.evade.kind != "slide":
		crouched = not crouched
	if crouched and tricks.inside == null and (me.swimming or me._boat != null or Input.is_action_pressed("sprint") or not me.is_on_floor() and me._air > 0.3 or me.is_busy()):
		crouched = false
	hands_left = maxf(hands_left - delta, 0.0)
	tricks.tick(delta)
	_carry_body()
	_look -= delta
	if _look <= 0.0:
		_look = 0.2
		_people(0.2)
		tricks.slow(0.2)
	_slow -= delta
	if _slow <= 0.0:
		_slow = 0.6
		_surroundings()


func speed_mult() -> float:
	return (0.62 if carrying else 1.0) * (0.42 if crouched else 1.0)


## Where you are, how light it is there and what covers you: that changes slowly.
func _surroundings() -> void:
	var gen := _gen()
	if gen == null or gen.get("terrain") == null or gen.terrain.terrain == null:
		light = 1.0
		_cover = 0.0
		return
	var sky: Node = gen.get("sky")
	var at := me.global_position
	var lamp := INF
	var night: float = sky.night if sky else 0.0
	_night = night
	tricks.relight()
	if night > 0.2:
		for l: Node3D in me.get_tree().get_nodes_in_group("lamp"):
			lamp = minf(lamp, l.global_position.distance_to(at)) if l.is_visible_in_tree() else lamp
	light = Stealth.light(night, lamp, me.indoors != null, float(sky.rain_now) if sky else 0.0)
	_ground = me.get_node("/root/Music").scape.ground_under(me, gen)
	_cover = tricks.cover(gen, _ground)
	wrong = _what_wrong(gen)
	if wrong == "house":
		if told_out > 0.0:
			told_out -= 0.6
			if told_out <= 0.0:
				_throw_out()
	else:
		told_out = -1.0


func _what_wrong(gen: Node) -> String:
	if carrying:
		return "body"
	if hands_left > 0.0:
		return "hands"
	if me.indoors != null and str(me.indoors.name) != me.home and not household(me.indoors).is_empty():
		return "house"
	if "navy" in me.member_of:
		return ""
	var i: int = gen.island_index(gen.island_on(me.global_position)) if gen.island_on(me.global_position) != "" else -1
	if i >= 0:
		for s: Dictionary in gen.world.islands[i].get("sites", []):
			if s.kind != "shipyard" and Vector2(s.pos[0], s.pos[1]).distance_to(Vector2(me.global_position.x, me.global_position.z)) < float(s.get("radius", 30.0)) * 0.75:
				return "fort"
	return "hunted" if tricks.hunted > 0.0 else ""


## Who lives in a house: those whose bed is there.
func household(house: Node3D) -> Array:
	return me.get_tree().get_nodes_in_group("npc").filter(func(n: Node3D) -> bool:
		return n._stats.has("home") and Vector2(n._stats.home[0] - house.global_position.x, n._stats.home[1] - house.global_position.z).length() < 9.0)


# ---------------------------------------------------------------- eyes

## How much of you this one gets right now, 0..1.
func seen_by(n: Node3D) -> float:
	if n.knocked_out or n.doing == "sleep" and n.action == "idle":
		return 0.0
	if n.has_meta("blind_until") and float(n.get_meta("blind_until")) > float(n.get_node("/root/World").clock.minutes):
		return 0.0  # (you talked them into looking the other way: deeds.gd)
	var to: Vector3 = me.global_position - n.global_position
	var d := to.length()
	if d > NEAR:
		return 0.0
	to.y = 0.0
	var ahead: float = (-n.global_basis.z).dot(to.normalized()) if d > 0.3 else 1.0
	if n.attention.left > 0.0 and n.attention.at != null and is_instance_valid(n.attention.at):  # (eyes go before the body)
		ahead = maxf(ahead, n.global_position.direction_to(n.attention.at.global_position).dot(to.normalized()) - 0.1)
	var s := Stealth.sight(d, ahead, light, crouched, _cover, Vector2(me.velocity.x, me.velocity.z).length())
	s *= tricks.veil(n, d)
	if s <= 0.03:
		return 0.0
	return s if Reach.clear(n, n.global_position + Vector3.UP * 1.6, me.global_position + Vector3.UP * (0.75 if crouched else 1.3)) else 0.0


func _people(delta: float) -> void:
	seen_best = 0.0
	for k: Variant in minds.keys():
		if not is_instance_valid(k) or k.knocked_out:  # (whoever lies there looks for nobody)
			minds.erase(k)
	var caught_by: Node3D = null
	for n: Node3D in me.get_tree().get_nodes_in_group("npc"):
		if not n.is_physics_processing() or n == carrying or n.global_position.distance_squared_to(me.global_position) > NEAR * NEAR:
			continue
		if not crouched and wrong == "" and not minds.has(n):
			continue  # (an honest walk through town costs nothing)
		var s := seen_by(n)
		seen_best = maxf(seen_best, s)
		if s > 0.2 and wrong == "house" and me.indoors and _thefts():
			_thefts().saw(str(me.indoors.name), n)
		if n.id in me.crew or n.following or n.action in ["attack_player", "fight_foe", "warn"]:
			minds.erase(n)
			continue
		if (wrong == "" or wrong == "hunted" and n.role != "soldier") and not minds.has(n) or n.has_meta("hurry"):
			continue
		var m: Dictionary = minds.get(n, fresh(me.global_position))
		m.sees = s
		var was: float = m.a
		m.a = Stealth.alert(m.a, s if wrong != "" else 0.0, delta, n.role == "soldier")
		if s > 0.03:
			m.at = me.global_position
			m.lured = false
		minds[n] = m
		_mind(n, m, was, delta)
		if m.a >= 1.0 and wrong != "" and caught_by == null:
			caught_by = n
		if m.a <= 0.0 and m.mode == "":
			minds.erase(n)
	if caught_by:
		caught(caught_by)


static func fresh(at: Vector3) -> Dictionary:
	return {"a": 0.0, "sees": 0.0, "at": at, "mode": "", "left": 0.0}


## What goes on in somebody who isn't sure yet: a look, then they come and see, then they let it be.
func _mind(n: Node3D, m: Dictionary, was: float, delta: float) -> void:
	if m.a >= 0.3 and was < 0.3:
		m.mode = "look"
		n.attention.look(m.at + Vector3.UP, 2.5)
		n.face_towards(m.at)
		say(n, "hm")
	if m.a >= 0.62 and m.mode != "search":
		m.mode = "search"
		m.left = SEARCH_SECONDS
		say(n, "who")
	match str(m.mode):
		"search":
			n.set_meta("search", m.at)
			if n.global_position.distance_to(m.at) < 2.2 or m.sees > 0.03:
				m.left -= delta
				if m.sees <= 0.03 and _look_further(n, m):
					return
				if m.sees <= 0.03:
					n.face_towards(n.global_position + Vector3(sin(m.left * 1.1), 0, cos(m.left * 1.1)))
			else:
				m.left -= delta * 0.4
			if m.left <= 0.0:
				m.mode = ""
				m.a = 0.0
				n.remove_meta("search")
				say(n, "nothing")
		"look":
			if m.a < 0.12:
				m.mode = ""


## They don't stand on one spot: every few seconds to the next place somebody could be, hiding places first (and into the hay goes
## a hand, or a bayonet). True = you were in it.
func _look_further(n: Node3D, m: Dictionary) -> bool:
	var turn := int((SEARCH_SECONDS - float(m.left)) / 3.5)
	if m.get("lured", false) or turn == int(m.get("turn", 0)):
		return false
	m.turn = turn
	m["from"] = m.get("from", m.at)
	var been: Array = m.get("been", [])
	for h: Node3D in me.get_tree().get_nodes_in_group("hideout"):
		var d := h.global_position.distance_to(n.global_position)
		if d < 2.6 and not h in been:
			been.append(h)
			m.been = been
			n._rig.gesture("work_mid") if n._rig else null
			if tricks.inside == h and (m.get("saw_in") == h or posmod(hash([str(n.name), int(m.left)]), 100) < (55 if n.role == "soldier" else 25)):
				tricks.come_out()
				m.a = 1.0
				say(n, "found")
				return true
		elif d < 15.0 and not h in been and h.global_position.distance_to(m["from"]) < 18.0:
			m.at = h.global_position
			return false
	var g := _gen()
	var a := float(posmod(hash([str(n.name), turn]), 628)) / 100.0
	var p: Vector3 = m["from"] + Vector3(cos(a), 0, sin(a)) * (4.0 + 1.5 * turn)
	if g and not n._is_blocked_shared(Vector2(p.x, p.z)):
		m.at = p
	return false


static func words() -> Dictionary:
	return preload("res://src/sim/data.gd").shared("res://data/stealth.json")


static var _spoke := -100000
static func say(n: Node3D, what: String) -> void:
	if Time.get_ticks_msec() - _spoke < 900:
		return
	_spoke = Time.get_ticks_msec()
	var lines: Array = words()[what]
	n.say_line(str(lines[randi() % lines.size()]), 3.0, false)


# ---------------------------------------------------------------- ears

## Something of yours was heard at `at`: those within `reach` who don't see you turn that way; who has reason to, comes to look.
func heard(at: Vector3, reach: float, odd := false) -> void:
	if reach <= 0.0:
		return
	var late: bool = light < 0.4
	for n: Node3D in me.get_tree().get_nodes_in_group("npc"):
		var d := n.global_position.distance_to(at)
		if d > reach or not n.is_physics_processing() or n.knocked_out or n == carrying or n.id in me.crew or n.following or n.action != "idle":
			continue
		if n.doing == "sleep" and d > reach * 0.4:
			continue
		if not odd and wrong == "" and not (crouched or late and n.role == "soldier"):
			continue
		var m: Dictionary = minds.get(n, {"a": 0.0, "sees": 0.0, "at": at, "mode": "", "left": 0.0})
		if m.sees > 0.03:
			continue
		m.at = at
		var was: float = m.a
		m.a = minf(maxf(m.a, 0.0) + (0.65 if odd else 0.16) * (1.0 - 0.5 * d / reach), 0.9)
		minds[n] = m
		_mind(n, m, was, 0.0)


## (soundscape.gd, at each of your steps)
func step(speed: float, ground: String) -> void:
	var sky: Node = _gen().get("sky") if _gen() else null
	heard(me.global_position, Stealth.noise(speed, crouched, ground, float(sky.rain_now) if sky else 0.0, int(me.stats.get("agility", 0))))


# ---------------------------------------------------------------- caught

## They are sure. What follows depends on what you were at, on who they are, and on whether they could tell who you are.
func caught(n: Node3D) -> void:
	var at := wrong
	minds.erase(n)
	n.remove_meta("search")
	var known: bool = seen_by(n) >= Stealth.KNOWN
	if at == "house" and told_out < 0.0:
		told_out = OUT_SECONDS
		say(n, "out")
		n.face_towards(me.global_position)
		return
	if at == "house":
		return  # (they are waiting for you to go)
	say(n, "thief" if at == "hands" else ("fort" if at in ["fort", "hunted"] else "body"))
	if at == "hunted":
		tricks.seen_doing_it(n)
		return
	if known:
		_blame(n, {"hands": -12.0, "fort": -8.0, "body": -15.0}.get(at, -8.0), {"hands": "stole_from_us", "fort": "trespass", "body": "saw_crime"}.get(at, "trespass"))
	hands_left = 0.0
	raise(n, me.global_position)
	tricks.seen_doing_it(n)


## The household has had enough: you were told to go.
func _thefts() -> RefCounted:
	var land: Node = _gen().get_node_or_null("Land") if _gen() else null
	return land.thefts if land else null


## Those who have you in plain view this moment.
func watchers() -> Array:
	return me.get_tree().get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.is_physics_processing() and n != carrying and not n.id in me.crew and seen_by(n) > 0.2)


func _throw_out() -> void:
	told_out = -1.0
	for n: Node3D in household(me.indoors) if me.indoors else []:
		if n.is_physics_processing() and not n.knocked_out and seen_by(n) > 0.0:
			say(n, "thief")
			_blame(n, -5.0, "trespass")
			raise(n, me.global_position)
			return


func _blame(n: Node3D, much: float, event: String) -> void:
	n.memory.remember(event, "player", much * 2.0)
	var law: String = me.get_node("/root/Errands").law_of(n.island)
	if law != "":
		me.change_reputation(law, much)


## A shout: soldiers who hear it come to where you were; others look.
func raise(n: Node3D, at: Vector3) -> void:
	for o: Node3D in me.get_tree().get_nodes_in_group("npc"):
		if o == n or o.knocked_out or not o.is_physics_processing() or o.action != "idle" or o.global_position.distance_to(n.global_position) > 38.0:
			continue
		if o.role == "soldier":
			minds[o] = {"a": 0.7, "sees": 0.0, "at": at, "mode": "search", "left": SEARCH_SECONDS * 1.6}
			o.set_meta("search", at)
		else:
			o.attention.look(at + Vector3.UP, 3.0)


# ---------------------------------------------------------------- what you do from behind

## Whoever stands with their back to you within reach and has no idea, or null.
func mark() -> Node3D:
	if not crouched or carrying:
		return null
	var best: Node3D = null
	for n: Node3D in me.get_tree().get_nodes_in_group("npc"):
		var d := n.global_position.distance_to(me.global_position)
		if d > HAND + 0.4 or n.out_of_it() or not n.is_physics_processing() or n.aboard or n.action in ["attack_player", "warn"] or (best and d > best.global_position.distance_to(me.global_position)):
			continue
		if tricks.inside == null and (-me._model.global_basis.z).dot(me.global_position.direction_to(n.global_position)) < 0.3 or float(minds.get(n, {}).get("a", 0.0)) > 0.6 or seen_by(n) > 0.0:
			continue
		if tricks.inside == null and not Reach.hand(me, me.global_position, n.global_position):
			continue  # (a wall that hides you from them also keeps your hand from them)
		best = n
	return best


func prompt() -> String:
	if carrying:
		return me.tr("Put them down")
	var n := mark()
	if n and tricks.inside == null:
		var does := me.tr("kill, quietly") if me.held().get("kind") == "weapon" else me.tr("tie and gag them")
		return me.tr("Lift the purse  (attack: %s)") % does if not _done(n) else me.tr("Attack: %s") % does
	if crouched and tricks.inside == null and counter():
		return me.tr("Take something from the counter")
	var thing: Array = tricks.at_hand()
	return str(thing[0]) if not thing.is_empty() else ""


## E. True = it was for this.
func use() -> bool:
	if carrying:
		put_down()
		return true
	var n := mark()
	if n and not _done(n) and tricks.inside == null:
		purse(n)
		return true
	var c := counter() if crouched else null
	if c and tricks.inside == null:
		take_from(c)
		return true
	var thing: Array = tricks.at_hand()
	if not thing.is_empty():
		thing[1].call()
		return true
	return false


func _done(who: Variant) -> bool:
	return int(_names.get(who.id if who is Node else who, -1)) == _world().clock.day()


func purse(n: Node3D, roll := -1.0) -> int:
	_names[n.id] = _world().clock.day()
	hands_left = 1.2
	wrong = "hands"
	if me._rig:
		me._rig.upper("bag", 0.0)
	var busy: bool = n.pastime.kind == "chat" or n.pastime.at_work or n.pastime.seated
	if not Stealth.unfelt(n.traits, busy, int(me.stats.get("agility", 0)), practice, randf() if roll < 0.0 else roll):
		n.face_towards(me.global_position)
		caught(n)
		return 0
	preload("res://src/view/chests.gd").pocket(n)
	var got := int(n.coins * randf_range(0.5, 1.0))
	n.coins -= got
	me.coins += got
	practice += 1
	if _thefts():
		_thefts().note("purse", n.global_position, got, [n], watchers())
	me.gain_xp("sneak")
	me.get_node("/root/SaveGame").say(me.tr("You lifted %d coins.") % got if got > 0 else me.tr("The purse is empty."))
	return got


## The attack button, from behind and unseen: an arm round the neck. False = not here (then it is an ordinary blow).
func takedown() -> bool:
	var n := mark()
	if n:
		var other: Node3D = null  # a second one right beside, as unaware: both, once you have the knack
		if practice >= 12:
			for o: Node3D in me.get_tree().get_nodes_in_group("npc"):
				if o != n and o.global_position.distance_to(n.global_position) < 1.7 and Reach.hand(me, me.global_position, o.global_position) and not o.knocked_out and o.is_physics_processing() and not o.aboard and not o.id in me.crew and seen_by(o) <= 0.0:
					other = o
		down(n, false)
		if other and other.is_physics_processing():
			down(other, false)
		return true
	n = tricks.below()
	if n:
		tricks.drop_on(n)
		return true
	return false


## Without having seen who it was: a hand over the mouth, their own belt round the wrists, a rag to bite on. Awake, unhurt, and quiet
## till somebody finds them. A blade in your hand kills. From above without a blade it is your weight that hits them first.
func down(n: Node3D, from_above: bool) -> void:
	hands_left = 1.6
	wrong = "hands"
	if me._rig:
		me._rig.once("grab" if me._rig.body.Has("grab") else "Block_Hit", 0.7)
	var blade: bool = me.held().get("kind") == "weapon"
	if float(n.power) > float(me.power()) * (3.4 if from_above or blade else 2.2):  # too strong to hold
		n.face_towards(me.global_position)
		n.take_hit(maxi(int(n.health.maximum * 0.2), 1), me.global_position, 1.0, "player")
		heard(n.global_position, 14.0, true)
		return
	practice += 1
	me.gain_xp("sneak", 2.0)
	heard(n.global_position, 5.0 if from_above else 3.2, true)
	if blade:
		n.kill("player")
	else:
		if from_above:
			n.health.take_damage(int(n.health.maximum * 0.25))
		if n.health.current <= 0:
			n.kill("player")
		else:
			n.Mortal.bind(n)  # (they never saw who)
			if me._rig:
				me._rig.then("grab" if me._rig.body.Has("grab") else "Block_Hit", "", 0.6)
	if tricks.inside:
		_stow(n, tricks.inside.global_position)


func pick_up(n: Node3D) -> void:
	carrying = n
	me.get_node("/root/Errands").bodies.lift(n)
	if not n.dead:
		n.set_meta("in_your_hands", true)
	n._model.basis = Basis.IDENTITY
	crouched = false
	n.velocity = Vector3.ZERO
	if n._rig:  # (limp at once, not still falling on your shoulder)
		n._rig.once("Death_A", 0.06)


func put_down() -> void:
	if is_instance_valid(carrying):
		var down_: Vector3 = me.global_position - me._model.global_basis.z * 0.9 + Vector3.UP * 0.2
		var space := me.get_world_3d().direct_space_state
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(me.global_position + Vector3.UP * 0.8, down_ + Vector3.UP * 0.5, 1)).is_empty():
			down_ = me.global_position + Vector3.UP * 0.1  # (a wall before you: at your feet)
		_lay(carrying, down_)
		var hay: Node3D = tricks.hideout(2.6)
		if hay:
			_stow(carrying, hay.global_position)
		elif tricks.covers_body(down_):
			carrying.set_meta("stowed", true)
			me.get_node("/root/SaveGame").say(me.tr("Nobody will find them here in a hurry."))
		if not carrying.has_meta("stowed"):
			me.get_node("/root/Errands").bodies.let_fall(carrying)
	carrying = null


## Out of sight under the hay.
func _stow(n: Node3D, at: Vector3) -> void:
	n.set_meta("stowed", true)
	_lay(n, at + Vector3.UP * 0.1, func() -> void:
		if is_instance_valid(n) and n.has_meta("stowed"):
			n.visible = false)  # (the hay closes over them)


## Let down off the shoulder, or into the hay: half a second, not a blink.
func _lay(n: Node3D, to: Vector3, then := Callable()) -> void:
	if DisplayServer.get_name() == "headless":
		n.global_position = to
		if then.is_valid():
			then.call()
		return
	var t := n.create_tween()
	t.tween_property(n, "global_position", to, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if then.is_valid():
		t.tween_callback(then)


## Somebody lying there was found by one who didn't see it happen: they shout, and those near look about.
func body_found(by: Node3D, body: Node3D) -> void:
	if body.has_meta("told") or by.global_position.distance_to(me.global_position) > 90.0:
		return
	body.set_meta("told", true)
	say(by, "body")
	raise(by, body.global_position)


func _carry_body() -> void:
	if carrying == null:
		return
	if not is_instance_valid(carrying) or not carrying.knocked_out or carrying.gone or me.swimming or me._boat != null:
		put_down()
		return
	carrying.global_position = me.global_position + Vector3.UP * 1.05 - me._model.global_basis.z * 0.12
	carrying.rotation.y = me._model.global_rotation.y + PI / 2.0
	carrying.velocity = Vector3.ZERO


## A chest that isn't yours: what the household keeps at home (src/view/chests.gd).
func chest(c: Node3D) -> int:
	hands_left = 1.5
	wrong = "hands"
	var house: String = c.get_meta("house")
	var home := household(c.get_parent() as Node3D)
	var gen := _gen()
	if gen == null:
		return 0
	gen.Chests.look(gen, c.get_parent(), home)
	var got: int = gen.Chests.empty(gen, c.get_parent())
	me.coins += got
	if _thefts():  # (they find out when they are next at it: thefts.gd)
		_thefts().note("chest", c.global_position, got, home, watchers(), house)
	practice += 1
	Sfx.play(c, "door_open", -4.0, 1.3)
	heard(c.global_position, 5.0, true)
	if got > 0:
		me.gain_xp("sneak", 2.0)
	me.get_node("/root/SaveGame").say(me.tr("You took %d coins from the chest.") % got if got > 0 else me.tr("There is nothing in it."))
	return got


## A market counter within reach.
func counter() -> Node3D:
	for s: Node3D in me.get_tree().get_nodes_in_group("prop"):
		if str(s.name).contains("Stall") and s.is_inside_tree() and s.global_position.distance_to(me.global_position) < 3.0:
			return s if not int(_names.get(str(s.name), -1)) == _world().clock.day() else null
	return null


## Something small off the counter, out of the island's own stores.
func take_from(c: Node3D) -> String:
	hands_left = 1.2
	wrong = "hands"
	_names[str(c.name)] = _world().clock.day()
	var errands: Node = me.get_node("/root/Errands")
	var gen := _gen()
	var region: Dictionary = errands._region_named(gen.island_on(c.global_position)) if gen else {}
	var what: String = ["fish", "meal", "bandage", "knife"][posmod(hash([str(c.name), _world().clock.day()]), 4)]
	if c.has_meta("trader"):  # a trader's bench: one of the very things on it
		what = gen.get_node("TradePosts").steal(str(c.get_meta("trader")), hash([str(c.name), _world().clock.day()]))
		if what == "":
			me.get_node("/root/SaveGame").say(me.tr("Nothing small enough lies on it."))
			return ""
	else:
		var first := what
		what = ""
		for k in 4:  # (the first of them there is any of)
			var id: String = ["fish", "meal", "bandage", "knife"][(["fish", "meal", "bandage", "knife"].find(first) + k) % 4]
			var m: Array = errands.Shop.matter(errands.items, id)
			if what == "" and errands.Books.draw_all(region, str(m[0]), float(m[1])):
				what = id
		if what == "":
			me.get_node("/root/SaveGame").say(me.tr("Nothing left on it."))
			return ""
	me.bag[what] = int(me.bag.get(what, 0)) + (int(errands.items.items[what].get("pack", 1)) if c.has_meta("trader") else 1)
	var it: Dictionary = errands.items.items[what]
	var keeper: Array = me.get_tree().get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.role == "trader" and not n.dead and n.global_position.distance_to(c.global_position) < 14.0)
	if _thefts() and not keeper.is_empty():
		_thefts().note("counter", c.global_position, 60, keeper.slice(0, 1), watchers())
	practice += 1
	me.gain_xp("sneak")
	me.get_node("/root/SaveGame").say(me.tr("You slipped away with: %s.") % me.tr(it.name))
	return what


func save_state() -> Dictionary:
	return {"practice": practice, "pebbles": tricks.pebbles, "uniform": false, "disguise": tricks.disguise}


func load_state(d: Variant) -> void:
	practice = int(d.practice) if d is Dictionary and (d.get("practice") is float or d.get("practice") is int) else 0
	minds.clear()
	carrying = null
	crouched = false
	tricks = load("res://src/view/tricks.gd").new(self)
	tricks.pebbles = clampi(int(d.pebbles), 0, 5) if d is Dictionary and (d.get("pebbles") is float or d.get("pebbles") is int) else 0
	if d is Dictionary and d.get("uniform") == true and not tricks.uniform:  # (an older save: it was no thing yet)
		me.bag[tricks.UNIFORM] = 1
	if tricks.uniform and d.get("disguise") == "navy":
		tricks.wear_uniform.call_deferred()
