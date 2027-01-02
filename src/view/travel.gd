extends RefCounted
## Fast travel (laws 3 and 4): to anything on your list (src/view/known.gd), as you would really go there. Over water with the ship that
## lies where you are, to the dock nearest to it, the rest on foot; the clock takes both. Whoever goes with you comes along; ships
## you left elsewhere stay there. You arrive standing on free ground at its door or beside it, never in a wall.

const Atlas := preload("res://src/sim/atlas.gd")
const WorldGen := preload("res://src/sim/worldgen.gd")
const TradePosts := preload("res://src/view/trade_posts.gd")
const ShipGifts := preload("res://src/view/ship_gifts.gd")
const Transit := preload("res://src/view/transit.gd")
const Order := preload("res://src/sim/order.gd")
const WALK := 5.0  ## metres a game minute on foot, at an easy run
const SHIP_NEAR := 400.0  ## a ship this close to you is "here" wherever you are
const WITH_YOU := 60.0  ## metres: who follows you further off than this stays behind
const ENEMY_RANGE := 30.0
const HALF_WAY := 300.0  ## metres from a shore at which a ship lies "at" it

var known: Node  ## known.gd


func _map() -> Node:
	return known.get_tree().get_first_node_in_group("map_screen")


func _gen() -> Node:
	return known.get_tree().get_first_node_in_group("world_gen")


func _me() -> Node3D:
	return known.get_tree().get_first_node_in_group("player") as Node3D


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


# ---------------------------------------------------------------- may you, and with what

## Why you can't go anywhere now ("" = you can).
func blocked(there := true) -> String:
	var p := _me()
	var enemy := false
	for e: Node3D in known.get_tree().get_nodes_in_group("enemy"):
		enemy = enemy or e.global_position.distance_to(p.global_position) < ENEMY_RANGE
	var why := Atlas.travel_blocked(there, enemy, p.is_busy() or SaveGame.dying)
	return known.tr(why) if why != "" else ""


## The place (map id) a point belongs to, "" = the open sea.
func _place_of(at: Vector2, margin := 0.0) -> String:
	for q: Dictionary in _map().places:
		if at.distance_to(q.center) <= q.radius + Atlas.DISCOVER_MARGIN + margin:
			return q.id
	return ""


## Ships you can sail from here: the one you stand on, then your own, then others you have had, the nearest first.
func ships() -> Array:
	var p := _me()
	if p._boat:
		return [p._boat]
	var here := _flat(p.global_position)
	var isle := _place_of(here, HALF_WAY)
	var out: Array = known.get_tree().get_nodes_in_group("boat").filter(func(b: Node3D) -> bool:
		if b.is_queued_for_deletion() or b.sinking >= 0.0 or b.captor != null or b.hand != null or b.driver != null:
			return false
		if b.prize and (not known.spots.has("ship:" + str(b.name)) and not b.gift or b.souls.any(func(r: Array) -> bool: return is_instance_valid(r[0]) and not r[0].knocked_out)):
			return false
		var at := _flat(b.global_position)
		return at.distance_to(here) < SHIP_NEAR or isle != "" and _place_of(at, HALF_WAY) == isle)
	out.sort_custom(func(a: Node3D, b: Node3D) -> bool: return int(a.prize) < int(b.prize) or a.prize == b.prize and a.global_position.distance_squared_to(p.global_position) < b.global_position.distance_squared_to(p.global_position))
	return out


func _no_ship() -> String:
	var gen := _gen()
	for b: Node3D in known.get_tree().get_nodes_in_group("boat"):
		if not b.prize:
			return known.tr("You have no ship here: yours lies at %s. Only this island is in reach.") % (gen.island_near(b.global_position) if gen else "?")
	return known.tr("You have no ship here. Only this island is in reach.")


# ---------------------------------------------------------------- to anything you know

func to(id: String) -> String:
	var p := _me()
	var map := _map()
	if p == null or map == null:
		return known.tr("Unknown place.")
	map._refresh_places()
	if id.begins_with("island:"):
		return place(id.trim_prefix("island:"), 0)
	if id.begins_with("town:"):
		return place(id.get_slice("#", 0).trim_prefix("town:"), int(id.get_slice("#", 1)))
	var e: Dictionary = known.entry(id)
	if e.is_empty():
		return known.tr("You don't know that place.")
	if not e.visited:
		return known.tr("You haven't been there yet.")
	var why := blocked()
	if why != "":
		return why
	if e.kind == "person":
		return _to_person(id.trim_prefix("person:"), e)
	if e.kind == "ship":
		return _to_ship(id.trim_prefix("ship:"), e)
	var aim := _aim(id, e)
	return _go(aim.at, aim.get("face", aim.at), str(e.name), aim.get("y", INF))


## By sea if it is another island, then on foot to the spot. later() may name a new spot once you know when you'll be there.
func _go(at: Vector2, face: Vector2, name_: String, y := INF, later := Callable()) -> String:
	var p := _me()
	var isle := _place_of(at)
	var spent := 0.0
	if p._boat != null or _place_of(_flat(p.global_position)) != isle:
		if isle == "":
			return known.tr("There is no land there.")
		var why := sail(Atlas.by_id(_map().places, isle), true, at)
		if why != "":
			return why
		spent = -1.0
	if later.is_valid():
		var now: Dictionary = later.call(World.clock.minutes + _flat(p.global_position).distance_to(at) / WALK)
		if now.has("at"):
			at = now.at
			face = now.at
	var stand := free_near(at, face, y)
	var minutes := _flat(p.global_position).distance_to(_flat(stand)) / WALK
	var with := company()
	_stand(p, stand, face)
	_bring(with, stand)
	World.clock.minutes += minutes
	_arrived()
	if spent == 0.0:
		SaveGame.say(known.tr("You walk to %s (%d min).") % [name_, int(minutes)])
	else:
		SaveGame.say(known.tr("You sail to %s and walk to %s.") % [Atlas.by_id(_map().places, isle).name, name_])
	return ""


func _to_person(id: String, e: Dictionary) -> String:
	var w: Dictionary = known.whereabouts(id)
	if w.is_empty() or not w.alive:
		known.died(id, true)
		return known.tr("%s is dead.") % e.name
	if w.with_you:
		return known.tr("%s is with you.") % e.name
	if w.at_sea:
		return known.tr("%s is at sea, bound for %s.") % [e.name, w.to] if w.to != "" else known.tr("%s is at sea.") % e.name
	return _go(_flat(w.pos), _flat(w.pos), str(e.name), INF, func(when: float) -> Dictionary:
		var then: Dictionary = known.whereabouts(id, when)
		return {"at": _flat(then.pos)} if not then.is_empty() and then.alive and not then.at_sea else {})


## A ship of yours: beside her at her dock, or, if she drifts, alongside with the one you sail.
func _to_ship(id: String, e: Dictionary) -> String:
	var her: Node3D = null
	for b: Node3D in known.get_tree().get_nodes_in_group("boat"):
		if str(b.name) == id:
			her = b
	if her == null:
		return known.tr("She is gone.")
	var p := _me()
	if p._boat == her:
		return known.tr("You are aboard her.")
	var at := _flat(her.global_position)
	var dock: Node3D = null
	var near := 45.0
	for d: Node3D in known.get_tree().get_nodes_in_group("dock"):
		var a := _flat(d.get_meta("from"))
		var gap := at.distance_to(Geometry2D.get_closest_point_to_segment(at, a, _flat(d.get_meta("to"))))
		if gap < near:
			near = gap
			dock = d
	if dock:
		var on := Geometry2D.get_closest_point_to_segment(at, _flat(dock.get_meta("from")), _flat(dock.get_meta("to")))
		return _go(on, at, str(e.name), (dock.get_meta("from") as Vector3).y + 0.3)
	var gen := _gen()
	var shore := Vector2.INF
	if gen and gen.terrain:
		for r in range(4, 60, 4):
			for k in 12:
				var q := at + Vector2.from_angle(TAU * k / 12.0) * r
				if gen.terrain.terrain.height(q.x, q.y) > 0.3:
					shore = q
					break
			if shore.is_finite():
				break
	if shore.is_finite():
		return _go(shore, at, str(e.name))
	var mine := ships().filter(func(b: Node3D) -> bool: return b != her)
	if mine.is_empty():
		return known.tr("She drifts out at sea, and you have no other ship here to reach her.")
	return _alongside(mine[0], her, str(e.name))


func _alongside(ship: Node3D, her: Node3D, name_: String) -> String:
	var p := _me()
	var from := _flat(p.global_position)
	if p._boat == null:
		p.global_position = ship.global_position + Vector3.UP
		p._toggle_boat(ship)
		if p._boat == null:  # (a leap aboard is under way)
			Transit.stop(p)
			p.global_position = ship.seat.global_position
			p._toggle_boat(ship)
	var side: Vector3 = her.global_basis.x * (her.hit_radius() + ship.hit_radius() + 14.0)
	ship.global_position = Vector3(her.global_position.x + side.x, ship.global_position.y, her.global_position.z + side.z)
	ship.rotation.y = her.rotation.y
	ship.moored = false
	ship.velocity = Vector3.ZERO
	ship.reset_physics_interpolation()
	var minutes := Atlas.travel_minutes(from, _flat(her.global_position))
	get_mates().sailed(minutes)
	World.clock.minutes += minutes
	_arrived()
	SaveGame.say(known.tr("You sail out to %s.") % name_)
	return ""


func get_mates() -> Node:
	return known.get_parent().mates


## Where to stand for a thing, and what you face: {at, face, y}.
func _aim(id: String, e: Dictionary) -> Dictionary:
	var gen := _gen()
	var at: Vector2 = e.pos
	match str(e.kind):
		"house", "home":
			var h: Dictionary = {}
			if id == "home:me":
				h = known.home_place().get("prop", {})
			elif id.begins_with("house:"):
				h = gen.prop_named(id.trim_prefix("house:"), at)
			else:
				h = gen.house_near(at, 9.0)
			if h.is_empty():
				return {"at": at, "face": at}
			return {"at": WorldGen.door_spot(h, 3), "face": Vector2(h.pos[0], h.pos[1])}
		"shop":
			var post: Dictionary = gen.world.get("posts", {}).get(id.trim_prefix("shop:"), {})
			if not post.is_empty():
				return {"at": at + Vector2(sin(float(post.yaw)), cos(float(post.yaw))) * 2.6, "face": at}
		"board":
			var b: Dictionary = gen.prop_named(id.trim_prefix("board:"), at)
			var yaw := deg_to_rad(float(b.get("rot", 0.0)))
			return {"at": at + Vector2(sin(yaw), cos(yaw)) * 2.0, "face": at}
		"dock":
			for d: Node3D in known.get_tree().get_nodes_in_group("dock"):
				if str(d.name) == id.trim_prefix("dock:"):
					return {"at": _flat(d.get_meta("from")), "face": _flat(d.get_meta("to")), "y": (d.get_meta("from") as Vector3).y + 0.3}
		"shipyard", "base", "fortress", "hq":  # at its landward side, outside the walls
			var i := int(id.get_slice(":", 1))
			var s: Dictionary = gen.world.islands[i].sites[int(id.get_slice(":", 2))]
			return {"at": at - Vector2(s.dir[0], s.dir[1]) * (float(s.radius) * (0.8 if e.kind == "shipyard" else 1.0) + 4.0), "face": at}
		"landmark":
			return {"at": at + (Vector2(gen.world.islands[maxi(gen.island_index(e.island), 0)].pos[0], gen.world.islands[maxi(gen.island_index(e.island), 0)].pos[1]) - at).normalized() * 9.0, "face": at}
		"grave":
			return {"at": at + Vector2(0, 1.6), "face": at}
	return {"at": at, "face": at}


# ---------------------------------------------------------------- islands and towns (map_screen.gd travel)

func place(id: String, town := 0) -> String:
	var p := _me()
	var map := _map()
	var q := Atlas.by_id(map.places, id)
	if p == null or q.is_empty():
		return known.tr("Unknown place.")
	var why := blocked(map.town_known(id, town))
	if why != "":
		return why
	if town > 0 or Atlas.place_at(map.places, map.here()) == id and p._boat == null and not map._isle_of(id).is_empty():
		return into_town(q, town)
	return sail(q, true)


## Straight into a settlement: by sea to its island's dock and the rest on foot, or only on foot if you are ashore there already
## (your ship stays where she lies).
func into_town(q: Dictionary, town: int) -> String:
	var t: Dictionary = _map()._isle_of(q.id).towns[town]
	var c := Vector2(t.pos[0], t.pos[1])
	var at := c
	var best := INF
	for s: Array in t.get("spots", []):  # (a street corner near the middle, not a well or a stall)
		var d := absf(Vector2(s[0], s[1]).distance_to(c) - 8.0)
		if d < best:
			best = d
			at = Vector2(s[0], s[1])
	return _go(at, c, str(t.name))


## Over the water to an island, to its dock nearest to `near` (left out: the dock town's). Your ship, your crew and whoever follows you
## come along. pass_time = false (cheats): from anywhere, with your own ship, in no time.
func sail(q: Dictionary, pass_time: bool, near := Vector2.INF) -> String:
	var p := _me()
	var fleet := ships()
	if fleet.is_empty() and not pass_time:
		fleet = known.get_tree().get_nodes_in_group("boat").filter(func(b: Node3D) -> bool: return not b.prize)
	if fleet.is_empty():
		return _no_ship()
	var ship: Node3D = fleet[0]
	var from := _flat(p.global_position)
	var to_ship := 0.0 if p._boat else from.distance_to(_flat(ship.global_position))
	var with := company()
	if p._boat:
		p._toggle_boat()  # step off; she is moved below
		Transit.stop(p)
		with = company()
	var arrive: Vector2 = q.arrive
	var y := ground_y(arrive)
	p.global_position = Vector3(arrive.x, y + 1.0, arrive.y)
	p.velocity = Vector3.ZERO
	var dock := dock_for(q, near, ship) if near.is_finite() else nearest_dock(arrive)
	if dock == null:
		dock = dock_for(q, arrive, ship)  # (its dock is further from the town than that)
	if dock:
		berth(ship, dock)
		p.global_position = p.moor_at_dock(ship, dock) + Vector3.UP * 0.2
		ship.reset_physics_interpolation()
		var d := _flat(ship.global_position) - _flat(p.global_position)  # (facing her: with your back to her the sail hung before your eyes)
		p._yaw = atan2(-d.x, -d.y)
		p._apply_camera_rotation()
		p._model.rotation.y = p._yaw
	else:
		_anchor(q, ship, arrive if not near.is_finite() else near)
	p.reset_physics_interpolation()
	_bring(with, p.global_position, dock)
	var minutes := Atlas.travel_minutes(from, _flat(p.global_position)) + to_ship / WALK if pass_time else 0.0
	if minutes > 0.0:
		get_mates().sailed(minutes)
	World.clock.minutes += minutes
	_arrived()
	p.gain_xp("voyage")
	SaveGame.say(known.tr("Travelled to %s (%d h %02d min at sea).") % [q.name, int(minutes / 60.0), int(minutes) % 60])
	return ""


## The dock of this island nearest to a point, where there is water for her.
func dock_for(q: Dictionary, point: Vector2, ship: Node3D) -> Node3D:
	var length := float(Order.ship(ship.ship_class).length)
	var best: Node3D = null
	var best_d := INF
	for d: Node3D in known.get_tree().get_nodes_in_group("dock"):
		var a: Vector3 = d.get_meta("from")
		var b: Vector3 = d.get_meta("to")
		if str(d.name).begins_with("Pier") or str(d.name).begins_with("Marine") or _flat(a).distance_to(q.center) > q.radius + 150.0:
			continue
		var along := (b - a).normalized()
		var across := along.cross(Vector3.UP) * 6.0
		var dry := maxf(minf(ShipGifts._ground_under(_me(), b + across, along, length), ShipGifts._ground_under(_me(), b - across, along, length)) + 1.0, 0.0)
		var far := _flat(a).distance_to(point) + dry * ShipGifts.DRY
		if far < best_d:
			best_d = far
			best = d
	return best if best else nearest_dock(q.arrive)


func nearest_dock(point: Vector2) -> Node3D:
	var best: Node3D = null
	var best_d := 150.0  # only a dock that belongs to this place (generated docks sit ~85 m from the town)
	for dock: Node3D in known.get_tree().get_nodes_in_group("dock"):
		var d := _flat(dock.global_position).distance_to(point)
		if d < best_d:
			best = dock
			best_d = d
	return best


## An island without a dock: she lies off the shore nearest to where you go, and you wade in from there.
func _anchor(q: Dictionary, ship: Node3D, point: Vector2) -> void:
	var gen := _gen()
	var p := _me()
	if gen == null or gen.terrain == null:
		ship.global_position = Vector3(point.x, ship.global_position.y, point.y) + Vector3(0, 0, q.radius + 12.0)
		return
	var ground: RefCounted = gen.terrain.terrain
	var best := INF
	for k in 24:
		var way := Vector2.from_angle(TAU * k / 24.0)
		var land := point
		for r in range(6, int(minf(best, q.radius * 2.5)), 6):
			var at := point + way * r
			var h: float = ground.height(at.x, at.y)
			if h > 0.2:
				land = at
			elif h < -2.5 and ground.island_at(at.x + way.x * 40.0, at.y + way.y * 40.0) in [-1, ground.island_at(point.x, point.y)]:
				best = r
				ship.global_position = Vector3(at.x, ship.global_position.y, at.y)
				p.global_position = Vector3(land.x, ground_y(land) + 0.6, land.y)
				break
	ship.moored = true
	ship.velocity = Vector3.ZERO
	ship.reset_physics_interpolation()


## Puts her off the side of the dock where nobody lies (player.moor_at_dock ties her up on the side she is on).
func berth(ship: Node3D, dock: Node3D) -> void:
	var a: Vector3 = dock.get_meta("from")
	var b: Vector3 = dock.get_meta("to")
	var along := (b - a).normalized()
	var across := along.cross(Vector3.UP).normalized()
	var length := float(Order.ship(ship.ship_class).length)
	var best := b + across * 6.0
	var room := -INF
	for t: float in [1.0, 0.75, 0.5]:
		for side: float in [1.0, -1.0]:
			var at := a.lerp(b, t) + across * side * 6.0
			var free := 60.0 - 40.0 * maxf(ShipGifts._ground_under(_me(), at, along, length) + 1.0, 0.0)
			for o: Node3D in known.get_tree().get_nodes_in_group("hull"):
				if o != ship and (o.global_position - b).dot(across) * side > 0.0:
					free = minf(free, 60.0 + minf(_flat(o.global_position).distance_to(_flat(at)) - o.hit_radius() - length * 0.5, 0.0) * 3.0)
			if free > room + 0.5:
				room = free
				best = at
	ship.global_position = Vector3(best.x, ship.global_position.y, best.z)


# ---------------------------------------------------------------- standing there

## Whoever goes with you now: near you, on their feet. Your crew too, wherever on this island, unless you turned that off.
func company() -> Array:
	var p := _me()
	var whole: bool = known.get_node("/root/Settings").values.get("crew_travel", "on") == "on"
	return known.get_tree().get_nodes_in_group("npc").filter(func(n: Node3D) -> bool:
		if not n.following or n.aboard or n.knocked_out:
			return false
		return n.global_position.distance_to(p.global_position) < WITH_YOU or whole and n.id in p.crew and _place_of(_flat(n.global_position)) == _place_of(_flat(p.global_position)))


func _bring(who: Array, at: Vector3, dock: Node3D = null) -> void:
	var k := 0
	for n: Node3D in who:
		if not is_instance_valid(n) or not n.is_inside_tree():
			continue
		Transit.stop(n)
		k += 1
		if dock:
			var a: Vector3 = dock.get_meta("from")
			n.global_position = at.move_toward(a + Vector3.UP * (at.y - a.y), 1.4 * k)
		else:
			n.global_position = free_near(_flat(at) + Vector2.from_angle(k * 2.4) * (1.3 + 0.25 * k), _flat(at))
		n.velocity = Vector3.ZERO
		n.reset_physics_interpolation()


func _stand(p: Node3D, at: Vector3, face: Vector2) -> void:
	p.global_position = at
	p.velocity = Vector3.ZERO
	var d := face - _flat(at)
	if d.length() > 0.5:
		p._yaw = atan2(-d.x, -d.y)
		p._apply_camera_rotation()
		p._model.rotation.y = p._yaw
	p.reset_physics_interpolation()
	_settle = 30.0


func _arrived() -> void:
	var map := _map()
	if map.visible:
		map.close()
	var gen := _gen()
	if gen and gen.terrain:
		gen.terrain.cover_arrival()
	known._touch()


## Ground height where you arrive (and that piece of ground is there); the hand-made test islands are flat at 0.
func ground_y(at: Vector2) -> float:
	var gen := _gen()
	if gen and gen.terrain and gen.terrain.terrain.island_at(at.x, at.y) != -1:
		gen.terrain.stand_on(at)
		return maxf(gen.terrain.terrain.height(at.x, at.y), 0.0)
	return 0.0


## Free ground nearest to a point, by the world's plan (what stands there may not be built yet), the lie of the land, and what is
## built. y given = that very spot (a dock's planks).
func free_near(at: Vector2, from: Vector2, y := INF) -> Vector3:
	if is_finite(y):
		return Vector3(at.x, y, at.y)
	var gen := _gen()
	if gen == null or gen.terrain == null:
		return Vector3(at.x, 0.6, at.y)
	var ground: RefCounted = gen.terrain.terrain
	var solid := {}
	var key := Vector2i(floori(at.x / gen.PROP_CELL), floori(at.y / gen.PROP_CELL))
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			for p: Dictionary in gen._prop_cells.get(key + Vector2i(dx, dz), []):
				if p.has("pos") and p.type in ["house", "stall", "store", "tower", "landmark", "board", "bench", "tree", "cart", "wall"]:
					TradePosts._mark(solid, p)
	var space := (known.get_viewport() as Viewport).world_3d.direct_space_state
	var out := (at - from).normalized() if at.distance_to(from) > 0.1 else Vector2.RIGHT
	var best := Vector2.INF
	for k in 160:
		var q := at if k == 0 else at + out.rotated(k * 2.4) * (0.35 * sqrt(k) * (1.0 + k / 40.0))
		var h: float = ground.height(q.x, q.y)
		if h < 0.1 or ground.water_at(q.x, q.y) > h - 0.2 or not TradePosts._clear(q, 0.6, solid):
			continue
		if maxf(absf(ground.height(q.x + 0.8, q.y) - h), absf(ground.height(q.x, q.y + 0.8) - h)) > 0.6:
			continue  # (too steep to stand)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(q.x, h + 60.0, q.y), Vector3(q.x, h - 1.0, q.y), 1))
		if not hit.is_empty() and hit.position.y > h + 0.5:
			continue  # (a wall, a roof, a rock)
		best = q
		break
	if not best.is_finite():
		best = at
	ground_y(best)
	return Vector3(best.x, maxf(ground.height(best.x, best.y), 0.0) + 0.6, best.y)


var _settle := 0.0


## Once what stands there is really built: if you are in a thing after all (a rock, a tree the plan doesn't know), one step aside.
func settle(delta: float) -> void:
	if _settle <= 0.0:
		return
	_settle -= delta
	var p := _me()
	var gen := _gen()
	if p == null or gen == null or p._boat != null or p.velocity.length() > 6.0 and _settle < 28.0:
		_settle = 0.0
		return
	if not gen.ground_ready(p.global_position.x, p.global_position.z):
		return
	_settle = 0.0
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.3
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = shape
	ask.transform = Transform3D(Basis.IDENTITY, p.global_position + Vector3.UP * 1.1)
	ask.collision_mask = 1
	if (known.get_viewport() as Viewport).world_3d.direct_space_state.intersect_shape(ask, 1).is_empty():
		return
	var at: Vector3 = gen._free_spot(_flat(p.global_position))
	if at.is_finite():
		p.global_position = at
		p.reset_physics_interpolation()
