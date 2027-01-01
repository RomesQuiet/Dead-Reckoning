extends RefCounted
## What each material stands (ADR-023, law 5: "every blow or force strong enough changes or breaks the material it touches").
## Pure, in physical units: joules, cubic metres, metres. A force has a KIND (how it bites) and an energy; a thing has a MATTER,
## a bulk (m3 of that matter really in it) and a thickness. verdict() says what is left of it. src/view/force.gd asks.

const MATTER := {
	# tough: joules a cubic metre takes before it is in pieces; skin: work below which a blow leaves nothing at all
	# good, units: what its pieces are worth to the books, a cubic metre; burns: catches fire; afloat: density against water
	"wood": {"tough": 25000.0, "skin": 25.0, "good": "timber", "units": 12.0, "burns": 1.0, "afloat": 0.55, "sound": "splinter"},
	"cloth": {"tough": 3000.0, "skin": 5.0, "good": "cloth", "units": 10.0, "burns": 3.0, "afloat": 0.8, "sound": "splinter"},
	"thatch": {"tough": 4000.0, "skin": 8.0, "good": "", "units": 0.0, "burns": 4.0, "afloat": 0.3, "sound": "splinter"},
	"iron": {"tough": 4000000.0, "skin": 1500.0, "good": "iron", "units": 40.0, "burns": 0.0, "afloat": 7.5, "sound": "guard"},
	"stone": {"tough": 300000.0, "skin": 90.0, "good": "", "units": 0.0, "burns": 0.0, "afloat": 2.5, "sound": "splinter"},
	"rock": {"tough": 200000.0, "skin": 90.0, "good": "", "units": 0.0, "burns": 0.0, "afloat": 2.6, "sound": "splinter"},
	"clay": {"tough": 2500.0, "skin": 6.0, "good": "", "units": 0.0, "burns": 0.0, "afloat": 1.9, "sound": "splinter"},
	"glass": {"tough": 1500.0, "skin": 3.0, "good": "", "units": 0.0, "burns": 0.0, "afloat": 2.4, "sound": "guard"},
	"earth": {"tough": 60000.0, "skin": 20.0, "good": "", "units": 0.0, "burns": 0.0, "afloat": 1.8, "sound": "splinter"},
}

## Share of a force's energy that goes into breaking the matter (above 1: it needs far less than crushing it would).
const BITE := {
	"blunt": {"wood": 0.5, "cloth": 0.1, "thatch": 0.3, "iron": 0.02, "stone": 0.06, "rock": 0.05, "clay": 2.0, "glass": 4.0, "earth": 0.3},
	"blade": {"wood": 0.8, "cloth": 4.0, "thatch": 2.0, "iron": 0.01, "stone": 0.02, "rock": 0.02, "clay": 1.0, "glass": 3.0, "earth": 0.4},
	"axe": {"wood": 3.0, "cloth": 4.0, "thatch": 3.0, "iron": 0.02, "stone": 0.05, "rock": 0.05, "clay": 2.0, "glass": 4.0, "earth": 0.6},
	"ball": {"wood": 0.05, "cloth": 0.02, "thatch": 0.02, "iron": 0.1, "stone": 0.04, "rock": 0.04, "clay": 0.6, "glass": 1.0, "earth": 0.1},
	"blast": {"wood": 1.0, "cloth": 2.0, "thatch": 2.0, "iron": 0.1, "stone": 0.4, "rock": 0.4, "clay": 4.0, "glass": 6.0, "earth": 1.0},
	"cannon": {"wood": 0.5, "cloth": 0.02, "thatch": 0.05, "iron": 0.4, "stone": 1.0, "rock": 1.0, "clay": 1.0, "glass": 1.0, "earth": 1.0},
	"ram": {"wood": 0.8, "cloth": 0.1, "thatch": 0.5, "iron": 0.3, "stone": 0.6, "rock": 0.5, "clay": 2.0, "glass": 3.0, "earth": 1.0},
	"fire": {"wood": 1.0, "cloth": 1.0, "thatch": 1.0, "iron": 0.0, "stone": 0.0, "rock": 0.0, "clay": 0.0, "glass": 0.05, "earth": 0.0},
	"spade": {"wood": 0.3, "cloth": 0.5, "thatch": 0.5, "iron": 0.0, "stone": 0.03, "rock": 0.02, "clay": 1.0, "glass": 1.0, "earth": 6.0},
}

## Joules a metre of it takes from something that goes THROUGH it (a musket ball, a round shot).
const RESIST := {
	"ball": {"wood": 20000.0, "cloth": 200.0, "thatch": 800.0, "iron": 900000.0, "stone": 200000.0, "rock": 250000.0, "clay": 6000.0, "glass": 3000.0, "earth": 8000.0},
	"cannon": {"wood": 400000.0, "cloth": 1000.0, "thatch": 4000.0, "iron": 20000000.0, "stone": 1100000.0, "rock": 1500000.0, "clay": 60000.0, "glass": 20000.0, "earth": 250000.0},
}

## A round shot's energy by the damage it does (12 = a six-pounder, 30 = a fort's eighteen-pounder): the ball flies slower on
## the screen than it did in life, so this is not worked out from its speed there.
const SHOT_J := 20000.0
const GRENADE_J := 400000.0

## One ordinary blow of an ordinary person, by weapon family (data/items.json), in joules, and how it bites.
const BLOWS := {
	"fists": [90.0, "blunt"], "knife": [70.0, "blade"], "blunt": [220.0, "blunt"], "axe": [300.0, "axe"], "cutlass": [150.0, "blade"],
	"sabre": [150.0, "blade"], "broad": [230.0, "blade"], "estoc": [90.0, "blade"], "hammer": [420.0, "blunt"], "spear": [140.0, "blade"], "pole": [320.0, "axe"],
}


## What `energy` joules of `kind` do to a thing that has already taken `hurt`: {"state": nothing | marked | holed | broken,
## "hurt": what it has taken now, "through": joules left on the far side}. `limit` > 0 = what it stands in all (a door goes at its
## lock, a tree at its cut), instead of tough x bulk.
static func verdict(matter: String, kind: String, energy: float, bulk: float, thick: float, hurt := 0.0, limit := 0.0) -> Dictionary:
	var m: Dictionary = MATTER.get(matter, MATTER.wood)
	var work := maxf(energy, 0.0) * float(BITE.get(kind, BITE.blunt).get(matter, 0.1))
	if work < float(m.skin):
		return {"state": "nothing", "hurt": hurt, "through": 0.0}
	var all := limit if limit > 0.0 else maxf(float(m.tough) * bulk, 1.0)
	var now := hurt + work
	var through := 0.0
	if RESIST.has(kind):
		through = maxf(energy - float(RESIST[kind].get(matter, 100000.0)) * maxf(thick, 0.005), 0.0)
	if now >= all:
		return {"state": "broken", "hurt": now, "through": maxf(through, energy * 0.5)}
	return {"state": "holed" if through > 0.0 else "marked", "hurt": now, "through": through}


## The energy and the bite of a blow: [joules, kind]. power = how strong they are (character.power / player.power()):
## twice as strong a person does not hit twice as hard; the masters' and legends' blows break what no arm could.
static func blow(family: String, power := 1.0, heavy := false) -> Array:
	var b: Array = BLOWS.get(family, BLOWS.fists)
	var j := float(b[0]) * pow(maxf(power, 1.0), 0.35) * (2.0 if heavy else 1.0)
	if power >= 150.0:  # (data/combat.json ranks: Master and up, the one exception the laws allow)
		j *= 4.0
	return [j, b[1]]


## Whole units of trade goods in a thing of this bulk, and how many of them its pieces are still good for.
static func units(matter: String, bulk: float) -> int:
	var m: Dictionary = MATTER.get(matter, {})
	if str(m.get("good", "")) == "":
		return 0
	return maxi(int(round(bulk * float(m.units))), 1)


static func salvage(in_it: int) -> int:
	return in_it if in_it <= 1 else maxi(int(floor(in_it * 0.6)), 1)


static func burns(matter: String) -> float:
	return float(MATTER.get(matter, {}).get("burns", 0.0))


## Energy of two hulls meeting at `speed` m/s square on: half the reduced mass times v2. Lengths in metres (a hull weighs about
## a twentieth of a tonne per cubic metre of her length: a 20 m sloop 400 t is too much, 8 m3 x density of a full hull = 60 t).
static func hull_mass(length: float) -> float:
	return 7.5 * pow(maxf(length, 1.0), 3.0)  # kg


static func ram(speed: float, length_a: float, length_b := 0.0) -> float:
	var a := hull_mass(length_a)
	var m := a if length_b <= 0.0 else a * hull_mass(length_b) / (a + hull_mass(length_b))  # (0 = land or a quay: it does not give way)
	return 0.5 * m * speed * speed


## Slow gnawing of a fire of this heat (0..1) in `seconds`: joules.
static func fire(heat: float, seconds: float) -> float:
	return 60.0 * clampf(heat, 0.0, 1.0) * seconds
