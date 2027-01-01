extends Node
## The dead and the bound (law 11, ADR-023), all of them, looked after by one node (Errands.bodies) instead of each asking everybody
## (2026-12-31). A body falls by its own weight till it lies on the ground, a stair or a deck; whoever sees it, or is told, comes and
## carries it all the way to a real grave by the town, kept in the save; on a ship they go over the rail in somebody's arms; the sea keeps
## who falls into it. Out of your sight the same happens by the clock. Friends cut the bound loose. One body is looked at per step.

const Mercy := preload("res://src/sim/mercy.gd")
const Mortal := preload("res://src/view/npcs/mortal.gd")
const Save := preload("res://src/sim/save.gd")
const PropMaker := preload("res://src/view/prop_maker.gd")
const STEP := 0.3  ## seconds between two bodies looked at
const SIGHT := 100.0  ## nearer to you than this everything happens before your eyes; further off by the clock
const GRAVES_NEAR := 130.0
const G := 19.6  ## how things fall here
const SOLID := 1 | 4 | 32  ## ground and walls, ships, your own deck while strangers fight on it
const DEPTH := 14.0  ## how far down somebody has sunk when the sea has them

var lying: Array = []  ## the dead and the bound: characters
var graves: Array = []  ## {no, name, x, y, z, yaw, island, day, by}: all there are
var _falls := {}  ## body -> m/s, those still in the air
var _wet := {}  ## body -> seconds in the water
var _over := []  ## [body, who carries them, ship]: on their way to the rail
var _yards := {}  ## "island|town" -> Vector2 where its graves begin
var _nodes := {}  ## grave number -> node
var _left := 0.0
var _turn := 0
var _graves_left := 0.0
var _made := 0


func _player() -> Node3D:
	return get_tree().get_first_node_in_group("player") as Node3D


func _gen() -> Node:
	return get_tree().get_first_node_in_group("world_gen")


func _now() -> float:
	return float(get_node("/root/World").clock.minutes)


func clear() -> void:
	lying.clear()
	graves.clear()
	_falls.clear()
	_wet.clear()
	_over.clear()
	_yards.clear()
	for n: Variant in _nodes.values():
		if is_instance_valid(n):
			n.queue_free()
	_nodes.clear()
	_made = 0


# ---------------------------------------------------------------- who lies there

func add(n: Node3D) -> void:
	if not n in lying:
		lying.append(n)
	if not n.has_meta("on_ship"):
		_falls[n] = 0.0


func drop(n: Node3D) -> void:
	lying.erase(n)
	_falls.erase(n)
	_wet.erase(n)


## Out of whatever carried them (a ship's list of people), into somebody's arms.
func lift(n: Node3D) -> void:
	for b: Node in get_tree().get_nodes_in_group("boat"):
		b.souls = b.souls.filter(func(r: Array) -> bool: return not is_same(r[0], n))
	var gen := _gen()
	var life: Node = gen.get_node_or_null("ShipLife") if gen else null
	if life:
		for ship: Variant in life.crews:
			life.crews[ship] = life.crews[ship].filter(func(c: Dictionary) -> bool: return not is_same(c.npc, n))
	n.remove_meta("on_ship")
	n.remove_meta("deckhand")
	_falls.erase(n)
	_wet.erase(n)


## Let go of, wherever that is: they fall from there.
func let_fall(n: Node3D) -> void:
	_falls[n] = 0.0
	_wet.erase(n)


func _physics_process(delta: float) -> void:
	if lying.is_empty() and graves.is_empty() and _nodes.is_empty():
		return
	if get_tree().paused:
		return
	for n: Variant in _falls.keys():
		if is_instance_valid(n) and n.is_inside_tree():
			_fall(n, delta)
		else:
			_falls.erase(n)
	for n: Variant in _wet.keys():
		if is_instance_valid(n) and n.is_inside_tree():
			_float(n, delta)
		else:
			_wet.erase(n)
	for k in range(_over.size() - 1, -1, -1):
		_to_the_rail(k)
	_left -= delta
	if _left <= 0.0 and not lying.is_empty():
		_left = STEP
		_look_after()
	_graves_left -= delta
	if _graves_left <= 0.0:
		_graves_left = 1.0
		_show_graves()
		var gen := _gen()
		if gen and not gen.empty_posts.is_empty():
			gen.Heirs.tick(gen)


## A body falls until something holds it, and lies as the ground lies.
func _fall(n: Node3D, delta: float) -> void:
	if n.has_meta("on_ship") or _carried(n):
		_falls.erase(n)
		return
	var v: float = float(_falls[n]) + G * delta
	var down := v * delta
	var q := PhysicsRayQueryParameters3D.create(n.global_position + Vector3.UP * 0.7, n.global_position + Vector3.DOWN * (down + 0.05), SOLID)
	var hit := n.get_world_3d().direct_space_state.intersect_ray(q)
	var water: float = n.Player.water_surface(n.global_position)
	if hit.is_empty():
		if n.global_position.y < water - 0.3:
			_falls.erase(n)
			_wet[n] = 0.0
			if v > 3.0:
				load("res://src/view/splash.gd").burst(get_tree(), Vector3(n.global_position.x, water, n.global_position.z), clampf(v * 0.06, 0.2, 0.8))
			return
		if n.global_position.y < -60.0:  # (no ground there yet)
			_falls.erase(n)
			return
		_falls[n] = v
		n.global_position.y -= down
		return
	_falls.erase(n)
	n.global_position = hit.position
	n.reset_physics_interpolation()
	_lay_flat(n, hit.normal)
	if water > hit.position.y + 0.5:
		_wet[n] = 0.0
	if v > 7.0:
		preload("res://src/view/sfx.gd").play(n, "fall")
	if n.bound and v * v / (2.0 * G) > 4.0:  # (dropped off a roof with their hands tied)
		var harm := int(Mercy.fall(v * v / (2.0 * G) + 3.0) * n.health.maximum)
		if harm >= n.health.current:
			n.kill("player" if n.has_meta("in_your_hands") else "fall")
		elif harm > 0:
			n.health.current -= harm


## Along the slope they lie on, not flat in the air over it.
func _lay_flat(n: Node3D, up: Vector3) -> void:
	var tilt: Vector3 = n.global_basis.inverse() * up
	if tilt.y > 0.72:
		n._model.basis = Basis(Quaternion(Vector3.UP, tilt.normalized()))


## In the water a body floats a while, goes where the water goes, and then the sea has it. Somebody tied up drowns.
func _float(n: Node3D, delta: float) -> void:
	if _carried(n) or n.has_meta("on_ship"):
		_wet.erase(n)
		return
	var sea: Dictionary = Mercy.cfg().sea
	_wet[n] = float(_wet[n]) + delta
	var t: float = _wet[n]
	if n.bound and t > float(sea.bound):
		n.kill("player" if n.has_meta("in_your_hands") else "sea")
		return
	var top: float = n.Player.water_surface(n.global_position)
	var flow: Vector2 = n.Player.water_flow(n.global_position)
	n.global_position.x += flow.x * delta
	n.global_position.z += flow.y * delta
	if n.dead and t > float(sea.floats) or n.has_meta("weighted"):
		n.global_position.y -= 0.55 * delta
		if n.global_position.y < top - DEPTH or _ground(n.global_position) > n.global_position.y:
			the_sea_has(n)
	else:
		n.global_position.y = move_toward(n.global_position.y, top - 0.35, 2.0 * delta)


func _ground(p: Vector3) -> float:
	var gen := _gen()
	return gen.terrain.terrain.height_fast(p.x, p.z) if gen and gen.get("terrain") and gen.terrain.terrain else -INF


## Out of the world for good, where they lie on the sea floor: one head fewer in the books, their coins on the bottom.
func the_sea_has(n: Node3D) -> void:
	drop(n)
	n.set_meta("sea", true)
	n.take_away()


func _carried(n: Node3D) -> bool:
	var me := _player()
	return me != null and me.get("stealth") != null and is_same(me.stealth.carrying, n) or n.has_meta("borne")


# ---------------------------------------------------------------- one at a time

func _look_after() -> void:
	lying = lying.filter(func(n: Variant) -> bool: return is_instance_valid(n) and n.is_inside_tree() and not n.gone and (n.dead or n.bound))
	if lying.is_empty():
		return
	_turn = (_turn + 1) % lying.size()
	var n: Node3D = lying[_turn]
	if _carried(n) or _falls.has(n):
		return
	if n.bound:
		_bound(n)
	else:
		_dead(n)


func _awake_round(n: Node3D, reach: float) -> Array:
	return get_tree().get_nodes_in_group("npc").filter(func(o: Node3D) -> bool:
		return o != n and o.is_physics_processing() and o.global_position.distance_squared_to(n.global_position) < reach * reach and not o.out_of_it() and not o.aboard)


## Tied up: they work at it, and whoever finds them and means them no harm cuts them loose.
## Somebody could not get to them a while ago.
func _walled(n: Node3D) -> bool:
	return Time.get_ticks_msec() < int(n.get_meta("no_way", 0))


func _bound(n: Node3D) -> void:
	if _now() >= n._bound_until:
		if n.has_meta("jailed"):  # (their day is over: they are let out)
			n.remove_meta("jailed")
		Mortal.loosen(n)
		return
	if n.has_meta("jailed") and _gen() and not n in _gen()._people and not n.has_meta("on_ship"):  # (behind walls: nobody's neighbour, they are the Marines' now)
		if n.global_position.distance_to(_player().global_position) > 60.0:
			drop(n)
			n.queue_free()
		return
	if _walled(n) or n.has_meta("jailed") or n.has_meta("on_ship") or n.global_position.distance_to(_player().global_position) > SIGHT:
		return
	var best: Node3D = null
	for o: Node3D in _awake_round(n, n.WITNESS_RANGE):
		if is_same(o.fetching, n):
			return
		if o.fetching != null or o.following or o.action != "idle" and o.action != "search" or o.id in _player().crew or o.memory.opinion_of(n.id) < -15.0:
			continue
		if o.role == "soldier" and n.role == "pirate" or o.role == "pirate" and n.role == "soldier":
			continue
		if n.has_meta("stowed") and o.global_position.distance_to(n.global_position) > 1.7 or not o.sees(n.global_position):
			continue
		if best == null or o.global_position.distance_squared_to(n.global_position) < best.global_position.distance_squared_to(n.global_position):
			best = o
	if best:
		_player().stealth.body_found(best, n)
		best.fetch(n)


## A body lies until somebody sees it or is told, then comes for it.
func _dead(n: Node3D) -> void:
	var me := _player()
	var far := me == null or me.global_position.distance_to(n.global_position) > SIGHT
	var hours: float = (_now() - float(n._died_minutes)) / 60.0
	if _wet.has(n):
		if far:
			the_sea_has(n)
		return
	if n.has_meta("on_ship"):
		_on_deck(n, far)
		return
	if n.has_meta("deckhand") or not Naval.fight.is_empty():
		return  # (they are still fighting over her)
	var gen := _gen()
	if far and gen:
		var town: Dictionary = gen.town_at(n.global_position)
		if not town.is_empty() and hours >= float(get_node("/root/World").config.body_found_hours):
			bury(n, yard(n.global_position))
		elif town.is_empty() and hours >= float(Mercy.cfg().body.wild_hours):
			bury(n, n.global_position)
		return
	if _walled(n):
		return
	n._knowers = n._knowers.filter(func(k: Variant) -> bool: return is_instance_valid(k) and k.is_inside_tree() and not k.knocked_out)
	var told: float = get_node("/root/World").config.rumor_range
	var best: Node3D = null
	for o: Node3D in _awake_round(n, 60.0):
		if is_same(o.fetching, n):
			return  # (somebody is on the way)
		if not o in n._knowers:
			if n.has_meta("stowed") and o.global_position.distance_to(n.global_position) > 1.7:
				continue  # (hidden: you would have to step on them)
			var sees: bool = o.sees(n.global_position)
			if sees:
				me.stealth.body_found(o, n)
			if sees or n._knowers.any(func(k: Node3D) -> bool: return k.global_position.distance_to(o.global_position) <= told):
				n._knowers.append(o)
		if o in n._knowers and o.fetching == null and not o.following and not o.has_meta("on_ship") and not o.action in ["flee", "attack_player", "fight_foe"] and not o.has_meta("pirate_of") \
				and (best == null or o.global_position.distance_squared_to(n.global_position) < best.global_position.distance_squared_to(n.global_position)):
			best = o
	if best:
		best.fetch(n)


# ---------------------------------------------------------------- over the rail

## Dead on a ship at sea: somebody of those on her carries them to the rail. (In port they are taken ashore once nobody looks.)
func _on_deck(n: Node3D, far: bool) -> void:
	var ship := _ship_of(n)
	if ship == null or Naval.boarding(ship) or not Naval.fight.is_empty():
		return
	if ship.is_in_group("boat") and ship.moored:
		if far and _gen():
			lift(n)
			bury(n, yard(n.global_position))
		return
	if (_now() - n._died_minutes) < 1.0 or _over.any(func(o: Array) -> bool: return is_same(o[0], n) or is_same(o[2], ship)):
		return
	var hand: Node3D = null
	for o: Node3D in _hands_on(ship):
		if not o.out_of_it() and not n.Transit.moving(o) and (hand == null or o.global_position.distance_to(n.global_position) < hand.global_position.distance_to(n.global_position)):
			hand = o
	if hand:
		over_the_side(n, ship, hand)


func _ship_of(n: Node3D) -> Node3D:
	for b: Node3D in get_tree().get_nodes_in_group("boat"):
		if b.souls.any(func(r: Array) -> bool: return is_same(r[0], n)):
			return b
	var gen := _gen()
	var life: Node = gen.get_node_or_null("ShipLife") if gen else null
	if life:
		for ship: Variant in life.crews:
			if is_instance_valid(ship) and life.crews[ship].any(func(c: Dictionary) -> bool: return is_same(c.npc, n)):
				return ship
	n.remove_meta("on_ship")  # (no ship under them any more)
	let_fall(n)
	return null


func _hands_on(ship: Node3D) -> Array:
	var me := _player()
	if ship.is_in_group("boat"):
		var out: Array = ship.souls.map(func(r: Array) -> Variant: return r[0]).filter(func(o: Variant) -> bool: return is_instance_valid(o))
		if me and is_same(me._boat, ship):
			out.append_array(get_parent().crew_mates().filter(func(m: Node3D) -> bool: return m.has_meta("on_deck")))
		return out
	return _gen().get_node("ShipLife").aboard(ship)


## In their arms to the rail, and into the sea.
func over_the_side(n: Node3D, ship: Node3D, hand: Node3D) -> void:
	var inv := ship.global_transform.affine_inverse()
	var at := inv * n.global_position
	var u := clampf(at.z / maxf(float(ship.hit_radius()) * 2.0, 1.0) + 0.5, 0.2, 0.8)
	var rail: Vector3 = ShipModel.on_deck(ship, 0.95 if at.x >= 0.0 else -0.95, u)
	var rail_on := ship.to_local(rail)  # (she sails on meanwhile)
	n.set_meta("weighted", true)  # (sewn into canvas, a ball at their feet)
	if hand == _player():
		_drop_over(n, ship, rail)
		return
	var entry := [n, hand, ship, false]
	_over.append(entry)
	n.Transit.go(hand, [n.Transit.leg(n.global_position, "walk", ship)], 0.0, func() -> void:
		if not is_instance_valid(n) or not is_instance_valid(hand) or not is_instance_valid(ship):
			_over.erase(entry)
			return
		lift(n)
		n.set_meta("borne", true)
		entry[3] = true
		n.Transit.go(hand, [{"on": ship, "at": rail_on, "how": "walk"}], 0.4, func() -> void:
			_over.erase(entry)
			if is_instance_valid(hand) and is_instance_valid(ship):
				_stands_at(hand, ship)
			if is_instance_valid(n) and is_instance_valid(ship):
				_drop_over(n, ship, ship.to_global(rail_on))))


## Where somebody stands on a ship now, for whoever carries them along with her.
func _stands_at(hand: Node3D, ship: Node3D) -> void:
	if hand.has_meta("deck_at") and ship.has_method("to_deck"):
		hand.set_meta("deck_at", ship.to_deck(hand.global_position))
	for r: Array in ship.souls if "souls" in ship else []:
		if is_same(r[0], hand):
			r[1] = ship.to_deck(hand.global_position)
	var life: Node = _gen().get_node_or_null("ShipLife") if _gen() else null
	for c: Dictionary in life.crews.get(ship, []) if life else []:
		if is_same(c.npc, hand):
			c.on = ship.to_local(hand.global_position)


const ShipModel := preload("res://src/view/ship_model.gd")


func _drop_over(n: Node3D, ship: Node3D, rail: Vector3) -> void:
	lift(n)
	n.remove_meta("borne")
	var out: Vector3 = rail - ship.global_position
	out -= ship.global_basis.z.normalized() * out.dot(ship.global_basis.z.normalized())
	out.y = 0.0
	n.global_position = rail + out.normalized() * 1.9 + Vector3.UP * 0.6
	let_fall(n)


func _to_the_rail(k: int) -> void:
	var o: Array = _over[k]
	if not is_instance_valid(o[0]) or not is_instance_valid(o[1]) or not is_instance_valid(o[2]) or o[1].out_of_it():
		_over.remove_at(k)
		if is_instance_valid(o[0]):
			o[0].remove_meta("borne")
			if o[3]:
				let_fall(o[0])
		return
	if o[3]:
		o[0].global_position = o[1].global_position + Vector3.UP * 1.05
		o[0].rotation.y = o[1].global_rotation.y + PI / 2.0


# ---------------------------------------------------------------- graves

## Where the next grave of this place is dug: outside the last houses of the town, in rows; far from any town, where they lie.
func yard(p: Vector3) -> Vector3:
	var gen := _gen()
	if gen == null or gen.world.is_empty() or gen.get("terrain") == null or gen.terrain.terrain == null:
		return p
	var ground: RefCounted = gen.terrain.terrain
	var here := Vector2(p.x, p.z)
	var best := {}
	var near := 420.0
	var i: int = gen.island_index(gen.island_near(p))
	if i < 0:
		return p
	for t: Dictionary in gen.world.islands[i].get("towns", []):
		var d := here.distance_to(Vector2(t.pos[0], t.pos[1])) - float(t.radius)
		if d < near:
			near = d
			best = t
	if best.is_empty():
		return p
	var key := "%s|%s" % [gen.world.islands[i].name, best.get("name", "0")]
	if not _yards.has(key):
		_yards[key] = _find_yard(gen, ground, best, gen.world.islands[i])
	var from: Vector2 = _yards[key]
	if not from.is_finite():
		return p
	for k in 240:  # the first free place in the rows
		var at := from + Vector2((k % 6 - 2.5) * 1.9, (k / 6) * 3.0)
		if ground.height(at.x, at.y) < 0.8 or graves.any(func(g: Dictionary) -> bool: return Vector2(g.x - at.x, g.z - at.y).length_squared() < 1.5):
			continue
		return Vector3(at.x, ground.height(at.x, at.y), at.y)
	return p


func _find_yard(gen: Node, ground: RefCounted, town: Dictionary, isl: Dictionary) -> Vector2:
	var middle := Vector2(town.pos[0], town.pos[1])
	var start := float(posmod(hash([isl.name, town.get("name", "")]), 628)) / 100.0
	for more: float in [0.0, 14.0, 30.0, 50.0]:
		for k in 16:
			var at := middle + Vector2.from_angle(start + k * TAU / 16.0) * (float(town.radius) + float(Mercy.cfg().body.yard) + more)
			var h: float = ground.height(at.x, at.y)
			if h < 1.2 or ground.water_at(at.x, at.y) > h - 0.4 or not gen.town_at(Vector3(at.x, h, at.y)).is_empty():
				continue
			if isl.get("pads", []).any(func(q: Dictionary) -> bool: return at.distance_to(Vector2(q.pos[0], q.pos[1])) < float(q.radius) + 8.0):
				continue
			var flat := true
			for c: Vector2 in [Vector2(5, 0), Vector2(-5, 0), Vector2(0, 5), Vector2(0, 9)]:
				flat = flat and absf(ground.height(at.x + c.x, at.y + c.y) - h) < 1.7 and ground.water_at(at.x + c.x, at.y + c.y) < h - 0.3
			if flat:
				return at
	return Vector2(INF, INF)


## In the ground, with their name over them.
func bury(n: Node3D, at: Vector3) -> Dictionary:
	drop(n)
	var gen := _gen()
	var g := _dig(str(n.real_name), at, "")
	if _player() and _player().global_position.distance_to(at) < 40.0:
		get_node("/root/SaveGame").say(tr("%s was buried.") % n.display_name)
	n.take_away()
	if gen and gen.has_method("kin_mourn"):
		gen.kin_mourn(n)
	return g


func _dig(who: String, at: Vector3, isle: String) -> Dictionary:
	var gen := _gen()
	_made += 1
	var g := {"no": _made, "name": who, "x": at.x, "y": at.y, "z": at.z, "yaw": float(posmod(hash([who, _made]), 24) - 12) / 100.0,
		"island": isle if isle != "" else (gen.island_near(at) if gen and gen.has_method("island_near") else ""), "day": int(_now() / 1440.0)}
	graves.append(g)
	if graves.size() > 900:  # (the oldest, long grown over)
		graves.pop_front()
	_graves_left = 0.0
	return g


func _show_graves() -> void:
	var me := _player()
	var gen := _gen()
	if me == null or gen == null:
		return
	for g: Dictionary in graves:
		var near := Vector2(g.x - me.global_position.x, g.z - me.global_position.z).length_squared() < GRAVES_NEAR * GRAVES_NEAR
		var had: bool = is_instance_valid(_nodes.get(int(g.no)))
		if near and not had:
			var node := Node3D.new()
			node.name = "Grave"
			node.add_child(PropMaker.make("grave", hash(g.name)))
			node.add_to_group("interactable")
			node.set_meta("kind", "grave")
			node.set_meta("no", int(g.no))
			gen.add_child(node, true)
			node.global_position = Vector3(g.x, g.y, g.z)
			node.rotation.y = float(g.yaw)
			_nodes[int(g.no)] = node
		elif had and not near:
			_nodes[int(g.no)].queue_free()
			_nodes.erase(int(g.no))


## What is written on it (E).
func reads(node: Node3D) -> String:
	for g: Dictionary in graves:
		if int(g.no) == int(node.get_meta("no", -1)):
			return tr("Here lies %s.  Day %d.") % [g.name, int(g.day)]
	return ""


# ---------------------------------------------------------------- the save

## Graves; and the dead who are nobody's row and nobody's neighbour (a landing party, a squad): they are not saved as people, so the
## books bury them.
func save_state() -> Dictionary:
	var gen := _gen()
	var out: Array = graves.duplicate(true)
	for n: Variant in lying:
		if is_instance_valid(n) and n.dead and not n.gone and gen and gen.stands_in(n) and not _wet.has(n) and not n.has_meta("on_ship"):
			out.append({"no": -1, "name": str(n.real_name), "x": n.global_position.x, "y": n.global_position.y, "z": n.global_position.z, "yaw": 0.0, "island": gen.island_near(n.global_position), "day": int(n._died_minutes / 1440.0)})
	return {"graves": out}


func load_state(data: Variant) -> void:
	clear()
	for g: Variant in data.graves if data is Dictionary and data.get("graves") is Array else []:
		if g is Dictionary and g.get("name") is String and ["x", "y", "z"].all(func(k: String) -> bool: return g.get(k) is float or g.get(k) is int):
			var at := Vector3(g.x, g.y, g.z)
			if int(Save.number(g.get("no"), 1)) < 0:
				at = yard(at)
			_dig(str(g.name).left(60), at, str(g.get("island", "")))
			graves[-1].yaw = Save.number(g.get("yaw"), 0.0)
			graves[-1].day = int(Save.number(g.get("day"), 0))
