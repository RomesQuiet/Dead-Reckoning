extends RefCounted
## The box every deal gets before you say yes (developer, 2026-12-29: "recruiting, giving or receiving money, all of
## those need boxes"): what it is, what you pay or get, your purse before and after. A talk choice carries it as
## "item" (dialogue_box.gd shows it beside the list, with the button that does it).


static func coins_of(who: Node) -> int:
	return int(who.get_tree().get_first_node_in_group("player").coins)


## `delta`: coins you get (+) or pay (-). rows: more lines as [name, value].
static func box(who: Node, title: String, delta: int = 0, rows: Array = [], about: String = "") -> Dictionary:
	var specs := rows.duplicate()
	if delta != 0:
		var now := coins_of(who)
		specs.append([who.tr("You get") if delta > 0 else who.tr("You pay"), who.tr("%d coins") % absi(delta)])
		specs.append([who.tr("Your purse"), "%d  →  %d" % [now, maxi(now + delta, 0)]])
	return {"title": title, "specs": specs, "about": about}


## Somebody who might sail with you, or who does.
static func person(npc: Node) -> Array:
	var rows: Array = [[npc.tr("Who"), str(npc.display_name)], [npc.tr("Trade"), npc.tr(str(npc.role)).capitalize() if npc.role != "" else npc.tr("none")],
		[npc.tr("Level"), str(npc.level())]]
	if npc.navigation > 0.0:
		rows.append([npc.tr("Navigating"), "%d%%" % int(npc.navigation * 100.0)])
	return rows
