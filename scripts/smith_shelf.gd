extends RefCounted
## Hilde's shelf: a few pieces rolled for the player's class and level. It changes after every trip into the
## crypt (enough creatures slain there since she last set it out) and whenever the player's level does.
## Better steel than a section's waits until its last boss is beaten (level()).
## The numbers are the "shelf" part of her entry in data/items.json ("_shelf_note" there explains them).
##
## Before from_level it is a handful of the plain goods in her list. After that each piece is a rolled record
## like a found one (finds.gd), marked "shelf": the level it was made for. finds.gd asks step() and section()
## how strong that is, so a piece keeps its strength whatever happens to the shelf.
##
## Saved with the items: ids (what is out), lv (the level it was made for) and slain.

var items
var ids: Array = []
var lv := 0
var slain := 0


func setup(items_ref) -> void:
	items = items_ref


func conf() -> Dictionary:
	return items.data["vendors"]["hilde"]["shelf"]


func reset() -> void:
	ids = []
	lv = 0
	slain = 0


func to_save() -> Dictionary:
	return {"ids": ids, "lv": lv, "slain": slain}


## Call after the rolled pieces are read back (finds.from_save).
func from_save(sv) -> void:
	reset()
	if not (sv is Dictionary):
		return
	lv = int(sv.get("lv", 0))
	slain = int(sv.get("slain", 0))
	var l = sv.get("ids", [])
	if l is Array:
		ids = l.map(func(id): return str(id)).filter(func(id): return items.known(id))


# ---------------- strength ----------------
## The crypt section whose sets a piece of this level is measured by.
func section(at: int) -> int:
	var ends: Array = conf()["section_ends"]
	for i in ends.size():
		if at <= int(ends[i]):
			return i + 1
	return ends.size()


## How far a shelf piece lies between the last section's set piece (0) and this section's (1), both as worn.
func step(at: int, rarity: String, q: float) -> float:
	var c := conf()
	var ends: Array = c["section_ends"]
	var sec := section(at)
	var from := int(ends[sec - 2]) + 1 if sec > 1 else int(c["from_level"])
	var f := clampf(float(at - from) / maxf(1.0, float(int(ends[sec - 1]) - from)), 0.0, 1.0)
	var span: Array = c["step_first"] if sec == 1 else c["step"]
	return lerpf(float(span[0]), float(span[1]), f) + float(c["rarity"][rarity]["step"]) + float(c["roll"]) * q


## What Hilde asks for a piece, in silver, before it is split into its price and her mark-up.
func _asks(at: int, slot: String, two_hand: bool, rarity: String) -> float:
	var c := conf()
	var pts: Array = c["price"]
	var p := float(pts[-1][1])
	for i in range(1, pts.size()):
		if at <= int(pts[i][0]):
			p = remap(maxf(at, float(pts[i - 1][0])), float(pts[i - 1][0]), float(pts[i][0]), float(pts[i - 1][1]), float(pts[i][1]))
			break
	return p * float(c["slot_price"]["two_hand" if two_hand else slot]) * float(c["rarity"][rarity]["price"])


## The list price that comes to what she asks once her mark-up for the rarity is on (items.gd price).
func list_price(at: int, d: Dictionary, rarity: String) -> int:
	var up := float(items.data["vendors"]["hilde"]["tiers"][rarity]["price"])
	return maxi(1, roundi(_asks(at, str(d["slot"]), bool(d.get("two_hand", false)), rarity) / up))


# ---------------- what is out ----------------
## A creature died in the crypt.
func killed() -> void:
	slain += 1


## The level she works at: the player's, but no further than the first crypt section whose last boss still
## stands, so her steel never takes the place of that boss's own.
func level() -> int:
	var now: int = items.main.P.lv if items.main.P != null else 1
	var ends: Array = conf()["section_ends"]
	for i in ends.size():
		if not items.odds.passed(i + 1):
			return mini(now, int(ends[i]))
	return mini(now, int(ends[-1]))


## What Hilde has out now, set out anew when it is time.
func goods() -> Array:
	var now := level()
	if lv != now or slain >= int(conf()["trip_kills"]):
		_restock(now)
	return ids.duplicate()


func sold(id: String) -> void:
	ids.erase(id)


func _restock(now: int) -> void:
	for id in ids:   # a sold piece has left ids, so what is still here is nobody's
		items.finds.made.erase(id)
		items.finds.changed(id)
	lv = now
	slain = 0
	ids = _plain(now) if now < int(conf()["from_level"]) else _rolled(now)
	items.dirty = true


func _shuffled(a: Array) -> Array:
	var out := a.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j: int = items.rng.randi() % (i + 1)
		var t = out[i]
		out[i] = out[j]
		out[j] = t
	return out


## Plain goods from her list for a new character, the finest she trusts them with first.
func _plain(now: int) -> Array:
	var v: Dictionary = items.data["vendors"]["hilde"]
	var fit: Array = items.for_class(v["goods"]).filter(func(id): return now >= items.tier_level(v, str(id)) and items.can_equip(str(id)) == "" and items.ui._suits(str(id)))
	fit = _shuffled(fit)
	var out: Array = []
	for weapons in [true, false]:
		var part: Array = fit.filter(func(id): return (str(items.item(id)["slot"]) == "mainhand") == weapons)
		var fine: Array = part.filter(func(id): return str(items.item(id)["rarity"]) != "common")
		part = fine + part.filter(func(id): return not id in fine)
		out.append_array(part.slice(0, int(conf()["weapons" if weapons else "others"])))
	return out


func _rolled(now: int) -> Array:
	var c := conf()
	var fi = items.finds
	var who := str(items.main.p_class)
	var cls: Dictionary = fi.data["classes"][who]
	var great: bool = items.main.talents.wants_two_hand()
	var sec := section(now)
	var plain: Array = items.data["vendors"]["hilde"]["goods"]
	var tiers: Array = c["tiers"][sec - 1].map(func(t): return int(t))
	var arms: Array = plain.filter(func(id): return fi.suits(items.defs[id], "mainhand", cls) \
		and int(items.defs[id]["tier"]) in tiers and (not great or items.defs[id].get("two_hand", false)))
	var out: Array = []
	var bag: Array = []
	for i in int(c["weapons"]):
		if bag.is_empty():   # a class with few kinds of weapon sees some twice
			bag = _shuffled(arms)
		out.append(_roll(now, str(bag.pop_back()), who))
	# the rest: a shield for those who carry one, and armour for different slots
	var left := int(c["others"])
	if cls.get("offhand", false) and not great:
		var shields: Array = plain.filter(func(id): return fi.suits(items.defs[id], "offhand", cls) and int(items.defs[id]["tier"]) in tiers)
		out.append(_roll(now, str(shields[items.rng.randi() % shields.size()]), who))
		left -= 1
	var weights: Array = items.wearable_weights()
	for slot in _shuffled(c["armor_slots"]).slice(0, left):
		out.append(_roll(now, "smith%d_%s_%s" % [sec, weights[items.rng.randi() % weights.size()], slot], who))
	return out


func _roll(now: int, base_id: String, who: String) -> String:
	var fi = items.finds
	var odds: Dictionary = conf()["rarity"]
	var x: float = items.rng.randf()
	var rarity := "uncommon"
	for r in ["epic", "rare"]:
		x -= float(odds[r]["chance"])
		if x < 0.0:
			rarity = r
			break
	var sec := section(now)
	if rarity == "epic" and sec == 1:
		rarity = "rare"   # the first section's bosses are to be the first to give anything grand
	var base: Dictionary = items.defs[base_id]
	var stat: String = fi._stat_for(base, who)
	return fi.add_record({"base": base_id, "sec": sec, "depth": 0, "shelf": now, "rarity": rarity,
		"q": snappedf(items.rng.randf(), 0.01), "stat": stat,
		"props": fi._some_props(str(base["slot"]), stat, who, int(fi.data["grades"][rarity]["props"]))})
