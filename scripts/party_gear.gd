extends RefCounted
## What each adventurer wears. A companion gets their own roll from whatever you kill while they
## are with you, puts on anything better and keeps it when they leave your party. Only pieces that
## are worth levels (crypt finds and set pieces) count, as for your own gear (items.gd
## gear_levels). Saved with your things by items.gd.

const SHARE := 0.5      # a companion is never weaker than this share of your own gear
const REACH := 60.0     # metres: how near a companion must be to get their share of a kill

var main
var worn: Dictionary = {}   # adventurer id -> {slot: item id}


func reset() -> void:
	worn = {}


func to_save() -> Dictionary:
	return worn.duplicate(true)


## Call after the rolled pieces have been read back (finds.gd from_save).
func from_save(sv, items) -> void:
	reset()
	if not (sv is Dictionary):
		return
	for who in sv:
		if not sv[who] is Dictionary:
			continue
		for slot in sv[who]:
			var id := str(sv[who][slot])
			if items.known(id):
				if not worn.has(str(who)):
					worn[str(who)] = {}
				worn[str(who)][str(slot)] = id


## Every item id a companion wears, so that the save keeps its record.
func held() -> Array:
	var out: Array = []
	for who in worn:
		out.append_array(worn[who].values())
	return out


## What their own gear is worth in character levels.
func own_levels(who: String) -> int:
	var items = main.items
	var n := 0.0
	var mine: Dictionary = worn.get(who, {})
	for slot in mine:
		var d: Dictionary = items.item(str(mine[slot]))
		n += items._worth(d) * (2 if bool(d.get("two_hand", false)) else 1)
	return roundi(n)


## The levels a companion in your party fights with: their own gear, or half of yours if that is more.
func levels(who: String) -> int:
	return maxi(own_levels(who), roundi(main.items.gear_levels() * SHARE))


## The slot of e's that item id would improve, or "" if e can't use it or wears as good already.
func upgrade_slot(e, id: String) -> String:
	var items = main.items
	var d: Dictionary = items.item(id)
	var slot := str(d.get("slot", ""))
	var c: Dictionary = items.finds.data["classes"].get(e.cls_id, {})
	if slot == "" or c.is_empty() or items._worth(d) <= 0.0 or (d.has("classes") and not e.cls_id in d["classes"]):
		return ""
	var w := str(d.get("weight", ""))
	var wears: Array = items.weights_for(e.cls_id)
	if w != "" and not wears.is_empty() and not w in wears:
		return ""
	# one of each set piece, except a weapon made to be worn as a pair
	if items.defs.has(id) and not bool(d.get("pair", false)) and id in worn.get(e.adv_id, {}).values():
		return ""
	var choices: Array = [slot]
	if slot == "ring":
		choices = ["ring1", "ring2"]
	elif slot == "mainhand":
		var kind := str(d.get("wkind", ""))
		# a tank keeps a shield up, and some classes only fight one-handed
		if not kind in c["weapons"] or (bool(d.get("two_hand", false)) and (c.get("one_hand", false) or c.get("offhand", false))):
			return ""
		if e.cls_id == "stalker":
			choices = ["mainhand", "offhand"]
	elif slot == "offhand" and not c.get("offhand", false):
		return ""
	var mine: Dictionary = worn.get(e.adv_id, {})
	var best := ""
	var low: float = items._worth(d) - 0.001
	for s in choices:
		var have: float = items._worth(items.item(str(mine[s]))) if mine.has(s) else 0.0
		if have < low:
			low = have
			best = s
	return best


## Puts id on e if it is better than what they wear there.
func offer(e, id: String) -> bool:
	var slot := upgrade_slot(e, id)
	if slot == "":
		return false
	if not worn.has(e.adv_id):
		worn[e.adv_id] = {}
	worn[e.adv_id][slot] = id
	return true


## The set pieces of a boss's set_drop that would improve what e wears.
func _set_pool(e, sd: Dictionary) -> Array:
	var items = main.items
	var out: Array = []
	for id in items.defs:
		var d: Dictionary = items.defs[id]
		var piece := str(d.get("piece", ""))
		if int(d.get("section", 0)) != int(sd["section"]) or not d.has("set") or piece == "great" \
				or (sd.has("pieces") and not piece in sd["pieces"]) or not e.cls_id in d.get("classes", []):
			continue
		if upgrade_slot(e, str(id)) != "":
			out.append(str(id))
	return out


## Each companion's own share of something killed or opened. Nothing is taken from your loot.
func on_kill(t, tb: Dictionary) -> void:
	var items = main.items
	var rng: RandomNumberGenerator = items.rng
	for e in main.party.members():
		if main.combat.dist(e, main.P) > REACH:   # the fallen still get theirs
			continue
		var picks: Array = []
		var gear: Array = tb.get("gear", [])
		if not gear.is_empty() and rng.randf() < float(tb.get("gear_chance", 0.0)):
			picks.append(str(gear[rng.randi() % gear.size()]))
		var extra: Array = tb.get("extra_gear", [])
		if not extra.is_empty():
			picks.append(str(extra[rng.randi() % extra.size()]))
		items.finds.wearer = e.cls_id
		var got: Array = items.finds.drops(t, tb, picks)
		items.finds.wearer = ""
		var sd: Dictionary = tb.get("set_drop", {})
		if not sd.is_empty():
			var pool := _set_pool(e, sd)
			if not pool.is_empty() and rng.randf() < items.odds.set_chance(sd, items.odds.luck(t)):
				got.append(pool[rng.randi() % pool.size()])
		for id in got:
			if offer(e, str(id)):
				main.hud.chat("loot", "%s puts on %s." % [e.name, str(items.item(str(id))["name"])])
				items._changed()


# ---------------- looks ----------------
## Their own look with what they have earned on top.
func look_of(e, base: Dictionary) -> Dictionary:
	var look: Dictionary = base.duplicate(true)
	var mine: Dictionary = worn.get(e.adv_id, {})
	if mine.is_empty():
		return look
	if mine.has("head"):
		look.erase("hood")
	if mine.has("chest"):
		look.erase("robe")
	var eyes = look.get("colors", {}).get("eyes")
	main.dress_in(look, mine)
	if eyes != null:
		look["colors"] = look.get("colors", {}).duplicate()
		look["colors"]["eyes"] = eyes
	if mine.has("mainhand"):
		look.erase("weapon_model")
		look.erase("weapon_length")
		var w: Dictionary = main.items.item(str(mine["mainhand"])).get("look", {})
		for k in w:
			if str(k).begins_with("weapon_"):
				look[k] = w[k]
		if str(look.get("weapon", "")) in ["staff", "bow", "dagger"]:
			look["pack"] = false
	if mine.has("mainhand") or mine.has("offhand"):
		main.fit_moves(look, mine, e.cls_id)
	return look


## Rebuilds their model when what they wear has changed since it was made.
func redress(e) -> void:
	var mine: Dictionary = worn.get(e.adv_id, {})
	if e.ex.get("dressed", {}) == mine:
		return
	e.ex["dressed"] = mine.duplicate()
	var old: Node3D = e.m["root"]
	e.m = main.models.make_human(look_of(e, e.ex["look"]))
	var root: Node3D = e.m["root"]
	main.world_root.add_child(root)
	root.transform = old.transform
	root.visible = old.visible
	e.label.reparent(root, false)
	old.queue_free()
