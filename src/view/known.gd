extends Node
## What you have been in and whom you have met (laws 4, 9, 10), child of the Errands autoload: `Errands.known`.
##   all() -> [{id, kind, name, sub, pos (x, z), island, visited}]    travel(id) -> "" or why not    find(text) -> the best of them
##   note(...) = something you were in; meet(npc) = somebody you talked to; whereabouts(id) = where a person is NOW, body or no body.
## Places of the world (islands, towns, docks, benches, boards, sites, landmarks) are for ever; houses you were in, graves and people
## wear out by one rule (src/sim/fading.gd), but never those your quests, crew and stories need (pins()).
## map_screen.gd calls look() twice a second; world_gen.gd calls beat() with every heartbeat of the world.

signal changed

const Atlas := preload("res://src/sim/atlas.gd")
const Fading := preload("res://src/sim/fading.gd")
const Seek := preload("res://src/sim/seek.gd")
const Routine := preload("res://src/sim/routine.gd")
const WorldGen := preload("res://src/sim/worldgen.gd")
const Travel := preload("res://src/view/travel.gd")
const Voyages := preload("res://src/view/voyages.gd")
const MOST_PEOPLE := 400
const MOST_SPOTS := 1500
const WORN := {"house": 10.0, "grave": 40.0, "feature": 60.0}  ## what one visit weighs; kinds not here never wear out
const KINDS := ["square", "dock", "shipyard", "board", "base", "fortress", "hq", "shop", "house", "feature", "ship", "grave", "landmark"]
const FRESH := 700  ## ms that all() may be old
const DOING := {"sleep": "asleep at home", "eat": "at table", "work": "at work", "idle": "about", "stroll": "out for a walk"}

var spots := {}  ## id -> {kind, name, sub, x, y, z, island, first, at (last there), n, w, goods}  (saved)
var people := {}  ## id -> {name, role, x, z, at (last seen or spoken to), first, talks, w, dead, told}  (saved)
var go := Travel.new()
var _pins := {}
var _day := -1
var _island := ""  ## whose things _near holds
var _near := {}  ## {boards, posts, docks, sites} of the island you are on: looked through twice a second
var _list: Array = []
var _list_ms := -100000
var _docks_n := -1
var _story_at := {}  ## person id -> when the tidy first saw them among those of your stories
var _bodies := {}  ## id -> body, of this list


func _init() -> void:
	name = "Known"
	go.known = self


func _gen() -> Node:
	return get_tree().get_first_node_in_group("world_gen")


func _me() -> Node3D:
	return get_tree().get_first_node_in_group("player") as Node3D


func _map() -> Node:
	return get_tree().get_first_node_in_group("map_screen")


func _now() -> float:
	return World.clock.minutes


func _touch() -> void:
	_list_ms = -100000
	changed.emit()


# ---------------------------------------------------------------- what you step into

## You were in it. The same id again only counts one more visit.
func note(id: String, kind: String, name_: String, pos: Vector3, island := "", sub := "") -> Dictionary:
	var s: Dictionary = spots.get(id, {})
	var new := s.is_empty()
	if new:
		s = {"kind": kind, "first": _now(), "at": -1.0, "n": 0, "w": 0.0}
		spots[id] = s
	if new or _now() - float(s.at) > 60.0:  # (an hour later it is another visit)
		s.n = int(s.n) + 1
		s.w = minf(float(s.w) + float(WORN.get(kind, 0.0)) * (1.0 if new else 0.5), Fading.MOST_WEIGHT)
	var moved: bool = not new and (str(s.get("name", "")) != name_ or absf(float(s.x) - pos.x) + absf(float(s.z) - pos.z) > 1.0)
	s.merge({"name": name_, "sub": sub, "x": pos.x, "y": pos.y, "z": pos.z, "island": island, "at": _now()}, true)
	if new or moved:
		_touch()
	return s


## Twice a second, while you play (map_screen.gd): where are you?
func look(map: Node) -> void:
	var p := _me()
	var gen := _gen()
	if p == null or map == null:
		return
	var here := Vector2(p.global_position.x, p.global_position.z)
	var at := Atlas.place_at(map.places, here)
	var ashore: bool = p._boat == null and not p.get("swimming")
	if at != "":
		if not at in World.sighted:
			World.sighted.append(at)
			if not ashore and not at in World.visited:
				SaveGame.say(tr("Land: %s") % Atlas.by_id(map.places, at).name)
		if ashore and not at in World.visited:  # (sailing past is not being there: law 4 speaks of where you have set foot)
			World.visited.append(at)
			SaveGame.say(tr("Discovered: %s") % Atlas.by_id(map.places, at).name)
			_touch()
	if at != "" and ashore:
		var town: int = map.town_under(at, here)
		if town >= 0 and not map.town_known(at, town):
			World.towns_seen.append("%s#%d" % [at, town])
			SaveGame.say(tr("%s is on your chart: you can travel here.") % map._isle_of(at).towns[town].name)
			_touch()
	if gen == null or gen.world.is_empty():
		return
	if at != "" and at in World.visited and gen.ledger.has(at) and (ashore or p._boat != null and p._boat.moored):
		_snapshot(gen, at)
	if p._boat != null:
		_ship(gen, p._boat, true)
	if not ashore:
		return
	var isl: String = gen.island_on(p.global_position)
	if isl == "":
		isl = gen.island_near(p.global_position)
	_walk_in(gen, p, here, isl)


## You're there: you see how it is (the map keeps it when you leave).
func _snapshot(gen: Node, at: String) -> void:
	var r: Dictionary = gen.ledger[at]
	var ruler: Dictionary = gen.ruler_of(r)
	var Ledger: GDScript = gen.Ledger
	var Market: GDScript = gen.Market
	World.seen[at] = {"population": r.population, "stock": Ledger.stock(r), "mood": r.mood, "unrest": r.unrest,
		"ruler": ruler.get("name", ""), "color": ruler.get("color", ""), "minutes": _now(),
		"prices": {"food": Ledger.price(r), "timber": Market.price(r, "timber"), "iron": Market.price(r, "iron"), "cloth": Market.price(r, "cloth")}}


func _things(gen: Node, isl: String) -> void:
	var docks := get_tree().get_nodes_in_group("dock")
	if isl == _island and docks.size() == _docks_n:
		return
	_island = isl
	_docks_n = docks.size()
	var i: int = gen.island_index(isl)
	var w: Dictionary = gen.world.islands[i] if i >= 0 else {}
	var c := Vector2(w.pos[0], w.pos[1]) if not w.is_empty() else Vector2.ZERO
	var r := float(w.get("radius", 0.0)) + 120.0
	var posts := {}
	for id: String in gen.world.get("posts", {}):
		var b: Array = gen.world.posts[id].bench_at
		if c.distance_to(Vector2(b[0], b[2])) < r:
			posts[id] = gen.world.posts[id]
	_near = {"marks": gen.world.get("props", []).filter(func(d: Dictionary) -> bool: return d.type == "landmark" and c.distance_to(Vector2(d.pos[0], d.pos[1])) < r), "i": i, "sites": w.get("sites", []), "towns": w.get("towns", []), "posts": posts,
		"boards": gen.world.get("props", []).filter(func(d: Dictionary) -> bool: return d.type == "board" and str(d.get("island", "")) == isl),
		"docks": docks.filter(func(d: Node3D) -> bool: return d.has_meta("from") and not str(d.name).begins_with("Pier") and not str(d.name).begins_with("Marine") and c.distance_to(Vector2(d.get_meta("from").x, d.get_meta("from").z)) < r)}


func _walk_in(gen: Node, p: Node3D, here: Vector2, isl: String) -> void:
	_things(gen, isl)
	var y := p.global_position.y
	for d: Variant in _near.docks:
		if is_instance_valid(d):
			var a: Vector3 = d.get_meta("from")
			var b: Vector3 = d.get_meta("to")
			if absf(y - a.y) < 4.0 and here.distance_to(Geometry2D.get_closest_point_to_segment(here, Vector2(a.x, a.z), Vector2(b.x, b.z))) < float(d.get_meta("width", 2.5)) * 0.5 + 1.0:
				var town: Dictionary = gen.town_at(a)
				note("dock:" + str(d.name), "dock", tr("Dock of %s") % str(town.get("name", isl)), a, isl, tr("Boats for sale"))
	for m: Dictionary in _near.marks:  # a town's monument
		if here.distance_to(Vector2(m.pos[0], m.pos[1])) < float(m.get("radius", 5.0)) + 5.0 and absf(y - float(m.y)) < 12.0:
			note("feature:" + str(m.name), "feature", tr("Monument of %s") % str(m.get("of", isl)), Vector3(m.pos[0], float(m.y), m.pos[1]), isl)
	for k in _near.sites.size():
		var s: Dictionary = _near.sites[k]
		if here.distance_to(Vector2(s.pos[0], s.pos[1])) < float(s.radius) and absf(y - float(s.y)) < 40.0:
			note("site:%d:%d" % [_near.i, k], str(s.kind), tr({"shipyard": "Shipyard", "base": "Marine base", "fortress": "Fortress", "hq": "Marine headquarters"}.get(s.kind, "Marine base")), Vector3(s.pos[0], float(s.y), s.pos[1]), isl)
	for b: Dictionary in _near.boards:
		if here.distance_to(Vector2(b.pos[0], b.pos[1])) < 4.5:
			note("board:" + str(b.name), "board", tr("Notice board"), Vector3(b.pos[0], float(b.get("y", 0.0)), b.pos[1]), isl, gen.street_at(Vector3(b.pos[0], 0.0, b.pos[1])))
	for id: String in _near.posts:
		var post: Dictionary = _near.posts[id]
		if minf(here.distance_to(Vector2(post.bench_at[0], post.bench_at[2])), here.distance_to(Vector2(post.store_at[0], post.store_at[2])) if post.has("store_at") else INF) < 4.5:
			shop(id)
	for t in _near.towns.size():
		var town: Dictionary = _near.towns[t]
		if town.get("kind", "") == "town" and here.distance_to(Vector2(town.pos[0], town.pos[1])) < float(gen._config.towns.square_radius):
			var named: Array = town.get("streets", []).filter(func(s: String) -> bool: return s.ends_with("Square") or s.ends_with("Plaza"))
			note("square:%d:%d" % [_near.i, t], "square", str(named[0]) if not named.is_empty() else tr("Town square"), Vector3(town.pos[0], float(town.get("height", 0.0)), town.pos[1]), isl, str(town.get("name", "")))
	if is_instance_valid(p.indoors):
		house(p.indoors)
	var land: Node = gen.get_node_or_null("Land")
	if land:
		for f: Dictionary in land.of.get(_near.i, []):
			if not f.get("place", false) and here.distance_to(Vector2(f.pos.x, f.pos.z)) < 12.0:
				note("feature:" + str(f.id), "feature", str(f.name), f.pos, isl, tr(str(f.kind).replace("_", " ")))
	for g: Node3D in get_parent().interactables_near(p.global_position, 5.0):
		if g.get_meta("kind", "") == "grave":  # (whoever lies there: the name on the stone, src/view/bodies.gd)
			var called := str(g.get_meta("name", ""))
			var yard: Variant = get_parent().get("bodies")
			for one: Dictionary in yard.graves if yard != null and yard.get("graves") is Array else []:
				if int(one.no) == int(g.get_meta("no", -1)):
					called = str(one.name)
			note("grave:%d" % int(g.get_meta("no", int(g.global_position.x))), "grave", tr("Grave of %s") % called if called != "" else tr("A grave"), g.global_position, isl)
	for b: Node3D in get_tree().get_nodes_in_group("boat"):
		if b.global_position.distance_to(p.global_position) < 60.0:
			_ship(gen, b, false)


## A trader's bench and store, and what you saw lying there (find("bread") knows where).
func shop(trader: String) -> void:
	var gen := _gen()
	if gen == null or not gen.world.get("posts", {}).has(trader):
		return
	var post: Dictionary = gen.world.posts[trader]
	var at := Vector3(post.bench_at[0], post.bench_at[1], post.bench_at[2])
	var who := body(trader)
	var called: String = tr("%s's shop") % who.real_name if who and (who.memory.has("introduced") or not who._stats.get("hidden_name", false)) else tr("A trader's bench")
	var s := note("shop:" + trader, "shop", called, at, gen.island_near(at), gen.street_at(at))
	var had: Dictionary = gen.shops.get(trader, {})
	var goods := {}
	for shelf: String in ["bench", "store"]:
		for it: String in had.get(shelf, {}):
			var item: Dictionary = get_parent().items.items.get(it, {})
			if not item.is_empty():
				goods[str(item.get("name", it)).to_lower()] = true
				goods[str(Seek.SELLS.get(item.get("kind", ""), ""))] = true
	s.goods = " ".join(goods.keys())


## A house you are in. Whose it is you only know if one who lives there has told you their name.
func house(node: Node3D) -> void:
	var gen := _gen()
	var id := str(node.name)
	if id == _me().home:
		return  # (your own: always on the list)
	var folk: Array = _me().stealth.household(node).filter(func(n: Node) -> bool: return n.memory.has("introduced") or not n._stats.get("hidden_name", false))
	var street: String = gen.street_at(node.global_position)
	note("house:" + id, "house", tr("%s's house") % folk[0].real_name if not folk.is_empty() else (tr("House on %s") % street if street != "" else tr("A house")), node.global_position, gen.island_near(node.global_position), street)


## Your ships are yours to find again wherever they lie: your own, and every other you have had the helm of.
func _ship(gen: Node, b: Node3D, aboard: bool) -> void:
	var id := "ship:" + str(b.name)
	if not b.prize:
		return  # (your own ship is always known: all())
	if aboard or b.get("gift") == true or spots.has(id):
		note(id, "ship", _ship_name(b), b.global_position, gen.island_near(b.global_position))


func _ship_name(b: Node3D) -> String:
	var cls: String = tr(str(load("res://src/sim/order.gd").ship(b.ship_class).get("name", b.ship_class)))
	var own: String = str(_me().ship_look.get("name", "")) if not b.prize else str(b.kept.get("look", {}).get("name", ""))
	return own if own != "" else (tr("Your ship") if not b.prize else tr("Your %s") % cls.to_lower())


# ---------------------------------------------------------------- people

## You talk to them (character.gd talked()): from now on somebody you know.
func meet(n: Node3D) -> void:
	var e := _see(n)
	if _now() - float(e.get("talk_at", -1000.0)) > 30.0:
		e.talks = int(e.talks) + 1
		e.talk_at = _now()
	e.w = Fading.person(n.memory.entries, int(e.talks))
	_touch()


func _see(n: Node3D) -> Dictionary:
	var e: Dictionary = people.get(n.id, {"first": _now(), "talks": 0, "w": 0.0, "dead": false, "told": false})
	people[n.id] = e
	e.merge({"name": n.display_name, "role": str(n.role) if n.role in n.known else str(e.get("role", "")), "x": n.global_position.x, "z": n.global_position.z, "at": _now()}, true)
	return e


## Their body leaves the world (world_gen.gd _despawn).
func parted(n: Node3D) -> void:
	if n.dead:
		died(n.id, true)
	if not n.met():
		return
	var e := _see(n)
	e.w = Fading.person(n.memory.entries, int(e.talks))
	if n.last_seen_minutes >= 0.0:
		e.at = maxf(n.last_seen_minutes, n._last_talk_minutes)
		World.met_people[n.id] = {"name": n.display_name, "x": n.last_seen_pos.x, "z": n.last_seen_pos.z, "minutes": n.last_seen_minutes}


func died(id: String, told: bool) -> void:
	if people.has(id):
		people[id].dead = true
		people[id].told = people[id].told or told
		people[id].at = _now()
		_touch()


## The body of somebody, if they have one ({} after a list was made: looked up at once).
func body(id: String) -> Node3D:
	var had: Variant = _bodies.get(id)
	if is_instance_valid(had) and had.is_inside_tree() and had.id == id:
		return had
	for n: Node in get_tree().get_nodes_in_group("npc"):
		if n.id == id:
			_bodies[id] = n
			return n
	return null


func _all_bodies() -> Dictionary:
	var out := {}
	for n: Node in get_tree().get_nodes_in_group("npc"):
		if not out.has(n.id) or not n.has_meta("deckhand"):
			out[n.id] = n
	return out


## Where a person is at this minute (now, or a later one if nothing keeps them): {id, name, island, pos, home, alive, at_sea, to, doing,
## node, with_you}; {} = nobody has that id. Bodies far off are asleep in the engine, not in the world: their day says where they are.
func whereabouts(id: String, minutes := -1.0, bodies := {}) -> Dictionary:
	var gen := _gen()
	var when := _now() if minutes < 0.0 else minutes
	var n: Node3D = bodies.get(id) if not bodies.is_empty() else body(id)
	if n != null:
		var home: Vector3 = Vector3(n._stats.home[0], float(n._stats.get("home_y", 0.0)), n._stats.home[1]) if n._stats.get("home") is Array else n._home
		var out := {"id": id, "name": n.display_name, "island": n.island, "pos": n.global_position, "home": home, "alive": not n.dead, "at_sea": false, "to": "", "doing": n.busy_with(), "node": n, "with_you": n.aboard or n.following}
		if Voyages.away(n):
			out.merge({"at_sea": true, "to": str(n.get_meta("voyage").to), "pos": n._home}, true)
		elif n.has_meta("on_ship") and not n.aboard:
			out.at_sea = true
		elif not n.is_physics_processing() and not n.knocked_out and not n.aboard and not n._routine.is_empty() or minutes >= 0.0 and not n.knocked_out and not n.aboard and not n.following and not n._routine.is_empty():
			var sent: Dictionary = n.get_meta("outing", {})
			if sent.get("told", false) and float(sent.get("until", 0.0)) > when:  # (sent somewhere, or held there: not where their day would have them)
				out.pos = _on_ground(float(sent.x), float(sent.z), n._home.y)
				return out
			var day := Routine.where(n._routine, n.errands, fposmod(when, 1440.0) / 60.0)
			if not day.is_empty():
				out.pos = _on_ground(day.at.x, day.at.y, n._home.y)
				out.doing = day.doing
		return out
	if gen == null or gen.population == null or not id.begins_with("bg_"):
		return {}
	var row: int = gen.population.RowOf(id)
	if row < 0:
		return {}
	var w: Dictionary = gen.population.Whereabouts(row, when)
	return {"id": id, "name": w.name, "island": w.island, "pos": _on_ground(w.x, w.z, float(w.home[2])), "home": _on_ground(w.home[0], w.home[1], float(w.home[2])), "alive": w.alive, "at_sea": w.to != "" and w.to == w.island,
		"to": w.to, "doing": w.doing, "node": null, "with_you": false, "row": row}


## The ground there (towns are not level); `y` where that is the sea bed under a dock.
func _on_ground(x: float, z: float, y: float) -> Vector3:
	var gen := _gen()
	var g: float = gen.terrain.terrain.height(x, z) if gen and gen.terrain else y
	return Vector3(x, g if g > 0.5 else y, z)


var _homes := {}  ## id -> [asked at (ms), where they live or null]


## Where somebody lives (INF = nobody knows, or they are dead or at sea): cheap enough to ask every frame, waits for nothing.
func home_of(id: String) -> Vector3:
	var had: Array = _homes.get(id, [])
	var now := Time.get_ticks_msec()
	if not had.is_empty() and (now - int(had[0]) < 2000 or _gen() == null or _gen().population == null or _gen().population.Busy and body(id) == null):
		return had[1]
	if _homes.size() > 200:
		_homes.clear()
	var w := whereabouts(id)
	var at := Vector3.INF if w.is_empty() or not w.alive or w.at_sea else w.home as Vector3
	_homes[id] = [now, at]
	return at


## Something between you and them that they will not forget, wherever they are.
func remember(id: String, event: String, weight: float) -> void:
	var n := body(id)
	var gen := _gen()
	if n:
		n.memory.remember(event, "player", weight)
	elif gen and gen.population and id.begins_with("bg_"):
		var row: int = gen.population.RowOf(id)
		if row >= 0:
			gen.population.Remember(row, event, "player", weight)


## Everybody nothing may take from you: your crew, the people of your quests, jobs and stories, whom you robbed and who saw it. {id: true}
func pins() -> Dictionary:
	var out := {}
	var p := _me()
	if p == null:
		return out
	for id: String in p.crew:
		out[id] = true
	for id: String in p.crew_book:
		out[id] = true
	for key: String in p.asks:
		var a: Dictionary = p.asks[key]
		out[key] = true
		for k: String in ["target", "giver_id", "giver", "by", "owner", "chain"]:
			if a.get(k) is String and a[k] != "":
				out[a[k]] = true
	for key: String in p.chains:
		out[key] = true
	for v: Dictionary in p.voyages:
		out[str(v.who)] = true
	if not p.job.is_empty() and is_instance_valid(p.job.get("boss")):
		out[p.job.boss.id] = true
	for key: String in p.stories:
		var s: Dictionary = p.stories[key]
		if s.get("cast") is Dictionary:
			for role: Variant in s.cast:
				if s.cast[role] is Dictionary and s.cast[role].get("id") is String:
					out[s.cast[role].id] = true
	for e: Dictionary in p.story_echoes:
		out[str(e.get("id", ""))] = true
	for m: Array in p.story_moves:
		out[str(m[0])] = true
	if p.get("killed_by") is String:
		out[p.killed_by] = true
	var gen := _gen()
	if gen and gen.has_node("Land"):
		for t: Dictionary in gen.get_node("Land").thefts.all:
			for id: String in t.owners + t.seen:
				out[id] = true
	out.erase("")
	return out


# ---------------------------------------------------------------- the world's heartbeat

## Every ten game minutes: what the books did to people you know, their doors and business in town; once a day: what has worn out.
func beat(gen: Node) -> void:
	if gen.population == null:
		return
	for f: Dictionary in gen.population.TakeFates():
		_fate(gen, f)
	if gen.population.Busy:
		return
	var day: int = World.clock.day()
	for w: Array in gen.population.Wanting(day, 6):  # (dice of world_gen.gd: the same person at the same thing if you come back)
		if not w[4]:
			var door: Dictionary = gen.door_near(w[2])
			if not door.is_empty():
				gen.population.SetHome(w[0], door.at.x, door.at.y, door.y)
		var outs := PackedFloat64Array()
		for e: Dictionary in gen._errands([w[0], day], w[1], w[3], gen.ERRANDS):
			outs.append_array([float(e.from), float(e.place[0]), float(e.place[1])])
		gen.population.SetOuts(w[0], outs, day)
	if day != _day:
		_day = day
		tidy(gen)


func _fate(gen: Node, f: Dictionary) -> void:
	match str(f.kind):
		"died":
			var here: bool = _me() != null and gen.island_near(_me().global_position) == str(f.island)
			died(str(f.id), here)
			var r: Dictionary = gen._regions_by_name().get(str(f.island), {})
			if r.has("news"):
				r.news.append({"minutes": f.minutes, "kind": "death", "text": "%s has died." % f.name})
			if here and people.has(str(f.id)):
				SaveGame.say(tr("You hear that %s has died.") % f.name)
		"forgotten":
			_drop(str(f.id))
		_:
			_touch()


func _drop(id: String) -> void:
	people.erase(id)
	World.met_people.erase(id)
	_touch()


## What the years take: people you had little to do with, houses you were in once, old stories' logs (law 10).
func tidy(gen: Node) -> void:
	var now := _now()
	_pins = pins()
	var rows := PackedInt32Array()
	for id: String in _pins:
		if id.begins_with("bg_"):
			var row: int = gen.population.RowOf(id)
			if row >= 0:
				rows.append(row)
	gen.population.Pin(rows)
	var keep := _pins.duplicate()
	for n: Variant in gen._people:
		if not is_instance_valid(n):
			continue
		if str(n.id).begins_with("start_"):
			keep[n.id] = true  # (the first morning's own people)
		if n.met() and people.has(n.id):
			people[n.id].w = Fading.person(n.memory.entries, int(people[n.id].talks))
		elif n.met():
			_see(n).at = maxf(n._last_talk_minutes, n.last_seen_minutes)
		if n.is_physics_processing() and people.has(n.id):
			keep[n.id] = true  # (not while they stand before you)
	for id: String in Fading.trim(people, now, MOST_PEOPLE, keep):
		_forget(gen, id)
	var wearing := {}
	for id: String in spots:
		if WORN.has(spots[id].kind):
			wearing[id] = spots[id]
	for id: String in Fading.trim(wearing, now, 300):
		spots.erase(id)
	if spots.size() > MOST_SPOTS:  # (more than the biggest world has; a save somebody edited)
		for id: String in spots.keys().slice(0, spots.size() - MOST_SPOTS):
			spots.erase(id)
	_player_stores(now)
	_touch()


func _forget(gen: Node, id: String) -> void:
	World.met_people.erase(id)
	var n := body(id)
	if n:
		n.forget_you()
	elif id.begins_with("bg_"):
		var row: int = gen.population.RowOf(id)
		if row >= 0:
			gen.population.LetGo(row)


## Everything about you that only ever grew.
func _player_stores(now: float) -> void:
	var p := _me()
	if p == null:
		return
	for key: String in p.stories_told:
		var t: Dictionary = p.stories_told[key]
		if t.log.size() > 1:
			t.log = t.log.slice(-1)  # (how it ended; the way there is gone)
	var old: Array = p.stories_told.keys()
	for k in range(0, old.size() - 120):
		if int(p.stories_told[old[k]].get("day", 0)) < World.clock.day() - 200:
			p.stories_told.erase(old[k])  # (what set it off is long over: it can't come again)
	for id: String in p.story_people.keys():
		if not _story_at.has(id):
			_story_at[id] = now
		if not _pins.has(id) and not people.has(id) and Fading.left(30.0, float(_story_at[id]), now) <= 0.0:
			p.story_people.erase(id)
			_story_at.erase(id)
	if p.chains_done.size() > 60:
		p.chains_done = p.chains_done.slice(-60)
	if p.dug.size() > 200:
		p.dug = p.dug.slice(-200)
	for k: String in p.bribed.keys():
		if float(p.bribed[k]) < now - 1440.0:
			p.bribed.erase(k)
	if p.found_places.size() > 600:
		p.found_places = p.found_places.slice(-600)


# ---------------------------------------------------------------- the list

func all() -> Array:
	if Time.get_ticks_msec() - _list_ms < FRESH:
		return _list
	_list_ms = Time.get_ticks_msec()
	_list = []
	var gen := _gen()
	var map := _map()
	var p := _me()
	if gen == null or p == null or gen.world.is_empty():
		return _list
	if map:
		map._refresh_places()
		for place: Dictionary in map.places:
			if not place.id in World.visited:
				continue
			_put("island:" + str(place.id), "island", place.name, "", place.arrive, place.name)
			var isl: Dictionary = map._isle_of(place.id)
			for t in isl.get("towns", []).size():
				if map.town_known(place.id, t) and str(isl.towns[t].get("name", "")) != "":
					_put("town:%s#%d" % [place.id, t], "town", str(isl.towns[t].name), tr(str(isl.towns[t].get("rank", ""))), Vector2(isl.towns[t].pos[0], isl.towns[t].pos[1]), place.name)
	var mine := home_place()
	if not mine.is_empty():
		_put("home:me", "home", tr("Your house"), mine.street, Vector2(mine.pos.x, mine.pos.z), mine.island)
	for f: Array in p.found_places:
		var there: bool = f.size() < 5 or bool(f[4])
		_put("landmark:" + (str(f[3]) if f.size() > 3 and str(f[3]) != "" else "%s@%d" % [f[0], int(f[1])]), "landmark", tr(str(f[0])), "" if there else tr("you were told of it"), Vector2(f[1], f[2]), gen.island_near(Vector3(f[1], 0.0, f[2])), there)
	for b: Node3D in get_tree().get_nodes_in_group("boat"):
		if b.is_queued_for_deletion() or b.prize and not spots.has("ship:" + str(b.name)) and not b.gift:
			continue
		var near: String = gen.island_on(b.global_position)
		_put("ship:" + str(b.name), "ship", _ship_name(b), tr("sinking") if b.sinking >= 0.0 else (tr("you are aboard") if b == p._boat else (tr("tied up") if b.moored else tr("adrift"))), Vector2(b.global_position.x, b.global_position.z), near if near != "" else gen.island_near(b.global_position))
	for id: String in spots:
		var s: Dictionary = spots[id]
		if s.kind == "ship":
			continue
		_put(id, "landmark" if s.kind == "feature" else str(s.kind), str(s.name), str(s.get("sub", "")), Vector2(s.x, s.z), str(s.island))
		if s.has("goods"):
			_list[-1].goods = s.goods
	var bodies := _all_bodies()
	for id: String in people:
		var e: Dictionary = people[id]
		if e.dead and e.told:
			continue
		var w := whereabouts(id, -1.0, bodies)
		if w.is_empty():
			continue
		var called: String = str(e.name)
		var where: String = str(w.island) if w.island != "" else str(w.to)
		var sub: String = str(e.get("role", ""))
		sub = tr(sub) if sub != "" else ""
		var doing: String = tr("with you") if w.with_you else (tr("at sea, bound for %s") % w.to if w.at_sea and w.to != "" else (tr("at sea") if w.at_sea else tr(DOING.get(w.doing, "about"))))
		if w.with_you and where == "":
			where = gen.island_near(w.pos)
		_put("person:" + id, "person", called, sub + (", " if sub != "" else "") + doing, Vector2(w.pos.x, w.pos.z), where)
		if not w.with_you and w.island != "":
			_put("home:" + id, "home", tr("%s's home") % called, gen.street_at(w.home), Vector2(w.home.x, w.home.z), str(w.island))
	return _list


func _put(id: String, kind: String, name_: String, sub: String, pos: Vector2, island: String, visited := true) -> void:
	_list.append({"id": id, "kind": kind, "name": name_, "sub": sub, "pos": pos, "island": island, "visited": visited})


## The thing with this id as all() tells it, {} = you don't know it.
func entry(id: String) -> Dictionary:
	for e: Dictionary in all():
		if e.id == id:
			return e
	return {}


## What you typed, best first: names, kinds, trades, what is sold there; a slip of the finger is forgiven.
func find(text: String) -> Array:
	var asked := text.strip_edges()
	var p := _me()
	if asked == "" or p == null:
		return []
	for plain: String in ["the ", "a ", "an ", "my "]:
		if asked.to_lower().begins_with(plain) and asked.length() > plain.length() + 1:
			asked = ("your " if plain == "my " else "") + asked.substr(plain.length())
			break
	var here := Vector2(p.global_position.x, p.global_position.z)
	var hits: Array = []
	for e: Dictionary in all():
		var parts: Array = [[e.name, 1.0], [Seek.ALSO.get(e.kind, e.kind), 0.7], [e.get("goods", ""), 0.75], [e.sub, 0.6], [e.island, 0.35]]
		var s := Seek.score(asked, parts)
		if s > 0.0:
			hits.append([s - minf(here.distance_to(e.pos) / 4000.0, 12.0), e])
	hits.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] or a[0] == b[0] and str(a[1].id) < str(b[1].id))
	return hits.map(func(h: Array) -> Dictionary: return h[1])


## Your own house out of the world's plan, built round you or not: {name, pos, island, street, prop}, {} = you have none.
func home_place() -> Dictionary:
	var p := _me()
	var gen := _gen()
	if p == null or gen == null or p.home == "":
		return {}
	if _home.get("name", "") != p.home or _home.get("seed", 0) != gen.built_seed:
		_home = {}
		for h: Dictionary in gen.world.get("props", []):
			if h.type == "house" and h.name == p.home:
				var at := Vector3(h.pos[0], float(h.get("y", 0.0)), h.pos[1])
				_home = {"name": p.home, "seed": gen.built_seed, "pos": at, "island": gen.island_near(at), "street": gen.street_at(at), "prop": h}
				break
	return _home

var _home := {}


func travel(id: String) -> String:
	return go.to(id)


# ---------------------------------------------------------------- saved with you (player.gd)

func save_state() -> Dictionary:
	var p := _me()
	if p and p._boat and _gen():
		_ship(_gen(), p._boat, true)
	return {"spots": spots.duplicate(true), "people": people.duplicate(true), "story_at": _story_at.duplicate()}


func load_state(d: Variant) -> void:
	spots = {}
	people = {}
	_story_at = {}
	_bodies = {}
	_home = {}
	_island = ""
	_docks_n = -1
	_day = -1
	var num := func(v: Variant) -> bool: return v is float or v is int
	if d is Dictionary:  # (trust boundary: a save file)
		for id: Variant in d.spots if d.get("spots") is Dictionary else {}:
			var s: Variant = d.spots[id]
			if id is String and s is Dictionary and s.get("kind") in KINDS and s.get("name") is String and ["x", "y", "z", "first", "at", "n", "w"].all(func(k: String) -> bool: return num.call(s.get(k))):
				spots[id] = {"kind": s.kind, "name": s.name.left(80), "sub": str(s.get("sub", "")).left(80), "x": float(s.x), "y": float(s.y), "z": float(s.z), "island": str(s.get("island", "")), "first": float(s.first), "at": float(s.at), "n": int(s.n), "w": float(s.w)}
				if s.get("goods") is String:
					spots[id].goods = s.goods.left(2000)
		for id: Variant in d.people if d.get("people") is Dictionary else {}:
			var e: Variant = d.people[id]
			if id is String and e is Dictionary and e.get("name") is String and ["x", "z", "first", "at", "talks", "w"].all(func(k: String) -> bool: return num.call(e.get(k))):
				people[id] = {"name": e.name.left(60), "role": str(e.get("role", "")).left(30), "x": float(e.x), "z": float(e.z), "first": float(e.first), "at": float(e.at), "talks": int(e.talks), "w": float(e.w), "dead": e.get("dead") == true, "told": e.get("told") == true}
		for id: Variant in d.story_at if d.get("story_at") is Dictionary else {}:
			if id is String and num.call(d.story_at[id]):
				_story_at[id] = float(d.story_at[id])
	_older_save()
	_touch()


## Whom a save from before this list knew you had met.
func _older_save() -> void:
	var gen := _gen()
	for n: Node3D in get_tree().get_nodes_in_group("npc"):
		if n.met() and not people.has(n.id) and not n.has_meta("deckhand"):
			var e := _see(n)
			e.talks = 1
			e.at = maxf(n._last_talk_minutes, n.last_seen_minutes)
			e.w = Fading.person(n.memory.entries, 1)
	for id: String in World.met_people:
		if people.has(id) or body(id) != null:
			continue
		var m: Dictionary = World.met_people[id]
		people[id] = {"name": m.name, "role": "", "x": m.x, "z": m.z, "first": m.minutes, "at": m.minutes, "talks": 1, "w": 10.0, "dead": false, "told": false}
		if gen and gen.population:
			var row: int = gen.population.RowOf(id)
			if row >= 0:
				gen.population.Meet(row, m.minutes, m.x, m.z)
