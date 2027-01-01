extends RefCounted
## Every deal needs a person (ADR-023, law 0): a board, a yard's sign, a dock's or a house's board take and pay nothing by themselves.
## deal() finds somebody of the place beside you who can do it; if they are further off they are called and walk over; asleep or away:
## nobody, and you are told so. Who it is changes no sum: the books are the island's. Static.

const REACH := 11.0  ## metres: near enough to settle it
const CALL := 160.0  ## who hears that there is business
const BEST := {"board": ["official", "trader", "soldier"], "yard": ["shipwright", "woodcutter", "timber", "smith"], "dock": ["fisher", "trader", "navigator", "sailor"], "house": ["official", "trader"]}
const NEVER := ["thug", "pirate", "brute"]


static func _able(n: Node3D, p: Node3D) -> bool:
	return not n.out_of_it() and not n.aboard and not n.following and not n.id in p.crew and n.is_physics_processing() and n.doing != "sleep" and not n.role in NEVER \
		and not n.has_meta("pirate_of") and not n.has_meta("on_ship") and not n.hunts and not n.action in ["attack_player", "flee", "fight_foe"] and not n.has_meta("jailed")


## The likeliest person for it within `reach` of a place, null = nobody.
static func somebody(p: Node3D, kind: String, at: Vector3, reach: float) -> Node3D:
	var best: Node3D = null
	var least := INF
	for n: Node3D in p.get_tree().get_nodes_in_group("npc"):
		var d := n.global_position.distance_to(at)
		if d > reach or not _able(n, p):
			continue
		var k: int = BEST[kind].find("shipwright" if n.has_meta("shipwright") else n.role)
		if kind == "board" and n.role == "soldier" and n.has_meta("marching"):
			k = -1
		var s := d + (25.0 * k if k >= 0 else 120.0)
		if s < least:
			least = s
			best = n
	return best


static func deal(errands: Node, kind: String, at: Vector3, call: Callable) -> void:
	var p: Node3D = errands._player()
	var here := p.global_position
	if at.is_finite() and at.distance_to(here) > 40.0:
		at = here
	var who := somebody(p, kind, here, REACH)
	if who:
		who.face_towards(here)
		who.attention.look(p, 4.0)
		for r: Variant in [p._rig, who._rig if not who.pastime.seated else null]:
			if r:
				r.gesture("interact")
		call.call()
		return
	errands._box().close()
	who = somebody(p, kind, here, CALL)
	if who == null:
		errands.get_node("/root/SaveGame").say(errands.tr("Nobody is about to do business with. Come back by day, or ask in town."))
		return
	if Time.get_ticks_msec() > int(who.get_meta("called", 0)):
		who.set_meta("called", Time.get_ticks_msec() + 20000)
		who.pastime.stop(who)
		who.set_meta("outing", {"id": "told", "kind": "", "name": "", "x": here.x, "z": here.z, "look": here, "until": float(errands.get_node("/root/World").clock.minutes) + 90.0, "there": true, "told": true, "stay": true})
		who._update_routine()
	errands.get_node("/root/SaveGame").say(errands.tr("%s is coming over. Wait for them here.") % who.display_name)
