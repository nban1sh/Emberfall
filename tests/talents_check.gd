extends SceneTree
## Talent check: rows, saves, specializations, every new ability, the boss powers, set
## weapon drops, and real fights that compare a Bulwark, a Reaver and a warrior without talents.
## Prints [tal] lines; exit code 1 if something fails.
const FULL := {
	"bulwark": ["thick_skin", "battle_rhythm", "braced", "second_breath", "unbroken", "shield_mastery", "mending_resolve", "ring_of_iron", "full_measure"],
	"reaver": ["sharpened_edge", "battle_rhythm", "heavy_hand", "wide_arc", "killing_edge", "cruel_steel", "bitter_edge", "red_harvest", "blood_frenzy"]}
var main
var f := 0
var fails := 0
var done := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[tal] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		main.sets.data["sets"] = {}   # armour set bonuses would blur the numbers; armor_sets_check.gd has those
		# each part says it reached its end, so a script error half-way can't pass as success
		var parts := [_picking, _saves, _bulwark, _reaver, _powers, _drops, _compare, _spam]
		for p in parts:
			p.call()
		_ok(done == parts.size(), "%d of %d parts ran to the end" % [done, parts.size()])
		print("[tal] ", "PASS" if fails == 0 else "%d FAILED" % fails)
		quit(1 if fails > 0 else 0)
	return false


func _be(cls: String, lv: int) -> void:
	lv = main.combat.level_for_power(lv)   # the checks give levels on the old curve (classes.json power_curve)
	main.p_class = cls
	main.talents.reset()
	main.P.dead = false
	main.P.lv = lv
	main.combat.set_class(cls)
	main.combat.init_player(main.P, lv, 0)
	main.P.buffs = []
	main.P.cds = {}
	main.P.gcd = 0.0
	main.combat.now += 100.0
	main.talents.guard_cd = 0.0
	main.talents.ember_cd = 0.0


func _wear(section: int, great: bool) -> void:
	var it = main.items
	it._empty_bags()
	it.equip = {}
	for id in it.defs:
		var d: Dictionary = it.defs[id]
		if int(d.get("section", 0)) == section and "warrior" in d["classes"] and str(d["piece"]) not in (["weapon", "shield"] if great else ["great"]):
			it.equip[it.slot_for(id)] = id
	it._refresh_stats()


func _buy(id: String) -> void:
	main.combat.now += 100.0
	for r in main.talents.rows():
		for o in r["options"]:
			if o["id"] == id:
				main.talents.pick(r, id)


func _spec(id: String, lv: int) -> void:
	_be("warrior", lv)
	main.talents.choose_spec(id)
	_wear(2, id == "reaver")


func _mob(type: String = "gaol_skeleton", lv: int = 20, off: float = -0.8):
	var li: Dictionary = main.wd.cr["level_info"][3]
	var at: Vector3 = main.wd.ct(float(li["start"][0]), float(li["start"][1]))
	main.P.x = at.x
	main.P.z = at.z
	var m = main.combat.spawn_mob(type, [float(main.wd.CT0) + float(li["start"][0]), float(main.wd.CZ0) + float(li["start"][1]) + off, lv, lv])
	main.crypt._floor_toughness(m)
	return m


func _clear() -> void:
	for m in main.combat.mobs.duplicate():
		main.ents.erase(m)
		m.m["root"].queue_free()
	main.combat.mobs.clear()
	main.P.target = null
	main.P.auto = null
	main.P.buffs = []


func _picking() -> void:
	var t = main.talents
	_be("warrior", 1)
	_ok(t.waiting() == 1, "level 1 should have one row open")
	var hp0: float = main.P.max_hp
	_buy("thick_skin")
	_ok(t.picks.has("thick_skin") and main.P.max_hp > hp0, "Thick Skin should raise health")
	_buy("sharpened_edge")
	_ok(not t.picks.has("sharpened_edge"), "only one talent a row")
	_buy("long_charge")
	_ok(not t.picks.has("long_charge"), "row 2 should be shut at level 1")
	t.choose_spec("bulwark")
	_ok(t.spec == "", "no specialization before level 10")
	for r in t.tree()["trunk"] + t.tree()["specs"]["bulwark"]["rows"] + t.tree()["specs"]["reaver"]["rows"]:
		_ok(r["options"].size() == 2, "every row should offer two talents")
	for sp in FULL:
		_be("warrior", 50)
		t.choose_spec(sp)
		t.choose_spec("reaver" if sp == "bulwark" else "bulwark")
		_ok(t.spec == sp, "the other branch should be shut once one is taken")
		for id in FULL[sp]:
			_buy(id)
		_ok(t.waiting() == 0 and t.picks.size() == 9, "%s: all nine rows should be picked, not %d" % [sp, t.picks.size()])
	# respec: costs money, gives everything back
	main.items.money = 0
	t.respec()
	_ok(t.spec != "", "a respec without money should be refused")
	main.items.money = 100000
	t.respec()
	_ok(t.spec == "" and t.picks.is_empty() and main.items.money == 100000 - roundi(main.combat.power(main.P.lv)) * 10, "a respec at the top should cost 10 silver a power and clear it all")
	_ok(main.combat.kit.size() == 7, "the action bar should be back to seven")
	# a fight blocks changes
	_be("warrior", 5)
	main.P.combat_t = main.combat.now
	t.pick(t.rows()[0], "thick_skin")
	_ok(t.picks.is_empty(), "no spending in a fight")
	done += 1


func _saves() -> void:
	var t = main.talents
	_be("warrior", 50)
	t.slain = {"gaoler": true}
	t.choose_spec("reaver")
	for id in FULL["reaver"]:
		_buy(id)
	main.combat.now += 100.0
	t.choose_power("gaoler", "shackle")
	t.choose_power("skrag", "ember_blood")
	_ok(t.powers == {"gaoler": "shackle"}, "a power needs its boss beaten first")
	var sv: Dictionary = JSON.parse_string(JSON.stringify(t.to_save()))
	var before: Dictionary = t.picks.duplicate()
	t.from_save(sv, main.combat.level_for_power(50))
	_ok(t.picks == before and t.spec == "reaver" and t.powers == {"gaoler": "shackle"}, "talents should survive a save")
	t.from_save(sv, 5)
	_ok(t.spec == "" and t.picks.size() == t.tree()["trunk"].filter(func(r): return int(r["level"]) <= 5).size(), "a save with more than the level allows should be trimmed")
	t.from_save({"picks": ["thick_skin", "sharpened_edge", "nonsense"], "spec": "nope", "powers": {"skrag": "x"}, "slain": ["skrag"]}, 50)
	_ok(t.picks.keys() == ["thick_skin"] and t.spec == "" and t.powers.is_empty(), "a broken save should be cleaned")
	t.from_save(null, 50)
	_ok(t.picks.is_empty(), "an old save without talents should load")
	done += 1


func _bulwark() -> void:
	var cb = main.combat
	var t = main.talents
	var P = main.P
	_spec("bulwark", 30)
	_ok(cb.kit.slice(7) == ["retribution", "hold_line"] and "bash" in cb.kit, "Bulwark bar is " + str(cb.kit))
	_clear()
	var m = _mob()
	P.target = m
	cb.use_ability("retribution")
	_ok(float(P.cds.get("retribution", 0)) <= 0.0, "Retribution needs Resolve")
	cb.use_ability("hold_line")
	P.hp = 1.0e7
	for i in 4:
		cb.deal(m, P, 100.0)
	_ok(t.resolve == 4, "four sure blocks should give 4 Resolve, not %d" % t.resolve)
	for i in 5:
		cb.deal(m, P, 100.0)
	_ok(t.resolve == 5, "Resolve should stop at 5")
	var h: float = m.max_hp * 10.0
	m.hp = h
	P.gcd = 0.0
	cb.use_ability("retribution")
	var five: float = h - m.hp
	_ok(t.resolve == 0 and five > 0.0, "Retribution should spend all Resolve")
	P.gcd = 0.0
	P.cds = {}
	P.rage = 100.0
	cb.use_ability("bash")
	_ok(t.resolve == 1, "Pommel Strike should give 1 Resolve")
	# a block rate near 30%, less damage when blocked, and bleeds can't be blocked
	P.buffs = []
	t.resolve = 0
	var blocked := 0
	for i in 2000:
		if t.in_mult(true) < 1.0:
			blocked += 1
	_ok(blocked > 520 and blocked < 680, "block rate %.2f" % (blocked / 2000.0))
	_ok(is_equal_approx(t.in_mult(false), 1.0), "bleeds should not be blocked")
	# without the shield it all stops
	main.items.equip.erase("offhand")
	main.items._refresh_stats()
	_ok(is_equal_approx(t.in_mult(true), 1.0), "no shield, no block")
	t.resolve = 3
	P.gcd = 0.0
	P.cds = {}
	cb.use_ability("retribution")
	_ok(t.resolve == 3, "Retribution needs a shield")
	done += 1


func _reaver() -> void:
	var cb = main.combat
	var t = main.talents
	var P = main.P
	_spec("reaver", 30)
	_ok(cb.kit[2] == "pommel" and cb.kit[6] == "red_haze" and cb.kit.slice(7) == ["reave", "sever"], "Reaver bar is " + str(cb.kit))
	_ok(int(cb.abil["red_haze"]["level"]) == int(cb.class_data("warrior")["abilities"]["wall"]["level"]), "Red Haze should come when Ironclad did")
	P.hp = P.max_hp
	_ok(is_equal_approx(t.blood_bonus(), 0.0), "no Blood Price at full health")
	P.hp = P.max_hp * 0.2
	_ok(absf(t.blood_bonus() - 0.4) < 0.01, "Blood Price should be 40% at a fifth of health")
	_clear()
	var m = _mob()
	P.hp = P.max_hp
	P.target = m
	P.rage = 100.0
	m.dmg = 0.0
	cb.use_ability("sever")
	_ok(P.rage == 100.0, "Sever should need a weak target")
	cb.use_ability("reave")
	_ok(P.cast != null, "Reave should wind up")
	P.moving = true
	for i in 25:
		cb._tick_cast(0.05)
	P.moving = false
	_ok(m.hp < m.max_hp and P.hp < P.max_hp * 0.93, "Reave should land while moving and cost health")
	m.hp = m.max_hp * 0.2
	P.gcd = 0.0
	cb.use_ability("sever")
	_ok(m.hp < m.max_hp * 0.2, "Sever should land on a weak target")
	m = _mob()
	m.hp = 1.0e6
	P.hp = P.max_hp * 0.5
	cb.use_ability("red_haze")
	var h0: float = P.hp
	cb.deal(P, m, 200.0)
	_ok(P.hp > h0, "Red Haze should heal on damage")
	_buy("wide_arc")
	_ok(is_equal_approx(float(main.combat.cd["classes"]["warrior"]["abilities"]["sweep"]["radius"]), 3.6), "talents must not change the class data itself")
	done += 1


func _powers() -> void:
	var cb = main.combat
	var t = main.talents
	var P = main.P
	for b in t.tree()["boss_powers"]:
		_be("warrior", 30)
		_wear(2, false)
		_clear()
		var boss = _mob(str(b["boss"]), 30)
		boss.tag = "p"
		cb.kill(boss)
		_ok(t.slain.has(b["boss"]), "killing %s should unlock a power" % b["boss"])
		for o in b["options"]:
			t.powers = {}
			cb.now += 100.0
			t.choose_power(str(b["boss"]), str(o["id"]))
			_ok(str(t.powers.get(b["boss"], "")) == str(o["id"]), "could not take " + str(o["id"]))
			_clear()
			P.cds = {}
			P.gcd = 0.0
			P.rage = 100.0
			P.hp = P.max_hp
			var m = _mob()
			var m2 = _mob("gaol_skeleton", 20, -1.6)
			P.target = m
			var worked := false
			match str(o["id"]):
				"thanes_guard":
					P.hp = P.max_hp * 0.45
					t.on_hurt()
					worked = P.buffs.any(func(x): return x.has("absorb"))
				"hollow_crown":
					for i in 4:
						t.on_kill(m2)
					worked = absf(t.out_mult(m) - 1.24) < 0.01
				"shackle":
					cb._shackle(m)
					worked = cb.rooted(m) and cb.rooted(m2)
				"gaolers_due":
					var a: float = t.out_mult(m)
					cb.buff(m, {"id": "slow", "dur": 5.0, "slow": 0.5})
					worked = is_equal_approx(a, 1.0) and is_equal_approx(t.out_mult(m), 1.15)
				"eat_the_fire":
					P.hp = P.max_hp * 0.4
					cb._fought = cb.now   # in the crypt it needs a fight
					cb.use_ability("wind")
					worked = m.hp < m.max_hp and m2.hp < m2.max_hp and P.hp > P.max_hp * 0.6
				"ember_blood":
					cb._ember_blood(m)
					for i in 50:
						cb._tick_buffs(m, 0.05)
					worked = m.hp < m.max_hp
				"dragonfire":
					cb.use_ability("sweep")
					worked = m.hp < m.max_hp and m.buffs.any(func(x): return x.has("dot"))
				"heart_of_embers":
					cb.deal(m, P, 1.0e6)
					worked = not P.dead and absf(P.hp - P.max_hp * 0.4) < 2.0
					cb.deal(m, P, 1.0e6)
					worked = worked and P.dead
					P.dead = false
				"mourners_touch":
					var full: float = t.in_mult(false, m)
					t.on_auto(m)
					worked = m.buffs.any(func(x): return x.has("slow")) and is_equal_approx(t.in_mult(false, m), full - 0.06)
				"queens_command":
					cb.add_threat(m, P, 1.0)
					P.hp = P.max_hp * 0.35
					t.on_hurt()
					worked = cb.rooted(m)
			_ok(worked, "%s did not do its job" % o["id"])
	main.hud.show_death(false)
	done += 1


func _drops() -> void:
	var it = main.items
	for sp in ["bulwark", "reaver"]:
		_be("warrior", 35)
		main.talents.choose_spec(sp)
		for sec in [1, 2, 3, 4, 5]:
			it._empty_bags()
			it.equip = {}
			for r in 40:
				for t in it.data["loot"]:
					var sd: Dictionary = it.data["loot"][t].get("set_drop", {})
					if not sd.is_empty() and int(sd["section"]) == sec:
						for id in it.set_pool(sd).slice(0, 1):
							it.add(id, 1)
			var got: Array = []
			for s in it.bags:
				if s != null:
					got.append(it.item(s["id"])["piece"])
			_ok(got.has("great") == (sp == "reaver") and got.has("shield") == (sp == "bulwark") and got.size() == (11 if sp == "reaver" else 12), "%s section %d drops %s" % [sp, sec, str(got)])
	done += 1


## Pulls count plain creatures of a floor and fights them with a simple rotation.
## Returns [share of health lost, seconds].
func _fight(floor_n: int, type: String, count: int, order: Array) -> Array:
	var cb = main.combat
	var P = main.P
	var lost := 0.0
	var secs := 0.0
	var runs := 8
	var li: Dictionary = main.wd.cr["level_info"][floor_n - 1]
	var lv := int(round((float(li["mob_levels"][0]) + float(li["mob_levels"][1])) / 2.0))
	for i in runs:
		_clear()
		var at: Vector3 = main.wd.ct(float(li["start"][0]), float(li["start"][1]))
		P.x = at.x
		P.z = at.z
		P.dead = false
		P.cds = {}
		P.gcd = 0.0
		P.cast = null
		P.rage = 0.0
		P.hp = P.max_hp
		main.talents.resolve = 0
		main.talents.crown = 0
		var foes: Array = []
		for k in count:
			var m = cb.spawn_mob(type, [float(main.wd.CT0) + float(li["start"][0]) + 0.5 * k - 0.25 * (count - 1), float(main.wd.CZ0) + float(li["start"][1]) - 0.8, lv, lv])
			main.crypt._floor_toughness(m)
			cb.add_threat(m, P, 5.0)
			foes.append(m)
		var took := 0.0
		var t := 0.0
		while t < 240.0:
			var alive := foes.filter(func(x): return not x.dead)
			if alive.is_empty():
				break
			P.target = alive[0]
			P.auto = alive[0]
			for k in order:
				var a: Dictionary = cb.abil[k]
				if P.gcd > 0.0 or P.cast != null:
					break
				if float(P.cds.get(k, 0.0)) > 0.0 or P.rage < float(a.get("cost", 0)) or P.lv < int(a.get("level", 1)):
					continue
				if a.has("execute") and P.target.hp > P.target.max_hp * float(a["execute"]):
					continue
				if a.get("resolve_cost", false) and main.talents.resolve < 3:
					continue
				if k == "sweep" and alive.size() < 2:
					continue
				cb.use_ability(k)
			var h0: float = P.hp
			cb.tick(0.05)
			took += maxf(0.0, h0 - P.hp)
			# health may fall as low as a tenth, so Blood Price is seen working but nobody dies
			P.hp = maxf(P.hp, P.max_hp * 0.1)
			if P.dead:
				P.dead = false
				P.hp = P.max_hp * 0.1
			t += 0.05
		lost += took / P.max_hp
		secs += t
	return [lost / runs, secs / runs]


func _compare() -> void:
	for step in [[4, "gaol_skeleton", 12, 1], [7, "deep_goblin", 20, 2], [10, "palace_guard", 28, 3]]:
		for count in [1, 3]:
			var res := {}
			for sp in ["", "bulwark", "reaver"]:
				_be("warrior", step[2])
				if sp != "":
					main.talents.choose_spec(sp)
					for id in FULL[sp]:
						_buy(id)
				_wear(step[3], sp == "reaver")
				var order: Array = {"": ["sweep", "strike"], "bulwark": ["retribution", "bash", "sweep", "strike"], "reaver": ["sever", "reave", "sweep", "strike"]}[sp]
				res[sp] = _fight(step[0], step[1], count, order)
			print("[tal] floor %d, level %d, %d at once: no talents %d%% lost in %.0f s | Bulwark %d%% in %.0f s | Reaver %d%% in %.0f s" % [step[0], step[2], count,
				res[""][0] * 100, res[""][1], res["bulwark"][0] * 100, res["bulwark"][1], res["reaver"][0] * 100, res["reaver"][1]])
			_ok(res["bulwark"][0] < res[""][0], "a Bulwark should lose less than a plain warrior")
			_ok(res["reaver"][1] < res["bulwark"][1], "a Reaver should kill faster than a Bulwark")
	done += 1


## Pressing nothing but Sundering Strike must stay well behind using the whole kit (strike_sim.gd has every step).
func _spam() -> void:
	for sp in ["bulwark", "reaver"]:
		_spec(sp, 20)
		for id in FULL[sp]:
			_buy(id)
		var all: float = _fight(7, "deep_goblin", 1, ["retribution", "bash", "strike"] if sp == "bulwark" else ["sever", "reave", "bash", "strike"])[1]
		var only: float = _fight(7, "deep_goblin", 1, ["strike"])[1]
		print("[tal] %s, one goblin: the whole kit %.1f s, only Sundering Strike %.1f s" % [sp, all, only])
		_ok(only > all * 1.2, "%s: only pressing Sundering Strike should be clearly slower than the whole kit" % sp)
	done += 1
