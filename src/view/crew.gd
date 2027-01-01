extends Node
## Life aboard (developer, 2026-12-28: "build all of them, start with talking to the crew at sea"): your crew stand on deck as themselves, you talk to
## them there, each can be given a post, they want wages and food, and a crew that has had enough of you takes the ship.
## Child "Crew" of Errands (`Errands.mates`). Rules in numbers and words: data/crew.json. What is kept: player.crew_book; the food is the ship's (boat.gd stores).

const Data := preload("res://src/sim/data.gd")
const Traits := preload("res://src/sim/traits.gd")
const Deal := preload("res://src/view/deal.gd")
const Trade := preload("res://src/sim/trade.gd")
const WorldGen := preload("res://src/sim/worldgen.gd")
const Transit := preload("res://src/view/transit.gd")
const POSE := {"": "Unarmed_Idle", "sails": "Unarmed_Idle", "guns": "Unarmed_Idle", "lookout": "idle_foldarms", "fish": "Unarmed_Idle", "repairs": "fixing_kneeling"}
## What you can shout at them while you type: words -> post.
const ORDERS := [["guns", "\\b(man|to|on|load|stand (to|by)) (the |a )?(guns?|cannons?)\\b"], ["sails", "\\b(trim|mind|take|to|work|man|on) the (sails?|sheets?|rigging)\\b"],
	["lookout", "\\b(keep|be|as|on|take) (a |the |your )?(good )?(look ?out|watch)\\b|\\bkeep your eyes (open|peeled)\\b"], ["fish", "\\b(catch|get)\\b.{0,12}\\bfish\\b|\\b(go|start|do some) fishing\\b"],
	["repairs", "\\b(mend|repair|fix|patch)\\b.{0,14}\\b(hull|ship|boat|leaks?|her)\\b"]]

var rules: Dictionary = Data.load_json("res://data/crew.json")
var trouble := {}  ## the crew has had enough: {why, until (game minutes), asked}
var _posts := {}  ## who stands where on deck: npc -> [deck-local place, facing, post]
var _tick := 0.0
var _say_left := 30.0
var _then := -1.0  ## the world's clock at the last tick
var _calm_until := 0.0
var _hunger := 0.0  ## days without food, not yet counted against you
var _spied := {}  ## what the lookout has already called
var _coast := 0.0


func _ready() -> void:
	name = "Crew"
	process_priority = 100  # (after the ship has moved, or they would trail behind her)


func _player() -> Node3D:
	return get_tree().get_first_node_in_group("player")


func _gen() -> Node:
	return get_tree().get_first_node_in_group("world_gen")


# ---------------------------------------------------------------- on deck

## Everyone who sails with you now: your crew and your guests (not a hand you sent off with a cargo).
func aboard() -> Array:
	var p := _player()
	if p == null or p._boat == null:
		return []
	var away: Array = p.voyages.map(func(v: Dictionary) -> String: return str(v.who))
	return get_tree().get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.aboard and not n.dead and not str(n.name) in away)


func hands() -> Array:
	var p := _player()
	return aboard().filter(func(n: Node) -> bool: return n.id in p.crew)


func posted(post: String) -> int:
	var n := 0
	for who: Variant in _posts:
		if is_instance_valid(who) and who.aboard and _posts[who][2] == post:
			n += 1
	return n


func book(id: String) -> Dictionary:
	var p := _player()
	if not p.crew_book.has(id):
		p.crew_book[id] = {"post": "", "owed": 0, "at": World.clock.minutes}
	return p.crew_book[id]


## The ship they are aboard: the one you are on, or the one you have just left them on (they don't go below because you turn your back).
func ship() -> Node3D:
	var p := _player()
	if p and p._boat and p._boat.ferry == "":
		if is_instance_valid(_ship) and _ship != p._boat:  # you have changed ships: those still on the other one come over (errands.crew_aboard)
			for n: Node3D in _on_her():
				if n.global_position.distance_to(p.global_position) < 150.0:
					var stood: Vector3 = n.global_position
					n._set_aboard(false)
					n.global_position = stood
					n.following = true
			_posts = {}
		_ship = p._boat
	if not is_instance_valid(_ship) or _ship.is_queued_for_deletion():
		_ship = null
	return _ship


var _ship: Variant = null


## Is she the one your people are on?
func at(boat: Node3D) -> bool:
	if boat.ferry != "":
		return false
	if ship() == null:
		_ship = boat
	return _ship == boat


func muster_now() -> void:
	if ship():
		_muster()


## They have all gone ashore.
func stood_down() -> void:
	_posts = {}


## Everybody on her deck, whether you are on it or not.
func _on_her() -> Array:
	var p := _player()
	var away: Array = p.voyages.map(func(v: Dictionary) -> String: return str(v.who))
	return get_tree().get_nodes_in_group("npc").filter(func(n: Node) -> bool: return n.aboard and not n.dead and not str(n.name) in away and not n.has_meta("sails"))


## Everybody to their place (when somebody comes, goes or is sent elsewhere).
func _muster() -> void:
	var p := _player()
	var all := _on_her()
	var deck: Node3D = _ship.deck
	var want := {}
	for n: Node3D in all:
		want[n] = str(book(n.id).post) if n.id in p.crew else ""
	var same: bool = want.size() == _posts.size() and _posts.get("deck") == null
	for n: Variant in want:
		same = same and _posts.has(n) and _posts[n][2] == want[n] and _posts[n][3] == deck.get_instance_id() and _posts[n][4] == deck.guns.size()
	if same:
		return
	_posts = {}
	var many := {}
	var taken: Array = []
	for n: Node3D in all:
		var post: String = want[n]
		var k: int = many.get(post, 0)
		many[post] = k + 1
		var place := _place(deck, post, k)
		for step in 8:  # nobody stands in somebody else
			if taken.all(func(t: Vector3) -> bool: return Vector2(t.x - place[0].x, t.z - place[0].z).length() > 0.6):
				break
			place[0] = deck.clamp_to_deck(place[0] + Vector3(0.0, 0.0, 0.7 * (step + 1) * (1 if step % 2 else -1)))
		taken.append(place[0])
		_posts[n] = [place[0], place[1], post, deck.get_instance_id(), deck.guns.size()]
		_show(n)


## [where on the deck, which way they face (deck-local yaw)] for the k-th at a post.
func _place(deck: Node3D, post: String, k: int) -> Array:
	var long: float = deck.half_length * 2.0
	var side := -1.0 if k % 2 else 1.0
	var at := Vector3.ZERO
	var out := Vector3.FORWARD
	if post in ["guns", ""] and k < deck.guns.size():
		var g: Dictionary = deck.guns[(k / 2) + (k % 2) * (deck.guns.size() / 2)]
		at = g.at + Vector3(-g.side * 0.55, 0.0, 0.35)
		out = Vector3(g.side, 0, 0)
	elif post == "sails":
		at = Vector3(side * deck.half_beam * 0.5, 0, long * (0.02 + 0.06 * k))
	elif post == "lookout":
		at = Vector3(side * 0.4 * (k % 3), 0, -long * (0.38 - 0.05 * (k / 3)))
	elif post == "fish":
		at = Vector3(side * 9.0, 0, long * (0.2 + 0.07 * (k / 2)))  # (the deck holds them at the rail)
		out = Vector3(side, 0, 0)
	else:
		at = Vector3(side * deck.half_beam * 0.35, 0, long * (0.14 - 0.09 * k))
	return [deck.clamp_to_deck(at), atan2(-out.x, -out.z)]


func _show(n: Node3D) -> void:
	n.set_meta("on_ship", true)
	n.set_meta("on_deck", true)
	n.visible = true
	n.ensure_model()
	_stand(n)


func _stand(n: Node3D) -> void:
	var rig: Variant = n.get("_rig")
	if rig:
		rig.loop(POSE[_posts[n][2]])


func _process(delta: float) -> void:
	var p := _player()
	if p == null:
		_posts = {}
		return
	var s := ship()
	if s == null or s.global_position.distance_to(p.global_position) > FAR:
		if not _posts.is_empty():
			for n: Variant in _posts:
				if is_instance_valid(n) and n.aboard:  # (too far off to be seen)
					n.visible = false
			_posts = {}
	else:
		_carry(p)
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.5
		tick(p)


const FAR := 160.0  ## metres from you beyond which nobody is drawn on her deck


var _aloft := {}  ## the lookout on the mast: person -> how he stands there (ship_life.gd aloft)
var _hot := false  ## a fight near: nobody stays up there


func _carry(p: Node3D) -> void:
	var deck: Node3D = _ship.deck
	var life: Node = _gen().get_node_or_null("ShipLife") if _gen() else null
	for n: Variant in _posts.keys():
		if not is_instance_valid(n) or not n.aboard or Transit.moving(n):
			continue
		if life and (_posts[n][2] == "lookout" or _aloft.has(n)):  # (the first of them goes up, the others watch from the bow)
			if _aloft.is_empty():
				_aloft[n] = {"on": Vector3.ZERO}
			if _aloft.has(n):
				if life.aloft(_ship, _aloft[n], n, _posts[n][2] != "lookout" or _hot or World.clock.is_night() or _ship.sinking >= 0.0 or n._bubble.visible and p.global_position.distance_to(n.global_position) < 4.0):
					n.set_meta("deck_at", deck.clamp_to_deck(deck.to_local(n.global_position)))
					continue
				if _posts[n][2] != "lookout":
					_aloft.erase(n)
		var to_post: Vector3 = _posts[n][0]
		var at: Vector3 = n.get_meta("deck_at", to_post)
		var way := to_post - at
		way.y = 0.0
		var pace := Vector3.ZERO  # (a new post: they walk there; they used to jump)
		if way.length() < 0.06:
			at = to_post
		else:  # over the planks and round what stands on them (deck.gd walk)
			var step := minf(1.7 * get_process_delta_time(), way.length())
			var on: Vector3 = deck.toward(at, to_post)
			way = Vector3(on.x - at.x, 0.0, on.z - at.z)
			var next: Vector3 = deck.walk(at, at + way.normalized() * step)
			if Vector2(next.x - at.x, next.z - at.z).length() < step * 0.4:
				next = deck.walk(at, at + way.normalized().rotated(Vector3.UP, 1.25 if hash(str(n.name)) % 2 else -1.25) * step * 1.4)
			pace = deck.global_basis * (Vector3(next.x - at.x, 0.0, next.z - at.z).normalized() * 1.7)
			pace.y = 0.0
			at = next
		n.set_meta("deck_at", at)
		n.global_position = deck.global_transform * at
		if _ship.sinking >= 0.0 and n.global_position.y < -1.3:  # the water has them: they swim, and come with you
			n._set_aboard(false)
			n.following = true
			_posts.erase(n)
			continue
		var yaw: float = deck.global_rotation.y + float(_posts[n][1])
		if pace.length() > 0.5:
			yaw = atan2(-pace.x, -pace.z)
		var to: Vector3 = p.global_position - n.global_position
		if n._bubble.visible and to.length() < 7.0 and Time.get_ticks_msec() - n.last_spoke_msec < 9000:  # speaking: to you
			yaw = atan2(-to.x, -to.z)
		n.global_rotation.y = lerp_angle(n.global_rotation.y, yaw, 0.12)
		if n._rig:
			n._rig.move(pace, n.global_rotation.y)


func tick(p: Node3D) -> void:
	for n: Variant in _aloft.keys():
		if not is_instance_valid(n) or not n.aboard:
			_aloft.erase(n)
	_hot = (get_tree().get_nodes_in_group("order_ship") + get_tree().get_nodes_in_group("pirate_ship")).any(func(s: Node3D) -> bool: return s.global_position.distance_to(p.global_position) < 170.0 and (s.is_in_group("pirate_ship") or s.engaged()))
	if ship() and (p._boat or _ship.global_position.distance_to(p.global_position) < FAR):
		_muster()
		for n: Variant in _posts:
			if is_instance_valid(n) and n._label:
				n._label.visible = n._label_shows(n.global_position.distance_to(p.global_position))
				if n._rig and not n._bubble.visible:
					_stand(n)
	var now: float = World.clock.minutes
	var gone := now - _then if _then >= 0.0 else 0.0
	_then = now
	_coast = coast(p.global_position)
	if gone > 0.0 and gone < 90.0 and at_sea():
		eat(gone)
		_mend(p, gone)
		_look_out(p)
	pay_day(p)
	_chatter(p)
	_unrest(p)


func at_sea() -> bool:
	var p := _player()
	return p._boat != null and not p._boat.moored and _coast > 60.0


## Metres from the nearest island's edge.
func coast(at: Vector3) -> float:
	var best := INF
	var gen := _gen()
	for isl: Dictionary in gen.world.get("islands", []) if gen else []:
		best = minf(best, Vector2(at.x - isl.pos[0], at.z - isl.pos[1]).length() - float(isl.radius))
	return best if best < INF else 0.0


func _mend(p: Node3D, minutes: float) -> void:
	var n := posted("repairs")
	var b: Node3D = p._boat
	if n > 0 and b.sinking < 0.0 and b.hull < b.stats.hull * 0.7:
		b.mend(minf(b.stats.hull * 0.0006 * n * minutes, b.stats.hull * 0.7 - b.hull))  # (out of the timber aboard; the rest is a shipyard's work, or a night at a dock)


## Whoever keeps the lookout sings out what comes over the horizon: the kind of ship and where, not whose she is (information rule).
func _look_out(p: Node3D) -> void:
	if posted("lookout") == 0:
		return
	var who: Node3D = null
	for n: Variant in _posts:
		if is_instance_valid(n) and _posts[n][2] == "lookout":
			who = n
	for group: String in ["order_ship", "merchant_ship", "traffic_ship"]:
		for s: Node3D in get_tree().get_nodes_in_group(group):
			var to := s.global_position - p.global_position
			if to.length() < 1100.0 and not _spied.has(s.get_instance_id()):
				_spied[s.get_instance_id()] = true
				who.say_line(tr("Sail! To the %s!") % tr(WorldGen.compass(Vector2(to.x, to.z))), 5.0)
				return
	var land := _coast < 1500.0
	if land and not _spied.get("land", true):
		who.say_line(tr("Land ho!"), 5.0)
	_spied["land"] = land


# ---------------------------------------------------------------- food

## `minutes` at sea: the lines bring fish in, everybody eats from the stores (you see to yourself).
func eat(minutes: float) -> void:
	var p := _player()
	var mouths := hands().size()
	if mouths == 0:
		return
	var caught := 0.0
	for n: Variant in _posts:
		if is_instance_valid(n) and _posts[n][2] == "fish":
			caught += float(rules.fish_a_day) * (2.0 if n.role == "fisher" else 1.0)
	p.stores = minf(p.stores + (caught - mouths) * minutes / 1440.0, room())
	if p.stores > 0.0:
		_hunger = 0.0
		return
	var snack: String = Trade.any_food(Errands.items, p.bag)
	if snack != "":  # they go through your bag before they go hungry
		Trade.take(p.bag, snack)
		p.stores += float(Errands.items.items[snack].meals)
		SaveGame.say(tr("The stores are empty. The crew eats from your bag: %s.") % tr(Errands.items.items[snack].name))
		return
	p.stores = 0.0
	if _hunger == 0.0:
		SaveGame.announce(tr("The stores are empty"), tr("Your crew has nothing to eat. Buy stores from a trader, or put somebody on the fishing lines."))
	var before := int(_hunger * 4.0)
	_hunger += minutes / 1440.0
	for k in int(_hunger * 4.0) - before:
		for n: Node in hands():
			n.memory.remember("let_us_go_hungry", "player", float(rules.hungry) * 0.25 * _hard(n))


## Fast travel: the whole voyage at once.
func sailed(minutes: float) -> void:
	for k in int(ceil(minutes / 60.0)):
		eat(minutes / ceil(minutes / 60.0))
	_then = -1.0


func room() -> float:
	return float(Errands.crew_size * int(rules.stores_per_head))


## A loyal soul takes hardship better.
func _hard(n: Node) -> float:
	return 1.4 - 0.8 * Traits.of(n.traits, "loyalty")


## "Buy provisions": out of the island's own food.
func provisions(npc: Node) -> Array:
	var p := _player()
	var region: Dictionary = Errands._region(npc)
	if p.crew.is_empty() or region.is_empty() or p.larder() == null or p.larder().global_position.distance_to(npc.global_position) > Errands.quay.FAR:
		return []
	var on_the_way: int = Errands.quay.loads.reduce(func(n: int, l: Dictionary) -> int: return n + (int(l.wait) + int(l.arms) if l.food else 0), 0)
	var lot := mini(10, int(room() - p.stores) - on_the_way)
	if lot <= 0:
		return []
	var cost: int = Trade.price(Errands.items, "fish", region, npc.traits) * lot
	return [{"text": tr("Stores for my crew: food for %d days, %d coins. (aboard: %.0f days)") % [ceili(lot / float(p.crew.size())), cost, p.stores / p.crew.size()], "call": _buy_stores.bind(npc, lot, cost), "confirm": tr("Buy the stores"),
		"item": Deal.box(self, tr("Stores for your crew"), -cost, [[tr("Food"), tr("%d days for one") % lot], [tr("Feeds your crew"), tr("%d days") % ceili(lot / float(p.crew.size()))], [tr("Aboard now"), tr("%.0f days") % (p.stores / p.crew.size())]], tr("Food is not taken back."))}]


func _buy_stores(npc: Node, lot: int, cost: int) -> void:
	var p := _player()
	var region: Dictionary = Errands._region(npc)
	if p.coins < cost:
		Errands._say(npc, "Come back when you can pay for it.")
	elif float(region.get("food", 0.0)) < lot * 3.0:
		Errands._say(npc, "We've barely enough to feed ourselves, captain. Try another island.")
	else:
		p.coins -= cost
		npc.coins += float(cost)
		var b: Node3D = p.larder()
		Errands.Books.draw(region, "food", float(lot))
		Errands.quay.to_ship(npc, b, "food", lot, int(cost / float(lot)), true)
		Errands._say(npc, "I'll have it brought down to your ship.")


# ---------------------------------------------------------------- wages

func wage(n: Node) -> int:
	return int(round(float(rules.wage) * Traits.price_factor(n.traits) * (float(rules.navigator) if n.navigation > 0.0 else 1.0) / 10.0)) * 10


func pay_day(p: Node3D) -> void:
	var due: Array = []
	var total := 0
	for n: Node in Errands.crew_mates():
		var b := book(n.id)
		var days := int((World.clock.minutes - float(b.at)) / 1440.0)
		if days > 0:
			b.at = float(b.at) + days * 1440.0
			due.append([n, days * wage(n)])
			total += days * wage(n) + int(b.owed)
	if due.is_empty():
		return
	if p.coins >= total:
		for d: Array in due:
			_pay(p, d[0], d[1] + int(book(d[0].id).owed), "paid_my_wages", float(rules.paid))
		SaveGame.say(tr("Pay day: %d coins to your crew.") % total)
		return
	for d: Array in due:
		book(d[0].id).owed = int(book(d[0].id).owed) + d[1]
		d[0].memory.remember("didnt_pay_my_wages", "player", float(rules.unpaid) * _hard(d[0]))
	SaveGame.announce(tr("You can't pay your crew"), tr("You owe them %d coins. Talk to them to pay up when you have it.") % owed())


func owed() -> int:
	var sum := 0
	for n: Node in Errands.crew_mates():
		sum += int(book(n.id).owed)
	return sum


func _pay(p: Node3D, n: Node, coins: int, event: String, weight: float) -> void:
	p.coins -= coins
	n.coins += float(coins)
	book(n.id).owed = 0
	n.memory.remember(event, "player", weight)


func pay_up(npc: Node) -> void:
	var p := _player()
	for n: Node in Errands.crew_mates():
		var o := int(book(n.id).owed)
		if o > 0:
			_pay(p, n, o, "paid_what_was_owed", 8.0)
	Errands._say(npc, "That's more like it, captain.")


# ---------------------------------------------------------------- talking

## What you can say to one of your crew (dialogue_box._extra_choices).
func choices(npc: Node) -> Array:
	var p := _player()
	if not npc.id in p.crew:
		return []
	var out: Array = []
	if not trouble.is_empty() and npc.aboard:
		out.append_array([{"text": "Give me a day. I'll put it right.", "call": _plead.bind(npc)}, {"text": "Back to work, or you swim home.", "call": _threaten.bind(npc)}])
	if owed() > 0 and p.coins >= owed():
		out.append({"text": tr("Here is what I owe you all. (%d coins)") % owed(), "call": pay_up.bind(npc), "confirm": tr("Pay them"),
			"item": Deal.box(self, tr("Wages owed"), -owed(), [[tr("Hands paid"), str(Errands.crew_mates().filter(func(n: Node) -> bool: return int(book(n.id).owed) > 0).size())]], tr("Paid hands stop grumbling."))})
	out.append({"text": "How are you holding up?", "generic": true, "call": func() -> void: Errands._say(npc, how(npc), 7.0)})
	out.append({"text": "I have a job for you aboard.", "opens": true, "call": _post_menu.bind(npc)})
	return out


func _post_menu(npc: Node) -> void:
	var list: Array = []
	for post: String in rules.posts:
		var now: bool = str(book(npc.id).post) == post
		list.append({"text": tr(rules.posts[post].name) + ("  (%s)" % tr("now") if now else ""), "call": func() -> void: Errands._say(npc, order(npc, post))})
	Errands._box().menu(tr("What do you need, captain?"), list, npc)


## Gives somebody a post; what they answer.
func order(npc: Node, post: String) -> String:
	if mood(npc) < float(rules.mutiny.mood):
		return tr("Do it yourself.")
	book(npc.id).post = post
	return tr((rules.posts[post].aye as Array).pick_random())


## An order you typed, in plain words: {} if it was none.
func heard(npc: Node, text: String) -> Dictionary:
	if not npc.id in _player().crew or text.contains("?"):
		return {}
	for o: Array in ORDERS:
		if preload("res://src/sim/bargain.gd").says(text, o[1]):
			return {"ok": true, "line": order(npc, o[0]), "note": "The captain gave you a post aboard."}
	return {}


func mood(n: Node) -> float:
	return n.memory.opinion_of("player")


func how(n: Node) -> String:
	var o := int(book(n.id).owed)
	if o > 0:
		return tr(rules.how.owed[0]) % o
	if _hunger > 0.0:
		return tr(rules.how.hungry[0])
	var m := mood(n)
	return tr((rules.how["happy" if m >= 45.0 else ("fine" if m >= 5.0 else ("uneasy" if m >= float(rules.mutiny.mood) else "sour"))] as Array).pick_random())


## For the AI: where they are and how they feel about it.
func note(n: Node) -> String:
	var p := _player()
	if not n.id in p.crew:
		return ""
	var out := " You are a sailor in the player's crew; the player is your captain."
	if n.aboard:
		out += " You are both aboard the player's ship, %s. Your post: you %s." % ["at sea" if at_sea() else "near the shore", rules.posts[str(book(n.id).post)].does.replace("lends", "lend").replace("works", "work").replace("stands", "stand").replace("keeps", "keep").replace("fishes", "fish").replace("mends", "mend")]
	out += " Your pay is %d coins a day." % wage(n)
	if int(book(n.id).owed) > 0:
		out += " The captain owes you %d coins and you are angry about it." % int(book(n.id).owed)
	if _hunger > 0.0:
		out += " There is no food left aboard and you are hungry."
	return out


func _chatter(p: Node3D) -> void:
	if p._boat == null or not Naval.fight.is_empty():
		return
	_say_left -= 0.5
	if _say_left > 0.0:
		return
	_say_left = randf_range(35.0, 80.0)
	var near: Array = hands().filter(func(n: Node3D) -> bool: return n.global_position.distance_to(p.global_position) < 20.0)
	if near.is_empty():
		return
	var n: Node3D = near.pick_random()
	var sky: Node = _gen().get_node_or_null("Sky") if _gen() else null
	var kinds: Array = []
	if int(book(n.id).owed) > 0:
		kinds.append("owed")
	if _hunger > 0.0:
		kinds.append("hungry")
	if mood(n) < 0.0:
		kinds.append("sour")
	if kinds.is_empty():
		kinds.append("idle" if str(book(n.id).post) == "" else str(book(n.id).post))
		if World.storm > 0.5:
			kinds = ["storm"]
		elif sky and float(sky.rain_now) > 0.2:
			kinds.append("rain")
		if World.clock.is_night():
			kinds.append("night")
		if mood(n) > 45.0:
			kinds.append("happy")
	n.say_line(tr((rules.lines[kinds.pick_random()] as Array).pick_random()), 5.0)


# ---------------------------------------------------------------- mutiny

## Those who have had enough: they think ill of you, and there is a reason that still stands.
func aggrieved() -> Array:
	return hands().filter(func(n: Node) -> bool:
		return mood(n) < float(rules.mutiny.hate) or (mood(n) < float(rules.mutiny.mood) and (int(book(n.id).owed) > 0 or _hunger > 0.0)))


func _unrest(p: Node3D) -> void:
	if p._boat == null or not Naval.fight.is_empty() or p._boat.sinking >= 0.0:
		return
	var angry := aggrieved()
	var enough: bool = angry.size() >= int(rules.mutiny.least) and angry.size() * 2 >= hands().size()
	if not trouble.is_empty() and not enough:
		trouble = {}
		SaveGame.say(tr("The crew goes back to work."))
	elif trouble.is_empty() and enough and at_sea() and World.clock.minutes > _calm_until:
		var why := "owed" if owed() > 0 else ("hungry" if _hunger > 0.0 else "hate")
		trouble = {"why": why, "until": World.clock.minutes + float(rules.mutiny.grace_minutes), "asked": false}
		SaveGame.auto.ask("trouble aboard")
		angry[0].say_line(tr(rules.demand[why]), 10.0)
		SaveGame.announce(tr("Your crew has had enough"), tr("%d of them want you gone. Talk to them, pay or feed them before they take the ship.") % angry.size())
	elif not trouble.is_empty() and World.clock.minutes > float(trouble.until):
		rise()


## Once: they give you a day if somebody among them still has some loyalty, or you have a way with people.
func _plead(npc: Node) -> void:
	if trouble.get("asked", false):
		Errands._say(npc, "We've heard that one, captain.")
		return
	trouble.asked = true
	var loyal := 0.0
	for n: Node in aggrieved():
		loyal += Traits.of(n.traits, "loyalty") / maxf(aggrieved().size(), 1.0)
	if loyal + Errands._charm() >= 0.4:
		_quiet()
		Errands._say(npc, "One day. Not an hour more.")
	else:
		Errands._say(npc, "Words. We can't eat words, and we can't spend them.")


## They back down only from a captain they could not beat together; and they don't forget it.
func _threaten(npc: Node) -> void:
	var angry := aggrieved()
	var theirs := 0.0
	for n: Node in angry:
		theirs += float(n.power) * (0.6 + 0.8 * Traits.of(n.traits, "bravery"))
	if _player().own_power() > theirs:
		_quiet()
		for n: Node in angry:
			n.memory.remember("threatened_us", "player", -6.0)
		Errands._say(npc, "...Aye. Captain.")
	else:
		Errands._say(npc, "There's more of us than there are of you. Take her, lads!")
		rise()


func _quiet() -> void:
	trouble = {}
	_calm_until = World.clock.minutes + float(rules.mutiny.calmed_minutes)


## They take the ship: the angry against you and whoever is still yours, on your own deck.
func rise() -> void:
	var p := _player()
	var angry := aggrieved()
	trouble = {}
	_calm_until = World.clock.minutes + float(rules.mutiny.calmed_minutes)
	if angry.is_empty() or p._boat == null:
		return
	for n: Node in angry:
		p.crew.erase(n.id)
	Errands.crew_changed()
	Naval.mutiny(p, angry)


## You are still standing: what becomes of them is yours to say.
func put_down(rebels: Array) -> void:
	rebels = rebels.filter(func(n: Variant) -> bool: return is_instance_valid(n) and not n.dead)
	if rebels.is_empty():
		return
	Errands._box().menu(tr("The mutiny is over. %d of them kneel on your deck.") % rebels.size(), [
		{"text": "Put them off in the launch.", "call": _put_off.bind(rebels)},
		{"text": "Let them up. They sail with me, or not at all.", "call": _forgive.bind(rebels)}])


func _put_off(rebels: Array) -> void:
	Errands._box().close()
	for n: Node3D in rebels:
		n.memory.remember("set_me_adrift", "player", -20.0)
		_out_of_the_crew(n)
	if not Transit.shown():
		for n: Node3D in rebels:
			_home(n)
		SaveGame.say(tr("They row off without a word."))
		return
	var her: Node3D = ship() if ship() else _player()._boat
	var launch := lower_launch(her) if her else null
	for k in rebels.size():
		var n: Node3D = rebels[k]
		_on_their_feet(n)
		n.set_physics_process(true)
		if launch == null:  # (no launch aboard: over the side, and swim)
			var out: Vector3 = her.global_basis.x * (1.0 if k % 2 else -1.0)
			Transit.go(n, [Transit.leg(ShipModel.on_deck(her, 0.95 if k % 2 else -0.95, 0.4 + 0.08 * k), "walk", her), Transit.leg(n.global_position + out * 9.0, "jump")], 0.5 * k, func() -> void:
				if is_instance_valid(n):
					n.remove_meta("on_ship")
					n.remove_meta("mutineer")
					n.set_physics_process(true)
					n.island = n.home_island
					preload("res://src/view/voyages.gd").leave_you(_gen(), n))
		else:
			_into_launch(n, her, launch, k, rebels)
	SaveGame.say(tr("The launch goes over the side. They climb down without a word.") if launch else tr("Over the side with them. They can swim."))


const ShipModel := preload("res://src/view/ship_model.gd")
const Fleet := preload("res://src/view/fleet.gd")


## A ship of some size carries a launch: it is lowered over her side and is a boat of its own from then on. null = she has none (left).
func lower_launch(her: Node3D) -> Node3D:
	if float(preload("res://src/sim/order.gd").ship(her.ship_class).length) < 12.0 or not her.launch:
		return null
	her.launch = false
	var b := Fleet.make(get_tree(), "boat", "boat_player", "Launch")
	b.moored = false
	var side: Vector3 = her.global_basis.x * (her._half_beam() + 2.2)
	b.global_transform = Transform3D(her.global_basis.orthonormalized(), Vector3(her.global_position.x + side.x, b.global_position.y, her.global_position.z + side.z))
	b.reset_physics_interpolation()
	b.add_collision_exception_with(her)  # (until they are apart: they lie side by side)
	her.add_collision_exception_with(b)
	if DisplayServer.get_name() != "headless":
		b.lower_from(1.0 + 0.05 * float(preload("res://src/sim/order.gd").ship(her.ship_class).length))
	return b


## Down into the launch one after the other; the last one in pushes off, and the first takes her tiller.
func _into_launch(n: Node3D, her: Node3D, launch: Node3D, k: int, all: Array) -> void:
	var rail := ShipModel.on_deck(her, 0.95, 0.5 + 0.05 * k)
	var seat: Vector3 = launch.deck.to_global(launch.deck.clamp_to_deck(Vector3(0.5 if k % 2 else -0.5, 0.0, 1.2 - 0.9 * (k / 2))))
	Transit.go(n, [Transit.leg(rail, "walk", her), Transit.leg(seat, "climb", launch)], 2.2 + 0.7 * k, func() -> void:
		if not is_instance_valid(n) or not is_instance_valid(launch):
			return
		n.set_meta("on_ship", true)
		n.set_physics_process(false)
		launch.souls.append([n, launch.to_deck(n.global_position)])
		if k == all.size() - 1 or launch.souls.size() == all.size():
			launch.take_helm_by(launch.souls[0][0]))


func _on_their_feet(n: Node3D) -> void:
	n.Mortal.loosen(n, _player())
	n.Mortal.stand(n)


## Not of your crew any more, wherever they stand.
func _out_of_the_crew(n: Node3D) -> void:
	var p := _player()
	p.crew.erase(n.id)
	p.crew_book.erase(n.id)
	n.hunts = false
	n.remove_meta("refused")
	n.following = false
	n.island = n.home_island


func _forgive(rebels: Array) -> void:
	var p := _player()
	Errands._box().close()
	var stay := 0
	for n: Node3D in rebels:
		_on_their_feet(n)
		n.memory.remember("spared_me", "player", 30.0)
		if mood(n) < float(rules.mutiny.mood) and Traits.of(n.traits, "pride") >= 0.65:  # too proud to serve you again
			_home(n)
			continue
		stay += 1
		p.crew.append(n.id)
		n.join_crew()
	Errands.crew_changed()
	SaveGame.say(tr("%d of them stay.") % stay)


## Back to where they lived: they are not of your crew any more.
func _home(n: Node3D) -> void:
	var p := _player()
	p.crew.erase(n.id)
	p.crew_book.erase(n.id)
	n.hunts = false
	n.remove_meta("refused")
	n.remove_meta("mutineer")
	if n.aboard:
		n._set_aboard(false)
	_on_their_feet(n)
	var gen := _gen()
	if gen == null:
		return
	n.island = n.home_island
	if p._boat != null or n.has_meta("on_deck"):  # off a ship at sea: in her launch, and it takes them as long as it takes
		preload("res://src/view/voyages.gd").start(gen, n, str(n.home_island), World.clock.minutes, "rowed off from the newcomer's ship")
	else:
		preload("res://src/view/voyages.gd").leave_you(gen, n)


## They won: they put you ashore, and the ship is theirs. What is left to you is the launch.
## They have the ship: you are over the side, and whoever stood by you with you. A ship with a launch leaves you that; they sail her off, the
## very ship, with all that is in her (she is somewhere: a dock, sooner or later).
func lost(p: Node3D, rebels: Array) -> void:
	var her: Node3D = _ship if is_instance_valid(_ship) else Fleet.own(get_tree())
	rebels = rebels.filter(func(n: Variant) -> bool: return is_instance_valid(n) and not n.dead)
	for n: Node3D in rebels:
		_out_of_the_crew(n)
	if her == null:
		return
	var what: String = tr(Order.ship(her.ship_class).label)
	var launch := lower_launch(her)
	if launch:
		launch.global_position += her.global_basis.z * 6.0
	her.prize = true  # (theirs: her papers mean nothing out here)
	her.kept = {"upgrades": p.upgrades.duplicate(), "look": p.ship_look.duplicate(true)}
	if her.slot == "":
		her.slot = Fleet.slot_of(her.ship_class)
	her.name = "Mutineer%d" % (randi() % 100000)
	Fleet.lost(p)
	if launch:
		Fleet.make_own(p, launch)
	for k in rebels.size():
		var n: Node3D = rebels[k]
		if n.given_up:
			n.Mortal.stand(n)
		var share := mini(int(p.coins * 0.5 / (rebels.size() - k)), p.coins)
		p.coins -= share
		n.coins += float(share)
		n.set_meta("on_ship", true)
		n.set_physics_process(false)
		her.souls.append([n, her.to_deck(n.global_position)])
	if not rebels.is_empty():
		her.take_helm_by(rebels[0])
	_ship = null
	_posts = {}
	for n: Node3D in Errands.crew_mates():  # those who stood by you go over the side after you
		if n.given_up:
			n.Mortal.stand(n)
		n.following = true
		if launch and Transit.shown():
			Errands.gangway.aboard(n, launch)
		elif n.global_position.distance_to(her.global_position) < her.reach() + 2.0 and Transit.shown():
			Transit.go(n, [Transit.leg(ShipModel.on_deck(her, 0.95, 0.6), "walk", her), Transit.leg(n.global_position + her.global_basis.x * 12.0, "jump")])
	SaveGame.announce(tr("They took your ship"), (tr("The mutineers have your %s and all that is in her. They cut the launch loose for you: swim to it.") if launch else tr("The mutineers have your %s and all that is in her. Swim, or wait for somebody to pick you up.")) % what.to_lower())


const Order := preload("res://src/sim/order.gd")
