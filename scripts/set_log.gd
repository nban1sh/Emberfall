extends RefCounted
## The player's collection of crypt set pieces: which ones have ever been found, even if they are long sold,
## which bosses have been met, and who drops what. The Sets page of the journal shows it (sets_page.gd).
## Where a piece drops comes from the loot tables themselves (items.json set_drop, barrow.json spawns).
##
## Saved with the items: found (item ids of set pieces) and met (creature types of set bosses).

var items
var found: Dictionary = {}    # set piece (its id in items.json) -> true
var met: Dictionary = {}      # boss creature type -> true, once the player has seen its name
var _drops: Dictionary = {}   # creature type -> its set_drop, for those that have one


func setup(items_ref) -> void:
	items = items_ref
	_drops = {}
	for t in items.data["loot"]:
		if items.data["loot"][t].has("set_drop"):
			_drops[t] = items.data["loot"][t]["set_drop"]


func reset() -> void:
	found = {}
	met = {}


func to_save() -> Dictionary:
	return {"found": found.keys(), "met": met.keys()}


## Call it when the gear has been read: characters from before the collection start with what they have.
func from_save(sv) -> void:
	reset()
	if sv is Dictionary:
		for id in sv.get("found", []):
			if items.defs.has(str(id)):
				found[str(id)] = true
		for t in sv.get("met", []):
			met[str(t)] = true
	note(false)


# ---------------- what has been found ----------------
## Puts every set piece the player has now in the collection. items.gd calls it whenever the gear changed.
func note(tell: bool = true) -> void:
	var have: Array = items.equip.values() + items.stored_ids()
	for s in items.bags + items.buyback:
		if s != null:
			have.append(s["id"])
	for id in have:
		var base := base_of(str(id))
		if found.has(base) or not items.defs.get(base, {}).has("set"):
			continue
		var fresh := not has(base)   # not when its twin from the Stalker's other branch was found
		found[base] = true
		if tell and fresh:
			_tell(base)


func _tell(base: String) -> void:
	var fam := str(items.defs[base]["set"])
	var n := count(fam)
	var name_it: String = items.main.sets.title(fam)
	if n[0] == n[1]:
		items.hud.event("%s is complete: you have found every piece." % name_it)
	else:
		items.hud.chat("loot", "New in your collection: %s (%s, %d of %d)." % [items.defs[base]["name"], name_it, n[0], n[1]])


## The item in items.json that an owned piece is a copy of.
func base_of(id: String) -> String:
	return str(items.finds.made[id]["base"]) if items.finds.made.has(id) else id


## Whether a set piece has ever been found, or its twin.
func has(base: String) -> bool:
	return found.has(base) or items.twins(base).any(func(o): return found.has(o))


## The copy of a set piece the player has now: {"id", "where"}, {} when there is none.
func copy_of(base: String) -> Dictionary:
	var mine := func(id): return base_of(str(id)) == base or base_of(str(id)) in items.twins(base)
	for id in items.equip.values():
		if mine.call(id):
			return {"id": id, "where": "worn"}
	for s in items.bags:
		if s != null and mine.call(s["id"]):
			return {"id": s["id"], "where": "in your bags"}
	for nm in items.stores:
		for id in items.stores[nm]["ids"].call():
			if mine.call(id):
				return {"id": id, "where": str(items.stores[nm]["where"])}
	return {}


# ---------------- the sets ----------------
## The sets of a class, section by section: [{"name", "section", "specs"}, ...]. A Stalker has two in each,
## and the one for the branch being played comes first.
func families(cls: String) -> Array:
	var by := {}
	for id in items.defs:
		var d: Dictionary = items.defs[id]
		# the armour says whose set it is; a weapon may be another class's as well
		if d.has("set") and str(d["piece"]) == "chest" and cls in d["classes"]:
			by[str(d["set"])] = {"name": str(d["set"]), "section": int(d["section"]), "specs": d.get("specs", [])}
	var out: Array = by.values()
	var mine := func(f): return f["specs"].is_empty() or items.main.talents.spec in f["specs"]
	out.sort_custom(func(a, b):
		if a["section"] != b["section"]:
			return a["section"] < b["section"]
		return mine.call(a) and not mine.call(b))
	return out


## The pieces of a set for a class, in the order they are worn. A Warrior's sword and shield or their
## greatsword, whichever the player's way of fighting doesn't use, is left out until it has been found.
func pieces(fam: String, cls: String) -> Array:
	var skip: Array = ["weapon", "shield"] if items.main.talents.wants_two_hand() else ["great"]
	var out: Array = []
	for id in items.defs:
		var d: Dictionary = items.defs[id]
		if str(d.get("set", "")) == fam and cls in d["classes"] and (not str(d["piece"]) in skip or found.has(id)):
			out.append(id)
	return out


## [found, all] of a set for the class it belongs to (the player's own when it is shared).
func count(fam: String, cls: String = "") -> Array:
	var ps := pieces(fam, str(items.main.p_class) if cls == "" else cls)
	return [ps.filter(has).size(), ps.size()]


## A whole set as worn: slot -> item id. of: the weapons to hold when there is a choice.
func outfit(fam: String, cls: String) -> Dictionary:
	var out := {}
	var great: bool = items.main.talents.wants_two_hand()
	for id in items.defs:
		var d: Dictionary = items.defs[id]
		if str(d.get("set", "")) != fam or not cls in d["classes"]:
			continue
		match str(d["piece"]):
			"weapon":
				if cls != "warrior" or not great:
					out["mainhand"] = id
					if d.get("pair", false):
						out["offhand"] = id
			"shield":
				if not great:
					out["offhand"] = id
			"great":
				if great:
					out["mainhand"] = id
			"ring_a":
				out["ring1"] = id
			"ring_b":
				out["ring2"] = id
			_:
				out[str(d["slot"])] = id
	return out


# ---------------- who drops it ----------------
## The bosses that can drop a set piece, from the highest floor down: [{"who": creature type, "floor"}, ...].
func sources(id: String) -> Array:
	var d: Dictionary = items.item(id)
	var out: Array = []
	for t in _drops:
		if int(_drops[t]["section"]) != int(d.get("section", 0)) or not str(d.get("piece", "")) in _drops[t]["pieces"]:
			continue
		for sp in items.main.wd.cr["spawns"].get(t, []):
			var n: int = items.main.wd.crypt_level(float(sp[0]))
			if n > 0:
				out.append({"who": str(t), "floor": n})
	out.sort_custom(func(a, b): return a["floor"] < b["floor"])
	return out


## The player has seen this creature's name.
func meet(type: String) -> void:
	if _drops.has(type):
		met[type] = true


## Whether the player knows this boss: seen, or beaten before the collection was kept.
func knows(type: String) -> bool:
	if met.has(type) or items.main.crypt.deep["seals"].has(type):
		return true
	var sd: Dictionary = _drops.get(type, {})
	return bool(sd.get("last", false)) and items.odds.beaten.has(int(sd["section"]))


## Where to look for a piece, without naming a boss the player hasn't met.
func where_from(id: String) -> String:
	var out: Array = []
	var strangers: Array = []
	for s in sources(id):
		if knows(s["who"]):
			out.append("%s, floor %d" % [items.main.combat.ed["types"][s["who"]]["name"], s["floor"]])
		elif not s["floor"] in strangers:
			strangers.append(s["floor"])
	for n in strangers:
		out.append("a boss you haven't met, floor %d" % n)
	return " or ".join(out)
