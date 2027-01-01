extends RefCounted
## What a typed line means in the middle of a bargain (2026-12-27, developer: "I said fine, and nothing happened!"). Plain words
## the game can read by itself, so a yes is a yes whatever the AI makes of it. Pure.

const YES := "\\b(yes|yeah|yep|aye|ok|okay|fine|deal|agreed|al+right|all right|sure|done|very well|i accept|accepted|i('ll| will|ll) pay|i('ll| will|ll) take it|here you (go|are)|here's (the|your)|take (it|the (coins|money))|let's do it|let's go|sounds good|you're on|you have a deal|why not|of course|gladly)\\b"
const WONT_PAY := "(\\b(won't|wont|will not|not going to|not gonna|never|can't|cannot|cant|don't want to|dont want to|refuse to|shouldn't) (\\w+ ){0,3}(pay|spend|afford|give you)\\b|\\bfor (free|nothing)\\b|\\b(no|without|have no|haven't any|don't have (any|the|that)?) ?(\\w+ )?(money|coins?|payment)\\b|\\btoo (much|expensive|dear)\\b)"
## "I don't want you to come", "don't give me any food": the opposite of asking.
const NOT_THAT := "(?<!if you )\\b(don't|do not|didn't|never|no need|needn't|not|won't|stop)\\b.{0,24}\\b(come|join|follow|bring|give|get|fetch|buy|lend|borrow|bet|sail)"
const PROOF := "\\b(prove|proof|show you|greatness|famous|legend(ary)?|greatest|strongest|bravest|best (captain|fighter|sailor|pirate)|worthy|you know who i am|trust me|you won't regret|my (name|word|deeds|strength|skill))\\b"
const DROP := "(^\\s*no\\b|\\b(never ?mind|forget (it|about it)|no thanks|no thank you|not interested|no deal|changed my mind|(just |only )?(joking|kidding)|just a joke)\\b)"
const CREW := "\\b(sail with (me|us)|join (my|our) (crew|ship|boat)|(be|become|part of|on|in|into) (my|our) crew|sign on|come aboard|work (on|aboard) (my|our) (ship|boat)|be (my|our) (sailor|navigator|mate|first mate|deckhand|gunner)|need a (crew|sailor|navigator|hand|deckhand))\\b"
const CONFESS := "\\bi\\s*(just|have|'ve|ve|did|also|really|actually|already)?\\s*(just |also )?(stole|stolen|steal|robbed|rob|looted|burgled|broke into|emptied|took|taken|lifted|nicked)\\b.*\\b(you|your|yours|chest|money|coins|savings|purse|house|home|him|her|his|them|their|it)\\b"
const ABOUT_ME := "\\bi\\s*('?m| am| was)\\s+(just\\s+|only\\s+|also\\s+)?(a|an|the|your)\\b"

static var _made := {}


static func says(text: String, what: String) -> bool:
	if not _made.has(what):
		_made[what] = RegEx.create_from_string("(?i)" + what)
	return _made[what].search(text) != null


## Told to do something, in words so plain that they need no AI (it took "Dance for me!" for small talk, 2026-12-28): the deed, or "".
const TOLD := "^\\s*((please|now|hey|listen|you there|ok|okay|and|just|friend|then|so|well|captain|sir)[,.!]* )*((can|could|will|would) you (please |just )?|(i|we)( want| need| would like|'d like) you to |you (should|must|have to|need to|better) |i order you to )?(please |just |now )*"
const ORDERS := [
	["kill", "((go )?(and )?(kill|murder|get rid of|finish off) (?!(me|you|yourself|time|us|a|an|any)\\b)\\w+)"],
	["rob", "((go )?(and )?(rob|mug) (?!(me|you|us|a|an|any)\\b)\\w+)"],
	["steal", "((go )?(and )?(steal (something |anything )?from|pick .{2,20} pocket))"],
	["threaten", "((go )?(and )?(threaten|scare|frighten) (?!(me|you|us|a|an|any)\\b)\\w+)"],
	["attack", "((go )?(and )?(attack|beat( up)?|punch|hurt) (?!(me|you|us|up me|a|an|any)\\b)\\w+)"],
	["carry", "((bring|take|carry|deliver|give|hand|run) ((this|that|the|my|these)( \\w+)? (parcel|package|letter|mail|bag|purse|thing|note)s?|this|these|it) (over )?(to|for) (?!me\\b|the (dock|boat|ship|store|board))\\w+|(bring|give|hand|deliver) (him|her|them|\\w+( \\w+)?) (this|the|my) (parcel|package|letter|mail|note))"],
	["fetch", "(((go )?(and )?(bring|fetch|get|call|find) (?!me\\b|out\\b|lost\\b|some\\b|food|water|work|a\\b|an\\b).{2,30} (to me|over here|here|for me|and bring (him|her|them)( here| back| to me)?))\\b|((go )?(and )?(fetch|call|summon) (?!me\\b|a\\b|an\\b|some\\b|the (\\w+ )?(water|wood|rope))[a-z'-]+( [a-z'-]+)?$)|(ask|tell) (?!me|us).{2,24} to (come|see me|meet me)\\b)"],
	["give", "(give|hand)( me| over)+ (all |half |some )?(of )?(your|the) (money|coins|purse|gold|cash|valuables|savings)\\b"],
	["distract", "(distract\\b|keep .{1,30} (busy|talking|occupied|distracted)|(go )?(and )?(talk|speak|chat) (to|with) .{2,40}\\b(so|while|until)\\b)"],
	["follow", "(come (with|along( with)?) me|follow me|join me|(guard|protect|defend) me|be my bodyguard)\\b"],
	["other", "((go )?.{0,24}(and )?(buy|fetch|get) me (a|an|some|the|my)\\b)"],
	["trail", "((go )?(and )?(follow|trail|spy on|watch|shadow|keep an eye on) (?!(me|us|my|your|it|out|your)\\b)[a-z]+)"],
	["apologise", "((go )?(and )?(say (you|i|i'm|that i'm)? ?(am )?sorry to|apologi[sz]e to|tell (him|her|them|that \\w+|[a-z'-]+( [a-z'-]+)?) (that )?i('m| am) (so |very |really )?sorry))"],
	["tell", "(let [a-z'-]+( [a-z'-]+)? know (that )?.{3,}|(give|send|take|bring) (him|her|them|[a-z'-]+( [a-z'-]+)?) (a|this|my) message.{3,})"],
	["tell", "((go )?(and )?tell (?!(me|us|you|a|the truth|everyone|everybody|your)\\b).{2,24}\\b.{3,})"],
	["praise", "((put in|say) a (good|kind) word (for|about) me|speak (well|highly) of me)"],
	["praise", "(tell (everyone|everybody|people|them all).{0,12}(i('m| am)|about me))"],
	["sail", "((take|sail) my (ship|boat|cargo) (to|and|away)|sell my cargo)"],
	["wait", "(wait|stay|stand) (right )?(by|at|in front of|near|next to) (the |your |my )?(door|here)\\b"],
	["go", "(meet me (at|by|in) |walk (to|over to) |go (to|back to|down to|over to|up to|stand (at|by)|wait (at|by)) (the |your |my )?\\w+|go (home|away)\\b|leave (here|town|this place)\\b|get (out of here|lost)\\b)"],
	["wait", "((don't|do not) (move|go anywhere|go away)\\b|(wait|stay|stand|stop) (right )?(here|there|for me|still|put|where you are)\\b)"],
	["show", "(dance|sing|kneel|bow|clap|laugh|salute|pray|jump|turn (around|round)$|sit down|get (down )?on your knees)\\b"],
	["look_away", "(look (the other way|away|elsewhere)|pretend (you (saw|see|didn't see|don't see)|not to)|turn your back|close your eyes|don't look)\\b"],
	["forgive", "(forget (about )?(what|that|everything) (i|we)\\b|don't hold (it|that) against me|let (it|bygones) (go|be))"],
	["reconcile", "(make (peace|up) with|be friends with|forgive (him|her|them)\\b)"],
	["shun", "((never|don't) (ever )?(speak|talk) (to|with)|stay away from|have nothing (more )?to do with|stop (seeing|talking to|speaking to))\\b"],
]


static func orders(text: String) -> String:
	text = text.replace("’", "'")
	if not _made.has("pays"):  # "100 coins if you dance" asks for the dance (the sum is read elsewhere)
		_made.pays = RegEx.create_from_string("(?i)^\\W*(i('ll| will| can|'d)? ?(give|pay|offer)( you)? )?\\d[\\d,.]*k? ?(coins?|gold)? (if you( will|'ll)?|to|for you to|and you) ")
	text = _made.pays.sub(text, "")
	for o: Array in ORDERS:
		if says(text, TOLD + o[1]):
			return o[0]
	return ""


## How somebody argues, in plain words: which of persuasion.gd's WAYS, or "". (The threat first: "please, or I'll hurt you" is a threat.)
const ARGUES := [
	["frighten", "\\b(or else|or i('ll| will)|you('ll| will) (regret|be sorry)|don't make me|last chance|i('ll| will|'d| could| can) (hurt|break|cut|gut|beat|kill|sink|burn|destroy|ruin) (you|your)|you know what i('ll| will| can) do)\\b"],
	["lie", "\\b(marines?|captain|king|governor|admiral|boss|wife|husband|brother|sister|mother|father|friends?|everyone|everybody) (already |just |have |has |also )?(said|says|told|ordered|wants?|agreed|sent)\\b|\\b(orders? (from|of)|i('m| am) (a|an|the) (marine|officer|admiral|captain|governor|official|prince|princess|king))\\b"],
	["friend", "\\b(we('re| are) friends|as a friend|for (old times|a friend|friendship)|(my|good|old|dear) friend|do (it|this) for me|we('ve| have) been through|you (can )?trust me|you know me)\\b"],
	["pity", "\\b(please|i beg|i'm begging|have (mercy|a heart|pity)|desperate|no ?(one|body) else (to|will|can|would) (turn|help|ask)|i need (you|your help|this)|i('m| am) (starving|dying|lost|alone|begging))\\b"],
	["flatter", "\\b(someone (as|so|like you)|you('re| are) the \\w+est\\b|you('re| are) (the |so |such |very |a |really )?(only one|best|bravest|strongest|smartest|clever|brave|strong|skilled|smart|great|good|famous|tough|wise)|no ?(one|body) else (could|can|is)|no ?(one|body) (is )?(better|braver|stronger|smarter|as good)|a (man|woman|person|fighter) like you)\\b"],
	["reason", "\\b(because|think (about|of) (it|what|how)|it('s| is) (right|fair|safe|easy|only fair|for the best|worth)|you('ll| will|'d| would) (be|get|have|earn|win|gain|feel|live)|you deserve|no ?(one|body) will (know|see|find)|(he|she|they|it) (deserves?|had it coming)|what (do|have) you (got )?to lose|makes sense|otherwise)\\b"],
]


static func argues(text: String) -> String:
	text = text.replace("’", "'")
	for w: Array in ARGUES:
		if says(text, w[1]):
			return w[0]
	return ""


## {yes, wont_pay, proof, drop, crew, confess, about_me: bool, number: coins named (0 = none)}.
static func read(text: String) -> Dictionary:
	text = text.replace("’", "'")
	var out := {"wont_pay": says(text, WONT_PAY), "proof": says(text, PROOF), "crew": says(text, CREW), "confess": says(text, CONFESS), "about_me": says(text, ABOUT_ME), "number": number(text)}
	if says(text, NOT_THAT):
		out.crew = false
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
const HELP := "\\b(give me (a |another )?(quest|mission|task)|(any|got a|have a) (quest|quests|mission|missions|tasks?)\\b|(do|are) you (need|needing|in need of) (any |some |my )?(help|a hand)|(can|could|may) i help( you)?|need (any )?help( with (any|some)thing)?\\?|anything i can (do|help))"
const PROMISE := "\\b(i'?ll|i will|let me|leave it to me|i can)\\b.{0,30}\\b(help|handle|deal with|take care of|beat|fight|stop|sort)\\b"

const ABOUT_WORK := "\\b(work|jobs?|tasks?|errands?|hire|earn|coins?|money|pay|help|hand|useful|do for you|need)\\b"


## The AI says your line was this choice: could it be? ("What do you do all day?" was taken for "Got any work for me?", 2026-12-27.)
static func could_be(text: String, choice: String) -> bool:
	if choice.contains("passing through"):
		return says(text, "\\b(pass(ing)?|just (looking|visiting|travell?ing)|on my way)\\b")  # ("I'm lost" is not that)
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
	if says(text, HELP):
		for i in choices.size():
			if str(choices[i].text).contains("I can help with"):
				return {"choice": i}
	for want: Array in ACTS:
		if events.has(want[0]) and says(text, want[1]) and not says(text, want[2]):
			return {"label": want[0]}
	if events.has("promise") and says(text, PROMISE) and not text.contains("?") and not says(text, "\\b(won't|not|never)\\b"):
		return {"label": "promise"}
	return {}
