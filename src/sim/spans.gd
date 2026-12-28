extends RefCounted
## A stopwatch for single slow moments (2026-12-28): the world's bigger jobs say how long they took, tests/probe_smooth.gd prints them
## beside each slow frame. Off in the game: then it costs one look at a flag.

static var on := false
static var frame: Array[String] = []  ## what this frame was busy with


static func start() -> int:
	return Time.get_ticks_usec() if on else 0


static func add(name: String, since: int) -> void:
	if on and Time.get_ticks_usec() - since > 700:
		frame.append("%s %.1f" % [name, (Time.get_ticks_usec() - since) / 1000.0])
