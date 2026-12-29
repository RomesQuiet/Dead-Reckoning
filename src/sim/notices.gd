extends RefCounted
## What hangs on the notice boards (ADR-020, developer, 2026-12-29: "dynamic... they come while the world is simulated, and
## go if someone completes them; someone is not just the player"). A notice grows out of something true on that island (a
## good that runs short, a cargo on the quay, a lost purse, somebody who wants to leave, a bully, mail), its pay is laid
## aside when it goes up, and somebody takes it: you, or one of the people. Pure rules; the doing is src/view/notice_life.gd.
## A notice: {id, kind, board: its island, text, target_name, pay (coins laid aside), hours, posted, until, by: who pays
## ("" = the island), state: open / taken / done / gone, taker, taker_name, due, closed} + what its kind needs.

const Market := preload("res://src/sim/market.gd")
const KINDS := ["wanted", "bully", "mail", "parcel", "supply", "haul", "lost", "passage"]
const SHOWN := 1200.0  ## minutes a finished one still hangs there, struck through
const WAITS := 120.0  ## minutes a new one hangs before anybody else takes it
## chance an hour that somebody takes it up
const TAKES := {"bully": 0.05, "mail": 0.09, "parcel": 0.12, "supply": 0.08, "haul": 0.35, "lost": 0.10, "passage": 0.07}
const LASTS := {"bully": 96.0, "mail": 48.0, "parcel": 36.0, "supply": 96.0, "haul": 10.0, "lost": 96.0, "passage": 96.0}  ## hours it hangs


## How many can hang on an island's board (wanted posters apart).
static func room(people: float) -> int:
	return clampi(3 + int(log(maxf(people, 1.0)) / log(10.0)), 4, 7)


## Is a good short here? How many units would help (0 = no need).
static func short_of(region: Dictionary, goods: Dictionary, good: String, wanted_for := "") -> int:
	var g: Dictionary = goods[good]
	var normal := float(region.get("population", 0)) * float(g.used_per_person) * float(g.keep_days)
	var have := float(region.get("market", {}).get(good, normal))
	if have > normal * (0.8 if wanted_for == "" else 1.5):
		return 0
	return clampi(int(ceil(maxf(normal - have, 10.0) * 0.5)), 5, 30)


## Could anybody take it now? age = minutes it has hung there.
static func may_take(n: Dictionary, now: float, hours: float, roll: float) -> bool:
	return n.state == "open" and TAKES.has(n.kind) and now - float(n.posted) >= WAITS and roll < 1.0 - pow(1.0 - float(TAKES[n.kind]), hours)


## The right sort of person for it.
static func fits(n: Dictionary, who: Dictionary) -> bool:
	if who.id in [n.get("target", ""), n.get("by", "")] or who.role in ["trader", "pirate", "thug"] or who.down:
		return false
	match n.kind:
		"bully":
			return float(who.traits.get("bravery", 0.5)) > 0.6 and float(who.traits.get("aggression", 0.5)) < 0.7
		"parcel", "haul":
			return who.role != "soldier"
		"lost":
			return who.role != "soldier" and float(who.traits.get("curiosity", 0.5)) > 0.35
	return true


## Whoever finds a purse: does it go back?
static func honest(traits: Dictionary) -> bool:
	return float(traits.get("honesty", 0.5)) >= 0.4


static func due(n: Dictionary, now: float, far: float) -> float:
	match n.kind:
		"mail", "supply", "passage":
			return now + 60.0 + far / Market_SPEED * (2.0 if n.kind == "supply" else 1.0)
		"bully":
			return now + 180.0
	return now + 150.0


const Market_SPEED := 9.0  ## metres a game minute (csharp/Sim/Market.cs ShipSpeed)


## How long ago, in words.
static func ago(minutes: float) -> String:
	return "just now" if minutes < 60.0 else ("%d h ago" % int(minutes / 60.0) if minutes < 2880.0 else "%d days ago" % int(minutes / 1440.0))


## Out of a save (checked: a file players can edit).
static func clean(d: Variant) -> Dictionary:
	var out := {}
	for isl: Variant in d if d is Dictionary else {}:
		if not isl is String or not d[isl] is Array:
			continue
		var list: Array = []
		for n: Variant in d[isl]:
			if not n is Dictionary or not n.get("kind") in KINDS or not n.get("state") in ["open", "taken", "done", "gone"]:
				continue
			if ["id", "board", "text", "target_name"].any(func(k: String) -> bool: return not n.get(k) is String) or ["pay", "hours", "posted", "until"].any(func(k: String) -> bool: return not (n.get(k) is float or n.get(k) is int)):
				continue
			if n.kind == "lost" and ["x", "y", "z", "sum"].any(func(k: String) -> bool: return not (n.get(k) is float or n.get(k) is int)):
				continue
			if n.kind == "supply" and not (n.get("good") is String and (n.get("units") is float or n.get("units") is int)):
				continue
			var m: Dictionary = n.duplicate(true)
			m.pay = clampi(int(m.pay), 0, 1000000)
			list.append(m)
		out[isl] = list
	return out
