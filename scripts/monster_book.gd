extends RefCounted
## The monster book: how many of each creature this character has beaten, and what the book says of them
## (data/monster_book.json). The Monsters page of the journal shows it (monsters_page.gd).
##
## Saved with the items: creature type -> how many. A save from before the book has none: its bosses are
## known by the seals and powers they left behind, everything else starts at nothing.

var items
var data: Dictionary = {}
var beaten: Dictionary = {}   # creature type -> how many
var _places: Array = []       # what groups() found, worked out once


func setup(items_ref) -> void:
	items = items_ref
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/monster_book.json"))
	if parsed is Dictionary:
		data = parsed
	else:
		push_error("monster_book.json missing or broken")
		data = {"types": {}, "names": {}, "places": {}}


func reset() -> void:
	beaten = {}


func to_save() -> Dictionary:
	return beaten.duplicate()


func from_save(sv) -> void:
	reset()
	if sv is Dictionary:
		for t in sv:
			if has_page(str(t)) and int(sv[t]) > 0:
				beaten[str(t)] = int(sv[t])


## Whether a creature type belongs in the book: not the things to break in a boss's fight, nor a boss's double.
func has_page(type: String) -> bool:
	return data["types"].has(type)


## The player or their party has beaten this creature (items.gd on_kill).
func note(t) -> void:
	var type := str(t.mob_type)
	if not has_page(type) or t.ex.get("echo", false):
		return
	var fresh := count(type) == 0   # not knows(): a boss's seal may be broken by now
	beaten[type] = int(beaten.get(type, 0)) + 1
	if fresh:
		items.hud.chat("sys", "New in your monster book: %s (%s)." % [def(type)["name"], items.main.keys.name_of("journal")])
	items.hud.journal.refresh()


func count(type: String) -> int:
	return int(beaten.get(type, 0))


## Whether the player has beaten one, now or before the book was kept.
func knows(type: String) -> bool:
	if count(type) > 0:
		return true
	if not def(type).get("boss", false):
		return false
	return items.main.crypt.deep["seals"].has(type) or items.main.talents.slain.has(type)


## A creature type's entry in enemies.json.
func def(type: String) -> Dictionary:
	return items.main.combat.ed["types"][type]


## [known, all]
func total() -> Array:
	return [data["types"].keys().filter(knows).size(), data["types"].size()]


# ---------------- where they live ----------------
## The crypt floors a creature is found on, from the top down; none for one that lives above ground.
func floors(type: String) -> Array:
	var out: Array = []
	for sp in items.main.wd.cr["spawns"].get(type, []):
		var n: int = items.main.wd.crypt_level(float(sp[0]))
		if n > 0 and not n in out:
			out.append(n)
	out.sort()
	return out


## [lowest, highest] level it is met at.
func levels(type: String) -> Array:
	var out: Array = []
	for sp in items.main.wd.cr["spawns"].get(type, []) + items.main.combat.ed["spawns"].get(type, []):
		out.append_array([int(sp[2]), int(sp[3])] if sp.size() >= 4 else def(type)["level"].map(func(n): return int(n)))
	if out.is_empty():
		out = def(type)["level"].map(func(n): return int(n))
	return [out.min(), out.max()]


## The creatures by where they are first met: [{"section": 0 above ground or a crypt section, "types"}, ...].
## Within a group they go by floor, bosses last on theirs.
func groups() -> Array:
	if not _places.is_empty():
		return _places
	var info: Array = items.main.wd.cr["level_info"]
	var by := {}
	var order := {}
	for t in data["types"]:
		var on := floors(t)
		var sec: int = 0 if on.is_empty() else int(info[on[0] - 1]["section"])
		by.get_or_add(sec, []).append(t)
		order[t] = (0 if on.is_empty() else int(on[0])) * 1000 + (500 if def(t).get("rare", false) else 0) + data["types"].keys().find(t)
	var secs := by.keys()
	secs.sort()
	for s in secs:
		by[s].sort_custom(func(a, b): return order[a] < order[b])
		_places.append({"section": s, "types": by[s]})
	return _places


# ---------------- what it does ----------------
## Its moves in words: [[name, what to do about it], ...].
func moves(type: String) -> Array:
	var says: Dictionary = data["types"][type].get("moves", {})
	var named := names(type)
	return says.keys().map(func(id): return [named[id], says[id]])


## Every move the creature has: its id (or kind) -> its name.
func names(type: String) -> Dictionary:
	var out := {}
	var boss: Dictionary = items.main.fights.data.get(type, {})
	for id in boss.get("moves", {}):
		out[id] = str(boss["moves"][id]["name"])
	if boss.is_empty():
		for mv in def(type).get("moves", []):
			out[str(mv["kind"])] = str(mv.get("name", data["names"].get(str(mv["kind"]), "")))
	return out
