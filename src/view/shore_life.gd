extends Node
## What traders, Marines and pirates are at on the island you are on (ADR-014), node Generated/OrderShips/Shore. All of it is the books'
## own business made visible, by people who are there anyway:
##  - a cargo that has just been landed (world_gen.landed) is carried from the dock to the market by islanders with time on their
##    hands, who are paid for it out of the island's money; what is about to sail goes the other way;
##  - Marine squads walk a beat of real places (order_ships.march asks `beat`), stop and speak to people, and go to look where
##    something was reported; sentries at the posts walk a round of their own;
##  - pirates ashore do what their crew is at in the books (raids.gd task_of): spend, buy, lie low, dig, raid.
## Only near you; nothing of it is saved.

const Props := preload("res://src/view/props.gd")
const Worksite := preload("res://src/view/worksite.gd")
const PORTERS := 4
const FARE := 5  ## coins a load
const CARGO := {"timber": "log", "cloth": "cloth bolt", "iron": "crate", "food": "sack"}

var hauls := {}  ## person -> {from, to, goods, out: on the way with a load, left: loads, good}
var _wait := 0.0
var _count := 0
var _beats := {}  ## town key -> [Vector2]
var _asked := {}  ## who a squad has spoken to today -> day


func _gen() -> Node:
	return get_parent().get_parent()


func _process(delta: float) -> void:
	_wait -= delta / maxf(Engine.time_scale, 1.0)
	if _wait > 0.0:
		return
	_wait = 0.5
	_count += 1
	var me := get_tree().get_first_node_in_group("player") as Node3D
	var gen := _gen()
	if me == null or gen.get("terrain") == null or gen.world.is_empty() or me.get("_boat") != null and me._boat.global_position.y < -50.0:
		return
	carry()
	if _count % 8 == 0:
		hire(me)
	if _count % 12 == 0:
		Worksite.tidy(me.global_position)
		_tidy_piles(me)
	if _count % 4 == 0:
		sentries()
		speak(me)


# ---------------------------------------------------------------- cargo

func _dock(isl: Dictionary) -> Vector3:
	for d: Node3D in get_tree().get_nodes_in_group("dock"):
		if isl.has("dock") and Vector2(d.global_position.x, d.global_position.z).distance_to(Vector2(isl.dock[0], isl.dock[1])) < 45.0:
			var a: Vector3 = d.get_meta("from")
			var b: Vector3 = d.get_meta("to")
			var g: RefCounted = _gen().terrain.terrain
			return a if g.height(a.x, a.z) > g.height(b.x, b.z) else b
	return Vector3.INF


func _market(isl: Dictionary) -> Vector3:
	var best := Vector3.INF
	for n: Node3D in get_tree().get_nodes_in_group("npc"):
		if n.role == "trader" and n.island == isl.name and not n.dead and not n.aboard:
			var store: Vector3 = _gen().get_node("TradePosts").spot(n, "store")
			best = _gen().get_node("TradePosts").front(n, "store") if store.is_finite() else (n._home if n._home != Vector3.ZERO else n.global_position)
			return best
	return best


## What was landed here in the last hours, or lies ready to sail: {good, amount, home (true = up from the dock)} or {}.
func work(isl: Dictionary, id: String) -> Dictionary:
	var now: float = get_node("/root/World").clock.minutes
	for l: Dictionary in _gen().landed:
		if l.to == id and now - float(l.minutes) < 480.0 and int(l.get("loads", 0)) > 0:
			return {"cargo": l, "home": true}
	for s: Dictionary in _gen().shipments:
		if s.from == id and not s.robbed and now - float(s.depart) < 90.0 and now >= float(s.depart):
			if not s.has("loads"):
				s.loads = 5
			if int(s.loads) > 0:
				return {"cargo": s, "home": false}
	return {}


const Load := preload("res://src/view/load.gd")
var piles := {}  ## where loads lie: "dock_<cargo>" / "market_<cargo>" -> {node, things: [Node3D]}


## The loads lying at one end of a cargo's way, as many as the books say are still to be carried (`n`). null = it can't be laid out now: you
## would see it come out of nothing.
func pile(key: String, at: Vector3, good: String, n: int) -> Variant:
	if piles.has(key) and is_instance_valid(piles[key].node):
		return piles[key]
	var me := get_tree().get_first_node_in_group("player") as Node3D
	var gen := _gen()
	if n > 0 and DisplayServer.get_name() != "headless" and gen._crowd_open <= 0 and at.distance_to(me.global_position) < 120.0 and not gen._out_of_sight(Vector2(at.x, at.z), get_viewport().get_camera_3d()):
		return null
	var node := Node3D.new()
	node.name = "Pile"
	gen.add_child(node, true)
	node.global_position = at
	piles[key] = {"node": node, "things": []}
	for k in mini(n, 12):
		var thing := Props.goods(CARGO.get(good, "crate"))
		node.add_child(thing)
		thing.scale *= 0.8
		thing.position = Load.slot(Vector3.ZERO, k)
		piles[key].things.append(thing)
	return piles[key]


func _tidy_piles(me: Node3D) -> void:
	for key: String in piles.keys():
		var p: Dictionary = piles[key]
		if not is_instance_valid(p.node):
			piles.erase(key)
			continue
		var busy := hauls.values().any(func(h: Dictionary) -> bool: return h.get("a", "") == key or h.get("b", "") == key)
		var d: float = p.node.global_position.distance_to(me.global_position)
		if not busy and (d > 160.0 or d > 40.0 and p.things.is_empty() and _gen()._out_of_sight(Vector2(p.node.global_position.x, p.node.global_position.z), get_viewport().get_camera_3d())):
			p.node.queue_free()
			piles.erase(key)


func hire(me: Node3D) -> void:
	var gen := _gen()
	var hour: float = get_node("/root/World").clock.hour()
	if hour < 6.5 or hour > 20.0 or hauls.size() >= PORTERS:
		return
	var i: int = gen.island_index(gen.island_near(me.global_position))
	if i < 0:
		return
	var isl: Dictionary = gen.world.islands[i]
	var job := work(isl, isl.get("id", "gen_%d" % i))
	if job.is_empty():
		return
	var dock := _dock(isl)
	var market := _market(isl)
	if not dock.is_finite() or not market.is_finite() or dock.distance_to(market) > 320.0:
		return
	var best: Node3D = null
	for n: Node3D in get_tree().get_nodes_in_group("npc"):
		if hauls.has(n) or not n.is_physics_processing() or n.out_of_it() or n.action != "idle" or n.role in gen.KEEP_THEIR_POST or not n._stats.get("stroll", false) or n.has_meta("outing") or n.has_meta("marching") or n.has_meta("shipwright") or n.aboard or n.following or not n.doing in ["work", "stroll"] or n.island != isl.name:
			continue
		if minf(n.global_position.distance_to(dock), n.global_position.distance_to(market)) < 110.0 and (best == null or n.global_position.distance_to(dock) < best.global_position.distance_to(dock)):
			best = n
	var key := "%s_%s_%d" % [str(job.cargo.good), str(job.cargo.get("from_name", job.cargo.get("id", ""))), int(job.cargo.get("minutes", job.cargo.get("depart", 0.0)))]
	if best and pile(("dock_" if job.home else "market_") + key, (dock if job.home else market) + Vector3(0.0, 0.0, 1.4), str(job.cargo.good), int(job.cargo.loads)) != null:
		start(best, job, dock, market, key)


func start(n: Node3D, job: Dictionary, dock: Vector3, market: Vector3, key := "") -> void:
	var side := Vector3(randf_range(-1.0, 1.0), 0, randf_range(-0.3, 0.6))
	hauls[n] = {"a": ("dock_" if job.home else "market_") + key, "b": ("market_" if job.home else "dock_") + key, "from": (dock if job.home else market) + side, "to": (market if job.home else dock) + side, "cargo": job.cargo, "load": null, "held": 0.0}
	_go(n, hauls[n].from)


func _go(n: Node3D, to: Vector3) -> void:
	n.set_meta("outing", {"id": "haul", "kind": "haul", "name": "", "x": to.x, "z": to.z, "look": to, "until": INF, "there": true})
	n.pastime.stop(n)
	n._update_routine()


func carry() -> void:
	for n: Variant in hauls.keys():
		var h: Dictionary = hauls[n]
		if not is_instance_valid(n):
			hauls.erase(n)
			continue
		if h.load != null and not is_instance_valid(h.load):
			h.load = null
		if n.knocked_out or n.following or not n.is_physics_processing() or not n.doing in ["work", "stroll"]:
			quit(n)
			continue
		if n.action != "idle":
			continue  # (frightened, or somebody talks to them)
		var to: Vector3 = h.to if h.load else h.from
		if Vector2(n.global_position.x - to.x, n.global_position.z - to.z).length() < 2.6:
			if h.load:
				var heap: Dictionary = pile(h.b, h.to + Vector3(0.0, 0.0, 1.1), str(h.cargo.good), 0)
				Load.put(n, h.load, heap.node, Load.slot(heap.node.global_position, heap.things.size()))
				heap.things.append(h.load)
				h.load = null
				_pay(n)
				if int(h.cargo.loads) <= 0 or n.needs.get("energy", 100.0) < 15.0:
					quit(n)
				else:
					_go(n, h.from)
			elif int(h.cargo.loads) > 0:
				h.cargo.loads = int(h.cargo.loads) - 1
				var from: Variant = pile(h.a, h.from, str(h.cargo.good), int(h.cargo.loads) + 1)
				var lies: Array = (from.things if from != null else []).filter(func(t: Variant) -> bool: return is_instance_valid(t))
				if lies.is_empty():  # (a pile drawn smaller than it is)
					var one := Props.goods(CARGO.get(str(h.cargo.good), "crate"))
					_gen().add_child(one)
					one.scale *= 0.8
					one.global_position = h.from
					lies = [one]
				h.load = lies.back()
				if from != null:
					from.things.erase(h.load)
				Load.take(n, h.load)
				_go(n, h.to)
				if posmod(hash([str(n.name), int(h.cargo.loads)]), 3) == 0 and n._bubble_left <= 0.0 and h.cargo.has("from_name"):
					n.say_line(str(tr("%s from %s. Mind your backs!")) % [str(h.cargo.good).capitalize(), h.cargo.from_name], 3.5, false)
			else:
				quit(n)
			h.held = 0.0
		else:
			h.held += 0.5
			if h.held > 150.0:
				quit(n)


func _pay(n: Node3D) -> void:
	var region: Dictionary = _gen().region_of(n)
	if float(region.get("wealth", 0.0)) > 200.0:
		n.coins += _gen().Books.take(region, float(FARE))


func quit(n: Node3D) -> void:
	var h: Dictionary = hauls.get(n, {})
	if h.get("load") and is_instance_valid(h.load):  # let go of where they stand: it lies there, and somebody else fetches it
		h.cargo.loads = int(h.cargo.loads) + 1
		Load.put(n, h.load, _gen(), n.global_position - n.global_basis.z * 0.6)
		if piles.has(h.a) and is_instance_valid(piles[h.a].node):
			piles[h.a].things.append(h.load)
		else:
			piles[h.a] = {"node": h.load, "things": [h.load]}
	hauls.erase(n)
	n.remove_meta("carries")
	n.remove_meta("outing")
	n._update_routine()


# ---------------------------------------------------------------- the Marines' beat

## The corners a squad walks to in a town: the square, the dock, streets on every side; first of all, where something was reported.
func beat(middle: Vector2) -> Array:
	var gen := _gen()
	var town: Dictionary = gen.town_at(Vector3(middle.x, 0, middle.y))
	var key := "%d_%d" % [int(middle.x), int(middle.y)]
	if town.is_empty() or town.get("spots", []).size() < 6:
		return []
	if not _beats.has(key):
		var c := Vector2(town.pos[0], town.pos[1])
		var pts: Array = []
		for k in 6:
			var way := Vector2.from_angle(TAU * k / 6.0 + 0.4)
			var best := Vector2.INF
			var most := -INF
			for s: Array in town.spots:
				var p := Vector2(s[0], s[1])
				var d := c.distance_to(p)
				if d > 9.0 and d < 75.0 and (p - c).normalized().dot(way) > 0.75:
					var w := d - absf(d - 38.0) * 1.6
					if w > most:
						most = w
						best = p
			if best.is_finite():
				pts.append(best)
			if k == 2:  # half way round, across the square
				pts.append(c + Vector2(5.5, -5.5))
		_beats[key] = pts if pts.size() >= 4 else []
	return _beats[key]


## Something the Marines have word of, not yet looked into: [place] or [].
func report(middle: Vector2) -> Array:
	var land: Node = _gen().get_node_or_null("Land")
	if land == null:
		return []
	var now: float = get_node("/root/World").clock.minutes
	for e: Dictionary in land.happened.get(_gen().island_near(Vector3(middle.x, 0, middle.y)), []):
		if e.event in ["kill", "fight", "pirates", "theft"] and not e.get("looked", false) and now - float(e.minutes) < 240.0 and now - float(e.minutes) > 4.0 and not e.knows.is_empty() and middle.distance_to(Vector2(e.x, e.z)) < 130.0:
			return [e]
	return []


func looked(e: Dictionary, lead: Node3D) -> void:
	e.looked = true
	if e.event == "kill" and lead._bubble_left <= 0.0:
		lead.say_line(tr("Here. Ask around: who saw it?"), 4.0, false)
	var land: Node = _gen().get_node_or_null("Land")
	if land:
		for n: Node3D in get_tree().get_nodes_in_group("npc"):  # those who saw it and stand by tell them
			if n.id in e.knows and n.global_position.distance_to(lead.global_position) < 14.0 and not lead.id in e.knows:
				e.knows.append(lead.id)
				if n._bubble_left <= 0.0 and n.is_physics_processing() and not n.knocked_out:
					n.face_towards(lead.global_position)
					n.say_line(land.words(e, "told", n), 4.5, false)
				break


## A squad's officer has a word with somebody on the way.
func speak(me: Node3D) -> void:
	var day: int = get_node("/root/World").clock.day()
	for key: String in get_parent()._squads:
		if not get_parent()._legs.has(key):
			continue
		var lead: Variant = get_parent()._squads[key][0] if not get_parent()._squads[key].is_empty() else null
		if not is_instance_valid(lead) or lead.knocked_out or lead.action != "idle" or lead._bubble_left > 0.0 or lead.global_position.distance_to(me.global_position) > 28.0:
			continue
		for n: Node3D in get_tree().get_nodes_in_group("npc"):
			if n.role in ["soldier", "pirate"] or n.out_of_it() or not n.is_physics_processing() or n.action != "idle" or int(_asked.get(n.id, -1)) == day or n.global_position.distance_to(lead.global_position) > 3.6:
				continue
			_asked[n.id] = day
			var words: Dictionary = preload("res://src/sim/land.gd").cfg().marines
			var k := posmod(hash([n.id, day]), words.asks.size())
			lead.attention.look(n, 4.0)
			n.attention.look(lead, 4.0)
			lead.say_line(str(words.asks[k]), 3.6, false)
			var pool: Array = words.answers[k]
			get_tree().create_timer(2.4, false).timeout.connect(func() -> void:
				if is_instance_valid(n) and not n.knocked_out:
					n.say_line(str(pool[posmod(hash(n.id), pool.size())]), 3.6, false))
			return


## Soldiers of a post who aren't on parade walk rounds along the wall and stop to look: a watch you can learn by heart.
func sentries() -> void:
	var gen := _gen()
	for key: String in get_parent()._squads:
		var guard := key.begins_with("guard_")
		if not guard and not key.begins_with("officer_"):
			continue
		var bodies: Array = get_parent()._squads[key]
		for k in bodies.size():
			var n: Variant = bodies[k]
			if not is_instance_valid(n) or n.knocked_out or n.has_meta("on_you") or n.has_meta("search") or not (guard and k == 1 or not guard and k in [1, 2]):
				continue
			if not n.has_meta("watch"):
				var site := {}
				for s: Dictionary in gen.world.islands[maxi(gen.island_index(gen.island_near(n.global_position)), 0)].get("sites", []):
					if s.kind != "shipyard" and Vector2(s.pos[0], s.pos[1]).distance_to(Vector2(n.global_position.x, n.global_position.z)) < float(s.radius) * 1.4:
						site = s
				if site.is_empty():
					continue
				var pts: Array = []
				var turn := float(posmod(hash(str(n.name)), 628)) / 100.0
				for j in 5:
					for out: float in [0.8, 0.66, 0.92, 0.5]:
						var p := Vector2(site.pos[0], site.pos[1]) + Vector2.from_angle(turn + TAU * j / 5.0 * (1.0 if k == 1 else -1.0)) * float(site.radius) * out
						if not n._is_blocked_shared(p):
							pts.append(p)
							break
				n.set_meta("watch", {"pts": pts, "at": 0, "wait": 0.0, "stuck": 0.0})
			var w: Dictionary = n.get_meta("watch")
			if w.pts.size() < 2:
				continue
			var to: Vector2 = w.pts[int(w.at)]
			n._home = Vector3(to.x, n._home.y, to.y)
			n.set_meta("marching", true)
			w.stuck += 2.0
			if Vector2(n.global_position.x, n.global_position.z).distance_to(to) < 2.0:
				w.wait += 2.0
				if w.wait == 2.0:  # outward, along the wall
					n.attention.look(Vector3(to.x, n.global_position.y + 1.5, to.y) + (Vector3(to.x, 0, to.y) - Vector3(w.pts[(int(w.at) + 2) % w.pts.size()].x, 0, w.pts[(int(w.at) + 2) % w.pts.size()].y)).normalized() * 9.0, 4.0)
			if w.wait > 5.0 or w.stuck > 50.0:
				w.at = (int(w.at) + 1) % w.pts.size()
				w.wait = 0.0
				w.stuck = 0.0


# ---------------------------------------------------------------- a camp

## Pirates lying low: a fire on the ground they sit round. Freed with the party. It burns `wood` timber of the island's (0 = what burns
## is paid for already); where there is none, no fire.
func fire(party_lead: Node3D, at: Vector3, wood := 1.0) -> Node3D:
	if wood > 0.0 and not _gen().Books.draw_all(preload("res://src/view/matter.gd").region(get_tree(), at), "timber", wood):
		return null
	var pit := Worksite.build(party_lead, "fire", at + Vector3(0, 0, 1.35), 0.0)  # (its pit lies that far before it)
	if pit:
		pit.remove_from_group("chimney")
		preload("res://src/view/campfire.gd").light(pit, Vector3(0, 0.06, -1.35), 1.15)
	return pit
