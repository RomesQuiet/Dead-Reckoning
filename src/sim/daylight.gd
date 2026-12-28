extends RefCounted
## The light at an hour and the weather of a moment (data/sky.json). Pure.


## {sun, top, horizon, ambient: Color, energy, night: float} at hour 0..24, blended between the data's keys.
static func at(data: Dictionary, hour: float) -> Dictionary:
	var keys: Array = data.keys
	var i := keys.size() - 1
	while i > 0 and float(keys[i].hour) > hour:
		i -= 1
	var a: Dictionary = keys[i]
	var b: Dictionary = keys[(i + 1) % keys.size()]
	var span := fposmod(float(b.hour) - float(a.hour), 24.0)
	var t := fposmod(hour - float(a.hour), 24.0) / span if span > 0.0 else 0.0
	var out := {"energy": lerpf(a.energy, b.energy, t), "night": lerpf(a.night, b.night, t)}
	for k: String in ["sun", "top", "horizon", "ambient"]:
		out[k] = Color(String(a[k])).lerp(Color(String(b[k])), t)
	out.far = Color(String(a.get("far", a.horizon))).lerp(Color(String(b.get("far", b.horizon))), t)  # the horizon away from the sun
	return out


const TURN := 80.0  ## game minutes (= seconds) one weather takes to become the next


## What the sky is doing now: {name, dim, grey, fog, clouds, rain 0..1, thunder 0..1}. One weather grows out of the other
## (2026-12-27: it switched within seconds): first the clouds draw in, then the rain starts; it stops before they part. And no
## shower falls evenly: it slackens and comes on again.
static func sky(data: Dictionary, seed: int, minutes: float) -> Dictionary:
	var left := 360.0 - fposmod(minutes, 360.0)
	var out := _still(data, _kind(data, seed, minutes), minutes)
	if left < TURN:
		out = _between(out, _still(data, _kind(data, seed, minutes + left + 1.0), minutes), 1.0 - left / TURN)
	var pulse := sin(minutes / 7.3) * 0.5 + sin(minutes / 3.1 + 1.7) * 0.3 + sin(minutes / 17.0) * 0.4
	out.rain = clampf(out.rain * (1.0 + 0.35 * pulse), 0.0, 1.0)
	return out


## The weather `t` of the way from one kind to another.
static func mix(data: Dictionary, from: String, to: String, t: float) -> Dictionary:
	return _between(_full(data, from), _full(data, to), t)


static func _full(data: Dictionary, kind: String) -> Dictionary:
	var w: Dictionary = data.weathers[kind]
	return {"name": kind, "dim": float(w.dim), "grey": float(w.grey), "fog": float(w.fog), "clouds": float(w.clouds), "rain": float(w.rain), "thunder": float(w.get("thunder", 0.0))}


## A kind as it is at this hour: mist belongs to the morning, it thickens from four and is gone by ten.
static func _still(data: Dictionary, kind: String, minutes: float) -> Dictionary:
	if kind != "mist":
		return _full(data, kind)
	var hour := fmod(minutes, 1440.0) / 60.0
	return _between(_full(data, "clear"), _full(data, "mist"), smoothstep(4.0, 5.2, hour) * smoothstep(10.0, 8.6, hour))


static func _between(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var worse: bool = b.rain > a.rain
	var c := smoothstep(0.0, 0.65, t) if worse else (smoothstep(0.3, 1.0, t) if a.rain > 0.0 else smoothstep(0.0, 1.0, t))
	var r := smoothstep(0.5, 1.0, t) if worse else smoothstep(0.0, 0.5, t)
	var out := {"name": b.name if t > 0.6 else a.name}
	for k: String in ["dim", "grey", "fog", "clouds"]:
		out[k] = lerpf(a[k], b[k], c)
	for k: String in ["rain", "thunder"]:
		out[k] = lerpf(a[k], b[k], r)
	return out


static func _kind(data: Dictionary, seed: int, minutes: float) -> String:
	var roll := float(posmod(hash([seed, "weather", int(minutes / 360.0)]), 10000)) / 10000.0
	for w: String in data.weathers:
		roll -= float(data.weathers[w].chance)
		if roll < 0.0:
			return w
	return "clear"


## The weather's name: the same seed and time always give the same sky.
static func weather(data: Dictionary, seed: int, minutes: float) -> String:
	var name := _kind(data, seed, minutes)
	var hour := fmod(minutes, 1440.0) / 60.0
	return "clear" if name == "mist" and (hour < 4.0 or hour > 10.0) else name
