extends RefCounted
## What somebody asks about people and places, in plain words (ADR-023, developer, 2026-12-31: "most people get always confused when we
## ask about locations (and people too)"). Pure: a typed line -> {kind, what, ...}. The answers are src/view/asking.gd: the game knows them, so
## no AI is needed for them.
## kinds: "where" (what = whom or what they look for; at = "home" / "work" if they said so), "lead" (be taken there), "who" (who is X, do you
## know X), "seen" (have you seen X), "looks" (what does X look like), "who_that" (that one there), "buy" (what = the ware), "who_you",
## "job_you", "live_you", "here" (where am I). {} = something else.

const Bargain := preload("res://src/sim/bargain.gd")

## Slips of the finger and short forms, word by word.
const SLIPS := {"wher": "where", "whre": "where", "were's": "where's", "wheres": "where's", "whers": "where's", "wher's": "where's", "wehre": "where", "wherre": "where", "wheris": "where is", "wer": "where", "wers": "where's", "waz": "was", "sum1": "someone", "sm1": "someone", "ppl": "people", "dis": "this", "dat": "that", "da": "the", "tel": "tell", "gimme": "give me", "lemme": "let me", "wanna": "want to", "gotta": "have to", "gonna": "going to", "gunna": "going to", "whereabouts": "where", "werre": "where", "whear": "where", "wheer": "where", "whos": "who's", "whose": "who's", "hwo": "who", "whois": "who is",
	"whats": "what's", "wats": "what's", "wat": "what", "wht": "what", "waht": "what", "ur": "your", "yr": "your", "u": "you", "yu": "you", "r": "are", "pls": "please", "plz": "please", "teh": "the", "th": "the", "im": "i'm", "iam": "i'm", "dont": "don't", "cant": "can't", "wont": "won't", "hav": "have", "havent": "haven't", "sen": "seen", "saen": "seen", "seeen": "seen",
	"abuot": "about", "abt": "about", "loking": "looking", "lookin": "looking", "lookng": "looking", "loooking": "looking", "searchin": "searching", "tryin": "trying", "fnd": "find", "fidn": "find", "fined": "find", "kno": "know", "knwo": "know", "konw": "know", "nkow": "know", "thx": "thanks", "2": "to", "somone": "someone", "sombody": "somebody", "smebody": "somebody",
	"directons": "directions", "dirrections": "directions", "neerest": "nearest", "nearst": "nearest", "closst": "closest", "tak": "take", "tkae": "take", "shwo": "show", "shw": "show", "cn": "can", "cna": "can", "coud": "could", "liv": "live", "lives?": "lives", "peson": "person", "persn": "person", "calld": "called", "caled": "called", "nmaed": "named", "whch": "which", "wich": "which", "wihch": "which"}

const HIM := "^(him|her|them|he|she|they|it|(that|this|the) (person|man|woman|guy|fellow|lady|one|target)|the person (i('m| am) (looking for|after|seeking)|i need( to find)?)|my (target|man|person)|the (one|man|woman|guy) i('m| am) (looking for|after))$"

## In front of a name: "somebody called Anna", "a man by the name of Kai Hook".
const LEAD_IN := "^((some(body|one|(one|body)'s)|any(body|one)|(a|an|the|some|this|that|one)( (certain|old|young|local|tall|short|big))?( (man|woman|person|guy|fellow|lady|sailor|fisherman|islander|bloke|girl|boy|chap|citizen|villager))?) )?(called|named|by the name( of)?|who goes by|known as|with the name( of)?) "
## Behind it: nothing that says what is looked for.
const TAIL := "( (please|now|it'?s (urgent|important)|to me|lives? here|live here|for me|if possible|asap|quick(ly)?|for the night|tonight|start|begin|today|then|exactly|right now|at the moment|these days|lately|recently|around|about|anywhere|somewhere|by any chance|at all|maybe|again|sir|madam|friend|mate|captain|love|thanks|thank you|if you (know|can|don't mind)|(around|round|near|in|on|about|over|close to|close) (here|there|town|this (town|place|island|village|city|hamlet)|the (town|island|village|city|area|neighbou?rhood))|nearby|here|in these parts|from here|to be found|located|at this (hour|time)( of (the )?day)?|this morning|this evening|yesterday|earlier|is|are|at|would be|might be|could be|the way))+$"

## Things that are asked about in the same words but are no person and no place here: left to the talk.
const NOT_A_THING := "^(everybody|everyone|every one|all the \\w+|nobody|everything|north|south|east|west|my (house|home)|the (toilet|bathroom|party|treasure|money|gold|loot|fun|catch|problem|harm|hurry|fire|rush)|(the )?(sea|sky|stars|sunset|sunrise|ocean)( at night)?|my (money|gold|coins|wife|husband|mother|father|friends?|crew|hat|sword|head|life)|your (wife|husband|mother|father|friends?|family|money|gold|coins|manners|sword|weapon|crew|hat|kids|children|parents|boss|brother|sister|heart|accent|boat|ship)|you|you all|this|that|love|god|the sun|the moon|heaven|hell|home)$"

static var _rx := {}


static func _re(p: String) -> RegEx:
	if not _rx.has(p):
		_rx[p] = RegEx.create_from_string("(?i)" + p)
	return _rx[p]


## Lower case, straight quotes, slips mended, no greeting in front.
static func plain(text: String) -> String:
	var s := " ".join(Array(text.replace("’", "'").replace("´", "'").replace("`", "'").to_lower().replace(",", " , ").replace("?", " ? ").replace("!", " ! ").split(" ", false)).map(func(w: String) -> String: return SLIPS.get(w, w)))
	s = _re("\\.(?=\\s|$)").sub(s, " . ", true)
	var before := ""
	while before != s:  # ("Hey, sorry to bother you, do you ...")
		before = s
		s = _re("^\\W*(hi|hello|hey|hallo|ahoy|oi|yo|greetings|good (morning|day|evening|afternoon)|excuse me|pardon( me)?|(i'm )?sorry( to (bother|trouble|disturb) you)?|please|listen|look|so|ok|okay|well|um+|uh+|ah|now|and|but|then|also|friend|sir|madam|mate|you there|there|quick question|thanks|thank you|one (more )?(thing|question))(?= [,.!?]| (?=who|what|where|do|did|have|can|could|would|i |i'm|is|are|which|how|any|show|take|tell|point|lead|bring|walk|guide|help)|$)\\W*").sub(s, "").strip_edges()
	s = _re(" , (please|friend|sir|mate|madam|captain|miss|then|by the way)\\b").sub(s, "", true)
	return _re("\\s+").sub(s, " ", true).strip_edges()


## What is left of "the old smith around here please?" -> "old smith".
static func thing(what: String) -> String:
	var s := _re("[?!.,;:\"]").sub(what, " ", true)
	s = _re("\\s+").sub(s, " ", true).strip_edges()
	var before := ""
	while before != s:
		before = s
		s = _re(TAIL).sub(" " + s, "").strip_edges() if _re("\\S+ ").search(s) else s
	s = _re(LEAD_IN).sub(s, "")
	if _re(HIM).search(s):
		return s
	return _re("^(the|a|an|some|any|this|old(?= \\S+ \\S+)|mr|mister|mrs|miss|ms|master|mistress|your local|your|nearest|closest|next|good|decent|new|better|proper|real) (?=\\S)").sub(_re("^(the|a|an|some|any|to|for|of) (?=\\S)").sub(s, ""), "")


static func him(what: String) -> bool:
	return _re(HIM).search(what) != null


## "Where can I sleep?": what one does there says which place is meant.
const DOING := [["sleep", "sleep|stay|rest|spend the night|lie down|rent a (room|house|bed)|get (a bed|some (rest|sleep))|live|find (a )?shelter"], ["shipyard", "(repair|fix|mend|patch up|upgrade|refit|improve) (my|the|a|her|our) (boat|ship)|(repair|fix|mend) (it|her)|(get|have) (my|a|the) (boat|ship) (repaired|fixed|mended|built|upgraded)|build a (boat|ship)|order a ship|buy a (big|bigger|real|better|new) (ship|boat)"],
	["dock", "(buy|get|rent|find|hire) (a |an |some |my |me a |myself a )?(boats?|ships?|sloop)|sail|leave (this|the) island|go to sea|moor|tie up( my boat)?"], ["board", "work|(get|find|earn|make|do) (some |any |a |paid )*(work|jobs?|money|coins?)|find something to do|be useful|help out"],
	["eat", "(eat|drink)( something)?|(get|buy|find) (some |a |any |something )*(to )?(food|eat|drink|meals?|bread|fish|dinner|breakfast|supper|lunch|hot meal)"], ["trader", "trades?|shop|sell( (my|some|this|these|things|stuff|goods|loot|it|cargo).*)?|buy (things|stuff|supplies|goods|something|weapons?|a weapon)|spend (my|some) (money|coins)"],
	["law", "(speak|talk) to (the|a) (marines?|soldiers?)|join the (marines|navy)|(report|see) (a (crime|theft|murder)|the marines)|(become|be) a marine|pay (off )?my bounty"], ["healer", "(patch|bandage|sew|stitch) me( up)?|(heal|treat|help|cure) (me|my wounds?)|(get|be) (healed|treated|patched up|bandaged|help for my wounds?)|heal( up)?|(get|buy|find) (some )?(bandages?|medicine)"], ["chapel", "pray"], ["beach", "swim|fish"], ["water", "(get|find|fetch) (some )?(fresh )?water|wash"]]

const WHERE := [  # [the words before what is looked for (its last group), kind]
	["(?:who|what) (?:did|does|do) (.+) (?:look|looks) like$", "looks"],
	["(?:can you |could you |would you |please )?describe (.+)$", "looks"],
	["how (?:do|can|will|would|could) i (?:recogni[sz]e|know|spot|tell|pick out) (.+?)(?: when i see (?:him|her|them))?$", "looks"],
	["what(?:'s| is| does| do) (.+?) (?:wearing|look like|looks like|dressed (?:like|as|in)|wear)$", "looks"],
	["is (.+) (?:tall|short|old|young|fat|thin|blonde?|dark|bald|bearded|a (?:man|woman))(?: or \\w+)?$", "looks"],
	["(?:do you know |any idea |have you any idea |can you tell me |could you tell me |tell me |would you know )?what (.+) looks like$", "looks"],
	["(?:did|does|has) (.+?) (?:come|came|been|pass(?:ed)?|walk(?:ed)?|go(?:ne)?)(?: by| through| past| along)?(?: here| this way)$", "seen"],
	["(?:did|have) you (?:see|seen|notice) (?:where|if|whether|which way) (.+?) (?:went|gone|go|goes|is|was|has gone|ran|walked|came by|passed)$", "seen"],
	["(?:have|has) (?:you|any(?:one|body)(?: here)?) (?:ever |just |perhaps |maybe |already )?(?:seen|met|noticed|come across|run into|bumped into|spotted) (.+)$", "seen"],
	["(?:did|do) you (?:just |ever |happen to |perhaps )?(?:see|notice|spot|meet|run into) (.+?)(?: (?:pass|go by|walk by|come by|come through|today|this morning|earlier))*$", "seen"],
	["when did you (?:last )?see (.+?)(?: last)?$", "seen"],
	["(?:you )?seen (.+)$", "seen"],
	["(?:can|could|will|would) you (?:please |maybe |perhaps )?(?:take|lead|bring|guide|walk|show) me (?:the way )?(?:to|over to|up to|down to|where|around to|round to) (.+)$", "lead"],
	["(?:lead|show me|you lead) the way (?:back )?to (.+)$", "lead"],
	["(?:please |just )?(?:show|take|lead|bring|guide|walk) me (?:to |where |to where |the way to )?(.+?) lives$", "lead"],
	["(?:please |now |just )?show me (?:around |over |round |along )?to (.+)$", "lead"],
	["(?:please |now |just )?(?:take|lead|bring|guide|walk) me (?:to|over to|up to|down to|back to|round to|where) (.+)$", "lead"],
	["(?:please |just )?show me (?:the way (?:to|back to)|how to get to|where) (.+)$", "lead"],
	["(?:please |just )?show me (?:to )?((?:your|the) .+)$", "lead"],
	["(?:i want|i'd like|i would like) you to (?:take|lead|bring|guide|walk|show) me (?:to|the way to|where) (.+)$", "lead"],
	["(?:where|where's|where is|where are|where can|where do|where would|where could|where might) ?(?:is |are |'s )?(?:can |could |do |does |would |might |should )?(?:i |one |you |we )?(?:go to |go )?(?:to )?(?:buy|get|purchase|find me) (.+)$", "buy"],
	["(?:where|who) (?:do|can|does) (?:they|people|you|folk|one|anyone) (?:here )?sells? (.+)$", "buy"],
	["who (?:can|could|will|would|might) (?:sell|get|give) me (.+)$", "buy"],
	["i (?:need|want|could use|must have|have to get|need to get|want to get)(?: to buy| to get)? (?:a|an|some|a new|more|myself a|new) (.+)$", "need"],
	["(?:do you know |any idea |tell me )?(?:who|does any(?:one|body)|do they|does somebody|is there (?:any(?:one|body)|some(?:one|body)) (?:who|that)|any(?:one|body)(?: here| around here)?(?: who| that)?) (?:sells?|selling) (.+)$", "buy"],
	["i(?:'m| am) looking to buy (.+)$", "buy"],
	["(?:i (?:need|want|would like|have) to|i'd like to|i want to|i need to) (?:buy|purchase) (.+)$", "buy"],
	["where (?:does|do|did|would) (.+?) (?:live|stay|sleep|reside|dwell)$", "home"],
	["(?:in |on )?(?:which|what) (?:house|street|part of town|town|place|road|building) (?:does|do|is|can i find) (.+?)(?: live| stay| work| sleep| found)?(?: in| on| at)?$", "home"],
	["(?:which|what) (?:house|door|home|one|place) (?:is|belongs to|would be|has) (.+?)(?:'s|s')?$", "home"],
	["(?:does|do) (.+?) (?:live|stay|work|reside)(?: here| in this .*| around here| nearby)?$", "lives_here"],
	["(?:some(?:body|one)|they|he|she|people|i(?:'ve| have| was| am)?|a \\w+) (?:said|says|say|told|heard|think|believe|been told|hear)(?: me| us)?(?: that)? (.+?) (?:lives|works|stays|is living|is|would be)(?: around| somewhere)?(?: here| in this .*| nearby)?$", "home"],
	["is (?!there )(.+) (?:far|close|near|a long way|this way|that way)(?: off| away)?(?: from here| to here)?$", "where"],
	["is (?!there )(.+?) (?:home|in|about|around|here|in town|around here|still alive|still here|still around|on this island|near ?by|awake)$", "is_here"],
	["where(?:'s| is) (.+?)(?:'s|s') (?:house|home|place|door|hut)$", "home"],
	["where (?:does|do|would) (.+?) work$", "work"],
	["where(?:'s| is| are| was)? (.+?) (?:living|staying)$", "home"],
	["(?:i(?:'m| am) looking for|looking for|searching for|i(?:'m| am) (?:searching|hunting) for|i(?:'m| am) after) the (?:house|home) of (.+)$", "home"],
	["(?:i(?:'m| am) looking for|looking for|do you know) (.+?)(?:'s|s') (?:house|home|place)$", "home"],
	["(?:how (?:do|can|would|could) (?:i|you|we|one) (?:get|go|find my way|walk|come)(?: back| over| up| down)? to) (.+)$", "where"],
	["(?:how (?:do|can|would|could) i (?:find|reach)) (.+)$", "where"],
	["(?:which|what) way(?: is it)?(?: is| to| for| back to| do i go to| do i go for| leads to| would be| should i go to| do i take to)*(?: to)? (.+)$", "where"],
	["(?:what(?:'s| is) the (?:best |quickest |shortest |fastest )?way to) (.+)$", "where"],
	["(?:is it|how) (?:far|long|close)(?: is it| away is| off is| does it take| would it be)?(?: is| to| from here to| to get to| to walk to| until)* (.+)$", "where"],
	["where (?:do|does|did) (.+?) (?:start|begin|end|land|lead(?: to)?|lie|stand|stop|go to|run|hang out|gather|meet|sit)$", "where"],
	["i (?:forgot|don't (?:know|remember)|can't (?:find|remember)|lost)(?: where)?(?: i)?(?: left| put| parked| moored| is| to find)? (.+?)(?: anywhere)?$", "where"],
	["i(?:'m| am| was) (?:trying|told|asked|sent|supposed|ordered) to (?:get to|find|reach|meet|see|go to) (.+)$", "where"],
	["(?:is|are) there (?:(?:a|an|any|some|other|many)(?:where)?\\b ?)?(.+)$", "is_there"],
	["(?:do you have|have you got|got) (?:a|an|any) (.+?) (?:here|around here|in town|on this island|on the island|in this town|nearby)$", "is_there"],
	["(?:point me|directions|the way)(?: in the direction of| towards| toward| to| at)+ (.+)$", "where"],
	["(?:can you |could you |would you |please )*(?:tell me|give me)(?: the)? (?:directions|way) to (.+)$", "where"],
	["(?:.*\\b)?(?:know|knows|telling me|let me know|is|think|idea) (?:about )?where (.+?) (?:is|are|might be|may be|could be|would be|went|has gone|can be found)$", "where"],
	["(?:do you |any(?:one|body) )?(?:know|remember)s? (?:the|a|any) (?:way|road|path) to (.+)$", "where"],
	["where do you (?:think|reckon|suppose|believe) (.+?) (?:is|are|went|lives|might be|could be)$", "where"],
	["where (?:did|has|have) (.+?) (?:go|gone|went|run|run off|disappear(?:ed)?)(?: to)?$", "where"],
	["where (?:do|does) (.+?) (?:hide|camp|sleep|work|usually go|spend .*)$", "where"],
	["(?:can|could|would) you (?:please )?(?:tell|help) me (?:to )?(?:find|where(?: to find| i can find| i find| i'd find| i could find)?) (.+)$", "where"],
	["(?!.* (?:lives?|works?|stays?)$)(?:please )?(?:help me (?:to )?find|tell me where(?: to find| i can find| i'd find)?) (.+)$", "where"],
	["(?:(?:do|would|might|did) you (?:happen to )?know|any idea|have you any idea|any clue|you know|can you tell me|could you tell me|tell me|i wonder|i was wondering|does any(?:one|body)(?: here)? know) where (?:to find|(?:i )?(?:can|could|might|would) (?:i )?find|i find|i'd find|we can find) (.+)$", "where"],
	["(?:(?:do|would|might|did) you (?:happen to )?know|any idea|have you any idea|any clue|you know|can you tell me|could you tell me|tell me|i wonder|i was wondering|does any(?:one|body)(?: here)? know) where (.+?) (?:lives?|stays?|sleeps?)$", "home"],
	["(?:(?:do|would|might|did) you (?:happen to )?know|any idea|have you any idea|any clue|you know|can you tell me|could you tell me|tell me|i wonder|i was wondering|does any(?:one|body)(?: here)? know) where (.+?) works?$", "work"],
	["(?:(?:do|would|might|did) you (?:happen to )?know|any idea|have you any idea|any clue|you know|can you tell me|could you tell me|tell me|i wonder|i was wondering|does any(?:one|body)(?: here)? know) where (?:is |are )?(.+)$", "where"],
	["where (?:can|could|do|would|might|should|will) (?:i|we|you|one) (?:go to )?(?:find|look for|meet|see|reach|go for|go to find|get to) (.+)$", "where"],
	["where do ((?:you|they|people) (?:bury|sell|keep|put) .+)$", "where"],
	["where (?:would|could|might|will|should) (.+?) be(?: found)?$", "where"],
	["where(?:'s| is| are| was| were|'re) (.+)$", "where"],
	["(?:i(?:'m| am| was) (?:looking|searching|hunting|asking) for|(?:looking|searching|asking) for|i(?:'m| am) (?:trying|here|hoping) to find|trying to find|i(?:'m| am) after|i(?:'m| am) seeking|i seek|i (?:need|want|have|'d like|would like|must|'ve got) to (?:find|see|speak to|speak with|talk to|meet|get to|reach|go to)|i(?:'ve| have) (?:a |got a )?(?:parcel|letter|message|package|delivery|word|something) for|i(?:'ve| have) to (?:find|see|deliver this to)) (.+)$", "where"],
	["(?:i(?:'m| am) (?:supposed|meant) to (?:find|meet|see)) (.+)$", "where"],
	["(?:the )?(?:nearest|closest) (.+)$", "where"],
	["where (?!did|do|does|were|was|are you|have|has|will|would|the hell do)(.+)$", "where"],
	["(?:who(?:'s| is| was)) (?:that|this|he|she|the (?:man|woman|person|one|guy|lady|fellow) (?:over there|there|standing.*|behind.*|next to.*|beside.*|with.*))(?: (?:man|woman|person|guy|lady|fellow|one|there|over there|with .*|standing .*|next to .*|behind .*|beside .*|in .*))*$", "who_that"],
	["(?:do you know |any idea )?what(?:'s| is) (?:that|this|the) (?:man|woman|person|guy|lady|fellow|one)(?: over there| there)?(?:'s)? (?:name|called)$", "who_that"],
	["(?:what(?:'s| is) (?:his|her) name)$", "who_that"],
	["(?:(?:do you know|can you tell me|tell me|any idea) who) (?:that|this|he|she) (?:is|(?:man|woman|person|guy|lady|fellow)(?: over there| there)? is)$", "who_that"],
	["who ((?:runs|rules|governs|leads) (?:this|the) (?:place|island|town|city|village))$", "who"],
	["who(?:'s| is) ((?:in charge|the (?:mayor|governor|boss|ruler|chief))(?: here| of .+)?)$", "who"],
	["(?:who(?:'s| is| are| was)) (.+)$", "who"],
	["(?:do|did|would) (?:you|any(?:one|body)(?: here)?) (?:happen to |even |really )?know (?:of |about )?(.+)$", "who"],
	["(?:does|do|did) any(?:one|body)(?: here)? (?:go by|answer to|have|carry|use)(?: the)?(?: name)?(?: of)? (.+)$", "who"],
	["(?:have you |you |ever |you ever )+heard (?:of|about) (.+)$", "who"],
	["(?:does|do) the name (.+?) (?:mean|say|ring).*$", "who"],
	["tell me (?:something |more |everything |all )?(?:about|of) (.+)$", "who"],
	["(?:do you know |any idea |can you tell me |could you tell me |tell me |i(?:'d| would) like to know )who (.+?) (?:is|was)$", "who"],
	["what (?:do|can) you (?:know|tell me|say) (?:about|of) (.+)$", "who"],
	["(?:what kind|what sort) of (?:person|man|woman) is (.+)$", "who"],
	["what does (.+) do(?: for (?:a living|work))?$", "who"],
	["you know (.+)$", "who"],
]
const YOU := [
	["are_you", "^((are|r) you|you are|you're|you must be|is your name|would you be|which (one )?of you is|are you called) (?!(a|an|the|my|ok|okay|alright|sure|from|in|on|with|busy|hungry|afraid|happy|sad|tired|mad|crazy|angry|going|coming|looking|free|married|alone|good|well|there|here|doing|new|kidding|serious|joking|ready|still|really|not|able|insane|drunk|sick|hurt|dead|lost|rich|poor|strong|brave|kind|stupid|dumb|ugly|beautiful|pretty|\\w+ing|\\w+ed)\\b)(?<who>[a-z'\\-]+( [a-z'\\-]+)?)$"],
	["is_that", "^(is|was) (that|this|he|she|it) (?!(a|an|the|my|your|his|her|right|true|ok|okay|safe|good|far|all|it|here|there|so|really|enough|why|how|what|where|possible|dangerous|allowed|free|for|from|worth|yours|mine|\\w+ing|\\w+ed|dead|alive|home|in|around|about|well|nice|bad|tall|old|young|short|rich|poor|married|mad|crazy|kind|friendly|strong|on|at|with|not|still)\\b)(?<who>[a-z'\\-]+( [a-z'\\-]+)?)( over there| there| here)?$"],
	["who_you", "^(who (are|r) you|who (might|may) you be|(tell me )?(what|what's|whats) (is |are )?(your|you're|you) (name|called)( .*)?|your name|(and )?you are|what('s| is| are| should i| do i| do they| do people| can i| shall i)( the name| call| they call)+( you)?|who am i (talking|speaking) (to|with)|(may|can|could) i (know|ask|have|get) your name|(tell|give) (me )?your name|(what's|what is|what was) your name( again)?|who was that you said you are|your name( is)?|(tell me )?who you are|introduce yourself|have you (got )?a name|do you have a name|i don't know your name)$"],
	["job_you", "^(what (do|are) you do(ing)?( here| all day| for (a living|work|money|a job))?|what('s| is) (your|you're) (job|trade|work|profession|craft|role|occupation|business)( here)?|what do you work( as| at)?|do you (have a job|work( here)?)|what are you|how do you (earn|make) (your|a) (living|bread|money|coins?)|what (line|kind|sort|type) of work .*|what do you do (around|round|in|on|all|with|for) .*|(are you|you) a (farmer|fisher|fisherman|trader|sailor|soldier|marine|weaver|miner|woodcutter|navigator|merchant|smith)|who do you work for)$"],
	["work_you", "^(where (do|are|r) you (work|working)|where('s| is) your (work ?place|shop|bench|field|farm|mine))$"],
	["islands", "^((what|which) (other )?islands (are|lie|is) (there|near|close|around|out)( .*)?|(what|which)('s| is) the (nearest|closest|next) island|(are there|is there) (any |an)?(other )?islands? (near|close|around)?.*|where can i sail( to)?)$"],
	["live_you", "^(where (do|are|r) you (live|living|sleep|stay|staying|dwell)|where('s| is) your (house|home|place|door|hut)|which (house|one|door) is yours|do you live (here|near ?by|around here|close by|far|in town|on this island)|(show me|tell me) where you live)$"],
	["here", "^(where (am i|are we|am i now|the hell am i|is this|exactly am i)|what('s| is) this (place|town|island|village|street|city|hamlet|road|area)( called| here| like)?|(what|which) (town|island|street|place|village|city|road) (is this|am i (in|on)|are we (in|on)|is it)|what('s| is) the name of (this|the) (place|town|island|street|village|city|road)|what('s| is) (the )?(place|island|town|street) called|what do you call this (place|town|island|street|village)|i don't know where i am|where (on earth|in the world) am i)$"],
]


## What the line asks, or {}. raw: with its capitals, for the name.
static func ask(text: String) -> Dictionary:
	if text.length() > 220:
		return {}
	var s := plain(text)
	if s == "" or _re("\\bwhere (did|were|was|have|had) (you|i|he|she|they|we)\\b(?! last)|\\bwhere (do|does|are) (you|they|he|she) (come|from|going|headed|off)|\\bwhere('s| is) (it|this|that) (going|headed|from)|\\b(don't|do not) (take|lead|bring|show|guide|walk) me\\b|\\bto sea with\\b|\\btell me (a (joke|story|secret|tale|lie)|your (?!name)|something\\b(?! about)|the truth|more$|how|why|what (you|it|happened))").search(s):
		if not _re("\\bwhere did (you|they) (last )?see\\b").search(s):
			return {}
	var whole := thing_whole(s)
	for y: Array in YOU.filter(func(y: Array) -> bool: return not y[0] in ["are_you", "is_that"]):
		if _re(y[1]).search(whole):
			return {"kind": y[0], "what": ""}
	# the last sentence that asks something ("I have a letter. Do you know Kai Hook?")
	s = _re("^(where|who|what|how) (the (hell|devil|heck)|on earth|in the world|exactly|precisely) ").sub(s, "$1 ")
	var parts := Array(_re(" [.!?;] | - |(?<= )but (?=where|do|can)|(?<=,) (?=where|do you know|can you|could you|have you|who|which way|how do|is there|are there|is (?:he|she|it|there)|does)").sub(s + " ", "\n", true).split("\n", false))
	var late := _re("^.{3,}? (?=(?:where(?:'s)?|do you know|have you seen|is there|who sells|which way|how do i get) )").search(s)
	if late:  # ("im hungry where can i get food")
		parts.push_front(s.substr(late.get_end()))
	for k in range(parts.size() - 1, -1, -1):
		var part: String = _re("^[ ,.!?]+|[ ,.!?]+$").sub(_re("^((and|but|so|then|also|please|or|well|because|cause|now|friend|sir|,) |(can|could|would|will) you (please |maybe |perhaps |kindly )*(?=point|tell|help|give|show|take|lead|guide|bring|walk|describe))+").sub(str(parts[k]).strip_edges(), ""), "", true)
		part = _re("( (today|now|these days|at the moment|right now|at this (hour|time)( of (the )?day)?|lately|this (morning|evening)|exactly|again|anyway|tonight|by now))+$").sub(part, "")
		for y: Array in YOU:
			var m := _re(y[1]).search(part)
			if m:
				if y[0] in ["are_you", "is_that"]:
					var who: String = m.get_string("who").trim_suffix(" there").trim_suffix(" over")
					if y[0] == "is_that" and not named_like(who, text) or who.split(" ").size() < 2 and not _re("(?-i)\\b" + who.capitalize()).search(text) and not text.to_lower() == text:
						continue
					return {"kind": y[0], "what": who, "name": true}
				return {"kind": y[0], "what": ""}
		var doing := _re("^(?:do you know |any idea |tell me |i wonder |you know |i need to know )?(?:where|who|(?:can|could|would) (?:some(?:one|body)|any(?:one|body))|i (?:want|need|have|would like|'d like) to|how(?= (?:can|do|could) i (?:earn|make|get|find) )|is there (?:a place|somewhere|anywhere)|(?:i need|i'm looking for|i want|find me|i am looking for) (?:a place|somewhere)|(?:somewhere|a place)) (?:where )?(?:can |could |do |might |should |would |to |will )?(?:i |one |you |we )?(?:can |could |might |go to |go and |go )*(.+)$").search(part)
		if doing:
			var verb := thing(doing.get_string(1))
			for d: Array in DOING:
				if _re("^(%s)$" % d[1]).search(verb):
					return {"kind": "where", "what": {"sleep": "place to sleep", "board": "notice board", "eat": "food", "law": "marines"}.get(d[0], d[0]), "name": false}
		for w: Array in WHERE:
			var m := _re("^" + w[0]).search(part)
			if m == null:
				continue
			var what := thing(m.get_string(1)) if m.get_group_count() > 0 else ""
			var kind: String = w[1]
			if kind == "who_that":
				return {"kind": kind, "what": part}
			if kind == "need":  # ("I need a bed", "I need a new sword"; "I need a hug" is talk)
				if place(what) in ["", "board", "water", "trader"] and not WARE.any(func(x: String) -> bool: return what.contains(x)):
					break
				kind = "buy" if WARE.any(func(x: String) -> bool: return what.contains(x)) else "where"
			if kind == "buy" and place(what) in ["dock", "shipyard"]:
				kind = "where"
			if what == "" or _re(NOT_A_THING).search(what):
				break
			if kind in ["lives_here", "is_here"]:
				if what.begins_with("it ") or what in ["it", "this", "that", "there", "everything", "all", "she", "he"] and kind == "is_here" and not named_like(what, text) and not him(what) or what in ["you", "i", "we", "they", "people", "it"]:
					break
				kind = "home" if kind == "lives_here" and role(what) == "" else "where"
			if kind in ["where", "who", "seen", "lead"] and _re("^(it$|to|if|how|why|when|what|that|whether|i|you|we|because|the (way|answer|truth|time|weather|score|rules|difference)|wrong|going|up|on your|better|right|fault|there|here|the sea|a good|an? \\w+ (joke|song|story)|any (songs?|stories|jokes|good \\w+))\\b(?! find| get to)").search(what) and place(what) == "":
				break
			if kind == "is_there":
				if place(what) == "" and role(what) == "":
					break
				kind = "where"
			if kind == "home":
				what = what.trim_suffix("'s").trim_suffix("'")
			var out := {"kind": kind, "what": what}
			if kind in ["home", "work"]:
				out = {"kind": "where", "what": what, "at": kind}
			if _re("^(where )?(your|you) (house|home|place|door)$|^where you live$").search(what):
				return {"kind": "lead" if kind == "lead" else "live_you", "what": "your house"}
			if him(what):  # ("I have a letter for Kai Hook. Where is he?")
				var said := called(text)
				if said != "":
					out.what = said
					what = said
			out.name = named_like(what, text)
			if kind == "who" and not out.name and not him(what) and role(what) == "" and place(what) == "":
				break  # ("who is the strongest pirate?": that is talk)
			return out
	var here := _re("^is this (?:place |town |island |the (?:town|island|village) of |street )?(.+)$").search(whole)
	if here and named_like(here.get_string(1), text) and not _re("^(your|my|a|an|the|his|her|good|enough|true|right|safe)\\b").search(here.get_string(1)):
		return {"kind": "here", "what": here.get_string(1)}
	# just a name or a place with a question mark: "the dock?", "Kai Hook?"
	if text.strip_edges().ends_with("?") and s.split(" ").size() <= 5:
		var what := thing(s)
		if place(what) != "" or role(what) != "" or (named_like(what, text) and what.split(" ").size() == 2 and not _re("^(what|who|why|how|when|really|is|are|do|can|you|your|and|so)\\b").search(what)):
			return {"kind": "where", "what": what, "name": place(what) == "" and role(what) == "", "short": true}
	return {}


## Somebody's name in the line, as names are written: "Kai Hook", or "for Anna", "called Tom". "" = none.
static func called(raw: String) -> String:
	var m := RegEx.create_from_string("\\b([A-Z][a-z'\\-]+ [A-Z][a-z'\\-]+)\\b").search(raw)
	if m == null:
		m = RegEx.create_from_string("\\b(?:for|named|called|to|find) ([A-Z][a-z'\\-]+)\\b").search(raw)
	var out := m.get_string(1).to_lower() if m else ""
	return "" if out == "" or place(out) != "" or out.get_slice(" ", 0) in ["good", "do", "where", "hey", "hello", "the", "is", "can"] else out


## What traders sell, in plain words.
const WARE := ["sword", "cutlass", "blade", "knife", "axe", "pistol", "gun", "powder", "shot", "bullet", "bandage", "food", "fish", "meal", "bread", "weapon", "sabre", "rapier", "spear", "musket", "grenade", "hammer", "pike", "harpoon", "medicine", "ammo", "club"]


static func thing_whole(s: String) -> String:
	return _re("^(can|could|would|will) you (please )?(tell|say) (me )?(?=who|what|where|your)|^(may i ask|do you mind telling me|tell me|and|but) (?=who|what|where)").sub(_re("[ ?!.,]+$").sub(_re(",? (then|again|anyway|exactly|please|friend|sir|madam|mate|stranger|by the way|here|now)[ ?!.]*$").sub(s, ""), ""), "")


## Written like a name: with a capital in the raw text, or two words that are no words of ours.
static func named_like(what: String, raw: String) -> bool:
	if what == "" or him(what):
		return false
	var words := what.split(" ", false)
	if words.size() > 4 or _re("^(\\w+est|best|most|first|last|only|same|king|queen|captain|enemy|boss|leader|other|people|folk|men|women|ones?|marines?|pirates?|way|dream|reason|matter|point|meaning)\\b|\\b(of|that|who|which|in|on|when|is|was|are)\\b").search(what):
		return false
	var caps := 0
	for w: String in words:
		var at := raw.findn(w)
		if at >= 0 and raw[at] != raw[at].to_lower():
			caps += 1
	return caps >= 1 or words.size() <= 2 and place(what) == "" and role(what) == "" and not _re("^(work|job|food|something|anything|nothing|money|help|trouble|songs?|jokes?|news|rumou?rs?|treasure|luck|love)\\b").search(what)


# ---------------------------------------------------------------- places and trades by their common words

const PLACES := [
	["shipyard", "ship ?yards?|shipwrights?|boat ?yards?|(ship|boat) ?builders?|shipbuilding|dry ?dock|(somewhere|someone|somebody|place|anyone) to (repair|fix|mend|build|refit) (my|a|the) (boat|ship)"],
	["boat", "(my|our) (boat|ship|sloop|vessel)"],
	["board", "(notice|job|bulletin|message|quest) ?boards?|boards?|notices|(paid )?(work|jobs?)( to do)?|(somewhere|place) to work"],
	["dock", "(the )?(ships|boats) (land|come in|arrive|tie up|moor|dock|leave)( from)?|(they|you|people) (sell|keep|buy) (the |your )?(boats|ships)|(the )?(docks?|harbou?rs?|ports?|piers?|jett(y|ies)|quays?|wharfs?|wharves|marina|boats?( (seller|dealer|shop|for sale))?|ships?( for sale)?|moorings?|landing( stage)?)"],
	["market", "markets?( ?place| ?square| ?stalls?)?|bazaar|stalls?"],
	["trader", "traders?|merchants?|shops?|stores?|shop ?keepers?|store ?keepers?|sellers?|vendors?|(general|food|weapons?|sword|gun|arms) (store|shop|dealer|seller|trader)|grocers?|bakers?|bakery|butchers?|somewhere to (buy|sell|trade|shop)( .*)?|place to (buy|sell|trade|shop)( .*)?"],
	["square", "(town |village |main |city )?(squares?|plaza)|town cent(re|er)|cent(re|er)( of (the )?(town|village|city))?|middle of (the )?(town|village|city)|fountain|well|town hall"],
	["law", "marines?( (base|post|fort|station|barracks))?|navy|soldiers?|guards?|(town )?watch|police|fort(ress)?|(marine |navy |military )?base|barracks|law|headquarters|hq|sheriff|garrison|prison|jail|gaol"],
	["sleep", "inns?|taverns?|pubs?|bars?|beds?|rooms?( to (rent|let|sleep))?|hotels?|lodgings?|hostels?|motels?|(somewhere|some place|place|anywhere|house|home|room|bed)( (safe|warm|cheap|dry))? (to|for) (sleep|stay|rest|spend the night|lie down|rent|sleeping|the night|let|live)|(house|home)s? (to|for) (rent|let|sale|buy)|to sleep|shelter"],
	["graves", "you (bury|put|keep) (your|the) dead|they (bury|put|keep) (their|the|your) dead|grave ?yards?|cemeter(y|ies)|graves?|church ?yard|burial (ground|place)|tombs?|where (you|they) bury (your|the|their) dead"],
	["chapel", "church(es)?|chapels?|temples?|shrines?|priests?|(somewhere|place) to pray"],
	["beach", "beach(es)?|shores?|sea ?shore|coast|sea|sea ?side|sand|water ?front"],
	["water", "(fresh |clean |drinking )?water( to drink)?|rivers?|streams?|lakes?|ponds?|waterfalls?|fresh water|bridges?"],
	["town", "(next|nearest|other|another|closest|biggest) (town|village|settlement|hamlet|city)|towns?|villages?|another (town|village)|settlement"],
	["island", "(next|nearest|other|another|closest)? ?islands?"],
	["sight", "(somewhere|something|anything|place) (fun|nice|worth (seeing|a look|visiting)|beautiful|interesting|special|pretty)|sights?|land ?marks?|views?|look ?out"],
	["eat", "(somewhere|something|place|anything|anywhere) to (eat|drink)|food|meals?|bread|breakfast|dinner|lunch|supper|restaurants?|water to drink"],
	["healer", "(patch|bandage|sew|stitch) me( up)?|(heal|treat|help|cure) (me|my wounds?)|doctors?|healers?|surgeons?|physicians?|medics?|medicine|hospitals?|apothecar(y|ies)|bandages?|nurse"],
]
## What people of a trade are called -> the role in the game ("" of its own = no such trade among the islanders).
const ROLES := [
	["fisher", "fishers?|fisher ?(man|men|woman|women|folk)|anglers?"], ["farmer", "farmers?|farm|farms|growers?|peasants?|gardeners?|field ?hands?"], ["weaver", "weavers?|tailors?|cloth ?(maker|seller)s?|seamstress(es)?|dress ?makers?|sail ?makers?"],
	["miner", "miners?|mine|mines"], ["woodcutter", "wood ?cutters?|lumber ?jacks?|loggers?|carpenters?|foresters?"], ["navigator", "navigators?|pilots?|(someone|somebody|anyone) (who|to) (can )?(read charts|navigate)"], ["hermit", "hermits?|wise (man|woman)|old hermit"],
	["official", "in charge( here)?|(who )?(runs|rules|governs|owns|leads) (this|the) (place|island|town|city|village)|who(ever)?('s| is) in charge( here)?|mayors?|governors?|officials?|rulers?|chiefs?|magistrates?|(person|man|woman|one) in charge|who(ever)? (runs|rules) (this|the) (place|island|town)"], ["smith", "(who |someone who |somebody who )?(makes?|forges?|sharpens?|mends?|fix(es)?) (the |my |a )?(swords?|blades?|weapons?|knives|iron|guns?|horseshoes)|(black)?smith(s|y|ies)?|forges?|weapon ?smiths?|armou?rers?|gun ?smiths?|black ?smith'?s?|iron ?monger"],
	["pirate", "pirates?|buccaneers?|sea dogs?"], ["thug", "thugs?|brutes?|bull(y|ies)|trouble ?makers?|criminals?"],
]


## The place a word means, or "" ("harbour" -> "dock"). Small slips are forgiven ("harbr", "notice bord").
static func place(what: String) -> String:
	return _of(PLACES, what)


static func role(what: String) -> String:
	return _of(ROLES, what)


static func _of(list: Array, what: String) -> String:
	var s := what.strip_edges()
	if s == "":
		return ""
	for p: Array in list:
		if _re("^((a|an|the|some|any|your|local|good|nearest|closest|island's|town's|old) )*(%s)( (here|around here|near here|in town))?$" % p[1]).search(s):
			return p[0]
	if s.length() >= 5:
		for p: Array in list:
			for w: String in _plain_words(p):
				if absi(w.length() - s.length()) <= 1 and w[0] == s[0] and off(w, s) <= (1 if w.length() < 8 else 2):
					return p[0]
	return ""


const SPELL := {"shipyard": ["shipyard", "shipwright"], "board": ["notice board", "noticeboard"], "dock": ["harbour", "harbor"], "market": ["market", "marketplace"], "trader": ["trader", "merchant", "shopkeeper"], "square": ["square", "fountain"], "law": ["marines", "soldiers", "fortress", "barracks"],
	"sleep": ["tavern", "lodging"], "graves": ["graveyard", "cemetery"], "chapel": ["church", "chapel", "temple", "shrine"], "beach": ["beach", "shore"], "water": ["river", "waterfall"], "healer": ["doctor", "healer", "bandages"],
	"fisher": ["fisherman", "fisher"], "farmer": ["farmer"], "weaver": ["weaver", "tailor"], "miner": ["miner"], "woodcutter": ["woodcutter", "carpenter"], "navigator": ["navigator"], "official": ["mayor", "governor"], "smith": ["blacksmith", "smith", "smithy"]}


static func _plain_words(p: Array) -> Array:
	return SPELL.get(p[0], [])


# ---------------------------------------------------------------- names

## How many letters two words are apart (one swapped pair counts once).
static func off(a: String, b: String) -> int:
	var n := a.length()
	var m := b.length()
	if absi(n - m) > 3:
		return 9
	var last2: Array = []
	var last: Array = range(m + 1)
	for i in range(1, n + 1):
		var row: Array = [i]
		for j in range(1, m + 1):
			var c := 0 if a[i - 1] == b[j - 1] else 1
			var best := mini(mini(int(row[j - 1]) + 1, int(last[j]) + 1), int(last[j - 1]) + c)
			if i > 1 and j > 1 and a[i - 1] == b[j - 2] and a[i - 2] == b[j - 1]:
				best = mini(best, int(last2[j - 2]) + 1)
			row.append(best)
		last2 = last
		last = row
	return last[m]


static func _near(said: String, name: String) -> bool:
	return said == name or name.length() >= 4 and said.length() >= 4 and said[0] == name[0] and off(said, name) <= (1 if name.length() < 8 else 2)


## Which of these names was said: indexes, best kind of match only. names = full names. First the whole name, then the whole
## name with slips, then a first or last name, whole words only ("also" is no "Al").
static func names_in(text: String, names: Array) -> Array:
	var words := Array(_re("[^a-z0-9'\\- ]").sub(text.to_lower().replace("’", "'"), " ", true).split(" ", false)).map(func(w: String) -> String: return w.trim_suffix("'s").trim_suffix("'"))
	var line := " " + " ".join(words) + " "
	var out: Array = []
	for i in names.size():
		if line.contains(" " + str(names[i]).to_lower() + " "):
			out.append(i)
	if not out.is_empty():
		return out
	for i in names.size():
		var parts := str(names[i]).to_lower().split(" ", false)
		if parts.size() < 2:
			continue
		for k in words.size() - parts.size() + 1:
			var all := true
			for j in parts.size():
				all = all and (_near(words[k + j], parts[j]) or words[k + j].length() >= 3 and parts[j].length() >= 3 and words[k + j][0] == parts[j][0] and off(words[k + j], parts[j]) <= 1)
			if all:
				out.append(i)
				break
	if not out.is_empty():
		return out
	for exact: bool in [true, false]:
		for i in names.size():
			var parts := str(names[i]).to_lower().split(" ", false)
			if parts.is_empty():
				continue
			for p: String in [parts[0], parts[-1]]:
				if p.length() > 1 and not p in COMMON and words.any(func(w: String) -> bool: return w == p if exact else (w.length() >= 5 and not w in COMMON and _near(w, p))):
					out.append(i)
					break
		if not out.is_empty():
			return out
	return out


## Names that are also words people use: only taken for names if the whole name is said.
const COMMON := ["may", "will", "hook", "rose", "mark", "grace", "hope", "faith", "joy", "drew", "bill", "pat", "rob", "sue", "an", "in", "the", "to", "for", "storm", "reef", "rook", "sail", "anchor", "tar", "bay", "wells", "banks", "rivers", "wood", "stone", "hill", "marsh", "rock", "salt", "gold", "silver", "young", "long", "short", "strong", "black", "white", "brown", "green", "grey", "gray", "red", "there", "here", "where", "that", "this", "them", "they", "about", "would", "could", "should", "have", "please", "thing", "house", "street", "north", "south", "east", "west"]


# ---------------------------------------------------------------- who knows whom

## How well somebody knows somebody else, from what they could know: "family", "close" (works beside, lives next door, has a memory of them),
## "town" (everybody knows them, or this one happens to), "island" (heard the name: which town, no more), "" (never heard).
## s, t: {id, role, home: Vector2, work: Vector2, town, island, family: [], sociability, memories: bool, newcomer: bool}
static func acquainted(s: Dictionary, t: Dictionary) -> String:
	if str(t.id) in s.get("family", []) or str(s.id) in t.get("family", []):
		return "family"
	if s.get("island", "") != t.get("island", "") or s.get("newcomer", false):
		return "close" if s.get("memories", false) else ""
	if s.get("memories", false) or (s.home as Vector2).distance_to(t.home) < 45.0 or (s.work as Vector2).distance_to(t.work) < 22.0 or s.role == t.role and s.town == t.town and not s.role in ["thug", "pirate"]:
		return "close"
	var roll := posmod(hash([str(s.id), str(t.id), "knows"]), 1000) / 1000.0
	if s.town == t.town:
		if t.role in ["trader", "navigator", "official", "mentor", "brute", "thug"] or s.role in ["trader", "official"] or t.get("many", 0) < 120 and roll < 0.85:
			return "town"
		return "town" if roll < clampf(0.35 + 0.5 * float(s.get("sociability", 0.5)), 0.0, 0.9) else ("island" if roll < 0.95 else "")
	if t.role in ["official"] or s.role == "trader":
		return "town" if roll < 0.7 else "island"
	return "island" if roll < 0.35 + 0.3 * float(s.get("sociability", 0.5)) else ""


## Is this one of those who are sure of things and wrong? About people they hardly know, one in nine or so, always the same.
static func mistaken(who: String, about: String, patience: float) -> bool:
	return posmod(hash([who, about, "wrong"]), 1000) / 1000.0 < 0.16 - 0.12 * patience


## The compass in words for a talk: "to the north-west".
static func side(d: Vector2) -> String:
	const NAMES := ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]
	return NAMES[posmod(int(round(d.angle() / (PI / 4.0))), 8)]


## A round number of metres, as people say it.
static func about(m: float) -> int:
	return maxi(int(round(m / 10.0)) * 10, 10) if m < 200.0 else (int(round(m / 50.0)) * 50 if m < 1000.0 else int(round(m / 100.0)) * 100)
