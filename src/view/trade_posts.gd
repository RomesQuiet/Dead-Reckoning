extends Node
## Every trader's own bench and store (ADR-020), node Generated/TradePosts. plan() gives each a market stall to stand
## behind (their own one where the square has none left) and a shed beside it, before the world is built; near you the
## things on both are the very things of their shop (src/sim/shop.gd): buy the musket and it is gone from the rack.
## show_way(): they take you to the bench or the store, wait there, and trade.

const Shop := preload("res://src/sim/shop.gd")
const Books := preload("res://src/sim/books.gd")
const Props := preload("res://src/view/props.gd")
const Weapons := preload("res://src/view/weapons.gd")
const Data := preload("res://src/sim/data.gd")
const NEAR := 45.0  ## metres: closer than this the wares are laid out
const STALL_FAR := 60.0  ## a market stall further off than this isn't theirs
const AT := {"bench": 4.4, "store": 4.2}  ## metres from its middle: they are at it
const YOU_AT := 7.5
const A_STEP := 6  ## counters gone over in one heartbeat

var gen: Node
var _wait := 0.0
var _shown := {}  ## prop name -> what is laid out there now (a hash)


# ---------------------------------------------------------------- before the world is built

## Gives every trader in world.people a stall and a store: adds props, sets their place of work. Kept in world.posts:
## {trader id: {"bench": prop name, "bench_at": [x, y, z], "store": ..., "store_at": ..., "yaw", "store_yaw"}}.
static func plan(world: Dictionary) -> void:
	var stalls: Array = world.props.filter(func(p: Dictionary) -> bool: return p.type == "stall")
	var solid := {}  # 32 m cells -> what stands there
	for p: Dictionary in world.props:
		if p.type in ["house", "stall", "tower", "landmark", "board", "bench", "shipyard"] and p.has("pos"):
			_mark(solid, p)
	var pairs: Array = []
	var traders: Array = world.people.filter(func(q: Dictionary) -> bool: return q.get("role", "") == "trader" and _work(q) != null)
	for q: Dictionary in traders:
		var w: Array = _work(q)
		for s: Dictionary in stalls:
			var d := Vector2(s.pos[0] - w[0], s.pos[1] - w[1]).length()
			if d < STALL_FAR:
				pairs.append([d, q.id, q, s])
	pairs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or a[0] == b[0] and str(a[1]) < str(b[1]))
	var bench := {}
	var taken := {}
	for pr: Array in pairs:
		if not bench.has(pr[1]) and not taken.has(pr[3].name):
			bench[pr[1]] = pr[3]
			taken[pr[3].name] = true
	world.posts = {}
	for q: Dictionary in traders:
		var s: Dictionary = bench.get(q.id, {})
		if s.is_empty():
			s = _own_stall(q, solid)
			world.props.append(s)
			_mark(solid, s)
		s.trader = q.id
		var yaw := deg_to_rad(float(s.get("rot", 0.0)))
		var at := Vector2(s.pos[0], s.pos[1])
		var back := -Vector2(sin(yaw), cos(yaw))
		for step: Dictionary in q.routine:
			if step.doing == "work":
				step.place = [at.x + back.x * 1.7, at.y + back.y * 1.7]
		var spot := _free(at, yaw, solid)
		var store := {"type": "store", "name": "Store_%s" % q.id, "pos": [spot[0].x, spot[0].y], "y": s.y, "size": [3.4, 2.3, 2.2], "rot": rad_to_deg(spot[1]), "trader": q.id}
		world.props.append(store)
		_mark(solid, store)
		world.posts[q.id] = {"bench": s.name, "bench_at": [at.x, float(s.y), at.y], "yaw": yaw, "store": store.name, "store_at": [spot[0].x, float(s.y), spot[0].y], "store_yaw": spot[1]}


static func _work(q: Dictionary) -> Variant:
	for s: Dictionary in q.get("routine", []):
		if s.doing == "work":
			return s.place
	return null


static func _own_stall(q: Dictionary, solid: Dictionary) -> Dictionary:
	var w := Vector2(_work(q)[0], _work(q)[1])
	var at := w
	var yaw := float(posmod(hash([q.id, "yaw"]), 8)) * PI / 4.0
	for k in 60:
		var c := w + Vector2.from_angle(k * 2.4) * (1.5 + k * 0.45)
		if _clear(c, 2.6, solid):
			at = c
			break
	return {"type": "stall", "name": "TradeStall_%s" % q.id, "pos": [at.x, at.y], "y": float(q.get("home_y", 0.0)), "size": [3.2, 2.4, 2.0], "rot": rad_to_deg(yaw), "color": "#9c7b5b",
		"roof": ["#8e4a3c", "#ab8c50", "#4f6b7a", "#d3c8b2"][posmod(hash(q.id), 4)], "own": true}


static func _mark(solid: Dictionary, p: Dictionary) -> void:
	var c := Vector2i(floori(p.pos[0] / 32.0), floori(p.pos[1] / 32.0))
	if not solid.has(c):
		solid[c] = []
	solid[c].append(p)


## Nothing within `r` of the point (houses with room for their door).
static func _clear(at: Vector2, r: float, solid: Dictionary) -> bool:
	var c := Vector2i(floori(at.x / 32.0), floori(at.y / 32.0))
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			for p: Dictionary in solid.get(c + Vector2i(dx, dz), []):
				var d := at - Vector2(p.pos[0], p.pos[1])
				if p.has("size"):
					var yaw := deg_to_rad(float(p.get("rot", 0.0)))
					var x := absf(d.dot(Vector2(cos(yaw), -sin(yaw)))) - float(p.size[0]) / 2.0
					var z := d.dot(Vector2(sin(yaw), cos(yaw)))
					var gap := Vector2(maxf(x, 0.0), maxf(absf(z) - float(p.size[2]) / 2.0 - (1.8 if p.type == "house" and z > 0.0 else 0.0), 0.0)).length()
					if p.has("wing"):  # (its circle will do)
						gap = minf(gap, (d - Vector2(cos(yaw), -sin(yaw)) * float(p.wing.off[0]) - Vector2(sin(yaw), cos(yaw)) * float(p.wing.off[1])).length() - Vector2(p.wing.size[0], p.wing.size[2]).length() / 2.0)
					if gap < r:
						return false
				elif d.length() < r + float({"tower": float(p.get("radius", 1.0)) + 1.6, "landmark": float(p.get("radius", 5.0)) + 1.0, "board": 1.4, "bench": 1.0, "shipyard": 16.0}.get(p.type, 1.5)):
					return false
	return true


## Where the store goes: behind the stall, else beside it, else the nearest clear ground. [middle, yaw: open side].
static func _free(at: Vector2, yaw: float, solid: Dictionary) -> Array:
	var fwd := Vector2(sin(yaw), cos(yaw))
	var right := Vector2(fwd.y, -fwd.x)
	for c: Array in [[-fwd * 5.6, PI / 2.0], [-fwd * 5.6, 0.0], [right * 5.6, 0.0], [-right * 5.6, 0.0], [-fwd * 7.0 + right * 2.0, 0.0], [-fwd * 7.0 - right * 2.0, 0.0]]:
		if _clear(at + c[0], 2.0, solid):
			return [at + c[0], yaw + c[1]]
	for k in 90:
		var c := at + Vector2.from_angle(k * 2.4) * (5.5 + k * 0.25)
		if _clear(c, 2.0, solid):
			return [c, yaw]
	return [at - fwd * 5.6, yaw]


## The counters of a new world.
static func open(world: Dictionary, ledger: Dictionary, items: Dictionary) -> Dictionary:
	var rich := {}
	for r: Dictionary in ledger.values():
		rich[r.name] = float(r.wealth)
	var out := {}
	for q: Dictionary in world.people:
		if world.posts.has(q.id):
			out[q.id] = Shop.start(items, q.island, str(q.id), float(rich.get(q.island, 2000.0)))
	return out


# ---------------------------------------------------------------- the books

## One day of every counter, wherever it is; ships carry a few things from trader to trader (never off a counter you stand at).
func day(day_: int) -> void:
	var me := get_tree().get_first_node_in_group("player") as Node3D
	var here: String = gen.island_near(me.global_position) if me else ""
	var away: Array = []
	var done := 0
	var _named := func(who: String) -> Object:
		for n: Variant in gen._people:
			if is_instance_valid(n) and n.id == who:
				return n
		return null
	for id: String in gen.shops:
		var shop: Dictionary = gen.shops[id]
		if int(shop.day) >= day_:
			continue
		if done >= A_STEP:
			break  # (all of them at midnight would be a hitch: the rest with the next heartbeats)
		done += 1
		Shop.restock(shop, items(), region(shop.island), id, day_, _named.call(id))
		if shop.island != here and posmod(hash([id, day_ / 2]), 3) == 0:
			away.append(shop)
	for k in range(0, away.size() - 1, 2):
		if away[k].island != away[k + 1].island and float(region(away[k].island).get("ships", 1.0)) >= 1.0 and float(region(away[k + 1].island).get("ships", 1.0)) >= 1.0:
			Shop.swap(away[k], away[k + 1], items(), hash([day_, k]))


func items() -> Dictionary:
	return get_node("/root/Errands").items


func region(island: String) -> Dictionary:
	return get_node("/root/Errands")._region_named(island)


## This trader's shop. Somebody who took up trading only now starts with bare shelves and what the island can spare.
func of(npc: Node) -> Dictionary:
	if not gen.shops.has(npc.id):
		var shop := Shop.empty(str(npc.island))
		gen.shops[npc.id] = shop
		Shop.restock(shop, items(), region(shop.island), str(npc.id), maxi(int(get_node("/root/World").clock.day()), 1))
	return gen.shops[npc.id]


## The middle of their bench or store (INF = they have none: everything is on them).
func spot(npc: Node, place: String) -> Vector3:
	var post: Dictionary = gen.world.get("posts", {}).get(npc.id, {})
	if not post.has(place + "_at"):
		return Vector3(INF, INF, INF)
	var a: Array = post[place + "_at"]
	return Vector3(a[0], a[1], a[2])


## Before it, where a customer stands.
func front(npc: Node, place: String) -> Vector3:
	var post: Dictionary = gen.world.posts[npc.id]
	var yaw := float(post.yaw if place == "bench" else post.store_yaw)
	return spot(npc, place) + Vector3(sin(yaw), 0, cos(yaw)) * 2.6


## Are the two of you at it?
func at(npc: Node3D, place: String) -> bool:
	if place == "me":
		return true
	var s := spot(npc, place)
	if not s.is_finite():
		return true
	var me := get_tree().get_first_node_in_group("player") as Node3D
	return _flat(npc.global_position, s) < AT[place] and _flat(me.global_position, s) < YOU_AT


## Where the talk of trade begins: at the store or the bench if you stand there, else what they carry.
func here(npc: Node3D) -> String:
	var best := "me"
	for place: String in ["bench", "store"]:
		if spot(npc, place).is_finite() and at(npc, place) and (best == "me" or _flat(npc.global_position, spot(npc, place)) < _flat(npc.global_position, spot(npc, best))):
			best = place
	return best


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## "east, about 20 metres": how they'd tell you.
func directions(npc: Node3D, place: String) -> String:
	var s := spot(npc, place)
	var d := Vector2(s.x - npc.global_position.x, s.z - npc.global_position.z)
	if d.length() < 9.0:
		return tr("right here")
	return tr("%d metres %s") % [int(round(d.length() / 5.0)) * 5, gen.WorldGen.compass(d)]


## They walk ahead of you to the bench or the store (talk_acts.gd leading), and stay there for a while.
func show_way(npc: Node3D, place: String) -> void:
	var to := front(npc, place)
	if _flat(npc.global_position, to) < 1.6:
		arrived(npc, place)
		return
	npc.remove_meta("outing")
	npc.pastime.stop(npc)
	npc.set_meta("leads", {"x": to.x, "z": to.z, "name": tr("my bench") if place == "bench" else tr("my store"), "stop": 1.3, "until": float(get_node("/root/World").clock.minutes) + 90.0, "called": 0, "shop": place})


func arrived(npc: Node3D, place: String) -> void:
	npc.pastime.stop(npc)
	npc.set_meta("outing", {"id": "told", "kind": "", "name": "", "x": npc.global_position.x, "z": npc.global_position.z, "look": spot(npc, place), "until": float(get_node("/root/World").clock.minutes) + 45.0, "there": true, "told": true, "stay": true})
	npc._update_routine()
	var me := get_tree().get_first_node_in_group("player") as Node3D
	var box := get_tree().get_first_node_in_group("dialogue_box")
	if me and box and not box.visible and not get_tree().paused and _flat(me.global_position, npc.global_position) < 5.0 and npc.can_talk() and me.get("_boat") == null:
		get_node("/root/Errands").open_shop(npc, "", place)  # (you came for that)


## The trader a bench or a store belongs to, if they are about (null = nobody minds it).
func keeper(id: String) -> Node3D:
	id = str(gen.heirs.get(id, id)) if gen else id  # (the one it belonged to is dead: heirs.gd)
	for n: Node3D in get_tree().get_nodes_in_group("npc"):
		if n.id == id and not n.dead and not n.aboard:
			return n
	return null


## Somebody of the island at a trader's bench: they buy, if they can and the trader is by. A real thing for real coins: food they eat,
## a blade they wear from then on (the old one goes in part payment).
func shopper(who: Node3D, stall: Node) -> void:
	if stall == null or not stall.has_meta("trader") or who.id == stall.get_meta("trader"):
		return
	var npc := keeper(str(stall.get_meta("trader")))
	if npc == null or npc.knocked_out or not npc.is_physics_processing() or _flat(npc.global_position, stall.global_position) > AT.bench + 1.5:
		return
	var shop := of(npc)
	var region_ := region(shop.island)
	var all := items()
	var talk := preload("res://src/view/talk.gd")
	var trade := preload("res://src/sim/trade.gd")
	var brave := float(who.traits.get("bravery", 0.5)) + float(who.traits.get("aggression", 0.5)) > 1.0
	var best := ""
	var cost := 0
	for id: String in shop.bench:
		var it: Dictionary = all.items[id]
		var price: int = trade.price(all, id, region_, npc.traits)
		if it.kind == "food":
			if best == "" and price * 2 < who.coins:
				best = id
				cost = price
		elif id == "bandage" and who.health.current < who.health.maximum * 0.8 and who.Bag.count(who, id) == 0 and price * 2 < who.coins or id == "shot" and who.has_gun() and who.Bag.count(who, id) < 3 and price * 3 < who.coins \
				or id == "throwing_knife" and brave and who.role == "thug" and who.Bag.count(who, id) < 2 and price * 3 < who.coins:
			best = id  # (what they need: to bind a wound, to load a gun; it goes into their bag)
			cost = price
			break
		elif it.kind == "weapon" and brave and who.role != "soldier" and price * 3 < who.coins and float(it.damage) > float(all.items.get(who.weapon, {}).get("damage", 0.0)) + 2.0:
			best = id
			cost = price
	if best == "":
		if who.can_talk() and who._bubble_left <= 0.0:
			who.say_line(talk.line(who, "buy_none"), 3.0, false)
		return
	Shop.take(shop, "bench", best)
	who.Bag.open(who)
	var into: bool = all.items[best].kind in ["medicine", "ammo", "thrown"] or all.items[best].kind == "food" and who.ate_day == get_node("/root/World").clock.day() and who.needs.hunger < 0.4
	if into:
		who.Bag.add(who, best, int(all.items[best].get("pack", 1)))
	elif all.items[best].kind == "weapon":
		var old: String = who.weapon
		who.weapon = best
		if old != "" and all.items.has(old):
			Shop.put(shop, all, old)
			cost = maxi(cost - trade.sell_price(all, old, region_, npc.traits), 0)
	else:
		who.ate_day = get_node("/root/World").clock.day()
	who.coins -= float(cost)
	npc.coins += float(cost)
	if who._bubble_left <= 0.0:
		who.say_line(talk.line(who, "buy_food" if all.items[best].kind == "food" else ("buy_need" if into else "buy_blade")).replace("{item}", tr(str(all.items[best].name)).to_lower()), 3.5, false)
	if npc._bubble_left <= 0.0 and npc.can_talk():
		get_tree().create_timer(1.6, false).timeout.connect(func() -> void:
			if is_instance_valid(npc) and not npc.knocked_out:
				npc.say_line(talk.line(npc, "buy_thanks"), 3.0, false))


## A hand slips over the counter (stealth.gd): something small off that very bench ("" = nothing small on it).
func steal(id: String, roll: int) -> String:
	var shop: Dictionary = gen.shops.get(id, {})
	var small: Array = shop.get("bench", {}).keys().filter(func(it: String) -> bool: return Shop.size(items(), it) == "small")
	small.sort()
	if small.is_empty():
		return ""
	var what: String = small[posmod(roll, small.size())]
	Shop.take(shop, "bench", what)
	return what


# ---------------------------------------------------------------- what you see

func _process(delta: float) -> void:
	_wait -= delta / maxf(Engine.time_scale, 1.0)
	if _wait > 0.0 or gen == null or gen.world.get("posts", {}).is_empty():
		return
	_wait = 0.5
	var me := get_tree().get_first_node_in_group("player") as Node3D
	if me == null:
		return
	for loose: Node3D in get_tree().get_nodes_in_group("loose_wares"):  # stalls of the island's own people: as much on them as the island has
		if loose.global_position.distance_squared_to(me.global_position) < NEAR * NEAR:
			var full := fullness(region(gen.island_near(loose.global_position)), str(loose.get_meta("good")))
			if int(loose.get_meta("full", -1)) != full:
				loose.set_meta("full", full)
				for k in loose.get_child_count():
					loose.get_child(k).visible = k < ceili(loose.get_child_count() * minf(full / 2.0, 1.0))
	for id: String in gen.world.posts:  # (a hundred at most)
		var post: Dictionary = gen.world.posts[id]
		if absf(float(post.bench_at[0]) - me.global_position.x) > NEAR or absf(float(post.bench_at[2]) - me.global_position.z) > NEAR:
			continue
		if lay_out(id):
			return  # (one a round: making the things is work)


## Brings a trader's bench and store up to date. True if anything had to be laid out anew.
func lay_out(id: String) -> bool:
	var post: Dictionary = gen.world.posts[id]
	var shop: Dictionary = gen.shops.get(id, {})
	if shop.is_empty():
		return false
	var bench := gen.get_node_or_null(NodePath(str(post.bench))) as Node3D
	if bench and _new(bench, hash(shop.bench)):
		_dress_bench(_fresh(bench), shop.bench)
		return true
	var store := gen.get_node_or_null(NodePath(str(post.store))) as Node3D
	var r := region(shop.island)
	var fill := {}
	for good: String in ["timber", "iron", "cloth", "food"]:
		fill[good] = fullness(r, good)
	if store and _new(store, hash([shop.store, fill])):
		_dress_store(_fresh(store), shop.store, fill)
		return true
	return false


## 0..4 piles: how full the island's stores are, against what it keeps.
static func fullness(r: Dictionary, good: String) -> int:
	var people := maxf(float(r.get("population", 0)), 1.0)
	var normal: float = people * float({"timber": 2.25, "iron": 0.6, "cloth": 0.9, "food": 10.0}[good])  # (data/goods.json: use x days kept)
	var have := Books.stock(r, good)
	return 0 if have < 1.0 else clampi(int(ceil(have / normal * 2.0)), 1, 4)


func _new(body: Node3D, now: int) -> bool:
	if int(body.get_meta("wares", 0)) == now:
		return false
	body.set_meta("wares", now)
	return true


func _fresh(body: Node3D) -> Node3D:
	var old := body.get_node_or_null("Wares")
	if old:
		body.remove_child(old)
		old.queue_free()
	var on := Node3D.new()
	on.name = "Wares"
	body.add_child(on)
	return on


func _thing(on: Node3D, id: String, at: Vector3, turn: Basis) -> void:
	var it := Node3D.new()
	it.position = at
	it.basis = turn
	on.add_child(it)
	Weapons.fill(it, str(items().items[id].get("look", "")))
	for g: GeometryInstance3D in it.find_children("*", "GeometryInstance3D", true, false):
		g.visibility_range_end = NEAR
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _bolt(on: Node3D, at: Vector3, scale: float) -> void:
	var m := MeshInstance3D.new()
	m.mesh = preload("res://src/view/prop_maker.gd").ware("bolt")
	m.position = at
	m.scale = Vector3.ONE * scale
	on.add_child(m)


## Blades and clubs hang on the rack at the back, pistols and small things lie on the counter, food in the boxes before it.
func _dress_bench(on: Node3D, has: Dictionary) -> void:
	var hung: Array = []
	var laid: Array = []
	for id: String in has:
		var it: Dictionary = items().items[id]
		if it.get("look", "") == "" or it.kind == "thrown":
			continue
		for k in mini(int(has[id]), 2):
			(laid if it.kind == "gun" else hung).append(id)
	for k in mini(hung.size(), 11):
		_thing(on, hung[k], Vector3(-1.32 + 2.64 * k / maxf(mini(hung.size(), 11) - 1, 1), 2.02, -0.72), Basis(Vector3.RIGHT, PI))  # point down
	for k in mini(laid.size(), 6):
		_thing(on, laid[k], Vector3(-1.35 + 0.34 * k, 0.975, 0.44), Basis(Vector3.UP, 0.25) * Basis(Vector3.FORWARD, PI / 2.0))
	const GOODS := ["apple", "onion", "potato", "lemon", "lime"]
	var food := int(has.get("fish", 0)) + int(has.get("meal", 0)) + int(has.get("feast", 0))
	for k in 3:  # the boxes before the counter: as full as there is food
		var n := clampi(int((food / 15.0 * 3.0 - k) * 26.0), 0, 26)
		if n > 0:
			preload("res://src/view/worksite.gd")._heap(on, GOODS[posmod(hash([str(on.get_parent().name), k]), 5)], Vector3((k - 1) * 1.05, 0.24, 1.45), Vector2(0.33, 0.10), n, 1.1)
	for k in mini(int(has.get("bandage", 0)), 5):  # rolls of linen
		_bolt(on, Vector3(0.75 + 0.13 * k, 0.94, 0.42), 0.26)
	if int(has.get("shot", 0)) > 0:
		Props.put(on, "bowl", Vector3(1.3, 0.94, 0.72), 0.0, false, 0.8)
		for k in mini(int(has.shot), 6):
			var ball := Props.make("cannonball")
			ball.scale = Vector3.ONE * 0.35
			ball.position = Vector3(1.3, 0.97, 0.72) + Vector3(0.06, 0, 0).rotated(Vector3.UP, k * 1.05) * (0.0 if k == 0 else 1.0)
			on.add_child(ball)


## Long arms stand along the back; timber, iron, cloth and sacks as high as the island's stores are full.
func _dress_store(on: Node3D, has: Dictionary, fill: Dictionary) -> void:
	var long: Array = []
	for id: String in has:
		if Shop.size(items(), id) == "huge":
			for k in mini(int(has[id]), 2):
				long.append(id)
	for k in mini(long.size(), 9):
		var gun: bool = items().items[long[k]].kind == "gun"
		_thing(on, long[k], Vector3(-1.35 + 0.33 * k, 0.75 if not gun else 0.35, -0.78), Basis(Vector3.RIGHT, -0.12))
	for k in int(fill.timber):
		Props.put(on, "log", Vector3(-1.0, 0.14 + 0.15 * (k / 2), 0.15 + 0.3 * (k % 2)), 0.0, true, 0.42)
	for k in int(fill.iron):
		Props.put(on, "crate_a", Vector3(0.25, 0.35 * (k / 2), 0.1 + 0.46 * (k % 2)), 0.0, true, 0.95)
	for k in int(fill.cloth):
		_bolt(on, Vector3(0.9, 0.05 + 0.2 * (k / 2), 0.0 + 0.3 * (k % 2)), 1.0)
	for k in int(fill.food):
		var sack: Node3D = Props.goods("sack")
		sack.position = Vector3(1.4 if k < 2 else 1.0, 0.0, 0.55 if k % 2 == 0 else -0.25)
		on.add_child(sack)
