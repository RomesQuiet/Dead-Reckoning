extends RefCounted
## "What now?" for a player with no mission (developer, 2026-12-16: "I don't know what to do"). Pure: the HUD hands
## over plain facts, this picks ONE next step. f = {talks, board_near, sailed, coins}; keys = {talk, interact, map}.


static func next(f: Dictionary, keys: Dictionary) -> String:
	if int(f.get("talks", 0)) == 0:
		return "Walk up to someone and press %s to talk. Ask \"Anything I can help with?\" for paid work." % keys.talk
	if f.get("board_near", false):
		return "A notice board is close: %s to read jobs, wanted crews and treasure rumours." % keys.interact
	if float(f.get("sailed", 0.0)) < 200.0:
		return "Your boat waits at the dock: %s to board it. Open the map (%s) and pick an island to sail to." % [keys.interact, keys.map]
	if int(f.get("coins", 0)) >= 3000:
		return "You have coins: a shipyard sells bigger ships, and a crew can be hired by talking (%s)." % keys.talk
	return "Ask people for work (%s), take a job from a notice board, or sail to an island you haven't seen (%s)." % [keys.talk, keys.map]
