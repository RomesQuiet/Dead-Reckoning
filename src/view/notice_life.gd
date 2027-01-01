extends Node
## The notice boards live (rules src/sim/notices.gd), node Generated/NoticeLife. step(): with the world's heartbeat, every
## island's board is gone over about once a game hour: new notices go up out of what is true there, people take them, and
## what they do is done in the books (goods, coins and people really move: ADR-020). Near you it is done by the people
## themselves: they walk to the board, take the sheet, carry the parcel, look for the purse, have it out with the bully.

const Notices := preload("res://src/sim/notices.gd")
const Books := preload("res://src/sim/books.gd")
const Market := preload("res://src/sim/market.gd")
const Living := preload("res://src/sim/living.gd")
const Props := preload("res://src/view/props.gd")
const SIGHT := 90.0  ## metres from the board within which people do it before your eyes
const BOARDS_A_STEP := 6

var gen: Node
var _folk := {}  ## island -> its people, as the last heartbeat found them
var _near_of := {}
var _queue: Array = []  ## islands whose boards are due
var _hour := {}  ## island -> the minute its board was last gone over
var _wait := 0.0
var _purses := {}  ## notice id -> node
var _busy := {}  ## person id -> notice id: on their way to the board or at it (near you only)
var _rng := RandomNumberGenerator.new()


func _E() -> Node:
	return get_node("/root/Errands")


func _now() -> float:
	return get_node("/root/World").clock.minutes


func _me() -> Node3D:
	return get_tree().get_first_node_in_group("player")


func on(island: String) -> Array:
	if not gen.notices.has(island):
		gen.notices[island] = []
	return gen.notices[island]


func find(id: String) -> Dictionary:
	for isl: String in gen.notices:
		for n: Dictionary in gen.notices[isl]:
			if n.id == id:
				return n
	return {}


# ---------------------------------------------------------------- the world's heartbeat

func step(now: float) -> void:
	if gen.world.is_empty() or gen.order == null:
		return
	var due: Array = []
	for isl: Dictionary in gen.world.islands:
		var last := float(_hour.get(isl.name, -INF))
		if last > now:
			last = -INF  # (an older save)
		if now - last >= 60.0:
			due.append([last, isl.name])
	due.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_folk.clear()
	for n: Variant in gen._people:  # (once for all the boards of this heartbeat)
		if is_instance_valid(n) and n.is_inside_tree() and not n.dead and not n.aboard:
			if not _folk.has(n.island):
				_folk[n.island] = []
			_folk[n.island].append(n)
	for d: Array in due.slice(0, BOARDS_A_STEP):  # (gone over one a frame: _process)
		if not d[1] in _queue:
			_queue.append(d[1])


## Goes over one island's board.
func over(island: String, now: float) -> void:
	var hours := clampf((now - float(_hour.get(island, now - 60.0))) / 60.0, 0.0, 48.0)
	_hour[island] = now
	_rng.seed = hash([get_node("/root/World").world_seed, island, int(now / 10.0)])
	var list := on(island)
	var fresh := list.is_empty()
	_posters(island, list, now, _me() != null and gen.island_near(_me().global_position) == island)
	for n: Dictionary in list:
		if n.state == "taken" and n.get("taker", "") != "player" and now >= float(n.get("due", 0.0)):
			finish(n, now)
		elif n.state == "open" and (now > float(n.until) or _moot(n)):
			withdraw(n, now)
	gen.notices[island] = list.filter(func(n: Dictionary) -> bool: return n.state in ["open", "taken"] or now - float(n.get("closed", now)) < Notices.SHOWN)
	list = gen.notices[island]
	var folk: Array = _folk[island].filter(func(n: Variant) -> bool: return is_instance_valid(n) and n.is_inside_tree() and not n.dead and not n.aboard and n.island == island) if _folk.has(island) and not _queue.is_empty() else folk_on(island)
	for n: Dictionary in list:
		if not n.has("coming") and Notices.may_take(n, now, hours, _rng.randf()) and not (n.kind == "parcel" and _first_day(island)):
			_somebody(n, folk, now)
	var region: Dictionary = _E()._region_named(island)
	var up := list.filter(func(n: Dictionary) -> bool: return n.kind != "wanted" and n.state in ["open", "taken"]).size()
	var want := Notices.room(float(region.get("population", 0))) - up
	for kind: String in (["parcel", "mail", "supply", "haul", "bully", "lost", "passage"] if fresh else _dealt()):
		if want <= 0 or not fresh and _rng.randf() > 0.35 * hours:
			break
		if post(kind, island, folk, now):
			want -= 1


func _dealt() -> Array:
	var kinds := ["parcel", "mail", "supply", "haul", "bully", "lost", "passage"]
	for k in range(kinds.size() - 1, 0, -1):
		var j := _rng.randi() % (k + 1)
		var x: String = kinds[k]
		kinds[k] = kinds[j]
		kinds[j] = x
	return kinds


## The newcomer's parcel is left for the newcomer (src/sim/first_day.gd).
func _first_day(island: String) -> bool:
	var me := _me()
	return me != null and not me.guide.get("over", false) and gen.island_near(me.global_position) == island


func folk_on(island: String) -> Array:
	return gen._people.filter(func(n: Variant) -> bool: return is_instance_valid(n) and n.is_inside_tree() and n.island == island and not n.dead and not n.aboard)


func person(id: String) -> Node3D:
	for n: Variant in gen._people:
		if is_instance_valid(n) and n.id == id:
			return n
	return null


func _isle(island: String) -> Dictionary:
	var i: int = gen.island_index(island)
	return gen.world.islands[i] if i >= 0 else {}


func _far(a: String, b: String) -> float:
	var x := _isle(a)
	var y := _isle(b)
	return 0.0 if x.is_empty() or y.is_empty() else Vector2(x.pos[0] - y.pos[0], x.pos[1] - y.pos[1]).length()


## Islands with a town, nearest first.
func _near(island: String, count: int) -> Array:
	if not _near_of.has(island):  # (islands don't move: worked out once)
		var me := _isle(island)
		var by: Array = []
		for i: Dictionary in gen.world.islands:
			if i.name != island and not me.is_empty() and not i.get("towns", []).is_empty():
				by.append([Vector2(i.pos[0] - me.pos[0], i.pos[1] - me.pos[1]).length(), str(i.name)])
		by.sort()
		_near_of[island] = by.map(func(d: Array) -> String: return d[1])
	return _near_of[island].slice(0, count)


# ---------------------------------------------------------------- what goes up

## The crews this island has word of. A poster comes down once word is there that somebody has dealt with them.
## (fresh ones only where you are: to ask what an island knows of a thousand crews takes milliseconds)
func _posters(island: String, list: Array, now: float, here: bool) -> void:
	for n: Dictionary in list:
		if n.kind == "wanted" and n.state in ["open", "taken"] and gen.order.CrewInfo(int(n.crew)).is_empty():
			if not n.has("beaten"):
				n.beaten = now
			elif now - float(n.beaten) > 720.0:  # (the word has to get here)
				var by: String = gen.order.TakenBy(int(n.crew))  # (a real officer with a real unit, or nobody: then there is nobody to pay)
				_close(n, "done" if by != "" else "gone", now, by)
				if n.get("taker", "") == "player" and _me().asks.get(n.id, {}).get("state") == "open":
					_E()._fail(n.id, "gone")
	if not here:
		return
	var up := list.filter(func(n: Dictionary) -> bool: return n.kind == "wanted" and n.state in ["open", "taken"])
	for c: Dictionary in gen.board_posters(island):
		var id := "board:%s:crew%d" % [island, int(c.get("id", -1))]
		if up.size() >= 2:
			break
		if c.has("id") and not list.any(func(n: Dictionary) -> bool: return n.id == id) and not gen.order.CrewInfo(int(c.id)).is_empty():
			var who := "%s, captain of %s" % [c.title, String(c.name).capitalize()]
			var n := _put({"id": id, "kind": "wanted", "crew": int(c.id), "target_name": "%s %s" % [c.title, String(c.name).capitalize()], "pay": int(clampf(float(c.bounty), 500.0, 50000.0)),
				"hours": 168.0, "text": "WANTED: %s. Beat their crew." % who}, island, now, 1440.0 * 60.0)
			up.append(n)


func _put(n: Dictionary, island: String, now: float, minutes: float) -> Dictionary:
	n.merge({"board": island, "posted": now, "until": now + minutes, "state": "open", "taker": "", "taker_name": "", "by": n.get("by", "")}, true)
	on(island).append(n)
	return n


## Tries to put up one of a kind; true if there was reason and money for it.
func post(kind: String, island: String, folk: Array, now: float) -> bool:
	var list := on(island)
	if kind in ["mail", "parcel", "bully", "haul", "passage"] and list.any(func(n: Dictionary) -> bool: return n.kind == kind and (n.state == "open" or n.state == "taken" and (kind != "parcel" or n.taker == "player"))):
		return false
	if kind == "lost" and (list.any(func(n: Dictionary) -> bool: return n.kind == kind) or _rng.randf() < 0.6):  # (people do hold on to their purses)
		return false
	var region: Dictionary = _E()._region_named(island)
	var n: Dictionary = call("_" + kind, island, region, folk)
	if n.is_empty():
		return false
	n.board = island
	var payer: Node3D = person(n.by) if n.get("by", "") != "" else null
	if payer:
		if payer.coins < n.pay:
			_unmade(n)
			return false
		payer.coins -= float(n.pay)
	elif kind != "lost":
		var laid := Books.take(region, float(n.pay))
		if laid < int(n.pay) * 0.7:
			Books.give(region, laid)
			_unmade(n)
			return false
		n.pay = laid
	n.id = "board:%s:%s%d" % [island, kind, int(now)]
	_put(n, island, now, float(Notices.LASTS[kind]) * 60.0)
	return true


func _unmade(n: Dictionary) -> void:
	if n.has("stuff"):
		Books.store(_E()._region_named(str(n.board)), str(n.stuff[0]), float(n.stuff[1]))


func _mail(island: String, _region: Dictionary, _folk: Array) -> Dictionary:
	var near: Array = _near(island, 5).filter(func(i: String) -> bool: return _far(island, i) < 14000.0)
	if near.is_empty():
		near = _near(island, 1)
	if near.is_empty():
		return {}
	var to: String = near[_rng.randi() % near.size()]
	var far := _far(island, to)
	var takes: Node3D = preload("res://src/view/hand_over.gd").receiver(_E(), to, "")
	if takes == null:
		return {}
	return {"kind": "mail", "target": takes.id, "to_name": takes.real_name, "stuff": _stuff(_region, 0.4), "island": to, "target_name": "Mail for %s" % to, "pay": int(round((500.0 + far * 0.22) / 50.0) * 50.0), "hours": maxf(far / 7.0 * 1.25 / 60.0, 1.0), "far": far,
		"text": "MAIL: the boat for %s is late. Sail the bag there in time and give it to %s%s. The carrier's purse is sealed inside." % [to, takes.real_name, " the trader" if takes.role == "trader" else ""]}


## What a parcel or a mail bag is made of: cloth out of the island's stores (ADR-023, law 1). It goes into the stores where it ends.
func _stuff(region: Dictionary, units: float) -> Array:
	return ["cloth", Books.draw(region, "cloth", units)]


func _calm(folk: Array) -> Array:
	return folk.filter(func(n: Node3D) -> bool: return not n.knocked_out and not n.role in ["thug", "pirate"] and float(n.traits.get("aggression", 0.0)) < 0.7)


func _parcel(_island: String, region: Dictionary, folk: Array) -> Dictionary:
	var board: Vector3 = _E().QuestWorld.board_of(_me(), _island) if _me() else Vector3(INF, INF, INF)
	var town: Array = _theirs(_calm(folk))
	if board.is_finite():  # those who live about the board; where all with a name live further off, the nearest of them
		town = town.filter(func(n: Node3D) -> bool: return _from_door(n, board) > 9.0)
		town.sort_custom(func(a: Node3D, b: Node3D) -> bool: return _from_door(a, board) < _from_door(b, board))
		var close := town.filter(func(n: Node3D) -> bool: return _from_door(n, board) < 900.0)
		town = close if close.size() >= 2 and close.any(func(n: Node3D) -> bool: return n.coins >= 260.0) else town.slice(0, 12)
	var rich: Array = town.filter(func(n: Node3D) -> bool: return n.coins >= 260.0)
	if town.size() < 2 or rich.is_empty():
		return {}
	var from: Node3D = rich[_rng.randi() % rich.size()]
	town.erase(from)
	var to: Node3D = town[_rng.randi() % town.size()]
	var d: float = _from_door(to, board) if board.is_finite() else 100.0
	return {"kind": "parcel", "by": str(from.id), "by_name": from.real_name, "target": to.id, "target_name": to.real_name, "target_where": _E()._where_lives(to, to, board), "stuff": _stuff(region, 0.6), "pay": int(minf(round((120.0 + minf(d, 900.0) * 0.6 + maxf(d - 900.0, 0.0) * 0.2) / 10.0) * 10.0, from.coins * 0.5)), "hours": 24.0 if d < 900.0 else 48.0,
		"text": "PARCEL: from %s, for %s%s. To be put in their own hands. The carrier's pay is tied to it." % [from.real_name, to.real_name, (", who lives %s" % _E()._where_lives(to, to, board))]}


## People with a door here who will still be about tomorrow (not one of the crowd, not one of yours).
func _from_door(n: Node3D, board: Vector3) -> float:  # (their house, not where the hour has them)
	return (preload("res://src/view/asking.gd")._home(n) as Vector2).distance_to(Vector2(board.x, board.z))


func _theirs(folk: Array) -> Array:
	return folk.filter(func(n: Node3D) -> bool: return n.get_meta("row", -1) < 0 and not n.following and not n.id in _me().crew and not n.has_meta("pirate_of") and n._stats.has("home"))


func _bully(_island: String, _region: Dictionary, folk: Array) -> Dictionary:
	var board: Vector3 = _E().QuestWorld.board_of(_me(), _island) if _me() else Vector3(INF, INF, INF)
	var rough: Array = _theirs(folk).filter(func(n: Node3D) -> bool: return not n.knocked_out and n.faction == "" and not n.id in _me().crew and (n.role in ["thug", "pirate"] or float(n.traits.get("aggression", 0.0)) >= 0.7))
	if rough.is_empty():
		return {}
	var who: Node3D = rough[_rng.randi() % rough.size()]
	return {"kind": "bully", "target": who.id, "target_name": who.real_name, "pay": 300, "hours": 48.0, "no_kill": true, "text": "TROUBLE: %s, who lives %s. Make them give up. Alive." % [who.real_name, _E()._where_lives(who, who, board)], "target_where": _E()._where_lives(who, who, board)}


func _supply(island: String, region: Dictionary, _folk: Array) -> Dictionary:
	var i: int = gen.island_index(island)
	var yard: Dictionary = gen.yard("", i)
	var ruined: bool = gen.ruins.values().has(i)
	for good: String in _E().goods:
		if on(island).any(func(n: Dictionary) -> bool: return n.kind == "supply" and n.get("good") == good and n.state in ["open", "taken"]):
			continue
		var why := "yard" if yard.get("short", "") == good else ("ruin" if ruined and good == "timber" else "")
		var units := Notices.short_of(region, _E().goods, good, why)
		if units <= 0:
			continue
		var name := str(_E().goods[good].name).to_lower()
		var each := Market.price(region, good) * 1.25
		units = mini(units, int(Books.purse(region) * Books.SHARE * 0.8 / each))
		if units < 5:
			continue
		var text: String = {"yard": "The shipyard stands still for want of %s. " % name, "ruin": "Houses lie in ruins. ", "": "%s is running out. " % name.capitalize()}[why]
		return {"kind": "supply", "good": good, "units": units, "target_name": "%d %s" % [units, name], "pay": int(units * each), "hours": 96.0, "text": "NEEDED: %d %s. %sBring it here by ship." % [units, name, text]}
	return {}


func _haul(island: String, _region: Dictionary, _folk: Array) -> Dictionary:
	var isl := _isle(island)
	for l: Dictionary in gen.landed:
		if l.to == isl.get("id", "gen_%d" % gen.island_index(island)) and int(l.get("loads", 0)) >= 2 and _now() - float(l.minutes) < 480.0:
			var k := mini(int(l.loads), 4)
			return {"kind": "haul", "good": str(l.good), "loads": k, "target_name": "%d loads of %s" % [k, l.good], "pay": 90 * k, "hours": 8.0, "text": "HANDS WANTED: %s from %s lies on the quay. Carry %d loads up to the store." % [str(l.good).capitalize(), l.from_name, k]}
	return {}


func _lost(island: String, _region: Dictionary, folk: Array) -> Dictionary:
	var isl := _isle(island)
	var owners: Array = _theirs(_calm(folk)).filter(func(n: Node3D) -> bool: return n.coins >= 300.0 and n.role != "soldier" and not n.id in _me().crew)
	if owners.is_empty() or isl.get("towns", []).is_empty():
		return {}
	var who: Node3D = owners[_rng.randi() % owners.size()]
	var town: Dictionary = isl.towns[0]
	for t: Dictionary in isl.towns:  # (the town they live in)
		if Vector2(t.pos[0] - who._home.x, t.pos[1] - who._home.z).length() < Vector2(town.pos[0] - who._home.x, town.pos[1] - who._home.z).length():
			town = t
	var spots: Array = town.get("spots", [])
	if spots.is_empty():
		return {}
	var s: Array = spots[_rng.randi() % spots.size()]
	var at := Vector2(s[0], s[1])
	var y: float = gen.terrain.terrain.height(at.x, at.y)
	var sum := int(clampf(who.coins * 0.4, 120.0, 1500.0))
	who.coins -= float(sum)  # (it is lost: it lies there)
	var street: String = gen.street_at(Vector3(at.x, y, at.y))
	return {"kind": "lost", "by": "", "owner": who.id, "target": who.id, "target_name": who.real_name, "target_where": _E()._where_lives(who, who, Vector3(at.x, y, at.y)), "x": at.x, "y": y, "z": at.y, "sum": sum, "pay": sum / 4, "hours": 96.0,
		"text": "LOST: a purse, %s. A quarter of it to whoever brings it back to %s, who lives %s." % [("on " + street) if street != "" else "somewhere in %s" % town.get("name", "town"), who.real_name, _E()._where_lives(who, who, Vector3(at.x, y, at.y))]}


func _passage(island: String, _region: Dictionary, folk: Array) -> Dictionary:
	var near := _near(island, 3)
	var going: Array = _calm(folk).filter(func(n: Node3D) -> bool: return n.coins >= 500.0 and not n.role in gen.KEEP_THEIR_POST and n.faction == "" and n.get_meta("row", -1) < 0 and not n.id in _me().crew and not n.id.begins_with("start_") and not str(n.name).begins_with("Start") and float(n.traits.get("curiosity", 0.5)) > 0.45)
	if near.is_empty() or going.is_empty():
		return {}
	var who: Node3D = going[_rng.randi() % going.size()]
	var to: String = near[_rng.randi() % near.size()]
	var far := _far(island, to)
	return {"kind": "passage", "by": str(who.id), "by_name": who.real_name, "target": who.id, "target_name": who.real_name, "target_where": _E()._where_lives(who, who, _E().QuestWorld.board_of(_me(), island) if _me() else Vector3(INF, INF, INF)), "island": to, "far": far, "pay": int(minf(200.0 + far * 0.1, who.coins * 0.7)), "hours": 24.0 + far / 7.0 * 2.0 / 60.0,
		"text": "PASSAGE: %s wants to start again on %s and pays whoever takes them." % [who.real_name, to]}


## Nothing left to do about it?
func _moot(n: Dictionary) -> bool:
	match n.kind:
		"bully", "parcel", "lost", "passage":
			var who := person(str(n.target))
			return who == null or who.dead or n.kind == "bully" and who.out_of_it() or n.kind == "passage" and who.island != n.board
		"supply":
			var r: Dictionary = _E()._region_named(n.board)
			var g: Dictionary = _E().goods[n.good]
			return float(r.get("market", {}).get(n.good, 0.0)) > float(r.population) * float(g.used_per_person) * float(g.keep_days) * 1.6
		"haul":
			return _load_of(n).is_empty()
	return false


func _load_of(n: Dictionary) -> Dictionary:
	var isl := _isle(n.board)
	for l: Dictionary in gen.landed:
		if l.to == isl.get("id", "") or l.to == "gen_%d" % gen.island_index(n.board):
			if l.good == n.good and int(l.get("loads", 0)) > 0:
				return l
	return {}


# ---------------------------------------------------------------- somebody takes it

func _somebody(n: Dictionary, folk: Array, now: float) -> void:
	if n.kind in ["mail", "supply", "passage"]:
		_by_ship(n, folk, now)
		return
	var able: Array = folk.filter(func(w: Node3D) -> bool: return not _busy.has(w.id) and not str(w.id).begins_with("start_") and not w.following and not w.id in _me().crew and not w.has_meta("on_ship") and Notices.fits(n, {"id": w.id, "role": w.role, "traits": w.traits, "down": w.out_of_it()}))
	if able.is_empty():
		return
	var who: Node3D = able[_rng.randi() % able.size()]
	var board := _board_near(n.board)
	if board.is_finite():  # before your eyes: somebody who is about walks up to the board and takes the sheet
		able = able.filter(func(w: Node3D) -> bool: return w.is_physics_processing() and w.action == "idle" and w.doing in ["work", "stroll"] and not w.has_meta("outing") and not w.has_meta("leads") and w.get_meta("row", -1) < 0 and w.global_position.distance_to(board) < SIGHT)
		if not able.is_empty():
			who = able[_rng.randi() % able.size()]
			n.coming = who.id
			_busy[who.id] = n.id
			_send(who, board + Vector3(0, 0, 0), 60.0)
			return
	take(n, who, now)


func _by_ship(n: Dictionary, folk: Array, now: float) -> void:
	var region: Dictionary = _E()._region_named(n.board)
	if n.kind == "supply":
		for isl: String in _near(n.board, 4):
			var r: Dictionary = _E()._region_named(isl)
			var g: Dictionary = _E().goods[n.good]
			var normal := float(r.population) * float(g.used_per_person) * float(g.keep_days)
			if float(r.get("ships", 1.0)) >= 1.0 and Books.stock(r, n.good) > normal * 0.9 + float(n.units):
				n.goods_from = isl
				n.loaded = Books.draw(r, n.good, float(n.units))  # in their hold now
				n.merge({"state": "taken", "taker": "ship", "taker_name": "a ship from %s" % isl, "taken_at": now, "due": Notices.due(n, now, _far(n.board, isl))}, true)
				return
		return
	if float(region.get("ships", 1.0)) < 1.0:
		return
	var sailors: Array = folk.filter(func(w: Node3D) -> bool: return w.role in ["fisher", "navigator", "trader"] and w.id != n.get("target", ""))
	n.merge({"state": "taken", "taker": "ship", "taker_name": "%s's boat" % sailors[_rng.randi() % sailors.size()].real_name if not sailors.is_empty() else "a fishing boat", "taken_at": now, "due": Notices.due(n, now, float(n.far))}, true)


func take(n: Dictionary, who: Node3D, now: float) -> void:
	n.erase("coming")
	n.merge({"state": "taken", "taker": who.id, "taker_name": who.real_name, "taken_at": now, "due": Notices.due(n, now, 0.0)}, true)


## You take it.
func yours(id: String) -> void:
	var n := find(id)
	if n.is_empty():
		return
	if n.has("coming"):
		var late := person(n.coming)
		if late:
			_busy.erase(late.id)
			_free(late)
			if late.can_talk():
				late.say_line(_line(late, "notice_late"), 4.0)
		n.erase("coming")
	n.merge({"state": "taken", "taker": "player", "taker_name": "you", "taken_at": _now()}, true)


## You gave it up, or were too late: it hangs there again, if there is time left.
func yours_no_more(id: String) -> void:
	var n := find(id)
	if not n.is_empty() and n.state == "taken" and n.taker == "player":
		n.merge({"state": "open", "taker": "", "taker_name": ""}, true)
		if _now() > float(n.until):
			withdraw(n, _now())


# ---------------------------------------------------------------- done, or not

func _close(n: Dictionary, how: String, now: float, by := "") -> void:
	if n.get("stuff") is Array and n.stuff.size() == 2:  # (what it was made of is in somebody's house now)
		Books.store(_E()._region_named(str(n.island) if n.kind == "mail" and how == "done" else str(n.board)), str(n.stuff[0]), float(n.stuff[1]))
		n.erase("stuff")
	n.state = how
	n.closed = now
	if by != "":
		n.taker_name = by
	for who: String in _busy.keys():
		if _busy[who] == n.id:
			_busy.erase(who)
			var w := person(who)
			if w:
				_free(w)
	if _purses.has(n.id) and is_instance_valid(_purses[n.id]):
		_purses[n.id].queue_free()
	_purses.erase(n.id)


## Nobody did it: what was laid aside goes back to whoever laid it.
## Whoever had taken it is dead: the sheet hangs there again for somebody else.
func died(id: String) -> void:
	_busy.erase(id)
	for board: String in gen.notices:
		for n: Dictionary in gen.notices[board].duplicate():
			if n.get("coming", "") == id:
				n.erase("coming")
			if n.state == "taken" and n.get("taker", "") == id:
				if _now() > float(n.until):
					withdraw(n, _now())
				else:
					n.merge({"state": "open", "taker": "", "taker_name": "", "posted": _now()}, true)


func withdraw(n: Dictionary, now: float, thing_back := true) -> void:
	if not thing_back:
		n.erase("stuff")  # (it lies somewhere, or went over the side)
	if n.kind == "lost":
		var region: Dictionary = _E()._region_named(n.board)
		Books.give(region, float(n.sum))  # (whoever stumbled over it said nothing)
	elif n.kind != "wanted":
		_pay(str(n.get("by", "")), n.board, n.pay)
	_close(n, "gone", now)


func _pay(who: String, island: String, coins: float) -> void:
	var p := person(who) if who != "" else null
	if p and not p.dead:
		p.coins += coins
	else:
		Books.give(_E()._region_named(island), coins)


## Somebody else has done it: what they did has really happened, and they have the pay.
func finish(n: Dictionary, now: float) -> void:
	var who := person(str(n.get("taker", "")))
	match n.kind:
		"supply":
			Books.store(_E()._region_named(n.board), n.good, float(n.get("loaded", 0.0)))
			Books.give(_E()._region_named(str(n.get("goods_from", n.board))), n.pay)
		"mail":
			Books.give(_E()._region_named(n.board), n.pay)
		"passage":
			Books.give(_E()._region_named(n.board), n.pay)
			var p := person(str(n.target))
			if p and not p.dead and not p.aboard and p.island == n.board:
				gen.settle(p, str(n.island), now)
		"lost":
			var owner := person(str(n.owner))
			var back := who == null or Notices.honest(who.traits)
			if back:
				_pay(str(n.owner), n.board, float(n.sum) - float(n.pay))
				_pay(str(n.get("taker", "")), n.board, float(n.pay))
				if owner and who:
					owner.memory.remember("brought_my_purse", who.id, 12.0)
					Living.write(owner, now, "got my purse back, thanks to %s" % who.real_name)
			else:
				_pay(str(n.taker), n.board, float(n.sum))
				Living.write(who, now, "found a purse in the street and said nothing")
				_close(n, "gone", now)
				return
		"bully":
			var foe := person(str(n.target))
			if foe == null or foe.dead:  # (alive, it said: nobody is paid for a corpse)
				if who and n.get("fought", false):
					Living.write(who, now, "went too far with %s, and got nothing for it" % n.target_name)
				withdraw(n, now)
				return
			if foe and who:
				if not n.get("fought", false) and float(who.power) * (0.6 + 0.8 * _rng.randf()) < float(foe.power):  # they came off worst: it hangs there again
					who.memory.remember("beat_me_up", foe.id, -20.0)
					Living.write(who, now, "went after %s and got a beating" % foe.real_name)
					n.merge({"state": "open", "taker": "", "taker_name": "", "posted": now}, true)
					return
				foe.memory.remember("beat_me_up", who.id, -20.0)
				Living.write(foe, now, "was put in my place by %s" % who.real_name)
			_pay(str(n.taker), n.board, n.pay)
		"haul":
			var l := _load_of(n)
			if not l.is_empty():
				l.loads = maxi(int(l.loads) - int(n.loads), 0)
			_pay(str(n.taker), n.board, n.pay)
		_:
			_pay(str(n.taker), n.board, n.pay)
	if who and n.kind in ["parcel", "haul", "bully"]:
		Living.write(who, now, {"parcel": "took a parcel to %s for a few coins", "haul": "carried %s up from the quay", "bully": "had it out with %s, and was paid for it"}[n.kind] % n.target_name)
	_close(n, "done", now)


## You have done it: the pay laid aside is yours (returned: how much).
func done_by_you(id: String, fallback: int) -> int:
	var n := find(id)
	if n.is_empty():
		return fallback
	_close(n, "done", _now(), "you")
	return int(n.pay)


# ---------------------------------------------------------------- before your eyes

func _board_near(island: String) -> Vector3:
	var me := _me()
	if me == null or me.get("_boat") != null:
		return Vector3(INF, INF, INF)
	var b: Vector3 = _E().QuestWorld.board_of(me, island)
	return b if b.is_finite() and b.distance_to(me.global_position) < SIGHT else Vector3(INF, INF, INF)


func _send(who: Node3D, at: Vector3, minutes: float) -> void:
	who.pastime.stop(who)
	who.set_meta("outing", {"id": "told", "kind": "", "name": "", "x": at.x, "z": at.z, "look": at, "until": _now() + minutes, "there": true, "told": true, "stay": true})
	who._update_routine()


## The parcel under their arm, till it is handed over.
func _carry(who: Node3D) -> void:
	var it := Props.goods("letter case")
	it.name = "Parcel"
	who._model.add_child(it)
	it.position = Vector3(0.12, 0.95, -0.34)
	who.set_meta("carries", true)


func _free(who: Node3D) -> void:
	var it: Node = who._model.get_node_or_null("Parcel") if who.get("_model") else null
	if it:
		it.queue_free()
		who.remove_meta("carries")
	if who.has_meta("outing") and who.get_meta("outing").has("told"):
		who.remove_meta("outing")
		who._update_routine()


func _line(who: Node3D, kind: String) -> String:
	return preload("res://src/view/talk.gd").line(who, kind)


func _process(delta: float) -> void:
	if not _queue.is_empty() and gen != null and not gen.world.is_empty():
		over(_queue.pop_front(), _now())
		return
	_wait -= delta / maxf(Engine.time_scale, 1.0)
	if _wait > 0.0 or gen == null or gen.world.is_empty() or _me() == null:
		return
	_wait = 0.5
	var here: String = gen.island_near(_me().global_position)
	if here == "" or not gen.notices.has(here):
		return
	_lay_purses(here)
	for n: Dictionary in gen.notices[here]:
		if n.has("coming") or n.state == "taken" and _busy.values().has(n.id):
			_act(n)


static func _gap(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _act(n: Dictionary) -> void:
	var now := _now()
	var id: String = n.get("coming", n.get("taker", ""))
	var who := person(id)
	if who == null or who.knocked_out or not who.is_physics_processing() or who.following:
		_busy.erase(id)
		n.erase("coming")  # (the books finish what was begun)
		return
	if who.action != "idle" and who.action != "fight_foe":
		return
	if n.has("coming"):
		var board: Vector3 = _E().QuestWorld.board_of(_me(), n.board)
		if n.state != "open" or not who.has_meta("outing"):
			_busy.erase(id)
			n.erase("coming")
			_free(who)
		elif _gap(who.global_position, board) < 2.9:
			take(n, who, now)
			who.face_towards(board)
			if who._rig:
				who._rig.gesture("interact")
			who.say_line(_line(who, "notice_take_" + n.kind).replace("{name}", str(n.target_name)), 4.0)
			_next(n, who)
			if n.kind == "parcel":
				_carry(who)
		return
	match n.kind:
		"parcel":
			var to := person(str(n.target))
			if to and _gap(to.global_position, who.global_position) < 2.8:
				who.say_line(_line(who, "notice_parcel").replace("{name}", to.real_name), 4.0)
				who.attention.look(to, 4.0)
				finish(n, now)
			else:
				_next(n, who)
		"lost":
			if _gap(Vector3(n.x, 0, n.z), who.global_position) < 2.8:
				if who._rig:
					who._rig.once("pick_up", 0.9)
				if Notices.honest(who.traits):
					who.say_line(_line(who, "notice_found").replace("{name}", str(n.target_name)), 4.0)
				finish(n, now)
		"bully":
			var foe := person(str(n.target))
			if who.given_up:  # they came off worst
				n.fought = true
				n.merge({"state": "open", "taker": "", "taker_name": "", "posted": now}, true)
				_busy.erase(id)
				_free(who)
			elif foe and foe.out_of_it():
				n.fought = true
				finish(n, now)
			elif foe and _gap(foe.global_position, who.global_position) < 5.0:
				if who.foe != foe:
					who.say_line(_line(who, "notice_bully").replace("{name}", foe.real_name), 3.0)
					who.foe = foe
					foe.foe = who
			else:
				_next(n, who)


func _next(n: Dictionary, who: Node3D) -> void:
	var to := person(str(n.get("target", "")))
	match n.kind:
		"parcel", "bully":
			if to:
				_send(who, to.global_position, 90.0)
		"lost":
			_send(who, Vector3(n.x, n.y, n.z), 90.0)
		_:
			_busy.erase(who.id)
			_free(who)


## Lost purses lie where they fell.
func _lay_purses(island: String) -> void:
	for n: Dictionary in gen.notices[island]:
		if n.kind != "lost" or not n.state in ["open", "taken"] or n.get("held", false):
			continue
		var at := Vector3(n.x, n.y, n.z)
		var near: bool = at.distance_to(_me().global_position) < 60.0
		var there: bool = _purses.has(n.id) and is_instance_valid(_purses[n.id])
		if near and not there:
			var node := Node3D.new()
			node.name = "Purse"
			var bag: Node3D = Props.goods("sack")
			bag.scale *= 0.24
			node.add_child(bag)
			node.add_to_group("interactable")
			node.set_meta("kind", "purse")
			node.set_meta("notice", n.id)
			gen.add_child(node, true)
			node.global_position = at
			_purses[n.id] = node
		elif there and not near:
			_purses[n.id].queue_free()
			_purses.erase(n.id)


# ---------------------------------------------------------------- what the board shows

const TITLES := {"mail": "MAIL", "parcel": "PARCEL", "supply": "NEEDED", "haul": "HANDS\nWANTED", "lost": "LOST", "passage": "PASSAGE", "bully": "TROUBLE"}


## The sheets on a board: one a notice, struck over with a name once somebody has it. Redrawn only when something changed.
func pin(board: Node3D) -> void:
	var list: Array = gen.notices.get(str(board.get_meta("island", "")), []).filter(func(n: Dictionary) -> bool: return n.kind != "wanted" and n.state != "gone")
	list = list.slice(maxi(list.size() - 6, 0))
	var now := hash(list.map(func(n: Dictionary) -> Array: return [n.id, n.state, n.taker_name]))
	if int(board.get_meta("pinned", 0)) == now:
		return
	board.set_meta("pinned", now)
	var old := board.get_node_or_null("Sheets")
	if old:
		board.remove_child(old)
		old.queue_free()
	var poster := board.get_node_or_null("Poster") as Label3D  # the wanted poster keeps the left half
	if poster:
		poster.font_size = 64 if list.is_empty() else 38
		poster.width = 760.0 if list.is_empty() else 320.0
		poster.position.x = 0.0 if list.is_empty() else -0.5
	var on_ := Node3D.new()
	on_.name = "Sheets"
	board.add_child(on_)
	var lie := 0
	for n: Dictionary in list:  # what is to be carried stands at the foot of the board until somebody takes it
		if n.state == "open" and n.kind in ["parcel", "mail"] and lie < 3:
			var it: Node3D = Props.goods("letter case" if n.kind == "parcel" else "sack")
			if n.kind == "mail":
				it.scale *= 0.45
			it.position = Vector3(-0.7 + 0.7 * lie, 0.0, 0.42)
			on_.add_child(it)
			lie += 1
	for k in list.size():
		var n: Dictionary = list[k]
		var at := Vector3(0.09 + 0.275 * (k % 3), 1.78 - 0.53 * (k / 3), 0.062)
		var tilt := (posmod(hash(n.id), 11) - 5) * 0.012
		var sheet := MeshInstance3D.new()
		var quad := BoxMesh.new()
		quad.size = Vector3(0.25, 0.44, 0.004)
		sheet.mesh = quad
		sheet.material_override = _paper(n.state != "open")
		sheet.position = at
		sheet.rotation.z = tilt
		on_.add_child(sheet)
		_write(on_, "%s\n%s" % [TITLES[n.kind], str(n.target_name).trim_prefix("Mail for ")], at + Vector3(0, 0.05, 0.004), 24, Color(0.16, 0.1, 0.06), tilt)
		_write(on_, ("%d coins" % int(n.pay)) if n.state == "open" else ("DONE\n%s" if n.state == "done" else "TAKEN\n%s") % n.taker_name, at + Vector3(0, -0.15, 0.004), 24, Color(0.16, 0.1, 0.06) if n.state == "open" else Color(0.55, 0.08, 0.05), tilt)


static var _papers := {}


static func _paper(old: bool) -> StandardMaterial3D:
	if not _papers.has(old):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("#a8956f") if old else Color("#e6d9b8")
		m.roughness = 1.0
		_papers[old] = m
	return _papers[old]


func _write(to: Node3D, text: String, at: Vector3, size: int, ink: Color, tilt: float) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = preload("res://assets/fonts/CrimsonPro.ttf")
	l.font_size = size
	l.pixel_size = 0.0021
	l.width = 114.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.line_spacing = -7.0
	l.outline_size = 0
	l.modulate = ink
	l.position = at
	l.rotation.z = tilt
	l.visibility_range_end = 25.0
	to.add_child(l)


## Lines for the board's page: who has what, and what is done.
func status(island: String) -> Array:
	var out: Array = []
	for n: Dictionary in gen.notices.get(island, []):
		if n.state == "taken":
			out.append(tr("Taken: %s — %s, %s") % [_short(n), n.taker_name, Notices.ago(_now() - float(n.get("taken_at", _now())))])
		elif n.state == "done":
			out.append(tr("Done: %s — %s, %s") % [_short(n), n.taker_name, Notices.ago(_now() - float(n.get("closed", _now())))])
	return out


static func _short(n: Dictionary) -> String:
	return "%s, %s" % [str(TITLES.get(n.kind, "WANTED")).replace("\n", " ").capitalize(), str(n.target_name).trim_prefix("Mail for ")]
