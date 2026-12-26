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


## The weather's name: the same seed and time always give the same sky.
static func weather(data: Dictionary, seed: int, minutes: float) -> String:
	var roll := float(posmod(hash([seed, "weather", int(minutes / 360.0)]), 10000)) / 10000.0
	var name := "clear"
	for w: String in data.weathers:
		roll -= float(data.weathers[w].chance)
		if roll < 0.0:
			name = w
			break
	var hour := fmod(minutes, 1440.0) / 60.0
	return "clear" if name == "mist" and (hour < 4.0 or hour > 10.0) else name
