extends SceneTree
## Smithy and coin check: Hilde's crypt armour (smith<section>_<weight>_<slot> in items.json, made by
## art-src/economy/smith_stock.py) and what one full first trip through the crypt pays.
## For every class and crypt section she has a piece for each armour slot the class can wear; it beats
## the best piece that section can drop (an epic at its best, on the section's deepest floor) and stays
## under the section's set piece; it comes out two levels before it can be worn and not before. The coin
## of a full first trip (kills, chests, hidden rooms, quests, junk and found gear sold) is worked out
## from the data the way the game pays it, and has to stay near the plan, with her pieces priced so a
## section's takings buy two or three of the next section's.
## Prints [smith] lines; exit code 1 if something fails.
## Run with: godot --headless --path . --script res://tests/smith_stock_check.gd
const SLOTS := ["head", "back", "chest", "wrists", "hands", "legs", "feet"]
const CLASSES := {"warrior": "heavy", "stalker": "medium", "arcanist": "light", "cleric": "light"}
const OUTDOORS := ["goblin", "wolf", "boar", "alpha"]
## What a full first trip through each section should pay, in gold: [least, most].
const SECTION_GOLD := {1: [4, 12], 2: [8, 20], 3: [12, 30], 4: [20, 45], 5: [25, 60]}
const WOODS_GOLD := 4.0   # what a character brings out of the woods (tests/economy_check.gd)
var main
var it
var fi
var cb
var f := 0
var fails := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[smith] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		it = main.items
		fi = it.finds
		cb = main.combat
		_stock()
		var gold := _trip_gold()
		_prices(gold)
		print("[smith] ", "PASS" if fails == 0 else "%d FAILED" % fails)
		quit(1 if fails > 0 else 0)
	return false


func _smith_id(sec: int, weight: String, slot: String) -> String:
	return "smith%d_%s_%s" % [sec, weight, slot]


## The best a dropped piece of this slot can be in a section: an epic at the top of its roll on the
## section's deepest floor. Relics can go past it; they are one drop in two hundred.
func _best_drop(sec: int, stat: String, base: String) -> Dictionary:
	return fi._work_out({"base": base, "sec": sec, "depth": 2, "rarity": "epic", "q": 1.0, "stat": stat, "props": []})


func _stock() -> void:
	var hilde: Dictionary = it.data["vendors"]["hilde"]
	for cls in CLASSES:
		var weight: String = CLASSES[cls]
		var stat := str(fi.data["classes"][cls]["stat"])
		main.p_class = cls
		cb.set_class(cls)
		for sec in range(1, 6):
			for slot in SLOTS:
				var id := _smith_id(sec, weight, slot)
				_ok(it.known(id), "Hilde has no %s" % id)
				if not it.known(id):
					continue
				var d: Dictionary = it.item(id)
				var lv := int(d["level"])
				cb.init_player(main.P, lv, 0)
				_ok(id in it.vendor_goods(hilde), "%s is for sale at level %d" % [id, lv])
				_ok(it.can_equip(id) == "", "a level %d %s can wear %s (%s)" % [lv, cls, id, it.can_equip(id)])
				cb.init_player(main.P, int(d["shop_from"]) - 1, 0)
				_ok(not id in it.vendor_goods(hilde), "%s is not out yet a level before its shop_from" % id)
				var set_d: Dictionary = fi._set_piece(sec, stat, slot)
				var mine := float(d["stats"].get(stat, 0))
				_ok(mine < fi._main_of(set_d), "%s stays under the set piece (%d vs %d)" % [id, mine, fi._main_of(set_d)])
				_ok(int(d.get("armor", 0)) <= int(set_d.get("armor", 0)), "%s has no more armour than the set piece" % id)
				# the drop it is measured against: a base the class finds in that slot
				var base := ""
				for b in it.defs:
					if fi.suits(it.defs[b], slot, fi.data["classes"][cls], it.weights_for(cls)):
						base = str(b)
						break
				if base == "":
					continue
				var drop := _best_drop(sec, stat, base)
				_ok(mine >= float(drop["stats"].get(stat, 0)), "%s beats the best %s drop of section %d (%d vs %d)" % [id, slot, sec, mine, int(drop["stats"].get(stat, 0))])
				_ok(int(d["stats"].get("sta", 0)) >= int(drop["stats"].get("sta", 0)), "%s has the Stamina of the best drop" % id)
				if drop.has("armor") and d.has("armor"):
					_ok(int(d["armor"]) >= int(drop["armor"]), "%s has the armour of the best drop (%d vs %d)" % [id, int(d["armor"]), int(drop["armor"])])
	main.p_class = "warrior"
	cb.set_class("warrior")
	cb.init_player(main.P, 1, 0)


func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


## What one full first trip through each section pays, worked out from the data the way the game pays
## it (items.gd on_kill, crypt.gd chests): coin from every creature (elites at their multiple), boss,
## chest and hidden room, the section's quests, and the worth of its junk and found gear at a vendor.
func _trip_gold() -> Dictionary:
	var cr: Dictionary = _json("res://data/barrow.json")
	var loot: Dictionary = it.data["loot"]
	var ech := float(main.elites.data["chance"]["crypt"])
	var emult := float(main.elites.data["money_mult"])
	var floors := {}
	for li in cr["level_info"]:
		floors[int(li["n"])] = li
	# the average list price of a section's set pieces, which found gear is priced from
	var set_price := {}
	var set_n := {}
	for id in it.defs:
		var d: Dictionary = it.defs[id]
		if d.has("set") and d.has("section"):
			var s := int(d["section"])
			set_price[s] = float(set_price.get(s, 0.0)) + float(d["price"])
			set_n[s] = int(set_n.get(s, 0)) + 1
	var grades: Dictionary = fi.data["grades"]
	var any_grade := 0.0
	var good := 0.0
	var good_n := 0.0
	for r in grades:
		any_grade += float(grades[r]["chance"]) * float(grades[r]["price"])
		if r != "uncommon":
			good += float(grades[r]["chance"]) * float(grades[r]["price"])
			good_n += float(grades[r]["chance"])
	var good_grade := good / good_n
	var sf := float(it.data.get("sell_fraction", 0.25))
	var gold := {}
	for s in range(1, 6):
		gold[s] = 0.0
	var floor_of := func(x: float) -> int:
		for n in floors:
			if x >= float(floors[n]["x"]) and x < float(floors[n]["x"]) + float(floors[n]["w"]):
				return n
		return 0
	var take := func(table: String, lv: float, n: int, may_be_elite: bool) -> void:
		var tb: Dictionary = loot.get(table, {})
		if tb.is_empty() or n == 0:
			return
		var s: int = int(floors[n]["section"])
		var m: float = float(tb["money"][0]) + float(tb["money"][1]) * cb.power(lv)
		if may_be_elite and float(tb.get("gear_chance", 0.0)) < 1.0:
			m *= (1.0 - ech) + ech * emult
		for j in tb.get("junk", []):
			m += float(j[1]) * it.sell_price(str(j[0]))
		var vr: Dictionary = tb.get("varied", {})
		var pieces: float = float(tb.get("gear_chance", 0.0)) * (good_grade if vr.has("min_rarity") else any_grade) + float(vr.get("count", 0)) * good_grade
		m += pieces * float(set_price[s]) / float(set_n[s]) * sf
		gold[s] += m
	for t in cr["spawns"]:
		for p in cr["spawns"][t]:
			take.call(str(t), (float(p[2]) + float(p[3])) * 0.5, floor_of.call(float(p[0])), true)
	for e in cr["events"]:
		for p in e.get("spawn", []):
			var n: int = floor_of.call(float(p[1]))
			take.call(str(p[0]), (float(floors[n]["mob_levels"][0]) + float(floors[n]["mob_levels"][1])) * 0.5, n, true)
	for c in cr["chests"]:
		var n: int = floor_of.call(float(c["at"][0]))
		take.call(str(c["table"]), float(floors[n]["mob_levels"][1]), n, false)
	for x in _json("res://data/secrets.json")["secrets"]:
		var n := int(x["level"])
		take.call(str(x["table"]), float(floors[n]["mob_levels"][1]), n, false)
	for q in main.qs.list:
		var s := int(q.get("section", 1 if int(q.get("level", 0)) >= 4 else 0))
		if s > 0:
			gold[s] += float(q.get("money", 0))
	var total := 0.0
	for s in range(1, 6):
		gold[s] /= 100.0
		total += gold[s]
		print("[smith] a full first trip through section %d pays about %.1f gold" % [s, gold[s]])
		_ok(gold[s] >= SECTION_GOLD[s][0] and gold[s] <= SECTION_GOLD[s][1], "section %d pays %.1f gold, not %s" % [s, gold[s], SECTION_GOLD[s]])
	print("[smith] the whole crypt pays about %.0f gold" % total)
	_ok(total >= 70.0 and total <= 170.0, "the whole crypt pays %.0f gold" % total)
	return gold


func _prices(gold: Dictionary) -> void:
	var hilde: Dictionary = it.data["vendors"]["hilde"]
	it.vendor_id = "hilde"
	var last := 0.0
	for sec in range(1, 6):
		var sum := 0.0
		for slot in SLOTS:
			sum += it.price(_smith_id(sec, "heavy", slot))
		var avg := sum / SLOTS.size() / 100.0
		var before: float = WOODS_GOLD if sec == 1 else float(gold[sec - 1])
		print("[smith] section %d: a piece costs about %.1f gold, a full set %.1f; the trip before pays %.1f" % [sec, avg, sum / 100.0, before])
		_ok(avg > last, "section %d's pieces cost more than section %d's" % [sec, sec - 1])
		_ok(before / avg >= 2.0 and before / avg <= 6.0, "the trip before section %d buys %.1f of its pieces (2 to 6)" % [sec, before / avg])
		for w in ["medium", "light"]:
			_ok(it.price(_smith_id(sec, w, "chest")) == it.price(_smith_id(sec, "heavy", "chest")), "every weight costs the same in section %d" % sec)
		last = avg
	it.vendor_id = ""
	_ok(float(hilde["tiers"]["rare"]["price"]) >= 3.0, "Hilde marks rare gear up at least threefold")
