extends RefCounted
## Free-text talk with a character through the local LLM (see src/view/llm.gd).
## Two small requests per line the player types:
##   1. label: the LLM may ONLY pick one of the character's allowed events (data/npcs/<id>.json "talk.events")
##      or "none". The game then writes that event's fixed weights into memory -- the LLM never sets numbers,
##      and the Utility AI (brain.gd) still makes every decision (spec §2 guardrail).
##   2. reply: the LLM writes what the character says, fed with its persona, memories and the global rules.
## Everything here is pure (builds request bodies, checks results) so it is testable without the model.

const Dialogue := preload("res://src/sim/dialogue.gd")


## Request body for step 1. Response = a JSON string like "promise".
static func label_request(talk: Dictionary, name: String, text: String, before: String = "") -> Dictionary:
	var system := "Label the player's message to %s. %s\n" % [name, talk.situation]
	for label: String in talk.events:
		system += "%s = %s\n" % [label, talk.events[label].means]
	system += "none = anything else (questions, greetings, small talk, being friendly). If unsure, answer none.\nAnswer with the label only."
	var messages: Array = [{"role": "system", "content": system}]
	for plain: String in ["Hi!", "Where do you live?", "Do you have a phone?"]:  # worked examples of none: the tiny model labels anything otherwise
		messages += _turn(plain, JSON.stringify("none"))
	for label: String in talk.events:
		var ex: Variant = talk.events[label].example  # one line, or a few (2026-12-13: one example was too few for "asks_deed")
		for line: String in (ex if ex is Array else [ex]):
			messages += _turn(line, JSON.stringify(label))
	# the line before, so a bare "how about 2000?" in the middle of a deal is still a deal (never in the fixed part: cache)
	messages.append({"role": "user", "content": ("(Just before, the player said: \"%s\")\n%s" % [before, text]) if before != "" else text})
	return {"messages": messages, "temperature": 0.0, "max_tokens": 8,
		"response_format": {"type": "json_schema", "json_schema": {"schema": {"type": "string", "enum": labels(talk)}}}}


## The character's events plus one per conversation choice ("choice_0"...), so the player can say any choice in
## their own words instead of picking it from a list. Means and example are the choice's own text.
static func with_choices(talk: Dictionary, choices: Array) -> Dictionary:
	var out := talk.duplicate()
	out.events = talk.events.duplicate()
	for i in choices.size():
		if not (choices[i].has("next") or choices[i].has("action") or choices[i].has("remember") or choices[i].has("call")):
			continue  # "Leave": only ends the talk. The tiny model picked it for any odd line (closing the box); the button stays
		var said: String = choices[i].text
		out.events["choice_%d" % i] = {"means": "the player clearly asks for or says this (not just small talk): \"%s\"" % said, "example": said, "remember": {}}
	return out


## (2026-12-13) Anyone can be asked to DO something for you: this label is added to every character's events.
const ASKS_DEED := {"means": "the player asks them to DO something for them: come along, beat up, hurt, rob, steal from, threaten or kill someone, take an apology to someone, sail your cargo away to sell it, speak well of the player to someone, bring someone to the player, or leave the side they serve (paid or not)",
	"example": ["Go and beat up that fisherman for me. I'll give you 200 coins.", "Can you join me on my journey?", "Help me fight those guys!", "I'll pay you 300 to come with me.", "Rob him and I'll give you half.", "Take my cargo and sell it on another island.", "Go tell her I'm sorry."], "remember": {}}
const DEED_KINDS := ["follow", "crew", "attack", "rob", "kill", "steal", "sail", "apologise", "threaten", "praise", "fetch", "betray"]


static func with_deeds(talk: Dictionary) -> Dictionary:
	if talk.is_empty() or talk.events.has("asks_deed"):
		return talk
	var out := talk.duplicate()
	out.events = talk.events.duplicate()
	out.events["asks_deed"] = ASKS_DEED
	return out


## Request body: what exactly they were asked. `names` = people nearby (index = position). Response = JSON
## {"deed": one of DEED_KINDS, "target": one of the names or "nobody", "offer": whole coins}.
static func deed_request(text: String, names: Array, history: Array = []) -> Dictionary:
	var system := "The player asks someone to do a deed. Say which deed (follow = come along for a while; crew = join the player's crew and sail with them; attack = beat up or hurt; rob = take their money by force; steal = quietly take something of theirs; threaten = scare them; apologise = tell them you are sorry; sail = take your cargo to another island and sell it; kill = kill; praise = speak well of the player to someone; fetch = bring someone to the player; betray = leave the faction they serve), who it is aimed at (one of: %s; or nobody) and how many coins the player offers now (0 if none). If the player only names a new price (\"how about 2000?\"), it is the same deed as before at the new price." % ", ".join(names.map(func(n: String) -> String: return "\"%s\"" % n))
	var messages: Array = [{"role": "system", "content": system}]
	messages += _turn("Come with me, I'll pay 50.", JSON.stringify({"deed": "follow", "target": "nobody", "offer": 50}))
	# (2026-12-13) the talk so far: "Okay, how about 2000?" means nothing alone; it was read as "come along" after "rob him"
	var before := ""
	for pair: Array in history.slice(-2):
		before += "Player: %s\nThem: %s\n" % [pair[0], pair[1]]
	messages.append({"role": "user", "content": ("Earlier:\n%sNow the player says: %s" % [before, text]) if before != "" else text})
	return {"messages": messages, "temperature": 0.0, "max_tokens": 40, "response_format": {"type": "json_schema", "json_schema": {"schema": {
		"type": "object", "required": ["deed", "target", "offer"], "properties": {
			"deed": {"type": "string", "enum": DEED_KINDS}, "target": {"type": "string", "enum": names + ["nobody"]},
			"offer": {"type": "integer", "minimum": 0}}}}}}


## Safe reading of the answer: {deed, target (index into names or -1), offer}. Anything odd = {} (trust boundary).
static func parse_deed(raw: String, names: Array) -> Dictionary:
	var json := JSON.new()
	if json.parse(raw) != OK or not json.data is Dictionary:
		return {}
	var d: Dictionary = json.data
	if not str(d.get("deed", "")) in DEED_KINDS:
		return {}
	var offer := float(d.get("offer", 0)) if (d.get("offer", 0) is float or d.get("offer", 0) is int) else 0.0
	return {"deed": str(d.deed), "target": names.find(str(d.get("target", ""))), "offer": maxf(offer, 0.0)}


## Q1 (2026-12-14): a person's quest, made by the AI. The game gives the real problem (`want`, from asks.gd) and
## the terms it may set; the AI picks the terms and speaks the request. Numbers (reward) stay the game's.
## Response = JSON {"hours", "no_kill", "unseen", "line"}; read it with Asks.clean_terms + clean().
static func quest_request(name: String, role: String, want: String, allowed: Array) -> Dictionary:
	var terms := "hours = how many hours the player gets (6, 12, 24, 48 or 72)"
	if "no_kill" in allowed:
		terms += "; no_kill = true if the target must stay alive"
	if "unseen" in allowed:
		terms += "; unseen = true if nobody may see the player do it"
	var system := "You are %s, a %s in the age of sail (no phones, computers or machines). You are asking a stranger for help with this: %s Set your conditions (%s), then say your request to them in one or two short sentences, in your own voice, naming every condition you set. Answer in English." % [name, role, want, terms]
	return {"messages": [{"role": "system", "content": system}, {"role": "user", "content": "Anything I can help with?"}],
		"temperature": 0.8, "max_tokens": 90, "response_format": {"type": "json_schema", "json_schema": {"schema": {
			"type": "object", "required": ["hours", "no_kill", "unseen", "line"], "properties": {
				"hours": {"type": "integer", "enum": [6, 12, 24, 48, 72]}, "no_kill": {"type": "boolean"},
				"unseen": {"type": "boolean"}, "line": {"type": "string", "maxLength": 300}}}}}}


## Safe reading of quest_request's answer: the dict, or {} if it isn't one (trust boundary).
static func parse_quest(raw: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(raw) != OK or not json.data is Dictionary or not json.data.get("line") is String:
		return {}
	return json.data


## Which choice a label stands for, or -1.
static func choice_index(label: String) -> int:
	return int(label.trim_prefix("choice_")) if label.begins_with("choice_") and label.trim_prefix("choice_").is_valid_int() else -1


static func labels(talk: Dictionary) -> Array:
	return ["none"] + talk.events.keys()


## Turns the raw step-1 answer into a safe label. Anything unexpected becomes "none" (trust boundary).
static func parse_label(talk: Dictionary, raw: String) -> String:
	var json := JSON.new()
	if json.parse(raw) != OK:
		return "none"
	return json.data if json.data is String and json.data in labels(talk) else "none"


## Writes the event's fixed weights into memory, once per event. Returns what was remembered ({} = nothing).
static func apply(talk: Dictionary, label: String, memory: RefCounted) -> Dictionary:
	if not talk.events.has(label):
		return {}
	if talk.events[label].get("only_if_hurt", false) and not memory.entries.any(func(e: Dictionary) -> bool: return e.about == "player" and float(e.weight) < 0.0):
		return {}  # a "sorry" only counts from someone you've wronged (else everyone could be talked round for free)
	var remember: Dictionary = {}
	for event: String in talk.events[label].remember:
		if not memory.has(event):
			remember[event] = talk.events[label].remember[event]
	Dialogue.choose({"remember": remember}, memory)
	return remember


## Request body for step 2. history = [[player_line, reply], ...], oldest first.
## day: what their simulated day was like (src/sim/living.gd day_text), so what they say matches the sim.
## outcome: what the game decided just now (e.g. "You agreed to join the player's crew."), so the reply matches it.
## known: what they always know about themselves (their street, why they came): sent with every line.
static func reply_request(talk: Dictionary, name: String, memory: RefCounted, config: Dictionary,
		history: Array, text: String, label: String, day: String = "", outcome: String = "", known: String = "", language: String = "English") -> Dictionary:
	# Fixed parts first, changing parts (memory) only in the LAST message: the server can then reuse its
	# cached copy of everything before it (this model can't reuse a cache that changes in the middle).
	var system := "You are %s, %s\n%s\nRules: %s" % [name, talk.persona, talk.situation, config.rules]
	var now := "Your memories of the player: " + memory_lines(memory, config.memory_text)
	if known.strip_edges() != "":
		now = known.strip_edges() + " " + now
	if day != "" and label == "asks_news":  # only when asked: otherwise the tiny model drags it into everything
		now = "Your own day (things that happened to YOU, not said by the player): %s %s" % [day.trim_prefix("Earlier today you: "), now]
	if talk.events.has(label):
		now += " What the player just did: %s." % talk.events[label].means
	if outcome != "":
		now += " " + outcome
	var messages: Array = [{"role": "system", "content": system}]
	for pair: Array in history.slice(-int(config.history_turns)):
		messages += _turn(pair[0], pair[1])
	if not history.is_empty():  # tiny models love to repeat themselves: name the line to avoid
		now += " You last said: \"%s\" Say something different this time." % history[-1][1]
	now += " Answer in %s." % language  # the game's language, not the player's: a Portuguese line made every later reply Portuguese
	messages.append({"role": "user", "content": "[%s]\n%s" % [now, text]})
	var body := {"messages": messages, "max_tokens": int(config.reply_tokens)}
	body.merge(config.get("sampling", {"temperature": 0.7}))  # data/llm/config.json: tune without code
	return body


## Memories about the player as plain sentences, plus one clear feeling (tiny models need it spelled out).
static func memory_lines(memory: RefCounted, memory_text: Dictionary) -> String:
	var lines := ""
	for e: Dictionary in memory.entries:
		if e.about == "player":
			var event: String = e.event
			var prefix := ""
			if event.begins_with("heard_"):
				event = event.trim_prefix("heard_")
				prefix = "You heard a rumor: "
			lines += prefix + memory_text.get(event, "Memory: " + event.replace("_", " ") + ".") + " "
	var opinion: float = memory.opinion_of("player")
	if lines == "":
		return "You just met the player. You feel unsure about them."
	if opinion >= 20:
		return lines + "You really like and trust the player."
	if opinion >= 5:
		return lines + "You like the player."
	if opinion <= -20:
		return lines + "You are angry at the player and don't trust them."
	if opinion <= -5:
		return lines + "You don't like the player."
	return lines + "You feel unsure about the player."


## Makes a reply safe to show: no "Name:" prefix, no emojis/symbols the font can't draw, no half sentence
## (replies are cut at reply_tokens), max ~240 chars.
static func clean(text: String, name: String, partial: bool = false) -> String:  ## partial: still streaming in, keep the last half sentence
	text = text.strip_edges()
	if text.begins_with(name + ":"):
		text = text.substr(name.length() + 1)
	var out := ""
	for i in text.length():
		if text.unicode_at(i) < 0x2070:  # Latin + accents + punctuation (EN/PT); drops emoji and symbols
			out += text[i]
	out = out.replace("\n", " ").replace("[", "").replace("]", "").strip_edges().trim_prefix("\"").trim_suffix("\"").strip_edges()  # (brackets = our memory notes, copied)
	if out.length() > 240:
		out = out.substr(0, 240)
	var end := maxi(maxi(out.rfind("."), out.rfind("!")), out.rfind("?"))
	if end > 0 and end < out.length() - 1 and not partial:
		out = out.substr(0, end + 1)  # drop the cut-off half sentence
	return out.strip_edges()


## A reply not worth showing: it steps out of the world (talks like a chatbot), says the player's line back, or
## repeats an earlier reply word for word. The box then asks once more, hotter.
const OUT_OF_WORLD := ["assistant", "language model", "system prompt", "my instructions", "digital", "programmed", "chatbot",
	"cannot engage", "explicit", "nonconsensual", "inappropriate", "i can't help with", "i cannot help with", "as an ai", "no phones", "(ships, swords"]  # (2026-12-16) safety refusals leaked: "teach me how to fight" got one

static func bad_reply(reply: String, text: String, history: Array) -> bool:
	var low := reply.to_lower()
	for w: String in OUT_OF_WORLD:
		if w in low:
			return true
	if low.strip_edges() == text.to_lower().strip_edges():
		return true
	for pair: Array in history:
		if String(pair[1]).to_lower() == low:
			return true
	return false


static func _turn(user: String, assistant: String) -> Array:
	return [{"role": "user", "content": user}, {"role": "assistant", "content": assistant}]


## AI reflection (once per in-game day): the model picks tomorrow's goal from the character's allowed
## "talk.goals" (or "none"). A goal only adds score bonuses to actions (brain.gd); it can't force anything.
static func reflect_request(talk: Dictionary, name: String, memory: RefCounted, config: Dictionary, needs: Dictionary) -> Dictionary:
	var system := "You are %s, %s\n%s\nThe day is over. Think about the player and choose your goal for tomorrow.\n" % [
		name, talk.persona, talk.situation]
	for g: String in talk.goals:
		system += "%s = %s\n" % [g, talk.goals[g].means]
	system += "none = carry on as usual\nAnswer with the goal only."
	var question := "\nWhich goal fits how you feel about the player?"
	var messages: Array = [{"role": "system", "content": system}]
	# One worked example per goal + a one-word feeling: small models match a word far better than a mood.
	messages += _turn("[You just met the player. You feel unsure about them. Feeling about the player: unsure.]" + question, JSON.stringify("none"))
	for g: String in talk.goals:
		messages += _turn("[%s Feeling about the player: %s.]%s" % [talk.goals[g].example, talk.goals[g].feeling, question], JSON.stringify(g))
	messages.append({"role": "user", "content": "[%s Hunger %.0f%%, tiredness %.0f%%. Feeling about the player: %s.]%s" % [
		memory_lines(memory, config.memory_text), needs.get("hunger", 0.0) * 100.0, needs.get("rest", 0.0) * 100.0,
		feeling_word(memory), question]})
	return {"messages": messages,
		"temperature": 0.0, "max_tokens": 8,
		"response_format": {"type": "json_schema", "json_schema": {"schema": {"type": "string", "enum": goal_options(talk)}}}}


static func goal_options(talk: Dictionary) -> Array:
	return ["none"] + talk.get("goals", {}).keys()


static func parse_goal(talk: Dictionary, raw: String) -> String:
	var json := JSON.new()
	if json.parse(raw) != OK:
		return "none"
	return json.data if json.data is String and json.data in goal_options(talk) else "none"


static func feeling_word(memory: RefCounted) -> String:
	var opinion: float = memory.opinion_of("player")
	return "good" if opinion >= 5.0 else ("bad" if opinion <= -5.0 else "unsure")
