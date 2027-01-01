extends RefCounted
## Your side of ADR-008: parries that run out, mastery of fists / blades / guns and the abilities it buys.
## Rules and numbers: src/sim/combat.gd + data/combat.json. player.gd moves the body and saves xp + perks.

const Combat := preload("res://src/sim/combat.gd")

var me: Node3D  ## the player
var xp := {"fists": 0, "blades": 0, "guns": 0}
var perks := {}  ## {perk id: ranks bought}
var made := Combat.clean_made(null, {})  ## style -> your two techniques [{base, twists}] (ADR-010)
var _wind_wait := 0.0  ## Second Wind needs a rest between uses
var parries_used := 0
var _parry_clock := 0.0
var deadeye_left := 0.0  ## > 0: the next shot that hits is a head shot
var last_style := ""  ## the style of your last blow (a fight won teaches that one)


var did := {"hit": 0, "heavy": 0, "parry": 0, "dodge": 0}  ## counted for the guide's practice (never saved)


func _init(player: Node3D) -> void:
	me = player


## Which style the thing in your hand trains.
func style() -> String:
	match str(me.held().get("kind", "")):
		"gun":
			return "guns"
		"weapon", "thrown":
			return "blades"
	return "fists"


func ranks_of(id: String) -> int:
	return int(perks.get(id, 0))


func tick(delta: float) -> void:
	deadeye_left = maxf(deadeye_left - delta, 0.0)
	_wind_wait = maxf(_wind_wait - delta, 0.0)
	if parries_used <= 0:
		_parry_clock = 0.0
		return
	var speed := 1.0 + (float(Combat.perk("duelist").refill) * ranks_of("duelist") if style() == "blades" else 0.0)
	_parry_clock += delta * speed
	if _parry_clock >= float(Combat.cfg().parry.refill):
		parries_used -= 1
		_parry_clock = 0.0


func parry_max() -> int:
	var extra := 1 if style() == "blades" and ranks_of("duelist") >= int(Combat.perk("duelist").extra_at) else 0
	return int(Combat.cfg().parry.max) + extra


func parries() -> int:
	return maxi(parry_max() - parries_used, 0)


func use_parry() -> bool:
	if parries() <= 0:
		return false
	parries_used += 1
	return true


## A parry or a perfect dodge gives some stamina back.
func gain(what: String) -> void:
	did["parry" if what == "parry" else "dodge"] += 1
	me.stamina = minf(me.stamina + float(Combat.cfg().stamina_back[what]), me.STAMINA_MAX)


## Fresh again (a new life, a loaded save).
func rest() -> void:
	_wind_wait = 0.0
	parries_used = 0
	deadeye_left = 0.0


# ---------------------------------------------------------------- mastery

func level(of: String) -> int:
	return Combat.level(int(xp[of]))


func points(of: String) -> int:
	return Combat.points(of, int(xp[of]), perks)


func power_bonus() -> float:
	var total := 0
	for s: String in xp:
		total += level(s)
	return total * float(Combat.cfg().mastery.power_per_level)


func damage_mult(of: String) -> float:
	var m := 1.0 + level(of) * float(Combat.cfg().mastery.damage_per_level)
	for p: Dictionary in Combat.cfg().styles[of].perks:
		m += float(p.get("damage", 0.0)) * ranks_of(p.id)
	return m


func dodge_mult() -> float:
	return 1.0 - float(Combat.perk("footwork").dodge) * ranks_of("footwork")


func reload_mult() -> float:
	return 1.0 - float(Combat.perk("fast_fingers").reload) * ranks_of("fast_fingers")


func learn(of: String, amount: int) -> void:
	var before := level(of)
	xp[of] = int(xp[of]) + amount
	if level(of) > before:
		SaveGame.announce(tr("%s mastery %d") % [tr(Combat.cfg().styles[of].name), level(of)], _opened(of, before))


## What a new mastery level brings, in a line.
func _opened(of: String, before: int) -> String:
	var now := level(of)
	var fresh: Array = Combat.open_bases(of, now).filter(func(b: Dictionary) -> bool: return int(b.from) > before)
	made = Combat.clean_made(made, xp)
	if not fresh.is_empty():
		return Errands.guide._keys(tr("A new move: %s. Put your techniques together: {game_menu} > Character > Skills.") % tr(str(fresh[0].name)))
	if Combat.twist_room(now) > Combat.twist_room(before):
		return Errands.guide._keys(tr("Your techniques can take one more twist ({game_menu} > Character > Skills)."))
	return Errands.guide._keys(tr("One more point to spend ({game_menu} > Character > Skills)."))


## A blow of yours landed.
func landed(of: String, heavy: bool = false) -> void:
	last_style = of
	did["heavy" if heavy else "hit"] += 1
	if of == "":
		return
	learn(of, int(Combat.cfg().mastery.heavy if heavy else Combat.cfg().mastery.hit))


## Somebody gave in to you, or fell.
func won_fight() -> void:
	if last_style != "":
		learn(last_style, int(Combat.cfg().mastery.defeat))


func buy(id: String) -> bool:
	if not Combat.can_buy(id, xp, perks):
		return false
	perks[id] = ranks_of(id) + 1
	return true


# ---------------------------------------------------------------- abilities

## Your technique on key `slot` (0 or 1) for what you hold, worked out; {} if there is none.
func ability(slot: int) -> Dictionary:
	return Combat.build(made[style()][slot])


## Puts a move (and twists) on a key. False if you haven't the mastery for it.
func set_technique(of: String, slot: int, base: String, twists: Array) -> bool:
	var want := made.duplicate(true)
	want[of][slot] = {"base": base, "twists": twists}
	var got := Combat.clean_made(want, xp)
	if got[of][slot].base != base or got[of][slot].twists.size() != twists.size():
		return false
	made = got
	return true


func ready_to_use(slot: int) -> bool:
	var p := ability(slot)
	if p.is_empty() or me.stamina < float(p.cost):
		return false
	match str(p.id):
		"quick_load":
			return me.reload_left > 0.0  # (nothing to load: don't waste a bar)
		"volley":
			return int(me.bag.get("shot", 0)) >= 2 and me.reload_left <= 0.0
		"second_wind":
			return _wind_wait == 0.0
	return true


func use_ability(slot: int) -> bool:
	if not ready_to_use(slot):
		return false
	var p := ability(slot)
	me.spend_stamina(float(p.cost))
	last_style = ""
	if p.has("steady"):
		me.guard = me._block.guard_max
		parries_used = 0
	match str(p.id):
		"kick", "palm":
			_blow(p, float(p.damage), float(p.reach), 0.4, "fists", "Unarmed_Melee_Attack_Kick" if p.id == "kick" else "punch_cross")
		"second_wind":
			if Combat.master(me.power()):  # (extreme power: wounds close; for everybody else it is what it says, a second wind)
				me.health.current = mini(me.health.current + int(p.heal), me.health.maximum)
			me.stamina = minf(me.stamina + float(p.cost) + float(p.heal), me.STAMINA_MAX)
			me.guard = me._block.guard_max
			me.stunned_left = 0.0
			_wind_wait = float(p.cooldown)
		"whirlwind":
			_blow(p, me.blade_damage() * float(p.damage), float(p.radius), -1.0, "blades", "Sword_Attack")
		"cut":
			_blow(p, me.blade_damage() * float(p.damage), float(p.reach), 0.75, "blades", "two_handed_overhead_slam")
		"lunge":
			me.start_lunge(p)
		"quick_load":
			me.reload_left = 0.0
		"deadeye":
			deadeye_left = float(p.seconds)
		"volley":
			me._try_shoot(me.held())
			me.get_tree().create_timer(0.35, false).timeout.connect(func() -> void:
				me.reload_left = 0.0
				me._punch_cooldown_left = 0.0
				if me.held().get("kind") == "gun":
					me._try_shoot(me.held()))
	FloatText.at(me.get_parent(), me.global_position + Vector3.UP * 2.5, tr(p.name), Color("#ffb347"))
	return true


## One technique's blow, and what its twists do to those it lands on; again at once if it is a twin.
func _blow(p: Dictionary, damage: float, reach: float, arc: float, of: String, clip: String, second := false) -> void:
	me.technique = p
	me.swing(damage, reach, arc, float(p.knockback), true, of, clip)
	me.technique = {}
	if p.has("again") and not second:
		me.get_tree().create_timer(0.3, false).timeout.connect(func() -> void:
			if me.stunned_left <= 0.0 and me.health.current > 0:
				_blow(p, damage * float(p.again), reach, arc, of, clip, true))


const FloatText := preload("res://src/view/float_text.gd")
