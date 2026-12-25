extends SceneTree
## Ember tempering check: the data fits together, the quests light the forge and open each ember, heating
## costs what it should and can't be rolled again, every change does what it says, names and saves hold,
## and tempered gear doesn't make up for skipping a crypt section's armour set.
## Prints [temper] lines; exit code 1 if something fails.
## "-- only=rules" leaves out the measured fights, "-- only=<class>" runs just that class's, so the
## parts can run side by side.
const CLASSES := ["warrior", "arcanist", "stalker", "cleric"]
var main
var tp
var cb
var it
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
		print("[temper] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		tp = main.tempering
		cb = main.combat
		it = main.items
		if only in ["", "rules"]:
			_data()
			_forge()
			_heating()
			_saving()
			_effects()
			_drops()
		if only != "rules":
			_power()
		print("[temper] ", "PASS" if fails == 0 else "%d FAILED" % fails)
		quit(1 if fails > 0 else 0)
	return false


func _be(cls: String, lv: int) -> void:
	lv = main.combat.level_for_power(lv)   # the checks give levels on the old curve (classes.json power_curve)
	main.p_class = cls
	cb.set_class(cls)
	main.P.dead = false
	main.P.buffs = []
	main.P.combat_t = -1000.0
	cb.init_player(main.P, lv, 0)


func _wear(section: int) -> void:
	main.enchants.reset()
	it._empty_bags()
	it.finds.reset()
	it.equip = {}
	for id in it.defs:
		var d: Dictionary = it.defs[id]
		if int(d.get("section", 0)) == section and main.p_class in d["classes"] and d["piece"] != "great" \
				and (not d.has("specs") or main.talents.spec in d["specs"]):
			for i in 2 if d.get("pair", false) else 1:
				it.equip[it.slot_for(id)] = id
	it._refresh_stats()


## 1 to 4: that many of the first embers; 5: the fourth heat too; 6: the Buried Court's as well.
func _open(n: int) -> void:
	main.quests = {}
	for i in n:
		main.quests[str(tp.data["embers"][mini(i, 4)]["quest"] if i != 4 else tp.data["risky"]["quest"])] = {"s": "d", "p": []}


## Everything but one kind of ember.
func _shut(n: int) -> void:
	_open(6)
	main.quests.erase(str(tp.ember(n)["quest"]))


func _rich() -> void:
	it.money = 1000000
	for e in tp.data["embers"]:
		it.add(str(e["item"]), 50)


## Puts changes straight onto a worn piece.
func _put(slot: String, picks: Array) -> String:
	var id: String = it.make_own(str(it.equip[slot]))
	it.finds.made[id]["temper"] = picks.map(func(p): return {"ember": int(tp.by_id[p]["ember"]), "pick": p})
	it.finds.changed(id)
	it._refresh_stats()
	return id


func _data() -> void:
	var words := {}
	for c in tp.data["changes"]:
		var id := str(c["id"])
		_ok(main.hud.painting(str(c["icon"][2])) != null, id + ": its painting exists")
		_ok(c.has("own") or c.has("mods") or c.has("proc"), id + ": does something")
		_ok(c.has("flaw") == (int(c["ember"]) == 0), id + ": only the risky heat has a flaw")
		if c.has("word"):
			_ok(not words.has(c["word"]), id + ": has a word of its own")
			words[c["word"]] = true
	for g in ["weapon", "armor", "jewel"]:
		for n in 6:
			var k: int = tp.data["changes"].filter(func(c): return int(c["ember"]) == n and c["group"] == g).size()
			# the same ember twice must still leave two to pick from
			_ok(k >= 1 + int(tp.data["same_ember"]) if n > 0 else k >= 2, "ember %d has enough for %s: %d" % [n, g, k])
	for e in tp.data["embers"] + [tp.data["risky"]]:
		_ok(main.qs.by_id.has(str(e["quest"])), str(e["quest"]) + " exists")
		_ok(not e.has("item") or it.defs.has(str(e["item"])), "its ember exists")
	# every change with "own" can only be drawn for a piece that has the number it raises
	for id in it.defs:
		var d: Dictionary = it.defs[id]
		if d.has("slot") and d.has("section"):
			_ok(tp.group_of(d) == "jewel" or tp.group_of(d) == "weapon" or d.has("armor"), id + " has armor to raise")


## Plays Ansgar's quests in order and watches the forge follow.
func _forge() -> void:
	var smith = main.qs._npc_ent("ansgar")
	_ok(smith != null and main.wd.walkable(smith.x, smith.z, 0.3), "Ansgar stands on open ground")
	for i in 12:   # a straight walk up to him from the way in, stopping at arm's length
		var p: Vector3 = main.wd.tw(127.0, 108.0).lerp(Vector3(smith.x, 0, smith.z), i / 14.0)
		_ok(main.wd.walkable(p.x, p.z, 0.4), "the way to him is open at step %d" % i)
	_ok(not main.wd.walkable(main.forge.root.position.x, main.forge.root.position.z, 0.3), "the hearth is solid")
	_be("warrior", 34)
	main.quests = {}
	main.forge.refresh()
	main.P.lv = main.combat.level_for_power(40)
	_ok(not main.forge.light.visible, "the forge starts cold")
	_ok(main.npc_services(smith).all(func(s): return s["kind"] != "temper"), "no tempering before it is lit")
	var stage := 0
	for q in main.qs.list:
		if q["giver"] != "ansgar":
			continue
		var id := str(q["id"])
		for r in main.qs.needs(q):   # what other people's quests ask for first
			if str(main.qs.by_id[str(r)]["giver"]) != "ansgar":
				main.quests[str(r)] = {"s": "d", "p": []}
		_ok(main.qs.available(q), id + " can be taken")
		main.qs.accept(id)
		for i in q["objectives"].size():
			main.qs.prog(id, i, int(q["objectives"][i]["count"]))
		main.qs.complete(id)
		if tp.opened_by(id) != "":
			stage += 1
		_ok(tp.stage() == stage and main.forge.shown == stage, "%s brings the forge to stage %d, is %d" % [id, stage, main.forge.shown])
		_ok(main.forge.light.visible == (stage > 0), "lit when it should be")
		_ok(main.forge._flames.filter(func(f): return f.visible).size() == mini(stage, 5), id + ": a flame for every ember")
	_ok(stage == 6, "all six stages are reached")
	_ok(tp.fed() == [1, 2, 3, 5, 4], "the embers go in as the crypt gives them")
	main.quests.erase("ember_pale")   # a save from before the Buried Court
	main.forge.refresh()
	_ok(main.forge.shown == 5 and not main.forge._flames[4].visible and main.forge._flames[3].visible, "the vault's fire burns without the pale one")
	_ok(main.npc_services(smith).any(func(s): return s["kind"] == "temper"), "Ansgar offers tempering")


func _heating() -> void:
	_be("warrior", 34)
	_wear(4)
	_open(1)
	it.money = 1000000
	var sword := str(it.equip["mainhand"])
	_ok(tp.heat(sword, 1) == "", "no ember, no heat")
	_rich()
	_ok(tp.heat(sword, 2) == "", "an ember the forge can't burn yet")
	main.quests = {}
	_ok(tp.heat(sword, 1) == "", "nothing while the forge is cold")
	_open(1)
	cb.now = 1000.0
	main.P.combat_t = 1000.0
	_ok(tp.heat(sword, 1) == "", "not in a fight")
	main.P.combat_t = -1000.0
	main.quests["hollow_king"] = {"s": "d", "p": []}
	main.enchants.place("thanes_edge")
	var plain: Dictionary = it.item(sword).duplicate(true)
	var money: int = it.money
	var price: int = tp.cost(sword)
	var id: String = tp.heat(sword, 1)
	_ok(id != "" and id != sword and it.equip["mainhand"] == id, "the sword becomes a piece of its own, still worn")
	_ok(it.money == money - price and it.count("barrow_ember") == 49, "it costs %d silver and an ember" % price)
	_ok(main.enchants.placed.get("thanes_edge") == id, "its enchantment moves with it")
	var o: Dictionary = tp.offer_of(id)
	_ok(o["of"].size() == 2 and o["of"][0] != o["of"][1], "two different changes")
	_ok(it.item(id)["dmg"] == plain["dmg"], "nothing changes before the choice")
	_ok(tp.heat(id, 1) == "" and tp.offer_of(id) == o, "it can't be rolled again")
	tp.pick(id, "white_heat")
	_ok(tp.list_of(id).is_empty(), "only an offered change can be picked")
	tp.pick(id, "")
	_ok(not tp.offer_of(id).is_empty(), "an ordinary heat can't be turned down")
	tp.pick(id, str(o["of"][0]))
	_ok(tp.list_of(id).size() == 1 and tp.offer_of(id).is_empty(), "the pick is made")
	_ok(str(it.item(id)["name"]).begins_with(str(tp.by_id[o["of"][0]]["word"])), "it earns a word: " + str(it.item(id)["name"]))
	_ok(it.defs[sword]["name"] == plain["name"] and it.defs[sword]["dmg"].map(func(v): return int(v)) == plain["dmg"].map(func(v): return int(v)), "other swords stay as they were")
	id = tp.heat(id, 1)
	o = tp.offer_of(id)
	_ok(o["of"].size() == 2 and not tp.list_of(id)[0]["pick"] in o["of"], "the second heat offers two others")
	tp.pick(id, str(o["of"][1]))
	_ok(str(it.item(id)["name"]).ends_with("of the Barrow"), "and a place: " + str(it.item(id)["name"]))
	_open(5)
	_ok(tp.heat(id, 1) == "", "the same ember only twice")
	_ok(tp.cost(id) == price * 4, "the third heat costs four times the first")
	tp.heat(id, 3)
	tp.pick(id, str(tp.offer_of(id)["of"][0]))
	# the fourth: every ember, and it can be let go
	_ok(tp.risky_next(id), "the fourth is the risky one")
	var had: Array = tp.data["embers"].map(func(e): return it.count(str(e["item"])))
	tp.heat(id, 1)
	_ok(range(4).all(func(i): return it.count(str(tp.data["embers"][i]["item"])) == had[i] - 1), "it takes one of each ember")
	_ok(tp.offer_of(id)["of"].all(func(c): return tp.by_id[c].has("flaw")), "both have a flaw")
	tp.pick(id, "")
	_ok(tp.list_of(id).size() == 3 and tp.offer_of(id).is_empty() and it.owns(id), "it can cool as it was, and never breaks")
	tp.heat(id, 1)
	tp.pick(id, str(tp.offer_of(id)["of"][0]))
	_ok(str(it.item(id)["name"]).contains(", "), "it earns a name of its own: " + str(it.item(id)["name"]))
	_ok(tp.finished(id) and tp.heat(id, 1) == "", "and that is the last heat")
	_ok(str(it.ui.tip_bb(id)).contains("Tempered: "), "the tooltip lists the changes")
	_ok(it.missing_piece(4) != sword, "a tempered set piece still counts as owned")
	_ok(main.sets.worn("Emberforged") == it.equip.values().filter(func(i): return it.item(i).get("bonus_set", "") == "Emberforged").size(), "and as part of its set")
	# every kind of gear in the game takes a heat
	for base in it.defs:
		if not it.defs[base].has("slot"):
			continue
		it._empty_bags()
		it.equip = {}
		_rich()
		it.add(base, 1)
		var g: String = tp.heat(base, 4)
		_ok(g != "", "%s can be heated" % base)
		if g != "":
			tp.pick(g, str(tp.offer_of(g)["of"][0]))
			_ok(it.item(g)["name"] != it.defs[base]["name"], base + " is renamed")


func _saving() -> void:
	_be("warrior", 34)
	_wear(4)
	_open(5)
	_rich()
	var a := _put("mainhand", ["grave_drink", "chain_lash", "white_heat", "kinslayer"])
	var b: String = tp.heat(str(it.equip["chest"]), 2)
	var o: Array = tp.offer_of(b)["of"].duplicate()
	var before: Dictionary = it.item(a).duplicate(true)
	var sv: Dictionary = JSON.parse_string(JSON.stringify(it.to_save()))
	it.reset_new("warrior")
	_ok(tp.list_of(a).is_empty(), "a new character has none of it")
	it.from_save(sv)
	it._refresh_stats()
	_ok(it.equip["mainhand"] == a and it.item(a)["name"] == before["name"] and str(it.item(a)["dmg"]) == str(before["dmg"]), "a tempered sword survives a save")
	_ok(tp.offer_of(b)["of"] == o, "a heat waiting for its choice survives too")
	tp.pick(b, str(o[0]))
	_ok(tp.list_of(b).size() == 1, "and can still be made")


func _foe(dx: float = 0.0):
	var li: Dictionary = main.wd.cr["level_info"][0]
	var m = cb.spawn_mob("skeleton", [float(main.wd.CT0) + float(li["start"][0]) + dx, float(main.wd.CZ0) + float(li["start"][1]) - 1.0, 7, 7])
	m.max_hp = 1.0e6
	m.hp = m.max_hp
	return m


func _clear_foes() -> void:
	for m in cb.mobs.duplicate():
		main.ents.erase(m)
		m.m["root"].queue_free()
	cb.mobs.clear()


## Every change does what it says, and its flaw too.
func _effects() -> void:
	var P = main.P
	var li: Dictionary = main.wd.cr["level_info"][0]
	var at: Vector3 = main.wd.ct(float(li["start"][0]), float(li["start"][1]))
	var keys := ["leech", "low_dr", "speed", "gaolers_due", "crit", "max_hp", "armor", "hit_dr", "healed", "all_dmg"]
	var slots := {"weapon": "mainhand", "armor": "chest", "jewel": "neck"}
	for c in tp.data["changes"]:
		var id := str(c["id"])
		_be("warrior", 30)
		_wear(3)
		P.x = at.x
		P.z = at.z
		var slot: String = slots[c["group"]]
		var d0: Dictionary = it.item(str(it.equip[slot])).duplicate(true)
		var m0: Array = keys.map(func(k): return main.talents.mod(k))
		var own := _put(slot, [id])
		var d1: Dictionary = it.item(own)
		for k in c.get("own", {}):
			match k:
				"stats":
					_ok(d1["stats"].keys().all(func(s): return d1["stats"][s] > d0["stats"][s]), id + " raises the stats")
				"dmg":
					_ok(d1["dmg"][0] > d0["dmg"][0] and d1["dmg"][1] > d0["dmg"][1], id + " raises the damage")
				"armor":
					_ok(d1["armor"] > d0["armor"], id + " raises the armor")
		for k in c.get("mods", {}):
			_ok(k in keys, "%s: %s is a bonus this test knows" % [id, k])
			_ok(is_equal_approx(main.talents.mod(k) - float(m0[keys.find(k)]), float(c["mods"][k])), "%s: %s is %s" % [id, k, main.talents.mod(k)])
		if not c.has("proc"):
			continue
		var pr: Dictionary = c["proc"]
		_clear_foes()
		var a = _foe()
		var b = _foe(1.0)
		P.hp = P.max_hp * (0.3 if pr["on"] == "low" or pr.has("heal_pct") else 1.0)
		P.rage = 0.0
		var hits := false
		for i in 300:
			main.enchants.cds = {}
			P.hp = minf(P.hp, P.max_hp * 0.9)
			var a0: float = a.hp
			var b0: float = b.hp
			var h0: float = P.hp
			match str(pr["on"]):
				"hit", "crit":
					cb.deal(P, a, 100.0)
				"hurt", "low":
					cb.deal(a, P, 1.0)
				"kill":
					main.enchants.on_kill(a)
			if pr.has("damage"):
				hits = b.hp < b0 if pr.has("radius") else (a.hp < a0 if pr["on"] == "hurt" else a0 - a.hp > 100.0)
			elif pr.has("dot"):
				hits = a.buffs.any(func(x): return x.has("dot"))
			elif pr.has("slow"):
				hits = a.buffs.any(func(x): return x.has("slow"))
			elif pr.has("root"):
				hits = cb.rooted(a)
			elif pr.has("absorb_pct"):
				hits = P.buffs.any(func(x): return x.has("absorb"))
			elif pr.has("heal_pct"):
				hits = P.hp > h0
			elif pr.has("resource_pct"):
				hits = P.rage > 0.0
			if hits:
				break
		_ok(hits, id + " happens")
	# flaws are felt
	_be("warrior", 30)
	_wear(3)
	P.hp = 100.0
	cb.heal(P, 100.0)
	var got: float = P.hp - 100.0
	_put("mainhand", ["widowmaker"])
	P.hp = 100.0
	cb.heal(P, 100.0)
	_ok(is_equal_approx(P.hp - 100.0, 88.0) and is_equal_approx(got, 100.0), "Widowmaker weakens healing")
	# the caps hold, however many pieces carry a change, and one proc works once
	for slot in ["head", "chest", "legs", "feet", "hands", "wrists", "back"]:
		_put(slot, ["jailbreak", "stoneskin", "jailbreak"])
	_ok(is_equal_approx(tp.mod("speed"), 0.05), "speed stops at its cap: %s" % tp.mod("speed"))
	_ok(tp.procs().filter(func(p): return p["id"] == "stoneskin").size() == 1, "the same effect works once")
	it.unequip("chest")
	_clear_foes()


func _drops() -> void:
	_be("warrior", 34)
	_clear_foes()
	for fl in [1, 4, 7, 10, 13]:
		var sec: int = (fl - 1) / 3 + 1
		var n_of: int = [1, 2, 3, 5, 4][sec - 1]   # the kind of ember the section leaves
		var li: Dictionary = main.wd.cr["level_info"][fl - 1]
		var m = cb.spawn_mob("skeleton", [float(main.wd.CT0) + float(li["start"][0]), float(main.wd.CZ0) + float(li["start"][1]) - 1.0, 7, 7])
		_shut(n_of)
		var n := 0
		for i in 400:
			n += tp.dropped_by(m, {}).size()
		_ok(n == 0, "no embers from section %d before the forge can burn them" % sec)
		_open(6)
		for i in 2000:
			var got: Array = tp.dropped_by(m, {})
			if not got.is_empty():
				n += 1
				_ok(got[0][0] == tp.ember(n_of)["item"], "the section's own ember")
		_ok(n > 60 and n < 150, "section %d: %d embers from 2000 kills" % [sec, n])
		_ok(tp.dropped_by(m, {"set_drop": {}}).size() == 1, "a boss always leaves some")
	_clear_foes()


# ---------------- balance ----------------
## One fight against a floor's plain creature. Returns [health lost in whole bars, seconds].
func _duel(floor_n: int, type: String, kit: Array) -> Array:
	var P = main.P
	var li: Dictionary = main.wd.cr["level_info"][floor_n - 1]
	var lost := 0.0
	var secs := 0.0
	const N := 25
	for i in N:
		_clear_foes()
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
		var lv := int(round((float(li["mob_levels"][0]) + float(li["mob_levels"][1])) / 2.0))
		var m = cb.spawn_mob(type, [float(main.wd.CT0) + float(li["start"][0]), float(main.wd.CZ0) + float(li["start"][1]) - 0.8, lv, lv])
		main.crypt._floor_toughness(m)
		cb.add_threat(m, P, 5.0)
		P.target = m
		P.auto = m
		var t := 0.0
		var hurt := 0.0
		while not m.dead and t < 180.0:
			if cb.res_kind() == "mana":
				P.rage = cb.rage_max()
			for k in kit:
				if float(P.cds.get(k, 0.0)) <= 0.0 and P.gcd <= 0.0 and P.cast == null and P.rage >= float(cb.abil[k].get("cost", 0)):
					cb.use_ability(k)
					break
			var h0: float = P.hp
			cb.tick(0.05)
			hurt += h0 - P.hp
			P.hp = full * 0.6
			t += 0.05
		lost += hurt / full
		secs += t
	return [lost / N, secs / N]


## Heats every worn piece three times with the embers of the sections up to n, as a player who
## spares no cost would: the piece's own numbers first, then whatever else is left.
func _temper_all(n: int) -> void:
	var seen := {}
	for slot in it.equip.keys():
		var g: String = tp.group_of(it.item(str(it.equip[slot])))
		var picks: Array = []
		var pool: Array = tp.data["changes"].filter(func(c): return int(c["ember"]) in range(1, n + 1) and c["group"] == g)
		pool.sort_custom(func(x, y): return _worth(x, seen) > _worth(y, seen))
		var used := {}
		for c in pool:
			var e := int(c["ember"])
			if picks.size() < 3 and int(used.get(e, 0)) < 2:
				picks.append(str(c["id"]))
				used[e] = int(used.get(e, 0)) + 1
				seen[str(c["id"])] = true
		_put(slot, picks)


func _worth(c: Dictionary, seen: Dictionary) -> float:
	if c.has("proc"):
		return 0.0 if seen.has(str(c["id"])) else 9.0
	return float(c.get("own", {}).get("stats", 0.0)) * 100.0 + float(c.get("own", {}).get("armor", 0.0)) * 40.0 + 0.5


## Tempered with every ember found so far, but in the set before the last.
func _behind(cls: String, lv: int, sec: int) -> void:
	_be(cls, lv)
	if sec > 1:
		_wear(sec - 1)
	else:
		it.reset_new(cls)
	_temper_all(sec)


## The average of a duel already fought and five more like it.
func _more(first: Array, floor_n: int, type: String, kit: Array) -> Array:
	var sum := first.duplicate()
	for i in 5:
		var one := _duel(floor_n, type, kit)
		sum = [sum[0] + one[0], sum[1] + one[1]]
	return [sum[0] / 6.0, sum[1] / 6.0]


## Someone at the door of a section, with the last section's set: plain, fully tempered with the
## embers found so far, and tempered but one set behind. Runs differ by a few percent.
func _power() -> void:
	var kits := {"warrior": ["strike"], "arcanist": ["blast", "bolt"], "stalker": ["evis", "cut"], "cleric": ["smite"]}
	var types := {4: "gaol_skeleton", 7: "deep_goblin", 10: "palace_guard"}
	var levels := {4: 12, 7: 20, 10: 28}
	for cls in kits:
		if only != "" and only != cls:
			continue
		for fl in types:
			var sec: int = (fl - 1) / 3
			_be(cls, levels[fl])
			_wear(sec)
			var plain := _duel(fl, types[fl], kits[cls])
			_be(cls, levels[fl])
			_wear(sec)
			_temper_all(sec)
			var hot := _duel(fl, types[fl], kits[cls])
			_behind(cls, levels[fl], sec)
			var behind := _duel(fl, types[fl], kits[cls])
			# 25 fights can be several percent off, so a close call is fought out over 150
			if behind[0] < plain[0] * 1.3:
				_be(cls, levels[fl])
				_wear(sec)
				plain = _more(plain, fl, types[fl], kits[cls])
				_behind(cls, levels[fl], sec)
				behind = _more(behind, fl, types[fl], kits[cls])
			print("[temper] %s, floor %d: set %d%% of health a fight (%.0f s); tempered %d%% (%.0f s); tempered, one set behind %d%% (%.0f s)" % [
				cls, fl, plain[0] * 100, plain[1], hot[0] * 100, hot[1], behind[0] * 100, behind[1]])
			_ok(hot[0] < plain[0] * 0.97, "%s floor %d: tempering helps" % [cls, fl])
			_ok(behind[0] > plain[0] * 1.15, "%s floor %d: tempering can't stand in for a set" % [cls, fl])
