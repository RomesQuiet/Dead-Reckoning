extends RefCounted
## A captain's nature, seen from the water (2026-12-26, developer: "boats' personalities too"): how near they come, how they
## shoot, when they have had enough, and what they shout across. Numbers and lines: data/ship_tempers.json. Static.

const Data := preload("res://src/sim/data.gd")
const Speech := preload("res://src/view/speech.gd")
const HEAR := 170.0  ## metres a shout carries

static var _all := {}


static func all() -> Dictionary:
	if _all.is_empty():
		_all = Data.load_json("res://data/ship_tempers.json")
	return _all


static func of(ship: Node) -> String:
	if ship.is_in_group("order_ship"):
		return "marine" if ship.entry.kind == "marine" else str(ship.entry.get("nature", "greedy"))
	if ship.is_in_group("navy_patrol"):
		return "marine"
	return "cruel" if ship.is_in_group("pirate_ship") else "merchant"


static func get_(ship: Node, what: String, other: Variant = 1.0) -> Variant:
	return all().get(of(ship), {}).get(what, other)


## Shouted across the water, if you are near enough to hear it: not the same kind of thing again within `gap` seconds.
static func shout(ship: Node3D, what: String, gap := 12.0) -> bool:
	var lines: Array = all().get(of(ship), {}).get("lines", {}).get(what, [])
	var p := ship.get_tree().get_first_node_in_group("player") as Node3D
	if lines.is_empty() or p == null or p.global_position.distance_to(ship.global_position) > HEAR:
		return false
	var now := Time.get_ticks_msec() / 1000.0
	if now < float(ship.get_meta("said_" + what, -INF)) + gap or now < float(ship.get_meta("said", -INF)) + 2.5:
		return false
	ship.set_meta("said_" + what, now)
	ship.set_meta("said", now)
	ship.set_meta("nature_known", true)  # (you have heard what kind of captain that is)
	var n := int(ship.get_meta("line", posmod(hash(str(ship.name)), 7)))
	ship.set_meta("line", n + 1)
	Speech.over(ship, str(lines[n % lines.size()]), float(ship.hit_radius()) * 0.6 + 4.0, 4.5)
	return true
