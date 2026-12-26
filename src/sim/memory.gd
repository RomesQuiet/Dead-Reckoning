extends RefCounted
## What a character remembers: events about someone, each with a weight (+ liked it, - hated it).
## Their opinion of someone = sum of weights, FADED by age: a memory loses half its weight every
## `half_life_days` in-game days. They still know it happened (has() never fades), they just care less.
## The owner sets `now` (game minutes, World clock) before asking; now < 0 = no fading (pure tests).

var entries: Array[Dictionary] = []
var now: float = -1.0
var half_life_days: float = 3.0
var insult_scale: float = 1.0  ## proud people feel insults more (src/sim/traits.gd), set by the owner


func remember(event: String, about: String, weight: float) -> void:
	if weight < 0.0 and event.contains("insult"):
		weight *= insult_scale
	var e := {"event": event, "about": about, "weight": weight}
	if now >= 0.0:
		e.minutes = now
	entries.append(e)


func has(event: String) -> bool:
	return entries.any(func(e: Dictionary) -> bool: return e.event == event)


func has_about(event: String, about: String) -> bool:
	return entries.any(func(e: Dictionary) -> bool: return e.event == event and e.about == about)


func opinion_of(who: String) -> float:
	var total := 0.0
	for e in entries:
		if e.about == who:
			total += faded_weight(e)
	return total


func faded_weight(e: Dictionary) -> float:
	if now < 0.0 or not e.has("minutes"):
		return e.weight
	var age_days := maxf(now - float(e.minutes), 0.0) / 1440.0
	return e.weight * pow(0.5, age_days / half_life_days)


## What no longer moves them is struck out, for good (developer, 2026-12-26: "the overtime erasing of this data"): small things after
## some weeks, great ones after months, what they had with you last. Family and plain facts (weight 0) stay.
func tidy() -> int:
	if now < 0.0:
		return 0
	var before := entries.size()
	entries.assign(entries.filter(func(e: Dictionary) -> bool:
		if float(e.weight) == 0.0 or e.event == "family" or not e.has("minutes"):
			return true
		var days := (now - float(e.minutes)) / 1440.0
		var w := absf(float(e.weight))
		return days < (20.0 + w * 1.5 if e.about == "player" else 8.0 + w * 0.6)))
	return before - entries.size()
