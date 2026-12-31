extends "res://src/view/menu/pages/page.gd"
## Prices: what you saw at traders (player.prices_seen: your own eyes only), and where each good sold best.

const Trade := preload("res://src/sim/trade.gd")


func build() -> void:
	var body := MenuUI.scroll_area(self, 16)
	if p == null or p.prices_seen.is_empty():
		line(body, tr("None yet. A trader shows you their prices when you trade cargo (your boat close by)."), true)
		return
	var today := int(World.clock.minutes / 1440.0)
	var isles: Array = p.prices_seen.keys()
	isles.sort_custom(func(a: String, b: String) -> bool: return int(p.prices_seen[a].day) > int(p.prices_seen[b].day))
	var seen := MenuUI.card(body, tr("Prices you have seen"))
	var wares: Array = Errands.goods.keys().filter(func(g: String) -> bool: return isles.any(func(isl: String) -> bool: return p.prices_seen[isl].goods.has(g)))
	var table := MenuUI.columns(seen, 2 + wares.size(), 18)  # an island a row, a ware a column, the dearest place in gold
	for head: String in ["", ""] + wares.map(func(g: String) -> String: return tr(Errands.goods[g].name)):
		cell(table, head, true)
	for isl: String in isles:
		cell(table, isl, false, HORIZONTAL_ALIGNMENT_LEFT)
		cell(table, tr("today") if today == int(p.prices_seen[isl].day) else tr("%d days ago") % (today - int(p.prices_seen[isl].day)), true, HORIZONTAL_ALIGNMENT_LEFT)
		for g: String in wares:
			var c := cell(table, str(int(p.prices_seen[isl].goods[g])) if p.prices_seen[isl].goods.has(g) else "–")
			if isl == Trade.best_seen(p.prices_seen, g, "").get("island", ""):
				c.add_theme_color_override("font_color", Ui.BRASS_LIGHT)
	var sell := MenuUI.card(body, tr("Best place to sell"))
	var most := 1.0
	for g: String in wares:
		most = maxf(most, float(Trade.best_seen(p.prices_seen, g, "").get("price", 0.0)))
	for g: String in wares:
		var best: Dictionary = Trade.best_seen(p.prices_seen, g, "")
		if not best.is_empty():
			var r := MenuUI.meter(sell, tr(Errands.goods[g].name), float(best.price) / most, str(best.price))
			var l := MenuUI._tag(tr("at %s") % best.island)
			l.custom_minimum_size = Vector2(240, 0)
			r.add_child(l)
	MenuUI.arrive([seen.get_parent(), sell.get_parent()], 0.08)
