extends Node
## Going aboard on their own legs (ADR-023, law 3: hired hands vanished where they stood and were on deck a moment later). Whoever is to
## come aboard one of the ships walks to where she lies, leaps over the rail and goes to their place; whoever leaves her comes over the
## rail and walks on. Child "Gangway" of Errands (`Errands.gangway`). Where nobody looks (headless) it is done at once.

const Transit := preload("res://src/view/transit.gd")
const NEAR := 3.4  ## metres from her rail at which they leap
const GIVE_UP := 240.0  ## seconds after which somebody who can't get there gives it up

var coming := {}  ## person -> {boat, then, fail, since}
var _wait := 0.0


func _ready() -> void:
	name = "Gangway"


## `npc` is to come aboard `boat`: `then` is called when they stand on her deck (they are of the people aboard your ship then),
## `fail` if she is gone or they can't reach her.
func aboard(npc: Node3D, boat: Node3D, then := Callable(), fail := Callable()) -> void:
	if npc == null or boat == null or npc.aboard:
		return
	if not Transit.shown():
		npc.join_crew()
		if then.is_valid():
			then.call()
		return
	coming[npc] = {"boat": boat, "then": then, "fail": fail, "since": 0.0}
	npc.set_meta("boards", true)
	if npc.pastime:
		npc.pastime.stop(npc)
	npc._leap_up()
	_step(npc, 0.0)


func is_coming(npc: Variant) -> bool:
	return coming.has(npc)


## On and off the dock by its foot: whoever isn't on the planks and has to get there goes to where they begin first, and the other way round
## (straight for the ship they waded along beside the dock, under its planks).
static func by_the_foot(n: Node3D, to: Vector3, boat: Node3D) -> Vector3:
	var dock: Node3D = boat._dock_beside() if boat and boat.moored else null
	var gen := n.get_tree().get_first_node_in_group("world_gen")
	if dock == null or n.swimming or gen == null or gen.get("terrain") == null:
		return to
	var ends: Array = [dock.get_meta("from"), dock.get_meta("to")]
	var ground: RefCounted = gen.terrain.terrain
	if ground.height(ends[0].x, ends[0].z) < ground.height(ends[1].x, ends[1].z):
		ends.reverse()
	var a := Vector2(ends[0].x, ends[0].z)
	var b := Vector2(ends[1].x, ends[1].z)
	var wide := float(dock.get_meta("width")) * 0.5 + 0.4
	var off := func(p: Vector3) -> float: return Vector2(p.x, p.z).distance_to(Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), a, b)) - wide  # (metres beside the planks)
	var up: bool = off.call(n.global_position) > 0.0 and off.call(to) < 3.0
	var down: bool = off.call(n.global_position) <= 0.0 and off.call(to) > 6.0
	return ends[0] if (up or down) and Vector2(n.global_position.x, n.global_position.z).distance_to(a) > 1.6 else to


## How many of yours are on their way to this ship.
func coming_to(boat: Node3D) -> int:
	return coming.values().filter(func(c: Dictionary) -> bool: return is_same(c.boat, boat)).size()


func forget(npc: Variant) -> void:
	coming.erase(npc)
	if is_instance_valid(npc):
		for key: String in ["boards", "order_at", "order_run"]:
			npc.remove_meta(key)


func _process(delta: float) -> void:
	if coming.is_empty():
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.2
	for npc: Variant in coming.keys():
		if not is_instance_valid(npc):
			coming.erase(npc)
		else:
			_step(npc, 0.2)


func _step(npc: Node3D, seconds: float) -> void:
	var c: Dictionary = coming[npc]
	var boat: Variant = c.boat
	c.since += seconds
	if not is_instance_valid(boat) or boat.sinking >= 0.0 or npc.knocked_out or c.since > GIVE_UP or boat.global_position.distance_to(npc.global_position) > 900.0:
		forget(npc)
		if c.fail.is_valid():
			c.fail.call()
		return
	if Transit.moving(npc):
		return
	var on_her: Vector3 = boat.deck.global_transform.affine_inverse() * npc.global_position
	var planks: Vector3 = boat.deck.clamp_to_deck(on_her)
	var off := Vector2(on_her.x - planks.x, on_her.z - planks.z).length()
	if off < NEAR and on_her.y > planks.y - 2.6 or npc.swimming and off < 7.0:
		var way: Array = []
		if npc.swimming:
			var side: Vector3 = boat.deck.to_global(planks + Vector3(signf(on_her.x) * 0.9, 0.0, 0.0))
			way.append(Transit.leg(Vector3(side.x, npc.global_position.y, side.z), "swim", boat))
		way.append(Transit.leg(boat.deck.to_global(planks), "climb" if npc.swimming else "jump", boat))
		npc.remove_meta("order_at")
		Transit.go(npc, way, 0.0, func() -> void:
			if is_instance_valid(npc) and coming.has(npc):
				forget(npc)
				_there(npc, boat, c.then, c.get("guest", false)))
		return
	var to: Vector3 = boat.foot(on_her.z)
	npc.set_meta("order_at", to)
	npc.set_meta("order_run", off > 14.0)


func _there(npc: Node3D, boat: Variant, then: Callable, guest := false) -> void:
	if not is_instance_valid(boat):
		return
	if boat.ferry != "" and not npc.has_meta("sails") or guest:  # (carried like you are: she isn't yours)
		npc.set_meta("on_ship", true)
		npc.set_physics_process(false)
		boat.souls.append([npc, boat.to_deck(npc.global_position)])
	else:
		stand(npc, boat)
	if then.is_valid():
		then.call()


## They stand on her deck where they are now, one of those aboard: no blinking, they walk to their place from there.
func stand(npc: Node3D, boat: Node3D) -> void:
	npc.set_meta("deck_at", boat.to_deck(npc.global_position))
	npc.join_crew()
	var mates: Node = get_parent().mates
	if mates.at(boat):
		mates.muster_now()


## Off her: from where they stand, over the rail and ashore. `k` = the how manieth.
func ashore(npc: Node3D, boat: Node3D, k := 0, then := Callable()) -> void:
	var at := npc.global_position
	npc._set_aboard(false)
	npc.global_position = at
	npc.reset_physics_interpolation()
	Transit.go(npc, boat.way_off(at, null, k), 0.35 * k, then)
