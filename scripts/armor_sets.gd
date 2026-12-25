extends RefCounted
## Set bonuses: wearing enough pieces of one set wakes its bonuses, one after another. Most sets are the
## seven pieces of armour; some are smaller (five pieces, jewellery, a weapon and its necklace).
## All content is in data/armor_sets.json; which piece belongs to which is in items.json: "bonus_set" is the
## set whose bonuses a piece counts for, while "set" is only the family it drops and is sold with.
## Nothing here is saved: it all follows from the gear worn.

var main
var data: Dictionary = {}
var on: Array = []            # the bonuses awake now
var _mods: Dictionary = {}    # what their mods add up to
var _procs: Array = []


func load_data() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/armor_sets.json"))
	if parsed is Dictionary:
		data = parsed
	else:
		push_error("armor_sets.json missing or broken")
	for nm in data.get("sets", {}):
		for b in data["sets"][nm]["bonuses"]:
			b["set"] = nm


# ---------------- lookups ----------------
func lore(set_name: String) -> String:
	return str(data["sets"].get(set_name, {}).get("lore", ""))


func title(set_name: String) -> String:
	return str(data["sets"].get(set_name, {}).get("title", "The %s Set" % set_name))


func bonuses(set_name: String) -> Array:
	return data["sets"].get(set_name, {}).get("bonuses", [])


## The item a worn piece is a copy of: a tempered set piece has an id of its own (items.gd make_own).
func _base(id: String) -> String:
	return str(main.items.finds.made[id]["base"]) if main.items.finds.made.has(id) else id


## The set pieces in some worn gear (slot -> item id): set name -> {piece: true}. A second copy of the
## same ring or dagger adds nothing, and neither does its twin from the Stalker's other branch.
func _count(equip: Dictionary) -> Dictionary:
	var out := {}
	for slot in equip:
		var id := str(equip[slot])
		var nm := str(main.items.item(id).get("bonus_set", ""))
		if nm == "":
			continue
		if not out.has(nm):
			out[nm] = {}
		out[nm][str(main.items.item(id)["piece"])] = true
	return out


## How many different pieces of a set are worn.
func worn(set_name: String) -> int:
	return _count(main.items.equip).get(set_name, {}).size()


## The bonuses some worn gear would wake.
func _awake(equip: Dictionary) -> Array:
	var out: Array = []
	var have := _count(equip)
	for nm in have:
		var n: int = have[nm].size()
		out.append_array(bonuses(nm).filter(func(b): return n >= int(b["at"])))
	return out


## The whole set a piece belongs to, for its tooltip: [{"id", "worn", "owned"}, ...] in
## items.json's order. Weapons are the player's class's own, and a Warrior sees either the sword and
## shield or the greatsword: the one pointed at, else the one worn or fought with.
func pieces(id: String) -> Array:
	var it = main.items
	var d: Dictionary = it.item(id)
	var who := str(main.p_class)
	if not who in d.get("classes", [who]):
		who = str(d["classes"][0])
	var great: bool = str(d.get("piece", "")) == "great"
	if not great and not str(d.get("piece", "")) in ["weapon", "shield"]:
		var held: Dictionary = it.item(str(it.equip.get("mainhand", "")))
		great = bool(held.get("two_hand", false)) if held.get("bonus_set", "") == d["bonus_set"] else main.talents.wants_two_hand()
	var have: Dictionary = _count(it.equip).get(str(d["bonus_set"]), {})
	var out: Array = []
	for base in it.defs:
		var p: Dictionary = it.defs[base]
		if str(p.get("bonus_set", "")) != str(d["bonus_set"]) or not who in p["classes"]:
			continue
		if p.has("specs") and d.has("specs") and p["specs"] != d["specs"]:
			continue   # the Stalker's other branch has its own
		if who == "warrior" and str(p["piece"]) in (["weapon", "shield"] if great else ["great"]):
			continue
		out.append({"id": base, "worn": have.has(str(p["piece"])), "owned": it.owned_piece(base)})
	return out


## A piece's name without its set's: "Helm" for the Thanesworn Helm.
func short_name(id: String) -> String:
	var d: Dictionary = main.items.item(id)
	var nm := str(d["bonus_set"])
	return str(d["name"]).trim_prefix(str(data["sets"].get(nm, {}).get("prefix", nm)) + " ")


## What wearing an item would change: [bonuses it wakes, bonuses it puts to sleep].
func swap(id: String) -> Array:
	var it = main.items
	var eq: Dictionary = it.equip.duplicate()
	var slot: String = it.slot_for(id)
	eq[slot] = id
	if slot == "mainhand" and it.item(id).get("two_hand", false):
		eq.erase("offhand")
	elif slot == "offhand" and it.item(str(eq.get("mainhand", ""))).get("two_hand", false):
		eq.erase("mainhand")
	var then := _awake(eq)
	return [then.filter(func(b): return not on.has(b)), on.filter(func(b): return not then.has(b))]


# ---------------- at work ----------------
## Works out what is awake. items.gd calls it whenever the gear or its numbers may have changed.
func refresh() -> void:
	var before := on
	on = _awake(main.items.equip)
	_mods = {}
	_procs = []
	for b in on:
		for k in b.get("mods", {}):
			_mods[k] = float(_mods.get(k, 0.0)) + float(b["mods"][k])
		if b.has("proc"):
			_procs.append(b)
	var changes := func(b): return b.has("abil")
	if before.filter(changes) != on.filter(changes):
		# the abilities are built anew; what a fight has stored up stays
		var tal = main.talents
		var kept := [tal.resolve, tal.crown]
		tal.rebuild()
		tal.resolve = kept[0]
		tal.crown = kept[1]


## One bonus over the sets worn (talents.gd mod() adds it to the talents').
func mod(key: String) -> float:
	return float(_mods.get(key, 0.0))


## The bonuses that do something in a fight (enchants.gd sets them off like its own).
func procs() -> Array:
	return _procs


## Says which bonuses woke or fell asleep since before (an earlier value of on).
func tell(before: Array) -> void:
	for b in before:
		if not on.has(b):
			main.hud.chat("sys", "%s sleeps again: you wear fewer than %d pieces of %s." % [b["name"], int(b["at"]), title(b["set"])])
	for b in on:
		if not before.has(b):
			main.hud.chat("sys", "%s wakes (%d pieces of %s): %s" % [b["name"], int(b["at"]), title(b["set"]), b["desc"]])
			main.combat.fx(main.P, Color("#ffd24a"), 2.0)
			main.sfx("wonder")
