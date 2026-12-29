extends Node3D
## What floats over a ship or a person (developer, 2026-12-13): the level on the left, the health bar on the right
## (thin and long, like Assassin's Creed), a ship's name above. Ships call say() themselves; a person shows it for a
## while after you deal with them (show_for).

const ShipModel := preload("res://src/view/ship_model.gd")

var text := ""  ## drawn by overhead.gd, like the rest: a ship's name,
var share := 0.0  ## health left (0 = no bar),
var level := 0  ## the captain's level (0 = none)
var level_color := Color.WHITE
var reach := 300.0
var _left := 0.0  ## seconds a person's tag stays up


static func on(owner_node: Node3D, how_far: float = 300.0) -> Node3D:
	var tag: Node3D = load("res://src/view/head_tag.gd").new()
	tag.name = "Tag"
	tag.reach = how_far
	owner_node.add_child(tag)
	tag.fit()
	return tag


func _ready() -> void:
	set_process(false)
	add_to_group("overhead_tag")


## A ship's tag sits clear above the highest mast and the flag flown from it (world_gen._hang sizes it by hit_radius).
func fit() -> void:
	var ship := get_parent()
	if not ship.has_method("hit_radius"):
		return
	var top := ShipModel.top(ship)
	var flag := clampf(float(ship.hit_radius()) * 0.35, 1.2, 5.0)
	position = Vector3(0, (top if top > 0.0 else 7.0) + 1.5 + flag, 0)


## `share` of health left (0 = no bar), `level` (0 = none: an empty ship has no captain).
func say(new_text: String, new_share: float, new_level: int = 0) -> void:
	text = new_text
	share = clampf(new_share, 0.0, 1.0)
	level = new_level
	if level > 0 and is_inside_tree():  # against yours: grey = no match for you, white = even, amber = careful, red = run
		var me := get_tree().get_first_node_in_group("player")
		var gap: int = level - (preload("res://src/sim/progression.gd").level_for(me.xp) if me and me.get("xp") != null else level)
		level_color = Color("#e2503a") if gap >= 8 else Color("#f0a63c") if gap >= 3 else Color("#a9a294") if gap <= -5 else Color("#f3ead6")


## A person: up for `seconds`, and for as long as they are fighting you.
func show_for(seconds: float) -> void:
	_left = maxf(_left, seconds)
	set_process(true)
	_process(0.0)


func _process(delta: float) -> void:
	_left -= delta / maxf(Engine.time_scale, 1.0)
	var who := get_parent()
	if who.action == "attack_player" and not who.knocked_out:
		_left = maxf(_left, 3.0)
	visible = _left > 0.0 and not who.dead
	if not visible:
		set_process(false)
		return
	say("", float(who.health.current) / float(who.health.maximum) if not who.knocked_out else 0.0, who.level())
