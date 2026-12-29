extends RefCounted
## How a person's character shows in the way they walk and stand (replaces body_life.gd, 2026-12-25): their own walk,
## their own pace, tired or nervous or stiff or bored on their feet, and what shows on their face. Pure: the game says
## what is going on, this says what to tell the body (src/view/rig.gd manner / mood). No random draws.

const Traits := preload("res://src/sim/traits.gd")

const Temper := preload("res://src/sim/temper.gd")
var _temper := ""
var who := ""
var traits := {}
var role := ""
var old := 0.0  ## 0..1


func _init(name := "", its_traits := {}, its_role := "", age := 0.3) -> void:
	who = name
	traits = its_traits
	role = its_role
	old = age


func _roll(what: String, n: int) -> int:
	return posmod(hash(who + "/" + what), n)


## Their walk: a clip of the motion library ("" = the usual one). hurt 0..1, hour of the day.
func gait(hurt: float, hour: float, on_duty := false) -> String:
	if hurt > 0.62:
		return "walk_injured"
	if on_duty:
		return "walk_formal"
	if role in ["pirate", "thug", "fisher"] and (hour >= 21.0 or hour < 4.0) and Traits.of(traits, "patience") < 0.45:
		return "walk_drunk"
	if old > 0.72:
		return "walk_sore"
	if Traits.of(traits, "pride") > 0.76:
		return "walk_cool"
	if Traits.of(traits, "energy") < 0.22:
		return "stroll_1"
	if Traits.of(traits, "humor") > 0.8 and Traits.of(traits, "energy") > 0.5:
		return "walk_relaxed"
	return ["", "walk_1", "walk_2", "walk_3"][_roll("walk", 4)]


## How briskly they go about: x their walking speed. Rain hurries them, a slope slows them, age too.
func pace(rain: float, uphill: float, hour: float, times := 0.0) -> float:
	var p := lerpf(0.80, 1.16, Traits.of(traits, "energy")) * (1.0 - 0.22 * old) * (1.0 + 0.14 * minf(times, 0.0))  # (the hungry drag their feet)
	p *= lerpf(1.0, 1.55, clampf(rain * 1.4, 0.0, 1.0))
	p *= clampf(1.0 - uphill * 0.7, 0.6, 1.1)
	if hour >= 22.0 or hour < 5.0:
		p *= 1.12  # nobody dawdles in the dark
	return p


## How they stand about. danger = something to be afraid of near; tired 0..1.
func rest(danger: bool, tired: float, on_duty: bool, fighting: String) -> String:
	if fighting != "":
		return fighting
	if danger:
		return "nervous"
	if on_duty:
		return "stiff"
	if tired > 0.75 or old > 0.85:
		return "tired"
	if _temper == "":
		_temper = Temper.of(traits)
	return str(Temper.all()[_temper].rest)


## What shows on their face at rest or in company: [smile, frown, anger, fear].
func face(opinion: float, danger: bool, fighting: bool, in_company: bool, hurt: float, times := 0.0) -> Array:
	var smile := (0.10 if in_company else 0.0) + 0.42 * maxf(Traits.of(traits, "humor") - 0.35, 0.0) + 0.5 * clampf(opinion / 60.0, 0.0, 1.0)
	var anger := 0.75 if fighting else 0.55 * clampf(-opinion / 50.0, 0.0, 1.0)
	var frown := 0.30 * maxf(0.5 - Traits.of(traits, "humor"), 0.0) + 0.3 * clampf(-opinion / 60.0, 0.0, 1.0) + 0.4 * hurt + 0.45 * maxf(-times, 0.0)
	smile = maxf(smile * (1.0 + minf(times, 0.0)) + 0.08 * maxf(times, 0.0), 0.0)  # (hard times show on every face)
	var fear := (0.85 if danger else 0.0) * (1.15 - Traits.of(traits, "bravery"))
	if anger > 0.3 or fear > 0.3:
		smile = 0.0
	return [clampf(smile, 0.0, 1.0), clampf(frown, 0.0, 1.0), clampf(anger, 0.0, 1.0), clampf(fear, 0.0, 1.0)]
