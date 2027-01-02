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


## The flag painted as vectors (2027-01-02, developer: "enhance the flag system a lot, with high detail and
## resolution"): our own shapes in an SVG string, rasterised by Godot, w x h pixels (3:2). Drawn in a 384 x 256 space.
static func image(d: Dictionary, w: int = 384, h: int = 256) -> Image:
	var c0 := str(d.colors[0])
	var c1 := str(d.colors[1])
	var c2 := str(d.colors[2])
	var s := '<svg xmlns="http://www.w3.org/2000/svg" width="384" height="256" viewBox="0 0 384 256">'
	s += _rect(0, 0, 384, 256, c0)
	match d.pattern:
		"stripes_h":
			for i in [1, 3]:
				s += _rect(0, i * 51.2, 384, 51.2, c1)
		"stripes_v":
			for i in [1, 3]:
				s += _rect(i * 76.8, 0, 76.8, 256, c1)
		"tricolor_h":
			s += _rect(0, 85.3, 384, 85.4, c1) + _rect(0, 170.7, 384, 85.3, c2)
		"tricolor_v":
			s += _rect(128, 0, 128, 256, c1) + _rect(256, 0, 128, 256, c2)
		"cross":
			s += _rect(111, 0, 54, 256, c1) + _rect(0, 103, 384, 50, c1) + _rect(130, 0, 16, 256, c2) + _rect(0, 120, 384, 16, c2)
		"saltire":
			for line: String in ['M0 0 L384 256 M384 0 L0 256']:
				s += '<path d="%s" stroke="%s" stroke-width="48" fill="none"/><path d="%s" stroke="%s" stroke-width="12" fill="none"/>' % [line, c1, line, c2]
		"border":
			s += '<path d="M0 0H384V256H0Z M38 36V220H346V36Z" fill="%s" fill-rule="evenodd"/>' % c1
			s += '<path d="M46 44H338V212H46Z" fill="none" stroke="%s" stroke-width="4"/>' % c1
		"canton":
			s += _rect(0, 0, 164, 128, c1) + '<path d="M8 8H156V120H8Z" fill="none" stroke="%s" stroke-width="3"/>' % c2
		"quartered":
			s += _rect(192, 0, 192, 128, c1) + _rect(0, 128, 192, 128, c1)
		"diagonal":
			s += '<path d="M0 0 L384 256 L0 256 Z" fill="%s"/><path d="M0 0 L384 256" stroke="%s" stroke-width="10"/>' % [c1, c2]
	s += _emblem(str(d.emblem), str(d.mark), c0)
	s += _cloth()
	s += "</svg>"
	var img := Image.new()
	img.load_svg_from_string(s, float(w) / 384.0)
	img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps()  # (far off it must not shimmer)
	return img


static func _rect(x: float, y: float, w: float, h: float, col: String) -> String:
	return '<rect x="%s" y="%s" width="%s" height="%s" fill="%s"/>' % [x, y, w, h, col]


## Folds in the cloth, a hem and its stitches.
static func _cloth() -> String:
	var s := '<defs><linearGradient id="f" x1="0" y1="0" x2="1" y2="0.08">'
	for i in 9:
		s += '<stop offset="%s" stop-color="%s" stop-opacity="%s"/>' % [i / 8.0, "#000000" if i % 2 else "#ffffff", 0.14 if i % 2 else 0.07]
	s += '</linearGradient></defs><rect width="384" height="256" fill="url(#f)"/>'
	s += '<path d="M0 0H384V256H0Z M7 7V249H377V7Z" fill="#000000" fill-opacity="0.22" fill-rule="evenodd"/>'
	for x in range(12, 376, 12):
		s += '<path d="M%d 3.5h6 M%d 252.5h6" stroke="#ffffff" stroke-opacity="0.35" stroke-width="1.5"/>' % [x, x]
	return s


static func _p(path: String, fill: String, edge: String = "#000000", width: float = 2.5) -> String:
	return '<path d="%s" fill="%s" stroke="%s" stroke-opacity="0.55" stroke-width="%s" stroke-linejoin="round" stroke-linecap="round"/>' % [path, fill, edge, width]


static func _line(path: String, col: String, width: float) -> String:
	return '<path d="%s" fill="none" stroke="%s" stroke-width="%s" stroke-linecap="round" stroke-linejoin="round"/>' % [path, col, width]


static func _disc(x: float, y: float, r: float, fill: String) -> String:
	return '<circle cx="%s" cy="%s" r="%s" fill="%s" stroke="#000000" stroke-opacity="0.55" stroke-width="2.5"/>' % [x, y, r, fill]


## Each drawn around (0, 0), about 160 across.
static func _emblem(emblem: String, col: String, field: String) -> String:
	if emblem == "none":
		return ""
	var s := '<g transform="translate(192 128)">'
	var gold := "#c9a227" if col != "#c9a227" and field != "#c9a227" else col
	match emblem:
		"skull":
			for turn in [28, -28]:
				s += '<g transform="translate(0 42) rotate(%d)">' % turn + _line("M-78 0H78", col, 15.0)
				for end in [-80, 80]:
					s += _disc(end, -9, 10, col) + _disc(end, 9, 10, col)
				s += "</g>"
			s += _p("M-54 -20 C-54 -66 -30 -84 0 -84 C30 -84 54 -66 54 -20 C54 -2 46 6 36 12 L32 34 Q0 46 -32 34 L-36 12 C-46 6 -54 -2 -54 -20 Z", col)
			s += _p("M-40 -20 Q-26 -34 -10 -20 Q-8 2 -26 4 Q-42 2 -40 -20 Z", "#101010") + _p("M40 -20 Q26 -34 10 -20 Q8 2 26 4 Q42 2 40 -20 Z", "#101010")
			s += _p("M0 2 L-9 18 Q0 14 9 18 Z", "#101010")
			s += _line("M-26 27 Q0 34 26 27 M-16 24V38 M-5 26V40 M6 26V40 M17 24V38", "#101010", 2.5)
			s += _line("M22 -80 L14 -62 L24 -52 L18 -40", "#101010", 2.0)
		"swords":
			for turn in [45, -45]:
				s += '<g transform="rotate(%d)">' % turn
				s += _p("M-7 40 L-7 -66 Q-4 -84 10 -94 Q8 -76 7 -66 L7 40 Z", col)
				s += _line("M0 30 V-64", "#000000", 1.5)
				s += _p("M-28 38 Q0 30 28 38 L28 47 Q0 40 -28 47 Z", gold)
				s += _p("M-6 46 H6 V74 H-6 Z", "#5b3a1e") + _line("M-6 53L6 49 M-6 61L6 57 M-6 69L6 65", gold, 2.0)
				s += _disc(0, 80, 9, gold) + "</g>"
		"star":
			var out := "M"
			for i in 16:
				var a := TAU * i / 16.0 - PI / 2.0
				var r := 34.0 if i % 2 else (82.0 if i % 4 == 0 else 52.0)
				out += "%.1f %.1f " % [cos(a) * r, sin(a) * r]
			s += _p(out + "Z", col)
			for i in 4:
				var a := TAU * i / 4.0 - PI / 2.0
				s += _line("M0 0 L%.1f %.1f" % [cos(a) * 74.0, sin(a) * 74.0], "#000000", 1.5)
			s += _disc(0, 0, 14, gold)
		"circle":
			s += _disc(0, 0, 66, col) + _disc(0, 0, 48, field) + _disc(0, 0, 30, col)
			for i in 12:
				var a := TAU * i / 12.0
				s += _disc(snappedf(cos(a) * 57.0, 0.1), snappedf(sin(a) * 57.0, 0.1), 4, gold)
		"crown":
			s += _p("M-72 30 L-80 -44 L-42 -6 L-24 -58 L0 -12 L24 -58 L42 -6 L80 -44 L72 30 Z", col)
			s += _p("M-72 30 Q0 16 72 30 L72 56 Q0 42 -72 56 Z", col)
			for p: Vector2 in [Vector2(-80, -48), Vector2(-24, -63), Vector2(24, -63), Vector2(80, -48)]:
				s += _disc(p.x, p.y, 8, gold)
			for x in [-46, 0, 46]:
				s += _p("M%d 30 l9 10 l-9 10 l-9 -10 Z" % x, "#8b1a1a" if field != "#8b1a1a" else gold)
		"anchor":
			s += _line("M0 -54 V66", col, 16.0) + _line("M-38 -38 H38", col, 13.0) + _line("M-60 22 Q-52 68 0 70 Q52 68 60 22", col, 15.0)
			s += _p("M-76 32 L-60 2 L-42 30 Z", col) + _p("M76 32 L60 2 L42 30 Z", col)
			s += '<circle cx="0" cy="-70" r="15" fill="none" stroke="%s" stroke-width="9"/>' % col
			s += _disc(-40, -38, 8, col) + _disc(40, -38, 8, col)
			s += _line("M14 -74 C52 -62 -40 -8 2 6 C44 20 -36 40 -8 58 Q6 70 36 58", gold, 5.0)
		"sun":
			for i in 24:
				var a := TAU * i / 24.0
				var tip := 86.0 if i % 2 == 0 else 66.0
				s += _p("M%.1f %.1f L%.1f %.1f L%.1f %.1f Z" % [cos(a - 0.11) * 42.0, sin(a - 0.11) * 42.0, cos(a) * tip, sin(a) * tip, cos(a + 0.11) * 42.0, sin(a + 0.11) * 42.0], col, "#000000", 1.5)
			s += _disc(0, 0, 44, col)
			s += _line("M-22 -12 q8 -8 16 0 M6 -12 q8 -8 16 0 M0 -6 v16 h-5 M-18 20 q18 14 36 0", "#101010", 3.0)
		"moon":
			s += _p("M18 -74 C-36 -82 -76 -42 -76 2 C-76 46 -36 80 18 72 C-14 58 -30 32 -30 -2 C-30 -36 -14 -62 18 -74 Z", col)
		"diamond":
			s += _p("M0 -84 L66 0 L0 84 L-66 0 Z", col) + _p("M0 -56 L43 0 L0 56 L-43 0 Z", field) + _p("M0 -34 L26 0 L0 34 L-26 0 Z", gold)
			s += _line("M0 -84 V-56 M66 0 H43 M0 84 V56 M-66 0 H-43", "#000000", 1.5)
	return s + "</g>"
