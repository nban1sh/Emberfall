extends RefCounted
## Found gear: rolls the pieces creatures and chests drop, so two swords of one name still differ.
## A rolled piece has its own id, "<base id>~<number>", which bags, worn slots, enchantments and saves
## use like any other item id. items.gd item() gives its full details. What is saved is only the roll
## (the record below), so a change to data/finds.json reaches gear already found.
##
## A record: base (item id), sec (crypt section, 0 outdoors), depth (0 to 2, floor within the section),
## rarity, q (0 to 1, how good within its rarity), stat (its main stat), props [[id, 0 to 1], ...] and
## relic (a relic's id). A masterwork set piece has only base, sec, props and masterwork. Fields this script doesn't know are kept, so a later system can add its own.

const SLOT_PIECE := {"mainhand": "weapon", "offhand": "shield", "ring": "ring_a"}
const STAT_CLASS := {"str": "warrior", "agi": "stalker", "int": "arcanist"}

var items
var data: Dictionary = {}
var made: Dictionary = {}        # id -> record
var next := 1                    # the number the next piece gets
var _defs: Dictionary = {}       # id -> item details worked out from the record
var _props: Dictionary = {}
var _relics: Dictionary = {}
var _sets: Dictionary = {}       # "section class piece" -> the set piece the numbers are measured by, as written in items.json
var wearer := ""   # the class of the companion being rolled for (party_gear.gd), else ""


func load_data(items_ref) -> void:
	items = items_ref
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/finds.json"))
	if parsed is Dictionary:
		data = parsed
	else:
		push_error("finds.json missing or broken")
	for p in data.get("props", []):
		_props[str(p["id"])] = p
	for r in data.get("relics", []):
		_relics[str(r["id"])] = r
	for id in items.defs:
		var d: Dictionary = items.defs[id]
		if d.has("specs") and not "" in d["specs"]:
			continue   # a specialization's own version
		for c in d.get("classes", []):
			_sets["%d %s %s" % [int(d["section"]), c, d["piece"]]] = d.duplicate(true)
	for id in items.defs:
		if items.defs[id].has("set"):
			_sharpen(items.defs[id])


## Lifts a set piece above the numbers in items.json by its section's set_edge. Found gear goes on being
## measured by the numbers as written, so a better set never makes ordinary drops better too.
func _sharpen(d: Dictionary) -> void:
	var edges: Array = data.get("set_edge", [])
	var sec := int(d["section"])
	if sec < 1 or sec > edges.size():
		return
	var k := 1.0 + float(edges[sec - 1])
	for s in d["stats"]:
		d["stats"][s] = roundi(float(d["stats"][s]) * k)
	if d.has("armor"):
		d["armor"] = roundi(float(d["armor"]) * k)
	if d.has("dmg"):
		d["dmg"] = [roundi(float(d["dmg"][0]) * k), roundi(float(d["dmg"][1]) * k)]


func reset() -> void:
	made = {}
	_defs = {}
	next = 1


# ---------------- saves ----------------
## The records of the pieces in held (a list of item ids).
func to_save(held: Array) -> Dictionary:
	var out := {}
	for id in held:
		if made.has(id):
			out[id] = made[id]
	return out


## Reads the records back. A piece whose base item is gone from the game is left out.
func from_save(sv, n: int) -> void:
	reset()
	next = maxi(1, n)
	if not (sv is Dictionary):
		return
	for id in sv:
		var r = sv[id]
		if r is Dictionary and items.defs.has(str(r.get("base", ""))):
			made[str(id)] = r
			next = maxi(next, int(str(id).get_slice("~", 1)) + 1)


# ---------------- a piece's details ----------------
## Call after changing a record, so its details are worked out again.
func changed(id: String) -> void:
	_defs.erase(id)


func item(id: String) -> Dictionary:
	if not _defs.has(id):
		_defs[id] = _work_out(made[id])
	return _defs[id]


func _set_piece(sec: int, stat: String, piece: String) -> Dictionary:
	var d: Dictionary = _sets.get("%d %s %s" % [sec, STAT_CLASS[stat], piece], {})
	return d if not d.is_empty() else _sets["%d warrior %s" % [sec, piece]]


static func _main_of(d: Dictionary) -> float:
	for k in d.get("stats", {}):
		if k != "sta":
			return float(d["stats"][k])
	return 0.0


static func _dps(d: Dictionary) -> float:
	return (float(d["dmg"][0]) + float(d["dmg"][1])) / 2.0 / float(d["speed"])


func _work_out(r: Dictionary) -> Dictionary:
	var base: Dictionary = items.defs[r["base"]]
	var d: Dictionary = base.duplicate(true)
	var grade: Dictionary = data["grades"].get(str(r.get("rarity", "")), {})
	var sec := int(r.get("sec", 0))
	var stat := str(r.get("stat", "str"))
	var q := float(r.get("q", 0.5))
	d["base"] = r["base"]
	d["rarity"] = str(r.get("rarity", base["rarity"]))
	if not grade.is_empty():
		if sec > 0:
			_crypt_stats(d, sec, stat, grade, q, int(r.get("depth", 0)), int(r.get("shelf", 0)))
		else:
			_outdoor_stats(d, stat, q)
	_bonuses(d, r)
	if r.get("masterwork", false):
		d["masterwork"] = true
	if r.has("temper") and items.main.get("tempering") != null:
		items.main.tempering.apply(d, r["temper"])
	return d


## Stats between the last section's set piece and this section's. shelf is the level Hilde made the piece
## for (smith_shelf.gd), 0 for anything found. Hers are measured by the sets as they are worn, with their
## set_edge, so that what she sells can beat the last boss's piece; found gear by the sets as written.
func _crypt_stats(d: Dictionary, sec: int, stat: String, grade: Dictionary, q: float, depth: int, shelf: int = 0) -> void:
	var slot := str(d["slot"])
	var piece := str(SLOT_PIECE.get(slot, slot))
	if bool(d.get("two_hand", false)) and stat != "int":
		piece = "great"
	var now := _set_piece(sec, stat, piece)
	var last := _set_piece(sec - 1, stat, piece) if sec > 1 else {}
	# heavy armour with Intellect (a Reckoning Cleric's) still has the armor of the Warrior's set
	var heavy := str(d.get("weight", "")) == "heavy" and stat != "str"
	var arm_now := _set_piece(sec, "str", piece) if heavy else now
	var arm_last := (_set_piece(sec - 1, "str", piece) if sec > 1 else {}) if heavy else last
	var low := float(data["first_section_floor"])
	# a storied piece (Morcant's own sword) is better than its rarity, or the smith's plain steel would beat it
	var span: Array = data["storied_step"] if d.has("flavor") else grade["step"]
	var step := lerpf(float(span[0]), float(span[1]), q) + float(data["depth_step"]) * depth
	var was := 1.0
	var edge := 1.0
	if shelf > 0:
		step = items.shelf.step(shelf, str(d["rarity"]), q)
		if sec > 1:   # the first section has no set before it: Morcant's own sword has to beat her steel
			was += float(data["set_edge"][sec - 2])
			edge += float(data["set_edge"][sec - 1])
	var mix := func(a: float, b: float) -> float: return lerpf(b * low if last.is_empty() else a * was, b * edge, step)
	d["stats"] = {stat: maxi(1, roundi(mix.call(_main_of(last), _main_of(now)))),
		"sta": maxi(1, roundi(mix.call(float(last.get("stats", {}).get("sta", 0)), float(now["stats"]["sta"]))))}
	d.erase("power")
	d.erase("health")
	if d.has("dmg"):
		var avg: float = mix.call(0.0 if last.is_empty() else _dps(last), _dps(now)) * float(d["speed"])
		d["dmg"] = [roundi(avg * 0.8), roundi(avg * 1.2)]
	if arm_now.has("armor"):
		d["armor"] = maxi(1, roundi(mix.call(float(arm_last.get("armor", 0)), float(arm_now["armor"]))))
	d["level"] = int(now["level"])
	d["price"] = roundi(float(now["price"]) * float(grade["price"]))
	if shelf > 0:
		d["level"] = shelf
		d["price"] = items.shelf.list_price(shelf, d, str(d["rarity"]))
	d["worth"] = sec - 1 + step   # in sets, as "section" counts a set piece


## Outside the crypt a piece keeps its base item's stats, give or take.
func _outdoor_stats(d: Dictionary, stat: String, q: float) -> void:
	var k := lerpf(0.9, 1.2, q)
	var st := {}
	for s in d["stats"]:
		st[s if s == "sta" else stat] = maxi(1, roundi(float(d["stats"][s]) * k))
	if not st.has(stat):   # rings, cloaks and the like take the stat of whoever they suit
		st[stat] = maxi(1, roundi((float(d.get("tier", 1)) + 1.0) * k))
	d["stats"] = st
	for key in ["armor", "power", "health"]:
		if d.has(key):
			d[key] = maxi(1, roundi(float(d[key]) * k))
	if d.has("dmg"):
		d["dmg"] = [maxi(1, roundi(float(d["dmg"][0]) * k)), maxi(2, roundi(float(d["dmg"][1]) * k))]
	d["worth"] = 0.0


func _bonuses(d: Dictionary, r: Dictionary) -> void:
	var mods := {}
	var lines: Array = []
	var words: Array = []
	for p in r.get("props", []):
		var def: Dictionary = _props.get(str(p[0]), {})
		if def.is_empty():
			continue
		var v := roundi(lerpf(float(def["range"][0]), float(def["range"][1]), float(p[1])))
		mods[def["key"]] = float(mods.get(def["key"], 0.0)) + (float(v) if def.get("flat", false) else v / 100.0)
		lines.append(str(def["text"]) % v)
		words.append(def)
	d["mods"] = mods
	d["mod_lines"] = lines
	var rel: Dictionary = _relics.get(str(r.get("relic", "")), {})
	if not rel.is_empty():
		d["kind_name"] = str(d["name"])
		d["name"] = str(rel["name"])
		d["relic"] = rel.merged({"id": "relic_" + str(rel["id"]), "color": str(items.data["rarity"]["relic"]["color"])}, true)
	elif not d.has("flavor") and not words.is_empty():   # a storied piece keeps its own name
		d["name"] = "%s %s" % [words[0]["prefix"], d["name"]]
		if words.size() > 1:
			d["name"] += " " + str(words[1]["suffix"])


## A bonus's tooltip words by its key, for comparing two pieces.
func mod_text(key: String, v: float) -> String:
	for id in _props:
		var p: Dictionary = _props[id]
		if p["key"] == key:
			return str(p["text"]) % (roundi(v) if p.get("flat", false) else roundi(v * 100.0))
	return ""


# ---------------- rolling ----------------
## Where a creature or chest stands: [crypt section, floor within it], or [0, 0] outdoors.
func place_of(e) -> Array:
	var wd = items.main.wd
	if not wd.has_crypt() or not wd.in_crypt(e.x, e.z):
		return [0, 0]
	var n: int = wd.crypt_level(e.x / wd.C - wd.CT0)
	return [(n - 1) / 3 + 1, (n - 1) % 3] if n > 0 else [0, 0]


## Rolls one piece of gear and returns its id. at is place_of(); want is a loot table's "varied"
## (min_rarity, relic), with luck (loot_odds.gd) for the odds of a better rarity. base_id is the item to make, or "" to pick one that suits the player's class.
func roll(at: Array, want: Dictionary = {}, base_id: String = "") -> String:
	var rng: RandomNumberGenerator = items.rng
	var sec := int(at[0])
	var who := wearer if wearer != "" else str(items.main.p_class)
	var least := str(want.get("min_rarity", "uncommon"))
	if sec == 0:
		# outdoors a piece is as rare as its base item, or as the table asks
		var own := str(items.defs[base_id]["rarity"]) if base_id != "" else least
		if _rank(own) > _rank(least):
			least = own
	var rarity := _roll_rarity(least, sec, float(want.get("relic", -1.0)), float(want.get("luck", 0.0)))
	if rarity == "relic" and base_id != "" and items.defs[base_id].has("flavor"):
		rarity = "epic"   # a storied piece has a name of its own already
	if base_id == "":
		if wearer == "" and _rank(least) == 0 and rarity != "relic" and rng.randf() > float(data["suited"]):
			var others: Array = data["classes"].keys().filter(func(c): return not data["classes"][c].get("retired", false))
			who = others[rng.randi() % others.size()]
		base_id = pick_base(who, rarity, _woods_tier(int(want.get("lv", 0))) if sec == 0 else 4)
	var base: Dictionary = items.defs[base_id]
	var slot := str(base["slot"])
	var rec := {"base": base_id, "sec": sec, "depth": int(at[1]), "rarity": rarity, "q": snappedf(rng.randf(), 0.01),
		"stat": _stat_for(base, who), "props": []}
	if sec == 0 and _rank(rarity) >= 1:
		rec["q"] = snappedf(0.5 + rec["q"] / 2.0, 0.01)   # a good find in the woods is good for its level
	if rarity == "relic":
		var pool: Array = data["relics"].filter(func(r): return r["slot"] == slot)
		rec["relic"] = str(pool[rng.randi() % pool.size()]["id"])
	rec["props"] = _some_props(slot, rec["stat"], who, int(data["grades"][rarity]["props"]))
	return add_record(rec)


## n different bonuses that fit a slot, a main stat and a class.
func _some_props(slot: String, stat: String, who: String, n: int) -> Array:
	var rng: RandomNumberGenerator = items.rng
	var out: Array = []
	var ps: Array = data["props"].filter(func(p): return slot in p["slots"] and stat in p.get("stats", [stat]) \
		and who in p.get("classes", [who]))
	for i in mini(n, ps.size()):
		out.append([str(ps.pop_at(rng.randi() % ps.size())["id"]), snappedf(rng.randf(), 0.01)])
	return out


## A set piece with one bonus of its own. Its stats are the plain piece's. Returns its id.
func masterwork(base_id: String, sec: int) -> String:
	var who := str(items.main.p_class)
	return add_record({"base": base_id, "sec": sec, "masterwork": true,
		"props": _some_props(str(items.defs[base_id]["slot"]), str(data["classes"][who]["stat"]), who, 1)})


## Gives a record an id of its own.
func add_record(rec: Dictionary) -> String:
	var id := "%s~%d" % [rec["base"], next]
	next += 1
	made[id] = rec
	return id


func _rank(rarity: String) -> int:
	return maxi(0, data["rarities"].find(rarity))


func _roll_rarity(least: String, sec: int, relic: float, luck: float) -> String:
	var rng: RandomNumberGenerator = items.rng
	var grades: Dictionary = data["grades"]
	if relic < 0.0:
		relic = float(grades["relic"]["chance"]) if sec > 0 else float(data["outdoor_relic"])
	if least == "relic" or rng.randf() < relic * (1.0 + luck):
		return "relic"
	if sec == 0:
		return least
	var open: Array = data["rarities"].slice(_rank(least), 3)
	var lift := {"rare": 1.0 + luck / 2.0, "epic": 1.0 + luck}
	var chance := func(g: String) -> float: return float(grades[g]["chance"]) * float(lift.get(g, 1.0))
	var sum := 0.0
	for g in open:
		sum += chance.call(g)
	var x := rng.randf() * sum
	for g in open:
		x -= chance.call(g)
		if x < 0.0:
			return g
	return open[-1]


## The main stat a piece gets: the class's own where the class can use it, else what the base has.
func _stat_for(base: Dictionary, who: String) -> String:
	var c: Dictionary = data["classes"][who]
	var own := ""
	for k in base["stats"]:
		if k != "sta":
			own = k
	if own == "" or (base["slot"] == "mainhand" and str(base.get("wkind", "")) in c["weapons"]) \
			or str(base.get("weight", "")) in _extra_weights(who):
		return str(c["stat"])   # a Reckoning Cleric's heavy armour carries Intellect
	return own


## A base item for a class: the slot first, so rings turn up as often as the many swords, then a
## base in it, more often one whose own tier goes with the rarity.
func pick_base(who: String, rarity: String, most: int = 4) -> String:
	var rng: RandomNumberGenerator = items.rng
	var c: Dictionary = data["classes"][who]
	var great: bool = wearer == "" and who == str(items.main.p_class) and items.main.talents.wants_two_hand()
	var slots: Dictionary = data["slots"].duplicate()
	if not c.get("offhand", false) or great:
		slots.erase("offhand")
	var sum := 0.0
	for s in slots:
		sum += float(slots[s])
	var x := rng.randf() * sum
	var slot := "ring"
	for s in slots:
		x -= float(slots[s])
		if x < 0.0:
			slot = s
			break
	var tier := mini(most, 2 + _rank(rarity))
	var wears: Array = items.weights_for(who, _spec_of(who))
	var extra := _extra_weights(who)
	var pool: Array = []
	for id in items.defs:
		if not suits(items.defs[id], slot, c, wears, extra):
			continue
		if slot == "mainhand" and great and not items.defs[id].get("two_hand", false):
			continue
		if int(items.defs[id]["tier"]) > most:
			continue
		for i in (4 if int(items.defs[id]["tier"]) == tier else 1):
			pool.append(id)
	return pool[rng.randi() % pool.size()]


## The best item tier (items.json "tier") something of this level can leave in the woods. Without a
## limit a level 2 wolf could drop a weapon stronger than the first crypt section's set.
func _woods_tier(lv: int) -> int:
	var out := 2
	for step in data["woods_tiers"]:
		if lv >= int(step[0]):
			out = int(step[1])
	return out


## Whether an ordinary item (no set piece, storied piece or starting gear) is one the class could
## find in this slot. wears: the armour weights it can wear (items.gd weights_for; empty is any);
## extra: those its specialization adds, found whatever their stat (it is rolled to the class's own).
func suits(d: Dictionary, slot: String, c: Dictionary, wears: Array = [], extra: Array = []) -> bool:
	if str(d.get("slot", "")) != slot or d.has("set") or d.has("flavor") or int(d.get("tier", 1)) < 2:
		return false
	if slot == "mainhand":
		return str(d["wkind"]) in c["weapons"] and not (c.get("one_hand", false) and d.get("two_hand", false))
	var w := str(d.get("weight", ""))
	if w != "" and not wears.is_empty() and not w in wears:
		return false
	return d["stats"].has(c["stat"]) or d["stats"].size() == 1 or (w != "" and w in extra)


## The player's specialization when who is the player's class, else "".
func _spec_of(who: String) -> String:
	return str(items.main.talents.spec) if wearer == "" and who == str(items.main.p_class) and items.main.talents != null else ""


## The armour weights who's specialization adds to its class's own (a Reckoning Cleric's heavy).
func _extra_weights(who: String) -> Array:
	var own: Array = items.weights_for(who)
	return items.weights_for(who, _spec_of(who)).filter(func(w): return not w in own)


# ---------------- what drops ----------------
## The rolled gear of something killed or opened. picks are the base items its loot table came up
## with; in the crypt all but the storied ones are swapped for something that suits the player.
func drops(e, table: Dictionary, picks: Array) -> Array:
	var at := place_of(e)
	var lk := {"luck": items.odds.luck(e), "lv": e.lv}
	var want: Dictionary = table.get("varied", {}).merged(lk)
	var out: Array = []
	for id in picks:
		var d: Dictionary = items.defs[id]
		if not d.has("slot") or (int(at[0]) == 0 and str(d["rarity"]) == "common"):
			out.append(id)
		else:
			out.append(roll(at, want, id if int(at[0]) == 0 or d.has("flavor") else ""))
	for i in int(want.get("count", 0)):
		out.append(roll(at, want))
	# an elite creature (its powers are listed in e.elite) often carries a better piece, more so the more it has
	var powers = e.get("elite")
	if powers is Array and not powers.is_empty():
		var gift: Dictionary = data["elite"][mini(powers.size(), 2)].merged(lk)
		if items.rng.randf() < float(gift["chance"]):
			out.append(roll(at, gift))
	return out
