extends SceneTree
## Found gear check: the data fits together, what drops is sound for every class and floor, two copies
## of one item stay apart, saves old and new load, every bonus and relic works in real blows, and gear
## found in a section stays behind that section's set. Prints [finds] lines; exit code 1 if something fails.
## "-- only=rules" leaves out the measured fights, "-- only=<class>" runs just that class's, so the
## parts can run side by side.
const CLASSES := ["warrior", "arcanist", "stalker", "cleric"]
const SLOTS := ["head", "back", "chest", "wrists", "hands", "legs", "feet", "neck", "ring1", "ring2", "mainhand"]
const DUELS := 4
const KITS := 8   # different sets of finds, so one lucky draw does not decide it
const MOST_KITS := 64   # when 8 leave it too close to call, more are fought, up to this many
const NAME_ROUNDS := 6   # the names among 400 finds are counted this often, and averaged
var main
var it
var fi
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
		print("[finds] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		it = main.items
		fi = it.finds
		cb = main.combat
		if only in ["", "rules"]:
			_data()
			_rolls()
			_drops()
			_copies()
			_saves()
			_bonuses()
			_relics()
		if only != "rules":
			_duels()
		print("[finds] ", "PASS" if fails == 0 else "%d FAILED" % fails)
		quit(1 if fails > 0 else 0)
	return false


func _be(cls: String, lv: int) -> void:
	lv = main.combat.level_for_power(lv)   # the checks give levels on the old curve (classes.json power_curve)
	main.p_class = cls
	cb.set_class(cls)
	main.P.dead = false
	main.P.buffs = []
	it._empty_bags()
	it.equip = {}
	fi.reset()
	main.enchants.reset()
	cb.init_player(main.P, lv, 0)


func _data() -> void:
	for c in CLASSES:
		for s in fi.data["slots"]:
			_ok(s == "offhand" or it.defs.values().any(func(d): return fi.suits(d, s, fi.data["classes"][c])), "%s has no base for %s" % [c, s])
	_ok(it.bag_size() == 50 and it.bags.size() == 50, "the bags hold 50")
	var slots: Dictionary = fi.data["slots"]
	for p in fi.data["props"]:
		for s in p["slots"]:
			_ok(slots.has(s), "%s names no slot %s" % [p["id"], s])
		_ok((str(p["text"]) % 1).length() > 3, "%s has a text" % p["id"])
	for s in slots:
		_ok(fi.data["relics"].any(func(r): return r["slot"] == s), "there is a relic for " + s)
		for c in CLASSES:
			var n: int = fi.data["props"].filter(func(p): return s in p["slots"] and c in p.get("classes", [c]) \
				and fi.data["classes"][c]["stat"] in p.get("stats", [fi.data["classes"][c]["stat"]])).size()
			_ok(n >= 3 or s in ["offhand", "feet"], "%s has only %d bonuses for %s" % [c, n, s])
	for r in fi.data["relics"]:
		_ok(main.hud.painting(str(r["icon"].back())) != null, str(r["id"]) + " has no painted icon")
	for t in it.data["loot"]:
		var v: Dictionary = it.data["loot"][t].get("varied", {})
		_ok(v.is_empty() or str(v.get("min_rarity", "uncommon")) in fi.data["rarities"], "varied of " + t)


func _rolls() -> void:
	var count := {}
	for cls in CLASSES:
		for sec in 5:
			_be(cls, 50)
			var suited := 0
			var names := {}
			for i in 400:
				var id: String = fi.roll([sec, i % 3], {"lv": 5} if i % 2 == 0 else {"min_rarity": "rare", "relic": 0.1, "lv": 5})
				var d: Dictionary = it.item(id)
				count[d["rarity"]] = int(count.get(d["rarity"], 0)) + 1
				names[d["name"]] = true
				_ok(d["mods"].size() == fi.made[id]["props"].size() and d["mods"].size() >= 1, "%s has its bonuses" % d["name"])
				_ok(not d.has("set") and not d.has("section") and str(d["name"]) != "", "%s is no set piece" % id)
				_ok((d["rarity"] == "relic") == d.has("relic"), "only relics have a power")
				_ok(str(d.get("wkind", "")) != "bow", "nobody finds bows")
				_ok(it.ui.tip_bb(id) != "" and it.sell_price(id) > 0, "%s has a tooltip and a price" % id)
				if d["stats"].has(fi.data["classes"][cls]["stat"]):
					suited += 1
				else:
					_ok(d["rarity"] != "relic", "a relic suits its finder")
				if sec > 0:
					var slot := str(d["slot"])
					var piece := "great" if d.get("two_hand", false) and not d["stats"].has("int") else str(fi.SLOT_PIECE.get(slot, slot))
					var top: Dictionary = fi._set_piece(sec, fi.made[id]["stat"], piece)
					_ok(fi._main_of(d) <= fi._main_of(top) and int(d["stats"]["sta"]) <= int(top["stats"]["sta"]), "%s is above its section's set" % id)
			_ok(suited > 330, "%s in section %d: only %d of 400 suit" % [cls, sec, suited])
			var many := float(names.size())
			for n in NAME_ROUNDS - 1:
				var more := {}
				for i in 400:
					more[it.item(fi.roll([sec, i % 3], {"lv": 5} if i % 2 == 0 else {"min_rarity": "rare", "relic": 0.1, "lv": 5}))["name"]] = true
				many += more.size()
			many /= NAME_ROUNDS
			_ok(many > 200.0, "%s in section %d: only %.0f names" % [cls, sec, many])
			if sec == 2:
				print("[finds] %s, section 2: %s" % [cls, ", ".join(names.keys().slice(0, 6))])
	print("[finds] rarities ", count)


func _body(type: String, floor_n: int):
	var e = main.new_ent()
	e.kind = "mob"
	e.mob_type = type
	e.lv = main.combat.level_for_power(10)
	e.dead = true
	if floor_n > 0:
		var li: Dictionary = main.wd.cr["level_info"][floor_n - 1]
		var at: Vector3 = main.wd.ct(float(li["start"][0]), float(li["start"][1]))
		e.x = at.x
		e.z = at.z
	return e


func _drops() -> void:
	_be("warrior", 30)
	_ok(fi.place_of(_body("wolf", 0)) == [0, 0], "outdoors")
	_ok(fi.place_of(_body("gaoler", 6)) == [2, 2], "floor 6 is the end of section 2")
	for t in it.data["loot"]:
		it.corpses = []
		var n: int = {"hollow_king": 3, "gaoler": 6, "skrag": 9, "queen_ysmere": 12, "vhalgrath": 15}.get(t, 0 if t in ["wolf", "boar", "alpha", "goblin"] else 5)
		for i in 5:
			it.on_kill(_body(t, n))
		for c in it.corpses:
			for g in c["items"]:
				_ok(it.known(g[0]) and int(g[1]) >= 1, "%s drops an unknown %s" % [t, g[0]])
				if n > 0 and it.item(g[0]).has("slot") and not it.item(g[0]).has("set"):
					_ok(fi.made.has(g[0]), "%s drops a plain %s" % [t, g[0]])
	# a table that asks for rolled pieces
	var e = _body("wolf", 8)
	var got: Array = fi.drops(e, {"varied": {"count": 3, "min_rarity": "epic", "relic": 1.0}}, [])
	_ok(got.size() == 3 and got.all(func(id): return it.item(id)["rarity"] == "relic"), "three certain relics")
	# corpses hand the piece over
	it.corpses = []
	it.data["loot"]["_test"] = {"varied": {"count": 1}}
	it.on_kill(_body("_test", 4))
	it.data["loot"].erase("_test")
	var id := str(it.corpses[0]["items"][0][0])
	it.take_all(it.corpses[0])
	_ok(it.count(id) == 1 and it.corpses.is_empty(), "a rolled piece can be looted")


func _copies() -> void:
	_be("warrior", 50)
	var a: String = fi.add_record({"base": "warden_blade", "sec": 2, "depth": 0, "rarity": "rare", "q": 0.0, "stat": "str", "props": [["keen", 1.0]]})
	var b: String = fi.add_record({"base": "warden_blade", "sec": 2, "depth": 0, "rarity": "rare", "q": 1.0, "stat": "str", "props": [["swift", 0.0], ["hungry", 1.0]]})
	it.add(a, 1)
	it.add(b, 1)
	_ok(a != b and it.free_slots() == 48, "two of a name take two slots")
	_ok(it.item(a)["name"] == "Keen Warden's Blade" and it.item(b)["name"] == "Swift Warden's Blade of the Leech", "their names tell them apart")
	_ok(int(it.item(b)["stats"]["str"]) > int(it.item(a)["stats"]["str"]), "and their stats differ")
	it.use_bag(0)
	_ok(it.equip["mainhand"] == a and is_equal_approx(main.talents.mod("crit"), 0.02), "worn, its bonus counts")
	main.quests["hollow_king"] = {"s": "d", "p": []}
	main.P.combat_t = -100.0
	main.enchants.place("thanes_edge")
	_ok(main.enchants.on_item(b).is_empty() and not main.enchants.on_item(a).is_empty(), "an enchantment sits on one of two copies")
	it.use_bag(1)
	_ok(it.equip["mainhand"] == b and it.count(a) == 1 and main.talents.mod("crit") == 0.0, "the other swaps in")
	var tip: String = it.ui.tip_bb(a)
	_ok(tip.contains("critical hit chance") and tip.contains("Lose: 2% attack speed"), "the tooltip compares bonuses")
	# any item can be made its own
	it.add("thanesworn_helm", 1)
	it.add("chain_coif", 1)
	var own: String = it.make_own("thanesworn_helm")
	_ok(own != "thanesworn_helm" and it.count(own) == 1 and it.item(own)["stats"] == it.item("thanesworn_helm")["stats"], "a set piece made its own keeps its stats")
	_ok(it.item(own)["set"] == "Thanesworn" and it.owned_base("thanesworn_helm") == 1, "and still counts as the set's")
	var a2: String = it.make_own(b)
	_ok(a2 == b, "a rolled piece is its own already")


func _saves() -> void:
	_be("warrior", 50)
	# a save from before: thirty slots, no rolled gear
	it.from_save({"bags": [["warden_blade", 1], null, ["healing_draught", 7]], "equip": {"head": "chain_coif", "ring1": "thanesworn_signet"}, "money": 12, "pairs": true})
	_ok(it.bags.size() == 50 and it.count("healing_draught") == 7 and it.equip.size() == 2 and it.money == 12, "an old save loads whole")
	for i in 30:
		it.add(fi.roll([1 + i % 4, i % 3], {"min_rarity": "rare", "relic": 0.3}), 1)
	var loose: String = fi.roll([1, 0])   # left lying on the ground
	it.use_bag(3)
	it.money = 77
	var own: String = it.make_own("chain_coif")
	fi.made[own]["temper"] = [{"later": 1}]
	var before := {}
	for s in it.bags:
		if s != null:
			before[s["id"]] = it.item(s["id"]).duplicate(true)
	for k in it.equip:
		before[it.equip[k]] = it.item(it.equip[k]).duplicate(true)
	var worn: Dictionary = it.equip.duplicate()
	var sv: Dictionary = JSON.parse_string(JSON.stringify(it.to_save()))
	_ok(not sv["finds"].has(loose), "what isn't held isn't saved")
	fi.reset()
	it.from_save(sv)
	_ok(it.equip == worn, "worn gear survives a save")
	for id in before:
		_ok(it.owns(id) and str(it.item(id)) == str(before[id]), "%s survives a save" % id)
	_ok(fi.made[own].has("temper"), "fields of a later system are kept")
	_ok(not before.has(fi.roll([1, 0])), "new pieces get new ids")
	sv["finds"].erase(sv["finds"].keys()[0])
	it.from_save(sv)   # a broken record must not stop the rest
	_ok(it.bags.size() == 50, "a save with a lost record still loads")


func _foe(type: String = "skeleton", dx: float = 0.0):
	var li: Dictionary = main.wd.cr["level_info"][0]
	var m = cb.spawn_mob(type, [float(main.wd.CT0) + float(li["start"][0]) + dx, float(main.wd.CZ0) + float(li["start"][1]) - 1.0, 7, 7])
	m.max_hp = 1.0e6
	m.hp = m.max_hp
	return m


func _clear() -> void:
	for m in cb.mobs.duplicate():
		main.ents.erase(m)
		m.m["root"].queue_free()
	cb.mobs.clear()


func _stand() -> void:
	var li: Dictionary = main.wd.cr["level_info"][0]
	var at: Vector3 = main.wd.ct(float(li["start"][0]), float(li["start"][1]))
	main.P.x = at.x
	main.P.z = at.z


func _bare(cls: String, slot: String, rec: Dictionary) -> void:
	_be(cls, 20)
	var base := ""
	for id in it.defs:
		var d: Dictionary = it.defs[id]
		if str(d.get("slot", "")) == slot and not d.has("set") and not d.get("two_hand", false):
			base = id
	rec.merge({"base": base, "sec": 1, "depth": 0, "rarity": "rare", "q": 0.5, "stat": fi.data["classes"][cls]["stat"], "props": []})
	it.equip = {("ring1" if slot == "ring" else slot): fi.add_record(rec)}
	it._refresh_stats()
	main.P.hp = main.P.max_hp
	main.enchants.cds = {}


## The average of n blows of 100 from a on b.
func _avg(a, b, n: int = 1500) -> float:
	var sum := 0.0
	for i in n:
		main.P.hp = main.P.max_hp
		b.hp = b.max_hp
		sum += cb.deal(a, b, 100.0)
	return sum / n


func _bonuses() -> void:
	_clear()
	_stand()
	var P = main.P
	var m = _foe()
	var boss = _foe("hollow_king", 1.0)
	for p in fi.data["props"]:
		var cls: String = p.get("classes", ["arcanist" if p.get("stats", []) == ["int"] else "warrior"])[0]
		var key := str(p["key"])
		_bare(cls, p["slots"][0], {"props": []})
		var plain := [P.max_hp, P.armor, P.wdmg, main.talents.haste(), 0.0, 0.0]
		P.max_hp = 1.0e6
		plain[4] = _avg(P, boss if key == "boss_dmg" else m) if key in ["all_dmg", "boss_dmg"] else 0.0
		plain[5] = main.talents.in_mult(true, m)
		_bare(cls, p["slots"][0], {"props": [[p["id"], 1.0]]})
		var v: float = float(p["range"][1]) / (1.0 if p.get("flat", false) else 100.0)
		_ok(is_equal_approx(main.talents.mod(key), v), "%s gives %s" % [p["id"], key])
		match key:
			"max_hp": _ok(P.max_hp > plain[0], "more health")
			"armor": _ok(P.armor > plain[1], "more armor")
			"auto_dmg": _ok(P.wdmg > plain[2], "harder automatic attacks")
			"swing_haste": _ok(main.talents.haste() > plain[3], "faster swings")
			"hit_dr": _ok(main.talents.in_mult(true, m) < plain[5], "less damage taken")
			"crit": _ok(is_equal_approx(main.talents.crit(m), v), "more critical hits")
			"all_dmg", "boss_dmg":
				var x: float = main.talents.out_mult(boss if key == "boss_dmg" else m)
				_ok(is_equal_approx(x, 1.0 + v), "%s multiplies by %.3f" % [key, x])
				if key == "boss_dmg":
					_ok(is_equal_approx(main.talents.out_mult(m), 1.0), "but only on bosses")
			"leech":
				P.hp = 1.0
				cb.deal(P, m, 5000.0)
				_ok(P.hp > 10.0, "the leech heals")
			"thorns":
				P.max_hp = 1.0e6
				P.hp = P.max_hp
				m.hp = m.max_hp
				cb.deal(m, P, 5000.0)
				_ok(m.hp < m.max_hp - 50.0, "thorns hurt back")
			"low_dr":
				P.hp = P.max_hp * 0.2
				_ok(main.talents.in_mult(true, m) < 1.0, "stands firm when low")
			"gold_find":
				var sums := [0, 0]
				for i in 2:
					if i == 0:
						_bare(cls, p["slots"][0], {"props": [[p["id"], 1.0]]})
					else:
						it.equip = {}
					it.corpses = []
					for j in 400:
						it.on_kill(_body("vhalgrath", 12))
					for c in it.corpses:
						sums[i] += int(c["money"])
				_ok(sums[0] > sums[1] * 1.05, "more money: %s" % [sums])
				it._clear_world()
	_clear()


func _relics() -> void:
	_stand()
	var P = main.P
	for r in fi.data["relics"]:
		_clear()
		var m = _foe()
		var other = _foe("skeleton", 1.0)
		_bare("warrior", r["slot"], {"rarity": "relic", "relic": r["id"]})
		_ok(main.enchants.active().size() == 1, r["name"] + " is at work")
		var d: Dictionary = it.item(it.equip.values()[0])
		_ok(d["name"] == r["name"] and it.ui.tip_bb(it.equip.values()[0]).contains(str(r["desc"]).get_slice(" ", 0)), r["name"] + " goes by its name")
		if r.has("mods"):
			for k in r["mods"]:
				_ok(is_equal_approx(main.talents.mod(k), float(r["mods"][k])), r["name"] + " gives its bonus")
			continue
		var pr: Dictionary = r["proc"]
		var seen := false
		P.max_hp = 1.0e5
		for i in 300:
			main.enchants.cds = {}
			P.buffs = []
			P.rage = 0.0
			m.buffs = []
			m.hp = m.max_hp
			other.hp = other.max_hp
			P.hp = P.max_hp * (0.3 if pr["on"] == "low" or pr.has("heal_pct") else 0.9)
			var h0: float = P.hp
			if pr["on"] == "kill":
				m.dead = true
				main.enchants.on_kill(m)
				m.dead = false
			elif pr["on"] in ["hurt", "low"]:
				cb.deal(m, P, 10.0)
			else:
				cb.deal(P, m, 10.0)
			if pr.has("radius") and pr.has("damage"):
				seen = other.hp < other.max_hp
			elif pr.has("damage"):
				seen = m.hp < m.max_hp - 40.0
			elif pr.has("slow"):
				seen = other.buffs.any(func(b): return b.has("slow"))
			elif pr.has("root"):
				seen = m.buffs.any(func(b): return b.get("root", false))
			elif pr.has("absorb_pct"):
				seen = P.buffs.any(func(b): return b.has("absorb"))
			elif pr.has("resource_pct"):
				seen = P.rage > 0.0
			elif pr.has("heal_pct"):
				seen = P.hp > h0
			if seen:
				break
		_ok(seen, r["name"] + " does what it says")
	_clear()


# ---------------- found gear against the sets ----------------
func _wear_set(sec: int) -> void:
	if sec == 0:
		return
	for id in it.defs:
		var d: Dictionary = it.defs[id]
		if int(d.get("section", 0)) == sec and main.p_class in d["classes"] and d["piece"] != "great" and (not d.has("specs") or "" in d["specs"]):
			for i in 2 if d.get("pair", false) else 1:
				it.equip[it.slot_for(id)] = id


## The best that could be hoped for: an epic in every slot, from the section's last floor.
func _wear_found(sec: int) -> void:
	var cls: String = main.p_class
	var slots := SLOTS.duplicate()
	if cls in ["warrior", "stalker"]:
		slots.append("offhand")
	for slot in slots:
		for i in 4000:
			var id: String = fi.roll([sec, 2], {"min_rarity": "epic", "relic": 0.0})
			var d: Dictionary = it.item(id)
			var want: String = it.slot_kind(slot) if not (slot == "offhand" and cls == "stalker") else "mainhand"
			if d["slot"] == want and not d.get("two_hand", false) and d["stats"].has(fi.data["classes"][cls]["stat"]):
				it.equip[slot] = id
				break
	_ok(it.equip.size() == slots.size(), "%s found something for every slot" % cls)


func _duel(floor_n: int, type: String, kit: Array) -> Array:
	var P = main.P
	var li: Dictionary = main.wd.cr["level_info"][floor_n - 1]
	var lost := 0.0
	var secs := 0.0
	for i in DUELS:
		_clear()
		var at: Vector3 = main.wd.ct(float(li["start"][0]), float(li["start"][1]))
		P.x = at.x
		P.z = at.z
		P.dead = false
		P.xp = 0
		P.buffs.clear()
		P.cds.clear()
		P.cast = null
		P.gcd = 0.0
		P.rage = cb.rage_max() if cb.res_kind() != "rage" else 0.0
		var full: float = P.max_hp
		P.hp = full
		var lv := int(round((float(li["mob_levels"][0]) + float(li["mob_levels"][1])) / 2.0))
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
			lost += (h0 - P.hp) / full   # what heals counts for it
			P.hp = full
			P.dead = false
			t += 0.05
		secs += t
	return [lost / DUELS, secs / DUELS]


## Whether the kits fought so far (each [health lost in the set, in finds, in the set before]) settle
## a question: the average of ask over them lies more than four standard errors from zero, either way.
func _clear_cut(kits: Array, ask: Callable) -> bool:
	var got: Array = kits.map(ask)
	var mean: float = got.reduce(func(a, b): return a + b, 0.0) / got.size()
	var off: float = got.reduce(func(a, b): return a + (b - mean) * (b - mean), 0.0)
	return absf(mean) > 4.0 * sqrt(off / (got.size() - 1) / got.size())


func _duels() -> void:
	var kits := {"warrior": ["strike"], "arcanist": ["blast", "bolt"], "stalker": ["evis", "cut"]}
	for cls in kits:
		if only not in ["", cls]:
			continue
		for sec in [1, 2, 3]:
			var fl: int = sec * 3 + 1
			var type: String = {4: "gaol_skeleton", 7: "deep_goblin", 10: "palace_guard"}[fl]
			var r := [[0.0, 0.0], [0.0, 0.0], [0.0, 0.0]]
			var lost := []   # each kit's
			while lost.size() < MOST_KITS:
				lost.append([])
				for kind in 3:
					_be(cls, {4: 12, 7: 20, 10: 28}[fl])
					match kind:
						0: _wear_set(sec)
						1: _wear_found(sec)
						2: _wear_set(sec - 1)
					it._refresh_stats()
					var one := _duel(fl, type, kits[cls])
					lost[-1].append(one[0])
					r[kind] = [r[kind][0] + one[0], r[kind][1] + one[1]]
				if lost.size() >= KITS and _clear_cut(lost, func(k): return k[1] - k[0] * 1.15) and _clear_cut(lost, func(k): return k[2] - k[1]):
					break
			for sum in r:
				sum[0] /= lost.size()
				sum[1] /= lost.size()
			print("[finds] %s on floor %d loses %d%% of health a fight in the section %d set, %d%% in the best found epics, %d%% in the set before (%.0f, %.0f, %.0f s, %d kits)" % [
				cls, fl, r[0][0] * 100, sec, r[1][0] * 100, r[2][0] * 100, r[0][1], r[1][1], r[2][1], lost.size()])
			_ok(r[1][0] > r[0][0] * 1.15, "%s floor %d: found gear must stay behind the set" % [cls, fl])
			_ok(r[1][0] < r[2][0], "%s floor %d: found gear should help" % [cls, fl])
