extends RefCounted
## Finding something by typing part of it, badly or well ("smith", "bred", "mira hok"). Pure: the words of a thing against the
## words of the question. src/view/known.gd feeds it what you know.

## What else people call a kind of place.
const ALSO := {"shop": "shop store stall trader merchant market seller buy sell", "shipyard": "shipyard shipwright boats ships yard repair", "dock": "dock harbour harbor pier wharf port jetty boats",
	"board": "notice board jobs work wanted posters", "base": "marine base barracks marines soldiers", "fortress": "fortress fort marine castle", "hq": "marine headquarters hq", "house": "house home",
	"home": "house home lives", "ship": "ship boat vessel", "person": "person people", "grave": "grave tomb buried", "landmark": "landmark place", "square": "square market plaza", "town": "town village hamlet city", "island": "island isle"}
## What somebody might type for a thing on a trader's bench (data/items.json kinds).
const SELLS := {"weapon": "smith blacksmith weapons blades swords armourer", "gun": "gunsmith guns weapons", "ammo": "gunsmith powder shot", "food": "food baker grocer eat provisions", "tool": "tools"}


## How well `what` answers `asked`: 0 = not at all, about 100 = it is the thing. parts = [[text, weight 0..1], ...]
static func score(asked: String, parts: Array) -> float:
	var words := asked.strip_edges().to_lower().split(" ", false)
	if words.is_empty():
		return 0.0
	var total := 0.0
	for w in words:
		var best := 0.0
		for p: Array in parts:
			var share := float(p[1])
			if share * 100.0 <= best:
				continue
			for t in _words(str(p[0])):
				best = maxf(best, share * _word(w, t))
		if best <= 0.0:
			return 0.0  # (every word has to mean something)
		total += best
	total /= words.size()
	if str(parts[0][0]).to_lower() == asked.strip_edges().to_lower():
		total += 25.0
	return total


static func _words(text: String) -> PackedStringArray:
	return text.to_lower().replace("'s", "").replace("'", " ").replace(",", " ").replace("·", " ").replace("-", " ").split(" ", false)


static func _word(asked: String, word: String) -> float:
	if word == asked:
		return 100.0
	if word.begins_with(asked):
		return 60.0 + 30.0 * asked.length() / word.length()
	if asked.length() >= 3 and word.contains(asked):
		return 45.0
	if asked.length() >= 4 and asked.begins_with(word) and word.length() >= 4 and asked.length() - word.length() <= 2:
		return 60.0  # (smiths, breads)
	var slips := 0 if asked.length() < 3 or asked.length() == 3 and (word[0] != asked[0] or word.length() < 4) else (1 if asked.length() < 7 else 2)
	if slips > 0:
		var d := far(asked, word)
		if d <= slips:
			return 62.0 - 14.0 * d
		if word.length() > asked.length() and far(asked, word.left(asked.length())) <= slips - 1 + int(asked.length() < 7):
			return 34.0  # (a slip in a word not finished yet)
	return 0.0


## Letters to change, add, leave out or swap to make one word the other.
static func far(a: String, b: String) -> int:
	if absi(a.length() - b.length()) > 2:
		return 9
	var before: Array = []
	var last: Array = range(b.length() + 1)
	for i in range(1, a.length() + 1):
		var row: Array = [i]
		for j in range(1, b.length() + 1):
			var same := a[i - 1] == b[j - 1]
			var d: int = mini(mini(row[j - 1] + 1, last[j] + 1), last[j - 1] + (0 if same else 1))
			if i > 1 and j > 1 and a[i - 1] == b[j - 2] and a[i - 2] == b[j - 1]:
				d = mini(d, before[j - 2] + 1)
			row.append(d)
		before = last
		last = row
	return last[b.length()]
