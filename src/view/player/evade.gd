extends RefCounted
## Getting out of the way (developer, 2026-12-29: "way better and real, Horizon Zero Dawn depth"). Numbers:
## data/combat.json "dodge".
##  - step: locked on or somebody near, a quick spring to a side or back, eyes still on them. Again at once = a roll.
##  - roll: over the shoulder, further, safe for longer. Chain them; the fourth in a row leaves you winded, and open.
##  - slide: at a sprint, the crouch key. Under shots and swings, faster downhill.
##  - off the ground: knocked down, dodge rolls you back to your feet.
##  - a dodge at the last moment: the world slows for a breath, and your next blow is a counter that goes through a guard.
## Each costs stamina; with none you still move, slower, and nothing misses you.

const Combat := preload("res://src/sim/combat.gd")
const Progression := preload("res://src/sim/progression.gd")
const Sfx := preload("res://src/view/sfx.gd")
const FloatText := preload("res://src/view/float_text.gd")

var p: CharacterBody3D
var kind := ""  ## "" | step | roll | slide
var t := 0.0  ## seconds into it
var dir := Vector3.ZERO
var chain := 0  ## how many in a row
var counter_left := 0.0  ## the next blow is a counter while this lasts
var perfect := false  ## this one has already counted as a perfect one
var _rest := 0.0  ## before another from standing
var _since := 10.0  ## since the last one ended
var _weak := false  ## winded or out of stamina: no safety in this one
var _safe := false
var _down := 0.0  ## how long you have lain


func _init(player: CharacterBody3D) -> void:
	p = player


static func cfg() -> Dictionary:
	return Combat.cfg().dodge


func row() -> Dictionary:
	return cfg()[kind]


func active() -> bool:
	return kind != ""


## Too early in it to strike or guard your way out.
func committed() -> bool:
	return active() and t < float(row().time) * float(cfg().commit)


func can() -> bool:
	if p.swimming or p._boat != null or not p.is_on_floor():
		return false
	if not active():
		return _rest <= 0.0
	return t >= float(row().time) * float(cfg().chain_from)


func recover_mult() -> float:
	return Progression.dodge_mult(p.stats) * p.fight.dodge_mult()


## A step or a roll toward `way` (zero = the way you face). `force` = a roll whatever is near (off the ground).
func start(way: Vector3, force := "") -> void:
	var forward: Vector3 = -p._model.global_basis.z
	dir = way.normalized() if way.length_squared() > 0.01 else forward
	var again := active() or _since < float(cfg().chain_reset)
	chain = chain + 1 if again else 1
	var watch: Node3D = p.lock if p.lock != null else p._lock_on(p.global_position)
	var clip := "Dodge_Forward"
	var what := "roll"
	if watch != null and watch.global_position.distance_to(p.global_position) < 7.0:
		var to := (watch.global_position - p.global_position) * Vector3(1, 0, 1)
		var ahead := to.normalized().dot(dir)
		if ahead < 0.6 and not active() and force == "":  # eyes stay on them
			what = "step"
			p._face(to, 1.0)
			clip = "dodge_back" if ahead < -0.6 else ("dodge_right" if p._model.global_basis.x.dot(dir) > 0.0 else "dodge_left")
	if force != "":
		what = force
	_begin(what)
	if what == "roll":
		p._face(dir, 1.0)
	if p._rig:
		p._rig.once(clip, float(row().time) + (0.0 if what == "roll" else 0.12))
	Sfx.play(p, "swing", -4.0, 0.8)


func slide() -> void:
	dir = Vector3(p.velocity.x, 0.0, p.velocity.z).normalized()
	chain = 1
	_begin("slide")
	p._face(dir, 1.0)
	if p._rig:
		p._rig.once("sit_ground_idle", float(row().time))
	Sfx.play(p, "swing", -6.0, 0.6)


func _begin(what: String) -> void:
	_lean(0.0)
	kind = what
	t = 0.0
	perfect = false
	var price := float(cfg()[what].stamina) * (1.0 - 0.5 * (1.0 - recover_mult()))
	_weak = chain > int(cfg().chain_most) or p.stamina < price
	if _weak:
		p.tired_left = 0.4
	p.spend_stamina(minf(price, p.stamina))
	p._heavy_left = 0.0
	p._blow_left = 0.0


func velocity() -> Vector3:
	var r := row()
	var u := clampf(t / float(r.time), 0.0, 1.0)
	var speed := lerpf(float(r.speed), float(r.end_speed), u * u)  # off like a shot, then spent
	if _weak:
		speed *= 0.7
	if kind == "slide" and p.is_on_floor():  # downhill carries you
		var n: Vector3 = p.get_floor_normal()
		speed *= clampf(1.0 + 1.6 * Vector3(n.x, 0.0, n.z).dot(dir), 0.5, 1.5)
	return dir * speed


## One physics step, before your feet are moved. `way` = where the keys point.
func tick(delta: float, way: Vector3) -> void:
	counter_left = maxf(counter_left - delta, 0.0)
	_rest = maxf(_rest - delta, 0.0)
	if not active():
		_since += delta
		return
	t += delta
	var r := row()
	if kind != "slide" and t < float(cfg().steer_for) and way.length_squared() > 0.01:  # a breath to mind which way
		dir = dir.slerp(way.normalized(), 1.0 - exp(-8.0 * delta)) if dir.dot(way.normalized()) > 0.3 else dir
	_safety(not _weak and t >= float(r.safe[0]) and t <= float(r.safe[1]))
	if kind == "slide":
		_lean(0.16 * minf(minf(t / 0.12, (float(r.time) - t) / 0.2), 1.0))
		if int(t / 0.09) != int((t - delta) / 0.09):
			preload("res://src/view/cannonball.gd").puff(p.get_parent(), p.global_position + Vector3.UP * 0.15, -dir * 1.2 + Vector3.UP * 0.5, Color(0.55, 0.48, 0.38, 0.55), 0.3, 0.5, 0.5)
	if t >= float(r.time):
		var winded := chain > int(cfg().chain_most)
		_rest = (float(cfg().winded) if winded else float(cfg().recover)) * recover_mult()
		stop()


func _safety(on: bool) -> void:
	if on != _safe:
		_safe = on
		p.health.invulnerable = on


func _lean(back: float) -> void:
	if p._model:
		p._model.rotation.x = back


func stop() -> void:
	if not active():
		return
	_safety(false)
	_lean(0.0)
	kind = ""
	_since = 0.0


## Lying where a blow put you: after a moment, dodge rolls you up and away. True when it did.
func rise(delta: float, way: Vector3, pressed: bool) -> bool:
	_down += delta
	if p.knocked_down_left <= 0.0 or p.grabbed_by != null:
		_down = 0.0
		return false
	if _down < float(cfg().rise_after) or not pressed or not p.is_on_floor() or p.stamina < float(cfg().roll.stamina):
		return false
	_down = 0.0
	p.knocked_down_left = 0.0
	p.health.invulnerable = false
	_since = 10.0
	start(way if way.length_squared() > 0.01 else p._model.global_basis.z, "roll")
	return true


## Something that would have hit you arrived as you moved.
func near_miss() -> void:
	if not active() or perfect or _weak or t > float(Combat.cfg().perfect_dodge):
		return
	perfect = true
	counter_left = float(cfg().counter_window)
	p.fight.gain("perfect_dodge")
	FloatText.at(p.get_parent(), p.global_position + Vector3.UP * 2.2, p.tr("Perfect dodge"), Color("#9fe870"))
	_focus()


## The world slows for a breath (not while you are fast-forwarding, and nobody to see it headless).
func _focus() -> void:
	if DisplayServer.get_name() == "headless" or Errands.hurry.on:
		return
	Engine.time_scale = float(cfg().focus_scale)
	await p.get_tree().create_timer(float(cfg().focus_seconds), true, false, true).timeout
	if not Errands.hurry.on:
		Engine.time_scale = 1.0
