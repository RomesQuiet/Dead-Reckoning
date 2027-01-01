extends RefCounted
## What you took is missed (2026-12-27, developer: "people should discover what happened to their things and report to the
## Marines"). Every theft is written down with who it hurt and who saw you at it; the owner knows nothing until they are
## at the chest or feel for their purse. Then they say so, go to a soldier, and the Marines ask about: whoever saw you may
## name you, and only then is there a price on it. You can own up (say so), and give it back. One per world, kept and saved
## by land.gd (`thefts`). Words: data/thefts.json.

const Deal := preload("res://src/view/deal.gd")
const Traits := preload("res://src/sim/traits.gd")
const Data := preload("res://src/sim/data.gd")
const MOST := 24
const LATER := 420.0  ## game minutes after which an owner who is not in sight has found out too
const ASKING := 45.0  ## ...and the Marines have asked round
const FORGOTTEN := 20160.0  ## two weeks

var land: Node
var all: Array = []  ## {what: chest|purse|counter, house, island, x, y, z, coins, minutes, owners: [ids], victim, seen: [ids], state: "" | found | reported | named, at: minutes of that state}
var _sees := {}  ## house -> {id: true}: who saw you go in, or in there
var _going := {}  ## owner id -> [theft, soldier]


func _init(of: Node) -> void:
	land = of


static func say(what: String, npc: Node, t: Dictionary) -> String:
	var lines: Array = Data.shared("res://data/thefts.json")[what]
	return str(lines[posmod(hash([str(npc.id), int(t.get("minutes", 0.0)), what]), lines.size())]).replace("{n}", str(int(t.get("coins", 0)))).replace("{victim}", str(t.get("victim", "somebody"))).replace("{thief}", str(t.get("thief_name", "that stranger")))


func _now() -> float:
	return land.get_node("/root/World").clock.minutes


func _me() -> Node3D:
	return land.get_tree().get_first_node_in_group("player") as Node3D


## (stealth.gd, while you are in somebody's house) this one has you in plain view.
func saw(house: String, n: Node3D) -> void:
	if not _sees.has(house):
		if _sees.size() > 12:
			_sees.clear()
		_sees[house] = {}
	_sees[house][str(n.id)] = true


## Something is gone. seen = those who saw it done.
## thief: somebody else than you (null = you).
func note(what: String, at: Vector3, coins: int, owners: Array, seen: Array, house := "", thief: Node = null) -> Dictionary:
	if owners.is_empty() or coins <= 0:
		return {}
	var known: Array = seen.map(func(n: Node) -> String: return str(n.id))
	for id: String in _sees.get(house, {}):
		if not id in known:
			known.append(id)
	var t := {"what": what, "house": house, "island": land.gen.island_near(at), "x": at.x, "y": at.y, "z": at.z, "coins": coins, "minutes": _now(), "owners": owners.map(func(n: Node) -> String: return str(n.id)),
		"victim": str(owners[0].real_name), "seen": known, "state": "", "at": _now()}
	if thief:
		t.thief = str(thief.id)
		t.thief_name = str(thief.real_name)
	all.append(t)
	all = all.slice(-MOST)
	return t


func _npc(id: String) -> Node3D:
	for n: Node3D in land.get_tree().get_nodes_in_group("npc"):
		if n.id == id:
			return n
	return null


## A few times a second is more than enough (land.gd calls every 1.5 s).
func tick(me: Node3D) -> void:
	if all.is_empty():
		return
	var now := _now()
	for t: Dictionary in all.duplicate():
		if now - float(t.minutes) > FORGOTTEN:
			all.erase(t)
			continue
		match str(t.state):
			"":
				_missed(t, now)
			"found":
				_to_report(t, now)
			"reported":
				if now - float(t.at) > ASKING:
					_ask_round(t, me)


## Is an owner at the empty chest, or feeling for the purse?
func _missed(t: Dictionary, now: float) -> void:
	var since := now - float(t.minutes)
	for id: String in t.owners:
		var n := _npc(id)
		if n == null or n.knocked_out or n.aboard or not n.is_physics_processing():
			continue
		var at_it: bool = n.global_position.distance_to(Vector3(t.x, t.y, t.z)) < 6.0 if t.what != "purse" else since > 12.0
		if at_it and since > 1.5 and n.action in ["idle", "seek_talk", "approach", "watch", "follow"] and not (n.doing == "sleep" and n._abed):
			found(t, n)
			return
	if since > LATER:
		found(t, null)


## Now they know. who = the owner who sees it (null = it happened out of your sight).
func found(t: Dictionary, who: Node3D) -> void:
	t.state = "found"
	t.at = _now()
	var knew: bool = t.owners.any(func(id: String) -> bool: return id in t.seen)
	for id: String in t.owners:
		var n := _npc(id)
		if n:
			n.memory.remember("robbed_me" if knew else "robbed_at_home", str(t.get("thief", "player")) if knew else "someone", -30.0 if knew else -20.0)
	if who:
		who.say_line(say("knew" if knew and not t.has("thief") and _near_me(who) else {"purse": "found_purse", "counter": "found_counter"}.get(t.what, "found"), who, t), 6.0, false)
		if who._rig and not who.pastime.seated:
			who._rig.gesture("nervous")
		preload("res://src/view/happenings.gd").tell("theft", who.global_position, str(t.victim), false, [who])
	land.note("theft", Vector3(t.x, t.y, t.z), str(t.victim), false, [who] if who else [])


func _near_me(n: Node3D) -> bool:
	return _me() != null and n.global_position.distance_to(_me().global_position) < 20.0


## The owner goes to the nearest soldier and tells them; with nobody of the law about, it is told at the next post in time.
func _to_report(t: Dictionary, now: float) -> void:
	var key := str(t.owners[0])
	var owner: Node3D = null
	for id: String in t.owners:
		var n := _npc(id)
		if n and not n.knocked_out and n.is_physics_processing() and not n.aboard and not n.following:
			owner = n
			break
	if owner == null or now - float(t.at) > 300.0:
		if now - float(t.at) > 180.0:
			_reported(t, null, null)
		return
	if owner.action != "idle" or owner.doing == "sleep":
		return  # (in the morning, or once the fright is over)
	var best: Node3D = _going[key][1] if _going.has(key) and is_instance_valid(_going[key][1]) and not _going[key][1].knocked_out else null
	if best == null:
		for n: Node3D in land.get_tree().get_nodes_in_group("npc"):
			if n.role == "soldier" and n.is_physics_processing() and not n.out_of_it() and not n.has_meta("on_you") and n.global_position.distance_to(owner.global_position) < 170.0 and (best == null or n.global_position.distance_to(owner.global_position) < best.global_position.distance_to(owner.global_position)):
				best = n
	if best == null:
		return
	_going[key] = [t, best]
	var to := best.global_position
	if owner.global_position.distance_to(to) < 3.4:
		_going.erase(key)
		owner.remove_meta("outing")
		owner._update_routine()
		_reported(t, owner, best)
		return
	owner.set_meta("outing", {"id": "theft", "kind": "haul", "name": "", "x": to.x, "z": to.z, "look": to, "until": INF, "there": true})
	owner.pastime.stop(owner)
	owner._update_routine()


## The dead tell nobody, and miss nothing.
func died(id: String) -> void:
	for t: Dictionary in all.duplicate():
		t.seen.erase(id)
		t.owners.erase(id)
		if t.owners.is_empty():
			all.erase(t)


func _reported(t: Dictionary, owner: Node3D, soldier: Node3D) -> void:
	t.state = "reported"
	t.at = _now()
	var named: bool = t.owners.any(func(id: String) -> bool: return id in t.seen)
	if owner and soldier:
		owner.face_towards(soldier.global_position)
		soldier.face_towards(owner.global_position)
		owner.say_line(say("report_named" if named else "report", owner, t), 5.0, false)
		land.get_tree().create_timer(3.2, false).timeout.connect(func() -> void:
			if is_instance_valid(soldier) and not soldier.knocked_out:
				soldier.say_line(say("taken_named" if named else "taken", soldier, t), 4.5, false))
	if named:
		_named(t)


## The Marines ask about: who saw something, and will they say so?
func _ask_round(t: Dictionary, _player: Node3D) -> void:
	t.at = _now() + 1000000.0  # (asked once)
	for id: String in t.seen:
		var n := _npc(id)
		var tells: bool = posmod(hash([id, int(t.minutes)]), 100) < 55
		if n:
			if n.id in _me().crew or n.following:
				continue
			var like: float = n.memory.opinion_of("player")
			tells = Traits.of(n.traits, "honesty") * 0.8 + Traits.of(n.traits, "bravery") * 0.25 - like / 60.0 > 0.45
		if tells:
			if n and n.is_physics_processing() and not n.knocked_out and n.doing != "sleep":
				n.say_line(say("witness", n, t), 5.0, false)
			_named(t)
			return


## They know it was you: a price on it, here first (word travels as it does).
func _named(t: Dictionary) -> void:
	t.state = "named"
	if t.has("thief"):  # (not you this time: the Marines take whoever it was, and what they still have on them goes back)
		_taken_up(t)
		return
	var law: String = land.get_node("/root/Errands").law_of(t.island)
	for id: String in t.owners:
		var n := _npc(id)
		if n and not n.memory.has_about("robbed_me", "player"):
			n.memory.remember("robbed_me", "player", -30.0)
	for e: Dictionary in land.happened.get(t.island, []):
		if e.event == "theft" and Vector2(e.x - float(t.x), e.z - float(t.z)).length() < 2.0:
			e.by = "you"
	if law != "" and _me():
		_me().change_reputation(law, -clampf(3.0 + float(t.coins) / 250.0, 4.0, 15.0))


func _taken_up(t: Dictionary) -> void:
	var thief := _npc(str(t.thief))
	for id: String in t.owners:
		var n := _npc(id)
		if n and not n.memory.has_about("robbed_me", str(t.thief)):
			n.memory.remember("robbed_me", str(t.thief), -30.0)
	if thief == null or thief.out_of_it():
		return
	thief.set_meta("outlaw", true)
	var best: Node3D = null
	for n: Node3D in land.get_tree().get_nodes_in_group("npc"):
		if n.role == "soldier" and n.is_physics_processing() and not n.out_of_it() and n.foe == null and not n.has_meta("on_you") and n.global_position.distance_to(thief.global_position) < 120.0 and (best == null or n.global_position.distance_to(thief.global_position) < best.global_position.distance_to(thief.global_position)):
			best = n
	if best:
		best.foe = thief


# ---------------------------------------------------------------- owning up

## The thefts this person lost by.
func of(npc: Node) -> Array:
	return all.filter(func(t: Dictionary) -> bool: return str(npc.id) in t.owners and not t.has("thief"))


## "I took your savings": to the one it was taken from, or to somebody else. {ok, line} for the talk box.
func confess(npc: Node) -> Dictionary:
	var mine := of(npc)
	if not mine.is_empty():
		var t: Dictionary = mine[-1]
		if not str(npc.id) in t.seen:
			t.seen.append(str(npc.id))
		if t.state == "":
			t.state = "found"
			t.at = _now()
			land.note("theft", Vector3(t.x, t.y, t.z), str(t.victim), false, [npc])
		if not npc.memory.has_about("robbed_me", "player"):
			npc.memory.remember("robbed_me", "player", -30.0)
		return {"ok": false, "line": say("confess_mine", npc, t), "note": ""}
	var here: Array = all.filter(func(t: Dictionary) -> bool: return t.island == npc.island)
	if here.is_empty():
		return {"ok": false, "line": say("confess_nothing", npc, {"minutes": _now()}), "note": ""}
	var t: Dictionary = here[-1]
	if not str(npc.id) in t.seen:
		t.seen.append(str(npc.id))
	if t.state == "reported":
		t.at = _now()  # (they may well be asked)
	var sly: bool = Traits.of(npc.traits, "honesty") < 0.4
	if not sly:
		npc.memory.remember("heard_theft", "player", -8.0)
	return {"ok": false, "line": say("confess_sly" if sly else "confess_hers", npc, t), "note": ""}


## In the talk box: give it back.
func choices(npc: Node) -> Array:
	var out: Array = []
	for t: Dictionary in of(npc):
		if t.what == "counter" or _me().coins < int(t.coins):
			continue
		out.append({"text": npc.tr("I took your money. Here it is back. (%d coins)") % int(t.coins), "generic": t.state == "" and not str(npc.id) in t.seen, "call": give_back.bind(npc, t), "confirm": npc.tr("Give it back"), "item": Deal.box(npc, npc.tr("Give back what you took"), -int(t.coins))})
	return out.slice(0, 2)


func give_back(npc: Node, t: Dictionary) -> void:
	_me().coins -= int(t.coins)
	npc.coins += float(t.coins)
	all.erase(t)
	npc.memory.entries = npc.memory.entries.filter(func(e: Dictionary) -> bool: return not e.event in ["robbed_me", "robbed_at_home"])
	npc.memory.remember("gave_it_back", "player", -4.0)
	if npc.has_meta("quarrel"):
		preload("res://src/view/quarrels.gd").settle(npc)
	npc.get_node("/root/Errands")._box().close()
	npc.say_line(say("returned", npc, t), 6.0)


func save_state() -> Array:
	return all.duplicate(true)


func load_state(saved: Variant) -> void:
	all = []
	_going.clear()
	_sees.clear()
	for t: Variant in saved if saved is Array else []:
		if not t is Dictionary or not t.get("owners") is Array or not t.get("seen") is Array or not ["x", "y", "z", "coins", "minutes", "at"].all(func(k: String) -> bool: return t.get(k) is float or t.get(k) is int):
			continue
		if not str(t.get("state")) in ["", "found", "reported", "named"] or not str(t.get("what")) in ["chest", "purse", "counter"] or t.owners.is_empty():
			continue
		all.append({"what": str(t.what), "house": str(t.get("house", "")), "island": str(t.get("island", "")), "x": float(t.x), "y": float(t.y), "z": float(t.z), "coins": int(t.coins), "minutes": float(t.minutes), "at": float(t.at),
			"owners": t.owners.map(func(v: Variant) -> String: return str(v)), "seen": t.seen.map(func(v: Variant) -> String: return str(v)), "victim": str(t.get("victim", "somebody")).left(40), "state": str(t.state)})
		if t.get("thief") is String and t.thief != "":  # (somebody else did it)
			all[-1].thief = t.thief
			all[-1].thief_name = str(t.get("thief_name", "somebody")).left(40)
	all = all.slice(-MOST)
