extends RefCounted
## The sailing lesson (2026-12-26, developer: "a lesson of how to navigate"), pure: its steps, and whether what you are doing
## with the boat right now is what the step asks for. src/view/guide.gd watches the boat and says the lines.
## Facts: {aboard, helm, speed (m/s), angle (deg: 0 the wind behind you .. 180 in your teeth), trim (0 out .. 1 in),
## best (the trim that suits this angle), side (-1 / 1: which side the wind comes over), moored, ashore}.

## id, title, what the tracker shows ({key} = the key for an action), what the teacher says, seconds to hold it, what glows
const STEPS := [
	{"id": "board", "title": "Go aboard", "text": "Your boat lies at the dock. Stand by her and press {interact}.", "say": "First thing: get aboard. I'll come with you.", "hold": 0.0, "glow": ""},
	{"id": "off", "title": "Cast off", "text": "Hold {move_forward} to set sail, and steer with {move_left} and {move_right}. Get clear of the dock.", "say": "Sail up, and hold it. She answers slowly at first: give her a moment.", "hold": 2.0, "glow": ""},
	{"id": "beam", "title": "Find the wind", "text": "The blue needle on the rose points where the wind is going. Turn until it lies straight across you: wind on the beam. She is fastest there.", "say": "Feel that on your cheek? Turn her till the wind comes straight over the side. That's where she flies.", "hold": 3.0, "glow": "rose"},
	{"id": "trim", "title": "Trim the sail", "text": "The gold mark by the rose is your sail. Haul it in with {trim_in}, ease it with {trim_out}, until it stands in the pale field.", "say": "Now the sail. Too far out and it flogs, too far in and it stalls. Put it right in the middle of the good part.", "hold": 3.0, "glow": "trim"},
	{"id": "run", "title": "Run before it", "text": "Turn until the wind is behind you and ease the sail well out ({trim_out}).", "say": "Bear away! Wind at your back, sail right out. Slower than you'd think, but steady.", "hold": 3.0, "glow": "trim"},
	{"id": "irons", "title": "Into its teeth", "text": "Now turn her straight into the wind, and see what happens.", "say": "Now do something foolish: point her straight at the wind.", "hold": 2.0, "glow": "rose"},
	{"id": "beat", "title": "Beat against it", "text": "To get upwind you go in zigzags. Turn off until she draws, sail hauled in close: first with the wind over one side...", "say": "See? Dead. No ship sails into the wind. You sneak up on it: as close as she'll bear, sail hard in.", "hold": 3.0, "glow": "trim"},
	{"id": "tack", "title": "Go about", "text": "...then turn her bow through the wind, and do the same on the other side. That is a tack.", "say": "Now go about! Bow right through the wind, and off on the other side.", "hold": 3.0, "glow": "trim"},
	{"id": "home", "title": "Bring her in", "text": "Back to the dock: let go {move_forward} well before it, come alongside gently, and press {interact}.", "say": "That's all there is to it; the rest is years. Take us in. Gently, I like that dock.", "hold": 0.0, "glow": ""},
]


static func index(id: String) -> int:
	for i in STEPS.size():
		if STEPS[i].id == id:
			return i
	return -1


## Is this step's thing happening now? `first_side` = the side the wind was on for the first leg of the beat.
static func doing(id: String, f: Dictionary, first_side := 0.0) -> bool:
	var sailing: bool = f.get("aboard", false) and f.get("helm", true)
	var angle := float(f.get("angle", 90.0))
	var speed := float(f.get("speed", 0.0))
	var trimmed := absf(float(f.get("trim", 0.5)) - float(f.get("best", 0.5))) < 0.14
	match id:
		"board":
			return f.get("aboard", false)
		"off":
			return sailing and speed > 1.6
		"beam":
			return sailing and angle > 68.0 and angle < 116.0 and speed > 1.0
		"trim":
			return sailing and trimmed and angle < 145.0 and speed > 1.0
		"run":
			return sailing and angle < 42.0 and trimmed and speed > 1.0
		"irons":
			return sailing and angle > 158.0
		"beat":
			return sailing and angle > 112.0 and angle < 146.0 and trimmed and speed > 1.2
		"tack":
			return sailing and angle > 112.0 and angle < 146.0 and trimmed and speed > 1.2 and float(f.get("side", 0.0)) != first_side
		"home":
			return f.get("moored", false) and not f.get("aboard", false)
	return false


## A word about what is wrong, when they have been at it for a while ("" = nothing useful to say).
static func help(id: String, f: Dictionary) -> String:
	var angle := float(f.get("angle", 90.0))
	var out := float(f.get("trim", 0.5)) < float(f.get("best", 0.5)) - 0.14
	var in_ := float(f.get("trim", 0.5)) > float(f.get("best", 0.5)) + 0.14
	match id:
		"beam":
			return "You're running before it. Turn away from where the needle points." if angle <= 68.0 else ("You're too close to the wind. Turn off, the way the needle points." if angle >= 116.0 else "Keep her there.")
		"trim", "run", "beat", "tack":
			if id == "run" and angle >= 42.0:
				return "Turn the way the needle points: the wind behind you."
			if id in ["beat", "tack"] and angle <= 112.0:
				return "Closer. Turn up towards the wind, against the needle."
			if id in ["beat", "tack"] and angle >= 146.0:
				return "Too close, she's stopping. Off a little."
			if id == "tack" and not out and not in_:
				return "Right idea, wrong side. Turn her bow through the wind and out the other side."
			return "The sail's too far out. Haul it in." if out else ("The sail's in too hard. Ease it." if in_ else "")
		"irons":
			return "Against the needle. Straight into it."
		"off":
			return "Hold it down, and keep her pointed away from the dock."
	return ""
