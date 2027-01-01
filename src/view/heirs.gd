extends RefCounted
## Law 11: traders can die for good. Some days after one is buried somebody of the same island takes over their bench and store, with
## their own two hands and their own coins: a real neighbour, of the dead one's family if there is one; nobody is made for it (law 1).
## Kept in the save with the shops. Static; the books are world_gen.heirs {who had it: who has it} and world_gen.empty_posts.

const DAYS := 2.0
const Living := preload("res://src/sim/living.gd")


static func _now(gen: Node) -> float:
	return float(gen.get_node("/root/World").clock.minutes)


## Somebody was buried: did they keep a store?
static func vacant(gen: Node, npc: Node) -> void:
	if npc.role != "trader" or npc.island == "" or not gen.world.get("posts", {}).has(npc.id):
		return
	gen.empty_posts.append({"who": str(npc.id), "name": str(npc.real_name), "island": str(npc.island), "due": _now(gen) + DAYS * 1440.0, "family": npc.family.duplicate()})


## Once a second (bodies.gd).
static func tick(gen: Node) -> void:
	for p: Dictionary in gen.empty_posts.duplicate():
		if _now(gen) < float(p.due):
			continue
		gen.empty_posts.erase(p)
		var heir := _pick(gen, p)
		if heir == null:
			p.due = _now(gen) + DAYS * 1440.0  # (nobody left who could: later)
			gen.empty_posts.append(p)
			continue
		take_over(gen, heir, str(p.who))
		for r: Dictionary in gen.ledger.values():
			if r.name == p.island:
				r.news.append({"minutes": _now(gen), "kind": "notable", "text": "%s has taken over the store of %s." % [heir.real_name, p.name]})
		Living.write(heir, _now(gen), "took over the store of %s" % p.name)


static func _pick(gen: Node, p: Dictionary) -> Node3D:
	var crew: Array = gen.get_tree().get_first_node_in_group("player").crew
	var best: Node3D = null
	for n: Variant in gen._people:
		if not is_instance_valid(n) or n.dead or n.aboard or n.following or n.island != p.island or int(n.get_meta("row", -1)) >= 0 or n.id in crew or n.role in ["trader", "mentor", "brute", "soldier", "pirate", "navigator", "official"] or str(n.name).begins_with("Start"):
			continue
		if n.id in p.family:
			return n
		if best == null or float(n.traits.get("greed", 0.5)) > float(best.traits.get("greed", 0.5)):
			best = n
	return best


static func take_over(gen: Node, heir: Node3D, who: String) -> void:
	for old: String in gen.heirs.keys():  # (the store had another owner before that)
		if gen.heirs[old] == who:
			gen.heirs[old] = str(heir.id)
	gen.heirs[who] = str(heir.id)
	_wear(gen, heir, who)
	if gen.shops.has(who):
		gen.shops[heir.id] = gen.shops[who]
		gen.shops.erase(who)


## The trade is theirs: role, place of work, words.
static func _wear(gen: Node, heir: Node3D, who: String) -> void:
	var post: Dictionary = gen.world.get("posts", {}).get(who, {})
	if post.is_empty():
		return
	gen.world.posts[heir.id] = post
	heir.role = "trader"
	heir._stats.role = "trader"
	for slot: Dictionary in heir._routine:
		if slot.get("doing") == "work" and post.has("bench_at"):
			slot.place = [post.bench_at[0], post.bench_at[2]]
	heir._update_label()


static func save_state(gen: Node) -> Dictionary:
	return {"heirs": gen.heirs.duplicate(), "empty": gen.empty_posts.duplicate(true)}


static func load_state(gen: Node, data: Variant) -> void:
	gen.heirs = {}
	gen.empty_posts = []
	if not data is Dictionary:
		return
	for p: Variant in data.empty if data.get("empty") is Array else []:
		if p is Dictionary and p.get("who") is String and p.get("name") is String and p.get("island") is String and (p.get("due") is float or p.get("due") is int):
			gen.empty_posts.append({"who": p.who, "name": p.name, "island": p.island, "due": float(p.due), "family": p.family if p.get("family") is Array else []})
	for who: Variant in data.heirs if data.get("heirs") is Dictionary else {}:
		if who is String and data.heirs[who] is String and gen.world.get("posts", {}).has(who):
			gen.heirs[who] = data.heirs[who]
			for n: Variant in gen._people:
				if is_instance_valid(n) and n.id == data.heirs[who]:
					_wear(gen, n, who)
