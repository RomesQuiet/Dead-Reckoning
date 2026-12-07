extends RefCounted
## Your side of ADR-008: parries that run out, mastery of fists / blades / guns and the abilities it buys.
## Rules and numbers: src/sim/combat.gd + data/combat.json. player.gd moves the body and saves xp + perks.

const Combat := preload("res://src/sim/combat.gd")

var me: Node3D  ## the player
var xp := {"fists": 0, "blades": 0, "guns": 0}
var perks := {}  ## {perk id: ranks bought}
var _wind_wait := 0.0  ## Second Wind needs a rest between uses
var parries_used := 0
var _parry_clock := 0.0
var deadeye_left := 0.0  ## > 0: the next shot that hits is a head shot
var last_style := ""  ## the style of your last blow (a knockout teaches that one)


func _init(player: Node3D) -> void:
	me = player


## Which style the thing in your hand trains.
func style() -> String:
	match str(me.held().get("kind", "")):
		"gun":
			return "guns"
		"weapon":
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
		if not p.has("cost"):  # (an ability's "damage" is its own blow)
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
		SaveGame.announce(tr("%s mastery %d") % [tr(Combat.cfg().styles[of].name), level(of)], tr("One more point to spend (Esc > Combat)."))


## A blow of yours landed.
func landed(of: String, heavy: bool = false) -> void:
	last_style = of
	if of == "":
		return
	learn(of, int(Combat.cfg().mastery.heavy if heavy else Combat.cfg().mastery.hit))


func knocked_someone_out() -> void:
	if last_style != "":
		learn(last_style, int(Combat.cfg().mastery.knockout))


func buy(id: String) -> bool:
	if not Combat.can_buy(id, xp, perks):
		return false
	perks[id] = ranks_of(id) + 1
	return true


# ---------------------------------------------------------------- abilities

## The ability on key `slot` (0 or 1) for what you hold, or {} if you haven't bought it.
func ability(slot: int) -> Dictionary:
	var p: Dictionary = Combat.abilities(style())[slot]
	return p if ranks_of(p.id) > 0 else {}


func ready_to_use(slot: int) -> bool:
	var p := ability(slot)
	if p.is_empty() or me.stamina < float(p.cost):
		return false
	match str(p.id):
		"quick_load":
			return me.reload_left > 0.0  # (nothing to load: don't waste a bar)
		"second_wind":
			return _wind_wait == 0.0 and me.health.current < me.health.maximum
	return true


func use_ability(slot: int) -> bool:
	if not ready_to_use(slot):
		return false
	var p := ability(slot)
	me.spend_stamina(float(p.cost))
	last_style = ""
	match str(p.id):
		"kick":
			me.swing(float(p.damage), float(p.reach), 0.4, float(p.knockback), true, "fists", "Unarmed_Melee_Attack_Kick")
		"second_wind":
			me.health.current = mini(me.health.current + int(p.heal), me.health.maximum)
			_wind_wait = float(p.cooldown)
		"whirlwind":
			me.swing(me.blade_damage() * float(p.damage), float(p.radius), -1.0, float(p.knockback), true, "blades", "Sword_Attack")
		"lunge":
			me.start_lunge(p)
		"quick_load":
			me.reload_left = 0.0
		"deadeye":
			deadeye_left = float(p.seconds)
	FloatText.at(me.get_parent(), me.global_position + Vector3.UP * 2.5, tr(p.name), Color("#ffb347"))
	return true


const FloatText := preload("res://src/view/float_text.gd")
