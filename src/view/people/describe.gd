extends RefCounted
## What somebody looks like, in words, out of what they really wear (looks.gd): "a woman of about thirty, red hair in a braid, a blue skirt
## and a white cap". For notices, for whoever is asked, and for knowing somebody by it. Static.

const Looks := preload("res://src/view/people/looks.gd")
const COLORS := {"linen": "pale", "white": "white", "indigo": "blue", "madder": "red", "ochre": "yellow", "green": "green", "brown": "brown", "grey": "grey", "black": "black", "plum": "purple", "hide": "brown", "straw": "straw", "navy": "dark blue", "facing": "red", "braid": "gold", "pipe": "white"}
const PIECES := {"coat": "coat", "jacket": "jacket", "waistcoat": "waistcoat", "bodice": "bodice", "skirt": "skirt", "apron": "apron", "sash": "sash", "kerchief": "neckerchief", "tricorn": "three-cornered hat", "bicorne": "two-cornered hat", "straw": "straw hat", "cap": "cap", "bandana": "headscarf", "mobcap": "bonnet", "shirt": "shirt", "shirt_rolled": "shirt with rolled sleeves", "chemise": "blouse"}
## What one notices first.
const FIRST := ["coat", "jacket", "tricorn", "bicorne", "straw", "bandana", "cap", "mobcap", "apron", "waistcoat", "bodice", "sash", "kerchief", "skirt", "shirt_rolled", "shirt", "chemise"]
const HAIR := {"ponytail01": "in a ponytail", "long01": "worn long", "braid01": "in a braid", "bob02": "cut to the chin", "afro01": "in tight curls"}
const BEARDS := {"moustache": "a moustache", "goatee": "a pointed beard", "sideburns": "side whiskers", "beard_short": "a short beard", "beard_full": "a full beard", "beard_long": "a long beard"}

static var _dyes := {}
static var _kept := {}


static func _t(s: String) -> String:
	return str(TranslationServer.translate(s))


static func color(hex: String) -> String:
	if _dyes.is_empty():
		for name: String in Looks.cfg().dyes:
			for h: String in Looks.cfg().dyes[name]:
				_dyes[h.to_lower()] = COLORS.get(name, name)
	return _dyes.get(hex.to_lower(), "")


## {sex: "man"/"woman", age: words, hair: "red", hair_words, beard: "" or words, wears: [["blue", "coat"], ...], bald, tall: "tall"/"short"/""}.
static func of(npc: Node) -> Dictionary:
	if _kept.has(npc.id):
		return _kept[npc.id]
	var gen := npc.get_tree().get_first_node_in_group("world_gen")
	var home: String = npc.home_island if npc.aboard else npc.island
	return from(str(npc.id), Looks.of_stats(npc._stats, gen.culture_of(home) if gen else "", gen.ways_of(home) if gen else {}), str(npc.real_name), str(npc._stats.get("model", "")).get_file().begins_with("Female"))


static func from(id: String, look: Dictionary, name: String, woman: bool) -> Dictionary:
	if _kept.has(id):
		return _kept[id]
	if _kept.size() > 400:
		_kept.clear()
	var old: float = float(look.shape.sliders.get("old", 0.3))
	var out := {"sex": "woman" if woman else "man", "years": 20 + int(old * 55.0), "wears": [], "beard": "" if woman else str(BEARDS.get(look.shape.beard, "")), "tall": "tall" if float(look.tall) > 1.028 else ("short" if float(look.tall) < 0.972 else "")}
	out.age = "young" if old < 0.12 else ("about %s" % ["thirty", "thirty", "forty", "forty", "fifty", "fifty", "sixty"][clampi(int(old * 7.0), 0, 6)] if old < 0.75 else "old")
	var tone: Color = look.hair_tone
	var tint := "black"
	for k: String in Looks.cfg().hair:
		if k != "dark" and (Looks.cfg().hair[k] as Array).any(func(h: String) -> bool: return Color(h).is_equal_approx(Color(tone.r, tone.g, tone.b))):
			tint = k
	out.hair = "grey" if tone.a > 0.55 else str(tint)
	out.bald = str(look.shape.hair) == "" and look.skin.w < 0.5
	out.hair_words = _t("bald") if out.bald else ((_t("%s hair") % _t(out.hair)) + ((" " + _t(HAIR[look.shape.hair])) if HAIR.has(look.shape.hair) else ""))
	for piece: String in FIRST:
		for w: Dictionary in look.shape.wears:
			if w.piece == piece and out.wears.size() < 2:
				out.wears.append([color(str(w.dye)), PIECES[piece]])
	_kept[id] = out
	return out


## "a tall woman of about thirty, red hair in a braid, wears a blue coat and a white cap"
static func words(npc: Node) -> String:
	return line(of(npc))


static func line(d: Dictionary) -> String:
	var who := _t("a %s%s") % [(_t(d.tall) + " ") if d.tall != "" else "", _t(d.sex)]
	if d.age in ["young", "old"]:
		who = _t("%s %s%s") % [_t("an") if d.age == "old" else _t("a"), _t(d.age), (" " + _t(d.sex))]
	else:
		who += " " + _t("of %s") % _t(d.age)
	var worn: Array = d.wears.map(func(w: Array) -> String: return _t("a %s%s") % [(_t(w[0]) + " ") if w[0] != "" and not (w[0] == "straw") else "", _t(w[1])])
	return who + ", " + d.hair_words + ((" " + _t("and %s") % _t(d.beard)) if d.beard != "" else "") + ((", " + _t("wears %s") % _t(" and ").join(worn)) if not worn.is_empty() else "")


## One line's description against somebody: how many of its words fit, or -1 if one does not. ("a guy with a red beard")
static func fits(d: Dictionary, said: String) -> int:
	var n := 0
	var s := " " + said.to_lower() + " "
	var says := func(rx: String) -> RegExMatch: return RegEx.create_from_string("\\b(%s)\\b" % rx).search(s)
	if says.call("woman|lady|girl"):
		if d.sex != "woman": return -1
		n += 1
	elif says.call("man|guy|fellow|boy|bloke|chap"):
		if d.sex != "man": return -1
		n += 1
	if says.call("beard|bearded"):
		if not str(d.beard).contains("beard"): return -1
		n += 2
	if says.call("moustache|mustache"):
		if not str(d.beard).contains("moustache"): return -1
		n += 2
	if says.call("bald"):
		if not d.bald: return -1
		n += 2
	if says.call("old|grey haired|gray"):
		if d.age != "old" and d.hair != "grey": return -1
		n += 1
	if says.call("tall"):
		if d.tall != "tall": return -1
		n += 1
	var tint: RegExMatch = RegEx.create_from_string("\\b(red|black|brown|fair|blonde?|grey|gray|dark)( |-)(hair(ed)?|beard)\\b").search(s)
	if tint:
		var c: String = {"blond": "fair", "blonde": "fair", "gray": "grey", "dark": "black"}.get(tint.get_string(1), tint.get_string(1))
		if d.hair != c: return -1
		n += 2
	for m: RegExMatch in RegEx.create_from_string("\\b(blue|red|yellow|green|brown|grey|gray|black|white|purple|pale)? ?(coat|jacket|waistcoat|skirt|apron|sash|neckerchief|hat|cap|headscarf|bonnet|shirt|blouse|bodice)\\b").search_all(s):
		var hit := false
		for w: Array in d.wears:
			if str(w[1]).contains(m.get_string(2)) and (m.get_string(1) == "" or str(w[0]).contains(m.get_string(1).replace("gray", "grey"))):
				hit = true
		if not hit: return -1
		n += 2
	return n
