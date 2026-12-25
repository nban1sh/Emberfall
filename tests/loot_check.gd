extends SceneTree
## Loot check: set pieces are a chance that bad luck raises, luck helps but never makes anything certain or
## stronger, masterworks count as their set, the Hooded Trader is no way round the crypt, spare pieces break
## down into embers, and saves keep it all. Then it plays many trips through each crypt section with the
## real loot code and prints what they bring, and fights with the best gear of one section against the next
## section's set and against ordinary gear from two sections on. Prints [loot] lines; exit code 1 if something fails.
## "-- only=rules", "only=trips" or "only=<class>" (its fights) runs one part, so they can run side by side.
const CLASSES := ["warrior", "arcanist", "stalker", "cleric"]
const PEOPLE := 300        # characters played for the set pieces
const TRIPS := 12          # trips a section for the other finds
var main
var it
var od
var cb
var f := 0
var fails := 0
var only := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.trim_prefix("only=")
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[loot] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		it = main.items
		od = it.odds
		cb = main.combat
		it.rng.seed = 4711
		if only in ["", "rules"]:
			_data()
			_worth_having()
			_chances()
			_masterworks()
			_trader()
			_both_sets()
			_scrap()
			_saves()
		if only in ["", "trips"]:
			_set_trips()
			_find_trips()
		for cls in CLASSES:
			if only in ["", cls]:
				_ceiling(cls)
		print("[loot] ", "PASS" if fails == 0 else "%d FAILED" % fails)
		quit(1 if fails > 0 else 0)
	return false


func _be(cls: String, lv: int) -> void:
	lv = main.combat.level_for_power(lv)   # the checks give levels on the old curve (classes.json power_curve)
	main.p_class = cls
	cb.set_class(cls)
	main.P.dead = false
	main.P.buffs = []
	main.P.combat_t = -1000.0
	it._clear_world()
	it._empty_bags()
	it.equip = {}
	it.finds.reset()
	od.reset()
	main.enchants.reset()
	cb.init_player(main.P, lv, 0)


## Something dead on a crypt floor. luck is its own.
func _body(type: String, floor_n: int, lv: int, luck: float = 0.0):
	var e = main.new_ent()
	e.kind = "mob"
	e.mob_type = type
	e.lv = lv
	e.dead = true
	e.ex["luck"] = luck
	var li: Dictionary = main.wd.cr["level_info"][floor_n - 1]
	var at: Vector3 = main.wd.ct(float(li["start"][0]), float(li["start"][1]))
	e.x = at.x
	e.z = at.z
	return e


## The bosses that drop a section's set, in the order of their floors: [[type, floor, set_drop], ...]
func _bosses(sec: int) -> Array:
	var out: Array = []
	for t in it.data["loot"]:
		var sd: Dictionary = it.data["loot"][t].get("set_drop", {})
		if not sd.is_empty() and int(sd["section"]) == sec:
			var sp: Array = main.wd.cr["spawns"][t][0]
			out.append([t, main.wd.crypt_level(float(sp[0])), sd])
	out.sort_custom(func(a, b): return a[1] < b[1])
	return out


# ---------------- the rules ----------------
func _data() -> void:
	for sec in range(1, 6):
		var bs := _bosses(sec)
		_ok(bs.filter(func(b): return b[2].get("last", false)).size() == 1, "section %d has one last boss" % sec)
		for b in bs:
			_ok(b[2].get("last", false) == (int(b[1]) == sec * 3), "%s is on floor %d" % [b[0], b[1]])
			var tb: Dictionary = it.data["loot"][b[0]]
			_ok(float(tb["gear_chance"]) == 1.0 and tb["varied"]["min_rarity"] == "rare", "%s always leaves a rare find at least" % b[0])


## Set pieces are rare at least and clearly above the section's own drops, and the green arrow doesn't
## send the player off a set bonus for a blue piece from the next section.
func _worth_having() -> void:
	var fi = it.finds
	for id in it.defs:
		var d: Dictionary = it.defs[id]
		if not d.has("set"):
			continue
		_ok(fi._rank(str(d["rarity"])) >= fi._rank("rare"), "%s is rare at least" % id)
		var stat: String = d["stats"].keys().filter(func(k): return k != "sta")[0]
		var top: Dictionary = fi._set_piece(int(d["section"]), stat, d["piece"])
		_ok(fi._main_of(d) > fi._main_of(top) and int(d["stats"]["sta"]) > int(top["stats"]["sta"]), "%s is above the numbers drops are measured by" % id)
	_be("warrior", 50)
	for slot in {"head": "helm", "chest": "breastplate", "legs": "greaves"}:
		it.equip[slot] = "thanesworn_" + {"head": "helm", "chest": "breastplate", "legs": "greaves"}[slot]
	it._refresh_stats()
	_ok(main.sets.on.size() == 1, "three pieces wake a bonus")
	var blue: String = fi.add_record({"base": "crested_helm", "sec": 2, "depth": 0, "rarity": "rare", "q": 0.5, "stat": "str", "props": [["stout", 0.5], ["warded", 0.5]]})
	it.add(blue, 1)
	it.add("oathchain_helm", 1)
	_ok(not it.ui.is_upgrade(blue), "a blue helm from the next section is not worth the bonus")
	_ok(it.ui.is_upgrade("oathchain_helm"), "the next set's helm is")


func _chances() -> void:
	_be("warrior", 50)
	var b: Array = _bosses(1)[0]
	var boss = _body(b[0], 1, 7)
	var base: float = od.set_chance(b[2])
	_ok(base < 0.95, "a boss is no sure thing")
	_ok(od.set_chance(b[2], 0.5) > base, "luck helps")
	var got := false
	var before := 0
	for i in 500:
		var c: float = od.set_chance(b[2])
		_ok(is_equal_approx(c, minf(od.data["set"]["max"], base + before * float(od.data["set"]["miss_step"]))), "every miss raises the chance")
		_ok(od.set_chance(b[2], 1.0) <= float(od.data["set"]["max"]), "never certain")
		got = not od.boss_drop(boss, b[2]).is_empty()
		_ok(od.misses.get(1, 0) == (0 if got else before + 1), "misses are counted and forgotten")
		before = int(od.misses.get(1, 0))
	od.misses = {}
	od.misses[2] = 3
	_ok(is_equal_approx(od.set_chance(b[2]), base), "bad luck in one section is not carried to another")
	_ok(is_equal_approx(od.luck(_body("skeleton", 1, 5, 9.0)), float(od.data["luck_max"])) and od.luck(_body("skeleton", 1, 5)) >= 0.0, "luck has a top")
	# luck gives better rarities, and no better numbers within one
	var shares := []
	var best := []
	for lk in [0.0, 1.0]:
		var n := {}
		var top := 0
		for i in 4000:
			var id: String = it.finds.roll([2, 1], {"luck": lk})
			n[it.item(id)["rarity"]] = int(n.get(it.item(id)["rarity"], 0)) + 1
			if it.finds.made[id]["rarity"] == "epic":
				top = maxi(top, int(it.item(id)["stats"]["sta"]))
			it.finds.made.erase(id)
		shares.append(n)
		best.append(top)
	print("[loot] 4000 finds without luck %s, with the most luck %s" % shares)
	_ok(int(shares[1]["epic"]) > int(shares[0]["epic"]) * 1.4 and int(shares[1]["epic"]) < int(shares[0]["epic"]) * 2.6, "luck lifts the odds of epics")
	_ok(absi(best[0] - best[1]) <= 1, "and not their stats: %s" % [best])


func _masterworks() -> void:
	_be("warrior", 50)
	var id: String = it.finds.masterwork("thanesworn_helm", 1)
	it.add(id, 1)
	var d: Dictionary = it.item(id)
	_ok(d["stats"] == it.defs["thanesworn_helm"]["stats"] and d["mods"].size() == 1, "the set's stats and one bonus")
	_ok(it.owned_base("thanesworn_helm") == 1 and d["bonus_set"] == it.defs["thanesworn_helm"]["bonus_set"], "it counts as the set's")
	_ok(it.ui.tip_bb(id).contains("Masterwork") and it.ui.tip_bb(id).contains(str(d["mod_lines"][0])), "the tooltip tells")
	_ok(not "thanesworn_helm" in it.set_pool({"section": 1}), "a boss won't give the plain one after it")
	# a boss with nothing left to give brings masterworks of what is only plain
	for cls in CLASSES:
		_be(cls, 50)
		for sec in range(1, 6):
			it._empty_bags()
			while it.missing_piece(sec) != "":
				it.add(it.missing_piece(sec), 1)
			for b in _bosses(sec):
				var n := 0
				for i in 200:
					for g in od.boss_drop(_body(b[0], b[1], 10), b[2]):
						n += 1
						_ok(it.item(g).get("masterwork", false), "only a masterwork is new")
				_ok(n > 6 and n < 50, "%s still has something for a full set: %d of 200" % [b[0], n])
				_ok(not od.misses.has(sec), "with nothing to give there is no bad luck")


func _trader() -> void:
	var v: Dictionary = it.data["vendors"]["hooded"]
	main.crypt.deep["seals"] = []
	for cls in CLASSES:
		_be(cls, 50)
		_ok(it.vendor_goods(v).is_empty(), "nothing before a section is beaten")
		for sec in range(1, 6):
			var last: Array = _bosses(sec).back()
			od.boss_drop(_body(last[0], last[1], 10), last[2])
			var goods: Array = it.vendor_goods(v)
			_ok(goods.size() == sec and goods == it.vendor_goods(v), "one piece a section, the same each time he is asked: %d" % goods.size())
			_ok(goods.all(func(g): return cls in it.item(g)["classes"] and not it.owns(g)), "pieces the player misses")
		it.vendor_id = "hooded"
		it.money = 1000000
		it._set_buy_ms = 0
		var id := str(it.vendor_goods(v)[0])
		it.buy(id)
		_ok(it.owns(id) and it.vendor_goods(v).size() == 4, "a sold piece is not replaced")
		it.vendor_id = ""
		var b: Array = _bosses(1)[0]
		od.boss_drop(_body(b[0], b[1], 10), b[2])
		_ok(it.vendor_goods(v).size() == 4, "a lesser boss changes nothing")
		b = _bosses(1).back()
		od.boss_drop(_body(b[0], b[1], 10), b[2])
		_ok(it.vendor_goods(v).size() == 5, "until the section's last boss falls again")
	# a character from before this was kept
	_be("warrior", 12)
	main.crypt.deep["seals"] = ["bonecaller", "hollow_king"]
	_ok(it.vendor_goods(v).size() == 1, "an open stair counts as beaten")
	main.crypt.deep["seals"] = []


## Each section has two sets. Between them its bosses carry every piece of both, the tooltip says on which
## floor, and a Stalker who changes branch isn't given the same jewellery twice.
func _both_sets() -> void:
	for cls in CLASSES:
		_be(cls, 50)
		for sec in range(1, 6):
			var names := {}
			for id in it.set_pool({"section": sec}):
				var at: Array = it.floors_of(id)
				_ok(not at.is_empty() and at.all(func(n): return (n - 1) / 3 + 1 == sec), "%s drops in its own section: %s" % [id, at])
				if it.defs[id].has("bonus_set"):
					names[it.defs[id]["bonus_set"]] = true
			_ok(names.size() == 2, "%s has two sets in section %d: %s" % [cls, sec, names.keys()])
	_be("stalker", 50)
	main.talents.spec = "assassin"
	it.add("gravewind_band", 1)
	it.add("gravewind_hood", 1)
	it.equip["ring1"] = "gravewind_band"
	it.equip["ring2"] = "gravelink_band"
	_ok(main.sets.worn("Grave-King's Hoard") == 1, "a ring and its twin are one piece of the set")
	it.equip = {}
	main.talents.spec = "gladiator"
	var pool: Array = it.set_pool({"section": 1})
	_ok(not "gravelink_band" in pool and "gravelink_loop" in pool, "the other branch's ring will do")
	_ok("gravelink_hood" in pool, "its hood is another set's, and is still wanted")
	_ok(it.ui.tip_bb("gravelink_hood").contains("(floor 2)"), "the tooltip says where a missing piece drops")
	main.talents.spec = ""


func _scrap() -> void:
	var tp = main.tempering
	_be("warrior", 50)
	main.quests = {}
	var helm: String = it.finds.masterwork("oathchain_helm", 2)
	it.add(helm, 1)
	it.add("oathchain_signet", 1)
	_ok(tp.scrap_of(helm).is_empty(), "the forge must burn that ember first")
	main.quests[str(tp.ember(2)["quest"])] = {"s": "d", "p": []}
	main.quests["hollow_king"] = {"s": "d", "p": []}
	_ok(tp.scrap_of(helm) == ["gaol_ember", 4] and tp.scrap_of("oathchain_signet") == ["gaol_ember", 2], "a masterwork gives more")
	_ok(tp.scrap(helm) and not it.owns(helm) and it.count("gaol_ember") == 4, "a piece becomes embers")
	_ok(not tp.scrap(helm), "once")
	it.use_bag(range(50).filter(func(i): return it.bags[i] != null and it.bags[i]["id"] == "oathchain_signet")[0])
	_ok(not tp.scrap("oathchain_signet"), "never what is worn")
	for r in ["uncommon", "rare", "epic"]:
		var id: String = it.finds.add_record({"base": "warden_blade", "sec": 2, "depth": 0, "rarity": r, "q": 0.5, "stat": "str", "props": []})
		it.add(id, 1)
		_ok(tp.scrap(id) == (r != "uncommon"), r)
	_ok(it.count("gaol_ember") == 7, "one for a rare, two for an epic")
	it.add("warden_blade", 1)
	_ok(tp.scrap_of("warden_blade").is_empty(), "gear from outside the crypt holds none")


func _saves() -> void:
	_be("warrior", 50)
	od.misses = {2: 3}
	od.beaten = [1, 2]
	od.stall = {1: "thanesworn_helm", 2: ""}
	it.add(it.finds.masterwork("thanesworn_chest" if it.defs.has("thanesworn_chest") else "thanesworn_helm", 1), 1)
	var sv: Dictionary = JSON.parse_string(JSON.stringify(it.to_save()))
	it.reset_new("warrior")
	_ok(od.misses.is_empty() and od.beaten.is_empty() and od.stall.is_empty(), "a new character starts afresh")
	it.from_save(sv)
	_ok(od.misses == {2: 3} and od.beaten == [1, 2] and od.stall == {1: "thanesworn_helm", 2: ""}, "luck and trader survive a save")
	_ok(it.bags.any(func(s): return s != null and it.item(s["id"]).get("masterwork", false)), "so does a masterwork")
	sv.erase("odds")
	it.from_save(sv)
	_ok(od.misses.is_empty() and od.beaten.is_empty(), "an old save loads")


# ---------------- trips ----------------
## How the set comes together: every boss of a section once a trip, and the piece its quest gives.
func _set_trips() -> void:
	# luck, and whether they buy what the Hooded Trader has after each trip
	for how in [[0.0, false], [0.25, false], [0.25, true], [0.8, true]]:
		var lk: float = how[0]
		for sec in range(1, 6):
			var after := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
			var nine: Array = []
			var full: Array = []
			var fine := 0
			var bs := _bosses(sec)
			for p in PEOPLE:
				_be("warrior", 50)
				it.add(it.missing_piece(sec), 1)
				var t := 0
				var n := 1
				while n < 12 and t < 60:
					for b in bs:
						for id in od.boss_drop(_body(b[0], b[1], 10, lk), b[2]):
							it.add(id, 1)
							n += 1
							if it.item(id).get("masterwork", false):
								fine += 1
					if how[1] and n < 12:
						for id in od.trader_goods():
							it.add(id, 1)
							od.trader_sold(id)
							n += 1
					if t < 6:
						after[t] += n
					t += 1
					if n >= 9 and nine.size() == p:
						nine.append(t)
				full.append(t)
				for k in range(t, 6):
					after[k] += 12
			nine.sort()
			full.sort()
			var mid := func(a: Array, q: float): return a[int(a.size() * q)]
			print("[loot] section %d, luck %.2f%s: pieces after trips 1 to 6: %s; 9 of 12 after %d trips (unlucky tenth %d), all after %d (%d); %.1f masterworks a set" % [
				sec, lk, ", buying" if how[1] else "", ", ".join(after.map(func(x): return "%.1f" % (x / PEOPLE))), mid.call(nine, 0.5), mid.call(nine, 0.9), mid.call(full, 0.5), mid.call(full, 0.9), float(fine) / PEOPLE])
			if lk == 0.25 and not how[1]:
				_ok(mid.call(nine, 0.5) == 2, "section %d: most of the set takes about 2 trips" % sec)
			_ok(mid.call(nine, 0.9) <= 6, "section %d: nobody waits forever" % sec)
			_ok(after[0] / PEOPLE < 9.0, "section %d: one trip does not bring most of the set" % sec)


## What else a trip brings: everything on a section's three floors killed once, one in ten or so of them
## elites, and its ordinary chests opened.
func _find_trips() -> void:
	main.quests = {}
	for e in main.tempering.data["embers"]:
		main.quests[str(e["quest"])] = {"s": "d", "p": []}
	var el: Dictionary = main.elites.data
	for sec in range(1, 6):
		_be("warrior", 50)
		var sum := {"kills": 0, "uncommon": 0, "rare": 0, "epic": 0, "relic": 0, "money": 0, "embers": 0, "scrap": 0}
		for t in TRIPS:
			for type in main.wd.cr["spawns"]:
				for sp in main.wd.cr["spawns"][type]:
					var fl: int = main.wd.crypt_level(float(sp[0]))
					if fl < 1 or (fl - 1) / 3 + 1 != sec:
						continue
					var e = _body(type, fl, int(sp[3]))
					if cb.ed["types"][type].get("rare", false) == false and it.rng.randf() < float(el["chance"]["crypt"]):
						var r: Array = el["powers_by_section"][sec]
						e.elite = ["swift", "burning", "freezing"].slice(0, it.rng.randi_range(int(r[0]), int(r[1])))
					sum["kills"] += 1
					it.on_kill(e)
			for ch in main.wd.cr["chests"]:
				var fl: int = main.wd.crypt_level(float(ch["at"][0]))
				# hidden chests open only once, so they are no part of an ordinary trip
				if (fl - 1) / 3 + 1 == sec and str(ch.get("secret", "")) == "":
					it.on_kill(_body(str(ch["table"]), fl, sec * 7))
			for c in it.corpses:
				sum["money"] += int(c["money"])
				for g in c["items"]:
					var d: Dictionary = it.item(g[0])
					if str(g[0]).ends_with("_ember"):
						sum["embers"] += int(g[1])
					elif it.finds.made.has(g[0]) and not d.has("set"):
						sum[d["rarity"]] += 1
						var s: Array = main.tempering.scrap_of(g[0])
						sum["scrap"] += 0 if s.is_empty() else int(s[1])
			it._clear_world()
			it.finds.reset()
		var per := {}
		for k in sum:
			per[k] = snappedf(float(sum[k]) / TRIPS, 0.1)
		var cost := 0
		for id in it.set_pool({"section": sec}):
			cost += int(it.item(id)["price"]) * float(it.data["vendors"]["hooded"]["price_mult"])
		print("[loot] section %d, one trip: %s; a trader's piece costs %d on average" % [sec, per, cost / it.set_pool({"section": sec}).size()])


# ---------------- the ceiling ----------------
func _wear_best(sec: int, relics: bool) -> void:
	for id in it.set_pool({"section": sec}):
		var own: String = it.finds.masterwork(id, sec)
		it.equip[it.slot_for(id)] = own
	if relics:
		for slot in ["mainhand", "neck", "ring1"]:
			for i in 4000:
				var id: String = it.finds.roll([sec, 2], {"min_rarity": "relic"})
				var d: Dictionary = it.item(id)
				if d["slot"] == it.slot_kind(slot) and not d.get("two_hand", false):
					it.equip[slot] = id
					break
	# three heats of the plainest strong kind: this measures the piece's own numbers
	for slot in it.equip:
		var g: String = main.tempering.group_of(it.item(it.equip[slot]))
		var pool: Array = main.tempering.data["changes"].filter(func(c): return c["group"] == g and int(c["ember"]) in range(1, sec + 1))
		pool.sort_custom(func(a, b): return _raise(a) > _raise(b))
		it.finds.made[it.equip[slot]]["temper"] = pool.slice(0, 3).map(func(c): return {"ember": int(c["ember"]), "pick": c["id"]})
		it.finds.changed(it.equip[slot])


func _raise(c: Dictionary) -> float:
	return float(c.get("own", {}).get("stats", 0.0)) * 10.0 + float(c.get("own", {}).get("armor", 0.0)) * 4.0 + (0.5 if c.has("proc") else 0.1)


## Ordinary finds of a section in every slot: uncommon or rare, as they come.
func _wear_finds(sec: int) -> void:
	for id in it.set_pool({"section": sec}):
		var slot: String = it.slot_for(id)
		var want := str(it.item(id)["slot"])
		for i in 4000:
			var g: String = it.finds.roll([sec, 1], {"relic": 0.0})
			var d: Dictionary = it.item(g)
			if d["slot"] == want and d["rarity"] != "epic" and not d.get("two_hand", false) and d["stats"].has(it.finds.data["classes"][main.p_class]["stat"]):
				it.equip[slot] = g
				break


func _ceiling(cls: String) -> void:
	var kit: Array = {"warrior": ["strike"], "arcanist": ["blast", "bolt"], "stalker": ["evis", "cut"], "cleric": ["smite"]}[cls]
	var types := {7: "deep_goblin", 10: "palace_guard", 13: "ember_dead"}
	for sec in [1, 2, 3]:
		var fl: int = (sec + 1) * 3 + 1
		var r := _losses(cls, sec, fl, types[fl], kit, 6)
		# 24 fights can be several percent off, so a close call is fought out over 120 fresh ones
		if minf(r[0], r[1]) < maxf(r[2] * 0.9, r[3] * 1.1):
			r = _losses(cls, sec, fl, types[fl], kit, 30)
		print("[loot] %s, floor %d loses %d%% of health a fight in the finest section %d set, %d%% with relics in it, %d%% in ordinary finds of section %d, %d%% in the plain set of section %d" % [
			cls, fl, r[0] * 100, sec, r[1] * 100, r[2] * 100, sec + 2, r[3] * 100, sec + 1])
		_ok(minf(r[0], r[1]) > r[3], "%s: the best of section %d must not beat the plain set of section %d" % [cls, sec, sec + 1])
		# sets are meant to be worth more than ordinary finds, so the finest of all may come out a little ahead
		_ok(minf(r[0], r[1]) > r[2] * 0.8, "%s: the best of section %d must not leave ordinary gear of section %d behind" % [cls, sec, sec + 2])


## The health lost a fight on a floor in a section's finest set, in that with relics, in ordinary
## finds from two sections on, and in the next section's set as it drops, over so many rolls of the gear with a few fights each.
func _losses(cls: String, sec: int, fl: int, type: String, kit: Array, rolls: int) -> Array:
	var r := []
	for what in ["best", "relics", "finds", "next"]:
		var sum := 0.0
		for n in rolls:
			_be(cls, roundi(main.combat.power(int(main.wd.cr["level_info"][fl - 1]["mob_levels"][0]))))
			if what == "finds":
				_wear_finds(sec + 2)
			elif what == "next":
				for id in it.set_pool({"section": sec + 1}):
					it.equip[it.slot_for(id)] = id
			else:
				_wear_best(sec, what == "relics")
			_ok(it.equip.size() >= 11, "%s wears something everywhere" % cls)
			it._refresh_stats()
			sum += _duel(fl, type, kit) / rolls
		r.append(sum)
	return r


## Fights a floor's plain creature a few times. Returns the health lost each time, in whole bars.
func _duel(floor_n: int, type: String, kit: Array) -> float:
	var P = main.P
	var li: Dictionary = main.wd.cr["level_info"][floor_n - 1]
	var lost := 0.0
	const N := 4
	for i in N:
		for m in cb.mobs.duplicate():
			main.ents.erase(m)
			m.m["root"].queue_free()
		cb.mobs.clear()
		var at: Vector3 = main.wd.ct(float(li["start"][0]), float(li["start"][1]))
		P.x = at.x
		P.z = at.z
		P.dead = false
		P.xp = 0
		P.buffs = []
		P.cds.clear()
		main.enchants.cds = {}
		P.cast = null
		P.gcd = 0.0
		P.rage = cb.rage_max() if cb.res_kind() != "rage" else 0.0
		var full: float = P.max_hp
		P.hp = full * 0.6
		var lv := int(li["mob_levels"][1])
		var m = cb.spawn_mob(type, [float(main.wd.CT0) + float(li["start"][0]), float(main.wd.CZ0) + float(li["start"][1]) - 0.8, lv, lv])
		main.crypt._floor_toughness(m)
		cb.add_threat(m, P, 5.0)
		P.target = m
		P.auto = m
		var t := 0.0
		while not m.dead and t < 180.0:
			if cb.res_kind() == "mana":
				P.rage = cb.rage_max()
			for k in kit:
				if float(P.cds.get(k, 0.0)) <= 0.0 and P.gcd <= 0.0 and P.cast == null and P.rage >= float(cb.abil[k].get("cost", 0)):
					cb.use_ability(k)
					break
			var h0: float = P.hp
			cb.tick(0.05)
			lost += (h0 - P.hp) / full
			P.hp = full * 0.6
			t += 0.05
	return lost / N
