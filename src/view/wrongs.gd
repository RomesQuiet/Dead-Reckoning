extends RefCounted
## What was done to the people of an island, and who carries it (2026-12-26, developer: "all those robberies... NPCs near
## the player should remember those very well so there are really interesting quests"). A wrong is a real event of the
## world's books or of what happened before your eyes: which crew (or you), what, when (world_gen.wrongs, saved). Some
## people of that island are its victims, always the same ones: they remember who did it, it is in their diary and in what
## they say as you pass, and the quest they ask of you is about THAT crew, which sails somewhere right now. Data:
## data/wrongs.json. Information rule: a cargo's owner doesn't know who took it until somebody finds out. Static.

const Data := preload("res://src/sim/data.gd")
const KEEP := 14  ## wrongs an island still talks of
const DAYS := 40.0
static var _cfg: Dictionary = {}
static var _spoke := -100000


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = Data.load_json("res://data/wrongs.json")
	return _cfg


## Writes one down: {kind, crew (id, -1 = you), name, captain?, good?, from?, to?, minutes}. Newest last.
static func note(gen: Node, island: String, w: Dictionary) -> void:
	var list: Array = gen.wrongs.get(island, [])
	list.append(w)
	gen.wrongs[island] = list.slice(-KEEP)


static func _key(w: Dictionary) -> int:
	return hash([w.kind, int(w.crew), int(w.minutes)])


## The wrong this person carries, or {}. Always the same one for the same person while the island remembers it.
static func of(gen: Node, npc: Node) -> Dictionary:
	if npc.has_meta("wrong"):  # (it happened to them before your eyes)
		return npc.get_meta("wrong")
	var home: String = npc.island if npc.island != "" else npc.home_island
	var now: float = npc.get_node("/root/World").clock.minutes
	var list: Array = gen.wrongs.get(home, [])
	for i in range(list.size() - 1, -1, -1):
		var w: Dictionary = list[i]
		if now < float(w.minutes) or now - float(w.minutes) > DAYS * 1440.0:
			continue
		var kind: Dictionary = cfg().kinds[w.kind]
		if posmod(hash([npc.id, _key(w)]), int(kind.roles.get(npc.role, kind.odds))) == 0:
			return w
	return {}


## Everything a line about it can name.
static func words(npc: Node, w: Dictionary) -> Dictionary:
	var c := cfg()
	var pick := func(what: String, n: int) -> int:
		return posmod(hash([npc.id, _key(w), what]), n)
	var kin: Array = c.kin[pick.call("kin", c.kin.size())]
	var home: String = npc.island if npc.island != "" else npc.home_island
	var days := int((float(npc.get_node("/root/World").clock.minutes) - float(w.minutes)) / 1440.0)
	return {"thing": c.things[pick.call("thing", c.things.size())], "rel": kin[0], "kin": kin[1], "crew": str(w.name), "captain": str(w.get("captain", "their captain")),
		"good": str(w.get("good", "")), "from": str(w.get("from", "")), "home": home, "giver": npc.real_name, "ago": "today" if days <= 0 else "yesterday" if days == 1 else "%d days ago" % days}


static func _cap(s: String) -> String:
	return s.left(1).to_upper() + s.substr(1)


static func fill(text: String, v: Dictionary) -> String:
	for k: String in v:
		text = text.replace("{%s}" % k, str(v[k]))
	var out := _cap(text)
	for mark: String in [". ", "? ", "! ", "\""]:  # ("the Bone Pirates" at the head of a sentence)
		out = out.replace(mark + "the ", mark + "The ").replace(mark + "my ", mark + "My ")
	return out


static func _one(npc: Node, w: Dictionary, pool: Array, what: String) -> String:
	return pool[posmod(hash([npc.id, _key(w), what]), pool.size())]


## They take it in: a memory of who did it, a line in their diary. Once.
static func carry(npc: Node, w: Dictionary) -> void:
	if w.is_empty():
		return
	var about := "player" if int(w.crew) < 0 else "crew:%d" % int(w.crew)
	if npc.memory.has_about("wronged_" + str(w.kind), about):
		return
	npc.memory.remember("wronged_" + str(w.kind), about, -30.0)
	npc.life_log.append({"minutes": float(w.minutes), "text": fill(cfg().kinds[w.kind].log, words(npc, w)), "with": ""})


## What the AI is told about it ("" = nothing).
static func ai_note(gen: Node, npc: Node) -> String:
	var w := of(gen, npc) if gen else {}
	if w.is_empty():
		return ""
	var s := " What you carry with you: " + fill(cfg().kinds[w.kind].note, words(npc, w))
	return s + (" It was the player who did it: you are cold and hurt." if int(w.crew) < 0 else "")


## Once a second: people near you who carry something take it in, and now and then one says it aloud as you pass.
static func tick(errands: Node, p: Node3D) -> void:
	var gen: Node = errands._gen()
	if gen == null or gen.wrongs.is_empty() or p.get("_boat") != null:
		return
	for n: Node3D in p.get_tree().get_nodes_in_group("npc"):
		var d := n.global_position.distance_squared_to(p.global_position)
		if d > 625.0 or not n.is_physics_processing() or not n.can_talk() or n.following:
			continue
		if not n.has_meta("wrong_seen"):
			n.set_meta("wrong_seen", true)
			carry(n, of(gen, n))
		if d > 42.0 or n.action != "idle" or n.doing == "sleep" or Time.get_ticks_msec() - _spoke < 22000 or Time.get_ticks_msec() - n.last_spoke_msec < 9000:
			continue
		var day: int = errands.get_node("/root/World").clock.day()
		if int(n.get_meta("wrong_told", -1)) == day:
			continue
		var line := says(gen, n)
		if line != "":
			n.set_meta("wrong_told", day)
			_spoke = Time.get_ticks_msec()
			n.say_line(line, 5.0)
			return


## What they say of it today ("" = they carry nothing).
static func says(gen: Node, npc: Node) -> String:
	var w := of(gen, npc)
	if w.is_empty():
		return ""
	var v := words(npc, w)
	if int(w.crew) < 0:
		return fill(_one(npc, w, cfg().you, "you"), v)
	if w.get("settled", false):
		if not npc.memory.has("avenged_me"):
			npc.memory.remember("avenged_me", "player", 25.0)
		return fill(_one(npc, w, cfg().settled, "settled"), v)
	if w.kind != "cargo" and gen.order and gen.order.CrewInfo(int(w.crew)).is_empty():
		return fill(_one(npc, w, cfg().gone, "gone"), v)
	return fill(_one(npc, w, cfg().kinds[w.kind].tell, "tell%d" % npc.get_node("/root/World").clock.day()), v)


## You beat this crew: whoever suffered from them will hear of it.
static func settle(gen: Node, crew: int) -> void:
	for island: String in gen.wrongs:
		for w: Dictionary in gen.wrongs[island]:
			if int(w.crew) == crew:
				w.settled = true


## Where they were last heard of: the island whose waters they are in, or are bound for.
static func _where(gen: Node, info: Dictionary) -> String:
	var isl: Array = gen.world.islands
	if int(info.to) >= 0 and int(info.to) < isl.size():
		return "last seen making for %s" % isl[int(info.to)].name
	return "last seen off %s" % isl[clampi(int(info.island), 0, isl.size() - 1)].name


## A save's wrongs, checked (a file players can edit).
static func clean(data: Variant) -> Dictionary:
	var out := {}
	for island: Variant in (data if data is Dictionary else {}):
		if not island is String or not data[island] is Array:
			continue
		var good: Array = []
		for w: Variant in data[island]:
			if w is Dictionary and cfg().kinds.has(w.get("kind")) and (w.get("crew") is float or w.get("crew") is int) and (w.get("minutes") is float or w.get("minutes") is int) and w.get("name") is String:
				good.append(w)
		out[island] = good.slice(-KEEP)
	return out
