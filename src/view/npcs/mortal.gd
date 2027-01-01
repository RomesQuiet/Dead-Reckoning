extends RefCounted
## Life and death of one person (law 11, ADR-023). Health 0 = dead, at once, by whoever or whatever: die(). Before that most people
## give in: give_up() (kneeling, weapon on the ground, no target any more), and may be let go, robbed, bound or led away. bind() = tied
## and gagged: awake, helpless, loose after some hours or when a friend finds them. Wounds heal with time, sleep and food: mend().
## Rules and words: src/sim/mercy.gd. Bodies, finders and graves: src/view/bodies.gd. Static; `n` is always a character (character.gd).

const Mercy := preload("res://src/sim/mercy.gd")
const Traits := preload("res://src/sim/traits.gd")
const Combat := preload("res://src/sim/combat.gd")
const Progression := preload("res://src/sim/progression.gd")
const Factions := preload("res://src/sim/factions.gd")
const Sfx := preload("res://src/view/sfx.gd")
const Drops := preload("res://src/view/drops.gd")
const Happenings := preload("res://src/view/happenings.gd")
const Living := preload("res://src/sim/living.gd")
const NOBODY := ["sea", "fall", "cannon", "someone", "hunger"]  ## what does harm and can't be given in to


static func _me(n: Node) -> Node3D:
	return n.get_tree().get_first_node_in_group("player") as Node3D


static func _gen(n: Node) -> Node:
	return n.get_tree().get_first_node_in_group("world_gen")


static func _errands(n: Node) -> Node:
	return n.get_node("/root/Errands")


static func _now(n: Node) -> float:
	return float(n.get_node("/root/World").clock.minutes)


static func _say(n: Node3D, kind: String, seconds := 4.0) -> void:
	n.say_line(n.tr(Mercy.line(kind, str(n.name) + kind)), seconds, false)


# ---------------------------------------------------------------- giving in

## Who struck them: you, or the person of that name or id (null: a stone out of nowhere, a cannonball, the sea).
static func whose(n: Node3D, attacker: String) -> Node3D:
	if attacker == "player":
		return _me(n)
	if attacker in NOBODY:
		return null
	var by: Node = n.get_parent().get_node_or_null(NodePath(attacker)) if attacker != "" and not attacker.contains("/") and n.get_parent() else null
	if by is Node3D:
		return by
	return n.foe if is_instance_valid(n.foe) else null


## What Mercy needs to know about this moment.
static func facts(n: Node3D, by: Node3D) -> Dictionary:
	var me := _me(n)
	var kind := "civil"
	var why := str(n.get_meta("wants", {}).get("why", ""))
	if me and (n.id in me.crew or n.following):
		kind = "mate"
	elif n.has_meta("captain") or n.role in ["captain", "officer"]:
		kind = "captain"
	elif why in ["bounty", "hired"]:
		kind = "hunter"
	elif n.role in ["soldier", "pirate"]:
		kind = n.role
	elif n.has_meta("deckhand") or n.role in ["thug", "brute"]:
		kind = "thug"
	elif by != null and by.has_meta("pirate_of"):
		kind = "raided"
	var friends := 0
	var foes := 1
	for o: Node3D in n.neighbours(4.0):
		if o.out_of_it() or not o.action in ["attack_player", "fight_foe", "block"]:
			continue
		if o.foe == n or by == me and (o.id in me.crew or o.following):
			foes += 1
		elif o.faction == n.faction and by != null and (o.foe == by or by == me and o.action == "attack_player"):
			friends += 1
	var theirs := 1.0
	if by != null:
		theirs = float(by.power()) if by.has_method("power") else float(by.get("power") if by.get("power") != null else 1.0)
	var f := {"traits": n.traits, "kind": kind, "friends": friends, "foes": foes, "ratio": theirs / maxf(float(n.power), 0.1), "key": str(n.name)}
	if n._stats.has("yields"):
		f.fixed = float(n._stats.yields)
	return f


## They took a blow and live: do they run, give in, or go on?
static func after_blow(n: Node3D, attacker: String) -> void:
	if n.out_of_it() or n.sparring or n.health.current <= 0 or n.swimming:
		return
	var by := whose(n, attacker)
	if by == null:
		return
	var life := float(n.health.current) / float(n.health.maximum)
	var f := facts(n, by)
	if not Mercy.gives_in(life, f):
		return
	var nerve := Traits.of(n.traits, "bravery") + 0.25 * Traits.of(n.traits, "pride")
	if f.kind == "mate" and by != _me(n) and not n.has_meta("ran") and not n.on_a_deck():  # one of yours: back to you, out of it for a while
		n.set_meta("ran", true)
		n.foe = null
		n.shout("fight_flee")
		n.scare(by, 6.0)
		return
	if nerve < 0.48 and life > 0.1 and n.action != "flee" and not n.has_meta("ran") and not f.has("fixed") and not n.on_a_deck() and n.role != "soldier":  # there is still a way out: they run for it, once
		n.set_meta("ran", true)
		n.shout("fight_flee")
		n.scare(by, 9.0)
		if n.fighter:
			n.fighter.let_go(by)
		return
	give_up(n, by)


## On their knees, nothing in their hands. `to`: whom they give in to (you, or anybody).
static func give_up(n: Node3D, to: Node3D = null, quiet := false) -> void:
	if n.out_of_it() or n.sparring:
		return
	var me := _me(n)
	var yours := to != null and to == me
	if n.fighter:
		n.fighter.let_go(to if to else (me if n.action == "attack_player" else n.foe))
		n.fighter.guard_left = 0.0
		n.fighter.hop_left = 0.0
		n.fighter._dash_left = 0.0
		n.fighter.left_in_chain = 0
	n.given_up = true
	n._gave_to = to
	n._gave_for = 0.0
	n._last_attacker = "player" if yours else (str(to.name) if to else n._last_attacker)
	n._windup_left = 0.0
	n._stagger_left = 0.0
	n._attack_kind = "punch"
	n._swing_at = null
	n.foe = null
	n.hunts = false
	n.fright = null
	n._scared_left = 0.0
	n.velocity = Vector3.ZERO
	for m: String in ["quarrel", "refused", "search", "on_you", "deed", "errand", "order_at", "order_run", "order_face"]:
		n.remove_meta(m)
	n._drop_fetch()
	n._leap_up()
	n.pastime.stop(n)
	n._set_action("idle")
	if to:
		n._face(n._flat(to.global_position - n.global_position))
	kneel(n)
	lay_down_weapon(n)
	if not quiet:
		_say(n, {"soldier": "yield_soldier", "pirate": "yield_pirate"}.get(n.role, "yield"))
	n.get_tree().call_group("npc", "witness", "defeated_" + n.id, n.global_position, "player" if yours else (str(to.id) if to and to.get("id") != null else ""))
	Happenings.tell("brute_down" if n.name == "StartBrute" else "gave_in", n.global_position, n.real_name, yours, [n])
	if yours:
		n.set_meta("beaten", true)
		n.memory.remember("beat_me_up", "player", -20.0)  # (they live to tell: their family hears it at dinner, Living)
		won(n)
		word(n, false, false)
		_errands(n).on_beaten(n)
	elif to and to.get("id") != null:
		n.memory.remember("beat_me_up", str(to.id), -20.0)
		beat(to, n)
	if me and n.id in me.crew:
		_errands(n).crew_changed()
	n._update_label()


static func kneel(n: Node3D) -> void:
	if n._rig:
		n._rig.stance("")
		n._rig.loop("tired_kneeling" if posmod(hash(str(n.name)), 2) == 0 else "kneel")
	else:
		n._model.position.y = -0.4


## What they fought with lies on the ground before them, a real thing (drops.gd). On a deck they only let go of it (it stays by them).
static func lay_down_weapon(n: Node3D) -> void:
	var me := _me(n)
	if n.weapon == "" or me == null or n.on_a_deck() or n.swimming or n.aboard or me.get("dropped") == null:
		return
	if Drops.lay(me, n.weapon, 1, n.global_position - n.global_basis.z * 0.9, n):
		n.weapon = ""
		n._draw_weapon()


## Asked at each of their thoughts while they kneel: is it over?
static func kneeling(n: Node3D, delta: float) -> void:
	n._gave_for += delta
	if n.has_meta("led"):
		_led(n)
		return
	if n.has_meta("on_ship") or n.has_meta("deckhand"):
		return  # (the ship's business: naval.gd, ship_life.gd)
	var to: Variant = n._gave_to
	var c := Mercy.cfg()
	if is_instance_valid(to) and to.get("role") == "soldier" and (n.role == "pirate" or n.has_meta("outlaw") or n.has_meta("pirate_of")) and n._gave_for > 3.0 and not is_instance_valid(to.foe) and not to.out_of_it():
		arrest(n, to)
		return
	if not is_instance_valid(to) or not (to as Node).is_inside_tree():
		to = _me(n)
	var near: float = n.global_position.distance_to(to.global_position)
	var player: bool = is_same(to, _me(n))
	if near > float(c.walks_free) or n._gave_for > float(c.kneels_seconds) * (3.0 if player else 1.0) and near > (4.0 if player else 0.0):
		stand(n)


## Back on their feet, with the health they have. They keep out of it for a while, and the timid keep running.
static func stand(n: Node3D) -> void:
	if n.dead or n.bound:
		return
	var was := bool(n.given_up)
	n.given_up = false
	n.remove_meta("led")
	n._model.position.y = 0.0
	if n._rig:
		n._rig.loop("Unarmed_Idle")
	if was:
		n.set_meta("let_be", Time.get_ticks_msec() + 120000)
		if is_instance_valid(n._gave_to) and n.global_position.distance_to(n._gave_to.global_position) < 40.0 and not n.on_a_deck():
			n.scare(n._gave_to, 5.0)
	n._gave_to = null
	n._think_left = 0.0
	n._update_label()


## You tell them to go.
static func let_go(n: Node3D) -> void:
	if not n.memory.has("spared_me"):
		n.memory.remember("spared_me", "player", 14.0)
	_say(n, "let_go")
	stand(n)
	if (n.has_meta("pirate_of") or n.has_meta("soldier_of")) and not n.has_meta("unit") and float(posmod(hash(str(n.name) + "/life"), 100)) / 100.0 < float(n.Bag.cfg().join.quits):
		quit_service(n)


## Spared, and done with it: no pirate and no soldier any more. One fewer in those books, one more on the island they stand on.
static func quit_service(n: Node3D) -> void:
	var gen := _gen(n)
	if gen == null or gen.get("order") == null or n.has_meta("crew_counted"):
		return
	var real := true  # (a crew that is no more has no man to lose: nobody is counted twice)
	if n.has_meta("pirate_of"):
		real = gen.order.PirateTaken(int(n.get_meta("pirate_of")))
	else:
		gen.order.SoldierKilled(int(n.get_meta("soldier_of")))  # (off the muster roll, whatever the reason)
	n.set_meta("crew_counted", true)
	var here: String = gen.island_near(n.global_position)
	var r: Dictionary = _errands(n)._region_named(here)
	if real and not r.is_empty():
		gen.Books.people(r, int(r.population) + 1)
		n.set_meta("settled_on", here)
	for m: String in ["pirate_of", "soldier_of", "wants", "order_at", "order_run", "order_face"]:
		n.remove_meta(m)
	if n.has_meta("purse_of"):
		n.set_meta("purse_of", here)
	n.task = ""
	n.hunts = false
	n.role = "sailor"
	n.faction = ""
	n._stats.role = "sailor"
	n._stats.faction = ""
	n._stats.erase("faction_label")
	n._stats.stroll = true
	n.doing = "stroll"
	n.say_line(preload("res://src/view/talk.gd").line(n, "quits"), 4.5)


# ---------------------------------------------------------------- led away

## They get up and walk where `by` walks: to the Marines (you, or a soldier who has taken them).
static func lead(n: Node3D, by: Node3D) -> void:
	if not n.given_up:
		return
	n.set_meta("led", by)
	n._model.position.y = 0.0
	if n._rig:
		n._rig.loop("Unarmed_Idle")
	_say(n, "led")


static func _led(n: Node3D) -> void:
	var by: Variant = n.get_meta("led")
	if not is_instance_valid(by) or by.get("knocked_out") == true or n.global_position.distance_to(by.global_position) > float(Mercy.cfg().walks_free):
		n.remove_meta("led")  # (nobody holds them any more)
		stand(n)
		return
	var gaol := gaol_near(n)
	if gaol.is_finite() and n.global_position.distance_to(gaol) < 16.0:
		hand_over(n, by)
	elif by == _me(n):
		for o: Node3D in n.neighbours(4.0):
			if o.role == "soldier" and not o.out_of_it() and o != n:
				hand_over(n, by)
				return


## A soldier takes in whoever has given in to him: to the Marines' post on this island, on foot; where there is none he ties them up.
static func arrest(n: Node3D, by: Node3D) -> void:
	var gaol := gaol_near(n)
	if not gaol.is_finite() or gaol.distance_to(n.global_position) > 700.0:
		hand_over(n, by)
		return
	lead(n, by)
	by.set_meta("outing", {"id": "told", "kind": "", "name": "", "x": gaol.x, "z": gaol.z, "look": gaol, "until": _now(n) + 30.0, "there": true, "told": true, "stay": true})
	by._update_routine()


## How they walk behind whoever leads them (character.gd _physics_process).
static func led_way(n: Node3D) -> Vector3:
	var by: Variant = n.get_meta("led") if n.has_meta("led") else null
	if not is_instance_valid(by):
		return Vector3.ZERO
	var to: Vector3 = n._flat(by.global_position - n.global_position)
	if to.length() < 1.9:
		return Vector3.ZERO
	n._face_softly(to)
	return n._toward(by.global_position) * float(n._stats.move_speed) * (1.0 if to.length() > 5.0 else 0.6)


## The nearest Marine post on this island (INF = none).
static func gaol_near(n: Node3D) -> Vector3:
	var gen := _gen(n)
	if gen == null or gen.world.is_empty():
		return Vector3(INF, INF, INF)
	var best := Vector3(INF, INF, INF)
	var i: int = gen.island_index(gen.island_near(n.global_position))
	for s: Dictionary in gen.world.islands[i].get("sites", []) if i >= 0 else []:
		if s.kind == "shipyard":
			continue
		var at := Vector3(s.pos[0], float(s.get("y", n.global_position.y)), s.pos[1])
		if not best.is_finite() or n.global_position.distance_to(at) < n.global_position.distance_to(best):
			best = at
	return best


## In the hands of the Marines: bound, and locked up for a day. A pirate is out of his crew's books; what he is worth comes out of
## the Marines' own chest.
static func hand_over(n: Node3D, by: Node3D) -> void:
	var gen := _gen(n)
	n.remove_meta("led")
	n.given_up = false
	if gen and gen.order and n.has_meta("pirate_of"):
		if gen.order.PirateTaken(int(n.get_meta("pirate_of"))):  # (one of the island's from now on, behind bars for the time being)
			var r: Dictionary = _errands(n)._region_named(gen.island_near(n.global_position))
			if not r.is_empty():
				gen.Books.people(r, int(r.population) + 1)
				n.set_meta("settled_on", str(r.name))
		n.set_meta("crew_counted", true)
		n.remove_meta("pirate_of")
		if n.has_meta("purse_of"):
			n.set_meta("purse_of", "navy")
	var outlaw: bool = n.role == "pirate" or n.has_meta("outlaw")
	if by == _me(n) and outlaw and gen and gen.order:
		var pay := int(gen.order.Spend(60.0 + 40.0 * n.level()))
		by.coins += pay
		by.change_reputation("navy", 4.0)
		n.get_node("/root/SaveGame").say(n.tr("The Marines take %s off your hands: +%d coins.") % [n.display_name, pay])
	bind(n, "", 24.0)
	n.set_meta("jailed", true)


# ---------------------------------------------------------------- bound

## Tied hand and foot with their own belt, a rag in the mouth. Their health is what it was. by: "player" if they know it was you.
static func bind(n: Node3D, by := "", hours := -1.0) -> void:
	if n.dead or n.bound:
		return
	n.given_up = false
	n._gave_to = null
	n.remove_meta("led")
	n.bound = true
	n._bound_until = _now(n) + (hours if hours > 0.0 else Mercy.bound_hours(n.traits, float(n.power))) * 60.0
	if by == "player":
		n.memory.remember("tied_me_up", "player", -12.0)
	n.remove_meta("jailed")
	n._lie()
	_errands(n).bodies.add(n)


## The ropes are off (they worked them loose, or `by` cut them): up, sore, and wide awake.
static func loosen(n: Node3D, by: Node3D = null) -> void:
	if not n.bound:
		return
	n.bound = false
	n.knocked_out = false
	n.remove_meta("jailed")
	n._rise(n.global_position)
	_errands(n).bodies.drop(n)
	if by == null or by != _me(n):
		_say(n, "slipped" if by == null else "freed", 5.0)
	if by and by != _me(n) and by.get("id") != null:
		n.memory.remember("cut_me_loose", str(by.id), 15.0)
	elif by and by == _me(n):
		n.memory.remember("cut_me_loose", "player", 10.0)
	var me := _me(n)
	if me and n.memory.has("tied_me_up") and n.global_position.distance_to(me.global_position) < 45.0 and me.get("stealth"):
		me.stealth.raise(n, n.global_position)  # (they call for help the moment they can)


# ---------------------------------------------------------------- death

## Health 0, whatever did it: "player", a person's node name or id, "cannon", "pirates", "sea", "fall"...
static func die(n: Node3D, by: String) -> void:
	if n.dead:
		return
	var helpless: bool = n.given_up or n.bound
	var spar: bool = n.sparring
	var me := _me(n)
	var gen := _gen(n)
	var yours := by == "player"
	var fair := lawful(n, helpless)
	if n.fighter:
		n.fighter.let_go(me if n.action == "attack_player" else n.foe)
	n.dead = true
	n.given_up = false
	n.bound = false
	n.sparring = false
	n._gave_to = null
	n._last_attacker = by
	n.health.current = 0
	n._died_minutes = _now(n)
	load("res://src/view/deeds.gd").fell(n)
	n.remove_meta("led")
	n.remove_meta("jailed")
	Sfx.play(n, "fall")
	_off_the_rolls(n)
	n._lie()
	if yours and not spar and not helpless:
		won(n)
		if me and me.has_method("train"):
			me.train(n.power)
	if not yours and not helpless and whose(n, by) is CharacterBody3D and whose(n, by) != me:
		beat(whose(n, by), n)
	n.get_tree().call_group("npc", "witness", "defeated_" + n.id, n.global_position, by)
	n.get_tree().call_group("npc", "witness", "killed_" + n.id, n.global_position, by)
	Happenings.tell("brute_down" if n.name == "StartBrute" else "kill", n.global_position, n.real_name, yours, [n])
	if gen and gen.has_node("Land"):
		for e: Dictionary in gen.get_node("Land").happened.get(gen.island_near(n.global_position), []):
			if e.event == "kill" and e.who == n.real_name:
				e.kin = n.family.duplicate()  # (they will go there)
	_leave_the_books(n)
	if me:
		_errands(n).on_killed(n, by)
	n.following = false
	n._knowers = []
	_seen(n, by, fair)
	_errands(n).bodies.add(n)


## Your crew, your guests: whoever was with you is one fewer; one who fell on your deck lies on it.
static func _off_the_rolls(n: Node3D) -> void:
	var me := _me(n)
	if n.aboard or n.has_meta("on_deck"):
		if n.has_meta("aloft") and is_instance_valid(n.get_meta("aloft")[0]):
			n.global_position = (n.get_meta("aloft")[0] as Node3D).global_transform * (n.get_meta("aloft")[1] as Vector3)  # (they come down where the mast stands)
			n.remove_meta("aloft")
		var boat: Node3D = me._boat if me and me.get("_boat") else (n.get_tree().get_first_node_in_group("boat") as Node3D)
		n.aboard = false
		n.visible = true
		n.remove_meta("on_deck")
		if boat and boat.get("souls") != null and boat.global_position.distance_to(n.global_position) < 60.0:
			n.set_meta("on_ship", true)
			boat.souls.append([n, boat.global_transform.affine_inverse() * n.global_position])
	if me and n.id in me.crew:
		me.crew.erase(n.id)
		me.crew_book.erase(n.id)
		_errands(n).crew_changed()
		n.get_node("/root/SaveGame").say(n.tr("%s of your crew is dead.") % n.real_name)


## A captain, an officer, a soldier or a pirate: one fewer in the order's books, there and then, once.
static func _leave_the_books(n: Node3D) -> void:
	var gen := _gen(n)
	if gen == null or gen.get("order") == null or n.has_meta("crew_counted"):
		return
	var now := _now(n)
	var o: Object = gen.order
	if n.has_meta("captain_of"):
		o.CaptainKilled(int(n.get_meta("captain_of")), now)
	elif n.has_meta("mate_of"):
		o.MateKilled(int(n.get_meta("mate_of")))
	elif n.has_meta("pirate_of"):
		o.PirateKilled(int(n.get_meta("pirate_of")))
	elif n.has_meta("unit") or n.has_meta("officer_of"):
		o.OfficerKilled(int(n.get_meta("unit", n.get_meta("officer_of", -1))), now)
	elif n.has_meta("soldier_of"):
		o.SoldierKilled(int(n.get_meta("soldier_of")))
	elif not n.has_meta("hand_of"):  # (a sentry of a post stands in no unit's book: only the list of who is gone)
		return
	n.set_meta("crew_counted", true)
	gen.hand_lost(n)


## Was it a murder? (Mercy.lawful)
static func lawful(n: Node3D, helpless: bool) -> bool:
	var why := str(n.get_meta("wants", {}).get("why", ""))
	return Mercy.lawful({"helpless": helpless, "soldier": n.role in ["soldier", "officer"] or n.has_meta("soldier_of") or n.has_meta("unit"),
		"outlaw": n.role == "pirate" or n.has_meta("pirate_of") or n.has_meta("captain_of") or n.has_meta("mutineer") or why in ["bounty", "hired", "purse"],
		"struck_first": n.has_meta("struck_first"), "avenger": n.memory.has("saw_me_kill") or n.memory.has("killed_my_family")})


## Only those who SAW it know who did it; the dead tell nobody. Their own family never forgets it.
static func _seen(n: Node3D, by: String, fair: bool) -> void:
	var yours := by == "player"
	var me := _me(n)
	var killer := by
	var who := whose(n, by)
	if not yours and who and who.get("id") != null:
		killer = str(who.id)
	var factions := {}
	for other: Node3D in n.get_tree().get_nodes_in_group("npc"):
		if other == n or not other.is_physics_processing() or not other.sees(n.global_position):
			continue
		if yours and not other.sees_you():  # (a shot from out of sight: they see them fall, not who)
			continue
		if by in NOBODY:
			continue
		if other.id in n.family:
			other.memory.remember("killed_my_family", killer, -80.0)
			Living.write(other, _now(n), "saw %s killed by %s" % [n.real_name, "the newcomer" if yours else (str(who.real_name) if who and who.get("real_name") != null else "strangers")])
		if not yours:
			n._knowers.append(other)
			continue
		n._knowers.append(other)
		if fair:
			if not other.memory.has("saw_me_fight"):
				other.memory.remember("saw_me_fight", "player", 4.0 if n.role == "pirate" and other.role != "pirate" else -8.0)
			continue
		other.memory.remember("saw_me_kill", "player", -60.0)
		if other.faction != "":
			factions[other.faction] = true
	if not yours or n._knowers.is_empty() or me == null:
		return
	if fair:
		word(n, true, true)
		return
	var law: String = _errands(n).law_of(n.island)
	if law != "":
		factions[law] = true
	if n.faction != "":
		factions[n.faction] = true
	for f: String in factions:
		me.change_reputation(f, -30.0)
	n._knowers[0].say_line(n.tr("Murder! Murder!"), 3.0)


## What a won fight does to your name. killed: the beaten one can't tell; then only their comrades who saw it do. A faction that hates
## theirs only gives you credit if one of its own members SAW it (nobody knows what nobody told them).
static func word(n: Node3D, killed: bool, fair: bool) -> void:
	var me := _me(n)
	var gen := _gen(n)
	if gen == null or me == null or me.get("reputation") == null:
		return
	var told := not killed
	var credited := {}
	for other: Node in n.get_tree().get_nodes_in_group("npc"):
		var f: String = other.faction
		if other == n or f == "" or other.knocked_out or credited.has(f) and f != n.faction or not other.sees(n.global_position):  # only those who SAW it
			continue
		if f == n.faction:
			told = true
		elif n.faction != "" and Factions.relation(gen.politics, f, n.faction) < -50.0:
			credited[f] = true
			if f == "navy":
				me.fight_honour(8.0)
			else:
				me.change_reputation(f, 8.0)
		elif not fair and (n.faction == "" or Factions.relation(gen.politics, f, n.faction) > 50.0):
			credited[f] = true
			me.change_reputation(f, -5.0)  # beating up someone they stand with, in front of them
	if n.faction != "" and told:
		me.change_reputation(n.faction, -15.0)


## You had the better of them: once a day for each person.
static func won(n: Node3D) -> void:
	var me := _me(n)
	var day := int(_now(n) / 1440.0)
	if me == null or me.get("fight") == null or int(n.get_meta("beaten_day", -1)) == day:
		return
	n.set_meta("beaten_day", day)
	me.gain_xp("defeat", Progression.worth(n.level(), Progression.level_for(me.xp)))
	me.fight.won_fight()


## One of them had the better of another: they have learned from it, and those who live that way go through the other's pockets.
static func beat(winner: Node3D, loser: Node3D) -> void:
	if winner.get("bag") == null or winner.out_of_it():
		return
	winner.grow(float(loser.power))
	var me := _me(winner)
	if winner.role in ["soldier", "officer"] or me and winner.id in me.crew or winner.following or winner.has_meta("deed") or winner.has_meta("on_ship") or winner.has_meta("deckhand"):
		return  # (a Marine does not rob; your people have your orders; on a deck it is the ship's business)
	if winner.role in ["pirate", "thug"] or Traits.of(winner.traits, "greed") >= float(winner.Bag.cfg().loot.greed):
		winner.set_meta("spoils", loser)


# ---------------------------------------------------------------- wounds

## So many hours have gone by (character._update_routine: also for those who stood frozen far off).
static func mend(n: Node3D, hours: float) -> void:
	if n.dead or n.health.current >= n.health.maximum or hours <= 0.0:
		if n.health.current >= n.health.maximum:
			n.remove_meta("bandaged")
			n.remove_meta("ran")
		return
	n._mending += Mercy.heals(hours, n.doing == "sleep", float(n.needs.hunger), n.has_meta("bandaged")) * float(n.health.maximum)
	var whole := int(n._mending)
	if whole > 0:
		n._mending -= whole
		n.health.current = mini(n.health.current + whole, n.health.maximum)


## Somebody binds their wounds with something real (a bandage out of a bag, `heal` = what the thing says).
static func bandage(n: Node3D, heal: int) -> void:
	n.health.current = mini(n.health.current + heal, n.health.maximum)
	n.set_meta("bandaged", true)
	n._update_label()


## They come down after a drop: `speed` m/s as they hit the ground, falling as people do here.
static func landed(n: Node3D, speed: float, gravity: float) -> void:
	var metres := speed * speed / (2.0 * gravity)
	if metres > 60.0 or n.dead:  # (nobody falls that far: ground that wasn't there yet)
		return
	var harm := Mercy.fall(metres)
	if harm > 0.0:
		n.take_hit(maxi(int(ceil(harm * n.health.maximum)), 1), n.global_position + Vector3.UP * 0.01, 0.0, "fall", true)
