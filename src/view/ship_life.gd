extends Node
## Who is on each boat (developer, 2026-12-10: "the living simulation must be included in the sea"). Every ship near
## you carries real people from her home port (the population: names, traits, families, memories), each at a job:
## helm, lookout, mending, resting, talking, walking the deck; at night half of them sleep. They are the same people
## every time you meet her, and the ones who fight when someone boards. Pirates also board traders near you: the two
## crews fight on deck. Node "Generated/ShipLife".

const ShipModel := preload("res://src/view/ship_model.gd")
const Transit := preload("res://src/view/transit.gd")
const NEAR := 130.0  ## ships this close have their people on deck
const GONE := 170.0
const SHIPS := 6  ## ships crewed at once (the nearest)
const MOST := 14  ## people on one deck
const ALL := 40  ## ...and on all of them together (each is a full person: the frame rate pays for more)
const RAID_REACH := 45.0  ## a pirate this close to a trader boards her
const WARP := 5.0  ## m/s: two ships pulled together by their lines
const WARRIORS := 8  ## of each, when two fighting ships board each other (each is a full person: the frame rate pays)
const DECK_PACE := 2.3  ## m/s: somebody going to another post
const AT_GUNS := 7.0  ## seconds they stay at the guns after a broadside
## u (0 bow .. 1 stern), x (share of the half beam), what they do
const POSTS := [
	[0.84, 0.0, "helm"], [0.14, 0.0, "lookout"], [0.55, 0.55, "mend"], [0.62, -0.55, "sit"],
	[0.40, 0.2, "talk"], [0.45, -0.25, "walk"], [0.40, -0.2, "talk"], [0.72, 0.5, "mend"],
	[0.28, -0.55, "sit"], [0.22, 0.4, "mend"], [0.70, -0.4, "walk"], [0.33, 0.55, "lookout"], [0.78, 0.45, "sit"], [0.5, 0.0, "walk"],
]
const POSE := {"helm": "helm", "lookout": "idle_foldarms", "mend": "fixing_kneeling", "sit": "sit_ground_idle",
	"talk": "talk_1", "walk": "Unarmed_Idle", "sleep": "sleeping", "gun": "fixing_kneeling"}
const LINES := {
	"helm": ["Steady as she goes.", "Wind's shifting.", "Keep her off the shallows."],
	"lookout": ["Sail ho... no, a gull.", "All clear ahead.", "Land's out there somewhere."],
	"mend": ["This line's near worn through.", "Hand me the twine.", "She leaks like a basket."],
	"sit": ["My feet are done for.", "When do we eat?", "Another week of salt pork."],
	"talk": ["...and then the whole barrel went over.", "You owe me from last port.", "I'll see my family at month's end."],
	"walk": ["Make way.", "Deck's slick, mind it.", "Where did I leave that bucket?"],
}

var crews: Dictionary = {}  ## ship -> [{"npc", "post"}]
var _joining: Dictionary = {}  ## ship -> {"rows", "next", "k", "count"}: people still coming on deck, one a step (a whole crew at once was a 20 ms hitch)
var raid: Dictionary = {}  ## pirates boarding a trader: {"pirate", "prey", "t"}
var _look := 0.0
var _talk := 4.0
var _age := 0.0


func _gen() -> Node:
	return get_parent()


func _physics_process(delta: float) -> void:
	_age += delta
	_look -= delta
	if _look <= 0.0:
		_look = 0.5
		_muster()
		_watch()
		_strays()
		_raid_tick()
	if not _joining.is_empty() and not _gen().population.Busy:  # (their row waits for the tick)
		var s: Variant = _joining.keys()[0]
		if is_instance_valid(s) and not s.is_queued_for_deletion():
			_join_one(s)
		else:
			_joining.erase(s)
	_carry()
	if not raid.is_empty() and is_instance_valid(raid.prey):
		var moved: Transform3D = raid.prey.global_transform * (raid.was as Transform3D).affine_inverse()
		raid.was = raid.prey.global_transform
		Naval.carry(moved, [raid.deck] + raid.raiders + raid.defenders)
		if is_instance_valid(raid.pirate):
			raid.off = (raid.off as Vector3).move_toward(raid.close, WARP * delta)  # (hauled in on the lines, hand over hand)
			raid.pirate.global_position = raid.prey.global_transform * (raid.off as Vector3)
	_talk -= delta
	if _talk <= 0.0:
		_talk = 5.0 + fposmod(_age * 3.7, 4.0)
		_chatter()


## Crew the ships near you; send home those of ships now far (or gone).
func _muster() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var at: Vector3 = player.global_position
	for ship: Variant in crews.keys():
		if not is_instance_valid(ship) or ship.is_queued_for_deletion() or ship.global_position.distance_to(at) > GONE:
			if raid.get("pirate") != ship and raid.get("prey") != ship:
				_send_home(ship)
	var near: Array = get_tree().get_nodes_in_group("boardable").filter(func(s: Node3D) -> bool:
		return s.global_position.distance_to(at) < NEAR)
	near.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
	for ship: Node3D in near:
		if crews.size() >= SHIPS:
			break
		if not crews.has(ship) and not Naval.boarding(ship):
			_crew(ship, false)
	for ship: Variant in crews.keys():  # nobody left standing: she is anyone's
		if is_instance_valid(ship) and not _joining.has(ship) and not Naval.boarding(ship) and not crews[ship].is_empty() and crews[ship].all(func(c: Dictionary) -> bool: return is_instance_valid(c.npc) and c.npc.dead):
			Naval.crewless(ship)


## The crews don't run their own physics (the ship carries them), so what depends on how near you are is asked here:
## whose name you can read, whose body is worth drawing and moving.
func _watch() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	for ship: Variant in crews:
		for c: Dictionary in crews[ship]:
			var npc: Node3D = c.npc if is_instance_valid(c.npc) else null
			if npc == null or npc._label == null:
				continue
			var d: float = npc.global_position.distance_to(player.global_position)
			npc._label.visible = npc._label_shows(d)
			if npc._rig:
				npc._rig.shadows(d < 25.0)


## Put her people aboard: all now (tests, a boarding that comes before the muster), or one a step.
func _crew(ship: Node3D, at_once := true) -> void:
	var gen := _gen()
	if gen.population == null or gen.population.Busy:
		return
	var taken := 0
	for other: Variant in crews:
		taken += crews[other].size()
	for other: Variant in _joining:  # (and those still on their way up)
		taken += int(_joining[other].count) - int(_joining[other].k)
	# the people you see are her real crew (ADR-005: small pirates 5-10, Marine lieutenant 20, ...), as many as fit on show;
	# traders and fishers have the few their data gives. (Only up to `fighters_max` of them fight you at once.)
	var real: int = int(ship.entry.get("members", ship.entry.get("crew", ship._cls.crew))) if "entry" in ship else 0
	var count := clampi(maxi(int(ship.crew_size()), real), 1, MOST)
	count = clampi(mini(count, ALL - taken), 1, MOST)
	var rows: Array = [] if ship.is_in_group("order_ship") else Array(gen.population.Pick(ship.crew_home(), count * 2, hash([ship.name, "crew"])))  # (the same every time; pirates and Marines have people of their own)
	crews[ship] = []
	_joining[ship] = {"rows": rows, "next": 0, "k": 0, "count": count}
	if at_once:
		_all_aboard(ship)


## Whoever is still on their way comes up now.
func _all_aboard(ship: Node3D) -> void:
	while _joining.has(ship):
		_join_one(ship)


## The next one of her crew, at the next post.
func _join_one(ship: Node3D) -> void:
	var gen := _gen()
	var j: Dictionary = _joining[ship]
	var rows: Array = j.rows
	var k: int = j.k
	var npc: Node3D = null
	while npc == null and int(j.next) < rows.size():
		var row: int = rows[j.next]
		j.next += 1
		if not gen._bg.has(row):  # not someone already walking about ashore
			npc = gen._spawn(row, _spot(ship, POSTS[k]).origin)
	if npc == null:
		npc = Naval.crewman(ship, k, _spot(ship, POSTS[k]).origin)  # one of that crew's own, or an outsider signed on for the voyage
		if ship.is_in_group("order_ship"):
			ship.arm_fighter(npc, k)
	npc.set_meta("on_ship", true)
	npc.set_physics_process(false)  # the ship carries them
	if ship.is_in_group("order_ship"):
		npc.learn("marine" if ship.entry.kind == "marine" else "pirate")  # you see whose deck they work
	else:
		npc.learn("sailor")
	crews[ship].append({"npc": npc, "post": k})
	j.k = k + 1
	if k + 1 >= int(j.count):
		_joining.erase(ship)


## Everyone stays where their ship takes them.
func _carry() -> void:
	var clock := get_node_or_null("/root/World")
	var hour: float = clock.clock.hour() if clock else 12.0
	var night := hour >= 22.0 or hour < 6.0
	for ship: Variant in crews:
		if not is_instance_valid(ship):
			continue
		for c: Dictionary in crews[ship]:
			var npc: Node3D = c.npc if is_instance_valid(c.npc) else null
			if npc == null or Transit.moving(npc):
				continue
			var post: Array = POSTS[c.post]
			if npc.dead:  # they lie where they fell
				if not c.has("at"):
					c.at = ship.global_transform.affine_inverse() * npc.global_position
				if npc.has_meta("aloft"):  # (off the mast: he falls, as everything does)
					c.drop = float(c.get("drop", 0.0)) + 9.8 * get_physics_process_delta_time()
					var foot: Vector3 = npc.get_meta("aloft")[1]
					c.at = Vector3(foot.x, maxf((c.at as Vector3).y - float(c.drop) * get_physics_process_delta_time(), foot.y), foot.z)
					if c.at.y <= foot.y:
						npc.remove_meta("aloft")
				npc.global_position = ship.global_transform * (c.at as Vector3)
				continue
			var does: String = post[2]
			if npc.given_up:
				does = "talk"
			elif night and c.post % 2 == 1:
				does = "sleep"
			if c.has("gun"):  # called to the guns (to_the_guns)
				if _age > float(c.gun[2]) or npc.given_up:
					c.erase("gun")
				else:
					post = [c.gun[0], c.gun[1], "gun"]
					does = "gun"
			if c.post == 1 and not npc.given_up and aloft(ship, c, npc, night or c.has("gun") or fighting(ship)):
				continue  # (the lookout is up the mast)
			var spot := _spot(ship, post)
			if does == "walk":  # fore and aft along the deck
				var there := _spot(ship, [0.45 + sin(_age * 0.12) * 0.28, post[1], does])
				var way: Vector3 = there.origin - spot.origin
				spot.origin = there.origin
				spot.basis = Basis.looking_at((-ship.global_basis.z) * signf(cos(_age * 0.12)), Vector3.UP) if way.length() > 0.0 else spot.basis
			var here: Vector3 = ship.global_transform.affine_inverse() * spot.origin
			var goes := false
			if c.has("on") and (c.on as Vector3).distance_to(here) > 0.05 and DisplayServer.get_name() != "headless":  # another post: they walk there
				here = (c.on as Vector3).move_toward(here, DECK_PACE * get_physics_process_delta_time())
				spot.origin = ship.global_transform * here
				goes = true
			c.on = here
			npc.global_position = spot.origin
			var face := -spot.basis.z
			if does == "gun":
				face = ship.global_basis.x * signf(float(post[1]))
			if does == "talk" or does == "mend":
				face = ship.global_basis.x * (-signf(float(post[1])))
			npc.global_rotation.y = atan2(-face.x, -face.z)
			var rig: Variant = npc.get("_rig")
			if rig:
				var on_her: Vector3 = ship.global_transform.affine_inverse() * spot.origin  # (what they really do on her deck, not a guess)
				var was: Vector3 = c.get("was", on_her)
				c.was = on_her
				var real: Vector3 = ship.global_basis * ((on_her - was) / maxf(get_physics_process_delta_time(), 0.001))
				real.y = 0.0
				if goes and real.length() > 0.25:
					npc.global_rotation.y = atan2(-real.x, -real.z)
				rig.move(real.limit_length(3.0) if (does == "walk" or goes) and real.length() > 0.25 else Vector3.ZERO, npc.global_rotation.y)
				rig.loop(POSE[does])


# ---------------------------------------------------------------- guns, the masthead

## How many of her guns have somebody at them: one on his feet for each, and not the one at the wheel. Ships whose people are not to be
## seen (too far off) have their real crew. More men aboard than are shown: as great a part of them as of those you see.
func hands_for_guns(ship: Node3D) -> int:
	if not crews.has(ship) or _joining.has(ship):
		return 99
	var list: Array = crews[ship]
	var up := list.filter(func(c: Dictionary) -> bool: return is_instance_valid(c.npc) and not c.npc.out_of_it() and c.post != 0).size()
	var real := int(ship.entry.get("members", ship.entry.get("crew", 0))) if "entry" in ship else list.size()
	if real <= list.size() + 1:
		return up
	return int(real * float(up) / maxf(list.size() - 1, 1.0))


## Some of those on deck go to the side that will fire.
func to_the_guns(ship: Node3D, at: Vector3, count: int) -> void:
	if not crews.has(ship):
		return
	var side := 1.0 if ship.global_basis.x.dot(at - ship.global_position) > 0.0 else -1.0
	var k := 0
	for c: Dictionary in crews[ship]:
		if k >= mini(count, 4):
			return
		if is_instance_valid(c.npc) and not c.npc.out_of_it() and not int(c.post) in [0, 1]:
			c.gun = [0.36 + 0.1 * k, side * 0.72, _age + AT_GUNS]
			k += 1


## Her lookout belongs at the masthead (law 6: you can climb one, so can they): up by day, hand over hand, down when it gets dark or hot.
## True while he is on the mast.
func aloft(ship: Node3D, c: Dictionary, npc: Node3D, down: bool) -> bool:
	var m := ShipModel.model_of(ship)
	var masts: Array = m.get_meta("masts", []) if m else []
	if masts.is_empty() or float(m.get_meta("length")) < 16.0:
		return false
	var mast: Array = masts[0]
	for o: Array in masts:
		mast = o if float(o[1]) > float(mast[1]) else mast
	var top := float(mast[1]) * 0.72
	var high: float = c.get("high", top if DisplayServer.get_name() != "headless" and not c.has("on") else 0.0)  # (up there already when you first see her)
	if down and high <= 0.0:
		return false
	high = move_toward(high, 0.0 if down else top, 1.5 * get_physics_process_delta_time())
	c.high = high
	if high <= 0.0:
		npc.remove_meta("aloft")
		c.on = ship.global_transform.affine_inverse() * (m.global_transform * ((mast[0] as Vector3) + Vector3(0, 0.05, 0.5)))  # (off the mast, and back to the deck on foot)
		return false
	npc.global_position = m.global_transform * ((mast[0] as Vector3) + Vector3(0.0, high, 0.4))
	npc.set_meta("aloft", [ship, ship.global_transform.affine_inverse() * (m.global_transform * ((mast[0] as Vector3) + Vector3(0, 0.05, 0.5)))])  # (whoever sends them anywhere: down the mast first, transit.gd)
	var face := ship.global_basis.z * (1.0 if high < top else -1.0)
	npc.global_rotation.y = atan2(-face.x, -face.z) + (sin(_age * 0.21) * 1.1 if high >= top else PI)
	var rig: Variant = npc.get("_rig")
	if rig:
		rig.move(Vector3.ZERO, npc.global_rotation.y)
		rig.loop("climb_wall" if high < top and not down or down else "idle_rail")
	return true


static func fighting(ship: Node3D) -> bool:
	return ship.has_method("engaged") and ship.engaged() or ship.get("_foe") != null and is_instance_valid(ship.get("_foe"))


## Where a post is in the world right now (on the deck of the model as the sea moves it).
func _spot(ship: Node3D, post: Array) -> Transform3D:
	var model := ship.get_node_or_null("Model") as Node3D
	if model == null:
		model = ship.get_node_or_null("Hull0/Model") as Node3D
	var u := float(post[0])
	var forward := Basis.looking_at(-Vector3(ship.global_basis.z.x, 0.0, ship.global_basis.z.z).normalized(), Vector3.UP)
	if model and model.has_meta("kind"):
		var c: Dictionary = ShipModel.CLASSES[model.get_meta("kind")]
		var length: float = model.get_meta("length")
		var x := float(post[1]) * length * float(c.beam) * 0.5 * ShipModel._plan(u) * 0.75
		return Transform3D(forward, model.global_transform * Vector3(x, ShipModel._deck(c, length, u) + 0.05, (u - 0.5) * length))
	var r: float = ship.hit_radius()
	return Transform3D(forward, ship.global_transform * Vector3(float(post[1]) * r * 0.2, 0.4, (u - 0.5) * r))


## How many lie dead on her deck.
func fallen(ship: Node3D) -> int:
	return crews.get(ship, []).filter(func(c: Dictionary) -> bool: return is_instance_valid(c.npc) and c.npc.dead).size()


## Somebody dead lies on her where they fell.
func lay(ship: Node3D, n: Node3D) -> void:
	if not crews.has(ship):
		crews[ship] = []
	crews[ship].append({"npc": n, "post": 0, "at": ship.global_transform.affine_inverse() * n.global_position})


## Grape shot over her deck: whoever stands within three metres of where it swept is hurt, at most two of them. How many it hit.
func grape(ship: Node3D, at: Vector3, by_player: bool) -> int:
	if not crews.has(ship):
		return 0
	var here: Array = crews[ship].filter(func(c: Dictionary) -> bool: return is_instance_valid(c.npc) and not c.npc.knocked_out)
	here.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.npc.global_position.distance_squared_to(at) < b.npc.global_position.distance_squared_to(at))
	var got := 0
	for c: Dictionary in here.slice(0, 2):
		if c.npc.global_position.distance_to(at) > 3.0 + ship.hit_radius() * 0.35:
			break
		if ship.is_in_group("order_ship") and not c.npc.has_meta("crew_counted") and not c.npc.has_meta("captain_of") and not c.npc.has_meta("officer_of"):
			c.npc.set_meta("pirate_of" if ship.entry.kind == "pirate" else "soldier_of", int(ship.entry.id))
		c.npc.take_hit(int(c.npc.health.maximum * randf_range(0.35, 1.1)), at, 2.0, "player" if by_player else "cannon", true)
		got += 1
	return got


## Her people, handed over to whoever is boarding her (they fight on their own legs from here).
func release(ship: Node3D, most: int = MOST) -> Array:
	if not crews.has(ship):
		_crew(ship)
	_all_aboard(ship)
	var out: Array = []
	var fallen: Array = []
	for c: Dictionary in crews.get(ship, []):
		if not is_instance_valid(c.npc):
			continue
		if c.npc.knocked_out:
			fallen.append(c)  # (they lie where they fell, and she carries them)
		elif out.size() >= most:
			go_below(c.npc, ship)  # the rest get below
		else:
			c.npc.remove_meta("on_ship")
			c.npc.set_physics_process(true)
			out.append(c.npc)
	if fallen.is_empty():
		crews.erase(ship)
	else:
		crews[ship] = fallen
	return out


## After a fight on her deck: whoever is alive goes back to their post, the fallen lie where they are. Nobody vanishes, and
## those who are down stay down when you come again. yielded = they gave the ship up.
func back_aboard(ship: Node3D, people: Array, yielded := false) -> void:
	var list: Array = crews.get(ship, [])
	var taken: Array = list.map(func(c: Dictionary) -> int: return int(c.post))
	for n: Node3D in people:
		var post := 0
		while post in taken and post < POSTS.size() - 1:
			post += 1
		taken.append(post)
		n.remove_meta("deckhand")
		Transit.stop(n)  # (first: it gives them their own legs back, and here the ship carries them)
		n.foe = null
		n.velocity = Vector3.ZERO
		n.set_physics_process(false)
		n.set_meta("on_ship", true)
		if n.action in ["attack_player", "fight_foe", "block", "warn"]:
			n._set_action("idle")
		if not n.knocked_out:
			n.given_up = yielded
			n._model.position.y = 0.0
		var c := {"npc": n, "post": post, "high": 0.0}
		if n.knocked_out:
			c.at = ship.global_transform.affine_inverse() * n.global_position
		elif Transit.shown():  # back to their post on their own legs: over the rails if they were on another deck
			var spot := _spot(ship, POSTS[post]).origin
			var way: Array = [Transit.leg(spot, "walk", ship)]
			if Vector2(n.global_position.x - spot.x, n.global_position.z - spot.z).length() > float(ship.hit_radius()) * 0.9:
				var side := 1.0 if ship.global_basis.x.dot(n.global_position - ship.global_position) > 0.0 else -1.0
				way.push_front(Transit.leg(ShipModel.on_deck(ship, side * 0.95, float(POSTS[post][0])), "jump", ship))
			Transit.go(n, way, 0.25 * (list.size() % 6))
		list.append(c)
	if not list.is_empty():
		crews[ship] = list


const Mercy := preload("res://src/sim/mercy.gd")


## Everybody on her, standing or not, for whoever takes her over.
func everybody(ship: Node3D) -> Array:
	_all_aboard(ship)
	var out := aboard(ship)
	crews.erase(ship)
	return out


## Who is aboard her, for you to see.
func aboard(ship: Node3D) -> Array:
	return crews.get(ship, []).filter(func(c: Dictionary) -> bool: return is_instance_valid(c.npc)).map(func(c: Dictionary) -> Node: return c.npc)


func _send_home(ship: Variant) -> void:
	for c: Dictionary in crews.get(ship, []):
		if is_instance_valid(c.npc):
			send(c.npc)
	crews.erase(ship)
	_joining.erase(ship)


## Down through the hatch, and only then off the deck (ADR-023: they vanished where they stood). At once where nobody could see it.
## Where people go down into her and come up.
func hatch(ship: Node3D) -> Vector3:
	var m := ShipModel.model_of(ship)
	if m and not (m.get_meta("solids", []) as Array).is_empty():
		var h: Vector4 = m.get_meta("solids")[0]
		return m.to_global(Vector3(h.x, h.y, h.z))
	return ShipModel.on_deck(ship, 0.0, 0.52)


func go_below(npc: Node3D, ship: Node3D) -> void:
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if not Transit.shown() or p == null or p.global_position.distance_to(npc.global_position) > 95.0:
		send(npc)
		return
	var down := hatch(ship)
	Transit.go(npc, [Transit.leg(down, "run", ship), Transit.leg(down + Vector3.DOWN * 2.1, "climb", ship)], 0.0, func() -> void:
		if is_instance_valid(npc):
			send(npc, true))


## One of hers goes over to a ship they have taken: who can stand, and isn't at the wheel. null = nobody.
func lend(ship: Node3D) -> Node3D:
	if not crews.has(ship) or _joining.has(ship):
		return null
	for c: Dictionary in crews[ship].duplicate():
		if is_instance_valid(c.npc) and not c.npc.knocked_out and int(c.post) != 0 and not Transit.moving(c.npc):
			crews[ship].erase(c)
			return c.npc
	return null


## No ship under them any more: in the water, on their own. They swim for land (character.gd); the crowd's people are taken in by the streets
## again, a ship's hand goes back into the books they live in once you have lost sight of them (_strays).
func adrift(npc: Node3D) -> void:
	Transit.stop(npc)
	for m: String in ["on_ship", "deckhand", "struck_first"]:
		npc.remove_meta(m)
	npc.foe = null
	npc.hunts = false
	npc.given_up = false
	if npc.get_meta("row", -1) >= 0:
		npc.faction = ""
		for m: String in ["captain_of", "mate_of", "pirate_of", "soldier_of", "officer_of", "captain"]:
			npc.remove_meta(m)
	npc._set_action("idle")
	npc.set_physics_process(true)


const LOST_SIGHT := 180.0


func _strays() -> void:
	var me := get_tree().get_first_node_in_group("player") as Node3D
	for n: Node3D in get_tree().get_nodes_in_group("ships_hand"):
		if n.has_meta("on_ship") or n.has_meta("deckhand") or n.dead or n.bound or n.following or n.aboard or n.has_meta("jailed") or n.has_meta("led") or n.has_meta("sails") or Transit.moving(n) or n.is_queued_for_deletion():
			continue
		if me and n.global_position.distance_to(me.global_position) > LOST_SIGHT and not preload("res://src/view/sight.gd").watched(n, n.global_position, 2.0, 400.0):
			n.queue_free()


## Off the deck and back into the population (or into the count of their crew). Where you could see it an outsider doesn't vanish: below =
## they have gone down the hatch.
func send(npc: Node, below := false) -> void:
	var gen := _gen()
	var row: int = npc.get_meta("row", -1)
	var me := get_tree().get_first_node_in_group("player") as Node3D
	if row < 0 and not below and not npc.dead and Transit.shown() and me and npc.global_position.distance_to(me.global_position) < LOST_SIGHT:
		adrift(npc)
		return
	if npc.dead:  # (she is gone, or sails home with them: buried at sea)
		get_node("/root/Errands").bodies.the_sea_has(npc)
		return
	npc.remove_meta("on_ship")
	npc.given_up = false
	for m: String in ["captain_of", "mate_of", "pirate_of", "soldier_of", "officer_of", "captain", "deckhand"]:
		npc.remove_meta(m)
	if row >= 0 and gen._bg.get(row) == npc and not gen.population.Busy:
		npc.faction = ""
		gen._despawn(row)
	elif row < 0:
		npc.queue_free()
	else:  # (the population is busy: the ordinary streaming takes them in a moment)
		npc.set_physics_process(true)


func _chatter() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	for ship: Variant in crews:  # a trader sailing by has a word for you
		if is_instance_valid(ship) and ship.is_in_group("merchant_ship") and player.get("_boat") and ship.global_position.distance_to(player.global_position) < 70.0 \
				and not (ship.has_method("surrendered") and ship.surrendered()) and preload("res://src/view/ship_temper.gd").shout(ship, "pass", 180.0):
			return
	for ship: Variant in crews:
		if not is_instance_valid(ship) or ship.global_position.distance_to(player.global_position) > 60.0:
			continue
		var people: Array = crews[ship].filter(func(c: Dictionary) -> bool: return is_instance_valid(c.npc) and not c.npc.out_of_it())
		if people.is_empty():
			continue
		var c: Dictionary = people[int(_age) % people.size()]
		var lines: Array = LINES[POSTS[c.post][2]]
		c.npc.say_line(tr(lines[int(_age * 7.0) % lines.size()]))
		return


# ---------------------------------------------------------------- pirates board traders

func _raid_tick() -> void:
	if raid.is_empty():
		for pirate: Variant in crews.keys():
			if not _is_pirate(pirate) or (pirate.has_method("engaged") and pirate.engaged()):
				continue  # (one coming for you has other things to do)
			for prey: Variant in crews.keys():
				if prey != pirate and is_instance_valid(prey) and prey.is_in_group("merchant_ship") \
						and pirate.global_position.distance_to(prey.global_position) < RAID_REACH:
					start_raid(pirate, prey)
					return
		for ship: Variant in crews.keys():  # Marines and pirates: whoever has the other crippled under his lee goes over the rail
			if not is_instance_valid(ship) or not ship.is_in_group("order_ship") or not boards(ship):
				continue
			var prey: Variant = ship._foe
			if is_instance_valid(prey) and crews.has(prey) and not _joining.has(prey) and not _joining.has(ship) and ship.global_position.distance_to(prey.global_position) < RAID_REACH:
				start_raid(ship, prey)
				return
		return
	var pirate: Variant = raid.pirate
	var prey: Variant = raid.prey
	raid.t += 0.5
	var up := func(n: Variant) -> bool: return is_instance_valid(n) and not n.out_of_it()
	for them: Array in [[raid.raiders, "crew"], [raid.defenders, "crew"]]:  # too many of them down: the rest strike
		var still: Array = them[0].filter(up)
		if Mercy.strikes(still.size(), them[0].size(), false, "crew"):
			still[0].Mortal._say(still[0], "strike")
			for n: Node3D in still:
				n.Mortal.give_up(n, null, true)
	var raiders: Array = raid.raiders.filter(up)
	var defenders: Array = raid.defenders.filter(up)
	if not is_instance_valid(pirate) or not is_instance_valid(prey) or raiders.is_empty() or defenders.is_empty() or raid.t > 60.0:
		_end_raid(not raiders.is_empty() and defenders.is_empty())
		return
	for side: Array in [[raiders, defenders], [defenders, raiders]]:  # each picks the nearest of the other crew
		for n: Node3D in side[0]:
			if not is_instance_valid(n.foe) or n.foe.out_of_it():
				var best: Node3D = side[1][0]
				for other: Node3D in side[1]:
					if n.global_position.distance_to(other.global_position) < n.global_position.distance_to(best.global_position):
						best = other
				n.foe = best


## Does this one mean to board the ship it has shot to a standstill?
static func boards(ship: Node3D) -> bool:
	var f: Variant = ship.get("_foe")
	return is_instance_valid(f) and f.has_method("disabled") and f.disabled() and not ship.disabled() and not ship.engaged()


static func _is_pirate(ship: Variant) -> bool:
	return is_instance_valid(ship) and (ship.is_in_group("pirate_ship") or (ship.is_in_group("order_ship") and ship.entry.kind == "pirate"))


## Grapple: both lie still, the pirates go over the rail, and the two crews fight on the trader's deck.
func start_raid(pirate: Node3D, prey: Node3D) -> void:
	if not raid.is_empty():
		return
	var traders: bool = prey.is_in_group("merchant_ship")
	var raiders := release(pirate, MOST if traders else WARRIORS)
	var defenders := release(prey, MOST if traders else WARRIORS)
	for side: Array in [[pirate, raiders], [prey, defenders]]:  # (who they are in the order's books: whoever falls is one fewer there)
		if side[0].is_in_group("order_ship"):
			for k in side[1].size():
				side[0].arm_fighter(side[1][k], k)
	var off: Vector3 = prey.global_transform.affine_inverse() * pirate.global_position
	var near := (float(pirate.hit_radius()) + float(prey.hit_radius())) * 0.32 + 1.5
	var close := off if Vector2(off.x, off.z).length() <= near else Vector3(signf(off.x) * near if absf(off.x) > 0.5 else near, off.y, clampf(off.z, -4.0, 4.0))
	var wait := minf(off.distance_to(close) / WARP, 7.0)
	prey.set_meta("calm", true)  # both keep sailing: the pirate holds on alongside
	pirate.hold_still(true)
	Naval._walls(prey, false)
	var deck := Naval.make_deck(prey)
	for i in raiders.size() + defenders.size():
		var raider := i < raiders.size()
		var k := i if raider else i - raiders.size()
		var n: Node3D = raiders[k] if raider else defenders[k]
		var to: Vector3 = deck.global_position + prey.global_basis.z * ((1.0 if raider else -1.0) * (2.0 + k / 2)) \
			+ prey.global_basis.x * (0.8 if k % 2 else -0.8) + Vector3.UP * 0.6
		if raider:
			var side := 1.0 if pirate.global_basis.x.dot(prey.global_position - pirate.global_position) > 0.0 else -1.0
			Transit.go(n, [Transit.leg(ShipModel.on_deck(pirate, side * 0.95, 0.35 + 0.1 * (k % 3)), "run", pirate), Transit.leg(to, "jump", prey)], wait + 0.3 + 0.4 * k)
		else:
			Transit.go(n, [Transit.leg(to, "walk", prey)], 0.1 * k)
		n.set_meta("on_ship", true)  # (the sea's, not the island's: streaming leaves them be)
		n._think_left = 0.0
	raid = {"was": prey.global_transform, "off": off, "close": close, "pirate": pirate, "prey": prey, "deck": deck, "raiders": raiders, "defenders": defenders, "t": 0.0}


## Over: the trader is stripped if the pirates won; either way everyone still standing goes back to their own ship.
func _end_raid(taken: bool) -> void:
	var r := raid
	raid = {}
	for n: Variant in r.raiders + r.defenders:
		if is_instance_valid(n):
			Transit.stop(n)
			n.foe = null
	var back := func(list: Array) -> Array: return list.filter(func(n: Variant) -> bool: return is_instance_valid(n))
	if is_instance_valid(r.pirate):
		back_aboard(r.pirate, back.call(r.raiders))
	else:
		for n: Node in back.call(r.raiders):
			send(n)
	if is_instance_valid(r.prey):  # (taken or not they are still on her deck; if she is taken, as people who have given up, or dead)
		back_aboard(r.prey, back.call(r.defenders), taken)
	else:
		for n: Node in back.call(r.defenders):
			send(n)
	if is_instance_valid(r.deck):
		r.deck.queue_free()
	if is_instance_valid(r.pirate):
		r.pirate.hold_still(false)
	if is_instance_valid(r.prey):
		r.prey.remove_meta("calm")
		Naval._walls(r.prey, true)
		r.prey.hold_still(false)
		if taken and "ship" in r.prey:
			var gen := get_tree().get_first_node_in_group("world_gen")
			if gen and gen.get("order") and is_instance_valid(r.pirate) and r.pirate.get("entry") is Dictionary and r.pirate.entry.get("kind") == "pirate":
				gen.order.CargoTaken(int(r.pirate.entry.id), str(r.prey.ship.good), float(r.prey.ship.amount))  # (it is in their hold now)
			r.prey.ship.amount = 0.0
			r.prey.ship.robbed = true
			r.prey._lost_to_owner()
			var won: Node3D = Naval.abandon(r.prey)  # the pirates take her with them
			if won and is_instance_valid(r.pirate):
				won.captured_by(r.pirate)
		elif taken and is_instance_valid(r.pirate) and r.pirate.is_in_group("order_ship"):  # a fighting ship taken by another
			var gen := get_tree().get_first_node_in_group("world_gen")
			var now: float = get_node("/root/World").clock.minutes
			r.pirate._foe = null
			if gen and gen.get("order") and r.prey.is_in_group("order_ship"):
				if r.prey.entry.kind == "pirate":
					gen.crew_beaten(int(r.prey.entry.id), "", true, int(r.pirate.entry.id))
				else:
					gen.order.UnitTaken(int(r.prey.entry.id), int(r.pirate.entry.id), now)
			var won: Node3D = Naval.abandon(r.prey)
			if won:
				won.captured_by(r.pirate)
