extends RefCounted
## One thing somebody does with their own hands (law 6, ADR-023): they walk to it, do it, and it is done, by the same rules as when you
## do it: go through the pockets of whoever lies there, pick up what lies about, a hand in a purse (yours too), see to a wound, eat,
## hide in the hay. `chore` on the character = {kind, at: a node or a place, reach, secs, clip, run, pressing, t, left}. character.gd
## asks way() while their action is "chore"; who decides: own_will.gd, mortal.gd (the winner of a fight), fighter.gd. Static.

const Bag := preload("res://src/view/npcs/bag.gd")
const Mortal := preload("res://src/view/npcs/mortal.gd")
const Drops := preload("res://src/view/drops.gd")
const Reach := preload("res://src/view/reach.gd")
const Traits := preload("res://src/sim/traits.gd")
const Talk := preload("res://src/view/talk.gd")
const Sight := preload("res://src/sim/stealth.gd")
const GIVES_UP := 30.0  ## seconds on the way before they let it be

## kind -> [reach (m), seconds, what the body does, does it go on in the middle of a fight or a flight]
const KINDS := {"loot": [1.7, 1.4, "fixing_kneeling", false], "pick": [1.3, 0.8, "pick_up", false], "steal": [1.15, 0.5, "", false],
	"mend": [99.0, 2.2, "fixing_kneeling", true], "eat": [99.0, 3.0, "drink", false], "hide": [2.2, 0.35, "", true], "bring": [2.4, 0.3, "", false],
	"dive": [1.6, 7.0, "", false], "join": [2.6, 1.6, "salute", false]}


static func start(n: Node3D, kind: String, at: Variant = null, more: Dictionary = {}) -> bool:
	if n.out_of_it() or n.has_meta("on_ship") and not kind in ["mend", "eat"] or not n.chore.is_empty() and not KINDS[kind][3]:
		return false
	n.chore = {"kind": kind, "at": at if at != null else n.global_position, "t": 0.0, "left": float(KINDS[kind][1]), "begun": false, "pressing": KINDS[kind][3], "run": kind in ["hide"]}
	n.chore.merge(more, true)
	n.pastime.stop(n)
	n._think_left = 0.0
	return true


static func drop(n: Node3D) -> void:
	if n.chore.get("kind") == "steal":
		n.creeps(false)
	n.chore = {}
	n.remove_meta("joins")


static func place(c: Dictionary) -> Vector3:
	if typeof(c.at) == TYPE_VECTOR3:
		return c.at
	return c.at.global_position if is_instance_valid(c.at) and c.at.is_inside_tree() else Vector3.INF


## What their feet do about it, each step they are at it.
static func way(n: Node3D, delta: float) -> Vector3:
	var c: Dictionary = n.chore
	var to := place(c)
	c.t += delta
	if not to.is_finite() or c.t > GIVES_UP or not _still(n, c):
		drop(n)
		return Vector3.ZERO
	var flat: Vector3 = n._flat(to - n.global_position)
	var speed: float = n._stats.move_speed
	if c.kind == "dive":
		return _dive(n, c, flat, delta)
	if flat.length() > float(KINDS[c.kind][0]) or not c.begun and c.kind in ["loot", "pick", "steal"] and not Reach.hand(n, n.global_position, to + Vector3.UP * 0.1, [c.at] if typeof(c.at) == TYPE_OBJECT else []):
		n._face_softly(flat)
		if c.kind == "steal":  # from behind, on soft feet
			n.creeps(flat.length() < 7.0)
			var back: Vector3 = to + (c.at._model.global_basis.z if c.at.is_in_group("player") else c.at.global_basis.z) * 0.85
			return n._toward(back if flat.length() > 1.8 else to) * speed * (0.5 if flat.length() < 7.0 else 0.8)
		return n._toward(to) * speed * (1.35 if c.run else 0.8)
	if not c.begun:
		c.begun = true
		if str(KINDS[c.kind][2]) != "" and n._rig:
			n._rig.once(str(KINDS[c.kind][2]), float(KINDS[c.kind][1]))
		elif c.kind == "steal" and n._rig:
			n._rig.upper("bag", 0.0)
	if flat.length() > 0.2 and typeof(c.at) == TYPE_OBJECT:
		n._face_softly(flat)
	c.left -= delta
	if c.left <= 0.0:
		n.chore = {}
		_done(n, c)
	return Vector3.ZERO


## Out to a wreck, down to her, a hand in what lies there, and up again before the breath is gone (below it goes by the second).
static func _dive(n: Node3D, c: Dictionary, flat: Vector3, delta: float) -> Vector3:
	var d: Dictionary = Bag.cfg().dive
	c.t = minf(c.t, GIVES_UP - 1.0)  # (it takes as long as it takes)
	c.all = float(c.get("all", 0.0)) + delta
	if c.all > 150.0:
		drop(n)
		return Vector3.ZERO
	if c.get("under", false):
		n.tire(float(d.fast) * 4.0 * delta)
		if n.global_position.y < float(c.floor) + 1.2:
			c.left -= delta
			if c.left <= 0.0 and not c.has("got"):
				c.got = true
		if c.has("got") or n.breath < 25.0:
			c.under = false  # up
			c.up = true
		return flat.limit_length(0.4)
	if c.has("up"):
		if n.global_position.y > float(n._surface_here()) - 1.7:
			var got: bool = c.has("got")
			n.chore = {}
			if got:
				var gen := n.get_tree().get_first_node_in_group("world_gen")
				n.coins += float(gen.order.RaiseSunk(float(d.coins))) if gen and gen.get("order") else 0.0
		return Vector3.ZERO
	n._face_softly(flat)
	if flat.length() < float(c.get("wide", 1.6)) and n.swimming:
		c.under = true
		c.floor = -0.4 - preload("res://src/view/wrecks.gd").floor_under(n, n.global_position.x, n.global_position.z)
		c.left = float(d.seconds)
		return Vector3.ZERO
	var on_foot: Vector3 = n._toward(place(c)) if not n.swimming else flat.normalized()
	return (on_foot if on_foot != Vector3.ZERO else flat.normalized()) * float(n._stats.move_speed) * (0.6 if n.swimming else 0.8)


## Is it still there to be done?
static func _still(n: Node3D, c: Dictionary) -> bool:
	match c.kind:
		"loot":
			return c.at.out_of_it() and not c.at.gone and not c.at.has_meta("borne")
		"steal":
			return c.at.is_in_group("player") and c.at._boat == null or not c.at.is_in_group("player") and not c.at.out_of_it() and not c.at.action in ["fight_foe", "attack_player", "flee"]
		"mend":
			return Bag.cure(n) != "" and n.health.current < n.health.maximum
	return true


static func _done(n: Node3D, c: Dictionary) -> void:
	match c.kind:
		"loot":
			loot(n, c.at)
		"pick":
			pick(n, int(c.at.get_meta("no", -1)))
		"steal":
			n.creeps(false)
			steal(n, c.at)
		"mend":
			mend(n)
		"eat":
			eat(n)
		"hide":
			n.hide_in(c.at)
		"join":
			n.get_tree().get_first_node_in_group("world_gen").get_node("OwnWill").signs_on(n)


# ---------------------------------------------------------------- what comes of it

## Something real on the wound: a bandage binds it, food gives strength back (the same numbers as for you).
static func mend(n: Node3D) -> bool:
	var id := Bag.cure(n)
	if id == "" or not Bag.use(n, id):
		return false
	var it: Dictionary = Bag.items(n).items[id]
	if it.kind == "food":
		n.health.current = mini(n.health.current + int(it.heal), n.health.maximum)
		n.needs.hunger = maxf(n.needs.hunger - 0.5 * float(it.meals), 0.0)
		n._update_label()
	else:
		Mortal.bandage(n, int(it.heal))
	n.remove_meta("ran")
	return true


static func eat(n: Node3D) -> bool:
	var id := Bag.food(n)
	if id == "" or not Bag.use(n, id):
		return false
	var it: Dictionary = Bag.items(n).items[id]
	n.needs.hunger = maxf(n.needs.hunger - 0.6 * float(it.meals), 0.0)
	n.ate_day = n.get_node("/root/World").clock.day()
	n.health.current = mini(n.health.current + int(it.heal), n.health.maximum)
	return true


## Through the pockets of somebody who can't lift a hand: coins, what they fought with, the rest. Everything changes hands, nothing else.
static func loot(n: Node3D, body: Node3D) -> Dictionary:
	if not body.out_of_it():
		return {}
	var got := {"coins": floorf(maxf(body.coins, 0.0)), "things": []}
	body.coins -= got.coins
	n.coins += got.coins
	if body.weapon != "" and Bag.items(n).items.has(body.weapon):
		got.things.append(body.weapon)
		Bag.arm(n, body.weapon)
		body.weapon = ""
		body._draw_weapon()
	Bag.open(n)  # (first what is their own: then it is known whose stores it came from)
	got.things.append_array(Bag.empty_into(body, n.bag))
	body.set_meta("searched", true)
	body.set_meta("purse_taken", true)
	if not body.dead and (got.coins > 0.0 or not got.things.is_empty()):
		body.memory.remember("robbed_me", str(n.id), -18.0)
	if n.can_talk() and got.coins > 0.0 and n.role in ["pirate", "thug"]:
		n.say_line(Talk.line(n, "loots"), 3.0, false)
	return got


## What lies there is in their bag, or on them.
static func pick(n: Node3D, no: int) -> bool:
	var p := n.get_tree().get_first_node_in_group("player")
	var d: Dictionary = Drops.taken(p, no)
	if d.is_empty():
		return false
	Bag.open(n)
	if d.get("by", "") == "player" and n.get_meta("brings", -1) == no:  # (honest: it is yours, they saw you lose it)
		n.remove_meta("brings")
		if int(d.n) > 1:
			Bag.add(n, d.id, int(d.n) - 1)
		Bag.add(n, d.id)
		n.set_meta("loot_item", str(d.id))
		return true
	if Bag.items(n).items.get(d.id, {}).get("kind", "") == "weapon":
		Bag.arm(n, d.id)
		Bag.add(n, d.id, int(d.n) - 1)
	else:
		Bag.add(n, d.id, int(d.n))
	return true


## A hand in somebody's purse: felt, or not, by the very rule that decides it for you (src/sim/stealth.gd unfelt).
static func steal(n: Node3D, from: Node3D, roll := -1.0) -> int:
	var c: Dictionary = Bag.cfg().steal
	var day: int = n.get_node("/root/World").clock.day()
	n.set_meta("stole_day", day)
	var yours: bool = from.is_in_group("player")
	var busy: bool = from.is_busy() if yours else from.pastime.kind == "chat" or from.pastime.at_work or from.pastime.seated
	var skill := int(10.0 * Traits.of(n.traits, "cunning"))
	var wary: Dictionary = {"cunning": 0.35 + 0.03 * int(from.stats.get("agility", 0))} if yours else from.traits
	var share := lerpf(float(c.share[0]), float(c.share[1]), Traits.of(n.traits, "greed"))
	if not Sight.unfelt(wary, busy, skill, 0, randf() if roll < 0.0 else roll):
		n.set_meta("outlaw", true)
		if yours:
			n.get_node("/root/SaveGame").say(n.tr("A hand in your purse! Somebody tried to rob you."))
			n.learn("thief")
			if n.has_method("say_line"):
				n.say_line(Talk.line(n, "thief_caught"), 3.0)
		else:
			from.face_towards(n.global_position)
			from.say_line(Talk.line(from, "feels_thief"), 3.5, false)
			from.memory.remember("robbed_me", str(n.id), -25.0)
			if Traits.of(from.traits, "bravery") > 0.6:
				from.foe = n
		n.scare(from, 8.0)
		call_soldiers(n, from.global_position)
		return 0
	var got := int(floorf(float(from.coins) * share))
	if got <= 0:
		return 0
	if yours:
		from.coins -= got
		n.get_node("/root/SaveGame").say(n.tr("Your purse is lighter: %d coins are gone.") % got)
	else:
		from.coins -= float(got)
		var gen := n.get_tree().get_first_node_in_group("world_gen")
		var land: Node = gen.get_node_or_null("Land") if gen else null
		if land and land.get("thefts"):
			var seen: Array = n.neighbours(4.0).filter(func(o: Node3D) -> bool: return o != from and not o.out_of_it() and (-o.global_basis.z).dot(n._flat(n.global_position - o.global_position).normalized()) > 0.3)
			land.thefts.note("purse", from.global_position, got, [from], seen, "", n)
	n.coins += float(got)
	return got


## Whoever of the law sees it happen goes after them.
static func call_soldiers(thief: Node3D, at: Vector3) -> void:
	for s: Node3D in thief.get_tree().get_nodes_in_group("npc"):
		if s.role == "soldier" and s != thief and s.is_physics_processing() and not s.out_of_it() and s.foe == null and not s.has_meta("on_you") and s.global_position.distance_to(at) < 25.0 and s.sees(at):
			s.foe = thief
