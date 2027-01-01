extends RefCounted
## The first morning in the start town (2026-12-28, developer: "introduce way more mechanics in the start town, make it more
## interesting, only then teach sailing, then the next island, and stop the guide"). Pure: the steps in their order, and which one
## is due for these facts. src/view/guide.gd collects the facts, trains with you and says the lines. One story: a brute has taken
## the teacher's purse; everything you learn is for getting it back. {who} = the teacher, {key} = the key of an action.

## id, title, what the tracker shows, what the teacher says as it begins, long = seconds ashore after which it lets you go on anyway
## (0 = it waits), drill = the kind of practice.
const STEPS := [
	{"id": "hit", "title": "Show me your fists", "text": "Practise with {who}. Strike with {attack}, three times. Then one heavy blow with {heavy}: it breaks a guard. {lock_on} keeps your eyes on one opponent.", "say": "You can hardly stand. Let me see what you have left. Come on, hit me, I can take it.", "long": 75, "drill": "hit"},
	{"id": "parry", "title": "Gold: parry", "text": "Watch {who}'s hands. A GOLD light grows as they wind up; when it flashes, press {block}. Do it twice.", "say": "Now I hit back. See the gold light? Block when it flashes, and I'm the one who stumbles.", "long": 75, "drill": "gold"},
	{"id": "dodge", "title": "Red: get away", "text": "A RED light can't be blocked. When it flashes, press {dodge}. Do it twice.", "say": "This one you can't block. Red means: be somewhere else.", "long": 75, "drill": "red"},
	{"id": "buy", "title": "Something for the bruises", "text": "{who} gave you some coins. Find the trader (the mark), press {type_message}, click \"Let's trade\" (or type it), and buy food or bandages.", "say": "That will bruise. Here, a few coins. Buy yourself something at the trader's.", "long": 180},
	{"id": "eat", "title": "Eat it", "text": "Press {inventory} to open your bag, and use what you bought. Food and bandages heal you.", "say": "", "long": 60},
	{"id": "climb", "title": "A look from above", "text": "Find him first. Run at a house and press {jump} to climb it. {move_forward} goes up. Get onto the roof.", "say": "Get up on a roof. You'll see the whole island from there, and him on it.", "long": 150},
	{"id": "trouble", "title": "Get the purse back", "text": "He has {who}'s purse. Two ways:\n• Quietly: crouch with {crouch}, come up from BEHIND him and press {interact} to lift the purse.\n• Loudly: beat him till he gives in. Go on after that and you kill him. Your new club is in your hand (the number keys or the mouse wheel change what you hold).", "say": "That's him, down on the beach. He sleeps with one eye on my purse. Take this club. Or be clever: go round behind him.", "long": 0},
	{"id": "tell", "title": "Back to {who}", "text": "Go back to {who}, press {type_message} and type what happened.", "say": "", "long": 0},
	{"id": "points", "title": "You are getting better", "text": "What you do makes you better. Press {game_menu}, open Character, then Skills, and spend a point.", "say": "", "long": 60},
	{"id": "board", "title": "Paid work", "text": "Work is posted on the notice board. Stand in front of it and press {interact}.", "say": "People here need hands. Have a look at the notice board.", "long": 0},
	{"id": "job", "title": "Take the parcel", "text": "Pick the PARCEL on the notice board: it goes into your bag, for somebody here in town.", "say": "", "long": 120},
	{"id": "carry", "title": "Bring the parcel", "text": "It is in your bag. The gold circle is the part of town {to} lives in, no more. Go there and ask anybody ({type_message}): \"Where is {to}?\" Every answer makes the circle smaller. Then stand before {to} and press {interact}.", "say": "", "long": 0},
	{"id": "word", "title": "Make a friend", "text": "Talk to somebody else in town ({type_message}). Type anything you like: ask for work, the way or the news, ask them to come along or do something. Buttons only show deals and what you share with them. People remember, and they tell others.", "say": "Talk to folk. Just say what you want: work, the way, who makes trouble, a favour.", "long": 120},
	{"id": "save", "title": "Keep your story", "text": "The game saves by itself after a fight, a finished job, and when you arrive somewhere. You can save at any time too: press {quick_save} now.", "say": "", "long": 45},
]


static func index(id: String) -> int:
	for i in STEPS.size():
		if STEPS[i].id == id:
			return i
	return STEPS.size()


## Is this step done, or has it no sense here?
static func done(id: String, f: Dictionary) -> bool:
	var teacher: bool = f.get("teacher", true)
	match id:
		"hit":
			return not teacher or int(f.get("hits", 0)) >= 3 and int(f.get("heavies", 0)) >= 1
		"parry":
			return not teacher or int(f.get("parries", 0)) >= 2
		"dodge":
			return not teacher or int(f.get("dodges", 0)) >= 2
		"buy":
			return f.get("food", false) or f.get("ate", false) or not f.get("trader", true)
		"eat":
			return f.get("ate", false) or not f.get("food", false)
		"climb":
			return f.get("high", false) or f.get("settled", false)
		"trouble":
			return f.get("settled", false) or f.get("refused", false) or not f.get("brute", true)
		"tell":
			return f.get("told", false) or f.get("refused", false) or not teacher or not f.get("settled", false)
		"points":
			return int(f.get("points", 0)) == 0 or f.get("spent", false)
		"board":
			return f.get("board", false) or not f.get("has_board", true)
		"job":
			return f.get("job", false) or not f.get("parcels", true)
		"carry":
			return not f.get("carrying", false)
		"word":
			return f.get("friend", false)
		"save":
			return f.get("saved", false)
	return true


## From step `at` on: the first that is not done (STEPS.size() = the town is behind you).
static func next(at: int, f: Dictionary) -> int:
	while at < STEPS.size() and done(STEPS[at].id, f):
		at += 1
	return at
