extends RefCounted
## Who makes you out, and who hears you (ADR-012). Pure: the game says how things stand, this says how much of you they get.

const REACH := 26.0  ## metres at which somebody standing in broad daylight is just made out as doing something wrong
const KNOWN := 0.34  ## seen better than this they know who it was
const STEP := {"wood": 1.25, "stone": 1.15, "dirt": 0.9, "sand": 0.7, "grass": 0.65, "water": 1.5}


## 0 = nothing of you .. 1 = plain as day. ahead = how much you are in front of them (1 = straight ahead, 0 = beside, -1 = behind).
static func sight(d: float, ahead: float, light: float, crouched: bool, cover: float, speed: float) -> float:
	var cone := 1.0 if ahead > 0.4 else (0.5 if ahead > -0.05 else 0.0)
	if d < 1.1 and speed > 1.2:
		cone = maxf(cone, 0.6)  # (they feel somebody at their back)
	if cone == 0.0:
		return 0.0
	var reach := REACH * lerpf(0.30, 1.0, clampf(light, 0.0, 1.0)) * (0.62 if crouched else 1.0) * (1.0 - 0.78 * clampf(cover, 0.0, 1.0) * (1.0 if crouched else 0.25)) * (1.15 if speed > 4.5 else (0.85 if speed < 0.3 else 1.0))
	return cone * sqrt(clampf(1.0 - d / maxf(reach, 1.6), 0.0, 1.0))


## How light it is where you stand: night 0..1, metres to the nearest lamp, under a roof.
static func light(night: float, lamp: float, inside: bool, rain: float) -> float:
	var l := lerpf(1.0, 0.16, clampf(night, 0.0, 1.0)) * (0.7 if inside else 1.0) * (1.0 - 0.25 * clampf(rain, 0.0, 1.0))
	return maxf(l, 0.85 * clampf(1.0 - (lamp - 2.5) / 6.0, 0.0, 1.0))


## Metres your steps carry.
static func noise(speed: float, crouched: bool, ground: String, rain: float, agility := 0) -> float:
	if speed < 0.4:
		return 0.0
	var far := 2.0 if crouched else (6.0 if speed < 5.0 else 13.0)
	return far * float(STEP.get(ground, 1.0)) * (1.0 - 0.45 * clampf(rain, 0.0, 1.0)) * maxf(1.0 - 0.02 * agility, 0.6)


## How sure they are, a moment later: up by how well they see (quicker for soldiers), slowly down again.
static func alert(now: float, seen: float, delta: float, soldier: bool) -> float:
	if seen > 0.03:
		return minf(now + delta * (0.25 + 1.5 * seen) * (1.5 if soldier else 1.0), 1.0)
	return maxf(now - delta * 0.10, 0.0)


## Does your hand in their pocket go unfelt? roll 0..1. Busy or drowsy people feel less, the cunning more.
static func unfelt(traits: Dictionary, busy: bool, agility: int, practice: int, roll: float) -> bool:
	var chance := 0.66 + (0.16 if busy else 0.0) + 0.015 * agility + minf(0.006 * practice, 0.12) - 0.28 * (float(traits.get("cunning", 0.5)) - 0.4)
	return roll < clampf(chance, 0.15, 0.96)
