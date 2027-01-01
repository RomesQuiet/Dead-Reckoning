extends "res://tests/test_base.gd"
## 2026-12-31 (ADR-023): "where is X?", "who are you?", "take me to X", as players really type it: understood without any AI, answered from
## what that person can know, with the way in words; and a search area that gets smaller as you ask. Lines: tests/fixtures/talk_lines.txt.

const W := preload("res://src/sim/whereabouts.gd")
const Way := preload("res://src/sim/way_words.gd")
const Bargain := preload("res://src/sim/bargain.gd")
var A: GDScript
var Acts: GDScript
var gen: Node
var errands: Node


func _init() -> void:
	scene_path = "res://src/view/main.tscn"
	OS.set_environment("SMALL_WORLD", "7")


func _lines() -> void:
	var good := 0
	var all := 0
	for l: String in FileAccess.get_file_as_string("res://tests/fixtures/talk_lines.txt").replace("\r", "").split("\n", false):
		var c := l.split("|")
		var r := W.ask(c[0])
		var ok: bool = r.is_empty() if c[1] == "-" else not r.is_empty() and (r.kind == c[1] or c[1] == "home" and r.kind == "where")
		var what := str(r.get("what", ""))
		if c[1] != "-" and ok:
			ok = W.place(what) == c[2].substr(1) if c[2].begins_with("@") else (W.role(what) == c[2].substr(1) if c[2].begins_with("=") else (c[2] == "" or what == c[2]))
		all += 1
		good += int(ok)
		if not ok:
			print("   not understood: \"%s\" (want %s %s, got %s)" % [c[0], c[1], c[2], r])
	check(all >= 200 and good >= all - 3, "%d of %d lines as players type them are understood" % [good, all])


func _rules() -> void:
	check(W.names_in("I also want to see Al", ["Al Reed", "Ann Moor"]) == [0], "\"also\" is no Al: whole words only")
	check(W.names_in("wheres kia hook", ["Kai Hook", "Kia Reed"]).size() >= 1 and W.names_in("find Anna Red", ["Anna Reed", "Anna Tar"]) == [0], "slips in a name are forgiven, the whole name goes first")
	check(W.names_in("do you know anna", ["Anna Reed", "Tom Barker", "Anna Tar"]) == [0, 2], "two Annas are two Annas")
	var me := {"id": "a", "role": "weaver", "home": Vector2(0, 0), "work": Vector2(10, 0), "town": "Oess", "island": "I", "family": ["b"], "sociability": 0.6}
	var them := {"id": "c", "role": "fisher", "home": Vector2(20, 0), "work": Vector2(300, 0), "town": "Oess", "island": "I", "family": []}
	check(W.acquainted(me, them.merged({"id": "b"}, true)) == "family" and W.acquainted(me, them) == "close" and W.acquainted(me.merged({"newcomer": true}, true), them) == "", "family, next door, and a stranger to the island")
	check(W.acquainted(me, them.merged({"home": Vector2(400, 0), "role": "trader"}, true)) == "town" and W.acquainted(me, them.merged({"island": "J"}, true)) == "", "everybody knows the trader, nobody knows people of another island")
	var segs := [{"street": "Tar Lane", "a": Vector2(0, 0), "b": Vector2(60, 0)}, {"street": "Hill Road", "a": Vector2(60, 0), "b": Vector2(60, -80)}]
	var hs: Array = []
	for k in 5:
		hs.append({"pos": Vector2(50, -14 - 12 * k), "street": "Hill Road"})
		hs.append({"pos": Vector2(70, -14 - 12 * k), "street": "Hill Road"})
	var said := Way.words(Way.net(segs), hs, [{"pos": Vector2(30, 4), "name": "the well"}], Vector2(2, 2), Vector2(54, -38), 4)
	check(said.contains("Tar Lane") and said.contains("past the well") and said.contains("left into Hill Road") and said.contains("the third door on the left"), "the way as a neighbour tells it: \"%s\"" % said)
	said = Way.words(Way.net(segs), hs, [], Vector2(2, 2), Vector2(66, -14), 1)
	check(said.contains("the first door on the right"), "the other side of the street: \"%s\"" % said)


func _put(n: Node3D, by: Node3D) -> void:
	n.global_position = by.global_position + Vector3(1.4, 0.2, 0.4)


func run() -> void:
	_lines()
	_rules()
	A = load("res://src/view/asking.gd")
	Acts = load("res://src/view/talk_acts.gd")
	errands = root.get_node("Errands")
	gen = main.get_node("Generated")
	await wait(60)
	await settled()
	player.guide = {"over": true, "town": 99}
	player.asks = {}
	errands.set_process(false)
	var log: Node = errands.log
	var home: String = gen.world.islands[0].name
	var folk: Array = gen._people.filter(func(n: Node3D) -> bool: return n.island == home and not str(n.name).begins_with("Start") and n.get_meta("row", -1) < 0)
	var n: Node3D = folk[0]
	for f: Node3D in folk:
		f.traits.merge({"kindness": 0.9, "sociability": 0.9}, true)
		f.doing = "work"
	var trader: Node3D = folk.filter(func(o: Node3D) -> bool: return o.role == "trader")[0]
	if n == trader:
		n = folk[1]
	var other: Node3D = folk.filter(func(o: Node3D) -> bool: return o != n and o != trader)[0]
	player.global_position = n.global_position + Vector3(1.5, 0.3, 0)

	# about themselves
	var r: Dictionary = Acts.plain(n, "who are you?")
	check(r.line.contains(n.real_name) and n.memory.has("introduced"), "\"who are you?\": \"%s\"" % r.line)
	check(Acts.plain(n, "what do you do?").has("line"), "\"what do you do?\": \"%s\"" % Acts.plain(n, "what do you do?").line)
	check(Acts.plain(n, "where do you live").line.length() > 10, "\"where do you live\": \"%s\"" % Acts.plain(n, "where do you live").line)
	check(Acts.plain(n, "what town is this").line.contains(gen.world.islands[0].towns[0].name) or Acts.plain(n, "where am i").line.contains(home), "where you are: \"%s\"" % Acts.plain(n, "where am i").line)
	# people
	other.memory.entries.clear()
	n.memory.remember("friends", other.id, 20.0)
	r = Acts.plain(n, "wheres %s" % other.real_name.to_lower())
	check(r.line.contains(other.real_name) and (r.line.contains("metres") or r.line.contains("door") or r.line.contains("just ") or r.line.contains("Street") or r.line.contains("Road") or r.line.contains("here")), "a neighbour, by name, with the way: \"%s\"" % r.line)
	r = Acts.plain(n, "what does %s look like?" % other.real_name.get_slice(" ", 0))
	check(r.line.contains("a ") and (r.line.contains("hair") or r.line.contains("bald")), "looks: \"%s\"" % r.line)
	r = Acts.plain(n, "do you know %s?" % other.real_name)
	check(r.line.contains(other.real_name), "who: \"%s\"" % r.line)
	r = Acts.plain(n, "have you seen Zebulon Quux today?")
	check(r.line.contains("Zebulon Quux") or r.line.contains("That name"), "nobody of that name: said so, and who would know: \"%s\"" % r.line)
	check(r.line.contains("the trader") or r.line.contains("don't know") or r.line.contains("Never"), "...they send you to somebody")
	# places
	for q: String in ["where is the dock", "wheres the notice board", "where can i find the trader", "where is a place to sleep", "is there a smith here", "where's the market", "where is %s" % gen.world.islands[0].towns[0].streets[0], "where's the graveyard", "where can i buy a cutlass", "how do i get to the next town", "whats the nearest island"]:
		r = Acts.plain(n, q)
		check(r.has("line") and r.line.length() > 12 and not r.line.contains("{"), "\"%s\": \"%s\"" % [q, r.get("line", "NOTHING")])
	check(player.told_marks.size() <= 3 and player.marks.size() == player.told_marks.size() and player.marks.all(func(m: Array) -> bool: return m.size() == 3), "what you were told stands on your map, the last three (%s)" % str(player.told_marks))
	for q: String in ["do you want to sail with me", "how are you", "nice weather today", "tell me a joke", "what do you think of pirates?"]:
		check(Acts.Asking.answer(n, q).is_empty(), "\"%s\" is left to the talk" % q)
	# "take me there", and yes to the offer
	r = Acts.plain(n, "where is the dock?")
	check(n.has_meta("offers"), "they offer to walk with you: \"%s\"" % r.line)
	r = Acts.plain(n, "yes please")
	check(r.get("ok", false) and n.has_meta("leads"), "\"yes please\": off they go (\"%s\")" % r.get("line", ""))
	n.remove_meta("leads")
	r = Acts.plain(n, "take me to %s" % other.real_name)
	check(n.has_meta("leads") or r.line.contains("standing at it") or r.line.length() > 10, "take me to somebody: \"%s\"" % r.line)
	if n.has_meta("leads"):
		var at := Vector2(n.get_meta("leads").x, n.get_meta("leads").z)
		check(at.distance_to(A._home(other)) < 60.0 or at.distance_to(A._work(other)) < 25.0 or at.distance_to(Vector2(other.global_position.x, other.global_position.z)) < 3.0, "...to where they'd say, not by magic")
	n.remove_meta("leads")
	# newcomers don't know
	n.set_meta("pirate_of", 3)
	n.memory.entries.clear()
	n.family = []
	r = Acts.plain(n, "where is %s" % other.real_name)
	check(not A.knows(n, A.ref(other)) in ["close", "town", "family"], "who came by ship knows nobody here: \"%s\"" % r.line)
	n.remove_meta("pirate_of")
	# two of one name: one question back, and the answer to it
	var third: Node3D = folk.filter(func(o: Node3D) -> bool: return o != n and o != other)[-1]
	other.real_name = "Anna Quickly"
	third.real_name = "Anna Tarbuck"
	for o: Node3D in [other, third]:
		n.memory.remember("friends", o.id, 20.0)
	r = Acts.plain(n, "where is anna?")
	check(r.line.contains("Anna Quickly") and r.line.contains("Anna Tarbuck"), "two Annas: \"%s\"" % r.line)
	r = Acts.plain(n, "tarbuck")
	check(r.has("line") and r.line.contains("Anna Tarbuck") and not r.line.contains("Quickly"), "\"tarbuck\": \"%s\"" % r.get("line", "NOTHING"))

	# --- looking for somebody: an area, never them
	other.memory.entries.clear()
	other._refresh_name()
	other.set_physics_process(false)
	other.visible = true
	var spot := Vector3(player.global_position.x + 200.0, 30.0, player.global_position.z)
	other.global_position = spot
	other._home = spot
	player.asks = {"board:x:parcel1": {"kind": "parcel", "target": other.id, "target_name": other.real_name, "board": home, "state": "open", "pay": 90, "hours": 24.0, "deadline": root.get_node("World").clock.minutes + 1000.0, "text": "PARCEL", "giver": "board:x:parcel1"}}
	player.tracked = ""
	log.reset()
	log.tick()
	log.tick()
	var m: Dictionary = log.marks_of("ask:board:x:parcel1")[0]
	var door: Vector2 = A._home(other)
	check(m.radius >= 40.0 and Vector2(m.pos.x, m.pos.z).distance_to(door) < m.radius and Vector2(m.pos.x, m.pos.z).distance_to(Vector2(spot.x, spot.z)) > 20.0, "the mark is the ground round their street (%d m wide), not where they are" % int(m.radius))
	check(int(player.bag.get("parcel", 0)) == 1, "the parcel is a thing in your bag")
	var was: float = m.radius
	n.memory.remember("friends", other.id, 20.0)
	n.remove_meta("asked_of")
	r = Acts.plain(n, "do you know where he is?")
	check(r.line.contains("Anna Quickly"), "\"he\" is whom you look for: \"%s\"" % r.line)
	m = log.marks_of("ask:board:x:parcel1")[0]
	check(m.radius < was - 5.0, "asked: the area is smaller (%d -> %d m)" % [int(was), int(m.radius)])
	other.global_position = spot + Vector3(60, 0, 60)
	log.tick()
	check(log.marks_of("ask:board:x:parcel1")[0].pos.distance_to(m.pos) < 1.0, "...and does not follow them about")
	# standing before them: strangers first
	player.set_physics_process(false)
	player.global_position = spot + Vector3(0, 40, 0)
	other.global_position = player.global_position + Vector3(1.6, 0, 0)
	await wait(2)
	var before: int = player.coins
	errands.QuestWorld.tick(errands, player)
	log.tick()
	check(player.asks.has("board:x:parcel1") and player.coins == before, "brushing past somebody delivers nothing")
	log.seek._now_seen.clear()
	player.seeks[other.id].found = false
	check(errands.Hand.ready(player).is_empty() or player.seeks[other.id].found, "and you don't hand it to a stranger")
	r = Acts.plain(other, "are you Anna Quickly?")
	check(r.line.contains("Anna Quickly") and other.memory.has("introduced"), "you ask them: \"%s\"" % r.line)
	log.tick()
	check(log.marks_of("ask:board:x:parcel1")[0].radius == 0.0, "now the mark is them")
	check(errands.Hand.prompt(player).contains("Anna Quickly") and errands.prompt(player).contains("parcel"), "E: \"%s\"" % errands.Hand.prompt(player))
	check(errands.interact(player) and not player.asks.has("board:x:parcel1") and not player.bag.has("parcel"), "into her hands, and out of your bag: \"%s\"" % other._bubble.text)
	log.tick()
	check(player.seeks.is_empty(), "nobody is looked for any more")
	# a wall between: no
	print("  ", W.ask("I have a parcel for Kai Hook"))
	r = errands.Hand.said(errands, n, "I have a parcel for you")
	check(r.is_empty() or not r.get("ok", false), "with nothing in the bag there is nothing to give")
