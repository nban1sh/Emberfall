extends RefCounted
## Whether a boss drops a set piece, how lucky the player is, and what the Hooded Trader has to sell.
## All chances are in data/loot_odds.json. Everything here changes how often good gear turns up and
## never how strong it is.
##
## Saved with the items: misses (section -> bosses in a row that kept their piece), beaten (sections whose
## last boss has fallen) and stall (section -> the piece the trader carries, "" once it is sold).

var items
var data: Dictionary = {}
var misses: Dictionary = {}
var beaten: Array = []
var stall: Dictionary = {}


func load_data(items_ref) -> void:
	items = items_ref
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/loot_odds.json"))
	if parsed is Dictionary:
		data = parsed
	else:
		push_error("loot_odds.json missing or broken")


func reset() -> void:
	misses = {}
	beaten = []
	stall = {}


func to_save() -> Dictionary:
	return {"misses": misses, "beaten": beaten, "stall": stall}


func from_save(sv) -> void:
	reset()
	if not (sv is Dictionary):
		return
	# section numbers come back from the file as text or floats
	var m = sv.get("misses", {})
	if m is Dictionary:
		for k in m:
			misses[int(k)] = int(m[k])
	var b = sv.get("beaten", [])
	if b is Array:
		beaten = b.map(func(n): return int(n))
	var s = sv.get("stall", {})
	if s is Dictionary:
		for k in s:
			stall[int(k)] = str(s[k])


# ---------------- luck ----------------
## How lucky the player is with this creature or chest, 0 to luck_max.
func luck(e) -> float:
	var x := float(e.ex.get("luck", 0.0))
	var omens = items.main.get("omens")
	if omens != null:
		x += float(omens.luck(e))
	return clampf(x, 0.0, float(data["luck_max"]))


# ---------------- set pieces ----------------
## The chance that a boss with this set_drop gives a set piece the player misses.
func set_chance(sd: Dictionary, lk: float = 0.0) -> float:
	var s: Dictionary = data["set"]
	var c := float(s[_kind(sd)]["chance"]) + float(s["miss_step"]) * int(misses.get(int(sd["section"]), 0))
	return minf(float(s["max"]), c * (1.0 + lk))


func _kind(sd: Dictionary) -> String:
	return "last" if bool(sd.get("last", false)) else "floor"


## The set pieces a boss leaves. Remembers the misses, so call it once for each boss killed.
func boss_drop(e, sd: Dictionary) -> Array:
	if sd.is_empty():
		return []
	var sec := int(sd["section"])
	if bool(sd.get("last", false)):
		if not beaten.has(sec):
			beaten.append(sec)
		if str(stall.get(sec, "")) == "":
			stall.erase(sec)   # the trader finds something new
	var rng: RandomNumberGenerator = items.rng
	var lk := luck(e)
	var fine: Dictionary = data["masterwork"]
	var pool: Array = items.set_pool(sd)
	if pool.is_empty():
		var plain: Array = _only_plain(sd)
		if plain.is_empty() or rng.randf() >= float(fine["again"]) * (1.0 + lk):
			return []
		return [items.finds.masterwork(plain[rng.randi() % plain.size()], sec)]
	if rng.randf() >= set_chance(sd, lk):
		misses[sec] = int(misses.get(sec, 0)) + 1
		return []
	misses.erase(sec)
	var out: Array = []
	var n := 2 if rng.randf() < float(data["set"][_kind(sd)]["second"]) * (1.0 + lk) else 1
	while out.size() < n and not pool.is_empty():
		var id: String = pool.pop_at(rng.randi() % pool.size())
		out.append(items.finds.masterwork(id, sec) if rng.randf() < float(fine["chance"]) * (1.0 + lk) else id)
	return out


## The pieces of a boss's part of the set of which the player has no masterwork.
func _only_plain(sd: Dictionary) -> Array:
	var have := {}
	var kept: Array = items.stored_ids()
	for id in items.finds.made:
		var r: Dictionary = items.finds.made[id]
		if r.get("masterwork", false) and (items.owns(id) or kept.has(id)):
			have[r["base"]] = true
	return items.set_pool(sd, true).filter(func(id): return not have.has(id))


## Whether the player has beaten a section's last boss.
func passed(sec: int) -> bool:
	if beaten.has(sec):
		return true
	# characters from before beaten was kept: the stair that boss held is open
	for t in items.data["loot"]:
		var sd: Dictionary = items.data["loot"][t].get("set_drop", {})
		if bool(sd.get("last", false)) and int(sd["section"]) == sec and items.main.crypt.deep["seals"].has(str(t)):
			return true
	return false


# ---------------- the Hooded Trader ----------------
## One missing set piece for each section whose last boss the player has beaten. A piece that is sold
## leaves its place empty until that boss falls again.
func trader_goods() -> Array:
	var out: Array = []
	for t in items.data["loot"]:
		var sd: Dictionary = items.data["loot"][t].get("set_drop", {})
		if not bool(sd.get("last", false)):
			continue
		var sec := int(sd["section"])
		if not passed(sec):
			continue
		if stall.has(sec) and str(stall[sec]) == "":
			continue
		var pool: Array = items.set_pool({"section": sec})
		if pool.is_empty():
			continue
		if not str(stall.get(sec, "")) in pool:
			stall[sec] = pool[items.rng.randi() % pool.size()]
		out.append([sec, stall[sec]])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out.map(func(p): return p[1])


func trader_sold(id: String) -> void:
	for sec in stall:
		if str(stall[sec]) == id:
			stall[sec] = ""
