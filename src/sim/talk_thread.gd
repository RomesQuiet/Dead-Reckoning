extends RefCounted
## One conversation with the AI, kept so that nothing is ever read twice (2026-12-27, developer: "improve AI performance by a lot").
## Everything the person is and knows stands once at the top, read while you read their greeting; after that each line adds only
## itself. The model answers in ONE go: first what kind of line yours was (a label the game allows), then what they say:
##     none| Morning. You're early.        asks_deed| attack, "Kai Hook", 300        choice_2|
## Before, every line cost two or three requests, and each read hundreds of old words again (this kind of model can only go on
## from where it stopped, not from the middle: so the prompt only ever grows at its end, token for token).
## Pure: builds prompts and grammars and reads answers; the talk box sends them (src/view/llm.gd write()).

const NpcTalk := preload("res://src/sim/npc_talk.gd")
const ROOM := 3750  ## tokens a conversation may grow to (the server gives each 4096)

var parts: Array = []  ## the prompt so far: texts, and the token numbers of what the model wrote itself
var used := 0  ## tokens in it, as the server counted
var talk: Dictionary = {}
var names: Array = []  ## people a deed may be aimed at
var _note := ""  ## what happened since the model last spoke, told with your next line
var _head := ""


func _init(talk_: Dictionary, name: String, known: String, rules: String, names_: Array) -> void:
	talk = talk_
	names = names_
	_head = common(rules) + person(talk_, name, known, names_)
	parts = [_head]


## What is the same for everybody: the form, the rules, the labels anyone has, and a few lines as they should go (they teach the form
## better than any rule). Read once and kept on disk by the server (llm.gd recall()), so opening a talk only reads the person.
static func common(rules: String) -> String:
	var s := "<|im_start|>system\nYou play one person in a world of the age of sail (ships, swords, coins and lanterns; no phones, computers or machines). The player talks to that person.\n\nRules: %s\n\n" % rules
	s += "FORM. Every answer starts with one label for what the player's line was, then | and then what the person says out loud (1 or 2 short sentences; statements. Hardly ever a question back: nobody likes to be questioned, never \"why do you ask\"). Labels:\n"
	s += "none = anything else: questions, greetings, small talk, thanks, opinions, something about the player. If unsure, none.\n"
	s += "asks_deed = %s. After asks_deed| nobody speaks: write the deed, who it is aimed at in quotes (or \"nobody\"), and how many coins the player offers now (0 if none). Deeds: follow = come along for a while; crew = join the player's crew; attack = beat up; rob = take by force; steal = take quietly; threaten = scare; apologise = say the player is sorry; sail = sail the player's cargo off to sell; kill; praise = speak well of the player to someone; fetch = bring someone; betray = leave the side they serve; wait = stay where they are; go = go to a place or go away or home; show = dance, sing, kneel, laugh; give = hand over their own money; forgive = forget what the player did; reconcile = make peace with someone; shun = break with someone; distract = keep someone busy talking; look_away = pretend to see nothing; tell = carry the player's words to someone; trail = follow or watch someone and report; carry = bring the player's parcel or letter to someone; other = any other thing the player tells them to do.\n" % NpcTalk.ASKS_DEED.means
	s += "Be of use: say what you know plainly, with the name, the street, the side. If you don't know, say so and name somebody who would. Never dodge, never hint.\n"
	s += "HOW THINGS ARE DONE (everybody knows it; tell it when asked how or where): boats are sold at every dock (the island's own, as long as it has some to spare), a shipyard builds bigger ships. Money comes from jobs on the notice board (anybody may take them, so they go fast), work and favours for people in town, and carrying goods from an island where they are cheap to one where they are dear. A crew is made of people you ask to sail with you; they want pay and food. To become a MARINE, ask a Marine; they take who has a good name. To become a PIRATE, raise a flag of your own, or call out to a pirate ship at sea and ask (never ask a Marine for that!). Wounds heal with food and bandages, which traders sell. Nobody is knocked out: whoever is badly hurt gives in, and whoever goes on hitting them kills them; the dead are buried by the town. To sleep, rent a house: a sign hangs by the door. Swords, guns, food and bandages are bought from a TRADER, never at the dock: small things they carry, most lies on their bench at the market, long arms and whole loads in their store beside it. Coins are what there is: an island that sells much is rich, one that is raided or hungry is poor and pays low wages; the World Government taxes the rich islands and sends help to the poor ones. If the player's line makes no sense, say so simply. Never agree to a bet, a loan, a sale or an errand yourself: that is settled elsewhere.\n"
	s += "A label listed for the person is used only when the player's line clearly is that.<|im_end|>\n"
	for turn: Array in [["Hey. I'm new here, just off the boat.", "none| Welcome, then. Mind the third plank on the dock."], ["Go and beat up that fisherman for me, I'll give you 200.", "asks_deed| attack, \"nobody\", 200"], ["[You answered: \"No. Find somebody else for that.\"]\nFair enough. What do you make of the weather?", "none| It'll turn by evening. My knee says so."],
			["What if I paid you 500 to rob her?", "asks_deed| rob, \"nobody\", 500"], ["You and your friends are a sorry lot.", "insult| Say that again to my face."], ["Swim across and paint my ship red.", "asks_deed| other, \"nobody\", 0"], ["Who sells rope here?", "asks_where|"], ["What do you do all day?", "none| Work, eat, complain, sleep. In that order."], ["Where do you live?", "none| By the well, second door. Knock loudly."], ["Do you have a phone?", "none| A what? Never heard of it."]]:
		s += "<|im_start|>user\n%s<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n%s<|im_end|>\n" % turn
	return s


## Who it is this time: persona, what they know, and the labels only they have.
static func person(talk_: Dictionary, name: String, known: String, names_: Array) -> String:
	var s := "<|im_start|>system\nThat was practice. Now you are %s, %s\n%s\n%s\n\nMore labels:\n" % [name, str(talk_.persona).replace(" in the age of sail (ships, swords, coins and lanterns; no phones, computers or machines)", ""), talk_.situation, known.strip_edges()]
	for label: String in talk_.events:
		if label == "asks_deed":
			continue
		var ex: Variant = talk_.events[label].example
		s += "%s = %s. Like: \"%s\"\n" % [label, talk_.events[label].means, ex[0] if ex is Array else ex]
	return s + "People near (for deeds): %s.\nA new person comes up to you.<|im_end|>\n" % (", ".join(names_.map(func(n: String) -> String: return "\"%s\"" % n)) if not names_.is_empty() else "nobody")


## The grammar the answer must follow: only labels of this person, a deed the game knows, no line breaks.
static func grammar(talk_: Dictionary, names_: Array) -> String:
	var spoken: Array = ["none"]
	var bare: Array = []
	for label: String in talk_.events:
		if label == "asks_deed":
			continue
		(bare if label.begins_with("choice_") or label == "hire" or talk_.events[label].get("bare", false) else spoken).append(label)
	var quoted := func(list: Array) -> String: return " | ".join(list.map(func(x: String) -> String: return "\"%s\"" % x))
	var root := "root ::= spoken \"|\""
	if not bare.is_empty():
		root += " | bare \"|\""
	if talk_.events.has("asks_deed"):
		root += " | \"asks_deed| \" deed \", \" who \", \" sum"
	var g: String = root + "\nspoken ::= " + quoted.call(spoken) + "\n"
	if not bare.is_empty():
		g += "bare ::= " + quoted.call(bare) + "\n"
	if talk_.events.has("asks_deed"):
		g += "deed ::= " + quoted.call(NpcTalk.DEED_KINDS) + "\n"
		var people: Array = ["nobody"]
		for n: String in names_:
			var safe := n.replace("\\", "").replace("\"", "")
			if not safe in people:
				people.append(safe)
		g += "who ::= " + " | ".join(people.map(func(p: String) -> String: return "\"\\\"%s\\\"\"" % p)) + "\nsum ::= [0-9]{1,7}\n"
	return g


## Your line goes on the end. Returns the prompt to send.
func line(text: String) -> Array:
	if used > ROOM:
		_shorten()
	var clean := text.replace("<|", "").replace("|>", "").left(400)
	parts.append("<|im_start|>user\n%s%s<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n" % [("[%s]\n" % _note.strip_edges()) if _note != "" else "", clean])
	_note = ""
	return parts


## The label it chose: the prompt goes on right after it.
func wrote_label(out: Dictionary) -> void:
	parts.append_array(out.get("tokens", []) if not out.get("tokens", []).is_empty() else ["none|"])
	used = int(out.get("used", used))


## That label was wrong: the turn is closed and the model speaks on a plain one. (Nothing already read can be taken back.)
func unlabel(why: String) -> void:
	parts.append("<|im_end|>\n<|im_start|>user\n(%s)<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\nnone|" % why)


## The answer ends here (the game spoke in the model's place).
func close(text: String) -> void:
	parts.append(text + "<|im_end|>\n")


## What the model wrote is part of the prompt from now on, as the very tokens it wrote.
func wrote(tokens: Array, text: String) -> void:
	parts.append_array(tokens if not tokens.is_empty() else [text])
	parts.append("<|im_end|>\n")


## Something the model must know with the next line: what the game made them say, what changed.
func note(what: String) -> void:
	_note += " " + what


## Too long for the server: the start, and what was said last. (Read anew once: a moment's pause every thirty lines or so.)
## Nearly full: shortened now, while the player reads and types (dialogue_box._reread), not when they wait for an answer.
func shorten_early() -> bool:
	if used < ROOM - 300:
		return false
	_shorten()
	return true


func _shorten() -> void:
	var tail := parts.slice(1)
	var from := tail.size()
	var turns := 0
	while from > 0 and turns < 4:
		from -= 1
		if tail[from] is String and (tail[from] as String).begins_with("<|im_start|>user"):
			turns += 1
	parts = [_head] + tail.slice(from)
	used = 0


## The raw answer (or as much of it as has come) in pieces: {label, text, deed (parse_deed's form, {} if none), whole: the label is complete}.
func read(raw: String) -> Dictionary:
	var bar := raw.find("|")
	if bar < 0:
		return {"label": "none", "text": "", "deed": {}, "whole": false}
	var label := raw.substr(0, bar).strip_edges()
	if label != "none" and not talk.events.has(label):
		label = "none"
	var rest := raw.substr(bar + 1).strip_edges()
	var deed := {}
	if label == "asks_deed":
		var m := RegEx.create_from_string("^(\\w+), \"([^\"]*)\", (\\d+)").search(rest)
		if m and m.get_string(1) in NpcTalk.DEED_KINDS:
			var who := m.get_string(2)
			var at := -1
			for i in names.size():
				if String(names[i]).replace("\\", "").replace("\"", "") == who:
					at = i
					break
			deed = {"deed": m.get_string(1), "target": at, "offer": float(m.get_string(3))}
		rest = ""
	return {"label": label, "text": rest, "deed": deed, "whole": true}
