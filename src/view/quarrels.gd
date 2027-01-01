extends RefCounted
## The moment before a fight, and the way out of one (rules: src/sim/quarrel.gd, words: data/quarrels.json). On land: they say
## what it is about, come up to you and wait; you answer (T: pay, say sorry, give in, or not), walk off, or let them start.
## In a fight T gives in. Neighbours with bad blood between them have it out too: fists, a crowd, till one has had enough or
## the law steps in. Static; what it keeps lies on the people (metas), nothing is saved: a new day, a new temper.

const Deal := preload("res://src/view/deal.gd")
const Quarrel := preload("res://src/sim/quarrel.gd")
const Traits := preload("res://src/sim/traits.gd")
const LET_BE := 120.0  ## seconds they leave you alone once it is settled
const REFUSED := 60.0  ## seconds it stays a fight once you have refused

static var _spoke := -100000
static var feuds: Array = []  ## [a, b, seconds it has gone on]
static var _feud_wait := 25.0
static var _look := 0.0


static func _now() -> int:
	return Time.get_ticks_msec()


## Asked at each think of somebody who has just chosen to attack you: "" = then attack, "warn" = still talking, "idle" = it is settled.
static func before(npc: Node3D, d: float) -> String:
	if npc.sparring:
		return ""
	if _now() < int(npc.get_meta("let_be", 0)):
		return "idle"
	if _now() < int(npc.get_meta("refused", 0)):
		return ""
	var wants: Dictionary = npc.get_meta("wants", {})
	if wants.is_empty() and not str(npc._stats.get("actions", "")).ends_with("townsfolk.json"):
		return ""  # (a brute is a brute: he has nothing to say)
	var me: Node3D = npc._player()
	if d < 5.0 and me.has_method("is_attacking") and me.is_attacking():
		refuse(npc)
		return ""
	var q: Dictionary = npc.get_meta("quarrel", {})
	if q.is_empty():
		q = {"why": str(wants.get("why", "")), "n": int(wants.get("coins", 0)), "said": false, "at": 0}
		if q.why == "":
			var opinion: float = npc.memory.opinion_of("player")
			q.why = Quarrel.land(npc.memory.entries, npc._to_arrest(clampf(-opinion / 50.0, 0.0, 1.0), me, npc.get_tree().get_first_node_in_group("world_gen")), npc.faction != "" and not me.member_of.is_empty(), npc.memory.faded_weight)
			if q.why == "arrest":
				q.n = maxi(int(npc.get_node("/root/Errands")._known_bounty(npc)), 1)
		q.left = Quarrel.grace(q.why, npc.traits)
		npc.set_meta("quarrel", q)
	if not q.said:
		if d > 11.0:
			return "warn"  # (they come up to you first)
		q.said = true
		q.at = _now()
		if _now() - _spoke > 2500:  # one speaks for all of them
			_spoke = _now()
			say(npc, q.why, q.n)
			_hint(npc, me)
	q.left -= npc.THINK_INTERVAL
	var leave := float(Quarrel.cfg().land[q.why].leave)
	if leave > 0.0 and d > leave and _now() - int(q.at) > 800:
		settle(npc, "let_be")
		return "idle"
	if q.left <= 0.0:
		refuse(npc)
		return ""
	return "warn"


static func _hint(npc: Node3D, me: Node3D) -> void:
	if not me.guide.has("quarrel"):
		me.guide.quarrel = true
		npc.get_node("/root/SaveGame").say(npc.tr("They want something. Answer with T, walk away, or fight."))


static func say(npc: Node3D, what: String, n := 0, who := "") -> void:
	var from: Variant = Quarrel.cfg().land[what]
	var lines: Array = from.lines if from is Dictionary else from
	npc.say_line(str(lines[randi() % lines.size()]).replace("{n}", str(n)).replace("{who}", who), 4.0)


## Is this one waiting for an answer, or at your throat?
static func on(npc: Node3D) -> bool:
	return not npc.get_meta("quarrel", {}).is_empty() and _now() >= int(npc.get_meta("let_be", 0))


## Those who are in it together: a party, or everybody near who is after you.
static func with(npc: Node3D) -> Array:
	return npc.get_tree().get_nodes_in_group("npc").filter(func(o: Node3D) -> bool:
		return o != npc and o.global_position.distance_to(npc.global_position) < 18.0 and (o.has_meta("quarrel") or o.action == "attack_player") and o.faction == npc.faction and o.has_meta("wants") == npc.has_meta("wants"))


static func settle(npc: Node3D, line := "") -> void:
	for o: Node3D in [npc] + with(npc):
		o.set_meta("let_be", _now() + int(LET_BE * 1000.0))
		o.remove_meta("quarrel")
		o.remove_meta("refused")
		o.hunts = false
		o._windup_left = 0.0
		if o.action in ["attack_player", "warn", "block"]:
			o._set_action("idle")
	var raids: Node = npc.get_tree().get_first_node_in_group("raids")
	if raids:
		for key: String in raids.parties:
			if npc in raids.parties[key].bodies:
				raids.parties[key].paid = true
	if line != "":
		say(npc, line)


static func refuse(npc: Node3D) -> void:
	for o: Node3D in [npc] + with(npc):
		o.set_meta("refused", _now() + int(REFUSED * 1000.0))


## You hit them: no more talk.
static func struck(npc: Node3D) -> void:
	npc.remove_meta("let_be")
	npc.set_meta("refused", _now() + int(REFUSED * 1000.0))


# ---------------------------------------------------------------- your answer

## What you can say to somebody who wants something (Errands.choices_for puts it first).
static func choices(npc: Node3D) -> Array:
	if not on(npc):
		return []
	var q: Dictionary = npc.get_meta("quarrel")
	var me: Node3D = npc._player()
	var out: Array = []
	match str(q.why):
		"purse", "bounty", "hired":
			var n := int(q.n) if q.why == "purse" else int(q.n * 1.2)
			if me.coins >= n:
				out.append({"text": npc.tr("Here. (%d coins)") % n, "call": pay.bind(npc, n), "confirm": npc.tr("Hand it over"), "item": Deal.box(npc, npc.tr("What they want"), -n)})
			elif q.why == "purse" and me.coins > 0:
				out.append({"text": npc.tr("That's all I have. (%d coins)") % int(me.coins), "call": pay.bind(npc, int(me.coins)), "confirm": npc.tr("Hand it over"), "item": Deal.box(npc, npc.tr("What they want"), -int(me.coins))})
		"arrest":
			out.append({"text": npc.tr("I'll come quietly."), "call": surrender.bind(npc)})
		"digging":
			out.append({"text": npc.tr("I was never here."), "call": func() -> void: _close(npc); settle(npc, "let_be")})
		_:
			out.append({"text": npc.tr("I'm sorry."), "call": sorry.bind(npc)})
			var n := 100 + int(-npc.memory.opinion_of("player")) * 20
			if me.coins >= n:
				out.append({"text": npc.tr("Take this for your trouble. (%d coins)") % n, "call": amends.bind(npc, n), "confirm": npc.tr("Hand it over"), "item": Deal.box(npc, npc.tr("Make amends"), -n)})
	out.append({"text": npc.tr("Come on, then."), "call": func() -> void: _close(npc); refuse(npc)})
	return out


static func _close(npc: Node3D) -> void:
	npc.get_tree().get_first_node_in_group("dialogue_box").close()


static func pay(npc: Node3D, n: int) -> void:
	var me: Node3D = npc._player()
	me.coins -= n
	npc.coins += n
	_close(npc)
	settle(npc, "paid")


static func sorry(npc: Node3D) -> void:
	_close(npc)
	if Quarrel.forgives(npc.traits, npc.memory.opinion_of("player")):
		npc.memory.remember("apologised_for", "player", 8.0)
		settle(npc, "sorry_yes")
	else:
		say(npc, "sorry_no")
		refuse(npc)


static func amends(npc: Node3D, n: int) -> void:
	npc._player().coins -= n
	npc.coins += n
	npc.memory.remember("made_amends", "player", 18.0)
	_close(npc)
	settle(npc, "sorry_yes")


## The Marines take what you carry against the price on your head; what is left of it they take out of your hide.
static func surrender(npc: Node3D) -> void:
	var me: Node3D = npc._player()
	var f: String = npc.faction
	var owed := float(npc.get_node("/root/Errands")._known_bounty(npc))
	var paid := minf(float(me.coins), owed)
	me.coins -= int(paid)
	npc.get_node("/root/Errands")._gen().order.Bank(float(int(paid)))
	var off := paid + (owed - paid) * 0.25
	me.bounty[f] = maxf(float(me.bounty.get(f, 0.0)) - off, 0.0)
	var slate: float = maxf(-float(npc.get_node("/root/Errands")._gen().known_at(npc.island).rep.get(f, 0.0)), 0.0) * 0.5
	me.reputation[f] = float(me.reputation.get(f, 0.0)) + slate
	me.add_deed(f, slate, -off, "")
	me.health.current = mini(me.health.current, maxi(int(me.health.maximum * (0.35 if paid < owed else 1.0)), 1))
	var gen: Node = npc.get_tree().get_first_node_in_group("world_gen")
	if gen:
		gen.refresh_known()
	_close(npc)
	settle(npc)
	npc.get_node("/root/SaveGame").say(npc.tr("They took %d coins and let you go. %d are still on your head.") % [int(paid), int(me.bounty.get(f, 0.0))])


## In the thick of it (T): give in. The nearest of those at your throat answers for them.
static func give_in(me: Node3D) -> bool:
	var best: Node3D = null
	for n: Node3D in me.get_tree().get_nodes_in_group("enemy"):
		if not n.out_of_it() and n.action in ["attack_player", "block"] and not n.sparring and n.global_position.distance_to(me.global_position) < 14.0 and (best == null or n.global_position.distance_to(me.global_position) < best.global_position.distance_to(me.global_position)):
			best = n
	if best == null:
		return false
	var box: Node = me.get_tree().get_first_node_in_group("dialogue_box")
	box.menu(best.tr("They are at your throat."), [{"text": best.tr("Enough! I give in."), "call": yielded.bind(best)}, {"text": best.tr("Never."), "call": box.close}], best)
	return true


static func yielded(npc: Node3D) -> void:
	_close(npc)
	var naval: Node = npc.get_node("/root/Naval")
	if not naval.fight.is_empty():  # on a deck it is the whole fight you give up, and that is a defeat (they used to lose it with you: you won by kneeling)
		naval.you_yield(npc)
		return
	var why := str(npc.get_meta("quarrel", {}).get("why", npc.get_meta("wants", {}).get("why", "trouble")))
	if why == "arrest":
		surrender(npc)
		return
	if not Quarrel.accepts(why, str(npc.get_meta("wants", {}).get("nature", "")), npc.traits, str(npc.name)):
		say(npc, "yield_no")
		return
	var me: Node3D = npc._player()
	var take := int(me.coins * 0.4)
	me.coins -= take
	npc.coins += take
	npc.memory.remember("made_you_yield", "player", 12.0)
	settle(npc, "yield_yes")
	if take > 0:
		npc.get_node("/root/SaveGame").say(npc.tr("They took %d coins off you.") % take)


static var _offered := -100000


## Badly hurt, and they are still at you: you are told that giving in is a way out of it, before it is too late (law 11: at 0 you are
## dead). A Marine who came to arrest you stops his hand once and asks.
static func _last_chance(me: Node3D) -> void:
	if me.health.current <= 0 or float(me.health.current) > 0.3 * float(me.health.maximum) or me.get("_boat") != null:
		return
	var near: Array = me.get_tree().get_nodes_in_group("enemy").filter(func(n: Node3D) -> bool:
		return not n.out_of_it() and not n.sparring and n.global_position.distance_to(me.global_position) < 14.0)
	if near.is_empty():
		return
	for n: Node3D in near:
		if n.role == "soldier" and not n.has_meta("offered") and n._windup_left <= 0.0:
			n.set_meta("offered", true)
			n.remove_meta("refused")
			n.set_meta("quarrel", {"why": "arrest", "n": maxi(int(n.get_node("/root/Errands")._known_bounty(n)), 1), "said": false, "at": 0, "left": 5.0})
			n._think_left = 0.0
	if _now() - _offered > 20000:
		_offered = _now()
		me.get_node("/root/SaveGame").say(me.tr("You are badly hurt. T: give in, before they kill you."))


# ---------------------------------------------------------------- bad blood between neighbours

## Once a second. Two people near you who cannot stand each other, close together, and one of them hot enough: it comes out.
static func tick(me: Node3D, delta: float) -> void:
	_last_chance(me)
	_feud_wait -= delta
	for k in range(feuds.size() - 1, -1, -1):
		var f: Array = feuds[k]
		f[2] += delta
		var a: Variant = f[0]
		var b: Variant = f[1]
		if not is_instance_valid(a) or not is_instance_valid(b):
			feuds.remove_at(k)
			for x: Variant in [a, b]:
				if is_instance_valid(x):
					x.foe = null
			continue
		var law: Node3D = null
		for s: Node3D in a.get_tree().get_nodes_in_group("npc"):
			if s.role == "soldier" and not s.out_of_it() and s.is_physics_processing() and s.global_position.distance_to(a.global_position) < 11.0:
				law = s
		var beaten: Variant = a if a.out_of_it() or float(a.health.current) < 0.45 * a.health.maximum else (b if b.out_of_it() or float(b.health.current) < 0.45 * b.health.maximum else null)
		if beaten != null or (law and f[2] > 3.0) or f[2] > 40.0:
			feuds.remove_at(k)
			a.foe = null
			b.foe = null
			if law and beaten == null:
				say(law, "law")
			elif beaten != null and not beaten.knocked_out:
				var won: Node3D = b if beaten == a else a
				if not beaten.given_up:
					beaten.Mortal.give_up(beaten, won, true)
				say(beaten, "feud_over")
				won.set_meta("let_go", true)
				if Traits.of(won.traits, "greed") >= 0.5:  # (as in the books: whoever wins such a thing takes something for it)
					won.set_meta("spoils", beaten)
				beaten.memory.remember("lost_to", won.id, -6.0)
				won.memory.remember("settled_it", beaten.id, 10.0)  # (they have had it out)
	if _feud_wait > 0.0 or not feuds.is_empty() or me.get("_boat") != null:
		return
	_feud_wait = 6.0
	var near: Array = me.get_tree().get_nodes_in_group("npc").filter(func(n: Node3D) -> bool:
		return n.is_physics_processing() and not n.out_of_it() and n.action == "idle" and n.role not in ["soldier", "mentor", "trader", "navigator"] and n.doing != "sleep" and not n.has_meta("on_ship") and not n.has_meta("wants") and n.foe == null and n.task == "" and not n.following \
			and n.global_position.distance_to(me.global_position) < 45.0)
	for a: Node3D in near:
		if Traits.of(a.traits, "aggression") < 0.55:
			continue
		for b: Node3D in near:
			if b != a and a.global_position.distance_to(b.global_position) < 7.0 and a.memory.opinion_of(b.id) < -12.0:
				start_feud(a, b)
				return


static func start_feud(a: Node3D, b: Node3D) -> void:
	_feud_wait = 240.0
	feuds.append([a, b, 0.0])
	for x: Node3D in [a, b]:
		x.pastime.stop(x)
		x._leap_up()
	say(a, "feud", 0, str(b.real_name).get_slice(" ", 0))
	a.face_towards(b.global_position)
	b.face_towards(a.global_position)
	a.get_tree().create_timer(1.8, false).timeout.connect(func() -> void:
		if is_instance_valid(b) and not b.knocked_out:
			say(b, "feud_back"))
	a.get_tree().create_timer(3.4, false).timeout.connect(func() -> void:
		if is_instance_valid(a) and is_instance_valid(b) and not feuds.is_empty() and not a.knocked_out and not b.knocked_out:
			a.foe = b
			b.foe = a)
