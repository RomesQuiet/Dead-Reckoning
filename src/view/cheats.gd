extends Control
## Cheat console: press F1 (or the backtick key ` ; or Esc menu > Cheats) in a debug build (the editor / `Godot --path .`; release exports
## never have it). Type a command + Enter, several with ";". Lets the developer see and test everything without
## playing through it. Using any changing command marks the game "[CHEATS]" (World.cheated, saved).
## Commands: see HELP (or type "help"). Pure helpers: src/sim/atlas.gd, ledger.gd, factions.gd, navigation.gd.

const Atlas := preload("res://src/sim/atlas.gd")
const Navigation := preload("res://src/sim/navigation.gd")
const Factions := preload("res://src/sim/factions.gd")
const Asks := preload("res://src/sim/asks.gd")
const HELP := """tp <place|number|next|prev|x z>   go there (islands: see 'places'); boat comes along
tp flag [n]                 go to your waypoint (or to flag n on the map)
tp hq | fort | base         go to the nearest Marine place of that kind
tp pirates                   go to the nearest pirates ashore
places                      list islands (number, name, ruler)
reveal                      discover every island on the map
coins <n>                   add coins      heal      full health + guard      god      toggle invulnerable
repair                      mend the boat  speed <x> boat speed multiplier (1 = normal)
time <hour>   day <n>       set the clock  skip <days>   let the world live on for n days (max 60)
weather <name>  clear cloudy haze mist overcast rain (no name = the world's own)
wind <deg> <strength 0-1>   lock the wind  wind off
factions                    list factions  rep <faction> <n>   join <faction>   (faction = id, kind or name)
story [kind]                a story begins here (raid stolen cargo ruin sunk kill hunger wreckage...; none = what really happened)
famine <place>   revolt <place>   shake an island's numbers
navskill <0-1>   sailed <metres>   hazards <0-1|off>   your navigation skill / experience / force the danger level
seed <n>                    brand-new world from this seed
give <item> [n]             items: fish meal feast bandage club cutlass   bag   list what you carry
bounty <faction> <n>        set your bounty (0 clears)   friends   everyone near you likes you
crew <n>                    the n nearest people join your crew   house   you own the nearest house for sale
ship <class>                a ship is given to you: boat sloop cutter brig frigate
favour                      the nearest person gives you their favour now   job   finish your job now"""
const READ_ONLY := ["help", "places", "factions"]

const Order_ := preload("res://src/sim/order.gd")

var _line: LineEdit
var _out: RichTextLabel
var _history: Array = []


func _ready() -> void:
	add_to_group("cheats")  # the Esc menu's Cheats button opens it
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.anchor_right = 1.0
	panel.custom_minimum_size = Vector2(0, 340)
	add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	_out = RichTextLabel.new()  # (scrolls, with a bar: 2026-12-13)
	_out.scroll_following = true
	_out.selection_enabled = true
	_out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_out.autowrap_mode = TextServer.AUTOWRAP_WORD
	_out.add_theme_font_size_override("normal_font_size", 15)
	box.add_child(_out)
	_line = LineEdit.new()
	_line.placeholder_text = "cheat command (help)  -  F1 or Esc closes"
	_line.text_submitted.connect(_submit)
	box.add_child(_line)


func _input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	if event.is_action_pressed("console") and (visible or not get_tree().paused):
		close() if visible else open()
		get_viewport().set_input_as_handled()
	elif visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _out.text == "":
		_out.text = "Cheat console. Type help."
	_line.call_deferred("grab_focus")


func close() -> void:
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _submit(text: String) -> void:
	_line.clear()
	if text.strip_edges() == "":
		return
	_history.append("> " + text)
	_history.append(run(text))
	_out.text = "\n".join(_history.slice(-200))
	_line.call_deferred("grab_focus")


## Runs one or more ";"-separated commands and returns what to print.
func run(line: String) -> String:
	var outputs: Array = []
	for part in line.split(";"):
		var words := part.strip_edges().split(" ", false)
		if words.is_empty():
			continue
		var cmd := words[0].to_lower()
		if not cmd in READ_ONLY:
			World.cheated = true
		outputs.append(_exec(cmd, Array(words.slice(1))))
	return "\n".join(outputs)


func _player() -> Node3D:
	return get_tree().get_first_node_in_group("player") as Node3D


func _gen() -> Node:
	return get_tree().get_first_node_in_group("world_gen")


func _map() -> Node:
	var m := get_tree().get_first_node_in_group("map_screen")
	m._refresh_places()
	return m


func _exec(cmd: String, args: Array) -> String:
	var player := _player()
	var gen := _gen()
	if player == null or gen == null:
		return "No game running."
	match cmd:
		"help":
			return HELP
		"places":
			var lines: Array = []
			var places: Array = _map().places
			for i in places.size():
				var ruler: Dictionary = gen.ruler_of(gen.ledger[places[i].id]) if gen.ledger.has(places[i].id) else {}
				lines.append("%d  %s%s%s" % [i, places[i].name, "" if places[i].id in World.visited else " (unvisited)", "  [%s]" % ruler.name if not ruler.is_empty() else ""])
			return "\n".join(lines)
		"tp":
			return _tp(args)
		"reveal":
			for p: Dictionary in _map().places:
				if not p.id in World.visited:
					World.visited.append(p.id)
			return "All %d places revealed." % _map().places.size()
		"coins":
			const MOST := 1000000000000  # (a number too long for 64 bits would wrap round)
			player.coins = clampi(player.coins + int(clampf(float(args[0]) if not args.is_empty() else 5000.0, -MOST, MOST)), 0, MOST)
			return "Coins: %d" % player.coins
		"heal":
			player.health.heal_full()
			player.guard = 100.0
			return "Healed."
		"god":
			player.god = not player.god
			return "God mode " + ("ON" if player.god else "off")
		"repair":
			for b in get_tree().get_nodes_in_group("boat"):
				b.hull = b.stats.hull
			return "Boat repaired."
		"speed":
			var x := clampf(float(args[0]) if not args.is_empty() else 1.0, 0.1, 20.0)
			for b in get_tree().get_nodes_in_group("boat"):
				b.cheat_speed = x
			return "Boat speed x%.1f" % x
		"time":
			var h := clampf(float(args[0]) if not args.is_empty() else 12.0, 0.0, 23.99)
			World.clock.minutes = float(World.clock.day() - 1) * 1440.0 + h * 60.0
			return World.clock.text()
		"day":
			var n := maxi(int(args[0]) if not args.is_empty() else 1, 1)
			World.clock.minutes = float(n - 1) * 1440.0 + World.clock.hour() * 60.0
			return World.clock.text()
		"skip":
			var days := clampi(int(args[0]) if not args.is_empty() else 1, 1, 60)
			for h in days * 24:
				World.clock.minutes += 60.0
				gen.live()
			return "%d days passed. %s" % [days, World.clock.text()]
		"weather":
			var sky: Node = gen.sky
			sky.force_weather = args[0] if args.size() > 0 and sky.data.weathers.has(args[0]) else ""
			sky.apply(true)
			return "weather: " + sky.weather + " (" + ", ".join(sky.data.weathers.keys()) + "; nothing = the world's own)"
		"wind":
			if not args.is_empty() and args[0] == "off":
				World.wind_locked = false
				return "Wind is natural again."
			World.wind_locked = true
			World.wind = Vector2.from_angle(deg_to_rad(float(args[0]) if args.size() > 0 else 0.0)) * clampf(float(args[1]) if args.size() > 1 else 0.7, 0.0, 1.0)
			return "Wind locked: %s" % str(World.wind)
		"factions":
			return "\n".join(gen.politics.factions.values().map(func(f: Dictionary) -> String: return "%s: %s (strength %d, rules %d)" % [f.id, f.name, int(f.strength), Factions.holdings(gen.ledger, f.id).size()]))
		"rep":
			var f := _faction(args[0] if not args.is_empty() else "")
			if f.is_empty():
				return "Unknown faction. Type factions."
			var n := float(args[1]) if args.size() > 1 else 25.0
			player.reputation[f.id] = player.reputation.get(f.id, 0.0) + n
			player.word.settled.rep[f.id] = player.word.settled.rep.get(f.id, 0.0) + n  # a cheat: known everywhere at once
			gen.refresh_known()
			return "%s: reputation %d (known everywhere)" % [f.name, int(player.reputation[f.id])]
		"join":
			var f := _faction(args[0] if not args.is_empty() else "")
			if f.is_empty():
				return "Unknown faction. Type factions."
			player.reputation[f.id] = maxf(player.reputation.get(f.id, 0.0), 30.0)
			player.word.settled.rep[f.id] = maxf(player.word.settled.rep.get(f.id, 0.0), 30.0)
			if not f.id in player.word.settled.members:
				player.word.settled.members.append(f.id)  # a cheat: known everywhere at once
			player.join_faction(f.id)
			gen.refresh_known()
			return "You joined %s." % f.name
		"famine":
			var r := _region(args)
			if r.is_empty():
				return "Which island? (name or number, see places)"
			r.food = 0.0
			r.mood = 0.15
			return "Famine on %s." % r.name
		"revolt":
			var r := _region(args)
			if r.is_empty():
				return "Which island? (name or number, see places)"
			r.control = "rebels"
			r.unrest = true
			r.mood = 0.2
			return "The rebels hold %s." % r.name
		"navskill":
			player.navigator_skill = clampf(float(args[0]) if not args.is_empty() else 0.9, 0.0, 1.0)
			return "Navigator skill %.2f" % player.navigator_skill
		"sailed":
			player.sailed = maxf(float(args[0]) if not args.is_empty() else 20000.0, 0.0)
			return "Metres sailed: %d (own skill %.2f)" % [int(player.sailed), Navigation.own_skill(player.sailed)]
		"hazards":
			if gen.hazards == null:
				return "No sea hazards in this world."
			if not args.is_empty() and args[0] == "off":
				gen.hazards.cheat_skill = -1.0
			elif not args.is_empty():
				gen.hazards.cheat_skill = clampf(float(args[0]), 0.0, 1.0)
			var s: float = gen.hazards.current_skill()
			return "Navigation skill %.2f: dangers x%.2f (%d in sight)" % [s, Navigation.rate(s) / Navigation.BASE_RATE, gen.hazards.hazard_count()]
		"ship":
			var cls: String = args[0] if not args.is_empty() else "sloop"
			if not Order_.ship(cls).has("player"):
				return "Ships: " + ", ".join(Order_.player_ships())
			var b := preload("res://src/view/ship_gifts.gd").give(player, cls, "A cheat", player.global_position)
			return "A %s lies at the nearest dock." % cls if b else "No dock."
		"give":
			var id: String = args[0] if not args.is_empty() else ""
			if not Errands.items.items.has(id):
				return "Items: " + ", ".join(Errands.items.items.keys())
			player.bag[id] = int(player.bag.get(id, 0)) + (int(args[1]) if args.size() > 1 else 1)
			return "Bag: %s" % player.bag
		"bag":
			return "Bag: %s   Chest: %s   Home: %s" % [player.bag, player.stash, player.home if player.home else "none"]
		"bounty":
			var f := _faction(args[0] if not args.is_empty() else "")
			if f.is_empty():
				return "Unknown faction. Type factions."
			var n := float(args[1]) if args.size() > 1 else 100.0
			if n <= 0.0:
				player.bounty.erase(f.id)
				player.word.settled.bounty.erase(f.id)
				for d: Dictionary in player.word.deeds:
					if d.faction == f.id:
						d.bounty = 0.0
			else:
				player.bounty[f.id] = n
				player.word.settled.bounty[f.id] = n  # a cheat: known everywhere at once
			gen.refresh_known()
			return "Bounty with %s: %d" % [f.name, int(player.bounty.get(f.id, 0.0))]
		"friends":
			var n := 0
			for npc in _near(player, 30.0):
				npc.memory.remember("cheat_friend", "player", 50.0)
				n += 1
			return "%d people near you now like you." % n
		"crew":
			var n := 0
			for npc in _near(player, 60.0).slice(0, int(args[0]) if not args.is_empty() else 1):
				if npc.faction == "" and not npc.id in player.crew:
					npc.memory.remember("cheat_friend", "player", 50.0)
					Errands._invite(npc)
					n += 1
			return "%d joined your crew: %s" % [n, player.crew]
		"house":
			var best := ""  # (out of the plan of the world: the signs themselves only stand in the towns round you)
			var off := INF
			for h: Dictionary in gen.world.props:
				if h.type == "house" and h.get("for_sale", false):
					var d := Vector2(h.pos[0], h.pos[1]).distance_to(Vector2(player.global_position.x, player.global_position.z))
					if d < off:
						off = d
						best = h.name
			if best == "":
				return "No house for sale in this world."
			player.home = best
			return "You own %s (%.0f m away). Its bed and chest are yours." % [player.home, off]
		"story":
			var tale: Node = Errands.stories
			var isl: String = gen.island_on(player.global_position)
			var list: Array = tale.sparks(isl).duplicate()
			if args.size() > 0:
				var folk: Array = tale._folk(isl).filter(func(n: Node) -> bool: return not n.role in ["mentor", "brute"])
				var posters: Array = gen.board_posters(isl).filter(func(c: Dictionary) -> bool: return c.has("id"))
				if folk.is_empty() or not load("res://src/sim/story.gd").book().sparks.has(args[0]):
					return "No such story, or nobody lives here."
				list = []
				tale._add(list, isl, args[0], "cheat%d" % int(World.clock.minutes), folk[randi() % folk.size()], {"thing": "my father's compass", "good": "timber", "dead": "Tom Marlow", "power": "the Crown", "rel": "sister"}, int(posters[0].id) if not posters.is_empty() else -1)
			for sp: Dictionary in list:
				var s: Dictionary = tale.story_of(sp)
				if not s.is_empty() and not player.stories.has(s.key):
					tale.begin(s)
					return "%s: asked by %s. (Truth: %s / %s)" % [s.title, s.v.giver, s.v.get("culprit", "you"), s.motive]
			return "Nothing happened here that makes a story (%d events)." % list.size()
		"favour":
			var near := _near(player, 30.0)
			if near.is_empty():
				return "Nobody near."
			var giver: Node = near[0]
			var problem: Dictionary = Asks.problem(giver, Errands._folk(giver), gen.region_of(giver), World.clock.day())
			if problem.is_empty():
				return "%s has no problem right now." % giver.real_name
			problem.giver_name = giver.real_name
			if problem.has("target"):
				problem.target_name = Errands._npc_by_id(problem.target).real_name
			problem.state = "done" if problem.kind == "bully" else "collected"
			problem.held = int(problem.get("amount", 0))
			player.asks[giver.id] = problem
			if problem.kind == "food":
				player.bag.fish = int(player.bag.get("fish", 0)) + 1
			Errands._finish(giver)
			return "Did %s's favour (%s)." % [giver.real_name, problem.kind]
		"job":
			if player.job.is_empty():
				return "You have no job. Ask someone: Got any work for me?"
			player.job.left = 1
			player.job.carrying = true
			player.global_position = player.job.boss.global_position + Vector3(1.5, 0.5, 0)
			return "Job finished: you're next to %s with the last one." % player.job.boss.display_name
		"seed":
			var n := int(args[0]) if not args.is_empty() else randi_range(1, 999999999)
			World.world_seed = n
			World.visited.assign(["start"])
			gen.build_seed(n)
			return "New world, seed %d." % n
	return "Unknown command '%s'. Type help." % cmd


## People near the player, nearest first (only those you could talk to).
func _near(player: Node3D, radius: float) -> Array:
	var out: Array = get_tree().get_nodes_in_group("npc").filter(func(n: Node3D) -> bool:
		return n.can_talk() and n.global_position.distance_to(player.global_position) < radius)
	out.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position))
	return out


func _tp(args: Array) -> String:
	var player := _player()
	var gen := _gen()
	if not args.is_empty() and str(args[0]).to_lower() == "flag":
		var i: int = int(args[1]) - 1 if args.size() > 1 else player.waypoint
		if i < 0 or i >= player.marks.size():
			return "No such flag. Plant one on the map (M, then right click)."
		return _tp([str(player.marks[i][0]), str(player.marks[i][1])])
	if args.size() == 1 and str(args[0]).to_lower() == "pirates":
		var raids: Node = gen.order_view.raids
		var best: Dictionary = {}
		var spot := Vector2.INF
		var me := Vector2(player.global_position.x, player.global_position.z)
		for e: Dictionary in raids.moored(player.global_position, 400000.0):
			var at: Vector2 = raids.spot_for(e, raids.task_of(e, World.clock.day()))
			if at.distance_to(me) < spot.distance_to(me):
				best = e
				spot = at
		if best.is_empty():
			return "No crew is lying at any island right now."
		_tp([str(spot.x + 14.0), str(spot.y + 14.0)])
		return "Teleported near %s (%s)." % [best.name, raids.task_of(best, World.clock.day())]
	var site := _site(str(args[0]).to_lower() if args.size() == 1 else "")
	if not site.is_empty():
		var gate := Vector2(site.pos[0], site.pos[1]) + Vector2(site.dir[0], site.dir[1]) * float(site.radius) * 0.7  # in the yard, sea side
		_tp([str(gate.x), str(gate.y)])
		return "Teleported to the %s." % {"hq": "Marine HQ", "fortress": "Marine fortress", "base": "Marine base", "shipyard": "shipyard"}[site.kind]
	if args.size() == 2 and str(args[0]).is_valid_float() and str(args[1]).is_valid_float():
		var spot := Vector2(float(args[0]), float(args[1]))
		if gen.terrain:
			gen.terrain.stand_on(spot)
		if player._boat:
			player._toggle_boat()
		var y := 0.5
		if gen.terrain:
			y = maxf(gen.terrain.terrain.height(spot.x, spot.y), 0.0) + 1.0
		player.global_position = Vector3(spot.x, y, spot.y)
		player.velocity = Vector3.ZERO
		return "Teleported to %d, %d." % [int(spot.x), int(spot.y)]
	var place := _place(args[0] if not args.is_empty() else "")
	if place.is_empty():
		return "Where? (name, number, next, prev, or x z). Type places."
	if not place.id in World.visited:
		World.visited.append(place.id)
	_map().arrive_at(place, false)
	return "Teleported to %s." % place.name


## The nearest Marine place of a kind (hq, fort, base, shipyard) or layout (data/order.json sites).
func _site(what: String) -> Dictionary:
	var best := {}
	var gen := _gen()
	if what == "" or gen.world.is_empty():
		return best
	var kind := "fortress" if what == "fort" else what
	var here := Vector2(_player().global_position.x, _player().global_position.z)
	for isl: Dictionary in gen.world.islands:
		for s: Dictionary in isl.get("sites", []):
			if (s.kind == kind or s.type == kind) and (best.is_empty() or here.distance_to(Vector2(s.pos[0], s.pos[1])) < here.distance_to(Vector2(best.pos[0], best.pos[1]))):
				best = s
	return best


## A place by number, name (part of it), "next" / "prev" from where you are.
func _place(what: String) -> Dictionary:
	var places: Array = _map().places
	var player := _player()
	if places.is_empty() or what == "":
		return {}
	if what.is_valid_int():
		var i := int(what)
		return places[i] if i >= 0 and i < places.size() else {}
	if what in ["next", "prev"]:
		var here := Atlas.place_at(places, Vector2(player.global_position.x, player.global_position.z))
		var idx := 0
		for i in places.size():
			if places[i].id == here:
				idx = i
		return places[posmod(idx + (1 if what == "next" else -1), places.size())]
	for p: Dictionary in places:
		if p.id == what.to_lower() or str(p.name).to_lower().contains(what.to_lower()):
			return p
	return {}


func _region(args: Array) -> Dictionary:
	var place := _place(" ".join(args))
	return _gen().ledger.get(place.get("id", ""), {})


func _faction(what: String) -> Dictionary:
	var factions: Dictionary = _gen().politics.factions
	if factions.has(what):
		return factions[what]
	for f: Dictionary in factions.values():
		if f.kind == what or str(f.name).to_lower().contains(what.to_lower()):
			return f
	return {}
