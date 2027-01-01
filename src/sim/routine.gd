extends RefCounted
## Daily routines + needs for characters. Pure and seeded, so a day replays identically per seed.
## Routine (data/npcs/<id>.json "routine"): [{"from": 21, "to": 6, "place": [x, z], "doing": "sleep"}, ...]
## Slots may wrap past midnight. First matching slot wins, so put short slots (meals) first.
## Needs: 0 = fine, 1 = desperate. hunger rises always, eating lowers it; rest rises awake, sleeping lowers it.

const RATES := {"hunger_up": 0.06, "hunger_down_eating": 0.8, "rest_up": 0.05, "rest_down_sleeping": 0.15}


## Seeded per (world seed, day, character): same seed -> same day, whatever order characters think in.
static func jitter_minutes(world_seed: int, day: int, id: String, max_minutes: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world_seed, day, id])
	return rng.randi_range(-max_minutes, max_minutes)


## The routine slot active at this hour ({} if none). jitter shifts the whole schedule (in minutes).
static func slot(routine: Array, hour: float, jitter: int = 0) -> Dictionary:
	var h := fposmod(hour - jitter / 60.0, 24.0)
	for s: Dictionary in routine:
		var from: float = s.from
		var to: float = s.to
		if (from <= to and h >= from and h < to) or (from > to and (h >= from or h < to)):
			return s
	return {}


## Returns updated needs after `hours` of `doing`.
static func tick_needs(needs: Dictionary, doing: String, hours: float) -> Dictionary:
	var hunger: float = needs.get("hunger", 0.0) + RATES.hunger_up * hours
	var rest: float = needs.get("rest", 0.0)
	if doing == "eat":
		hunger -= RATES.hunger_down_eating * hours
	if doing == "sleep":
		rest -= RATES.rest_down_sleeping * hours
	else:
		rest += RATES.rest_up * hours
	return {"hunger": clampf(hunger, 0.0, 1.0), "rest": clampf(rest, 0.0, 1.0)}


## A jump of time, lived hour by hour (a day at the most; whole days more are like that day): {"needs", "worked": hours at work}.
static func through(routine: Array, needs: Dictionary, from: float, to: float) -> Dictionary:
	var days := floorf((to - from) / 1440.0)
	var at := from
	var rest := to - days * 1440.0
	var worked := 0.0
	var a_day := 0.0
	for lap in (2 if days > 0.0 else 1):
		var until := rest if lap == 0 else at + 1440.0
		while at < until - 0.01:
			var step := minf(60.0 - fmod(at, 60.0), until - at)
			var doing: String = slot(routine, fmod(at + step / 2.0, 1440.0) / 60.0).get("doing", "idle")
			needs = tick_needs(needs, doing, step / 60.0)
			if doing == "work":
				if lap == 0:
					worked += step / 60.0
				else:
					a_day += step / 60.0
			at += step
	return {"needs": needs, "worked": worked + a_day * days}


const PACE := 2.2  ## metres a game minute on foot, about their business (Sim.Population.Pace)


static func _place(routine: Array, errands: Array, h: int) -> Dictionary:
	var hour := posmod(h, 24) + 0.5
	var s := slot(routine, hour)
	if s.get("doing", "") in ["work", "stroll"]:
		var out := slot(errands, hour)
		if out.has("place"):
			return {"doing": s.doing, "place": out.place}
	return s


## Where somebody's day has them at this hour: at a place of theirs or on the way there from the last one. {"at": Vector2, "doing"}, {} = no day.
static func where(routine: Array, errands: Array, hour: float) -> Dictionary:
	var h := int(hour)
	var now := _place(routine, errands, h)
	if not now.has("place"):
		return {}
	var to := Vector2(now.place[0], now.place[1])
	for back in range(1, 24):
		var was := _place(routine, errands, h - back)
		if not was.has("place") or Vector2(was.place[0], was.place[1]).distance_to(to) < 0.1:
			continue
		var from := Vector2(was.place[0], was.place[1])
		return {"at": from.move_toward(to, (hour - h + back - 1) * 60.0 * PACE), "doing": now.doing}
	return {"at": to, "doing": now.doing}


## Simulates one character for `hours` in steps (headless/far-away use, and the determinism test).
## Returns [{"hour", "doing", "hunger", "rest"}, ...] once per game hour.
static func simulate(routine: Array, world_seed: int, id: String, start_minutes: float, hours: int, max_jitter: int) -> Array:
	var out: Array = []
	var needs := {"hunger": 0.2, "rest": 0.2}
	for i in hours * 4:  # 15-minute steps
		var minutes := start_minutes + i * 15.0
		var day := int(minutes / 1440.0) + 1
		var s := slot(routine, fmod(minutes, 1440.0) / 60.0, jitter_minutes(world_seed, day, id, max_jitter))
		needs = tick_needs(needs, s.get("doing", "idle"), 0.25)
		if i % 4 == 3:
			out.append({"hour": int(fmod(minutes, 1440.0) / 60.0), "doing": s.get("doing", "idle"),
				"hunger": snappedf(needs.hunger, 0.001), "rest": snappedf(needs.rest, 0.001)})
	return out


## A saved routine is usable: slots with numeric from/to, a doing, and an optional [x, z] place.
static func valid(value: Variant) -> bool:
	if not value is Array:
		return false
	for s: Variant in value:
		if not (s is Dictionary and (s.get("from") is float or s.get("from") is int) and (s.get("to") is float or s.get("to") is int) and s.get("doing") is String):
			return false
		if s.has("place") and not (s.place is Array and s.place.size() == 2):
			return false
	return true
