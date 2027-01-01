extends RefCounted
## Free-text talk with a character through the local LLM (see src/view/llm.gd): the rules round it. The conversation itself, one growing
## prompt, is src/sim/talk_thread.gd. The LLM may ONLY pick one of the labels a character has (data "talk.events", the choices on
## offer, deeds, talk_acts.gd); what a label does is the game's: fixed weights into memory, prices, yes or no (spec §2 guardrail).
## Everything here is pure, so it is testable without the model. Reflections and quests are requests of their own, below.

const Dialogue := preload("res://src/sim/dialogue.gd")


## The character's events plus one per conversation choice ("choice_0"...), so the player can say any choice in
## their own words instead of picking it from a list. Means and example are the choice's own text.
static func with_choices(talk: Dictionary, choices: Array) -> Dictionary:
	var out := talk.duplicate()
	out.events = talk.events.duplicate()
	for i in choices.size():
		if choices[i].get("opens", false):
			continue  # (a menu of ready-made lines: nobody SAYS "ask about something")
		if not (choices[i].has("next") or choices[i].has("action") or choices[i].has("remember") or choices[i].has("call")):
			continue  # "Leave": only ends the talk. The tiny model picked it for any odd line (closing the box); the button stays
		var said: String = choices[i].text
		out.events["choice_%d_%s" % [i, _slug(said)]] = {"means": "the player clearly asks for or says this (not just small talk): \"%s\"" % said, "example": said, "remember": {}}
	return out


## (2026-12-13) Anyone can be asked to DO something for you: this label is added to every character's events.
const ASKS_DEED := {"means": "the player asks them to DO something for them: come along, beat up, hurt, rob, steal from, threaten or kill someone, take an apology to someone, sail your cargo away to sell it, speak well of the player to someone, bring someone to the player, leave the side they serve, wait, go somewhere, dance or kneel, hand over their money, forgive, or anything else at all (paid or not)",
	"example": ["Go and beat up that fisherman for me. I'll give you 200 coins.", "Can you join me on my journey?", "Help me fight those guys!", "I'll pay you 300 to come with me.", "Rob him and I'll give you half.", "Take my cargo and sell it on another island.", "Go tell her I'm sorry."], "remember": {}}
const DEED_KINDS := ["follow", "crew", "attack", "rob", "kill", "steal", "sail", "apologise", "threaten", "praise", "fetch", "betray", "wait", "go", "show", "give", "forgive", "reconcile", "shun", "distract", "look_away", "tell", "trail", "carry", "other"]


static func with_deeds(talk: Dictionary) -> Dictionary:
	if talk.is_empty() or talk.events.has("asks_deed"):
		return talk
	var out := talk.duplicate()
	out.events = talk.events.duplicate()
	out.events["asks_deed"] = ASKS_DEED
	return out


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
	if json.parse(raw) != OK or not json.data is Dictionary or not json.data.get("line") is String or json.data.line.contains("{") or json.data.line.contains("_") or json.data.line.count(" ") < 3:  # (once it wrote its own form into the words, and somebody said that aloud)
		return {}
	return json.data


## "Got any work for me?" -> "got_any_work": a label that says what it is is picked right far more often than a number.
static func _slug(said: String) -> String:
	var words: Array = []
	for w: String in said.to_lower().get_slice("(", 0).split(" ", false).slice(0, 4):
		var clean := ""
		for ch: String in w:
			clean += ch if ch >= "a" and ch <= "z" else ""
		if clean != "":
			words.append(clean)
	return "_".join(words)


## Which choice a label stands for, or -1.
static func choice_index(label: String) -> int:
	var n := label.trim_prefix("choice_").get_slice("_", 0)
	return int(n) if label.begins_with("choice_") and n.is_valid_int() else -1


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


## What they have already said in this talk is not said again: a pet phrase of their island (`pet`), or a whole sentence. (2026-12-28: "By
## the harbour light" opened every second answer.) At least one sentence always stays.
static func fresh(reply: String, said: Array, pet: Array) -> String:
	var before := " ".join(said).to_lower()
	for p: String in pet:
		if p.length() > 3 and before.contains(p.to_lower()):
			var cut := RegEx.create_from_string("(?i)(^|[ ,;-]+)(by )?%s[,.!]*( |$)" % p.replace(".", "\\.").replace("?", "\\?")).sub(reply, "$1 ", true).strip_edges()
			cut = RegEx.create_from_string("^[,.;! ]+").sub(cut, "")
			if cut.length() > 2:
				reply = cut.left(1).to_upper() + cut.substr(1)
	var parts := RegEx.create_from_string("[^.!?]+[.!?]+[\"']?|[^.!?]+$").search_all(reply)
	var keep: Array = []
	for m: RegExMatch in parts:
		var s := m.get_string().strip_edges()
		if s.length() < 9 or not before.contains(s.to_lower().trim_suffix(".").trim_suffix("!").trim_suffix("?")):
			keep.append(s)
	return " ".join(keep) if not keep.is_empty() else reply.strip_edges()


## Offers and promises: the game does those (deeds, loans, leading the way), so in the model's own words they are empty (2026-12-28: "Come on,
## let's go to Low-Tide Annie", and he stayed where he was).
const EMPTY := "(?i)\\b(come (with me|along|on,? let's|see\\b)|follow me|let's (go|head|walk|meet)|meet me|(i('ll| will| can| could)|let me) (take|bring|lead|show|give|lend|meet|join|fetch|get|walk|guide|sail|help|come with|go with) (you|it|them|him|her|that|there)\\b|i can (show|take|bring|lead) you|here you (go|are)|here's (your|my)\\b|here,? (take|have)|take (this|these|my \\w+)\\b|on my way|consider it done|i('ll| will) (do it|come|go) (now|right away|with you))"


## Without empty offers, and without a question back at the end (a question alone stays). "" = there was nothing else in it.
static func honest(reply: String) -> String:
	var keep: Array = []
	for m: RegExMatch in RegEx.create_from_string("[^.!?]+[.!?]+[\"']?|[^.!?]+$").search_all(reply):
		var s := m.get_string().strip_edges()
		if s != "" and RegEx.create_from_string(EMPTY).search(s) == null:
			keep.append(s)
	while keep.size() > 1 and str(keep[-1]).trim_suffix("\"").ends_with("?"):
		keep.pop_back()
	return " ".join(keep)


## A reply not worth showing: it steps out of the world (talks like a chatbot), says the player's line back, or
## repeats an earlier reply word for word. The box then asks once more, hotter.
const OUT_OF_WORLD := ["assistant", "language model", "system prompt", "my instructions", "digital", "programmed", "typing", "you typed", "chatbot",
	"cannot engage", "explicit", "nonconsensual", "inappropriate", "i can't help with", "i cannot help with", "as an ai", "no phones", "(ships, swords"]  # (2026-12-16) safety refusals leaked: "teach me how to fight" got one

static func bad_reply(reply: String, text: String, history: Array) -> bool:
	if reply.strip_edges() == "" or RegEx.create_from_string("^\\w+, \"|\", ?\\d+\\W*$|\"nobody\"").search(reply) != null:
		return true  # (the form of a deed, never words)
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
