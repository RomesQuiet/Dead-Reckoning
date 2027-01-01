extends RefCounted
## Looking for somebody (ADR-023, developer, 2026-12-31: "there must be an area for the player to search for that person, in real time, that
## is it may ask people who they are"). player.seeks: person id -> {x, z, r, name, how, words, looks, found, at}. The area is what you were
## TOLD, never where they are: their street from whoever sent you, then smaller as people tell you what they know. It becomes the person
## once you see them and know it is them (they gave you the name, somebody pointed, you knew them by the description); out of sight again
## it is where you last saw them, and that gets old. Child of the quest log (quest_log.gd), ticked once a second.

const Describe := preload("res://src/view/people/describe.gd")
const SEEN := 28.0  ## metres at which you make somebody out
const KNOW_BY_LOOKS := 8.0
const STALE := 60.0  ## how wide "last seen here" grows
const WIDTHS := {"street": 45.0, "town": 90.0}

var log: Node
var _now_seen := {}  ## person id -> their body, while you have them in sight and know who it is


func _p() -> Node3D:
	return log.get_parent()._player()


func _gen() -> Node:
	return log.get_parent()._gen()


static func _t(s: String) -> String:
	return str(TranslationServer.translate(s))


func body(id: String) -> Node3D:
	return log.get_parent().QuestWorld._person(log.get_tree(), id)


## Everybody your open quests make you look for (the followed quest's first).
func sought() -> Array:
	var p := _p()
	if p == null:
		return []
	var first: Array = log.people_of(p.tracked)
	return first + p.seeks.keys().filter(func(id: String) -> bool: return not id in first)


func about(name: String) -> bool:
	var p := _p()
	return p != null and p.seeks.values().any(func(k: Dictionary) -> bool: return k.name == name)


## The search begins: round the street they live on, shifted so that the middle is not the door (the same every time).
func begin(id: String, name: String) -> void:
	var p := _p()
	if p.seeks.has(id):
		return
	var n := body(id)
	if n == null:
		return
	var home: Vector2 = preload("res://src/view/asking.gd")._home(n)
	var gen := _gen()
	var street: String = gen.street_at(Vector3(home.x, 0, home.y))
	var r: float = WIDTHS.street if street != "" else WIDTHS.town * 0.7
	var off := Vector2.from_angle(posmod(hash([id, "seek"]), 628) / 100.0) * r * (0.25 + 0.35 * posmod(hash([id, "far"]), 100) / 100.0)
	p.seeks[id] = {"x": home.x + off.x, "z": home.y + off.y, "r": r, "name": name, "how": "told", "where": street if street != "" else "", "town": str(gen.town_at(Vector3(home.x, 0, home.y)).get("name", "")), "looks": Describe.words(n), "found": known(n), "at": log.get_node("/root/World").clock.minutes}


## Do you know that this body is that person?
static func known(n: Node) -> bool:
	return not n._stats.get("hidden_name", false) or n.memory.has("introduced")


## Somebody told you where they are (asking.gd). False = you are not looking for them.
func hear(id: String, at: Vector2, r: float, how: String, by: String) -> bool:
	var p := _p()
	if not p.seeks.has(id):
		return false
	var k: Dictionary = p.seeks[id]
	if how == "sees":
		k.found = true
		_mark(k, at, 0.0, "seen")
		var n := body(id)
		if n:
			_now_seen[id] = n
	elif k.how != "seen" or float(k.r) > r or log.get_node("/root/World").clock.minutes - float(k.at) > 40.0:
		if _now_seen.has(id):
			return true  # (you have them before your eyes)
		if r > float(k.r) and k.how == "heard" and log.get_node("/root/World").clock.minutes - float(k.at) < 40.0 and at.distance_to(Vector2(float(k.x), float(k.z))) < r + float(k.r):
			log.get_node("/root/SaveGame").hint(_t("Looking for %s") % k.name, _t("%s knew no more than you do already.") % by)
			return true  # (the same place, only vaguer)
		var smaller: bool = r < float(k.r) - 3.0
		_mark(k, at, maxf(r, 12.0), "heard")
		k.by = by
		log.get_node("/root/SaveGame").hint(_t("Looking for %s") % k.name, (_t("%s told you more: the search area is smaller now.") if smaller else _t("%s sent you somewhere else: the search area has moved.")) % by)
	return true


func _mark(k: Dictionary, at: Vector2, r: float, how: String) -> void:
	k.x = at.x
	k.z = at.y
	k.r = r
	k.how = how
	k.at = log.get_node("/root/World").clock.minutes


## Can you see them now (their head from yours, no wall between)?
func in_sight(n: Node3D) -> bool:
	var p := _p()
	if n.aboard or not n.is_visible_in_tree() or n.global_position.distance_to(p.global_position) > (95.0 if log.get_parent().stories.on_heels(str(n.id)) else SEEN):
		return false
	var ray := PhysicsRayQueryParameters3D.create(p.global_position + Vector3.UP * 1.6, n.global_position + Vector3.UP * 1.5, 1)
	return p.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func tick() -> void:
	var p := _p()
	var now: float = log.get_node("/root/World").clock.minutes
	var want := {}
	for id: String in log.all_people():
		want[id] = true
		begin(id, log.all_people()[id])
	for id: String in p.seeks.keys():
		if not want.has(id):
			p.seeks.erase(id)
			_now_seen.erase(id)
			continue
		var k: Dictionary = p.seeks[id]
		var n := body(id)
		if n == null:
			_now_seen.erase(id)
			continue
		var seen := in_sight(n)
		if known(n):
			k.found = true
		elif seen and n.global_position.distance_to(p.global_position) < KNOW_BY_LOOKS and _looked_at(n):
			k.found = true  # by what you were told of them
			log.get_node("/root/SaveGame").hint(_t("That must be %s") % k.name, Describe.words(n).capitalize().left(1) + Describe.words(n).substr(1) + ".")
		if seen and k.found:
			if not _now_seen.has(id) and k.how != "seen":
				log.get_node("/root/SaveGame").hint(_t("Found: %s") % k.name, _t("The mark shows them while you have them in sight."))
			_now_seen[id] = n
			_mark(k, Vector2(n.global_position.x, n.global_position.z), 0.0, "seen")
		elif _now_seen.has(id):
			_now_seen.erase(id)
			k.r = 10.0
		elif k.how == "seen" and float(k.r) < STALE:
			k.r = clampf(10.0 + (now - float(k.at)) * 0.8, 10.0, STALE)


func _looked_at(n: Node3D) -> bool:
	var cam := n.get_viewport().get_camera_3d()
	return cam != null and (-cam.global_basis.z).dot(cam.global_position.direction_to(n.global_position + Vector3.UP * 1.2)) > 0.965


## {name, pos, radius}: them, if you have them before your eyes; else the ground to search.
func mark(id: String) -> Dictionary:
	var p := _p()
	var k: Dictionary = p.seeks.get(id, {})
	if k.is_empty():
		return {}
	var n: Variant = _now_seen.get(id)
	if n != null and is_instance_valid(n) and n.is_inside_tree():
		return {"name": k.name, "pos": n.global_position, "radius": 0.0}
	return {"name": k.name, "pos": _ground(float(k.x), float(k.z)), "radius": maxf(float(k.r), 6.0)}


func _ground(x: float, z: float) -> Vector3:
	var gen := _gen()
	return Vector3(x, maxf(gen.terrain.terrain.height_fast(x, z), 0.0) if gen and gen.terrain else 0.0, z)


func exact(id: String) -> bool:
	return _now_seen.has(id)


## What to do next about them, in a line.
func goal(id: String) -> String:
	var p := _p()
	var k: Dictionary = p.seeks.get(id, {})
	if k.is_empty():
		return ""
	if exact(id):
		return _t("That's %s, over there.") % k.name
	match str(k.how):
		"seen":
			return _t("You last saw %s here. Look round, or ask people.") % k.name
		"heard":
			return _t("%s says %s is in the marked area. Look there, or ask on.") % [k.get("by", "?"), k.name]
	return _t("Find %s in the marked area%s. Ask people: \"Where is %s?\"") % [k.name, (" (%s)" % k.where.get_slice(",", 0)) if k.where != "" else ((" (%s)" % k.town) if k.town != "" else ""), str(k.name).get_slice(" ", 0)]


## What you were told of them: where they live, what they look like.
func know(id: String) -> String:
	var k: Dictionary = _p().seeks.get(id, {})
	if k.is_empty():
		return ""
	var where := (_t("lives on %s") % k.where if k.where != "" else "") + ((_t(" in %s") if k.where != "" else _t("lives in %s")) % k.town if k.town != "" else "")
	return "%s%s. %s" % [k.name, (": " + where) if where != "" else "", _upper(k.looks) + "." if k.looks != "" else ""]


static func _upper(s: String) -> String:
	return s.left(1).to_upper() + s.substr(1)


## Out of a save (a file players can edit).
static func clean(data: Variant) -> Dictionary:
	var out := {}
	for id: Variant in data if data is Dictionary else {}:
		var k: Variant = data[id]
		if id is String and k is Dictionary and k.get("name") is String and ["x", "z", "r", "at"].all(func(f: String) -> bool: return k.get(f) is float or k.get(f) is int):
			out[id] = {"x": float(k.x), "z": float(k.z), "r": clampf(float(k.r), 0.0, 400.0), "at": float(k.at), "name": k.name, "how": str(k.get("how", "told")), "where": str(k.get("where", "")), "town": str(k.get("town", "")), "looks": str(k.get("looks", "")), "found": k.get("found") == true, "by": str(k.get("by", ""))}
	return out
