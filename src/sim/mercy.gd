extends RefCounted
## Law 11 (ADR-023), pure: there are no knockouts. When does somebody give in, does the other spare them, was a killing lawful, how
## fast do wounds heal, what do a fall and the sea do. Numbers and words: data/mercy.json. The body's side: src/view/npcs/mortal.gd.

const Data := preload("res://src/sim/data.gd")


static func cfg() -> Dictionary:
	return Data.shared("res://data/mercy.json")


## The share of their health (0 = never) at which this person gives in. f: traits, kind (cfg().kinds), friends / foes (standing, near),
## ratio (the other's strength over theirs), key (who they are: always the same for them), fixed (their own data says so).
static func point(f: Dictionary) -> float:
	if f.has("fixed"):
		return float(f.fixed)
	var c: Dictionary = cfg().point
	var t: Dictionary = f.get("traits", {})
	var p := float(c.base) - float(t.get("bravery", 0.5)) * float(c.bravery) - float(t.get("pride", 0.5)) * float(c.pride) - float(t.get("aggression", 0.5)) * float(c.aggression)
	p += float(cfg().kinds.get(f.get("kind", "civil"), 0.0))
	p += float(c.friend) * clampf(float(f.get("foes", 1)) - 1.0 - float(f.get("friends", 0)), -3.0, 3.0)
	p += float(c.strength) * clampf(log(maxf(float(f.get("ratio", 1.0)), 0.01)) / log(2.0), -2.0, 2.0)
	p += float(c.spread) * (float(posmod(hash(str(f.get("key", "")) + "/nerve"), 200)) / 100.0 - 1.0)
	return 0.0 if p < float(c.never) else minf(p, float(c.most))


## Do they give in now, with this share of their health left?
static func gives_in(life: float, f: Dictionary) -> bool:
	return life > 0.0 and life <= point(f)


## Does the one who beat them let them live? The cruel often don't.
static func spares(traits: Dictionary, nature: String, key: String) -> bool:
	if nature == "cruel" or float(traits.get("kindness", 0.5)) < 0.15 and float(traits.get("aggression", 0.5)) > 0.8:
		return float(posmod(hash(key + "/spare"), 100)) < float(cfg().cruel_spares) * 100.0
	return true


## Does the rest of a crew lay its weapons down? up = still on their feet, of = how many came to the fight.
static func strikes(up: int, of: int, captain_out: bool, kind: String) -> bool:
	if up <= 0 or of <= 1:
		return false
	var c: Dictionary = cfg().strike
	return float(up) / float(of) <= float(c.get(kind, c.crew)) + (float(c.captain) if captain_out else 0.0)


## Is killing them no murder? f: helpless (given in, bound), soldier (a Marine or the island's guard at their duty), outlaw (a pirate,
## a hunter who came for you, a mutineer), struck_first (they went for you before you laid a hand on them), avenger (they came because
## of a killing of yours).
static func lawful(f: Dictionary) -> bool:
	if f.get("helpless", false) or f.get("soldier", false):
		return false
	if f.get("outlaw", false):
		return true
	return f.get("struck_first", false) and not f.get("avenger", false)


## Hours before somebody who was tied up has worked themselves loose: the clever and the strong sooner.
static func bound_hours(traits: Dictionary, power: float) -> float:
	var span: Array = cfg().bound_hours
	return lerpf(float(span[1]), float(span[0]), clampf(float(traits.get("cunning", 0.5)) * 0.6 + power / 20.0, 0.0, 1.0))


## The share of all their health that comes back in `hours`.
static func heals(hours: float, asleep: bool, hunger: float, bandaged: bool) -> float:
	var h: Dictionary = cfg().heal
	if hunger >= float(h.starving) or hours <= 0.0:
		return 0.0
	return hours * float(h.asleep if asleep else h.awake) * (float(h.bandaged) if bandaged else 1.0)


## The share of all their health a drop of so many metres costs (1 = dead).
static func fall(metres: float, rolled := false) -> float:
	var f: Dictionary = cfg().fall
	return clampf((metres - float(f.safe)) / float(f.deadly), 0.0, 1.0) * (float(f.rolled) if rolled else 1.0)


static func line(kind: String, key: String) -> String:
	var all: Array = cfg().lines[kind]
	return str(all[posmod(hash(key), all.size())])
