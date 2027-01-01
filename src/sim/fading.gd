extends RefCounted
## One rule for everything that is remembered (law 10): how long it lasts goes by how much it mattered. A memory in somebody's
## head, a person you met, a house you were in once. Pure. The C# twin is Sim.Fading (csharp/Sim/Met.cs): keep the numbers in sync.

const YOURS := 20.0  ## days a thing of no weight lasts if it has to do with you...
const YOURS_PER := 1.5  ## ...and more for each point of weight
const OTHERS := 8.0
const OTHERS_PER := 0.6
const FACTS := ["family", "introduced", "became_friends"]  ## not feelings: they go with the person, not by themselves
const TALK := 4.0  ## what a talk weighs
const MOST_WEIGHT := 200.0  ## (nobody lasts longer than 320 days unseen)


static func days(weight: float, yours := true) -> float:
	return YOURS + absf(weight) * YOURS_PER if yours else OTHERS + absf(weight) * OTHERS_PER


## Days left before it is gone (<= 0 = gone). since = game minutes when it was last fresh.
static func left(weight: float, since: float, now: float, yours := true) -> float:
	return days(minf(absf(weight), MOST_WEIGHT), yours) - (now - since) / 1440.0


## How much somebody matters to you: all that has been between you, good and bad, and the talks you had.
static func person(entries: Array, talks: int) -> float:
	var w := TALK * talks
	for e: Dictionary in entries:
		if e.about == "player":
			w += absf(float(e.weight))
	return minf(w, MOST_WEIGHT)


## The least of `all` go when there are more than `most` ({key: entry} with "w" and "at"). Returns the keys that went.
static func trim(all: Dictionary, now: float, most: int, pinned := {}) -> Array:
	var gone: Array = []
	for k: Variant in all:
		if not pinned.has(k) and left(float(all[k].w), float(all[k].at), now) <= 0.0:
			gone.append(k)
	if all.size() - gone.size() > most:
		var rest: Array = all.keys().filter(func(k: Variant) -> bool: return not k in gone and not pinned.has(k))
		rest.sort_custom(func(a: Variant, b: Variant) -> bool: return left(float(all[a].w), float(all[a].at), now) < left(float(all[b].w), float(all[b].at), now))
		gone.append_array(rest.slice(0, all.size() - gone.size() - most))
	for k: Variant in gone:
		all.erase(k)
	return gone
