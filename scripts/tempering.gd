extends RefCounted
## Ember tempering: a piece of gear is heated at the Ember Forge up to three times, for money and embers
## from the crypt. Each heat offers two changes and the player picks one; the risky fourth heat adds a
## flaw. All content is in data/tempering.json; temper_ui.gd draws the window, ember_forge.gd the forge.
##
## The changes belong to that one item and stay on it. They are kept in the item's own record (finds.gd):
## temper is a list of {"ember": 1 to 5 (0 for the risky heat), "pick": change id}, and temper_offer
## {"ember", "of": [change ids]} is a heat that is paid for but not picked yet, so that closing the
## window or the game can't roll it again.

var main
var data: Dictionary = {}
var by_id: Dictionary = {}
var _mods: Dictionary = {}       # what the worn pieces' changes add up to
var _procs: Array = []


func load_data() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/tempering.json"))
	if parsed is Dictionary:
		data = parsed
	else:
		push_error("tempering.json missing or broken")
	for c in data.get("changes", []):
		c["color"] = color_of(int(c["ember"]))
		by_id[str(c["id"])] = c


# ---------------- what the quests have opened ----------------
func ember(n: int) -> Dictionary:
	return data["embers"][n - 1]


func color_of(n: int) -> String:
	return str(data["risky"]["color"] if n == 0 else ember(n)["color"])


func _done(quest: String) -> bool:
	return str(main.qs.st(quest).get("s", "")) == "d"


func ember_known(n: int) -> bool:
	return _done(str(ember(n)["quest"]))


func risky_known() -> bool:
	return _done(str(data["risky"]["quest"]))


## The embers the forge has been fed, in the order the crypt gives them (the Pale Ember comes before the Vault's).
func fed() -> Array:
	var out: Array = data["embers"].filter(func(e): return ember_known(int(e["n"])))
	out.sort_custom(func(a, b): return int(a.get("section", a["n"])) < int(b.get("section", b["n"])))
	return out.map(func(e): return int(e["n"]))


## How far the forge has come: 0 cold, one more for each of the five embers it has been fed, and one for the fourth heat.
func stage() -> int:
	return fed().size() + (1 if risky_known() else 0)


## What finishing a quest opens at the forge, in words, or "".
func opened_by(quest: String) -> String:
	for e in data["embers"]:
		if str(e["quest"]) == quest:
			return "%s embers at the Ember Forge" % str(e["name"])
	return "the fourth heat at the Ember Forge" if quest == str(data["risky"]["quest"]) else ""


## A quest has just been finished: when it opens something, the forge flares up in its new colour.
func quest_done(quest: String) -> void:
	var opens := opened_by(quest)
	if opens == "":
		return
	main.hud.banner("The Ember Forge", "It now burns " + opens.trim_suffix(" at the Ember Forge") if quest != str(data["risky"]["quest"]) else "It will bear a fourth heat")
	main.hud.chat("sys", "Ansgar can now temper your gear with %s." % opens)
	main.forge.flare()


# ---------------- one piece ----------------
func record(id: String) -> Dictionary:
	return main.items.finds.made.get(id, {})


func list_of(id: String) -> Array:
	return record(id).get("temper", [])


func offer_of(id: String) -> Dictionary:
	return record(id).get("temper_offer", {})


func group_of(d: Dictionary) -> String:
	if d.has("dmg"):
		return "weapon"
	return "jewel" if str(d["slot"]) in ["neck", "ring"] else "armor"


## Whether the next heat is the risky one.
func risky_next(id: String) -> bool:
	return list_of(id).size() >= int(data["max_heats"])


func cost(id: String) -> int:
	if is_gift(id):
		return 0
	var c: Dictionary = data["cost"]
	var step: Array = c["steps"]
	return roundi((float(c["base"]) + float(c["per_level"]) * main.combat.power(float(main.items.item(id).get("level", 1)))) * float(step[mini(list_of(id).size(), step.size() - 1)]))


## Whether the player has a piece of this group that has been through a heat; one whose two changes
## are still waiting for a pick counts with offers.
func has_tempered(group: String, offers := false) -> bool:
	for id in main.items.finds.made:
		if (not list_of(id).is_empty() or offers and not offer_of(id).is_empty()) and main.items.keeps(id) and group_of(main.items.item(id)) == group:
			return true
	return false


## Ansgar takes no money for the first heat when a quest asks for one, so that nobody is stuck without coin.
func is_gift(id: String) -> bool:
	var group := group_of(main.items.item(id))
	for q in main.qs.active():
		for o in q["objectives"]:
			if str(o["kind"]) == "temper" and str(o["target"]) == group:
				return not has_tempered(group, true)
	return false


## The embers the next heat takes: [[item id, how many], ...]. n is the ember chosen; the risky heat
## takes one of every kind the forge can burn.
func embers_needed(id: String, n: int) -> Array:
	var each: Array = data["cost"]["embers"]
	var k := int(each[mini(list_of(id).size(), each.size() - 1)])
	if risky_next(id):
		return data["embers"].filter(func(e): return ember_known(int(e["n"]))).map(func(e): return [str(e["item"]), k])
	return [[str(ember(n)["item"]), k]]


func finished(id: String) -> bool:
	return list_of(id).size() > int(data["max_heats"])


## Why a piece can't be heated with ember n (any number for the risky heat), or "".
func why_not(id: String, n: int) -> String:
	if not offer_of(id).is_empty():
		return "Pick one of the two changes first"
	if finished(id):
		return "This piece has been through every heat"
	if risky_next(id):
		if not risky_known():
			return "Three heats are all it can take, for now"
	else:
		if not ember_known(n):
			return "The forge can't burn this ember yet"
		if list_of(id).filter(func(t): return int(t["ember"]) == n).size() >= int(data["same_ember"]):
			return "A piece takes the same ember only twice"
	for need in embers_needed(id, n):
		if main.items.count(str(need[0])) < int(need[1]):
			return "You need %d %s" % [int(need[1]), str(main.items.item(str(need[0]))["name"])]
	if main.items.money < cost(id):
		return "You don't have enough money"
	return ""


func _blocked() -> bool:
	if main.P == null or main.P.dead:
		return true
	if main.combat.in_combat():
		main.hud.error("Not while you're fighting")
		return true
	return false


## Pays for a heat and draws the two changes it offers. Returns the piece's id, which is a new one the
## first time (items.gd make_own), or "" when nothing happened.
func heat(id: String, n: int) -> String:
	if _blocked() or not main.items.item(id).has("slot") or not main.items.owns(id):
		return ""
	var no := why_not(id, n)
	if no != "":
		main.hud.error(no)
		return ""
	var risky := risky_next(id)
	var needs := embers_needed(id, n)
	main.items.money -= cost(id)
	for need in needs:
		main.items.remove(str(need[0]), int(need[1]))
	id = main.items.make_own(id)
	var want := 0 if risky else n
	var group := group_of(main.items.item(id))
	var had := list_of(id).map(func(t): return str(t["pick"]))
	var pool: Array = data["changes"].filter(func(c): return int(c["ember"]) == want and str(c["group"]) == group and not str(c["id"]) in had)
	var of: Array = []
	while of.size() < 2 and not pool.is_empty():
		of.append(str(pool.pop_at(main.items.rng.randi() % pool.size())["id"]))
	record(id)["temper_offer"] = {"ember": want, "of": of}
	main.sfx("forge")
	main.items.dirty = true
	return id


## Takes one of the offered changes, or none of them ("", the risky heat only).
func pick(id: String, change: String) -> void:
	var o := offer_of(id)
	if o.is_empty() or _blocked() or (change == "" and int(o["ember"]) != 0) or (change != "" and not change in o["of"]):
		return
	var r := record(id)
	r.erase("temper_offer")
	if change != "":
		if not r.has("temper"):
			r["temper"] = []
		r["temper"].append({"ember": int(o["ember"]), "pick": change})
		main.items.finds.changed(id)
		main.hud.chat("sys", "The forge gives you %s." % str(main.items.item(id)["name"]))
		main.sfx("forge")
	main.items._refresh_stats()
	main.refresh_gear_look()
	main.items.dirty = true


# ---------------- what the changes do ----------------
## Works a piece's changes into its details: its own numbers and its name (finds.gd calls it last).
func apply(d: Dictionary, list: Array) -> void:
	var own := {}
	var picks: Array = []
	for t in list:
		var c: Dictionary = by_id.get(str(t.get("pick", "")), {})
		if c.is_empty():
			continue
		picks.append(c)
		for k in c.get("own", {}):
			own[k] = float(own.get(k, 0.0)) + float(c["own"][k])
	if picks.is_empty():
		return
	for s in d.get("stats", {}):
		d["stats"][s] = _raise(float(d["stats"][s]), float(own.get("stats", 0.0)))
	if d.has("armor"):
		d["armor"] = _raise(float(d["armor"]), float(own.get("armor", 0.0)))
	if d.has("dmg"):
		d["dmg"] = [_raise(float(d["dmg"][0]), float(own.get("dmg", 0.0))), _raise(float(d["dmg"][1]), float(own.get("dmg", 0.0)))]
	d["tempers"] = picks
	d["name"] = _named(str(d["name"]), picks)


## A share more, and always at least one point more, so that small numbers feel it too.
func _raise(v: float, k: float) -> int:
	return roundi(v) if k <= 0.0 else maxi(roundi(v) + 1, roundi(v * (1.0 + k)))


## The name a piece earns: a word from its first heat, a place from its second, and a name of its own
## from the fourth. "Gravefed Thanesworn Longsword of the Gaol", then "Kinslayer, Thanesworn Longsword of the Gaol".
func _named(nm: String, picks: Array) -> String:
	if picks.size() > 1 and not nm.contains(" of "):
		nm += " " + str(ember(int(picks[1]["ember"]))["suffix"])
	if int(picks[-1]["ember"]) == 0:
		return "%s, %s" % [picks[-1]["name"], nm]
	return "%s %s" % [picks[0]["word"], nm]


## Adds up the worn pieces' changes. items.gd calls it whenever the gear or its numbers may have changed.
func refresh() -> void:
	_mods = {}
	_procs = []
	var minus := {}
	for slot in main.items.equip:
		for c in main.items.item(str(main.items.equip[slot])).get("tempers", []):
			for k in c.get("mods", {}):
				var v := float(c["mods"][k])
				# flaws are never softened by the caps
				var into: Dictionary = minus if v < 0.0 else _mods
				into[k] = float(into.get(k, 0.0)) + v
			if c.has("proc") and not _procs.has(c):
				_procs.append(c)
	for k in _mods:
		_mods[k] = minf(float(_mods[k]), float(data["caps"].get(k, INF)))
	for k in minus:
		_mods[k] = float(_mods.get(k, 0.0)) + float(minus[k])


## One bonus over the worn pieces (talents.gd mod() adds it to the talents').
func mod(key: String) -> float:
	return float(_mods.get(key, 0.0))


## The changes that do something in a fight (enchants.gd sets them off like its own).
func procs() -> Array:
	return _procs


# ---------------- embers ----------------
## The embers a creature killed in the crypt leaves: only kinds the forge can burn already.
func dropped_by(t, table: Dictionary) -> Array:
	if str(t.kind) != "mob":
		return []
	var sec := int(main.items.finds.place_of(t)[0])
	var kinds: Array = data["embers"].filter(func(e): return int(e.get("section", e["n"])) == sec)
	if kinds.is_empty() or not ember_known(int(kinds[0]["n"])):
		return []
	var dr: Dictionary = data["drops"]
	var big: bool = table.has("set_drop")
	if main.items.rng.randf() >= float(dr["big" if big else ("plain" if t.elite.is_empty() else "elite")]):
		return []
	return [[str(kinds[0]["item"]), int(dr["big_count"]) if big else 1]]


## What a spare piece breaks down into at the forge: [ember's item id, how many], or [] when it holds nothing
## or the forge can't burn its section's ember yet. Only gear from the crypt holds embers.
func scrap_of(id: String) -> Array:
	var d: Dictionary = main.items.item(id)
	if not d.has("slot"):
		return []
	var sec := int(d.get("section", record(id).get("sec", 0)))
	var kind := str(d.get("rarity", ""))
	if d.has("set"):
		kind = "masterwork" if d.get("masterwork", false) else "set"
	var n := int(data["scrap"].get(kind, 0))
	for e in data["embers"]:
		if n > 0 and int(e.get("section", e["n"])) == sec and ember_known(int(e["n"])):
			return [str(e["item"]), n]
	return []


## Breaks a piece in the bags down into embers. It is gone for good. Returns whether it was done.
func scrap(id: String) -> bool:
	var got := scrap_of(id)
	if main.items.is_locked(id):
		main.hud.error("That is locked. Ctrl-click it in your bags to unlock it.")
		return false
	if _blocked() or got.is_empty() or main.items.count(id) < 1:
		return false
	var nm := str(main.items.item(id)["name"])
	main.items.remove(id, 1)   # which leaves room for the embers
	main.items.add(got[0], got[1])
	main.enchants.item_gone(id)
	main.hud.chat("loot", "Ansgar breaks down %s. You receive: %s x%d." % [nm, main.items.item(got[0])["name"], got[1]])
	main.sfx("forge")
	main.items.dirty = true
	return true


# ---------------- the glow ----------------
## Light in a tempered weapon or shield, in the colour of its last ember and stronger with each heat.
## Returns [colour, strength], or [] for a piece that was never heated.
func glow_of(id: String) -> Array:
	var ts: Array = main.items.item(id).get("tempers", [])
	if ts.is_empty():
		return []
	return [Color(str(ts[-1]["color"])), 0.25 * ts.size()]
