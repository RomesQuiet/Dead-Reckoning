extends "res://tests/test_base.gd"
## 2026-12-27, developer: "I said I would pay, she said she had sailed with me!... she gave a new price, I said fine, and nothing
## happened!" A price stands, a yes is a yes, big words are weighed, and whoever signs on is really in your crew.

const Bargain := preload("res://src/sim/bargain.gd")
const Deeds := preload("res://src/view/deeds.gd")


func _init() -> void:
	scene_path = "res://src/view/main.tscn"


func _read() -> void:
	for t: String in ["fine", "Fine, I'll pay.", "ok deal", "Alright then", "yes", "Sure, here you go", "I will pay it", "Agreed!"]:
		check(Bargain.read(t).yes, "\"%s\" is a yes" % t)
	for t: String in ["I won't pay that", "no", "I will not pay but I can prove my greatness", "that is not fine", "never mind", "where do you live?", "I can't pay so much"]:
		check(not Bargain.read(t).yes, "\"%s\" is not" % t)
	var g := Bargain.read("I won't pay, but I can prove my greatness to you")
	check(g.wont_pay and g.proof and not g.drop, "big words instead of coins are heard as that")
	check(Bargain.number("how about 2,000 coins?") == 2000 and Bargain.number("2k") == 2000 and Bargain.number("no idea") == 0, "sums are read")
	check(Bargain.read("could you sail with me?").crew and Bargain.read("join my crew").crew and not Bargain.read("nice boat").crew, "asking somebody aboard is heard")
	check(Bargain.read("I stole your money").confess and Bargain.read("i robbed your chest yesterday").confess and not Bargain.read("I took a walk").confess, "owning up is heard")
	check(Bargain.read("I am a brute").about_me and not Bargain.read("you are a brute").about_me, "what you say of yourself is no insult")


## Orders as players type them (tests/fixtures/talk_orders.txt).
func _orders() -> void:
	var good := 0
	var all := 0
	for l: String in FileAccess.get_file_as_string("res://tests/fixtures/talk_orders.txt").replace("\r", "").split("\n", false):
		var c := l.split("|")
		all += 1
		if Bargain.orders(c[0]) == c[1]:
			good += 1
		else:
			print("   not understood: \"%s\" (want %s, got %s)" % [c[0], c[1], Bargain.orders(c[0])])
	check(all >= 50 and good >= all - 2, "%d of %d orders as players type them are understood" % [good, all])


func run() -> void:
	_read()
	_orders()
	var on := [{"text": "Leave"}, {"text": "Got any work for me?"}, {"text": "Let's trade."}]
	check(Bargain.picks("Hey, is there any job I could do?", on, {}).get("choice") == 1 and Bargain.picks("show me your wares", on, {}).get("choice") == 2 and Bargain.picks("Where do you live?", on, {}).is_empty(), "the plainest lines need no AI")
	check(Bargain.picks("Don't worry, I'll beat that Brawler for you!", on, {"promise": {}}).get("label") == "promise" and Bargain.picks("I will not help you", on, {"promise": {}}).is_empty(), "a promise is one")
	var can := {"asks_way": 1, "asks_rumour": 1, "asks_lesson": 1, "gives": 1}
	for t: Array in [["Take me to your house.", "asks_way"], ["Can you show me the way to the dock?", "asks_way"], ["Heard any rumours lately?", "asks_rumour"], ["Could you teach me how to fight?", "asks_lesson"], ["Here, take 20 coins. A present.", "gives"],
			["Take me with you!", ""], ["Can you keep a secret?", ""], ["I'll give you 50 coins if you come with me", ""], ["Take 200 coins to rob him", ""], ["What do you think of the Marines?", ""], ["Can you lend me 100 coins?", ""]]:
		check(Bargain.picks(t[0], on, can).get("label", "") == t[1], "\"%s\" is %s" % [t[0], t[1] if t[1] != "" else "for the AI"])
	check(not Bargain.could_be("What do you do all day?", "Got any work for me?") and Bargain.could_be("Need a hand with anything?", "Got any work for me?"), "asking what they do is not asking for work")
	var gen: Node = main.get_node("Generated")
	await wait(150)
	player.coins = 100000
	player.crew = []
	var who: Array = get_nodes_in_group("npc").filter(func(n: Node3D) -> bool: return n.is_physics_processing() and n.navigation <= 0.0 and n.can_talk() and not str(n.name) in ["StartMentor", "StartBrute"])
	check(who.size() > 2, "people about")
	for w: Node3D in who:
		w.faction = ""
	var n: Node3D = who[0]
	n._stats.traits.merge({"greed": 0.6, "curiosity": 0.4, "bravery": 0.2, "aggression": 0.1, "pride": 0.3}, true)
	n.traits = n._stats.traits
	check(Deeds.answer(n, "fine").is_empty(), "no bargain on: a yes means nothing special")
	var r := Deeds.ask(n, "crew", null, 0.0)
	var b := Deeds.bargain(n)
	check(not r.ok and not b.is_empty() and r.line.contains(str(b.price)), "asked aboard, they name a price: \"%s\"" % r.line)
	var again := Deeds.ask(n, "crew", null, 0.0)
	check(Deeds.bargain(n).price == b.price and again.line.contains(str(b.price)), "asked again, it is the same price")
	var brag := Deeds.answer(n, "I won't pay, but I can prove my greatness")
	check(not brag.is_empty() and not brag.ok and brag.line.length() > 5, "big words get an answer to the point: \"%s\"" % brag.line)
	check(Deeds.answer(n, "What if I paid you 100000 coins to rob the man next to you?").is_empty() and not n.id in player.crew, "a new request with a sum in it is no offer for the old one")
	var price: int = Deeds.bargain(n).price
	n.get_meta("bargain").proof = false
	var had: int = player.coins
	var ok := Deeds.answer(n, "fine, I'll pay")
	check(ok.ok and player.coins == had - price and n.id in player.crew and n.following, "\"fine, I'll pay\": paid %d, and they are in your crew (\"%s\")" % [had - player.coins, ok.line])
	# a bold one wants to see it: the fight, then half
	var m: Node3D = who[1]
	m._stats.traits.merge({"greed": 0.6, "curiosity": 0.4, "bravery": 0.9, "aggression": 0.6, "cunning": 0.6}, true)
	m.traits = m._stats.traits
	Deeds.ask(m, "attack", who[2], 0.0)
	Deeds.ask(m, "crew", null, 0.0)
	var full: int = Deeds.bargain(m).price if not Deeds.bargain(m).is_empty() else 0
	check(full > 0, "the bold one has a price too (%d)" % full)
	var dare := Deeds.answer(m, "I can prove I'm the greatest captain")
	check(Deeds.bargain(m).proof and dare.line != "", "they want to see it: \"%s\"" % dare.line)
	check(Deeds.answer(m, "ok").get("spar", false), "\"ok\" starts the friendly fight")
	m.start_spar()
	m.end_spar("player_won")
	check(Deeds.bargain(m).price < full * 0.6, "you win: half the price (%d of %d)" % [Deeds.bargain(m).price, full])
	player.coins = 5
	var short: String = Deeds.answer(m, "deal").line
	check(short.contains("5") or short.contains(str(Deeds.bargain(m).price)), "a yes without the coins is told so")
	check(Deeds.answer(m, "never mind").ok == false and Deeds.bargain(m).is_empty(), "never mind ends it")
	# the talk box says it, and closes on a deal
	player.coins = 100000
	var box: Node = get_first_node_in_group("dialogue_box")
	box.open(m)
	Deeds.ask(m, "crew", null, 0.0)
	box._plainly(m, "deal", Deeds.answer(m, "deal"))
	check(m.id in player.crew and box.last_line != "", "in the box as well: \"%s\"" % box.last_line)
	await create_timer(2.2, true, false, true).timeout
	check(not box.is_open(), "...and the talk is over")
	# somebody who only goes with you for a day comes aboard as well, and ashore again
	var guest: Node3D = who[2]
	guest.following = true
	guest.global_position = player.global_position + Vector3(1, 0, 0)
	root.get_node("Errands").crew_aboard(player)
	check(guest.aboard, "a guest comes aboard with you")
	root.get_node("Errands").crew_ashore(player)
	check(not guest.aboard and guest.following and guest.visible, "...and steps ashore with you")
