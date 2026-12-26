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
	var coins := int(f.get("coins", 0))
	if coins >= 60000 and str(f.get("ship", "")) == "boat":
		return "You can pay for a real ship: every dock sells a sloop, and a shipyard builds one cheaper."
	if coins >= 3000 and int(f.get("crew", 1)) == 0:
		return "You have coins for a hand: talk to people (%s) and ask one to sail with you. A crew trims the sails and mans the guns." % keys.talk
	if coins >= 2500 and not f.get("named", true):
		return "A shipyard paints your boat, puts her name on her stern and fits better sails, rudder and guns."
	if not f.get("flag", true) and int(f.get("level", 0)) >= 3:
		return "People begin to know your face. Raise a flag of your own (Esc, Character), or ask a Marine or a pirate captain to take you in."
	return "Ask people for work (%s), take a job from a notice board, or sail to an island you haven't seen (%s)." % [keys.talk, keys.map]
