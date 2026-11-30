extends RefCounted
## Social rules (Phase 1.5): friendship, "I have something to tell you", passing lines (barks), sparring,
## rough moves (grab / knockdown), loot. Pure functions: the body (character.gd) senses and acts.

const FRIEND_OPINION := 30.0  ## opinion of the player at which someone counts as a friend
const NEWS_WEIGHT := 10.0  ## a memory this strong, newer than the last talk, is worth walking over for
const SPAR_STOP := 0.3  ## a spar ends when someone drops to 30% health: nobody gets knocked out
const ROUGH := 0.6  ## aggression from which a character may grab you or knock you down
const TALK_RADIUS := 10.0  ## the talk button lists everyone you can talk to this close...
const SPOKE_RADIUS := 25.0  ## ...plus whoever said something to you recently from this far
const SPOKE_SECONDS := 30.0
## What you learn about someone by SEEING them do it (shown over their head; names come from talking).
const OBSERVED := {"attack_player": "rough", "flee": "timid", "help_player": "helpful", "watch": "curious",
	"block": "a fighter", "seek_talk": "friendly", "approach": "friendly"}


## Who the talk button offers: [{"npc", "distance", "spoke_ago"}] -> npcs, people who just spoke to you first.
static func talk_candidates(entries: Array) -> Array:
	var ok := entries.filter(func(e: Dictionary) -> bool:
		return e.distance <= TALK_RADIUS or (e.spoke_ago <= SPOKE_SECONDS and e.distance <= SPOKE_RADIUS))
	ok.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_spoke: bool = a.spoke_ago <= SPOKE_SECONDS
		var b_spoke: bool = b.spoke_ago <= SPOKE_SECONDS
		if a_spoke != b_spoke:
			return a_spoke
		return a.spoke_ago < b.spoke_ago if a_spoke else a.distance < b.distance)
	return ok.map(func(e: Dictionary) -> Node: return e.npc)


static func is_friend(opinion: float) -> bool:
	return opinion >= FRIEND_OPINION


## True if the character remembers something about the player (strong enough) that happened after
## `since` (game minutes of their last conversation). That's their reason to come and talk.
static func has_news(memory: RefCounted, since: float) -> bool:
	for e: Dictionary in memory.entries:
		if e.about == "player" and absf(e.weight) >= NEWS_WEIGHT and e.get("minutes", 0.0) > since:
			return true
	return false


## A line to say as the player walks by: barks = {"friend": [...], "stranger": [...], "trouble": [...]}.
## `roll` is 0..1 (random), so the same inputs give the same line (testable).
static func bark(barks: Dictionary, feeling: String, roll: float) -> String:
	var lines: Array = barks.get(feeling, barks.get("stranger", []))
	if lines.is_empty():
		return ""
	return lines[mini(int(roll * lines.size()), lines.size() - 1)]


## Will they agree to a friendly fight? Friends always do; strangers if they're bold or aggressive enough;
## people who dislike you never (that would just be a fight).
static func accepts_spar(traits: Dictionary, opinion: float) -> bool:
	if opinion < 0.0:
		return false
	return is_friend(opinion) or traits.get("bravery", 0.0) + traits.get("aggression", 0.0) + traits.get("pride", 0.0) * 0.4 >= 0.6  # proud ones rise to it


## Does a hit at `health_after` end the spar? (health_after = health once this hit is taken)
static func spar_over(health_after: int, maximum: int) -> bool:
	return health_after <= ceili(maximum * SPAR_STOP)


## The rough moves an attack can be: "punch", "grab" or "knockdown". Only rough characters
## (aggression >= ROUGH) grab or floor you; chances come from their data. roll is 0..1.
static func attack_kind(traits: Dictionary, stats: Dictionary, roll: float) -> String:
	if traits.get("aggression", 0.0) < ROUGH:
		return "punch"
	var grab: float = stats.get("grab_chance", 0.0)
	var floor_it: float = stats.get("knockdown_chance", 0.0)
	if roll < grab:
		return "grab"
	if roll < grab + floor_it:
		return "knockdown"
	return "punch"


## Coins you take when you knock someone out: half of what they carry.
static func loot(coins: float) -> int:
	return int(coins / 2.0)
