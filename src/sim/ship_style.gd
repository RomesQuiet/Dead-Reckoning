extends RefCounted
## How your own ship looks (2026-12-26, developer: "add a personalization and upgrade part of the boats"): her paint, her
## sails, the carving at her bow and her name. Pure: choices, prices, checking a saved one. Painted by
## src/view/ship_model.gd, chosen on src/view/menu/ship_screen.gd at a shipyard. Colours a ship's painter had (docs/STYLE.md).

const HULLS := ["#5f4530", "#7a5a3a", "#3a2a22", "#22201f", "#4b2a22", "#34455f", "#39483a", "#6b6458", "#8a7a60"]
const STRAKES := ["#93703f", "#c9a24a", "#d8cfb8", "#7c3029", "#2f3f58", "#4a5a40", "#2a2422", "#5f4530"]
const TRIMS := ["#b39254", "#d8cfb8", "#7c3029", "#2b211a", "#34455f", "#6b6458"]
const WALES := ["#2b211a", "#14110f", "#4a3322", "#3a2018"]
const INSIDES := ["#8a5a35", "#7c2b22", "#a5956f", "#4b5a48", "#5d6a78"]
const SAILS := ["#e6dcc4", "#f0ead8", "#b9855a", "#8a3b2c", "#3d3a38", "#c9b98e", "#55657a"]
const SECONDS := ["#7c3029", "#34455f", "#2b2624", "#39483a", "#a5803a", "#e6dcc4"]
const SAIL_LOOKS := {"plain": "Plain", "stripes": "Stripes, up and down", "bands": "Bands, across", "flag": "Your flag, painted on"}
const FIGURES := {"": "A plain curl", "scroll": "Carved scrolls", "eagle": "An eagle", "serpent": "A sea serpent"}
const COLOURS := {"hull": HULLS, "strake": STRAKES, "trim": TRIMS, "wale": WALES, "inside": INSIDES, "sail": SAILS, "sail2": SECONDS}
const NAME_MAX := 16
## coins for each metre of her: what a change costs (one painter's bill, however many brushes)
const PRICES := {"paint": 55.0, "canvas": 110.0, "figure": 260.0}
const NAME_PRICE := 400


static func fresh() -> Dictionary:
	return {"hull": HULLS[0], "strake": STRAKES[0], "trim": TRIMS[0], "wale": WALES[0], "inside": INSIDES[0], "sail": SAILS[0], "sail2": SECONDS[0], "sail_look": "plain", "figure": "scroll", "name": ""}


## A name fit for a stern: letters, digits, spaces and a few signs, no longer than NAME_MAX.
static func clean_name(v: Variant) -> String:
	if not v is String:
		return ""
	var out := ""
	for c: String in (v as String).strip_edges():
		if c.to_upper() != c.to_lower() or c.is_valid_int() or c in [" ", "'", "-", "."]:
			out += c
	return out.left(NAME_MAX).strip_edges()


## A saved (or hand-edited) look with anything impossible put right.
static func clean(v: Variant) -> Dictionary:
	var out := fresh()
	if not v is Dictionary:
		return out
	for part: String in COLOURS:
		var c: Variant = v.get(part)
		if c is String and (c as String).is_valid_html_color():
			out[part] = "#" + Color(c).to_html(false)
	if v.get("sail_look") is String and SAIL_LOOKS.has(v.sail_look):
		out.sail_look = v.sail_look
	if v.get("figure") is String and FIGURES.has(v.figure):
		out.figure = v.figure
	out.name = clean_name(v.get("name"))
	return out


## What the yard asks for turning `was` into `now` on a ship this long.
static func price(was: Dictionary, now: Dictionary, length: float) -> int:
	var sum := 0.0
	if ["hull", "strake", "trim", "wale", "inside"].any(func(p: String) -> bool: return was[p] != now[p]):
		sum += float(PRICES.paint) * length
	if was.sail != now.sail or was.sail_look != now.sail_look or (now.sail_look in ["stripes", "bands"] and was.sail2 != now.sail2):
		sum += float(PRICES.canvas) * length
	if was.figure != now.figure:
		sum += float(PRICES.figure) * length
	if was.name != now.name and now.name != "":
		sum += NAME_PRICE
	return int(round(sum / 10.0) * 10.0)


## What ship_model.gd is told: the look with what has been fitted to her ({} = as the yard painted her).
static func dressed(look: Dictionary, levels: Dictionary, flag: Texture2D = null) -> Dictionary:
	var out := look.duplicate()
	out.plating = int(levels.get("plating", 0))
	out.sails_up = int(levels.get("sails", 0))
	out.rigging = int(levels.get("rigging", 0))
	out.rudder = int(levels.get("rudder", 0))
	if flag:
		out.emblem = flag
	return out
