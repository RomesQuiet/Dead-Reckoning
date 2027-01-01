extends Node
## The stories people live through with you (2026-12-30; rules src/sim/story.gd, words data/stories.json): a child of Errands. It finds
## what really happened on an island (a raid, a ship stolen, a killing, empty stores, a fight at sea...), lets whoever it befell come
## to you with it, and plays the scenes: people you talk to, places you search, somebody you follow, men who come for you, a captain you
## hail, somebody you take across. What you do turns the story (player.stories, saved); how it ends is kept in player.stories_told.
## Law of the game (ADR-020): the people, crews, coins and moves in it are real; what you find is what was lying there all along.

const Story := preload("res://src/sim/story.gd")
const Wrongs := preload("res://src/view/wrongs.gd")
const Deal := preload("res://src/view/deal.gd")
const Props := preload("res://src/view/props.gd")
const WorldGen := preload("res://src/sim/worldgen.gd")
const Save := preload("res://src/sim/save.gd")
const PARTS := ["", "Part I: What they say", "Part II: What they don't say", "Part III: What is true"]
const AT_ONCE := 3  ## stories you can be in at a time
const PER_ISLAND := 2  ## open on one island at a time
const HAIL := 8.0
const LATE := 4.0 * 1440.0  ## game minutes a scene waits before things move on without you
const NIGHT := [20.5, 5.0]

var _found := {}  ## island -> [game minute, [spark]] what there is to tell there
var _made := {}  ## spark key -> the story as it would begin
var _clues := {}  ## story key -> the node of what there is to find
var _tails := {}  ## story key -> {far, seen}
var _party := {}  ## story key -> raids party key
var _queue: Array = []  ## what waits for a calm moment: [story key, text, how]
var _hailed := -100000


func _E() -> Node:
	return get_parent()


func _me() -> Node3D:
	return _E()._player()


func _gen() -> Node:
	return _E()._gen()


func _now() -> float:
	return get_node("/root/World").clock.minutes


func _box() -> Node:
	return _E()._box()


func _say(title: String, text: String) -> void:
	get_node("/root/SaveGame").announce(title, text)


func forget() -> void:
	_found.clear()
	_made.clear()
	_clues.clear()
	_tails.clear()
	_party.clear()
	_queue.clear()
	_way.clear()
	_piles.clear()
	_old.clear()


# ---------------------------------------------------------------- what happened here

## Everybody with a name who lives on this island and is about.
func _folk(island: String) -> Array:
	return get_tree().get_nodes_in_group("npc").filter(func(n: Node) -> bool:
		return n.island == island and island != "" and not n.dead and not n.aboard and not n.has_meta("row") and not n.has_meta("deckhand") and not n.has_meta("pirate_of") and not n.has_meta("unit") and not n.has_meta("soldier_of") and n._stats.has("home"))


func _isle(island: String) -> Dictionary:
	for i: Dictionary in _gen().world.islands:
		if i.name == island:
			return i
	return {}


## The events of an island a story can grow from: [{spark, key, giver, words, crew?, x?, z?}]. Asked again every game hour.
func sparks(island: String) -> Array:
	var gen := _gen()
	if gen == null or island == "" or _isle(island).get("towns", []).is_empty():
		return []
	if _found.has(island) and _now() - float(_found[island][0]) < 60.0 and _now() >= float(_found[island][0]):
		return _found[island][1]
	var folk := _folk(island).filter(func(n: Node) -> bool: return not n.role in ["mentor", "brute"] and not n.id in _me().crew)
	var out: Array = []
	if folk.size() > Story.FEW:
		_from_wrongs(out, island, folk)
		_from_deaths(out, island, folk)
		_from_news(out, island, folk)
		_from_want(out, island, folk)
		_from_kin(out, island, folk)
		_from_debts(out, island, folk)
		_from_halves(out, island, folk)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.spark == "payer" and b.spark != "payer" or a.spark != "beaten" and b.spark == "beaten")  # (a beating is told where nothing worse happened)
	_found[island] = [_now(), out]
	return out


func _add(out: Array, island: String, spark: String, key: String, giver: Node, words := {}, crew := -1, at := Vector2.INF) -> void:
	key = "%s:%s:%s" % [spark, island, key]
	if giver == null or out.any(func(s: Dictionary) -> bool: return s.key == key or s.giver == giver.id or s.spark == spark):  # (two of a kind on one island: the newer one)
		return
	var s := {"spark": spark, "key": key, "giver": giver.id, "words": words, "crew": crew}
	if at.is_finite():
		s.merge({"x": at.x, "z": at.y})
	out.append(s)


## The one of them it befell, the same each time.
func _whom(folk: Array, key: String) -> Node:
	var best: Node = null
	var least := INF
	for n: Node in folk:
		var h := float(posmod(hash([n.id, key]), 1000)) - 250.0 * float(n.traits.get("curiosity", 0.5)) - (200.0 if n.role != "thug" else 0.0)
		if h < least:
			least = h
			best = n
	return best


func _from_wrongs(out: Array, island: String, folk: Array) -> void:
	var list: Array = _gen().wrongs.get(island, [])
	for i in range(list.size() - 1, -1, -1):
		var w: Dictionary = list[i]
		if _now() - float(w.minutes) > 30.0 * 1440.0 or _now() < float(w.minutes):
			continue
		var mine: Array = folk.filter(func(n: Node) -> bool: return Wrongs.of(_gen(), n) == w)
		var key := "%s%d_%d" % [w.kind, int(w.crew), int(w.minutes)]
		var giver := _whom(mine if not mine.is_empty() else folk, key)
		var v := Wrongs.words(giver, w)
		if int(w.crew) < 0:
			_add(out, island, "yours", key, giver)
		elif Story.book().sparks.has(w.kind) and not w.get("settled", false):
			_add(out, island, str(w.kind), key, giver, {"thing": v.thing, "good": _good(str(w.get("good", ""))) if str(w.get("good", "")) != "" else "cargo"}, int(w.crew))


func _good(id: String) -> String:
	return str(_E().goods.get(id, {}).get("name", id)).to_lower()


func _from_deaths(out: Array, island: String, folk: Array) -> void:
	var land: Node = _gen().get_node_or_null("Land")
	for e: Dictionary in land.happened.get(island, []) if land else []:
		if e.get("mine", false):
			continue
		if e.event == "fight" and str(e.who) == "":  # (a brawl you didn't see: somebody lay there afterwards)
			var key := "%d" % int(e.minutes)
			_add(out, island, "beaten", key, _whom(folk, key), {}, -1, Vector2(e.x, e.z))
		if e.event != "kill" or str(e.who) == "":
			continue
		var kin: Array = folk.filter(func(n: Node) -> bool: return n.id in e.get("kin", []).map(func(k: Variant) -> String: return str(k)))
		if not kin.is_empty():
			_add(out, island, "kill", str(e.who), kin[0], {"dead": str(e.who)}, int(e.get("crew", -1)), Vector2(e.x, e.z))


func _from_news(out: Array, island: String, folk: Array) -> void:
	var r: Dictionary = _E()._region_named(island)
	for n: Dictionary in r.get("news", []):
		if _now() - float(n.minutes) > 12.0 * 1440.0:
			continue
		var key := "%d" % int(n.minutes)
		var giver := _whom(folk, str(n.kind) + key)
		match str(n.kind):
			"battle":
				var crew := _crew_in(str(n.text))
				if not crew.is_empty() and not str(n.text).contains("raided"):
					_add(out, island, "wreckage" if posmod(hash([island, key]), 5) < 3 else "drift", key, giver, {}, int(crew.id))
			"order":
				if str(n.text).contains("turned pirate"):  # ("X and a few others took a sloop out of Y and turned pirate: the Z, they call themselves.")
					var crew := _crew_in(str(n.text))
					if not crew.is_empty():
						_add(out, island, "turned", key, giver, {}, int(crew.id))
			"revolt", "annexed":
				var power: Dictionary = _gen().ruler_of(r)
				if not power.is_empty():
					_add(out, island, "flag", key, giver, {"power": str(power.name)})
			"relief":
				_add(out, island, "relief", key, giver)


## The crew a piece of news speaks of, if it still sails ({} = none).
func _crew_in(text: String) -> Dictionary:
	return _gen().order.CrewNamed(text) if _gen().order else {}


func _from_want(out: Array, island: String, folk: Array) -> void:
	var times: Array = _gen().times_of(island)
	if "starving" in times or "hungry" in times:
		_add(out, island, "hunger", "%d" % int(_now() / 1440.0 / 10.0), _whom(folk, "hunger"))


func _from_kin(out: Array, island: String, folk: Array) -> void:
	for n: Node in folk:
		for id: Variant in n.family:
			var kin: Node = _who(str(id))
			if kin and kin.island != island and kin.island != "" and not kin.dead and not _isle(kin.island).get("towns", []).is_empty():
				_add(out, island, "kin", str(id), n, {"rel": "sister" if _woman(kin) else "brother"})
				return


## Somebody owes somebody more than small change (the debts people really have: src/sim/living.gd).
func _from_debts(out: Array, island: String, folk: Array) -> void:
	for n: Node in folk:
		for to: String in n.debts:
			var giver := _who(to)
			if float(n.debts[to]) >= 60.0 and giver and giver in folk:
				_add(out, island, "buttons", "%s_%s" % [n.id, to], giver, {"debtor": n.real_name, "owed": str(int(n.debts[to])), "_debtor": n.id})
				return


## Three sawn coins found: the story behind the stories (one a world). The fist is a captain this island has on its board, the
## biggest but the sea rulers; who tells you is somebody you stood by before, if one lives here.
func _from_halves(out: Array, island: String, folk: Array) -> void:
	if _me().story_halves < 3 or _me().stories_told.keys().any(func(k: String) -> bool: return k.begins_with("payer")) or _me().stories.keys().any(func(k: String) -> bool: return k.begins_with("payer")):
		return
	var best := {}
	for c: Dictionary in _gen().board_posters(island):
		var info: Dictionary = _gen().order.CrewInfo(int(c.id)) if c.has("id") and _gen().order else {}
		if not info.is_empty() and str(info.ship) != "" and str(info.tier) != "ruler" and (best.is_empty() or float(info.bounty) > float(best.bounty)):
			best = info
	if best.is_empty():
		return
	var known: Array = folk.filter(func(n: Node) -> bool: return _me().story_people.get(n.id, "") == "helped")
	_add(out, island, "payer", "one", known[0] if not known.is_empty() else _whom(folk, "halves"), {}, int(best.id))


func _woman(n: Node) -> bool:
	return str(n._stats.get("model", "")).get_file().begins_with("Female")


func _who(id: String) -> Node3D:
	return _E().QuestWorld._person(get_tree(), id)


func _person(n: Node, giver: Node, folk: Array) -> Dictionary:
	var alone: bool = folk.filter(func(o: Node) -> bool: return o.role == n.role).size() < 2  # (the only trader stays, whatever they did)
	var home := Vector3(n._stats.home[0], float(n._stats.get("home_y", 0.0)), n._stats.home[1])
	return {"knew": str(_me().story_people.get(n.id, "")), "id": n.id, "name": n.real_name, "role": n.role, "island": n.island, "woman": _woman(n), "traits": n.traits.duplicate(), "coins": float(n.coins), "street": _gen().street_at(home),
		"likes": n.memory.opinion_of(giver.id), "owes": float(n.debts.values().reduce(func(a: float, b: Variant) -> float: return a + float(b), 0.0)),
		"keep": n.role in ["mentor", "brute"] or n.role in ["trader", "navigator"] and alone or n.id in _me().crew}


## The story this event would become (worked out once). {} = not here, not with these people.
func story_of(sp: Dictionary) -> Dictionary:
	if _made.has(sp.key):
		return _made[sp.key]
	_made[sp.key] = {}
	var giver := _who(sp.giver)
	if giver == null:
		return {}
	var folk := _folk(giver.island)
	var kin: Node = null
	if sp.spark == "kin":
		kin = _who(str(sp.key).get_slice(":", 2))
	var there := ""
	for i: Dictionary in _E()._near_islands(giver, 8):
		if kin == null and _folk(i.name).size() >= 3 and not i.get("towns", []).is_empty():
			there = i.name
			break
	if kin:
		there = kin.island
	if there == "":
		return {}
	var f := {"giver": _person(giver, giver, folk), "folk": folk.map(func(n: Node) -> Dictionary: return _person(n, giver, folk)), "abroad": [there, _folk(there).map(func(n: Node) -> Dictionary: return _person(n, giver, []))], "crew": {}, "words": sp.words}
	if kin:
		f.kin = _person(kin, giver, folk)
	if sp.words.has("_debtor"):
		var d := _who(str(sp.words._debtor))
		if d == null:
			return {}
		f.debtor = _person(d, giver, folk)
	if int(sp.crew) >= 0 and _gen().order:
		var c: Dictionary = _gen().order.CrewInfo(int(sp.crew))
		if c.is_empty() or str(c.ship) == "":
			if Story.book().sparks[sp.spark].did.contains("{crew}"):
				return {}  # (that crew is gone: nothing left to find out about it)
		else:
			f.crew = {"id": int(c.id), "name": str(c.name), "captain": str(c.captain.name)}
	var s := Story.begin(sp.spark, f, hash([int(_gen().world.seed), sp.key]))
	if s.is_empty():
		return {}
	s.key = sp.key
	s.reward = mini(int(s.reward), int(giver.coins * 0.5 + _E().Books.purse(_E()._region(giver)) * _E().Books.SHARE))  # (nobody promises what isn't there)
	_event_spot(s, sp)
	_made[sp.key] = s
	return s


## The story this person would tell you about now, or {}.
func offer(npc: Node) -> Dictionary:
	var p := _me()
	if p == null or not "stories" in p or p.stories.size() >= AT_ONCE or npc.island == "":
		return {}
	var open := 0
	for sp: Dictionary in sparks(npc.island):
		if p.stories.has(sp.key) or p.stories_told.has(sp.key):
			continue
		open += 1
		if open > PER_ISLAND:
			break
		if sp.giver == npc.id:
			var s := story_of(sp)
			if not s.is_empty():
				return s
			open -= 1
	return {}


func calls(npc: Node) -> bool:
	return not offer(npc).is_empty()


# ---------------------------------------------------------------- places

func _event_spot(s: Dictionary, sp: Dictionary) -> void:
	var isl := _isle(s.v.home)
	var town: Dictionary = isl.towns[0]
	var c := Vector2(town.pos[0], town.pos[1])
	var kind: String = Story.book().sparks[s.spark].at
	var at := c + Vector2(3.0, 4.0)
	var name := "the square of %s" % s.v.home
	match kind:
		"dock", "beach":
			if isl.has("dock"):
				var d := Vector2(isl.dock[0], isl.dock[1])
				at = d + (c - d).normalized() * (9.0 if kind == "dock" else 26.0) + (c - d).normalized().orthogonal() * (0.0 if kind == "dock" else 18.0)
				name = "the quay of %s" % s.v.home if kind == "dock" else "the beach by the quay of %s" % s.v.home
		"event":
			if sp.has("x"):
				at = Vector2(sp.x, sp.z)
			name = "the spot where %s died" % s.v.get("dead", "somebody")
		"store":
			for n: Node in _folk(s.v.home):
				if n.role == "trader":
					var front: Vector3 = _gen().get_node("TradePosts").spot(n, "store")
					at = Vector2(front.x, front.z) + Vector2(2.5, 2.5) if front.is_finite() else Vector2(n._home.x, n._home.z)
					break
			name = "the store of %s" % s.v.home
	s.event_at = [at.x, at.y]
	s.v.spot = name


## Somewhere out of town that people here have a name for.
func _wild(s: Dictionary) -> Dictionary:
	var giver := _who(s.cast.giver.id)
	var isl := _isle(s.v.home)
	var town: Dictionary = isl.towns[0]
	var c := Vector2(town.pos[0], town.pos[1])
	var land: Node = _gen().get_node_or_null("Land")
	if giver and land:
		var list: Array = land.features(giver).filter(func(g: Dictionary) -> bool:
			var d := c.distance_to(Vector2(g.pos.x, g.pos.z))
			return d > float(town.radius) * 0.8 and d < float(town.radius) + 420.0 and _gen().terrain.terrain.height(g.pos.x, g.pos.z) > 0.6 and _level(Vector2(g.pos.x, g.pos.z)))
		if not list.is_empty():
			var g: Dictionary = list[posmod(hash([int(s.seed), int(s.n), "wild"]), list.size())]
			return {"x": g.pos.x, "z": g.pos.z, "name": land._the(str(g.name))}
	for k in 12:  # (nothing with a name: the last houses)
		var at := c + Vector2.from_angle(float(posmod(hash([int(s.seed), int(s.n), k]), 628)) / 100.0) * (float(town.radius) + 40.0)
		if _gen().terrain.terrain.height(at.x, at.y) > 0.8 and _level(at):
			return {"x": at.x, "z": at.y, "name": "the open ground %s of the last houses" % WorldGen.compass(at - c)}
	return {"x": c.x + 5.0, "z": c.y + 5.0, "name": "the back of the square"}


## Ground people can stand on, be held on and walk home from (a captive sat on a mountainside nobody could come down from).
func _level(at: Vector2) -> bool:
	var ground: RefCounted = _gen().terrain.terrain
	var here: float = ground.height(at.x, at.y)
	for k in 16:
		var far := 4.0 if k < 8 else 8.0
		var p := at + Vector2.from_angle(k * TAU / 8.0) * far
		if absf(ground.height(p.x, p.y) - here) > far * 0.6:
			return false
	return true


## Off the shore, where the sea is a dive deep.
func _deep(s: Dictionary) -> Vector2:
	var isl := _isle(s.v.home)
	var c := Vector2(isl.pos[0], isl.pos[1])
	var from := Vector2(isl.dock[0], isl.dock[1]) if isl.has("dock") else Vector2(isl.towns[0].pos[0], isl.towns[0].pos[1])
	var ground: RefCounted = _gen().terrain.terrain
	var best := from
	for k in 24:
		var way := (from - c).normalized().rotated((k / 2 + 1) * 0.16 * (1.0 if k % 2 else -1.0))
		var d := from.distance_to(c) * 0.6
		while d < float(isl.radius) * 1.5:
			var at := c + way * d
			var h: float = ground.height(at.x, at.y)
			if h < -4.5 and h > -8.5:
				return at
			if h < -2.5:
				best = at
			d += 9.0
	return best


func _place_of(s: Dictionary, what: String) -> Vector2:
	match what.get_slice(":", 0):
		"deep":
			return _deep(s)
		"inside":
			return _place_of(s, "home:" + what.get_slice(":", 1))
		"event":
			return Vector2(s.event_at[0], s.event_at[1])
		"wild":
			return Vector2(s.wild.x, s.wild.z)
		"home":
			var n := _who(s.cast[what.get_slice(":", 1)].id)
			if n:
				return Vector2(n._stats.home[0], n._stats.home[1]) + Vector2(1.2, 1.2)
		"store":
			for n: Node in _folk(s.v.home):
				if n.role == "trader":
					var f: Vector3 = _gen().get_node("TradePosts").spot(n, "store")
					return Vector2(f.x, f.z) + Vector2(2.5, 2.5) if f.is_finite() else Vector2(n._home.x, n._home.z)
	return Vector2(s.event_at[0], s.event_at[1])


# ---------------------------------------------------------------- talking

## What you can say to this person because of a story: first of all choices.
func choices(npc: Node) -> Array:
	var out: Array = []
	var p := _me()
	if p == null or not "stories" in p:
		return out
	for key: String in p.stories:
		var s: Dictionary = p.stories[key]
		var sc: Dictionary = s.scene
		if sc.is_empty() or sc.who == "" or s.cast.get(sc.who, {}).get("id", "") != npc.id:
			continue
		if sc.do == "talk" and not (sc.night and not _night()):
			out.append({"text": tr("About %s.") % s.v.event, "call": _talk.bind(key, npc)})
		elif sc.do == "escort" and not sc.get("aboard", false) and not sc.get("fetched", false):
			out.append({"text": tr("Get your things: we sail for %s.") % s.v[sc.to], "call": _aboard.bind(key, npc), "confirm": tr("Take them aboard"),
				"item": Deal.box(_E(), str(s.title), 0, Deal.person(npc) + [[tr("To"), str(s.v[sc.to])]])})
	var new := offer(npc)
	if not new.is_empty():
		out.append({"text": "Something is eating at you. What is it?", "call": _open.bind(new, npc)})
	return out


func _open(s: Dictionary, npc: Node) -> void:
	_box().menu("%s:  %s" % [npc.display_name, s.open] + "\n" + tr("A story begins: %s") % s.title, [
		{"text": "I'll find out.", "confirm": tr("Take it on"), "item": Deal.box(_E(), str(s.title), 0, [[tr("Asked by"), str(npc.real_name)], [tr("In it for you"), tr("up to %d coins") % int(s.reward) if int(s.reward) > 0 else tr("nothing")]], tr("Nobody knows how it ends. You can be wrong.")),
			"call": func() -> void:
				_box().close()
				npc.say_line(Story.pick(int(s.seed), "thanks", ["Then I'm not alone with it any more.", "Good. Don't trust anybody who's nice to you.", "Start where it happened. And don't say my name too loud."]), 5.0)
				begin(s)},
		{"text": "Not now.", "call": _box().close}], npc)


## It starts (also for tests and the cheat).
func begin(s: Dictionary) -> void:
	var p := _me()
	s = s.duplicate(true)
	s.began = _now()
	s.log.append(Story.fill(str(Story.book().sparks[s.spark].note), s.v))
	p.stories[s.key] = s
	_made.erase(s.key)
	_next(s)
	_say(str(s.title), tr(PARTS[1]))


func _talk(key: String, npc: Node) -> void:
	var s: Dictionary = _me().stories[key]
	_show(s, "%s:  %s" % [npc.display_name, s.scene.say], npc)


## A scene's words and what you can answer. speaker = who says it (null = it is only for your eyes).
func _show(s: Dictionary, text: String, speaker: Node, how := "") -> void:
	var list: Array = []
	var p := _me()
	for c: Dictionary in Story.choices(s) if how == "" else []:
		var item := {"text": c.t}
		var ok := true
		for n: String in c.get("need", []):
			if n.begins_with("coins:"):
				ok = ok and p.coins >= int(n.substr(6))
				item.merge({"confirm": tr("Pay"), "item": Deal.box(_E(), str(s.title), -int(n.substr(6)))}, true)
			elif n == "sum":
				ok = ok and int(s.v.sum) > 0
				item.merge({"confirm": tr("Give it"), "item": Deal.box(_E(), str(s.title), -int(s.v.sum))}, true)
			elif n == "food":
				var food: String = _E().Trade.any_food(_E().items, p.bag)
				ok = ok and food != ""
				if ok:
					item.merge({"confirm": tr("Give it"), "item": Deal.box(_E(), str(s.title), 0, [[tr("You give"), tr(_E().items.items[food].name)]])}, true)
		if not ok:
			continue
		if c.has("ask"):
			item.call = func() -> void:
				var faces: Array = Story.faces(s).map(func(f: Dictionary) -> Dictionary: return {"text": f.t, "call": _answer.bind(s, f, speaker, "")})
				_box().menu(tr("Whom will you face?"), faces, null, str(s.title))
		else:
			item.call = _answer.bind(s, c, speaker, how)
		list.append(item)
	if list.is_empty():
		list.append({"text": "I see." if speaker else "Go on.", "call": _answer.bind(s, {}, speaker, how)})
	_box().menu(text, list, speaker, str(s.title))


func _answer(s: Dictionary, c: Dictionary, speaker: Node, how: String) -> void:
	_box().close()
	c = c.duplicate(true)
	if c.has("id"):
		c.merge(Story.accuse(s, c), true)
		var them := _who(str(c.id))
		if them and c.has("hurt"):
			them.memory.remember("thought_ill_of_me", "player", float(c.hurt))
		if c.has("like") and _who(s.cast.giver.id):
			_who(s.cast.giver.id).memory.remember("was_hard_on_me", "player", float(c.like))
	var line: String = str(c.get("say", ""))
	if line != "" and is_instance_valid(speaker) and speaker.has_method("say_line"):
		speaker.say_line(line, clampf(line.length() * 0.06, 4.0, 14.0))
	_finish(s, c, how)
	if line != "" and is_instance_valid(speaker) and not speaker.has_method("say_line"):  # (a ship: her captain's words float over her)
		_box().menu("\"%s\"" % line, [{"text": "Close", "call": _box().close}], speaker)


## A scene is over: what it did is done, and the next one is chosen.
func _finish(s: Dictionary, c: Dictionary = {}, how := "") -> void:
	_drop(s.key)
	var part := int(s.act)
	for f: Array in Story.done(s, c, how):
		_do(s, f)
	if Story.has(s, "stays") and Story.has(s, "told") and s.truth == "hand" and _who(s.cast.giver.id) and float(s.cast.giver.traits.get("kindness", 0.5)) < 0.45 and not Story.has(s, "grudge"):
		s.flags.append("grudge")
		_who(s.cast.giver.id).memory.remember("wronged_me", s.cast.culprit.id, -60.0)  # (it is theirs now: they may ask somebody for worse)
	_me().gain_xp("favour", 0.5)
	_next(s)
	if not s.over and int(s.act) > part:
		_say(str(s.title), tr(PARTS[int(s.act)]))


func _next(s: Dictionary) -> void:
	_words(s)
	var sc := Story.next(s, gone(s))
	if s.over:
		_end(s)
		return
	sc.since = _now()
	sc.due = _now() + LATE * (2.0 if Story.book().scenes[sc.id].get("far", false) or sc.do in ["escort", "sea"] else 1.0)
	if sc.do == "wait":
		sc.until = _now() + float(sc.hours) * 60.0
	if sc.at != "" and sc.do in ["search", "talk", "break", "loot", "free", "burn", "dive"]:
		var at := _place_of(s, sc.at)
		sc.x = at.x
		sc.z = at.y
	if sc.do == "sting":
		_three_places(s)
	get_node("/root/SaveGame").hint(str(s.title), (str(sc.why) + "\n" if sc.get("why", "") != "" else "") + str(sc.goal))


## The words that change as you go: a place, where the crew was last seen, what somebody could pay.
func _words(s: Dictionary) -> void:
	if not s.has("wild") or not Story.book().scenes.get(s.then, {}).get("same_place", false):  # (a chain stays at its place)
		s.wild = _wild(s)
	s.v.place = s.wild.name
	if not s.crew.is_empty() and _gen().order:
		var info: Dictionary = _gen().order.CrewInfo(int(s.crew.id))
		s.v.where = Wrongs._where(_gen(), info) if not info.is_empty() else "gone, they say"
	s.v.sum = str(_sum(s))


func _sum(s: Dictionary) -> int:
	if s.truth == "you":
		return int(_me().coins * 0.5)
	var n := _who(str(s.cast.culprit.id)) if s.truth in ["hand", "giver"] else null
	return int(n.coins * 0.4) if n else 0


## Who can't play their part any more.
func gone(s: Dictionary) -> Array:
	var out: Array = []
	for role: String in s.cast:
		var id: String = str(s.cast[role].get("id", ""))
		if id == "" or id.begins_with("crew:"):
			continue
		var n := _who(id)
		if n == null or n.dead or n.gone:
			out.append(role)
	if not s.crew.is_empty():
		var info: Dictionary = _gen().order.CrewInfo(int(s.crew.id)) if _gen().order else {}
		if info.is_empty() or str(info.ship) == "":
			out.append("crew")
	return out


# ---------------------------------------------------------------- what a scene does to the world

func _do(s: Dictionary, f: Array) -> void:
	var p := _me()
	var who := func(role: String) -> Node3D: return _who(str(s.cast.get(role, {}).get("id", "")))
	match str(f[0]):
		"coins":  # (out of your purse, into theirs)
			var n := mini(-int(f[1]), int(p.coins))
			p.coins -= n
			if f[2] != "" and who.call(f[2]):
				who.call(f[2]).coins += float(n)
			else:
				_E().Books.give(_E()._region_named(s.v.home), float(n))
		"bribe":
			var from: Node3D = who.call(f[1])
			var n := mini(_sum(s), int(from.coins)) if from else 0
			if n > 0:
				from.coins -= float(n)
				p.coins += n
		"repay":
			var n := mini(int(s.v.sum), int(p.coins))
			p.coins -= n
			_E().Books.give(_E()._region_named(s.v.home), float(n))
		"mend":
			var from: Node3D = who.call("culprit")
			if from:
				var n := floorf(from.coins * 0.5)
				from.coins -= n
				if who.call("giver"):
					who.call("giver").coins += n
				else:
					_E().Books.give(_E()._region_named(s.v.home), n)
		"food":
			var food: String = _E().Trade.any_food(_E().items, p.bag)
			if food != "":
				_E().Trade.take(p.bag, food)
				if who.call(s.scene.who):
					who.call(s.scene.who).ate_day = get_node("/root/World").clock.day()
		"like":
			if who.call(f[1]):
				who.call(f[1]).memory.remember("was_good_to_me" if float(f[2]) > 0.0 else "was_hard_on_me", "player", float(f[2]))
		"grudge":
			if who.call(f[1]) and who.call(f[2]):
				who.call(f[1]).memory.remember("wronged_me", str(s.cast[f[2]].id), float(f[3]))
		"rep":
			var law: String = _E().law_of(s.v.home)
			if law != "":
				p.change_reputation(law, float(f[1]))
		"exile", "jail":
			if who.call(f[1]):
				_moves().append([str(s.cast[f[1]].id), s.v.abroad])
		"crewpay":  # (out of the crew's own chest)
			var info: Dictionary = _gen().order.CrewInfo(int(s.crew.id))
			var n := mini(int(info.get("coins", 0)), int(f[1]))
			if n > 0:
				_gen().order.GivePurse(int(s.crew.id), -float(n), "", 0.0)
				p.coins += n
		"return":
			if who.call(f[1]):
				_moves().append([str(s.cast[f[1]].id), s.v.abroad])
		"truce":
			_truce(s)


## A crew's word to leave an island alone (src/view/raids.gd keeps it).
func _truce(s: Dictionary) -> void:
	if not s.crew.is_empty():
		_me().truces["%d" % int(s.crew.id)] = str(s.v.home)


## Those who have to leave an island do it when you don't stand beside them.
func _moves() -> Array:
	return _me().story_moves


func _move_on() -> void:
	for m: Array in _moves().duplicate():
		var n := _who(str(m[0]))
		if n == null or n.dead or n.aboard or n.island == str(m[1]):
			_moves().erase(m)
		elif n.global_position.distance_to(_me().global_position) > 90.0:
			_moves().erase(m)
			_gen().settle(n, str(m[1]), _now())


# ---------------------------------------------------------------- once a second

func _night() -> bool:
	var h: float = get_node("/root/World").clock.hour()
	return h >= NIGHT[0] or h < NIGHT[1]


func _calm() -> bool:
	var p := _me()
	return not _box().is_open() and not get_tree().paused and p.health.current > 0 and not p.swimming and not get_tree().get_nodes_in_group("enemy").any(func(n: Node3D) -> bool: return n.global_position.distance_to(p.global_position) < 25.0)


## A scene's words wait for a calm moment. Once a scene, whoever saw it first.
func _told(s: Dictionary, text: String, how: String) -> void:
	if not _queue.any(func(q: Array) -> bool: return q[0] == s.key):
		_queue.append([s.key, text, how, int(s.n)])


func tick() -> void:
	var p := _me()
	if p == null or _gen() == null or not "stories" in p:
		return
	_queue = _queue.filter(func(q: Array) -> bool: return p.stories.has(q[0]) and int(p.stories[q[0]].n) == int(q[3]))  # (that scene is over)
	if _box().is_open():
		return
	_move_on()
	_on_their_way()
	_clear_away(p)
	_echo_tick(p)
	if not _queue.is_empty() and _calm():
		var q: Array = _queue.pop_front()
		if p.stories.has(q[0]) and int(p.stories[q[0]].n) == int(q[3]):
			_show(p.stories[q[0]], q[1], null, q[2])
			return
	for key: String in p.stories.keys():
		if _run.get(key, {}).get("caught", false) and _queue.any(func(q: Array) -> bool: return q[0] == key):
			continue
		var s: Dictionary = p.stories.get(key, {})
		if s.is_empty() or s.scene.is_empty() or _queue.any(func(q: Array) -> bool: return q[0] == key):
			continue
		if _turned(s):
			continue
		if _now() > float(s.scene.get("due", INF)):
			_late(s)
			continue
		_play(p, s)
	_hail(p)


## Somebody in it died, or the crew is no more.
func _turned(s: Dictionary) -> bool:
	var out := gone(s)
	var sc: Dictionary = s.scene
	for role: String in out:
		if role == "culprit" and s.truth != "hand" or role in ["third", "blamed"]:
			continue
		if sc.do == "fight" and sc.who == role:  # (they died in the very fight: _play tells it)
			continue
		var line := Story.turn(s, role)
		if line == "":
			continue
		_say(str(s.title), line)
		var d: Dictionary = Story.book().scenes[sc.id]
		if s.then != "" or sc.who == role or role == "crew" and (d.get("need_crew", false) or sc.id == "confront_captain"):
			_drop(s.key)
			if sc.id == "confront_captain" or sc.id in ["last_sea", "trap"]:
				s.then = "tell"
			_next(s)
			return true
	return false


## You let it lie for days: things move without you.
func _late(s: Dictionary) -> void:
	s.scene.due = INF
	if s.scene.id == "confront" and s.truth == "hand":
		_say(str(s.title), Story.turn_line(s, "culprit_runs"))
		_moves().append([str(s.cast.culprit.id), s.v.abroad])
		s.then = "runaway"
		_next(s)
	else:
		_say(str(s.title), Story.turn_line(s, "slow"))


func _on(p: Node3D, island: String) -> bool:
	return p.get("_boat") == null and _gen().island_on(p.global_position) == island


func _play(p: Node3D, s: Dictionary) -> void:
	var sc: Dictionary = s.scene
	var who := _who(str(s.cast.get(sc.who, {}).get("id", ""))) if sc.who != "" else null
	match str(sc.do):
		"talk":
			if sc.at == "wild" and who and _night() and _on(p, s.v.home) and not who.has_meta("outing"):  # (they wait for you out there)
				_send(who, Vector2(sc.x, sc.z), 420.0)
		"search", "break", "dive":
			_lay(p, s)
		"loot":
			if _guarded(p, s):
				_lay(p, s)
		"free":
			_captive(p, s, who)
		"burn":
			if _guarded(p, s):
				_stacks(p, s)
		"walk":
			_walk(p, s, who)
		"chase":
			_chase(p, s, who)
		"sting":
			_sting(p, s)
		"tail":
			_tail(p, s, who)
		"fight":
			if who and not who.hunts and not who.out_of_it() and p.get("_boat") == null and who.is_physics_processing() and who.global_position.distance_to(p.global_position) < 13.0 and who.sees(p.global_position):
				who.say_line(Story.pick(int(s.seed), "draw", ["You! Yes, you. Come here.", "I've been waiting for you.", "No more words. Not one."]), 3.5)
				who.hunts = true
			elif who and who.out_of_it() and _now() - float(sc.since) > 1.0:  # (they give in and talk; or they are dead, and only their pockets do)
				who.hunts = false
				_told(s, sc.get("killed", sc.say) if who.dead else sc.say, "killed" if who.dead else "down")
			elif who == null and s.scene.has("killed") and _now() - float(sc.since) > 1.0:
				_told(s, sc.killed, "killed")
		"ambush":
			_ambush(p, s, who)
		"sail":
			if _on(p, s.v[sc.at]):
				_told(s, sc.say, "")
		"escort":
			if who and sc.get("fetched", false):
				if who.aboard:
					sc.aboard = true
				elif not sc.get("aboard", false) and who.global_position.distance_to(p.global_position) > 130.0:  # (you went on without them)
					sc.erase("fetched")
					who.following = false
					who._update_routine()
			if who and sc.get("aboard", false) and not who.aboard and who.global_position.distance_to(p.global_position) > 130.0:  # (left behind on the way: home by the next ship)
				sc.erase("aboard")
				sc.erase("fetched")
				preload("res://src/view/voyages.gd").leave_you(_gen(), who)
			if who and (sc.get("aboard", false) or sc.get("fetched", false)) and _on(p, s.v[sc.to]):
				_E().QuestWorld._ashore(_E(), p, who, s.v[sc.to])
				if sc.id == "bring_kin":
					_do(s, ["return", "kin"])
				_told(s, sc.say, "")
		"wait":
			if _now() >= float(sc.until) and p.get("_boat") == null:
				_told(s, sc.say, "")
		"moment":
			if _now() - float(sc.since) > 20.0 and _on(p, s.v.home) and not _gen().town_at(p.global_position).is_empty():
				if sc.id == "mob":
					_gather(s)
				_told(s, sc.say, "")


## A crowd: whoever is about in the street comes to stand round them.
func _gather(s: Dictionary) -> void:
	var them := _who(str(s.cast.herring.id))
	if them == null:
		return
	var k := 0
	for n: Node3D in _folk(s.v.home):
		if n != them and n.is_physics_processing() and n.action == "idle" and n.doing in ["work", "stroll"] and not n.has_meta("outing") and n.global_position.distance_to(them.global_position) < 70.0 and k < 9:
			_send(n, Vector2(them.global_position.x, them.global_position.z) + Vector2.from_angle(k * 0.7) * 3.4, 25.0)
			k += 1


func _send(n: Node3D, at: Vector2, minutes: float) -> void:
	n.set_meta("outing", {"id": "told", "kind": "", "name": "", "x": at.x, "z": at.y, "look": Vector3(at.x, 0, at.y), "until": _now() + minutes, "there": true, "told": true, "stay": true})
	n._update_routine()


func _drop(key: String) -> void:
	for n: Variant in _guards.get(key, []):  # (hired hands go home; a crew's men stay by their fire: raids.gd)
		if is_instance_valid(n) and not n.has_meta("pirate_of"):
			n.hunts = false
			n.remove_meta("outing")
			n._update_routine()
	_guards.erase(key)
	_run.erase(key)
	for n: Variant in _piles.get(key, []):
		if is_instance_valid(n):
			n.remove_from_group("interactable")
			_old.append(n)
	_piles.erase(key)
	var left: Dictionary = _me().stories.get(key, {}).get("scene", {})
	if left.get("do", "") == "free" and str(left.get("who", "")) != "":  # (nobody holds the captive there any longer)
		var held := _who(str(_me().stories[key].cast.get(left.who, {}).get("id", "")))
		if held and held.get_meta("outing", {}).get("told", false):
			_way.erase(held.id)
			held.remove_meta("outing")
			held.pastime.stop(held)
			held._update_routine()
	for good: String in left.get("stock", {}):  # (what you left whole is theirs, and so the island's, again)
		_E().Books.store(_E()._region_named(str(_me().stories[key].v.home)), good, float(left.stock[good]))
	left.erase("stock")
	if _tails.has(key):
		_tails.erase(key)
	var had: Variant = _clues.get(key)
	_clues.erase(key)
	if is_instance_valid(had):
		had.remove_from_group("interactable")
		_old.append(had)


var _old: Array = []  ## things of a scene that is over: they stay as long as you are about


func _clear_away(p: Node3D) -> void:
	for n: Variant in _old.duplicate():
		if not is_instance_valid(n):
			_old.erase(n)
		elif n.global_position.distance_to(p.global_position) > 90.0:
			n.queue_free()
			_old.erase(n)


var _guards := {}  ## story key -> those who watch the place
var _piles := {}  ## story key -> the stacks to burn
var _run := {}  ## story key -> {from, t} a chase


## The place is watched: the crew's own men round a fire, or toughs of the island who took coins for it. True once they are there.
func _guarded(p: Node3D, s: Dictionary) -> bool:
	var sc: Dictionary = s.scene
	var at := Vector2(float(sc.x), float(sc.z))
	var d := at.distance_to(Vector2(p.global_position.x, p.global_position.z))
	var had: Array = _guards.get(s.key, []).filter(func(n: Variant) -> bool: return is_instance_valid(n) and n.is_inside_tree())
	if had.is_empty() and not sc.get("beaten", false) and s.crew.is_empty() and not _guards.has(s.key) and _on(p, s.v.home):  # hired hands set out as soon as there is something to watch
		had = _toughs(s, at)
		_guards[s.key] = had
	if d > 150.0:
		return false
	if had.is_empty() and not sc.get("beaten", false):
		if d < 28.0 or not _gen().ground_ready(at.x, at.y):  # (nobody pops up beside you)
			return _guards.has(s.key)
		if not s.crew.is_empty() and spawn_men(p, int(s.crew.id), s.key, 0.0, at + Vector2(3.5, 0.0), "camp"):
			had = _gen().get_node("OrderShips/Raids").parties[_party[s.key]].bodies.duplicate()
			_party.erase(s.key)
		else:
			had = _toughs(s, at)
		_guards[s.key] = had
	var up: Array = had.filter(func(n: Node3D) -> bool: return not n.out_of_it())
	if up.is_empty() and not had.is_empty():
		sc.beaten = true
	for n: Node3D in up:
		var near := n.global_position.distance_to(p.global_position)
		if near < 17.0 and n.sees_you() and not n.hunts and not n.has_meta("let_be"):
			n.say_line(Story.pick(int(s.seed) + n.get_instance_id(), "guard", ["Hey! Who's there?", "You're not supposed to be here.", "It's that one! Get them!"]), 3.0)
			for o: Node3D in up:
				if o.global_position.distance_to(n.global_position) < 18.0:
					o.hunts = true
	return true


## Up to three rough people of the island, really sent there.
func _toughs(s: Dictionary, at: Vector2) -> Array:
	var cast: Array = s.cast.values().map(func(c: Dictionary) -> String: return str(c.get("id", "")))
	var able: Array = _folk(s.v.home).filter(func(n: Node3D) -> bool:
		return not n.out_of_it() and not n.id in cast and not n.role in ["mentor", "brute", "trader", "soldier", "official"] and not n.following and not n.id in _me().crew and n.global_position.distance_to(_me().global_position) > 45.0)
	able.sort_custom(func(a: Node3D, b: Node3D) -> bool: return float(a.traits.get("aggression", 0.5)) > float(b.traits.get("aggression", 0.5)))
	var out: Array = able.slice(0, 3)
	for k in out.size():
		_put_at(out[k], at + Vector2.from_angle(k * 2.1) * 3.5, 600.0)
	return out


var _way := {}  ## person id -> {at, due (game minute), n}: sent somewhere, out of your sight


## They go there: on their own feet if you could see them, else by the clock: there once they have had the time to walk it, and never
## before your eyes (ADR-023).
func _put_at(n: Node3D, at: Vector2, minutes: float) -> void:
	_send(n, at, minutes)
	var far := Vector2(n.global_position.x, n.global_position.z).distance_to(at)
	if far > 6.0 and not (_way.has(n.id) and (_way[n.id].at as Vector2).distance_to(at) < 1.0):
		_way[n.id] = {"at": at, "due": _now() + far / (float(n._stats.move_speed) * 0.5), "n": n}  # (a game minute is a second of theirs)


func _on_their_way() -> void:
	var me := _me()
	for id: String in _way.keys():
		var w: Dictionary = _way[id]
		var n: Variant = w.n
		if not is_instance_valid(n) or n.knocked_out or n.following or n.aboard or Vector2(n.global_position.x, n.global_position.z).distance_to(w.at) < 6.0:
			_way.erase(id)
			continue
		if _now() < float(w.due) or n.global_position.distance_to(me.global_position) < 60.0 and n.is_physics_processing() or (w.at as Vector2).distance_to(Vector2(me.global_position.x, me.global_position.z)) < 25.0:
			continue
		if _E().QuestWorld.unseen(me, w.at) and (not n.is_physics_processing() or _E().QuestWorld.unseen(me, Vector2(n.global_position.x, n.global_position.z))):
			n.global_position = Vector3(w.at.x, _gen().terrain.terrain.height(w.at.x, w.at.y) + 0.3, w.at.y)
			n.reset_physics_interpolation()
			_way.erase(id)


func _watched(s: Dictionary, node: Node3D) -> bool:
	return _guards.get(s.key, []).any(func(n: Variant) -> bool: return is_instance_valid(n) and not n.out_of_it() and n.global_position.distance_to(node.global_position) < 20.0 and (n.sees_you() or n.hunts))


## Somebody held at a guarded place: E cuts them loose.
func _captive(p: Node3D, s: Dictionary, who: Node3D) -> void:
	if who == null:
		return
	var sc: Dictionary = s.scene
	var at := Vector2(float(sc.x), float(sc.z))
	if Vector2(who.global_position.x, who.global_position.z).distance_to(at) > 4.0 and at.distance_to(Vector2(p.global_position.x, p.global_position.z)) > 30.0:
		_put_at(who, at, 100000.0)
	if not _guarded(p, s) or not who.is_physics_processing():
		return
	if who.pastime.kind != "bound" and who.action == "idle":
		who.pastime.start(who, "bound", {"clips": ["sit_ground_idle"], "weight": 1, "secs": [60, 90]}, null, 90.0)
	if not is_instance_valid(_clues.get(s.key)):
		var node := Node3D.new()
		node.name = "Ropes"
		node.add_to_group("interactable")
		node.set_meta("kind", "captive")
		node.set_meta("story", s.key)
		_gen().add_child(node, true)
		_clues[s.key] = node
	_clues[s.key].global_position = who.global_position


const STACK := {"timber": 2.0, "food": 2.0}  ## what one stack is made of: bought here, out of the island's stores


## Three stacks of stores round the spot: E sets one alight.
func _stacks(_p: Node3D, s: Dictionary) -> void:
	if _piles.has(s.key):
		return
	var sc: Dictionary = s.scene
	_piles[s.key] = []
	if not sc.get("stock") is Dictionary:
		sc.stock = {}
		for good: String in STACK:
			sc.stock[good] = _E().Books.draw(_E()._region_named(s.v.home), good, STACK[good] * (3 - int(sc.get("burnt", 0))))
	for k in 3 - int(sc.get("burnt", 0)):
		var a := Vector2(float(sc.x), float(sc.z)) + Vector2.from_angle(k * 2.1 + 1.0) * 7.0
		var node := Node3D.new()
		node.name = "Stack"
		node.add_child(Props.goods("stores"))
		node.add_to_group("interactable")
		node.set_meta("kind", "stack")
		node.set_meta("story", s.key)
		_gen().add_child(node, true)
		node.global_position = Vector3(a.x, _gen().terrain.terrain.height(a.x, a.y), a.y)
		_piles[s.key].append(node)


## It burns down in some minutes; the charred wood lies there as long as you are about. `what`: the thing that goes up in it.
func _burn(at: Vector3, what: Node3D = null) -> void:
	var shore: Variant = _gen().get_node("OrderShips").get("shore")
	var pit: Node3D = shore.fire(_me(), at, 0.0) if shore else null
	if pit:
		_old.append(pit)
	get_tree().create_timer(120.0, false).timeout.connect(func() -> void:
		if is_instance_valid(what):
			what.queue_free()
		if is_instance_valid(pit) and pit.has_node("Flames"):
			pit.remove_from_group("sound_spot")
			pit.get_node("Flames").queue_free())


## You bring somebody home: they follow you, and it is done at the first houses.
func _walk(p: Node3D, s: Dictionary, who: Node3D) -> void:
	if who == null or who.knocked_out:
		return
	if not who.following and p.get("_boat") == null and who.global_position.distance_to(p.global_position) < 25.0:
		who.remove_meta("outing")
		who.pastime.stop(who)
		who.following = true
	var town: Dictionary = _isle(s.v.home).towns[0]
	if who.global_position.distance_to(p.global_position) < 16.0 and Vector2(who.global_position.x, who.global_position.z).distance_to(Vector2(town.pos[0], town.pos[1])) < float(town.radius) * 0.75:
		who.following = false
		who._update_routine()
		_show(s, "%s:  %s" % [who.display_name, s.scene.say], who)


## A hand on whoever runs counts the moment it happens, not once a second.
func _physics_process(_delta: float) -> void:
	for key: String in _run:
		var s: Dictionary = _me().stories.get(key, {}) if _me() else {}
		if s.is_empty() or _run[key].get("caught", false) or s.scene.get("do", "") != "chase":
			continue
		var who := _who(str(s.cast[s.scene.who].id))
		if who and who.global_position.distance_to(_me().global_position) < 2.1:
			_run[key].caught = true
			who.velocity = Vector3.ZERO
			who.fright = null
			who._scared_left = 0.0
			_chase(_me(), s, who)


## They see you and run; lay a hand on them, or lose them.
func _chase(p: Node3D, s: Dictionary, who: Node3D) -> void:
	if who == null or p.get("_boat") != null or not who.is_physics_processing():
		return
	var d := who.global_position.distance_to(p.global_position)
	if not _run.has(s.key):
		if d < 13.0 and who.sees(p.global_position) and _calm():
			_run[s.key] = {"t": 0.0}
			who.say_line(Story.pick(int(s.seed), "run", ["No. No, no, no!", "I don't know anything!", "Leave me alone!"]), 3.0)
			get_node("/root/SaveGame").hint(str(s.title), tr("%s is running. Get within arm's reach!") % who.real_name)
			who.scare(p, 4.0)
		return
	var r: Dictionary = _run[s.key]
	r.t += 1.0
	who._home = who.global_position  # (no leash while they run)
	if r.get("caught", false) or d < 2.8 or who.out_of_it():
		who.fright = null
		who._scared_left = 0.0
		who._update_routine()
		_told(s, s.scene.say, "")
	elif d > 60.0 or float(r.t) > 50.0:
		who.fright = null
		who._scared_left = 0.0
		who._update_routine()
		_told(s, s.scene.lost, "lost")
	else:
		who.scare(p, 4.0)


## Three suspects, three places told. Whoever did it goes to theirs after dark.
func _three_places(s: Dictionary) -> void:
	var sc: Dictionary = s.scene
	var town: Dictionary = _isle(s.v.home).towns[0]
	var c := Vector2(town.pos[0], town.pos[1])
	sc.places = []
	for id: String in s.suspects:
		var at := c
		for k in 20:  # (open ground just outside the houses, well apart)
			at = c + Vector2.from_angle(sc.places.size() * TAU / 3.0 + float(posmod(hash([int(s.seed), k]), 100)) / 100.0) * (float(town.radius) * (0.75 + 0.05 * k))
			if _gen().terrain.terrain.height(at.x, at.y) > 0.8 and _gen().terrain.terrain.water_at(at.x, at.y) < _gen().terrain.terrain.height(at.x, at.y):
				break
		var name := ""
		for role: String in s.cast:
			if str(s.cast[role].get("id", "")) == id:
				name = str(s.cast[role].name)
		sc.places.append({"x": at.x, "z": at.y, "id": id, "name": name, "seen": false})


func _sting(p: Node3D, s: Dictionary) -> void:
	if not _night() or not _on(p, s.v.home):
		return
	var sc: Dictionary = s.scene
	for pl: Dictionary in sc.places:
		var at := Vector2(float(pl.x), float(pl.z))
		var d := at.distance_to(Vector2(p.global_position.x, p.global_position.z))
		var it: bool = s.truth == "hand" and pl.id == s.cast.culprit.id
		var n := _who(pl.id) if it else null
		if n and not n.has_meta("outing"):
			_put_at(n, at, 600.0)
		if n and d < 16.0 and Vector2(n.global_position.x, n.global_position.z).distance_to(at) < 6.0:
			for k in 2:
				if int(s.got) < s.clues.size():
					s.known.append(Story.clue_short(s, int(s.got)))
					s.got = int(s.got) + 1
			_told(s, sc.say, "caught_digging")
			return
		if not n and d < 14.0 and not pl.seen:
			pl.seen = true
			get_node("/root/SaveGame").hint(str(s.title), tr("Nobody here. Only %s knew of this place.") % pl.name)
	if sc.places.all(func(pl: Dictionary) -> bool: return pl.seen):
		_told(s, sc.nobody, "nobody_came")


## What there is to find lies there while you are near (after dark only, if that is when it can be seen).
func _lay(p: Node3D, s: Dictionary) -> void:
	var sc: Dictionary = s.scene
	var near := Vector2(p.global_position.x - float(sc.x), p.global_position.z - float(sc.z)).length() < 70.0
	var there: bool = is_instance_valid(_clues.get(s.key))
	if there and (not near or sc.night and not _night()):
		_clues[s.key].queue_free()
		_clues.erase(s.key)
	elif near and not there and (not sc.night or _night()) and _gen().ground_ready(float(sc.x), float(sc.z)):
		var at := Vector3.INF
		if sc.do == "dive":
			at = Vector3(float(sc.x), _gen().terrain.terrain.height(float(sc.x), float(sc.z)) + 0.1, float(sc.z))
		elif sc.do == "break":  # (in the chest of the house they live in)
			var best := 16.0
			for c: Node3D in get_tree().get_nodes_in_group("interactable"):
				var off := Vector2(c.global_position.x - float(sc.x), c.global_position.z - float(sc.z)).length()
				if c.get_meta("kind", "") == "chest" and off < best and absf(c.global_position.y - _gen().terrain.terrain.height(float(sc.x), float(sc.z))) < 2.5:
					best = off
					at = c.global_position + Vector3(0, 0.62, 0)
		for k in 25 if not at.is_finite() else 0:  # (open ground close by, not a roof)
			var spot := Vector3(float(sc.x), _gen().terrain.terrain.height(float(sc.x), float(sc.z)), float(sc.z)) + Vector3(1, 0, 0).rotated(Vector3.UP, k * 2.4) * (0.9 * sqrt(float(k)))
			at = _E()._ground(spot)
			if at.is_finite() and at.y > -0.2 and absf(at.y - spot.y) < 2.5:
				break
			at = Vector3.INF
		if not at.is_finite():
			at = Vector3(float(sc.x), _gen().terrain.terrain.height(float(sc.x), float(sc.z)), float(sc.z))
		var node := Node3D.new()
		node.name = "Trace"
		node.add_child(Props.goods(Story.pick(int(s.seed), [sc.id, "thing"], ["letter case", "basket", "sack"])))
		node.add_to_group("interactable")
		node.set_meta("kind", "clue")
		node.set_meta("story", s.key)
		_gen().add_child(node, true)
		node.global_position = at
		_clues[s.key] = node


## E on it (errands.gd interact).
func look(node: Node3D) -> void:
	var s: Dictionary = _me().stories.get(str(node.get_meta("story", "")), {})
	if s.is_empty():
		return
	var kind: String = node.get_meta("kind")
	if kind in ["captive", "stack"] or s.scene.get("do", "") == "loot":
		if _watched(s, node):
			get_node("/root/SaveGame").say(tr("Not while they are looking. Slip past them, or beat them."))
			return
		if kind == "stack":
			node.set_meta("kind", "")
			node.remove_from_group("interactable")
			_burn(node.global_position, node)
			_piles[s.key].erase(node)
			var share := 1.0 / float(3 - clampi(int(s.scene.get("burnt", 0)), 0, 2))
			for good: String in s.scene.get("stock", {}):  # (gone for good: it was paid for when they stacked it)
				s.scene.stock[good] = float(s.scene.stock[good]) * (1.0 - share)
			s.scene.burnt = int(s.scene.get("burnt", 0)) + 1
			_me().stealth.heard(node.global_position, 18.0, true)
			if int(s.scene.burnt) >= 3:
				_told(s, s.scene.say, "")
			return
		if kind == "captive":
			var who := _who(str(s.cast[s.scene.who].id))
			_box().menu("%s:  %s" % [who.display_name, s.scene.say], [{"text": "Stay close to me.", "call": _answer.bind(s, {}, null, "")}], who, str(s.title))
			who.remove_meta("outing")
			who.pastime.stop(who)
			who.following = true
			return
	elif not s.scene.get("do", "") in ["search", "break", "dive"]:
		return
	if s.scene.get("flame", false):
		_burn(node.global_position + Vector3(1.6, 0, 0))
	if s.scene.do == "break":
		var owner := _who(str(s.cast[str(s.scene.at).get_slice(":", 1)].id))
		if owner and not owner.knocked_out and owner.global_position.distance_to(node.global_position) < 9.0 and owner.doing != "sleep" or _E()._seen_doing(node):
			if owner:
				owner.memory.remember("went_through_my_things", "player", -12.0)
			_show(s, s.scene.seen, null, "seen")
			return
	if s.scene.unseen and _E()._seen_doing(node):
		if not s.scene.get("caught", false):
			s.scene.caught = true
			get_node("/root/SaveGame").say(tr("Somebody is watching. Wait till nobody looks."))
			return
		if not Story.has(s, "was_seen"):
			s.flags.append("was_seen")
			var whose := _who(str(s.cast.get(str(s.scene.at).get_slice(":", 1), {}).get("id", "")))
			if whose:
				whose.memory.remember("went_through_my_things", "player", -15.0)
	_show(s, s.scene.say, null)


## You follow somebody out of town. Too close and in their sight: they notice. Too far: you lose them for now.
func _tail(p: Node3D, s: Dictionary, who: Node3D) -> void:
	if who == null or p.get("_boat") != null or who.knocked_out:
		return
	var d := who.global_position.distance_to(p.global_position)
	var goal := Vector2(s.wild.x, s.wild.z)
	if not _tails.has(s.key):
		if d < 32.0 and who.is_physics_processing() and who.action == "idle" and who.doing != "sleep":
			_tails[s.key] = {"seen": 0}
			_send(who, goal, 300.0)
			get_node("/root/SaveGame").hint(str(s.title), tr("%s is off. Follow, not too close.") % who.real_name)
		return
	var t: Dictionary = _tails[s.key]
	if d < 14.0 and who.sees_you():
		t.seen = int(t.seen) + 1
	if int(t.seen) >= 3:
		who.remove_meta("outing")
		_told(s, s.scene.seen, "seen")
	elif d > 95.0:
		_tails.erase(s.key)
		who.remove_meta("outing")
		get_node("/root/SaveGame").hint(str(s.title), tr("You lost them. Try again when they are about."))
	elif Vector2(who.global_position.x, who.global_position.z).distance_to(goal) < 7.0 and d < 55.0:
		_told(s, s.scene.say, "")


## Men of the crew come ashore for you (or for the one you watch over): the crew's own people (src/view/raids.gd).
func _ambush(p: Node3D, s: Dictionary, who: Node3D) -> void:
	var raids: Node = _gen().get_node_or_null("OrderShips/Raids")
	var sc: Dictionary = s.scene
	if raids == null:
		return
	if _party.has(s.key):
		var party: Dictionary = raids.parties.get(_party[s.key], {})
		var up: Array = raids._up(party.get("bodies", []))
		var away: bool = party.is_empty() or party.get("paid", false) or p.get("_boat") != null or (party.spot as Vector2).distance_to(Vector2(p.global_position.x, p.global_position.z)) > 170.0
		if not party.is_empty() and up.is_empty():
			_party.erase(s.key)
			_told(s, sc.say, "won")
		elif away:
			_party.erase(s.key)
			_told(s, sc.fled, "fled")
		return
	if _now() - float(sc.since) < (12.0 if sc.get("soon", false) else 45.0) or not _on(p, s.v.home) or who and who.global_position.distance_to(p.global_position) > 60.0:
		return
	if spawn_men(p, int(s.crew.id), s.key, 38.0):
		_say(str(s.title), tr("They were waiting for you."))
	elif _now() - float(sc.since) > 180.0:  # (too few of them left, or no way ashore here: the story must not wait for ever)
		_told(s, sc.fled, "fled")


func spawn_men(p: Node3D, crew: int, key: String, far: float, there := Vector2.INF, task := "hunt") -> bool:
	var raids: Node = _gen().get_node_or_null("OrderShips/Raids")
	var info: Dictionary = _gen().order.CrewInfo(crew) if raids and _gen().order else {}
	if info.is_empty() or int(info.members) < 5:
		return false
	var a := Vector2.from_angle(float(posmod(hash([int(_now()), key]), 628)) / 100.0) * far
	var spot := Vector2(p.global_position.x, p.global_position.z) + a if not there.is_finite() else there
	if _gen().terrain.terrain.height(spot.x, spot.y) < 0.6 or not _gen().ground_ready(spot.x, spot.y) or not _E().QuestWorld.unseen(p, spot):  # (nobody stands there of a sudden before your eyes)
		return false
	var id := "%s_story_%d" % [task, int(_now())]
	if raids.parties.has(id):
		return false
	var party: Dictionary = raids.spawn(id, {"id": crew, "name": str(info.name), "nature": str(info.nature), "price": 200, "island": _gen().island_index(_gen().island_on(p.global_position))}, task, spot)
	var each: float = preload("res://src/sim/order.gd").fighters(int(info.members), float(info.power))[1]
	for n: Node in party.bodies:
		n._stats.faction_label = "Pirate of " + str(info.name)
		n.power = clampf(each, 1.0, maxf(p.power() * 0.9, 3.0))  # (they send whoever can be spared for a stranger, not their best)
		n.set_meta("wants", {"why": "hired" if task == "hunt" else "digging", "coins": 200 if task == "hunt" else 0, "nature": str(info.nature)})
	_party[key] = id
	return true


func _aboard(key: String, npc: Node) -> void:
	_box().close()
	_me().stories[key].scene.fetched = true
	_E().QuestWorld.fetch(npc)  # (they walk with you, and step aboard when you do)
	_E().log.stale()
	get_node("/root/SaveGame").hint(tr("%s comes with you") % npc.real_name, tr("Go aboard your boat and sail to %s.") % _me().stories[key].v[_me().stories[key].scene.to])


## Somebody this happened to calls out to you as you pass; once a day each.
func _hail(p: Node3D) -> void:
	if p.get("_boat") != null or Time.get_ticks_msec() - _hailed < 25000 or not _calm() or not p.guide.get("over", true) and p.guide.has("town"):
		return
	var here: String = _gen().island_on(p.global_position)
	for sp: Dictionary in sparks(here):
		if p.stories.has(sp.key) or p.stories_told.has(sp.key):
			continue
		var n := _who(sp.giver)
		if n == null or n.global_position.distance_to(p.global_position) > HAIL or not n.is_physics_processing() or not n.can_talk() or n.action != "idle" or n.doing == "sleep":
			continue
		var day: int = get_node("/root/World").clock.day()
		if int(n.get_meta("story_hail", -1)) == day:
			continue
		var s := offer(n)
		if s.is_empty():
			continue
		n.set_meta("story_hail", day)
		_hailed = Time.get_ticks_msec()
		n.attention.look(p, 5.0)
		n.say_line(s.hail, 6.0)
		return


# ---------------------------------------------------------------- crews

## You beat a crew (sunk, boarded, all down): a scene about them is done; or a letter in the captain's cabin starts a story.
func on_crew_beaten(crew: int) -> void:
	var p := _me()
	if p == null or not "stories" in p:
		return
	for key: String in p.stories:
		var s: Dictionary = p.stories[key]
		if s.scene.get("do", "") == "sea" and int(s.crew.get("id", -1)) == crew:
			_told(s, s.scene.say, "beat")
			return
	if p.stories.size() >= AT_ONCE:
		return
	for island: String in _gen().wrongs:
		for w: Dictionary in _gen().wrongs[island]:
			if int(w.crew) != crew or posmod(hash([int(w.minutes), crew, "letter"]), 2) == 0:
				continue
			_found.erase(island)
			for sp: Dictionary in sparks(island):
				if int(sp.crew) == crew and not p.stories.has(sp.key) and not p.stories_told.has(sp.key):
					var s := story_of(sp)
					if not s.is_empty() and s.truth == "hand":
						_letter(s)
						return


func _letter(s: Dictionary) -> void:
	var words: Dictionary = s.v.duplicate()
	words.hint = Story._put(str(Story.book().clues[s.clues[0][0]].hint).replace("{x}", str(s.clues[0][1])), s.v)
	var text := Story.fill("In the captain's cabin lies a letter from {home}, about {event}. No name under it. You look closer: {hint}. Somebody on {home} {did}. And somebody else there, {giver}, still wonders who.", words)
	get_tree().create_timer(3.0).timeout.connect(func() -> void:
		if _box().is_open():
			return
		_box().menu(text, [{"text": "Keep the letter. Find out who wrote it.", "call": func() -> void:
				_box().close()
				begin(s)
				var mine: Dictionary = _me().stories[s.key]
				mine.got = 1
				mine.known.append(Story.clue_short(mine, 0))
				mine.log.append(Story.fill("It began with a letter in {captain}'s cabin.", mine.v))},
			{"text": "Over the side with it.", "call": _box().close}], null, str(s.title)))


## Hailing a ship you are looking for (errands.gd hail).
func hail_choices(ship: Node3D) -> Array:
	var out: Array = []
	var p := _me()
	if p == null or not "stories" in p or ship.entry.kind != "pirate":
		return out
	for key: String in p.stories:
		var s: Dictionary = p.stories[key]
		var sc: Dictionary = s.scene
		if sc.get("do", "") == "sea" and int(s.crew.id) == int(ship.entry.id):
			out.append({"text": tr("About %s.") % s.v.event, "call": func() -> void:
				_show(s, "\"%s\"" % str(sc.get("lead", tr("%s? Never heard of it. ...Go on.") % s.v.home)), ship)})
	return out


# ---------------------------------------------------------------- the end, and after

func _end(s: Dictionary) -> void:
	var p := _me()
	_drop(s.key)
	var e := Story.ending(s)
	for f: Array in e.fx:
		_do(s, f)
	if Story.has(s, "crew_swore"):
		_truce(s)
	var giver := _who(str(s.cast.giver.id))
	var share := 0.0 if s.truth in ["giver", "you"] or giver == null or giver.dead else 0.5 if Story.has(s, "shrugged") or Story.has(s, "scolded") or Story.has(s, "silent") else 0.7 if Story.has(s, "wrong") else 1.0
	var paid := 0
	if share > 0.0:
		var own := int(minf(giver.coins * 0.5, float(s.reward) * share))  # (they give what they can; the rest is their island's thanks)
		giver.coins -= float(own)
		paid = own + _E().Books.take(_E()._region(giver), float(s.reward) * share - own)
		p.coins += paid
		giver.memory.remember("helped_me", "player", 45.0)
		p.chains_done.append(giver.id)
		preload("res://src/view/ship_gifts.gd").thanks(p, giver)
	p.gain_xp("favour", 5.0)
	_remember(s, share > 0.0)
	if not s.crew.is_empty() and s.truth in ["hand", "giver"] and p.story_halves < 3:  # (what ties the stories together)
		e.text += "\n" + str(Story.book().coins[p.story_halves])
		p.story_halves += 1
	s.log.append(e.text)
	p.stories_told[s.key] = {"title": s.title, "end": e.title, "log": s.log.slice(-1), "day": get_node("/root/World").clock.day(), "home": s.v.home}
	p.stories.erase(s.key)
	_found.erase(s.v.home)
	var region: Dictionary = _E()._region_named(s.v.home)
	if region.has("news") and share > 0.0 and (Story.has(s, "told") or Story.has(s, "told_already")) and s.truth == "hand":
		region.news.append({"minutes": _now(), "kind": "order", "text": Story.fill("It was {culprit} who {did}. A stranger found it out.", s.v)})
	_after(s)
	_E().QuestWorld.success(_E(), "%s: %s" % [s.title, e.title], e.text + ("\n" + tr("+%d coins") % paid if paid > 0 else ""))


## Who you will meet again, and how they think of you.
func _remember(s: Dictionary, paid: bool) -> void:
	var how := {"giver": "helped" if paid else "", "herring": "helped" if Story.has(s, "saved_herring") or Story.has(s, "herring_trusts") else ("hurt" if Story.has(s, "left_herring") or Story.has(s, "herring_hates") else ""),
		"witness": "helped" if Story.has(s, "witness_freed") or Story.has(s, "witness_safe") else ("hurt" if Story.has(s, "bullied_witness") else ""), "stranger": "helped" if Story.has(s, "fed") else "",
		"culprit": "" if s.truth != "hand" else "sent" if Story.has(s, "away") or Story.has(s, "judged") or Story.has(s, "silent") else "helped" if Story.has(s, "stays") else "hurt", "blamed": "hurt", "kin": "helped" if Story.has(s, "shields_kin") else ""}
	for role: String in how:
		var id: String = str(s.cast.get(role, {}).get("id", ""))
		if how[role] != "" and id != "" and not id.begins_with("crew:"):
			_me().story_people[id] = how[role]


## Days later somebody remembers you.
func _after(s: Dictionary) -> void:
	var p := _me()
	for r: Array in [["knife", "culprit", ["sold", "duel"], true], ["bitter", "blamed", ["wrong"], false], ["gift", "culprit", ["away"], false], ["gift", "kin", ["shields_kin"], false], ["thanks", "herring", ["saved_herring"], false], ["thanks", "witness", ["witness_safe"], false], ["gift", "stranger", ["fed"], false]]:
		if not r[2].any(func(f: String) -> bool: return Story.has(s, f)) or not s.cast.has(r[1]) or s.cast[r[1]].is_empty() or r[3] and s.crew.is_empty():
			continue
		p.story_echoes.append({"kind": r[0], "at": _now() + 1440.0 * (2.0 + posmod(hash([int(s.seed), r[0]]), 4)), "id": str(s.cast[r[1]].id), "who": str(s.v[r[1]]), "home": str(s.v.home), "crew": int(s.crew.get("id", -1)), "name": str(s.v.get("crew", ""))})
		return


func _echo_tick(p: Node3D) -> void:
	for e: Dictionary in p.story_echoes.duplicate():
		if _now() < float(e.at) or p.get("_boat") != null or not _calm() or _gen().island_on(p.global_position) == "":
			continue
		var n := _who(str(e.id))
		var sum := 0
		if e.kind == "gift":
			sum = int(n.coins * 0.3) if n and not n.dead else 0
			if sum < 5:
				p.story_echoes.erase(e)
				continue
			n.coins -= float(sum)
			p.coins += sum
		elif e.kind == "knife" and not spawn_men(p, int(e.crew), "echo", 42.0):
			if _now() > float(e.at) + 4320.0:
				p.story_echoes.erase(e)
			continue
		p.story_echoes.erase(e)
		_party.erase("echo")
		var text: String = Story.pick(int(float(e.at)), "echo", Story.book().echoes[e.kind])
		_say(str(e.who), Story.fill(text, {"who": str(e.who), "home": str(e.home), "crew": str(e.name), "sum": str(sum)}))
		return


# ---------------------------------------------------------------- what you see of it

## One story as the HUD shows it ("" = the first you are in). {} = none.
func tracker(key := "") -> Dictionary:
	var p := _me()
	if p == null or not "stories" in p or p.stories.is_empty():
		return {}
	if key == "":
		key = p.stories.keys()[0]
	var s: Dictionary = p.stories.get(key, {})
	if s.is_empty():
		return {}
	return {"title": str(s.title), "text": "%s%s\n• %s" % [tr(PARTS[int(s.act)]), "\n" + str(s.scene.why) if s.scene.get("why", "") != "" else "", goal(s)]}


## For the quest log (quest_log.gd): the whole of it, and the one next thing.
func entry(key: String) -> Dictionary:
	var s: Dictionary = _me().stories.get(key, {})
	if s.is_empty() or s.scene.is_empty():
		return {}
	var told: Array = s.log.map(func(l: Variant) -> String: return str(l))
	return {"kind": "story", "title": str(s.title), "text": tr(PARTS[int(s.act)]) + "\n" + "\n".join(told), "goal": (str(s.scene.why) + "\n" if s.scene.get("why", "") != "" else "") + goal(s), "pay": int(s.reward), "can_drop": true,
		"left": _E().log.left(float(s.scene.due)) if s.scene.get("due", INF) is float and float(s.scene.get("due", INF)) < _now() + 2880.0 and float(s.scene.due) > _now() else ""}


## Whom the scene makes you look for: people you were told of, not places.
func sought(key: String) -> Array:
	var s: Dictionary = _me().stories.get(key, {}) if _me() else {}
	if s.is_empty() or s.scene.is_empty():
		return []
	var sc: Dictionary = s.scene
	var id := str(s.cast.get(sc.get("who", ""), {}).get("id", "")) if sc.get("who", "") != "" else ""
	if id == "" or id.begins_with("crew:"):
		return []
	match str(sc.get("do", "")):
		"talk":
			return [] if sc.at == "wild" else [id]
		"tail", "fight", "chase":
			return [id]
		"escort":
			return [] if sc.get("aboard", false) or sc.get("fetched", false) else [id]
		"walk":
			var n := _who(id)
			return [] if n == null or n.following else [id]
	return []


## Is this person one you are on the heels of (you make them out from further off)?
func on_heels(id: String) -> bool:
	for key: String in _tails.keys() + _run.keys():
		if id in sought(key):
			return true
	return false


## You have no more part in it: it goes on without you, and whoever told you remembers.
func leave(key: String) -> String:
	var p := _me()
	var s: Dictionary = p.stories.get(key, {})
	if s.is_empty():
		return ""
	_drop(key)
	_party.erase(key)
	var giver := _who(str(s.cast.giver.id))
	if giver and not giver.dead:
		giver.memory.remember("let_me_down", "player", -8.0)
	for role: String in s.cast:
		var n := _who(str(s.cast[role].get("id", "")))
		if n and n.following and not n.id in p.crew:
			n.following = false
			n._update_routine()
		if n and n.aboard and not n.id in p.crew:
			n.set_meta("leaves", true)
	s.log.append(tr("You let it go."))
	p.stories_told[key] = {"title": s.title, "end": tr("You let it go"), "log": s.log.duplicate(), "day": get_node("/root/World").clock.day(), "home": s.v.home}
	p.stories.erase(key)
	return tr("%s will have to live without knowing.") % s.v.get("giver", tr("Whoever asked you"))


func goal(s: Dictionary) -> String:
	var sc: Dictionary = s.scene
	var t: String = str(sc.get("goal", ""))
	if sc.get("do", "") == "escort" and (sc.get("aboard", false) or sc.get("fetched", false)):
		t = tr("Sail to %s with %s") % [s.v[sc.to], s.v[sc.who]]
	if sc.get("night", false) and not _night():
		t += "  [%s]" % tr("after dark")
	if sc.get("unseen", false):
		t += "  [%s]" % tr("unseen")
	if sc.get("do", "") == "wait":
		t += "  [%dh]" % maxi(0, ceili((float(sc.until) - _now()) / 60.0))
	var who := _who(str(s.cast.get(sc.get("who", ""), {}).get("id", ""))) if sc.get("do", "") in ["talk", "escort", "fight", "chase"] and not sc.get("aboard", false) else null
	if who and str(who.id) in sought(s.key):  # (where they live, as you were told: not where they are)
		var k: Dictionary = _me().seeks.get(str(who.id), {})
		if _E().log.seek.exact(str(who.id)):
			t += " (%s)" % tr("over there")
		elif k.get("where", "") != "":
			t += " (%s)" % str(k.where)
	return t


## Where a story points ("" = all of them). A person is an area to search until you have them before your eyes (seek.gd).
func markers(one := "") -> Array:
	var out: Array = []
	var p := _me()
	if p == null or not "stories" in p:
		return out
	for key: String in p.stories if one == "" else ([one] if p.stories.has(one) else []):
		var s: Dictionary = p.stories[key]
		if s.scene.is_empty():
			continue
		for id: String in sought(key):
			var n := _who(id)
			if n:
				_E().log.seek.begin(id, n.real_name)
				var m: Dictionary = _E().log.seek.mark(id)
				if not m.is_empty():
					out.append(m)
		var sc: Dictionary = s.scene
		var who := _who(str(s.cast.get(sc.get("who", ""), {}).get("id", ""))) if sc.get("who", "") != "" else null
		match str(sc.get("do", "")):
			"talk":
				if sc.at == "wild":
					out.append({"name": s.v.place, "pos": _ground(float(sc.x), float(sc.z))})
			"walk":
				var town: Dictionary = _isle(s.v.home).towns[0]
				if who and who.following:
					out.append({"name": tr("Bring them home"), "pos": _ground(float(town.pos[0]), float(town.pos[1]))})
			"free", "loot", "burn", "dive", "break":
				out.append({"name": s.v[sc.who] if sc.who != "" else tr({"loot": "The box", "burn": "The stores", "dive": "Dive here", "break": "The chest"}[sc.do]), "pos": _ground(float(sc.x), float(sc.z))})
			"sting":
				for pl: Dictionary in sc.get("places", []):
					if not pl.seen:
						out.append({"name": tr("told to %s") % pl.name, "pos": _ground(float(pl.x), float(pl.z))})
			"search":
				out.append({"name": tr("Look here"), "pos": _ground(float(sc.x), float(sc.z))})
			"sail":
				_to_isle(out, s.v[sc.at])
			"escort":
				if sc.get("aboard", false) or sc.get("fetched", false):
					_to_isle(out, s.v[sc.to])
			"sea":
				out.append_array(_E().QuestWorld.crew_mark(p, int(s.crew.id), str(s.v.home), str(s.v.crew)))  # (where word had them, not where they are)
	return out


func _to_isle(out: Array, island: String, name := "") -> void:
	var isl := _isle(island)
	if not isl.is_empty():
		var at: Array = isl.towns[0].pos if not isl.get("towns", []).is_empty() else isl.pos
		out.append({"name": tr("Go to: %s") % island if name == "" else tr("%s, off %s") % [name, island], "pos": Vector3(at[0], 0.0, at[1])})


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, maxf(_gen().terrain.terrain.height_fast(x, z), 0.0), z)


## Whom you could suspect, as the journal shows them: [[name, what you can see of them]].
func suspects(s: Dictionary) -> Array:
	var out: Array = []
	for id: String in s.suspects:
		for role: String in s.cast:
			if str(s.cast[role].get("id", "")) == id:
				var p: Dictionary = s.cast[role]
				var about: Array = [tr("woman") if p.get("woman", false) else tr("man"), tr(str(p.role))]
				if str(p.get("street", "")) != "":
					about.append(str(p.street))
				for m: Array in Story.marks(p):
					if m[0] in ["brave", "timid", "greedy", "generous", "proud", "hot", "mild"]:
						about.append(tr(str(Story.book().clues[m[0]].short)).to_lower())
				var cleared: bool = ["herring", "other", "third"].any(func(r: String) -> bool: return s.cast.get(r, {}).get("id", "") == id and Story.has(s, "cleared_" + r))
				out.append([str(p.name), ", ".join(about) + ("  (%s)" % tr("it wasn't them") if cleared else "")])
				break
	return out


## What the AI is told: only what this person knows, and what they would keep to themselves.
func ai_note(npc: Node) -> String:
	var p := _me()
	var out := ""
	for key: String in p.stories if p and "stories" in p else {}:
		var s: Dictionary = p.stories[key]
		var open: bool = Story.has(s, "told_already") or Story.has(s, "quiet") or Story.has(s, "giver_confessed")
		if s.cast.giver.id == npc.id:
			out += " You asked the player to find out the truth about %s." % s.v.event
			if s.truth == "giver" and not open:
				out += " Your secret: it was YOU who %s. Never admit it; if the player comes close, get nervous and blame somebody else." % s.v.did
		elif str(s.cast.get("culprit", {}).get("id", "")) == npc.id and s.truth == "hand":
			out += (" Everybody knows by now: you %s, because you %s." if open else " Your secret, which you keep from the player too: you %s, because you %s. Never admit it. Asked about it, be friendly, vague, and change the subject.") % [s.v.did, s.v.why]
		elif npc.id in s.suspects:
			out += " Some people whisper that you had to do with %s. You had not, and it hurts you." % s.v.event
		elif npc.island == s.v.home and s.cast.values().any(func(c: Dictionary) -> bool: return c.get("id", "") == npc.id):
			out += " You would rather not talk about %s." % s.v.event
	return out


# ---------------------------------------------------------------- saving

## A save's stories, checked (a file players can edit): whole ones only, numbers as they were.
static func clean(data: Variant) -> Dictionary:
	var out := {}
	for key: Variant in data if data is Dictionary else {}:
		var s: Variant = data[key]
		if not key is String or not s is Dictionary or not Story.book().sparks.has(s.get("spark")) or not s.get("scene") is Dictionary or not Story.book().scenes.has(s.scene.get("id")):
			continue
		if not ["cast", "v", "crew", "wild"].all(func(k: String) -> bool: return s.get(k) is Dictionary) or not ["flags", "used", "log", "known", "clues", "suspects", "event_at"].all(func(k: String) -> bool: return s.get(k) is Array):
			continue
		if not s.cast.has("giver") or not s.cast.values().all(func(c: Variant) -> bool: return c is Dictionary) or not s.used.all(func(u: Variant) -> bool: return Story.book().scenes.has(u)) or not s.get("truth") in ["hand", "captain", "giver", "kin", "you", "payer"]:
			continue
		if not s.clues.all(func(c: Variant) -> bool: return c is Array and c.size() == 2 and Story.book().clues.has(c[0])) or s.clues.is_empty() or s.event_at.size() != 2:
			continue
		for k: String in ["seed", "got", "act", "n", "far", "middle", "reward"]:
			s[k] = int(Save.number(s.get(k), 0.0))
		s.act = clampi(s.act, 1, 3)
		s.got = clampi(s.got, 0, s.clues.size())
		s.reward = clampi(s.reward, 0, 100000)
		if s.crew.has("id"):
			s.crew.id = int(Save.number(s.crew.id, -1.0))
		if not s.v.has("guards"):  # (a story from before 0.32)
			s.v.merge({"guards": "hired fists" if s.crew.is_empty() else "the men of %s" % str(s.v.get("crew", "?")), "from": str(s.v.get("giver", ""))})
		s.scene.due = Save.number(s.scene.get("due"), INF)
		if s.scene.has("stock"):
			s.scene.stock = {"timber": clampf(Save.number(s.scene.stock.get("timber"), 0.0), 0.0, 6.0), "food": clampf(Save.number(s.scene.stock.get("food"), 0.0), 0.0, 6.0)} if s.scene.stock is Dictionary else {}
		out[key] = s
	return out
