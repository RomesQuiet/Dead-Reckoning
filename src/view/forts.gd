extends RefCounted
## The pay chest and the stores of a Marine post (ADR-023, laws 0 and 1): what is in them was paid out of the World Government's chest and
## bought from the island, on a pay day every week, and is there until somebody takes or burns it. gen.posts {key: {coins, food, timber,
## day: the last pay day}}, saved. The things stand there while you are near. Static (called from quest_world.gd).

const Books := preload("res://src/sim/books.gd")
const Market := preload("res://src/sim/market.gd")
const Ledger := preload("res://src/sim/ledger.gd")
const Save := preload("res://src/sim/save.gd")
const Props := preload("res://src/view/props.gd")
const Sfx := preload("res://src/view/sfx.gd")
const NEAR := 220.0
const GONE := 320.0
const PAY := {"base": 1500, "fortress": 4000, "hq": 12000}
const STORE := {"base": {"food": 24.0, "timber": 8.0}, "fortress": {"food": 60.0, "timber": 16.0}, "hq": {"food": 120.0, "timber": 30.0}}
const WEEK := 7

static var nodes := {}  ## key -> [chest, stores or null, ash or null]


static func content(gen: Node, key: String, kind: String, island: String, robbed: Dictionary) -> Dictionary:
	var day: int = gen.get_node("/root/World").clock.day()
	if not gen.posts.has(key) and not robbed.is_empty():  # (an older save: you have been here)
		gen.posts[key] = {"coins": 0, "food": 0.0, "timber": 0.0, "day": day}
	var b: Dictionary = gen.posts.get_or_add(key, {"coins": 0, "food": 0.0, "timber": 0.0, "day": -1000})
	if day - int(b.day) < WEEK:
		return b
	b.day = day
	robbed.clear()
	b.coins = int(b.coins) + int(gen.order.Spend(maxf(float(PAY[kind]) - float(b.coins), 0.0)))
	var r: Dictionary = gen._regions_by_name().get(island, {})
	for good: String in STORE[kind]:
		var got := Books.draw(r, good, maxf(float(STORE[kind][good]) - float(b[good]), 0.0), 0.2)
		b[good] = float(b[good]) + got
		Books.give(r, gen.order.Spend(got * (Ledger.price(r) if good == "food" else Market.price(r, good))))
	return b


static func tick(errands: Node, p: Node3D) -> void:
	var gen: Node = errands._gen()
	var me := Vector2(p.global_position.x, p.global_position.z)
	for key: String in nodes.keys():
		var c: Variant = nodes[key][0]
		if not is_instance_valid(c) or Vector2(c.global_position.x, c.global_position.z).distance_to(me) > GONE:
			for n: Variant in nodes[key]:
				if is_instance_valid(n):
					n.queue_free()
			nodes.erase(key)
	var name: String = gen.island_on(p.global_position)
	var i: int = gen.island_index(name) if name != "" else -1
	if i < 0 or gen.order == null:
		return
	var sites: Array = gen.world.islands[i].get("sites", [])
	for s in sites.size():
		var site: Dictionary = sites[s]
		var key := "fort_%d_%d" % [i, s]
		var at := Vector2(site.pos[0], site.pos[1])
		if not PAY.has(site.kind) or nodes.has(key) or at.distance_to(me) > NEAR:
			continue
		var robbed: Dictionary = p.forts.get(key, {})
		var b := content(gen, key, site.kind, name, robbed)
		if robbed.is_empty():
			p.forts.erase(key)
		var dir := Vector2(site.dir[0], site.dir[1]).normalized()
		nodes[key] = [_stand(gen, key, "fort_chest", at + dir * 3.0, name), null, null]
		if float(b.food) + float(b.timber) > 1.0:
			nodes[key][1] = _stand(gen, key, "stores", at - dir * 3.0, name)


static func _stand(gen: Node, key: String, what: String, at: Vector2, island: String) -> Node3D:
	var n: Node3D = Props.goods("chest" if what == "fort_chest" else "stores")
	n.add_to_group("interactable")
	n.set_meta("kind", what)
	n.set_meta("fort", key)
	n.set_meta("island", island)
	gen.add_child(n)
	n.global_position = Vector3(at.x, gen.terrain.terrain.height(at.x, at.y), at.y)
	return n


## E on the pay chest or the stores. Seen = the Marines know (bounty); both = the post is raided.
static func use(errands: Node, n: Node3D) -> void:
	var p: Node = errands._player()
	var gen: Node = errands._gen()
	var say: Node = errands.get_node("/root/SaveGame")
	var key: String = n.get_meta("fort")
	var what: String = n.get_meta("kind")
	var b: Dictionary = gen.posts.get(key, {})
	if what == "fort_chest" and int(b.get("coins", 0)) <= 0:
		say.say(errands.tr("The pay chest is empty."))
		return
	var seen: bool = errands._seen_doing(n)
	if what == "fort_chest":
		p.coins += int(b.coins)
		say.say(errands.tr("The Marines' pay chest: %d coins.") % int(b.coins))
		b.coins = 0
		Sfx.play(n, "door_open", -4.0, 1.3)
	else:
		b.food = 0.0  # (it is burning)
		b.timber = 0.0
		say.say(errands.tr("You set the stores alight."))
		_burn(gen, p, key, n)
	if seen:
		p.change_reputation("navy", -25.0)
	var t: Dictionary = p.forts.get(key, {})
	t[what] = true
	p.forts[key] = t
	if t.get("fort_chest", false) and t.get("stores", false):
		p.gain_xp("fort")
		p.deed_of_note("rob")
		var r: Dictionary = errands._region_named(n.get_meta("island"))
		if r.has("news"):
			r.news.append({"minutes": errands.get_node("/root/World").clock.minutes, "kind": "battle", "text": "The Marine post on %s was raided: pay taken, stores burnt." % n.get_meta("island")})
		errands.QuestWorld.success(errands, errands.tr("Marine post raided"), errands.tr("Pay taken, stores burnt. Word will spread."))


static func _burn(gen: Node, p: Node, key: String, n: Node3D) -> void:
	n.remove_from_group("interactable")
	n.set_meta("kind", "")
	Sfx.play(n, "sail", -4.0, 0.6)
	var shore: Variant = gen.get_node("OrderShips").get("shore")
	var pit: Node3D = shore.fire(p, n.global_position, 0.0) if shore else null
	if nodes.has(key):
		nodes[key][2] = pit  # (the charred wood lies there till you have gone)
	p.stealth.heard(n.global_position, 20.0, true)
	gen.get_tree().create_timer(120.0, false).timeout.connect(func() -> void:
		if is_instance_valid(n):
			n.queue_free()
		if is_instance_valid(pit) and pit.has_node("Flames"):
			pit.remove_from_group("sound_spot")
			pit.get_node("Flames").queue_free())


static func clean(d: Variant) -> Dictionary:
	var out := {}
	for key: Variant in d if d is Dictionary else {}:
		if key is String and d[key] is Dictionary:
			out[key] = {"coins": clampi(int(Save.number(d[key].get("coins"), 0)), 0, 100000), "day": int(Save.number(d[key].get("day"), 0)),
				"food": clampf(Save.number(d[key].get("food"), 0.0), 0.0, 1000.0), "timber": clampf(Save.number(d[key].get("timber"), 0.0), 0.0, 1000.0)}
	return out


## A world made anew, or loaded: what stood there was the other one's.
static func forget() -> void:
	for key: String in nodes:
		for n: Variant in nodes[key]:
			if is_instance_valid(n):
				n.queue_free()
	nodes.clear()
