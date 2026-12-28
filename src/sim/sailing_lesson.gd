extends RefCounted
## The sailing lesson (2026-12-26, developer: "a lesson of how to navigate"), pure: its steps, and whether what you are doing
## with the boat right now is what the step asks for. src/view/guide.gd watches the boat and says the lines.
## Facts: {aboard, helm, speed (m/s), angle (deg: 0 the wind behind you .. 180 in your teeth), trim (0 out .. 1 in),
## best (the trim that suits this angle), side (-1 / 1: which side the wind comes over), moored, ashore}.

## 2026-12-27 (developer: "the navigation guide isn't understandable"): six steps in plain words, and cue() says at every moment which
## key to press now. No sailors' words (beam, tack, trim, haul): the old nine steps were full of them.

## id, title, what the tracker shows ({key} = the key for an action), what the teacher says, seconds to hold it, what glows
const STEPS := [
	{"id": "board", "title": "1. Get on your boat", "text": "Follow the gold mark to the dock. Stand next to your boat and press {interact}.", "say": "First, get on the boat. I'll come with you.", "hold": 0.0, "glow": ""},
	{"id": "off", "title": "2. Set off", "text": "Hold {move_forward} to sail forward. {move_left} and {move_right} steer. Get well away from the dock and the shore.", "say": "Hold it, and give her a moment. She starts slowly.", "hold": 1.0, "glow": ""},
	{"id": "beam", "title": "3. Use the wind", "text": "The wind pushes your boat. You go fastest when it blows from the SIDE. The blue arrow in the circle shows where it blows. Do what the big line says.", "say": "The wind does the work here. Turn until it hits you from the side: that's the fastest way.", "hold": 3.0, "glow": "rose"},
	{"id": "trim", "title": "4. Set the sail", "text": "The gold line next to the circle is your sail. Move it into the GREEN part and you go faster. The green part moves when you turn.", "say": "Now the sail. Put the gold line in the green, and feel her go.", "hold": 3.0, "glow": "trim"},
	{"id": "beat", "title": "5. Against the wind", "text": "RED on the circle is where the wind comes from. No boat can sail straight into it. Point your boat just beside the red. To get somewhere behind the red, go in zigzags: first past one side of it, then past the other.", "say": "See the red? Straight into it, you stop. Go beside it, in zigzags, and you get there.", "hold": 3.0, "glow": "rose"},
	{"id": "home", "title": "6. Back to the dock", "text": "Sail to the gold mark. Let go of {move_forward} when you are close, and press {interact} next to the dock.", "say": "That's all of it! Take us back to the dock. Slowly, please.", "hold": 0.0, "glow": ""},
]

const SLACK := 0.14  ## how far from the best the sail may be and still count as set


static func index(id: String) -> int:
	for i in STEPS.size():
		if STEPS[i].id == id:
			return i
	return -1


## Is this step's thing happening now?
static func doing(id: String, f: Dictionary) -> bool:
	var sailing: bool = f.get("aboard", false) and f.get("helm", true)
	var angle := float(f.get("angle", 90.0))
	var speed := float(f.get("speed", 0.0))
	var trimmed := absf(float(f.get("trim", 0.5)) - float(f.get("best", 0.5))) < SLACK
	match id:
		"board":
			return f.get("aboard", false)
		"off":
			return sailing and speed > 1.6 and float(f.get("clear", 999.0)) > 45.0
		"beam":
			return sailing and angle > 68.0 and angle < 116.0 and speed > 1.0
		"trim":
			return sailing and trimmed and angle < 145.0 and speed > 1.0
		"beat":
			return sailing and angle > 112.0 and angle < 146.0 and trimmed and speed > 1.2
		"home":
			return f.get("moored", false) and not f.get("aboard", false)
	return false


## What to do this very moment, in one short line with its key ("" = nothing to say). id "" = just sailing, after the lesson: only
## when something is wrong. good = you are doing it: keep it up.
static func cue(id: String, f: Dictionary) -> Dictionary:
	if not f.get("aboard", false) or not f.get("helm", true):
		return {}
	var angle := float(f.get("angle", 90.0))
	var side := float(f.get("side", 1.0))  # over 0: the wind blows towards your right hand
	var to_wind := "Hold {move_left}: turn left" if side > 0.0 else "Hold {move_right}: turn right"
	var from_wind := "Hold {move_right}: turn right" if side > 0.0 else "Hold {move_left}: turn left"
	var off := float(f.get("trim", 0.5)) - float(f.get("best", 0.5))
	var sail := "Hold {trim_in}: pull the sail in" if off < 0.0 else "Hold {trim_out}: let the sail out"
	if f.get("stuck", false):  # against a dock or a rock
		return {"text": "Stuck? Hold {move_back}: go backwards", "good": false}
	match id:
		"off":
			var sea := float(f.get("sea", 0.0))  # degrees to the open water, over 0 = on your right
			if float(f.get("speed", 0.0)) > 0.8 and absf(sea) > 25.0:
				return {"text": "Hold {move_right}: turn right" if sea > 0.0 else "Hold {move_left}: turn left", "good": false}
			return _good("Good! Hold {move_forward} and sail away from the dock") if float(f.get("speed", 0.0)) > 1.6 else {"text": "Hold {move_forward}: sail forward", "good": false}
		"beam":
			if angle <= 68.0:
				return {"text": to_wind, "good": false}
			if angle >= 116.0:
				return {"text": from_wind, "good": false}
			return _good("Good! Keep this direction") if doing(id, f) else {"text": "Hold {move_forward}: sail forward", "good": false}
		"trim":
			if angle >= 145.0:
				return {"text": from_wind, "good": false}
			if absf(off) >= SLACK:
				return {"text": sail, "good": false}
			return _good("Good! The sail is right") if doing(id, f) else {"text": "Hold {move_forward}: sail forward", "good": false}
		"beat":
			if angle <= 112.0:
				return {"text": to_wind, "good": false}
			if angle >= 146.0:
				return {"text": from_wind, "good": false}
			if absf(off) >= SLACK:
				return {"text": sail, "good": false}
			return _good("Good! Stay just beside the red") if doing(id, f) else {"text": "Hold {move_forward}: sail forward", "good": false}
		"", "home":
			if f.get("wants", false) and angle >= 152.0:
				return {"text": from_wind + ", away from the red", "good": false}
			if f.get("wants", false) and absf(off) >= 0.3 and not f.get("crewed", false):
				return {"text": sail, "good": false}
	return {}


static func _good(text: String) -> Dictionary:
	return {"text": text, "good": true}


## What the teacher says when you have been at it for a while without getting there ("" = nothing useful).
static func help(id: String, f: Dictionary) -> String:
	var angle := float(f.get("angle", 90.0))
	match id:
		"beam":
			return "The wind should hit you from the side. Turn a bit more." if angle <= 68.0 or angle >= 116.0 else ""
		"trim":
			return "Watch the gold line. It has to be in the green."
		"beat":
			if angle >= 146.0:
				return "You're in the red: that's straight into the wind. Turn away from it."
			return "Closer to the red, but not into it." if angle <= 112.0 else "Direction is fine. Now the sail: gold line in the green."
		"off":
			return "Keep holding it down, and steer away from the dock."
	return ""
