extends RefCounted
## What a character remembers: events about someone, each with a weight (+ liked it, - hated it).
## Their opinion of someone is the sum of those weights.
## shortcut: memories never fade; add decay by age once the world clock exists (M1.2).

var entries: Array[Dictionary] = []


func remember(event: String, about: String, weight: float) -> void:
	entries.append({"event": event, "about": about, "weight": weight})


func has(event: String) -> bool:
	return entries.any(func(e: Dictionary) -> bool: return e.event == event)


func opinion_of(who: String) -> float:
	var total := 0.0
	for e in entries:
		if e.about == who:
			total += e.weight
	return total
