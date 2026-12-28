extends SceneTree
## Enchantments and crypt quests check: the data fits together, every enchantment does what it says
## in real blows, placing, moving, selling and saving, and every quest chain can be played through.
## Also measures that a section's enchantments don't make up for skipping its armour set.
## Prints [ench] lines; exit code 1 if something fails.
## "-- only=rules" leaves out the measured fights, "-- only=<class>" runs just that class's, so the
## parts can run side by side.
const CLASSES := ["warrior", "arcanist", "stalker", "cleric"]
const PLACES := {"mainhand": 3, "chest": 2, "hands": 2, "feet": 3}
var main
var en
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
		print("[ench] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		en = main.enchants
		cb = main.combat
		if only in ["", "rules"]:
			for q in main.qs.list:   # a floor's braziers come with the floor
				for o in q["objectives"]:
					if str(o["kind"]) == "light":
						main.crypt.cb.build_level(int(o["target"]))
			_data()
			_people()
			_chains()
			_placing()
			var bonuses: Dictionary = main.sets.data["sets"]
			main.sets.data["sets"] = {}   # a set's own burns and shields would pass for an enchantment's
			_effects()
			main.sets.data["sets"] = bonuses
		if only != "rules":
			_power()
		print("[ench] ", "PASS" if fails == 0 else "%d FAILED" % fails)
		quit(1 if fails > 0 else 0)
	return false


func _be(cls: String, lv: int) -> void:
	lv = main.combat.level_for_power(lv)   # the checks give levels on the old curve (classes.json power_curve)
	main.p_class = cls
	cb.set_class(cls)
	main.P.dead = false
	main.P.buffs = []
	cb.init_player(main.P, lv, 0)


func _wear(section: int) -> void:
	var it = main.items
	en.reset()
	it._empty_bags()
	it.equip = {}
	for id in it.defs:
		var d: Dictionary = it.defs[id]
		if int(d.get("section", 0)) == section and main.p_class in d["classes"] and d["piece"] != "great" \
				and (not d.has("specs") or main.talents.spec in d["specs"]):
			for i in 2 if d.get("pair", false) else 1:   # a weapon for each hand
				it.equip[it.slot_for(id)] = id
	it._refresh_stats()


func _learn_all() -> void:
	for e in en.of_class():
		main.quests[str(e["quest"])] = {"s": "d", "p": []}


func _data() -> void:
	var it = main.items
	for cls in CLASSES:
		main.p_class = cls
		var n := {}
		for e in en.of_class():
			n[e["slot"]] = int(n.get(e["slot"], 0)) + 1
			_ok(main.qs.by_id.has(str(e["quest"])), e["id"] + ": its quest exists")
			_ok(main.hud.painting(str(e["icon"][2])) != null, e["id"] + ": its painting exists")
			_ok(e.has("mods") != e.has("proc"), e["id"] + ": has one kind of effect")
		_ok(n == PLACES, "%s has the right number for each slot, got %s" % [cls, n])
	var types: Dictionary = cb.ed["types"]
	var lore: Array = main.wd.cr["lore"].map(func(l): return str(l["id"]))
	var seen := []
	for q in main.qs.list:
		var id := str(q["id"])
		_ok(not seen.has(id), id + ": only once")
		for r in main.qs.needs(q):
			_ok(seen.has(str(r)), id + ": comes after the quest it needs")
		seen.append(id)
		for who in [str(q["giver"]), main.qs.turn_in_of(q)]:
			_ok(main.qs._npc_ent(who) != null, "%s: %s stands somewhere" % [id, who])
		for o in q["objectives"]:
			var t := str(o["target"]) if not o["target"] is float else str(int(o["target"]))
			match str(o["kind"]):
				"kill", "loot":
					for m in [t] + o.get("also", []):
						_ok(types.has(m), "%s: %s exists" % [id, m])
				"read":
					_ok(lore.has(t), "%s: writing %s exists" % [id, t])
				"light":
					var have: int = main.crypt.cb.beacons.filter(func(b): return int(b["level"]) == int(t)).size()
					_ok(have >= int(o["count"]), "%s: floor %s has %d braziers, asks %d" % [id, t, have, int(o["count"])])
		if q.has("item"):
			_ok(it.defs.has(str(q["item"][0])), id + ": reward exists")


func _people() -> void:
	for fl in {"edda": 4, "tobin": 7, "sigga": 10, "wenna": 13}:
		var e = main.qs._npc_ent(fl)
		var want: int = {"edda": 4, "tobin": 7, "sigga": 10, "wenna": 13}[fl]
		_ok(main.wd.crypt_level(e.x / main.wd.C - main.wd.CT0) == want, "%s is on floor %d" % [fl, want])
		_ok(main.wd.walkable(e.x, e.z, 0.3), fl + " stands on open floor")
		var near := INF
		for m in main.crypt.all_mobs():
			near = minf(near, cb.dist(m, e))
		_ok(near > 14.0, "%s has a creature %.0f yards away" % [fl, near])
		var at: Dictionary = main.wd.cr["level_info"][want - 1]
		var s: Vector3 = main.wd.ct(float(at["start"][0]), float(at["start"][1]))
		print("[ench] %s: %.0f yards from the stair, nearest creature %.0f" % [fl, Vector2(e.x - s.x, e.z - s.z).length(), near])


## Plays every crypt quest through, in order, by feeding the real hooks what the player would do.
func _chains() -> void:
	var qs = main.qs
	for cls in CLASSES:
		_be(cls, 40)
		main.quests = {}
		main.items._empty_bags()
		main.items.equip = {}
		main.crypt.deep["read"] = []
		main.crypt.deep["lit"] = []
		main.crypt.deep["lifted"] = []
		main.crypt._beacons()
		var money: int = main.items.money
		for q in qs.list:
			if not q.has("chain"):
				continue
			var id := str(q["id"])
			_ok(qs.available(q), "%s can be taken" % id)
			qs.accept(id)
			_play(q)
			_ok(qs.is_ready(q), "%s can be finished (%s)" % [id, str(main.quests[id]["p"])])
			var e: Dictionary = en.from_quest(id)
			_ok(e.is_empty() or not en.is_known(e), id + ": not learned early")
			main.items.money += int(q.get("cost", 0))
			qs.complete(id)
			_ok(e.is_empty() or en.is_known(e), id + ": teaches its enchantment")
			# the bags only hold 30 slots of draughts and set pieces
		_ok(en.of_class().all(func(e): return en.is_known(e)), cls + " learns all ten")
		var got := 0
		for s in main.items.bags:
			if s != null and int(main.items.item(s["id"]).get("section", 0)) > 0:
				got += 1
				_ok(cls in main.items.item(s["id"])["classes"], "a set piece is for the player's class")
		_ok(got == 5, "%s gets five set pieces, got %d" % [cls, got])
		if cls == "warrior":
			print("[ench] the chains pay %d silver" % (main.items.money - money))
	# experience: each section's quests, as levels of someone at its middle
	for sec in [1, 2, 3, 4, 5]:
		var cap := int(main.wd.cr["xp_sections"]["soft_cap"][sec - 1])
		main.P.lv = cap - 5
		var xp := 0
		for q in qs.list:
			if int(q.get("section", 0)) == sec:
				xp += qs.xp_of(q)
		print("[ench] section %d quests: %.1f levels of experience at level %d" % [sec, float(xp) / cb.xp_need(cap - 5), cap - 5])
		main.P.lv = cap + 2
		for q in qs.list:
			if int(q.get("section", 0)) == sec:
				_ok(qs.xp_of(q) == 0, str(q["id"]) + ": no experience far past its section")


func _play(q: Dictionary) -> void:
	var qs = main.qs
	for o in q["objectives"]:
		match str(o["kind"]):
			"kill", "loot":
				var guard := 0
				var i: int = q["objectives"].find(o)
				while qs.prog_of(str(q["id"]), i) < int(o["count"]) and guard < 300:
					guard += 1
					qs.on_kill({"mob_type": str(o["target"])})
			"read":
				main.crypt.deep["read"].append(str(o["target"]))
			"bless":
				main.crypt.deep["blessed"].append(str(o["target"]))
			"light":
				var left := int(o["count"])
				for b in main.crypt.cb.beacons:
					if int(b["level"]) == int(o["target"]) and left > 0:
						if not b["lit"]:
							main.crypt.deep["lit"].append(str(b["id"]))
						left -= 1
				main.crypt._beacons()
			"floor":
				main.crypt.level = int(o["target"])
			"temper":
				var it = main.items
				main.P.combat_t = -99.0   # whatever a visit woke (the dead at the ruins) is long dealt with; the check's clock stands still
				it.equip["mainhand"] = "militia_longsword"
				var id: String = main.tempering.heat("militia_longsword", 1)
				if id != "":
					main.tempering.pick(id, str(main.tempering.offer_of(id)["of"][0]))
			"talk":
				qs.on_talk(str(o["target"]))
			"house":
				for k in int(o["count"]):
					main.house._did(str(o["target"]))
			"visit":
				for l in main.wd.landmarks:
					if str(l["id"]) == str(o["target"]):
						main.P.x = (float(l["x"]) + 0.5) * main.wd.C
						main.P.z = (float(l["y"]) + 0.5) * main.wd.C
		qs._check_visit()
	main.crypt.level = 0


func _placing() -> void:
	var it = main.items
	_be("warrior", 39)
	main.quests = {}
	_wear(5)   # a set whose bonuses leave armor alone
	cb.now += 100.0
	en.place("thanes_edge")
	_ok(en.placed.is_empty(), "an unlearned enchantment can't be placed")
	_learn_all()
	_ok(en.waiting().size() == 4, "one for each empty slot is waiting to be placed")
	main.lessons.reset()
	_ok(main.lessons._due("enchant") and main.lessons.words(main.lessons._card("enchant")).contains("Barrow March[/b], for your boots"), "the card names one and what it goes on")
	var hp: float = main.P.armor
	en.place("stonefoot")
	_ok(en.waiting().size() == 3 and not en.waiting().any(func(e): return e["slot"] == "feet"), "the boots have theirs")
	_ok(is_equal_approx(main.P.armor, hp * 1.1), "Stonefoot gives 10%% armor: %.1f from %.1f" % [main.P.armor, hp])
	en.place("barrow_march")
	_ok(en.placed.size() == 1 and is_equal_approx(main.P.armor, hp), "the second on the boots takes the first one's place")
	en.place("thanes_edge")
	_ok(main.P.m["root"].get_meta("weapon_node").find_children("*", "MeshInstance3D", true, false).any(func(m): return m.material_overlay != null)
		or main.P.m["root"].get_meta("weapon_node").get("material_overlay") != null, "an enchanted weapon glows")
	var tip: String = it.ui.tip_bb(str(it.equip["mainhand"]))
	_ok(tip.contains("Enchanted: Thane's Edge"), "the tooltip names the enchantment")
	# saving and loading
	var sv: Dictionary = JSON.parse_string(JSON.stringify(en.to_save()))
	en.from_save(sv)
	_ok(en.placed.size() == 2, "placed enchantments survive a save")
	en.from_save({"thanes_edge": "worn_sword", "ember_heart": it.equip["feet"], "ghost_step": it.equip["feet"]})
	_ok(en.placed.is_empty(), "a save can't place on lost gear, the wrong slot or another class's")
	en.from_save(null)
	# taken off, it stops working; sold, it comes back
	en.place("thanes_edge")
	var sword := str(it.equip["mainhand"])
	it.unequip("mainhand")
	_ok(en.active().is_empty() and en.placed.size() == 1, "gear in the bags keeps its enchantment, which rests")
	for i in it.bags.size():
		if it.bags[i] != null and it.bags[i]["id"] == sword:
			it.sell(i)
			break
	_ok(en.placed.is_empty(), "selling the piece frees the enchantment")
	_wear(4)
	cb.now = 1000.0
	main.P.combat_t = 1000.0
	en.place("thanes_edge")
	_ok(en.placed.is_empty(), "not in a fight")
	main.P.combat_t = -100.0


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


func _effects() -> void:
	var row = load("res://scripts/status_row.gd").new(main)
	var P = main.P
	var li: Dictionary = main.wd.cr["level_info"][0]
	var at: Vector3 = main.wd.ct(float(li["start"][0]), float(li["start"][1]))
	for cls in CLASSES:
		_be(cls, 30)
		_learn_all()
		_wear(4)
		P.x = at.x
		P.z = at.z
		for e in en.of_class():
			var id := str(e["id"])
			P.combat_t = -100.0
			en.reset()
			en._changed()
			var before := [P.max_hp, main.talents.mod("speed"), main.talents.mod("healing"), main.talents.mod("crit"), main.talents.mod("low_dr"), P.armor, P.wdmg]
			en.place(id)
			_ok(en.active().size() == 1, id + " can be placed")
			if e.has("mods"):
				var after := [P.max_hp, main.talents.mod("speed"), main.talents.mod("healing"), main.talents.mod("crit"), main.talents.mod("low_dr"), P.armor, P.wdmg]
				_ok(before != after, id + " changes a number")
				continue
			var pr: Dictionary = e["proc"]
			_clear_foes()
			var a = _foe()
			var b = _foe(1.0)
			P.hp = P.max_hp * (0.3 if pr["on"] == "low" or pr.has("heal_pct") else 1.0)
			P.rage = 0.0
			P.buffs = []
			var hp0: float = P.hp
			var hits := 0
			for i in 200:
				en.cds = {}
				var b0: float = b.hp
				var a0: float = a.hp
				match str(pr["on"]):
					"hit", "crit":
						cb.deal(P, a, 100.0)
					"hurt", "low":
						cb.deal(a, P, 1.0)
					"heal":
						cb.heal(P, 1.0, P)
					"kill":
						en.on_kill(a)
				var did := false
				if pr.has("damage"):
					did = b.hp < b0 if pr.has("radius") else a0 - a.hp > 100.0
				if pr.has("dot"):
					did = a.buffs.any(func(x): return x.has("dot"))
				if pr.has("slow"):
					did = a.buffs.any(func(x): return x.has("slow"))
				if pr.has("root"):
					did = cb.rooted(a)
				if pr.has("absorb_pct"):
					did = P.buffs.any(func(x): return x.has("absorb"))
				if pr.has("heal_pct"):
					did = P.hp > hp0
				if pr.has("resource") or pr.has("resource_pct"):
					did = P.rage > 0.0
				if pr.has("more") or pr.has("haste"):
					did = P.buffs.any(func(x): return x.has("more") or x.has("haste"))
				if did:
					hits += 1
					break
			_ok(hits > 0, id + " happens")
			if pr.has("dot") or pr.has("slow") or pr.has("root") or pr.has("absorb_pct"):
				var who = P if pr.has("absorb_pct") else a
				_ok(row.effects(who).any(func(x): return x["name"] == e["name"] and x["tex"] != null), id + " shows its icon")
			# its wait holds: straight after, nothing more
			if float(pr.get("cd", 0.0)) > 0.0:
				_ok(float(en.cds.get(id, 0.0)) == float(pr["cd"]), id + " waits its %s seconds" % str(pr["cd"]))
			if pr.has("dot"):
				var h0: float = a.hp
				for i in 45:
					cb._tick_buffs(a, 0.1)
				_ok(a.hp < h0, id + " burns over time")
	_clear_foes()
	row.free()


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
		en.cds = {}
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
			P.hp = full * 0.6   # held here, so a heal counts and nobody dies
			t += 0.05
		lost += hurt / full
		secs += t
	return [lost / N, secs / N]


## Someone at the door of a section: with the last section's set, with that and the enchantments
## taught so far, and with the enchantments but one set behind. Health is held at 60%, so what only
## happens near death (Penitent's Veil, Slipchain) is not in these numbers. Runs differ by a few percent.
func _power() -> void:
	var kits := {"warrior": ["strike"], "arcanist": ["blast", "bolt"], "stalker": ["evis", "cut"], "cleric": ["smite"]}
	var types := {4: "gaol_skeleton", 7: "deep_goblin", 10: "palace_guard", 13: "ember_dead"}
	var levels := {4: 12, 7: 20, 10: 28, 13: 35}
	for cls in kits:
		if only != "" and only != cls:
			continue
		for fl in types:
			var sec: int = (fl - 1) / 3
			_be(cls, levels[fl])
			_wear(sec)
			_quiet()
			var plain := _duel(fl, types[fl], kits[cls])
			_put_best(sec)
			var worn := _duel(fl, types[fl], kits[cls])
			_wear(sec - 1) if sec > 1 else _bare()
			_put_best(sec)
			var behind := _duel(fl, types[fl], kits[cls])
			print("[ench] %s, floor %d: set %d%% of health a fight (%.0f s); set and enchantments %d%% (%.0f s); enchantments, one set behind %d%% (%.0f s)" % [
				cls, fl, plain[0] * 100, plain[1], worn[0] * 100, worn[1], behind[0] * 100, behind[1]])
			_ok(worn[0] < plain[0] * 1.05, "%s floor %d: enchantments help" % [cls, fl])
			_ok(behind[0] > plain[0] * 1.25, "%s floor %d: enchantments can't stand in for a set" % [cls, fl])


func _quiet() -> void:
	_clear_foes()
	main.P.combat_t = -1000.0


func _bare() -> void:
	en.reset()
	main.items.reset_new(main.p_class)
	main.items._refresh_stats()


## Places the newest enchantment for each slot among those the first sections teach.
func _put_best(sections: int) -> void:
	_quiet()
	_learn_all()
	for e in en.of_class():
		if int(main.qs.by_id[str(e["quest"])].get("section", 1)) <= sections and main.items.equip.has(e["slot"]):
			en.place(str(e["id"]))
