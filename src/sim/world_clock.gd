extends RefCounted
## In-game time, counted in game minutes since day 1, 00:00. Pure: the World autoload advances it.

var minutes: float = 0.0
var rate: float = 1.0  ## game minutes per real second


func _init(start_day: int = 1, start_hour: float = 8.0, minutes_per_second: float = 1.0) -> void:
	minutes = (start_day - 1) * 1440.0 + start_hour * 60.0
	rate = minutes_per_second


func advance(real_seconds: float) -> void:
	minutes += real_seconds * rate


func day() -> int:
	return int(minutes / 1440.0) + 1


func hour() -> float:  ## 0.0 .. 23.99
	return fmod(minutes, 1440.0) / 60.0


func is_night() -> bool:
	return hour() >= 21.0 or hour() < 6.0


func text() -> String:
	var h := hour()
	return "Day %d  %02d:%02d" % [day(), int(h), int(fmod(h, 1.0) * 60.0)]
