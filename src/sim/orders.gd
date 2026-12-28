extends RefCounted
## Orders to your crew, in plain words (developer, 2026-12-28: "more crew commands like charge, defend, attack those, come with me, stand by, do
## something. Easy and general, and highly sophisticated too"). Pure: what was said -> who does what to whom, when, and what then.
##   "Charge!"                                              everybody, now
##   "Mabel, go there and wait for my signal, then attack the strongest"   one person, a plan of three steps
##   "You two flank them, the rest stay with me"            two groups
## The view (src/view/command.gd) carries them out.

const Bargain := preload("res://src/sim/bargain.gd")

## order: the words for it. The first that fits wins, so the special ones stand first.
const WORDS := [
	["free", "do something|make yoursel(f|ves) useful|use your (head|heads|judge?ment|brains?)|you decide|your call|(do )?(whatever|what) you (like|think|want)( is best)?|think of something|figure it out|improvise"],
	["scout", "scout|look ahead|go (and )?(see|look|check)|check (it|that|the|what|over|out)|have a look|see what'?s|spy"],
	["surround", "surround|flank|encircle|circle (them|him|her|round|around)|spread out|(from )?both sides|cut (them|him|her) off"],
	["back", "fall back|retreat|back off|pull back|run( away| for it)?\\b|get away|get back|withdraw|leave (them|him|her) (alone|be)|(stop|quit) (fighting|it|attacking)|cease|break off|abort"],
	["help", "help (him|her|them|up|the (wounded|fallen))|get (him|her|them) (up|back up)|tend|patch|pick (him|her|them) up|carry (him|her|them)|wake (him|her|them)"],
	["search", "search|loot|strip|rob the (dead|fallen|bodies)|take (their|his|her) (money|coins|purses?|things|stuff|gold)"],
	["charge", "charge|get ('?em|them)|at them|all in|rush|go go go|have at|full attack|everything we('ve| have)|kill them all|no mercy|go wild|give them hell"],
	["standby", "(don'?t|do not) (move|attack|shoot|do anything)|stand (by|down|ready|still|here|guard)|stay (here|there|put|back|where)|stay$|wait|hold|freeze|halt|be ready|get ready|stop$"],
	["go", "(go|move|get|run|stand|head|walk) (over )?(there|to (that|the)|by (that|the)|behind|up to)|take that (spot|place|corner|hill)|over there"],
	["defend", "defend|protect|guard|cover|shield|stay (close|with me|near|by me)|close ranks|form up|around me|watch my back|got my back|bodyguards?|keep (them|him|her) off"],
	["attack", "attack|hit|fight|kill|beat|smash|punch|strike|focus|all on|go for|target|take (him|her|them|that one|those|the \\w+) (down|out)|take out|deal with|finish|bring (him|her|them) down|knock (him|her|them)"],
	["come", "come|follow|with me|to me|let'?s (go|move)$|^\\W*on me|gather|regroup|join up|move out|stick with me"],
]
const WHEN := [
	["signal", "(on|at|wait for|await) my (signal|mark|word|command|whistle|sign)|when i (whistle|say( so)?|signal|give the (word|signal|sign)|shout|tell you)|until i (say|whistle|signal|tell you)( so)?"],
	["strike", "(when|once|after|as soon as) i (attack|strike|hit|fire|shoot|start|move|go|throw the first punch|make my move|swing)( them| him| her| in)?|after me|follow my lead"],
	["seen", "(if|when|once|as soon as) (they|he|she|someone|somebody|anyone|anybody|people) (attacks?|comes?|moves?|sees? (us|me|you)|gets? (close|near)|shows? up|starts?)( (me|us|you|closer|here))?"],
	["dark", "(when|once|after) (it'?s|it gets|it is) dark|at night(fall)?|tonight|after sunset"],
]
const TARGETS := [["strongest", "strong(est|er)?( one)?|big(gest)?( one| guy)?|toughest|leader|captain|boss|chief|officer"], ["weakest", "weak(est|er)?( one)?|small(est)?|wounded one"], ["nearest", "nearest|closest|next to (me|us|you)"],
	["marines", "marines?|soldiers?|navy|guards?"], ["pirates", "pirates?"], ["one", "him|her|that (one|man|woman|guy|person|fool)|this (one|man|woman|guy)"]]
const NAMES := {"charge": "Charge!", "attack": "Attack those", "defend": "Defend me", "go": "Go there", "free": "Do something", "standby": "Stand by", "come": "Come with me", "back": "Fall back",
	"surround": "Surround them", "scout": "Scout ahead", "search": "Search the fallen", "help": "Help the fallen"}


## What was ordered: a list of {who: {all, names, count, rest, kind}, steps: [{do, what, when, name}]}, [] = that was no order.
## names = the first names of your crew, lower case; `spoken_to` = whom you say it to ("" = you shout it to everybody).
static func read(text: String, names: Array, spoken_to := "") -> Array:
	var said := text.strip_edges().replace("’", "'").to_lower()
	if said == "" or (said.ends_with("?") and not Bargain.says(said, "^\\W*(\\w+,? )?(can|could|will|would) (you|we)\\b")):
		return []
	var out: Array = []
	# groups: "you two flank them, the rest stay with me" / "Ana attack him and Rui defend me"
	var cut := "(?i)[,;.!]? ?(?:and |but |while )?(?=\\b(?:the (?:rest|others)|everyone else|everybody else"
	for n: String in names:
		cut += "|%s\\b" % n
	var parts: Array = []
	var from := 0
	for m: RegExMatch in RegEx.create_from_string(cut + ")\\b)").search_all(said):
		if not Bargain.says(m.get_string(), "[,;.!]|and|but|while") and names.any(func(n: String) -> bool: return said.substr(m.get_end()).begins_with(n)):
			continue  # ("protect Ana": she is not told, she is protected)
		if m.get_end() > from and said.substr(from, m.get_start() - from).strip_edges() != "":
			var before := said.substr(from, m.get_start() - from)
			if _do(before) != "":  # ("Ana and Rui, attack": two names, one order)
				parts.append(before)
				from = m.get_end()
	parts.append(said.substr(from))
	for part: String in parts:
		var one := {"who": _who(part, names, spoken_to), "steps": _steps(part, names)}
		if not one.steps.is_empty():
			out.append(one)
	return out


static func _who(part: String, names: Array, spoken_to: String) -> Dictionary:
	var who := {"all": false, "names": [], "count": 0, "rest": false, "kind": ""}
	for n: String in names:
		# (a name in front is who is told; "protect Ana" is not)
		if RegEx.create_from_string("(?i)^[^a-z]*(?:(?:\\w+)(?:,| and) )*%s\\b" % n).search(part):
			who.names.append(n)
	if Bargain.says(part, "\\b(the (rest|others)|everyone else|everybody else)\\b"):
		who.rest = true
	elif Bargain.says(part, "\\b(everyone|everybody|all of you|you all|men|lads|crew|all hands|together)\\b"):
		who.all = true
	elif Bargain.says(part, "\\b(shooters?|gunmen|pistols|(you )?with (the )?(guns?|pistols?))\\b"):
		who.kind = "guns"
	elif Bargain.says(part, "\\bhalf of you\\b"):
		who.count = -2
	else:
		for k in 5:
			var many: String = ["one", "two", "three", "four", "five"][k]
			if Bargain.says(part, "\\b((you|any|only|just) %s|%s of you)\\b" % [many, many]):
				who.count = k + 1
	if who.names.is_empty() and not who.rest and not who.all and who.kind == "" and who.count == 0:
		if spoken_to != "":
			who.names = [spoken_to]
		else:
			who.all = true
	return who


static func _steps(part: String, names: Array) -> Array:
	var steps: Array = []
	var waiting := ""
	for clause: String in RegEx.create_from_string("(?i)\\b(?:,? ?and then|,? ?then|after that|and when you('re| are) done|afterwards)\\b|[;.]|(?:,? and |, ?)(?=wait|hold|stand|come|attack|bring|search|charge|defend|surround|flank|go )").sub(part, "\n", true).split("\n", false):
		var when := ""
		var rest := clause
		for w: Array in WHEN:
			var re := RegEx.create_from_string("(?i)\\b(%s)\\b" % w[1])
			if re.search(rest):
				when = w[0]
				rest = re.sub(rest, " ", true)
		var what := _do(rest)
		if what == "" and when != "":
			waiting = when  # "...and wait for my signal, then attack"
			continue
		if what == "":
			continue
		if what == "standby" and when == "signal":  # "wait for my signal": the next thing waits, not this
			waiting = when
			when = ""
		var target := ""
		for t: Array in TARGETS:
			if target == "" and what in ["attack", "surround"] and Bargain.says(rest, "\\b(%s)\\b" % t[1]):
				target = t[0]
		var name := ""
		for n: String in names:
			if RegEx.create_from_string("(?i)\\b(defend|protect|guard|cover|help|follow|shield|with|to)\\b.*\\b%s\\b" % n).search(rest):
				name = n
		steps.append({"do": what, "what": target, "when": when if when != "" else waiting, "name": name, "boat": Bargain.says(rest, "\\b(boat|ship|dock)\\b")})
		if when == "" and waiting != "" or when != "":
			waiting = ""
		if what == "standby" and steps.size() > 0 and Bargain.says(clause, "\\bmy (signal|mark|word|command|whistle|sign)\\b|\\bi (say|whistle|signal|tell you)\\b"):
			waiting = "signal"
	return steps.slice(0, 5)


## The order in a clause, or "". Somebody TELLING of an attack orders none ("they attacked me", "why do you fight?").
static func _do(clause: String) -> String:
	for w: Array in WORDS:
		var m := RegEx.create_from_string("(?i)(?<![a-z])(%s)(?![a-z])" % w[1]).search(clause)
		if m == null:
			continue
		var before := clause.substr(0, m.get_start())
		if Bargain.says(before, "\\b(i|he|she|they|it|did|why|what|who|how|where|was|were|don't|do not|never|is|are)\\b\\W*(\\w+ )?$") and not Bargain.says(before, "\\bi (want|need|order|said)\\b"):
			continue
		return w[0]
	return ""


## Do they dare? foes / ours = summed power on both sides. A brave, loyal hand who likes you follows you nearly anywhere.
static func dares(traits: Dictionary, like: float, foes: float, ours: float) -> bool:
	var t := func(k: String) -> float: return float(traits.get(k, 0.5))
	return 0.9 * t.call("bravery") + 0.4 * t.call("loyalty") + 0.3 * t.call("aggression") + clampf(like / 100.0, -0.3, 0.4) + 0.15 >= 0.32 * foes / maxf(ours, 0.1)


## For the AI, when the plain words say nothing: the same form, by grammar.
static func request(text: String, names: Array) -> Dictionary:
	var system := "The captain shouts an order to the crew in a world of sailing ships. Turn it into steps. do: charge = attack all enemies; attack = attack somebody; defend = stay round the captain and fight off attackers; go = go to the spot the captain looks at; standby = stay and be ready; come = follow the captain; back = stop fighting and return; surround; scout = go and look, come back and tell; search = search the fallen; help = help the fallen up; free = use your own judgement; none = not an order. when: now, signal (when the captain gives a sign), strike (when the captain attacks), seen (when an enemy comes), dark. who: all, or a name of: %s." % ", ".join(names)
	return {"messages": [{"role": "system", "content": system}, {"role": "user", "content": "Shoo them off my back!"}, {"role": "assistant", "content": "{\"who\": \"all\", \"steps\": [{\"do\": \"defend\", \"when\": \"now\"}]}"},
		{"role": "user", "content": "Nice weather today."}, {"role": "assistant", "content": "{\"who\": \"all\", \"steps\": [{\"do\": \"none\", \"when\": \"now\"}]}"},
		{"role": "user", "content": text.left(200)}], "temperature": 0.0, "max_tokens": 90, "response_format": {"type": "json_schema", "json_schema": {"schema": {"type": "object", "required": ["who", "steps"], "properties": {
			"who": {"type": "string", "enum": ["all"] + names}, "steps": {"type": "array", "minItems": 1, "maxItems": 3, "items": {"type": "object", "required": ["do", "when"], "properties": {
				"do": {"type": "string", "enum": NAMES.keys() + ["none"]}, "when": {"type": "string", "enum": ["now", "signal", "strike", "seen", "dark"]}}}}}}}}}


## Safe reading of its answer (trust boundary): the form of read(), or [].
static func parse(raw: String, names: Array) -> Array:
	var json := JSON.new()
	if json.parse(raw) != OK or not json.data is Dictionary or not json.data.get("steps") is Array:
		return []
	var steps: Array = []
	for s: Variant in json.data.steps:
		if s is Dictionary and NAMES.has(str(s.get("do"))):
			var when := str(s.get("when", "now"))
			steps.append({"do": str(s.do), "what": "", "when": when if when in ["signal", "strike", "seen", "dark"] else "", "name": "", "boat": false})
	var who := str(json.data.get("who", "all"))
	return [] if steps.is_empty() else [{"who": {"all": not who in names, "names": [who] if who in names else [], "count": 0, "rest": false, "kind": ""}, "steps": steps.slice(0, 5)}]
