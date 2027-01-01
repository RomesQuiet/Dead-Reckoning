extends RefCounted
## Parcels, letters, the mail bag, a found purse (ADR-023, developer, 2026-12-31): real things in your bag, put into the hands of a real
## person by you. Nothing is delivered by itself: you find them (seek.gd), know who they are, stand before them with nothing in between, and
## press E or say "this is for you". Also what comes of giving a job up. Static. The jobs themselves live in player.asks.

const ITEM := {"parcel": "parcel", "mail": "mail_bag", "letter": "letter", "lost": "lost_purse"}
const WORDS := {"parcel": "the parcel", "mail": "the mail bag", "letter": "the letter", "lost": "the purse"}
const REACH := 2.6
const Talk := preload("res://src/view/talk.gd")
const Happenings := preload("res://src/view/happenings.gd")
const Drops := preload("res://src/view/drops.gd")
const W := preload("res://src/sim/whereabouts.gd")
const Bargain := preload("res://src/sim/bargain.gd")
const Seek := preload("res://src/view/seek.gd")

static var _off: Array = []  ## passengers who leave you at the next shore: person ids


static func _t(s: String) -> String:
	return str(TranslationServer.translate(s))


static func into_bag(p: Node, kind: String) -> void:
	p.bag[ITEM[kind]] = int(p.bag.get(ITEM[kind], 0)) + 1


static func out_of_bag(p: Node, kind: String) -> bool:
	var id: String = ITEM[kind]
	if int(p.bag.get(id, 0)) <= 0:
		return false
	p.bag[id] = int(p.bag[id]) - 1
	if int(p.bag[id]) <= 0:
		p.bag.erase(id)
	return true


static func has(p: Node, kind: String) -> bool:
	return int(p.bag.get(ITEM[kind], 0)) > 0


## The jobs of yours that are something for this very person: [key].
static func for_them(p: Node, npc: Node) -> Array:
	return p.asks.keys().filter(func(k: String) -> bool:
		var a: Dictionary = p.asks[k]
		return ITEM.has(a.kind) and str(a.get("target", "")) == str(npc.id) and (a.kind != "lost" or int(a.get("held", 0)) > 0) and has(p, a.kind))


## Whom you could hand something to right now: [key, person], or [].
static func ready(p: Node3D) -> Array:
	if p._boat != null:
		return []
	var log: Node = p.get_node("/root/Errands").log
	for k: String in p.asks:
		var a: Dictionary = p.asks[k]
		if not ITEM.has(a.kind) or not a.has("target") or a.kind == "lost" and int(a.get("held", 0)) == 0 or not has(p, a.kind):
			continue
		var n: Node3D = log.seek.body(str(a.target))
		if n != null and can(p, n) and (Seek.known(n) or log.seek.exact(str(a.target))):
			return [k, n]
	return []


## Within arm's reach, awake, and nothing solid between your hands.
static func can(p: Node3D, n: Node3D) -> bool:
	if n.knocked_out or n.aboard or n.doing == "sleep" and not n.met() or n.action in ["attack_player", "flee"] or n.global_position.distance_to(p.global_position) > REACH:
		return false
	var ray := PhysicsRayQueryParameters3D.create(p.global_position + Vector3.UP * 1.2, n.global_position + Vector3.UP * 1.2, 1)
	return p.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


static func prompt(p: Node3D) -> String:
	var r := ready(p)
	return "" if r.is_empty() else _t("Give %s to %s") % [_t(WORDS[p.asks[r[0]].kind]), r[1].real_name]


## E before them.
static func use(errands: Node, p: Node3D) -> bool:
	var r := ready(p)
	if r.is_empty():
		return false
	deliver(errands, r[0], r[1])
	return true


static func choices(errands: Node, npc: Node) -> Array:
	var p: Node3D = errands._player()
	return for_them(p, npc).map(func(k: String) -> Dictionary: return {"text": _t("This is for you: %s.") % _t(WORDS[p.asks[k].kind]), "call": func() -> void:
		errands._box().close()
		deliver(errands, k, npc)})


## "I have a parcel for you" / "this is for Kai Hook": {} = that is not what you said.
static func said(errands: Node, npc: Node3D, text: String) -> Dictionary:
	var s := W.plain(text)
	if not Bargain.says(s, "\\b(parcel|package|letter|mail|delivery|post|purse|this (is|was) (for|yours)|something (for|that belongs to) you|(here('s| is)|i have|i've got|i brought|got) (something|your|a|the) ?(parcel|package|letter|mail|purse|something)?|sign here)\\b") or not Bargain.says(s, "\\b(for (you|\\w+)|your|yours|here|belongs to you)\\b") or Bargain.says(s, "\\b(where|who|do you know|have you seen|seen|looking for)\\b"):
		return {}
	var p: Node3D = errands._player()
	var mine := for_them(p, npc)
	if not mine.is_empty():
		npc.talked()
		var line := deliver(errands, mine[0], npc)
		return {"ok": true, "line": line, "note": "The player handed you what they had for you."}
	var sent: Array = p.asks.values().filter(func(a: Dictionary) -> bool: return ITEM.has(a.kind) and a.has("target") and has(p, a.kind))
	if sent.is_empty() or Bargain.says(s, "\\b(some|a|any) (coins?|money|food|fish)\\b"):
		return {}
	var Asking: GDScript = load("res://src/view/asking.gd")
	var n: Node3D = errands.log.seek.body(str(sent[0].target))
	if n == null:
		return {}
	var r: Dictionary = Asking.ref(n)
	var level: String = Asking.knows(npc, r)
	npc.talked()
	if level in ["", "stranger"] or n.island != npc.island:
		return {"ok": false, "line": _t("That's not for me.") + (" " + Asking._nobody(npc, r.name) if n.island == npc.island else " " + _t("%s? That's another island.") % r.name), "note": "The player's parcel was not for you."}
	var b: Dictionary = Asking.believed(npc, r, level)
	Asking.told(npc, r, b)
	Asking._spoke_of(npc, r.id)
	return {"ok": false, "line": Talk.line(npc, "ask_parcel_not_me").replace("{name}", r.name).replace("{way}", Asking.way(npc, b.pos, b.door)), "note": "The player's parcel was for %s; you said where they are." % r.name}


## Out of your hand into theirs. Returns what they say.
static func deliver(errands: Node, key: String, npc: Node3D) -> String:
	var p: Node3D = errands._player()
	var a: Dictionary = p.asks.get(key, {})
	if a.is_empty() or not out_of_bag(p, a.kind):
		return ""
	p.asks.erase(key)
	p.look_toward(npc.global_position)
	npc.face_towards(p.global_position)
	npc.attention.look(p, 4.0)
	for r: Variant in [p._rig, npc._rig if not npc.pastime.seated else null]:
		if r:
			r.gesture("interact")
	var line := ""
	var pay := 0
	var QW: GDScript = errands.QuestWorld
	match str(a.kind):
		"parcel":
			pay = QW._paid(errands, key, a)
			npc.memory.remember("brought_my_parcel", "player", 8.0)
			line = Talk.line(npc, "hand_parcel")
			QW.success(errands, errands.tr("Parcel delivered"), errands.tr("%s: +%d coins") % [a.target_name, pay])
		"mail":
			var sailed: bool = float(p.sailed) - float(a.get("sailed0", 0.0)) >= float(a.get("far", 0.0)) * 0.5
			pay = QW._paid(errands, key, a)
			if not sailed:  # (it is for whoever sails it: the rest goes back in the bag to the island that sent it)
				var back := pay * 2 / 3
				errands.Books.give(errands._region_named(str(a.board)), float(back))
				pay -= back
			npc.memory.remember("brought_my_parcel", "player", 8.0)
			line = Talk.line(npc, "hand_mail" if sailed else "hand_mail_late").replace("{from}", str(a.get("board", "")))
			if sailed:
				p.gain_xp("voyage")
			Happenings.tell("mail", p.global_position, "", true)
			QW.success(errands, errands.tr("Mail delivered"), errands.tr("%s: +%d coins") % [a.target_name, pay])
		"lost":
			pay = int(a.held) / 4
			npc.coins += float(int(a.held) - pay)
			npc.memory.remember("brought_my_purse", "player", 15.0)
			var life: Node = QW._life(errands)
			if life:
				life.done_by_you(key, 0)
			line = Talk.line(npc, "hand_purse")
			QW.success(errands, errands.tr("Purse returned"), errands.tr("%s: +%d coins") % [a.target_name, pay])
		"letter":
			npc.memory.remember("brought_my_parcel", "player", 8.0)
			line = Talk.line(npc, "hand_letter")
			errands.get_node("/root/SaveGame").announce(errands.tr("Letter delivered"), errands.tr("%s has it.") % npc.real_name)
			_stuff(errands, a, npc.island)
			QW._next_step(errands, str(a.chain))
	p.coins += pay
	if a.kind != "letter":
		p.gain_xp("board_job")
	npc.say_line(line, 5.0)
	Happenings.tell("job_done", npc.global_position, npc.real_name, false, [npc])
	errands.log.stale()
	return line


## What a parcel is made of goes into the stores of the island it ends on.
static func _stuff(errands: Node, a: Dictionary, island: String) -> void:
	if a.get("stuff") is Array and a.stuff.size() == 2:
		errands.Books.store(errands._region_named(island), str(a.stuff[0]), float(a.stuff[1]))


## The next step with a parcel, a letter, the mail or a purse.
static func goal(p: Node3D, key: String) -> String:
	var a: Dictionary = p.asks[key]
	var log: Node = p.get_node("/root/Errands").log
	var thing := _t(WORDS[a.kind])
	if not has(p, a.kind):
		return _t("You no longer have %s: find it again.") % thing
	var gen: Node = log._gen()
	var n: Node3D = log.seek.body(str(a.get("target", "")))
	var isl := str(a.get("island", n.island if n else ""))
	if isl != "" and gen.island_near(p.global_position) != isl:
		return _t("Sail to %s and put %s into the hands of %s.") % [isl, thing, a.get("target_name", _t("the trader there")) if a.kind != "mail" else a.get("to_name", _t("the trader there"))]
	if n == null:
		return _t("Ask on %s who takes %s.") % [isl, thing]
	if log.seek.exact(str(a.target)):
		return _t("Go up to %s and hand over %s.") % [n.real_name, thing]
	return log.seek.goal(str(a.target))


# ---------------------------------------------------------------- once a second

static func tick(errands: Node, p: Node3D) -> void:
	for key: String in p.asks.keys():
		var a: Dictionary = p.asks[key]
		if ITEM.has(a.kind) and not a.get("given", false) and (a.kind != "lost" or int(a.get("held", 0)) > 0):  # (a job from an older save: the thing itself)
			a.given = true
			into_bag(p, a.kind)
		if a.kind == "mail" and not a.has("target"):
			var to := receiver(errands, str(a.island), key)
			if to:
				a.target = to.id
				a.to_name = to.real_name
		elif ITEM.has(a.kind) or a.kind == "passage":
			var n: Node3D = errands.log.seek.body(str(a.get("target", "")))
			if n != null and n.dead:
				gone(errands, key, n)
	for id: String in _off.duplicate():
		var n: Node3D = errands.log.seek.body(id)
		if n == null or not n.aboard:
			_off.erase(id)
			if n:
				n.following = false
				n._update_routine()


## The one it was for is dead: nobody blames you.
static func inherit(errands: Node, family: Array, region: Dictionary, coins: float) -> void:
	for id: Variant in family:
		var h: Node3D = errands.log.seek.body(str(id))
		if h and not h.dead:
			h.coins += coins
			return
	errands.Books.give(region, coins)


static func gone(errands: Node, key: String, n: Node3D) -> void:
	var p: Node3D = errands._player()
	var a: Dictionary = p.asks[key]
	p.asks.erase(key)
	var life: Node = errands.QuestWorld._life(errands)
	var notice: Dictionary = life.find(key) if life else {}
	if ITEM.has(a.kind):
		out_of_bag(p, a.kind)  # (it goes to their family)
	if a.kind == "lost":  # (what was in the purse is their family's, or the island's)
		inherit(errands, n.family, errands._region_named(str(a.board)), float(a.held))
		if not notice.is_empty():
			life._close(notice, "gone", life._now())
	elif not notice.is_empty():
		life.withdraw(notice, life._now())
	elif a.has("chain"):
		p.chains.erase(a.chain)
		_stuff(errands, a, n.island)
	errands.get_node("/root/SaveGame").announce(errands.tr("%s is dead") % n.real_name, errands.tr("There is nobody left to do this for. The pay goes back to whoever offered it."))
	errands.log.stale()


## Somebody who really lives there takes the mail: the trader, or whoever is nearest the dock.
static func receiver(errands: Node, island: String, _key: String, cousin := false) -> Node3D:
	var gen: Node = errands._gen()
	var i: int = gen.island_index(island)
	if i < 0:
		return null
	var isl: Dictionary = gen.world.islands[i]
	var dock := Vector2(isl.dock[0], isl.dock[1]) if isl.has("dock") else Vector2(isl.pos[0], isl.pos[1])
	var best: Node3D = null
	var least := INF
	for n: Variant in gen._people:
		if not is_instance_valid(n) or n.island != island or n.dead or n.aboard or n.has_meta("row") or n.has_meta("pirate_of") or n.role in ["thug", "pirate", "soldier", "brute"] or not n._stats.has("home"):
			continue
		var d: float = Vector2(n._stats.home[0], n._stats.home[1]).distance_to(dock) + (0.0 if (n.role == "trader") != cousin else 3000.0)
		if d < least:
			least = d
			best = n
	return best


# ---------------------------------------------------------------- giving up

## You will not do it. What you were given goes back if you stand where it came from; else it is missed, and they remember.
static func give_up(errands: Node, key: String) -> String:
	var p: Node3D = errands._player()
	var a: Dictionary = p.asks.get(key, {})
	if a.is_empty():
		return ""
	var gen: Node = errands._gen()
	var life: Node = errands.QuestWorld._life(errands)
	var notice: Dictionary = life.find(key) if life and a.has("board") else {}
	var board := Vector3(INF, INF, INF)
	if a.has("board"):
		board = errands.QuestWorld.board_of(p, str(a.board))
	var by_it := board.is_finite() and board.distance_to(p.global_position) < 14.0 and p._boat == null
	if a.kind == "passage":
		p.asks.erase(key)
		var who: Node3D = life.person(str(a.target)) if life else null
		if who:
			who.memory.remember("let_me_down", "player", -6.0)
			who.following = false
			if who.aboard:
				_off.append(str(who.id))
			else:
				who._update_routine()
		if who and who.island == str(a.board):
			life.yours_no_more(key)
		elif not notice.is_empty():
			life.withdraw(notice, life._now())
		return errands.tr("%s will look for another ship.") % a.target_name
	if a.kind == "lost" and int(a.get("held", 0)) > 0:
		p.asks.erase(key)
		out_of_bag(p, "lost")
		if by_it and not notice.is_empty():  # left at the board: it lies there for whoever will
			notice.held = false
			notice.merge({"x": board.x + 1.2, "y": board.y, "z": board.z + 1.2, "state": "open", "taker": "", "taker_name": ""}, true)
			return errands.tr("You leave the purse at the notice board.")
		p.coins += int(a.held)
		if not notice.is_empty():
			life._close(notice, "gone", life._now())
		var owner: Node3D = life.person(str(a.target)) if life else null
		if owner:
			owner.memory.remember("kept_my_purse", "player", -12.0)
			if gen.has_node("Land"):
				gen.get_node("Land").thefts.note("purse", p.global_position, int(a.held), [owner], p.stealth.watchers())
		return errands.tr("You keep the purse. %s will hear of it.") % a.target_name
	if a.kind in ["parcel", "mail"]:
		p.asks.erase(key)
		if by_it and has(p, a.kind):
			out_of_bag(p, a.kind)
			life.yours_no_more(key)
			return errands.tr("You put it back at the notice board. Somebody else will take it.")
		var words := errands.tr("It stays in your bag. They will miss it.")
		if has(p, a.kind) and Drops.drop(p, ITEM[a.kind], 1) == "":
			words = errands.tr("You leave it lying there. They will miss it.")
		elif has(p, a.kind):
			out_of_bag(p, a.kind)
			words = errands.tr("Over the side with it. They will miss it.")
		if not notice.is_empty():
			life.withdraw(notice, life._now(), false)
		var from: Node3D = life.person(str(notice.get("by", a.get("by", "")))) if life else null
		if from:
			from.memory.remember("lost_my_parcel", "player", -12.0)
		else:
			p.change_reputation(errands.law_of(str(a.board)), -3.0) if errands.law_of(str(a.board)) != "" else null
		return words
	if a.kind == "letter":
		out_of_bag(p, "letter")
		errands._fail(key, "gave_up")
		return errands.tr("The letter will never arrive.")
	if a.kind == "debt" and int(a.get("held", 0)) > 0:  # their money, in your pocket
		p.asks.erase(key)
		p.coins += int(a.held)
		var whose: Node = errands._npc_by_id(str(a.get("giver_id", key)))
		if whose:
			whose.memory.remember("kept_my_money", "player", -30.0)
		return errands.tr("You keep the %d coins. %s will not forget that.") % [int(a.held), a.get("giver_name", "?")]
	errands._fail(key, "gave_up")
	return errands.tr("You let it go. %s is not pleased.") % a.get("giver_name", "?") if not a.has("board") else errands.tr("The notice hangs there again.")
