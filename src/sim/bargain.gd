extends RefCounted
## What a typed line means in the middle of a bargain (2026-12-27, developer: "I said fine, and nothing happened!"). Plain words
## the game can read by itself, so a yes is a yes whatever the AI makes of it. Pure.

const YES := "\\b(yes|yeah|yep|aye|ok|okay|fine|deal|agreed|al+right|all right|sure|done|very well|i accept|accepted|i('ll| will|ll) pay|i('ll| will|ll) take it|here you (go|are)|here's (the|your)|take (it|the (coins|money))|let's do it|let's go|sounds good|you're on|you have a deal|why not|of course|gladly)\\b"
const WONT_PAY := "(\\b(won't|wont|will not|not going to|not gonna|never|can't|cannot|cant|don't want to|dont want to|refuse to|shouldn't) (\\w+ ){0,3}(pay|spend|afford|give you)\\b|\\bfor (free|nothing)\\b|\\b(no|without|have no|haven't any|don't have (any|the|that)?) ?(\\w+ )?(money|coins?|payment)\\b|\\btoo (much|expensive|dear)\\b)"
const PROOF := "\\b(prove|proof|show you|greatness|famous|legend(ary)?|greatest|strongest|bravest|best (captain|fighter|sailor|pirate)|worthy|you know who i am|trust me|you won't regret|my (name|word|deeds|strength|skill))\\b"
const DROP := "(^\\s*no\\b|\\b(never ?mind|forget (it|about it)|no thanks|no thank you|not interested|no deal|changed my mind)\\b)"
const CREW := "\\b(sail with (me|us)|join (my|our) (crew|ship|boat)|(be|become|part of|on|in|into) (my|our) crew|sign on|come aboard|work (on|aboard) (my|our) (ship|boat)|be (my|our) (sailor|navigator|mate|first mate|deckhand|gunner)|need a (crew|sailor|navigator|hand|deckhand))\\b"
const CONFESS := "\\bi\\s*(just|have|'ve|ve|did|also|really|actually|already)?\\s*(just |also )?(stole|stolen|steal|robbed|rob|looted|burgled|broke into|emptied|took|taken|lifted|nicked)\\b.*\\b(you|your|yours|chest|money|coins|savings|purse|house|home|him|her|his|them|their|it)\\b"
const ABOUT_ME := "\\bi\\s*('?m| am| was)\\s+(just\\s+|only\\s+|also\\s+)?(a|an|the|your)\\b"

static var _made := {}


static func says(text: String, what: String) -> bool:
	if not _made.has(what):
		_made[what] = RegEx.create_from_string("(?i)" + what)
	return _made[what].search(text) != null


## {yes, wont_pay, proof, drop, crew, confess, about_me: bool, number: coins named (0 = none)}.
static func read(text: String) -> Dictionary:
	text = text.replace("’", "'")
	var out := {"wont_pay": says(text, WONT_PAY), "proof": says(text, PROOF), "crew": says(text, CREW), "confess": says(text, CONFESS), "about_me": says(text, ABOUT_ME), "number": number(text)}
	out.yes = says(text, YES) and not out.wont_pay and not says(text, "\\b(not|isn't|no|don't|won't|never)\\s+(a\\s+)?(\\w+\\s+)?(ok|okay|fine|deal|agreed|pay|sure)\\b")
	out.drop = says(text, DROP) and not out.wont_pay and not out.proof and out.number == 0
	return out


## The sum somebody names: "2000", "2,000", "2k", "about 300 coins". 0 = none.
static func number(text: String) -> int:
	var m := RegEx.create_from_string("(?i)(\\d[\\d,.]*)\\s*(k\\b)?").search(text)
	if m == null:
		return 0
	return clampi(int(m.get_string(1).replace(",", "").replace(".", "")) * (1000 if m.get_string(2) != "" else 1), 0, 100000000)


## Will big words do instead of coins? 0..1: what they have heard of you, how you talk, and who they are.
static func impressed(traits: Dictionary, level: int, charisma: int, like: float, good_name: bool) -> float:
	var t := func(k: String) -> float: return float(traits.get(k, 0.5))
	return clampf(0.04 * level + 0.07 * charisma + clampf(like / 100.0, -0.3, 0.4) + (0.25 if good_name else 0.0) + 0.25 * (t.call("curiosity") - 0.5) - 0.35 * (t.call("greed") - 0.4) - 0.2 * (t.call("cunning") - 0.5), 0.0, 1.0)


const WORK := "\\b(any|some|got|have|need|looking for|give me|is there)\\b.{0,24}\\b(jobs?|work)\\b"
const TRADE := "\\b(let'?s trade|(want|like) to trade|what (do|have) you (sell|got to sell)|show me (your|the) (goods|wares|stock)|(want|like) to buy something)\\b"
const PROMISE := "\\b(i'?ll|i will|let me|leave it to me|i can)\\b.{0,30}\\b(help|handle|deal with|take care of|beat|fight|stop|sort)\\b"

const ABOUT_WORK := "\\b(work|jobs?|tasks?|errands?|hire|earn|coins?|money|pay|help|hand|useful|do for you|need)\\b"


## The AI says your line was this choice: could it be? ("What do you do all day?" was taken for "Got any work for me?", 2026-12-27.)
static func could_be(text: String, choice: String) -> bool:
	return not choice.contains("work for me") or says(text, ABOUT_WORK)


## Asked for in plain words, so it is done and not only talked about (2026-12-27: "teach me to fight" got a proverb).
const ACTS := [
	["asks_way", "\\b(take|bring|lead|guide|walk) me (to|there|over|down|up|back)\\b|\\bshow me (the way|where|to|your (house|home)|something worth|the (dock|shipyard|market|trader|notice board))\\b", "\\b(with you|to sea|to court|not|don'?t)\\b"],
	["asks_rumour", "\\b(heard|hear|any|know|got|tell me)\\b.{0,24}\\b(rumou?rs?|gossip|secrets|whispers)\\b", "\\bkeep\\b"],
	["asks_lesson", "\\b(teach|train) me\\b.{0,30}\\b(fight|fighting|sword|swordplay|blade|shoot|shooting|punch|box|defend|weapons?)\\b", "\\b(not|don'?t)\\b"],
	["gives", "\\b(here|take|have)\\b.{0,20}\\b\\d+ (coins?|gold)\\b", "\\?|\\b(if|when|lend|owe|deal|for (coming|the|a|an|your (help|work|boat))|to (come|rob|kill|beat|help|do|go))\\b"],
]


## Lines so plain that no AI need read them: {choice: index} of what is on offer, or {label} the person has, or {}.
static func picks(text: String, choices: Array, events: Dictionary) -> Dictionary:
	text = text.replace("’", "'")
	for want: Array in [[WORK, "work for me"], [TRADE, "Let's trade"]]:
		if says(text, want[0]):
			for i in choices.size():
				if str(choices[i].text).contains(want[1]):
					return {"choice": i}
	for want: Array in ACTS:
		if events.has(want[0]) and says(text, want[1]) and not says(text, want[2]):
			return {"label": want[0]}
	if events.has("promise") and says(text, PROMISE) and not text.contains("?") and not says(text, "\\b(won't|not|never)\\b"):
		return {"label": "promise"}
	return {}
