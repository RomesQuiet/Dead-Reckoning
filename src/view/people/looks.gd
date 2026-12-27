extends RefCounted
## What one person looks like: body, face, hair and clothes, worked out from who they are (name, trade, wealth, island,
## temperament) and always the same for them; no random draws, so worlds and saves don't change. The rules are data/looks.json.
## A look is a Dictionary for src/bridge/PersonBridge.cs: "shape" = what the meshes depend on, the rest = colours and states.

const Data := preload("res://src/sim/data.gd")
const RACES := ["caucasian", "african", "asian"]
const FACE := ["head_wide", "head_long", "face_round", "face_full", "jaw_wide", "chin_long", "chin_out", "chin_wide", "cheekbones", "cheeks", "forehead_high", "forehead_out",
	"brow_high", "brow_heavy", "brow_tilt", "eye_big", "eye_open", "eye_apart", "eye_tilt", "eye_deep", "eye_fold", "nose_long", "nose_wide", "nose_out", "nose_bridge", "nose_tip",
	"nose_point", "nostrils", "nose_bent", "mouth_wide", "mouth_high", "lip_upper", "lip_lower", "mouth_corners", "ears_big", "ears_out", "neck_thick"]
const HAIRS := ["", "short01", "short02", "short03", "short04", "ponytail01", "long01", "braid01", "bob02", "afro01"]
const BEARDS := ["", "moustache", "goatee", "sideburns", "beard_short", "beard_full", "beard_long"]
## What covers what, for the character screen: one piece of each place at a time.
const PLACES := {"top": ["shirt", "shirt_rolled", "chemise"], "vest": ["", "waistcoat", "bodice"], "coat": ["", "jacket", "coat"], "legs": ["breeches", "trousers", "skirt"], "socks": ["", "stockings"],
	"feet": ["", "shoes", "boots"], "waist": ["", "belt", "sash"], "front": ["", "apron"], "neck": ["", "kerchief"], "strap": ["", "baldric"], "hat": ["", "tricorn", "bicorne", "straw", "cap", "bandana", "mobcap"]}
const WOMEN_ONLY := ["chemise", "bodice", "skirt", "mobcap"]

static var _cfg := {}


static func cfg() -> Dictionary:
	if _cfg.is_empty():
		_cfg = Data.load_json("res://data/looks.json")
	return _cfg


## A fixed number 0..1 for this person and this question.
static func roll(who: String, what: String) -> float:
	return posmod(hash(who + "/" + what), 10007) / 10007.0


## The same, but most often near the middle: -1..1.
static func bell(who: String, what: String) -> float:
	return (roll(who, what) + roll(who, what + "b") + roll(who, what + "c")) * 2.0 / 3.0 - 1.0


static func pick(who: String, what: String, list: Array) -> Variant:
	return list[mini(int(roll(who, what) * list.size()), list.size() - 1)] if not list.is_empty() else null


## One of the named dyes ("brown grey indigo") -> its colour for this person.
static func dye(who: String, what: String, names: String) -> String:
	var n: String = pick(who, what, names.split(" ", false))
	return pick(who, what + n, cfg().dyes.get(n, ["#888888"]))


static func cloth(name: String) -> int:
	return maxi(cfg().cloths.find(name if name != "" else "wool"), 0)


## who = the name they always go by; p = {female, role, rover (bool), culture, wealth 0..1, traits}.
static func person(who: String, p: Dictionary) -> Dictionary:
	var female: bool = p.get("female", false)
	var role: String = p.get("role", "")
	var culture: String = p.get("culture", "")
	var mix: Array = cfg().ancestry.get(culture, cfg().ancestry[""])
	var r := roll(who, "forebears")
	var race := 0 if r < mix[0] else (1 if r < mix[0] + mix[1] else 2)
	var age := pow(roll(who, "age"), 1.35)  # 0 = about twenty, 1 = seventy-odd
	if role in ["soldier", "pirate", "thug"]:
		age *= 0.72
	elif role == "hermit":
		age = 0.6 + 0.4 * age
	var s := {}
	# forebears: mostly one, with a share of the others
	if race > 0:
		s[RACES[race]] = 0.62 + 0.38 * roll(who, "blood")
	var other := (race + 1 + int(roll(who, "other") * 2.0)) % 3
	if other > 0 and roll(who, "mixed") < 0.35:
		s[RACES[other]] = 0.35 * roll(who, "mixed2")
	s.old = clampf(age * 1.05 - 0.12, 0.0, 0.95)
	for f: String in FACE:  # (everybody different, nobody a caricature: many small things add up)
		s[f] = bell(who, f) * (0.50 if female else 0.62)
	if female:
		s.bust = bell(who, "bust") * 0.6
		for soft: Array in [["brow_heavy", -0.45], ["jaw_wide", -0.40], ["chin_wide", -0.30], ["neck_thick", -0.35], ["nose_wide", -0.20], ["nose_out", -0.10], ["eye_big", 0.20], ["lip_upper", 0.15], ["lip_lower", 0.20], ["brow_high", 0.25], ["mouth_corners", 0.15]]:
			s[soft[0]] += soft[1]
	else:
		s.brow_high += 0.12
		s.mouth_corners += 0.1
	s.eye_bags = clampf(age - 0.35, 0.0, 0.6)
	s.laugh_lines = age * 0.5 * float(p.get("humor", roll(who, "laughs")))
	s.chin_cleft = 0.6 if roll(who, "cleft") < 0.16 else 0.0
	var works: bool = role in ["miner", "woodcutter", "soldier", "pirate", "thug", "fisher"]
	s.strong = clampf((0.35 if works else -0.05) + bell(who, "strong") * 0.7, -0.8, 1.0) * (0.6 if female else 1.0)
	s.heavy = clampf(bell(who, "heavy") * 0.85 + (float(p.get("wealth", 0.4)) - 0.4) * 0.6 - (0.15 if works else 0.0), -0.85, 1.0)
	s.belly = clampf(s.heavy * 0.7 + age * 0.35 - 0.15, 0.0, 0.8) if not female else clampf(s.heavy * 0.3, 0.0, 0.3)
	s.shoulders = bell(who, "shoulders") * 0.7
	s.hips = bell(who, "hips") * 0.6
	s.legs_long = bell(who, "legs") * 0.7
	for k: String in s.keys():
		s[k] = snappedf(float(s[k]), 0.01)
	var out := {"seed": hash(who), "tall": snappedf(1.0 + bell(who, "tall") * 0.065, 0.001)}
	var grey := clampf((age - 0.45) * 2.0 + bell(who, "grey") * 0.3, 0.0, 1.0)
	var tint: String = "dark" if race > 0 or roll(who, "tint") < 0.18 else ("fair" if roll(who, "tint2") < (0.42 if culture == "northern" else 0.22) else ("red" if roll(who, "tint3") < 0.09 else "brown"))
	var tone := Color(pick(who, "hair", cfg().hair[tint]))
	out.hair_tone = Color(tone.r, tone.g, tone.b, snappedf(grey, 0.05))
	out.eye_tone = Color(pick(who, "eye", cfg().eyes.brown if race > 0 or roll(who, "eyes") < 0.55 else cfg().eyes.light))
	var hair := _hair(who, female, race, age, role)
	var stage := 0 if age < 0.34 else (1 if age < 0.68 else 2)
	var beard: String = "" if female else hair.beard
	out.skin = Vector4((9 if female else 0) + race * 3 + stage, _sun(who, role), 0.0 if female else hair.stubble, hair.crop)
	out.tone = Color.from_hsv(0.06, 0.05 * roll(who, "warm"), 0.93 + 0.07 * roll(who, "light"))
	var grubby: float = {"miner": 0.75, "fisher": 0.4, "farmer": 0.45, "woodcutter": 0.45, "thug": 0.55, "pirate": 0.5, "hermit": 0.7, "trader": 0.05, "soldier": 0.12, "officer": 0.02, "captain": 0.25}.get(role, 0.25)
	out.marks = Vector4(clampf(grubby + bell(who, "dirt") * 0.2, 0.0, 0.9), 0.0, clampf(roll(who, "flush") * 0.5 + 0.1, 0.0, 0.7), 0.7 * roll(who, "freckles") if race == 0 and tint in ["red", "fair"] else 0.0)
	out.shape = {"female": female, "sliders": s, "hair": hair.style, "beard": beard, "brow": pick(who, "brow", [1, 3, 5, 7, 8, 10, 11] if female else [2, 4, 5, 6, 9, 10, 12]), "queue": hair.queue, "wears": wear(who, female, role, p)}
	if not p.get("ways", {}).is_empty() and not role in UNIFORMED:
		_their_ways(who, out, p.ways)
	return out


const UNIFORMED := ["soldier", "officer", "pirate", "captain"]  ## their clothes come from their company, not from their island
const DYED := ["waistcoat", "jacket", "coat", "skirt", "bodice", "breeches", "trousers", "kerchief", "sash", "cap", "bandana"]


## Their island in their clothes (src/sim/customs.gd): most cloth in its colours, and the one thing most people there wear.
static func _their_ways(who: String, look: Dictionary, ways: Dictionary) -> void:
	for w: Dictionary in look.shape.wears:
		if w.piece in DYED and roll(who, "ways " + w.piece) < 0.62:
			var same: bool = str(w.dye) == str(w.dye2)
			w.dye = dye(who, "ways2 " + w.piece, ways.dyes)
			if same:
				w.dye2 = w.dye
	if roll(who, "token") < 0.66:
		var t: Dictionary = ways.token
		for place: String in PLACES:
			if t.piece in PLACES[place]:
				put_on(look, place, t.piece)
		var worn: Dictionary = look.shape.wears[-1]
		worn.dye = pick(who, "token dye", cfg().dyes[t.dye])
		worn.dye2 = worn.dye
		worn.cloth = cloth("straw" if t.piece == "straw" else ("knit" if t.piece == "cap" else "cotton"))
		worn.cloth2 = worn.cloth
		worn.pattern = 0 if roll(who, "token plain") < 0.7 or t.piece in ["straw", "cap"] else 6


## How you look until you change it (the character screen): a weathered young sailor.
static func yours() -> Dictionary:
	var look := person("The Newcomer", {"role": "captain", "rover": true, "culture": "harbour", "wealth": 0.3})
	look.tall = 1.01
	look.skin = Vector4(0.0, 0.5, 0.8, 0.92)
	look.marks = Vector4(0.25, 0.0, 0.3, 0.0)
	look.hair_tone = Color("#3a281b", 0.0)
	look.eye_tone = Color("#5d7383")
	var s: Dictionary = {"old": 0.12, "strong": 0.35, "heavy": -0.15, "shoulders": 0.25, "jaw_wide": 0.2, "cheekbones": 0.3, "nose_bridge": 0.15, "brow_heavy": 0.15, "chin_out": 0.15, "nose_bent": 0.2}
	look.shape = {"female": false, "sliders": s, "hair": "short02", "beard": "beard_short", "brow": 2, "queue": false, "wears": [
		{"piece": "shirt", "dye": "#c9bda3", "dye2": "#c9bda3", "cloth": cloth("linen"), "cloth2": cloth("linen")},
		{"piece": "waistcoat", "dye": "#594330", "dye2": "#594330", "cloth": cloth("wool"), "cloth2": cloth("wool")},
		{"piece": "breeches", "dye": "#4d5560", "dye2": "#4d5560", "cloth": cloth("wool"), "cloth2": cloth("wool")},
		{"piece": "boots", "dye": "#3a2a1e", "dye2": "#5b3f29", "cloth": cloth("leather"), "cloth2": cloth("leather")},
		{"piece": "sash", "dye": "#7c3029", "dye2": "#7c3029", "cloth": cloth("fine"), "cloth2": cloth("fine")}]}
	return look


static func _sun(who: String, role: String) -> float:
	return clampf(({"trader": 0.15, "weaver": 0.1, "officer": 0.25}.get(role, 0.45) as float) + bell(who, "sun") * 0.3, 0.0, 0.9)


static func _hair(who: String, female: bool, race: int, age: float, role: String) -> Dictionary:
	var r := roll(who, "style")
	var out := {"style": "", "queue": false, "crop": 0.0, "beard": "", "stubble": 0.0}
	if female:
		if race == 1 and r < 0.55:
			out.style = "afro01" if r < 0.33 else "braid01"
		else:
			out.style = "braid01" if r < 0.30 else ("ponytail01" if r < 0.58 else ("long01" if r < 0.80 else "short04"))
			out.queue = out.style == "short04"
		out.crop = 0.92
		return out
	if race == 1:
		out.style = "" if r < 0.6 else "afro01"
		out.crop = 0.95 if r < 0.5 else (0.25 if r < 0.6 else 0.6)
	elif role in ["soldier", "officer"]:
		out.style = "short04"
		out.queue = true
	elif r < 0.10 + age * 0.14:
		out.crop = 0.0 if roll(who, "bald") < 0.4 else 0.75
	else:
		var q := roll(who, "cut")
		out.style = "short04" if q < 0.42 else ("short02" if q < 0.70 else ("short01" if q < 0.88 else "long01"))
		out.queue = q < 0.30
	if out.style != "":
		out.crop = 0.92  # (the scalp under the hair is dark with it: a parting is a line, not a bald strip)
	var b := roll(who, "beard")
	if role in ["soldier", "officer"]:
		out.stubble = 0.25 * b
		out.beard = "sideburns" if b > 0.8 else ""
	elif role == "hermit":
		out.beard = "beard_long"
	elif race == 2 and b < 0.6:
		out.stubble = 0.1
	else:
		out.beard = "" if b < 0.46 else ("beard_short" if b < 0.66 else ("beard_full" if b < 0.80 else ("moustache" if b < 0.87 else ("goatee" if b < 0.92 else ("sideburns" if b < 0.96 else "beard_long")))))
		out.stubble = 0.85 if out.beard in ["beard_full", "beard_long", "beard_short"] else 0.15 + 0.6 * roll(who, "stubble")
	return out


## What they put on: a list for the bridge, [{piece, dye, dye2, cloth, cloth2}].
static func wear(who: String, female: bool, role: String, p: Dictionary) -> Array:
	var sets: Dictionary = cfg().women if female else cfg().men
	var kind := role
	if female and p.get("rover", false) and not role in ["soldier", "trader", "weaver"]:
		kind = "rover"
	if female and role in ["pirate", "thug", "captain", "navigator", "woodcutter", "miner", "officer"]:
		kind = "soldier" if role == "officer" else "rover"
	if not sets.has(kind):
		kind = "villager"
	var all := 0.0
	for o: Dictionary in sets[kind]:
		all += float(o.wants)
	var at := roll(who, "outfit") * all
	var outfit: Dictionary = sets[kind][0]
	for o: Dictionary in sets[kind]:
		at -= float(o.wants)
		if at <= 0.0:
			outfit = o
			break
	var out: Array = []
	for w: Array in outfit.wears:
		if w.size() > 5 and roll(who, "wears " + w[0]) > float(w[5]):
			continue
		out.append(piece(who, w[0], w[1], w[2] if w.size() > 2 else "", w[3] if w.size() > 3 else ("linen" if w[0].begins_with("shirt") or w[0] == "chemise" else "wool"), w[4] if w.size() > 4 else ""))
	var hats: Array = cfg().hats["women" if female else "men"].get(kind, [])
	var h := roll(who, "hat")
	for x: Array in hats:
		h -= float(x[4])
		if h <= 0.0:
			out.append(piece(who, x[0], x[1], x[2], x[3], ""))
			break
	return out


static func piece(who: String, name: String, dyes: String, trims: String, material: String, trim_material: String) -> Dictionary:
	var main := dye(who, name, dyes)
	var options := Array(trims.split(" ", false))
	var trim := main
	if not options.is_empty():
		var t: String = pick(who, name + "trim", options)
		trim = main if t == "same" else dye(who, name + "trim2", t)
	return {"piece": name, "dye": main, "dye2": trim, "cloth": cloth(material), "cloth2": cloth(trim_material) if trim_material != "" else cloth(material), "pattern": pattern_of(who, name, material)}


## What is woven or printed into it (people/cloth.gdshader draws them). Plain cloth is what most could pay for.
const PATTERNS := ["Plain", "Pinstripe", "Stripes", "Check", "Sprigs", "Damask", "Spots", "Tweed"]
const PATTERNED := {  ## piece -> how many of a hundred are patterned, and with what
	"waistcoat": [55, [1, 2, 2, 4, 7]], "skirt": [45, [2, 2, 3, 1, 4]], "bodice": [30, [1, 4, 2]], "breeches": [18, [1, 7]], "trousers": [40, [2, 2, 1]],
	"kerchief": [75, [6, 3, 6, 2]], "bandana": [65, [6, 3, 2]], "sash": [45, [2, 1]], "shirt": [16, [1, 3, 2]], "apron": [20, [3, 1]], "jacket": [15, [1, 7]], "coat": [8, [7, 1]]}


static func pattern_of(who: String, name: String, material: String) -> int:
	if material == "brocade":
		return 5
	if not PATTERNED.has(name) or material in ["leather", "suede", "straw"]:
		return 0
	var p: Array = PATTERNED[name]
	return p[1][int(roll(who, name + "which") * p[1].size()) % p[1].size()] if roll(who, name + "figured") * 100.0 < p[0] else 0


## The trade a person's clothes show, from their record.
static func role_of(stats: Dictionary) -> String:
	return str(stats.get("look", stats.get("role", "")))


## A character's record (data/npcs, worldgen) -> their look. `culture` = their island's.
static func of_stats(stats: Dictionary, culture: String, ways := {}) -> Dictionary:
	var model := str(stats.get("model", "Male_Peasant")).get_file()
	var who := str(stats.get("name", "someone"))
	var t: Dictionary = stats.get("traits", {})
	return person(who, {"female": model.begins_with("Female"), "role": role_of(stats), "rover": model.contains("Ranger"), "culture": culture, "ways": ways,
		"wealth": clampf(float(stats.get("coins", 500)) / 3000.0, 0.0, 1.0), "humor": float(t.get("humor", 0.5))})


# ---------------------------------------------------------------- your own look (src/view/menu/looks_screen.gd)

## The sliders of the character screen: [key, words, lowest, highest].
const BODY_SLIDERS := [["strong", "Muscle", -1.0, 1.0], ["heavy", "Weight", -1.0, 1.0], ["belly", "Belly", 0.0, 1.0], ["bust", "Bust", -1.0, 1.0], ["shoulders", "Shoulders", -1.0, 1.0], ["hips", "Hips", -1.0, 1.0], ["legs_long", "Legs", -1.0, 1.0]]
const FACE_GROUPS := {
	"Head": [["head_wide", "Width"], ["head_long", "Length"], ["face_round", "Roundness"], ["face_full", "Fullness"], ["african", "West African features", 0.0, 1.0], ["asian", "East Asian features", 0.0, 1.0]],
	"Forehead and brows": [["forehead_high", "Forehead height"], ["forehead_out", "Forehead slope"], ["brow_high", "Brow height"], ["brow_heavy", "Brow ridge"], ["brow_tilt", "Brow tilt"]],
	"Eyes": [["eye_big", "Size"], ["eye_open", "Openness"], ["eye_apart", "Spacing"], ["eye_tilt", "Tilt"], ["eye_deep", "Depth"], ["eye_fold", "Fold"], ["eye_bags", "Tired eyes", 0.0, 1.0]],
	"Nose": [["nose_long", "Length"], ["nose_wide", "Width"], ["nose_out", "Projection"], ["nose_bridge", "Bridge"], ["nose_tip", "Tip"], ["nose_point", "Point"], ["nostrils", "Nostrils"], ["nose_bent", "Broken once"]],
	"Mouth": [["mouth_wide", "Width"], ["mouth_high", "Height"], ["lip_upper", "Upper lip"], ["lip_lower", "Lower lip"], ["mouth_corners", "Corners"]],
	"Cheeks, jaw and chin": [["cheekbones", "Cheekbones"], ["cheeks", "Cheeks"], ["jaw_wide", "Jaw width"], ["chin_long", "Chin length"], ["chin_out", "Chin projection"], ["chin_wide", "Chin width"], ["chin_cleft", "Cleft chin", 0.0, 1.0], ["laugh_lines", "Laugh lines", 0.0, 1.0]],
	"Ears and neck": [["ears_big", "Ear size"], ["ears_out", "Ears stand out"], ["neck_thick", "Neck"]],
}
const PIECE_NAMES := {"": "None", "shirt": "Shirt", "shirt_rolled": "Shirt, sleeves rolled", "chemise": "Shift", "waistcoat": "Waistcoat", "bodice": "Laced bodice", "jacket": "Sailor's jacket", "coat": "Long coat", "breeches": "Breeches",
	"trousers": "Slops", "skirt": "Skirt", "stockings": "Stockings", "shoes": "Buckled shoes", "boots": "Boots", "belt": "Belt", "sash": "Sash", "apron": "Apron", "kerchief": "Kerchief", "baldric": "Baldric", "tricorn": "Tricorn",
	"bicorne": "Bicorne", "straw": "Straw hat", "cap": "Knitted cap", "bandana": "Headscarf", "mobcap": "Mob cap"}
const PLACE_NAMES := {"top": "Shirt", "vest": "Over it", "coat": "Coat", "legs": "Legs", "socks": "Stockings", "feet": "Feet", "waist": "Waist", "front": "Apron", "neck": "Neck", "strap": "Shoulder belt", "hat": "Hat"}
const HAIR_NAMES := {"": "None", "short01": "Short, swept", "short02": "Short, thick", "short03": "Cropped curls", "short04": "Combed back", "ponytail01": "Ponytail", "long01": "Long and loose", "braid01": "Braid", "bob02": "Bobbed", "afro01": "Afro"}
const BEARD_NAMES := {"": "None", "moustache": "Moustache", "goatee": "Goatee", "sideburns": "Sideburns", "beard_short": "Short beard", "beard_full": "Full beard", "beard_long": "Long beard"}


## The pieces of one place that this sex has ("" first where going without is allowed).
static func pieces_for(place: String, female: bool) -> Array:
	return PLACES[place].filter(func(p: String) -> bool: return female or not p in WOMEN_ONLY)


static func piece_at(look: Dictionary, place: String) -> Dictionary:
	for w: Dictionary in look.shape.wears:
		if w.piece in PLACES[place] and w.piece != "":
			return w
	return {}


## Puts on (or takes off, "") something. What was there keeps its colours for the new piece.
static func put_on(look: Dictionary, place: String, piece_name: String) -> void:
	var old := piece_at(look, place)
	var wears: Array = look.shape.wears.filter(func(w: Dictionary) -> bool: return w.is_empty() or not w.piece in PLACES[place])
	if piece_name != "":
		var new := old.duplicate() if not old.is_empty() else {"dye": "#6b5a45", "dye2": "#6b5a45", "cloth": cloth("wool"), "cloth2": cloth("wool")}
		new.piece = piece_name
		if old.is_empty() and place in ["top", "socks", "front", "neck"]:
			new.dye = "#cfc6b2"
			new.dye2 = new.dye
			new.cloth = cloth("linen")
			new.cloth2 = new.cloth
		if place in ["feet", "waist", "strap"] and old.is_empty():
			new.dye = "#3a2a1c"
			new.dye2 = new.dye
			new.cloth = cloth("leather")
			new.cloth2 = new.cloth
		wears.append(new)
	look.shape.wears = wears


## Man or woman: the same person otherwise; clothes the other doesn't have are changed for what they do.
static func set_female(look: Dictionary, female: bool) -> void:
	if look.shape.female == female:
		return
	look.shape.female = female
	if female:
		look.shape.beard = ""
	for place: String in PLACES:
		var w := piece_at(look, place)
		if not w.is_empty() and not w.piece in pieces_for(place, female):
			put_on(look, place, {"top": "shirt", "vest": "waistcoat", "legs": "breeches", "hat": "cap"}.get(place, ""))
	set_skin(look)


## The skin picture that fits their forebears, age and sex.
static func set_skin(look: Dictionary, family := -1) -> void:
	var old: float = look.shape.sliders.get("old", 0.2)
	var race := family if family >= 0 else int(look.skin.x) % 9 / 3
	var stage := 0 if old < 0.24 else (1 if old < 0.60 else 2)
	look.skin.x = (9 if look.shape.female else 0) + race * 3 + stage


static func complexion(look: Dictionary) -> int:
	return int(look.skin.x) % 9 / 3


## A person drawn from the hat: any trade, any forebears.
static func anybody(roll_seed: int, female: bool) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = roll_seed
	var roles := ["", "fisher", "captain", "pirate", "navigator", "trader", "woodcutter", "captain", "pirate"]
	return person("Anybody %d" % roll_seed, {"female": female, "role": roles[r.randi() % roles.size()], "rover": r.randf() < 0.6, "culture": ["harbour", "whitewash", "thatch", "northern"][r.randi() % 4], "wealth": r.randf()})


static func _hex(c: Variant) -> String:
	return "#" + (c as Color).to_html(false) if c is Color else str(c)


## As plain JSON, for the save file.
static func to_save(look: Dictionary) -> Dictionary:
	var wears: Array = look.shape.wears.map(func(w: Dictionary) -> Dictionary: return {"piece": w.piece, "dye": _hex(w.dye), "dye2": _hex(w.get("dye2", w.dye)), "cloth": w.get("cloth", 0), "cloth2": w.get("cloth2", 0), "pattern": w.get("pattern", 0)})
	return {"seed": look.get("seed", 0), "tall": look.tall, "skin": [look.skin.x, look.skin.y, look.skin.z, look.skin.w], "marks": [look.marks.x, 0.0, look.marks.z, look.marks.w], "hair_tone": _hex(look.hair_tone), "grey": look.hair_tone.a,
		"eye_tone": _hex(look.eye_tone), "tone": _hex(look.tone), "shape": {"female": look.shape.female, "sliders": look.shape.sliders.duplicate(), "hair": look.shape.hair, "beard": look.shape.beard, "brow": look.shape.brow, "queue": look.shape.queue, "wears": wears}}


static func _num(v: Variant, lo: float, hi: float, other: float) -> float:
	return clampf(float(v), lo, hi) if (v is float or v is int) and is_finite(float(v)) else other


static func _colour(v: Variant, other: Color) -> Color:
	return Color.from_string(v, other) if v is String else other


## From a save file. Anything missing or wrong becomes your usual look's value: a broken file never breaks the game.
static func from_save(d: Variant) -> Dictionary:
	var out := yours()
	if not d is Dictionary or not d.get("shape") is Dictionary:
		return out
	var s: Dictionary = d.shape
	out.shape.female = s.get("female") == true
	out.tall = _num(d.get("tall"), 0.88, 1.12, 1.0)
	out.seed = int(_num(d.get("seed"), -9e15, 9e15, 0.0))
	var four := func(v: Variant, i: int, hi: float, other: float) -> float: return _num(v[i], 0.0, hi, other) if v is Array and v.size() == 4 else other
	out.skin = Vector4(four.call(d.get("skin"), 0, 17.0, 0.0), four.call(d.get("skin"), 1, 1.0, 0.3), four.call(d.get("skin"), 2, 1.0, 0.0), four.call(d.get("skin"), 3, 1.0, 0.0))
	out.marks = Vector4(four.call(d.get("marks"), 0, 1.0, 0.2), 0.0, four.call(d.get("marks"), 2, 1.0, 0.2), four.call(d.get("marks"), 3, 1.0, 0.0))
	var hair := _colour(d.get("hair_tone"), out.hair_tone)
	out.hair_tone = Color(hair.r, hair.g, hair.b, _num(d.get("grey"), 0.0, 1.0, 0.0))
	out.eye_tone = _colour(d.get("eye_tone"), out.eye_tone)
	out.tone = _colour(d.get("tone"), out.tone)
	out.shape.hair = s.hair if s.get("hair") in HAIRS else ""
	out.shape.beard = s.beard if s.get("beard") in BEARDS and not out.shape.female else ""
	out.shape.brow = int(_num(s.get("brow"), 0.0, 12.0, 1.0))
	out.shape.queue = s.get("queue") == true
	var known := FACE + ["african", "asian", "old", "eye_bags", "laugh_lines", "chin_cleft"] + BODY_SLIDERS.map(func(b: Array) -> String: return b[0])
	out.shape.sliders = {}
	if s.get("sliders") is Dictionary:
		for k: Variant in s.sliders:
			if k is String and k in known:
				out.shape.sliders[k] = _num(s.sliders[k], -1.0, 1.0, 0.0)
	var wears: Array = []
	var had := {}
	for w: Variant in s.get("wears", []) if s.get("wears") is Array else []:
		if not w is Dictionary or not w.get("piece") is String:
			continue
		for place: String in PLACES:
			if w.piece != "" and w.piece in pieces_for(place, out.shape.female) and not had.has(place):
				had[place] = true
				var most := float(cfg().cloths.size() - 1)
				wears.append({"piece": w.piece, "dye": _hex(_colour(w.get("dye"), Color("#6b5a45"))), "dye2": _hex(_colour(w.get("dye2"), Color("#6b5a45"))), "cloth": int(_num(w.get("cloth"), 0.0, most, 0.0)), "cloth2": int(_num(w.get("cloth2"), 0.0, most, 0.0)), "pattern": int(_num(w.get("pattern"), 0.0, PATTERNS.size() - 1.0, 0.0))})
	out.shape.wears = wears
	for must: Array in [["top", "shirt"], ["legs", "breeches"]]:  # nobody goes about without these
		if not had.has(must[0]):
			put_on(out, must[0], must[1])
	return out
