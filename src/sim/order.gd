extends RefCounted
## The world order (ADR-005): pirates, the Marines, ships. The crews and units live in C# (csharp/Sim/Order.cs, through
## src/bridge/OrderBridge.cs: `make()` returns it); the small rules the game itself uses are here, pure:
## power (yours and how it scales a fight), ranks, ship classes and upgrades. Data: data/order.json.

const Data := preload("res://src/sim/data.gd")
const Combat := preload("res://src/sim/combat.gd")
static var _cfg: Dictionary = {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = Data.load_json("res://data/order.json")
	return _cfg


## A new bridge with the order of a world made (see OrderBridge.Create for the island dicts).
static func make(seed: int, islands: Array, rulers: Array, names: Dictionary, hq: int, minutes: float) -> RefCounted:
	var b: RefCounted = load("res://src/bridge/OrderBridge.cs").new()
	b.Create(seed, islands, rulers, FileAccess.get_file_as_string("res://data/order.json"), names, hq, minutes)
	return b


# ---------------------------------------------------------------- power

## Your own power: 1 + every stat point you spent + what beating strong foes taught you.
static func own_power(stats: Dictionary, trained: float) -> float:
	var spent := 0
	for k: String in stats:
		spent += int(stats[k])
	return float(cfg().power.person) + spent + trained


## Power gained from beating a foe of power `foe` when your own is `own`: up to train_share of theirs, less if they
## were much weaker than you (beating children teaches nothing).
static func training(own: float, foe: float) -> float:
	return float(cfg().power.train_share) * foe * clampf(foe / maxf(own, 1.0), 0.0, 1.0)


## How much a hit counts between two powers (ADR-008: src/sim/combat.gd). Equal powers = 1.
static func fight_factor(attacker: float, target: float) -> float:
	return Combat.fight_factor(attacker, target)


## A boarded crew's fighters: at most fighters_max at once, each carrying its share of the crew's power.
## The captain's (or officer's) own strength: at least this share of the whole unit's power.
static func leader_power(members: int, power: float) -> float:
	return maxf(float(fighters(members, power)[1]) * 1.6, power * float(cfg().power.leader_share))


static func fighters(members: int, power: float) -> Array:
	var n := clampi(members, 1, int(cfg().power.fighters_max))
	return [n, power / n]


# ---------------------------------------------------------------- ranks

## Your Marine title: the post the order gave you (Lieutenant and up), else the rank your honour reached.
static func marine_rank(honour: float, post: String) -> String:
	if post != "":
		return String(cfg().marines.posts[post].label)
	var title := ""
	for r: Array in cfg().marines.player_ranks:
		if honour >= float(r[0]):
			title = r[1]
	return title


## A Marine's pay (data/order.json marines.salary): by post, else by the rank your honour gives.
static func salary(honour: float, post: String) -> int:
	var pay: Dictionary = cfg().marines.salary
	if post != "":
		return int(pay[post])
	var ranks: Array = cfg().marines.player_ranks
	var out := int(pay.ranks[0])
	for i in ranks.size():
		if honour >= float(ranks[i][0]):
			out = int(pay.ranks[i])
	return out


## What it costs to make this Marine officer look away (or what a pirate pays a Marine: half).
static func bribe(power: float) -> int:
	var c: Dictionary = cfg().corruption
	return int(maxf(float(c.bribe_min), power * float(c.bribe_per_power)))


## Your place in a pirate crew you joined, from your standing with it.
static func pirate_post(standing: float) -> String:
	var title := ""
	for r: Array in cfg().pirates.player_posts:
		if standing >= float(r[0]):
			title = r[1]
	return title


## "" if this captain takes you on; otherwise their answer. Their nature and your power decide.
static func join_refusal(crew: Dictionary, your_power: float, opinion: float, bounty_with_marines: float) -> String:
	if crew.nature == "adventurer":
		return "" if opinion >= 0.0 else "Nah. I don't like you. Come back when you're fun."
	if crew.nature == "honourable" and opinion < 10.0:
		return "We sail with people we trust. Earn it first."
	var need := float(cfg().pirates.join_power.get(crew.tier, 0))
	if your_power < need:
		return "You? We need fighters with a name. Come back stronger (power %d, you have %d)." % [int(need), int(your_power)]
	if crew.nature in ["cruel", "conqueror"] and bounty_with_marines <= 0.0:
		return "A clean face like yours? Spill some blood first, then talk to me."
	return ""


# ---------------------------------------------------------------- ships

static func ship(id: String) -> Dictionary:
	return cfg().ships.get(id, cfg().ships.sloop)


## Ship classes the player can buy at a shipyard (cheapest first).
static func player_ships() -> Array:
	var out: Array = []
	for id: String in cfg().ships:
		if cfg().ships[id].has("player"):
			out.append(id)
	out.sort_custom(func(a: String, b: String) -> bool: return float(cfg().ships[a].price) < float(cfg().ships[b].price))
	return out


## Price of the next level of an upgrade (-1 = all levels done).
static func upgrade_price(kind: String, level: int) -> int:
	var levels: Array = cfg().upgrades[kind].levels
	return int(levels[level]) if level < levels.size() else -1


## The goods the next level takes: {good: units}.
static func upgrade_needs(kind: String, level: int) -> Dictionary:
	var out := {}
	var needs: Dictionary = cfg().upgrades[kind].get("needs", {})
	for g: String in needs:
		out[g] = float(needs[g]) * (level + 1)
	return out


## The first good of `needs` an island hasn't enough of ("" = it has them all).
static func short_of(needs: Dictionary, region: Dictionary) -> String:
	for g: String in needs:
		if preload("res://src/sim/books.gd").stock(region, g) < float(needs[g]):
			return g
	return ""


## A ship class's numbers with your upgrades on: {hull, speed, guns, damage, hold, turn, gather}.
static func with_upgrades(ship_id: String, levels: Dictionary, base_hold: int) -> Dictionary:
	var s := ship(ship_id)
	var out := {"hull": float(s.hull), "speed": float(s.speed), "guns": int(s.guns), "damage": 1.0, "hold": float(base_hold), "turn": 1.0, "gather": 1.0}
	for kind: String in levels:
		if not cfg().upgrades.has(kind):
			continue
		var each: Dictionary = cfg().upgrades[kind].each
		var n := int(levels[kind])
		if each.has("hull"):
			out.hull *= 1.0 + float(each.hull) * n
		if each.has("speed"):
			out.speed *= 1.0 + float(each.speed) * n
		if each.has("guns"):
			out.guns += int(each.guns) * n
		if each.has("damage"):
			out.damage *= 1.0 + float(each.damage) * n
		if each.has("hold"):
			out.hold *= 1.0 + float(each.hold) * n
		for k: String in ["turn", "gather"]:
			out[k] *= 1.0 + float(each.get(k, 0.0)) * n
	return out
