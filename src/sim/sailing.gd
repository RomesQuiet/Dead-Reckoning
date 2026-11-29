extends RefCounted
## Sailing rules (pure). Wind = a Vector2 on the ground plane (x, z) pointing where the wind BLOWS TO,
## length = strength 0..1. Angle 0 = sailing straight downwind, 180 = straight into the wind.
## Trim: 0 = sail eased all the way out (right for downwind), 1 = pulled all the way in (close to the wind).


## Smooth, seeded wind that drifts over the day. Same seed + time = same wind.
static func wind_at(world_seed: int, minutes: float) -> Vector2:
	var base := float(posmod(world_seed, 3600)) / 3600.0 * TAU
	var angle := base + sin(minutes / 180.0) * 0.8 + sin(minutes / 47.0) * 0.3
	var strength := 0.65 + 0.35 * sin(minutes / 120.0 + float(posmod(world_seed, 7)))
	return Vector2(cos(angle), sin(angle)) * strength


## Degrees between where the boat points and where the wind blows to (0 = downwind, 180 = into it).
static func wind_angle(forward: Vector2, wind: Vector2) -> float:
	if wind.length() < 0.001 or forward.length() < 0.001:
		return 90.0
	return rad_to_deg(acos(clampf(forward.normalized().dot(wind.normalized()), -1.0, 1.0)))


## How well the hull sails at this angle (0..1), blended between the data's polar points.
static func polar_at(polar: Array, angle: float) -> float:
	for i in range(1, polar.size()):
		if angle <= polar[i][0]:
			var a: Array = polar[i - 1]
			var b: Array = polar[i]
			return lerpf(a[1], b[1], (angle - a[0]) / maxf(b[0] - a[0], 0.001))
	return polar[-1][1]


## The trim that works best at this angle, and how good a given trim is (0.2 .. 1).
static func ideal_trim(angle: float) -> float:
	return clampf(angle / 150.0, 0.0, 1.0)


static func trim_efficiency(trim: float, angle: float) -> float:
	return clampf(1.0 - absf(trim - ideal_trim(angle)) * 1.6, 0.2, 1.0)


## Target forward speed with the sail up. Never below rowing speed, so you can't get stuck.
static func target_speed(boat: Dictionary, forward: Vector2, wind: Vector2, trim: float) -> float:
	var angle := wind_angle(forward, wind)
	var sail: float = boat.max_speed * polar_at(boat.polar, angle) * trim_efficiency(trim, angle) * wind.length()
	return maxf(sail, boat.row_speed)


## Hull damage from a crash: only the speed lost above a threshold hurts.
static func crash_damage(boat: Dictionary, speed_lost: float) -> int:
	return int(maxf(speed_lost - boat.damage_above_speed, 0.0) * boat.damage_per_speed)
