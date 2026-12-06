extends RefCounted
## Flags (2026-12-06, developer: "a recognizing ship and land system by flags, seed generated"). Every faction, every
## independent pirate crew and every island has a flag made from the world seed + its key: same world, same flags.
## Keys: "faction:<id>", "crew:<id>", "island:<name>". Pure: a design is a Dictionary; image() paints it (an Image is
## a resource, no nodes). Who knows which flag is the player's business (player.flags_known: the information rule).

const PATTERNS := ["plain", "stripes_h", "stripes_v", "tricolor_h", "tricolor_v", "cross", "saltire", "border", "canton", "quartered", "diagonal"]
const EMBLEMS := ["none", "skull", "swords", "star", "circle", "crown", "anchor", "sun", "moon", "diamond"]
## Colours each kind of owner draws from (the first colour is the field; a faction's own colour replaces it).
const PALETTES := {
	"pirates": ["#151515", "#8b1a1a", "#f2f2f2", "#1f1f1f", "#5a0f0f"],
	"crew": ["#151515", "#8b1a1a", "#f2f2f2", "#2b2b2b", "#c9a227", "#3d1f5c"],
	"navy": ["#1d3f8a", "#f2f2f2", "#c9a227"],
	"government": ["#f2f2f2", "#1d3f8a", "#c9a227"],
	"kingdom": ["#b3202a", "#1d6b3a", "#1d3f8a", "#c9a227", "#f2f2f2", "#6a2a7a", "#e67e22"],
	"rebels": ["#2b2b2b", "#d35400", "#f2f2f2", "#7f8c8d"],
	"island": ["#2e86c1", "#f4d03f", "#27ae60", "#f2f2f2", "#c0392b", "#8e44ad", "#16a085", "#d35400"],
}
const EMBLEM_BIAS := {"pirates": ["skull", "swords", "skull"], "crew": ["skull", "swords", "moon", "diamond", "skull"],
	"navy": ["anchor"], "government": ["sun", "star", "crown"], "kingdom": ["crown", "star", "sun", "circle"]}
const COLOR_NAMES := {"#151515": "black", "#1f1f1f": "black", "#2b2b2b": "black", "#8b1a1a": "red", "#5a0f0f": "dark red",
	"#b3202a": "red", "#c0392b": "red", "#f2f2f2": "white", "#1d3f8a": "blue", "#2e86c1": "blue", "#c9a227": "gold",
	"#f4d03f": "yellow", "#1d6b3a": "green", "#27ae60": "green", "#16a085": "teal", "#6a2a7a": "purple", "#8e44ad": "purple",
	"#3d1f5c": "purple", "#e67e22": "orange", "#d35400": "orange", "#7f8c8d": "grey"}


## The design of `key`'s flag in this world. kind: a palette name above; color: the owner's own colour ("" = none).
static func design(world_seed: int, key: String, kind: String, color: String = "") -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world_seed, "flag", key])
	var pal: Array = PALETTES.get(kind, PALETTES.island)
	var field: String = color if color != "" else str(pal[rng.randi() % pal.size()])
	var other: Array = pal.filter(func(c: String) -> bool: return c != field)
	if other.is_empty():
		other = ["#f2f2f2"]
	var second: String = str(other[rng.randi() % other.size()])
	var third: String = str(other[rng.randi() % other.size()])
	var pattern: String = "plain" if kind in ["pirates", "crew"] and rng.randf() < 0.55 else str(PATTERNS[rng.randi() % PATTERNS.size()])
	var bias: Array = EMBLEM_BIAS.get(kind, EMBLEMS)
	var emblem: String = str(bias[rng.randi() % bias.size()]) if rng.randf() < 0.8 or kind in ["pirates", "navy"] else "none"
	if pattern == "plain" and emblem == "none":
		emblem = "circle"  # a plain flag with nothing on it tells nobody anything
	var mark: String = "#f2f2f2" if Color(field).get_luminance() < 0.5 else "#151515"
	return {"key": key, "kind": kind, "pattern": pattern, "colors": [field, second, third], "emblem": emblem, "mark": mark}


## How you'd describe a flag you don't know: "black, white skull".
static func describe(d: Dictionary) -> String:
	var c: Array = d.colors
	var parts := [_name(c[0])]
	match d.pattern:
		"stripes_h", "stripes_v":
			parts = ["%s and %s stripes" % [_name(c[0]), _name(c[1])]]
		"tricolor_h", "tricolor_v":
			parts = ["%s, %s and %s" % [_name(c[0]), _name(c[1]), _name(c[2])]]
		"cross", "saltire":
			parts = ["%s with a %s %s" % [_name(c[0]), _name(c[1]), "cross" if d.pattern == "cross" else "saltire"]]
		"border", "canton", "quartered", "diagonal":
			parts = ["%s and %s" % [_name(c[0]), _name(c[1])]]
	if d.emblem != "none":
		parts.append("%s %s" % [_name(d.mark), "crossed swords" if d.emblem == "swords" else d.emblem])
	return ", ".join(parts)


static func _name(hex: String) -> String:
	return str(COLOR_NAMES.get(hex, "coloured"))


## The flag painted: w x h pixels (3:2 is a flag's usual shape).
static func image(d: Dictionary, w: int = 96, h: int = 64) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var c0 := Color(d.colors[0])
	var c1 := Color(d.colors[1])
	var c2 := Color(d.colors[2])
	for y in h:
		for x in w:
			var u := float(x) / w
			var v := float(y) / h
			var c := c0
			match d.pattern:
				"stripes_h":
					c = c0 if int(v * 5.0) % 2 == 0 else c1
				"stripes_v":
					c = c0 if int(u * 5.0) % 2 == 0 else c1
				"tricolor_h":
					c = c0 if v < 1.0 / 3.0 else (c1 if v < 2.0 / 3.0 else c2)
				"tricolor_v":
					c = c0 if u < 1.0 / 3.0 else (c1 if u < 2.0 / 3.0 else c2)
				"cross":
					c = c1 if absf(u - 0.36) < 0.07 or absf(v - 0.5) < 0.1 else c0
				"saltire":
					c = c1 if absf(u * h / w * 1.5 - v) < 0.09 or absf((1.0 - u) * h / w * 1.5 - v) < 0.09 else c0
				"border":
					c = c1 if u < 0.1 or u > 0.9 or v < 0.14 or v > 0.86 else c0
				"canton":
					c = c1 if u < 0.42 and v < 0.5 else c0
				"quartered":
					c = c0 if (u < 0.5) == (v < 0.5) else c1
				"diagonal":
					c = c0 if u * h / w < v else c1
			img.set_pixel(x, y, c)
	_emblem(img, d.emblem, Color(d.mark), w, h)
	return img


static func _emblem(img: Image, emblem: String, col: Color, w: int, h: int) -> void:
	if emblem == "none":
		return
	var cx := w * 0.5
	var cy := h * 0.5
	var r := h * 0.26
	for y in h:
		for x in w:
			var dx := (x - cx) / r
			var dy := (y - cy) / r
			var d := sqrt(dx * dx + dy * dy)
			var a := atan2(dy, dx)
			var on := false
			match emblem:
				"skull":  # a round head with two eye holes, a jaw of teeth, two crossed bones below
					var eye := (absf(dx) - 0.32) ** 2 + (dy + 0.05) ** 2 < 0.05
					on = (d < 0.75 and dy < 0.35 and not eye) \
						or (absf(dx) < 0.4 and dy >= 0.35 and dy < 0.7 and int((dx + 0.4) * 10.0) % 3 != 0) \
						or (dy > 0.85 and dy < 1.25 and (absf(dx - (dy - 1.05) * 3.0) < 0.15 or absf(dx + (dy - 1.05) * 3.0) < 0.15))
				"swords":
					on = (absf(dx - dy) < 0.13 or absf(dx + dy) < 0.13) and d < 1.1
				"star":
					on = d < 0.45 + 0.45 * pow(absf(cos(a * 2.5)), 6.0)
				"circle":
					on = d < 0.75
				"crown":
					on = dy > -0.1 and dy < 0.55 and absf(dx) < 0.85 or (dy <= -0.1 and dy > -0.7 and absf(dx) < 0.85 and fmod(absf(dx) + 0.14, 0.56) < 0.28)
				"anchor":
					on = (absf(dx) < 0.1 and dy > -0.8 and dy < 0.8) or (absf(dy + 0.5) < 0.09 and absf(dx) < 0.45) \
						or (absf(d - 0.75) < 0.1 and dy > 0.2) or ((dx * dx + (dy + 0.9) ** 2) < 0.05)
				"sun":
					on = d < 0.45 or (d < 0.95 and fmod(a + TAU, TAU / 12.0) < TAU / 36.0)
				"moon":
					on = d < 0.8 and ((dx - 0.35) ** 2 + (dy + 0.1) ** 2) > 0.45
				"diamond":
					on = absf(dx) + absf(dy) < 0.8
			if on:
				img.set_pixel(x, y, col)
