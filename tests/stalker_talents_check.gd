extends SceneTree
## Stalker check: the retired Ranger, dual wielding, old saves, both branches and every ability of
## theirs, boss powers, set weapon drops, and real fights that compare the branches.
## Prints [stk] lines; exit code 1 if something fails.
const FULL := {
	"gladiator": ["lean_muscle", "cheap_blow", "second_skin", "wide_fan", "quick_breath", "off_hand_drill", "answer_in_kind", "roar_of_the_crowd", "unstoppable"],
	"assassin": ["honed_blades", "open_veins", "practiced_cut", "clean_finish", "cold_eye", "strong_brew", "dipped_caltrops", "choking_cloud", "deadly_dose"]}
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
		print("[stk] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.hud.sel_class = "stalker"
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		# each part says it reached its end, so a script error half-way can't pass as success
		var parts := [_ranger, _hands, _tree, _gladiator, _assassin, _powers, _drops, _compare]
		for p in parts:
			p.call()
		_ok(done == parts.size(), "%d of %d parts ran to the end" % [done, parts.size()])
		print("[stk] ", "PASS" if fails == 0 else "%d FAILED" % fails)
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


## Puts on a whole crypt set, with the weapons of one branch ("" and "assassin" use daggers).
func _wear(section: int, spec: String) -> void:
	var it = main.items
	it._empty_bags()
	it.equip = {}
	for id in it.defs:
		var d: Dictionary = it.defs[id]
		if int(d.get("section", 0)) == section and "stalker" in d["classes"] and (not d.has("specs") or spec in d["specs"]):
			for i in 2 if d.get("pair", false) else 1:
				it.equip[it.slot_for(id)] = id
	it._refresh_stats()


func _buy(id: String) -> void:
	main.combat.now += 100.0
	for r in main.talents.rows():
		for o in r["options"]:
			if o["id"] == id:
				main.talents.pick(r, id)


func _spec(id: String, lv: int) -> void:
	_be("stalker", lv)
	main.talents.choose_spec(id)
	_wear(2, id)
	main.P.rage = 100.0


func _use(id: String) -> void:
	main.P.gcd = 0.0
	main.P.cds = {}
	main.P.rage = 100.0
	main.combat.use_ability(id)


func _mob(type: String = "gaol_skeleton", lv: int = 20, off: float = -0.8):
	var li: Dictionary = main.wd.cr["level_info"][3]
	var at: Vector3 = main.wd.ct(float(li["start"][0]), float(li["start"][1]))
	main.P.x = at.x
	main.P.z = at.z
	var m = main.combat.spawn_mob(type, [float(main.wd.CT0) + float(li["start"][0]), float(main.wd.CZ0) + float(li["start"][1]) + off, lv, lv])
	main.crypt._floor_toughness(m)
	m.x = m.hx   # spawning shifts it by up to half a yard, which would make the reach checks a matter of luck
	m.z = m.hz
	return m


## The icon under e's health bar with this name must be there, painted, of the right kind and number.
func _icon(e, nm: String, good: bool, n: int = 1, words: String = "") -> void:
	var got: Array = main.hud.pf_status.effects(e).filter(func(s): return s["name"] == nm)
	_ok(got.size() == 1 and got[0]["tex"] != null and got[0]["good"] == good and got[0]["n"] == n and (words == "" or words in got[0]["text"]), "%s (%s) should show as an icon: %s" % [nm, words, got])


func _clear() -> void:
	for m in main.combat.mobs.duplicate():
		main.ents.erase(m)
		m.m["root"].queue_free()
	main.combat.mobs.clear()
	main.P.target = null
	main.P.auto = null
	main.P.buffs = []


func _ranger() -> void:
	var cb = main.combat
	_ok(not "ranger" in cb.class_ids() and cb.class_ids().size() == 4, "the title screen should offer four classes")
	main.hud.set_title_class("ranger")
	_ok(main.hud.sel_class == "warrior", "an old Ranger save must not offer the class for a new character")
	# a Ranger save still loads and fights
	_be("ranger", 12)
	main.items.from_save({"bags": [["yew_longbow", 1]], "equip": {"mainhand": "gravewind_longbow"}, "money": 5})
	main.refresh_gear_look()
	_ok(cb.cls_id == "ranger" and main.items.equip["mainhand"] == "gravewind_longbow" and cb.kit.size() == 7, "a Ranger save should load whole")
	_ok("yew_longbow" in main.items.for_class(["yew_longbow"]), "a Ranger should still find bows")
	_clear()
	var m = _mob("gaol_skeleton", 12, -6.0)
	main.P.target = m
	_use("quick")
	_ok(m.hp < m.max_hp, "a Ranger should still be able to shoot")
	_be("stalker", 12)
	_ok(main.items.for_class(["yew_longbow", "dawn_mace"]) == ["dawn_mace"], "nobody else should find bows")
	for r in main.party.data["roster"]:
		_ok(str(r["class"]) in cb.class_ids(), str(r["name"]) + " is of a class that is gone")
	done += 1


func _hands() -> void:
	var it = main.items
	_be("stalker", 30)
	it.reset_new("stalker")
	it._refresh_stats()
	_ok(it.equip.get("mainhand") == "rusty_dirks" and it.equip.get("offhand") == "rusty_dirks", "a new Stalker should hold two dirks")
	_ok(main.P.has_meta("off"), "the off hand should have its own swing")
	# better weapons fill the hands one after the other
	it._empty_bags()
	it.add("gravewind_sword", 1)
	it.use_bag(0)
	it.add("gravewind_sword", 1)
	for i in it.bags.size():
		if it.bags[i] != null and it.bags[i]["id"] == "gravewind_sword":
			it.use_bag(i)
	_ok(it.equip["mainhand"] == "gravewind_sword" and it.equip["offhand"] == "gravewind_sword" and it.count("rusty_dirks") == 2, "two swords should replace both dirks")
	var sv: Dictionary = JSON.parse_string(JSON.stringify(it.to_save()))
	it.from_save(sv)
	_ok(it.equip["offhand"] == "gravewind_sword", "the off hand should survive a save")
	it.unequip("offhand")
	sv = JSON.parse_string(JSON.stringify(it.to_save()))
	it.from_save(sv)
	_ok(not it.equip.has("offhand"), "an empty off hand should stay empty in a new save")
	# a shield, and a two-handed weapon
	it.add("oathchain_shield", 1)
	for i in it.bags.size():
		if it.bags[i] != null and it.bags[i]["id"] == "oathchain_shield":
			it.use_bag(i)
	_ok(not it.equip.has("offhand") and it.count("oathchain_shield") == 1, "a Stalker can't take up a shield: it is heavy armor")
	it.remove("oathchain_shield", 1)
	it.equip["offhand"] = "oathchain_shield"   # worn anyway (as by a save from before armour weights)
	it._refresh_stats()
	_ok(it.off_weapon().is_empty() and not main.P.has_meta("off"), "a shield is not a second weapon")
	it.equip.erase("offhand")
	it._refresh_stats()
	it.add("gravewind_sword", 1)
	for i in it.bags.size():
		if it.bags[i] != null and it.bags[i]["id"] == "gravewind_sword":
			it.use_bag(i)
	it.add("oathchain_greatsword", 1)
	for i in it.bags.size():
		if it.bags[i] != null and it.bags[i]["id"] == "oathchain_greatsword":
			it.use_bag(i)
	_ok(it.equip["mainhand"] == "oathchain_greatsword" and not it.equip.has("offhand"), "a two-handed weapon should empty the off hand")
	# a save from before: the pair of knives becomes two daggers
	it.from_save({"bags": [], "equip": {"mainhand": "gravewind_knives"}, "money": 0})
	_ok(it.equip.get("offhand") == "gravewind_knives", "an old pair of knives should fill both hands")
	# other classes hold one weapon
	_be("warrior", 30)
	it.from_save({"bags": [], "equip": {"mainhand": "worn_sword", "offhand": "worn_sword"}, "money": 0})
	_ok(not it.equip.has("offhand") and it.slot_for("worn_sword") == "mainhand", "a Warrior can't hold two swords")
	done += 1


func _tree() -> void:
	var t = main.talents
	var ids := {}
	for cls in t.data["trees"]:
		var seen := {}
		var tr: Dictionary = t.data["trees"][cls]
		var rows: Array = tr["trunk"].duplicate()
		for sp in tr["specs"]:
			rows += tr["specs"][sp]["rows"]
		for r in rows:
			_ok(r["options"].size() == 2, "every row should offer two talents")
			for o in r["options"]:
				_ok(not seen.has(o["id"]), "%s: talent %s is there twice" % [cls, o["id"]])
				seen[o["id"]] = true
	for sp in FULL:
		_be("stalker", 50)
		t.choose_spec(sp)
		for id in FULL[sp]:
			_buy(id)
		_ok(t.waiting() == 0 and t.picks.size() == 9, "%s: all nine rows should be picked, not %d" % [sp, t.picks.size()])
		var sv: Dictionary = JSON.parse_string(JSON.stringify(t.to_save()))
		t.from_save(sv, 50)
		_ok(t.spec == sp and t.picks.size() == 9, sp + " should survive a save")
		# every talent of the trunk and this branch must find the ability it changes on the bar
		for r in t.rows():
			for o in r["options"]:
				for a in o.get("abil", {}):
					_ok(a in main.combat.kit, "%s changes %s, which a %s doesn't have" % [o["id"], a, sp])
		main.talent_ui.toggle()
		main.talent_ui.toggle()
	done += 1


func _gladiator() -> void:
	var cb = main.combat
	var t = main.talents
	var P = main.P
	_spec("gladiator", 30)
	_ok(cb.kit == ["cut", "garrote", "jab", "fan", "crossguard", "evis", "net", "twinstrike", "thumbs_down"], "Gladiator bar is " + str(cb.kit))
	_ok(t.gear_ok(), "two swords should do for a Gladiator")
	_clear()
	var m = _mob()
	var m2 = _mob("gaol_skeleton", 20, -2.6)
	m.max_hp = 1.0e6
	m.hp = 1.0e6
	P.target = m
	for i in 12:
		t.on_auto(m)
	_ok(t.momentum() == 10 and is_equal_approx(t.haste(), 1.2) and is_equal_approx(t.in_mult(true), 0.9), "Momentum should stop at 10 (haste %.2f, taken %.2f)" % [t.haste(), t.in_mult(true)])
	_icon(P, "Momentum", true, 10, "20% faster")
	cb._tick_buffs(P, 6.1)
	_ok(t.momentum() == 0, "Momentum should fade")
	var h: float = m.hp
	_use("twinstrike")
	_ok(m.hp < h and t.momentum() == 3, "Twinstrike should hit and build 3 Momentum")
	_use("net")
	_ok(cb.rooted(m) and not cb.stunned(m) and not cb.rooted(m2), "Net should hold the target only")
	_icon(m, "Held in place", false, 1, str(cb.abil["net"]["name"]))
	m.buffs = []
	_buy("wide_net")
	_use("net")
	_ok(cb.rooted(m2), "Wide Net should catch the other one too")
	# crossguard: half damage, and a blow back
	P.buffs = []
	_use("crossguard")
	_icon(P, str(cb.abil["crossguard"]["name"]), true, 1, "Strikes back")
	h = m.hp
	P.hp = P.max_hp
	cb.deal(m, P, 10.0)
	_ok(m.hp < h, "Crossguard should strike back")
	h = m.hp
	cb._ticking = true
	cb.deal(m, P, 10.0)
	cb._ticking = false
	_ok(m.hp == h, "a bleed should not be answered")
	# thumbs down
	_use("thumbs_down")
	_ok(P.rage == 100.0, "Thumbs Down should need a weak target")
	m.hp = 1.0
	_use("thumbs_down")
	_ok(m.dead and P.rage == 100.0, "a killing Thumbs Down should give its Energy back")
	# the off hand swings by itself in a fight
	_clear()
	m = _mob()
	m.max_hp = 1.0e6
	m.hp = 1.0e6
	m.dmg = 0.0
	P.auto = m
	P.swing = 1.0e9
	P.swing_off = 0.0
	h = m.hp
	cb.tick(0.05)
	_ok(m.hp < h and P.swing_off > 1.0, "the off hand should swing on its own")
	# daggers in both hands still count as two weapons; one weapon does not
	main.items.unequip("offhand")
	_ok(not t.gear_ok(), "one weapon is not enough")
	t.gain_momentum(1)
	P.buffs = []
	t.gain_momentum(1)
	_ok(t.momentum() == 0, "no Momentum with one weapon")
	done += 1


func _assassin() -> void:
	var cb = main.combat
	var t = main.talents
	var P = main.P
	_spec("assassin", 30)
	_ok(cb.kit == ["cut", "garrote", "jab", "fan", "evasion", "evis", "caltrops", "rouse", "snare"], "Assassin bar is " + str(cb.kit))
	_clear()
	var m = _mob()
	var m2 = _mob("gaol_skeleton", 20, -1.6)
	for x in [m, m2]:
		x.max_hp = 1.0e6
		x.hp = 1.0e6
	P.target = m
	_use("rouse")
	_ok(P.rage == 100.0, "Rouse Venom should need venom")
	_use("cut")
	_ok(cb.venom_on(m) == 1, "Sly Cut should leave a dose")
	for i in 7:
		t.on_auto(m)
	_ok(cb.venom_on(m) == 5, "venom should stop at 5 doses, not %d" % cb.venom_on(m))
	_icon(m, "Poisoned", false, 5)
	var h: float = m.hp
	for i in 45:
		cb._tick_buffs(m, 0.05)
	_ok(m.hp < h, "venom should hurt")
	h = m.hp
	_use("rouse")
	_ok(m.hp < h and cb.venom_on(m) == 0, "Rouse Venom should spend the doses")
	# caltrops
	_buy("dipped_caltrops")
	m.buffs = []
	m2.buffs = []
	h = m.hp
	_use("caltrops")
	_ok(cb.zones.size() == 1, "caltrops should lie on the ground")
	for i in 45:
		cb._tick_zones(0.05)
	_ok(m.hp < h and m2.hp < 1.0e6 and cb.speed_mult(m) == 0.5 and cb.venom_on(m) == 1, "caltrops should slow, hurt and poison")
	_icon(m, "Slowed", false, 1, str(cb.abil["caltrops"]["name"]))
	for i in 200:
		cb._tick_zones(0.05)
	_ok(cb.zones.is_empty(), "caltrops should run out")
	# the trap waits for somebody to step on it
	_clear()
	_use("snare")
	cb._tick_zones(0.05)
	_ok(cb.zones.size() == 1, "the trap should wait")
	_use("snare")
	_ok(cb.zones.size() == 1, "only one trap at a time")
	m = _mob("gaol_skeleton", 20, 0.0)
	m2 = _mob("gaol_skeleton", 20, -1.6)
	cb._tick_zones(0.05)
	_ok(cb.zones.is_empty() and cb.rooted(m) and not cb.rooted(m2) and cb.venom_on(m) == 3 and cb.venom_on(m2) == 3, "the trap should hold one and poison both")
	_icon(m, "Held in place", false, 1, str(cb.abil["snare"]["name"]))
	_icon(m, "Poisoned", false, 3)
	# numbing and contagion
	_buy("numbing_brew")
	P.hp = 1.0e8
	var hurt := [0.0, 0.0]
	for k in 2:
		for i in 3000:   # enough blows that lucky critical hits even out
			var h1: float = P.hp
			cb.deal(m, P, 1000.0)
			hurt[k] += h1 - P.hp
		cb._clear_venom(m)
	_ok(absf(hurt[0] / hurt[1] - 0.82) < 0.02, "three doses with Numbing Brew should take off 18%% (4%% from the venom and 2%% from the brew each), not %.3f" % (1.0 - hurt[0] / hurt[1]))
	P.hp = P.max_hp
	_buy("contagion")
	cb._clear_venom(m2)
	cb.add_threat(m2, P, 1.0)
	cb.add_venom(m, 4)
	m.tag = "p"
	cb.kill(m)
	_ok(cb.venom_on(m2) == 4, "Contagion should carry the venom over")
	# swords won't do
	_wear(2, "gladiator")
	_ok(not t.gear_ok(), "an Assassin needs daggers")
	cb._clear_venom(m2)
	t.on_auto(m2)
	_ok(cb.venom_on(m2) == 0, "no venom on swords")
	done += 1


func _powers() -> void:
	var cb = main.combat
	var t = main.talents
	var P = main.P
	for b in t.data["trees"]["stalker"]["boss_powers"]:
		for sp in FULL:
			_spec(sp, 30)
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
				for a in o.get("abil", {}):
					_ok(a in cb.kit, "%s changes %s, which a %s doesn't have" % [o["id"], a, sp])
				_clear()
				var m = _mob()
				var m2 = _mob("gaol_skeleton", 20, -1.6)
				P.target = m
				match str(o["id"]):
					"chained_jab":
						_use("jab")
						_ok(cb.stunned(m) and cb.rooted(m2), "Shackle should hold the others")
					"fire_in_the_wound":
						_use("evis")
						_ok(m2.hp < m2.max_hp, "Fire in the Wound should burn the others")
					"dragon_knives":
						_use("fan")
						_ok(m2.buffs.any(func(x): return x["id"] == "fan" and x.has("dot")), "Hellfire should leave them burning")
	done += 1


func _drops() -> void:
	var it = main.items
	for sp in ["", "gladiator", "assassin"]:
		_be("stalker", 35)
		if sp != "":
			main.talents.choose_spec(sp)
		for sec in [1, 2, 3, 4]:
			it._empty_bags()
			it.equip = {}
			for r in 40:
				for t in it.data["loot"]:
					var sd: Dictionary = it.data["loot"][t].get("set_drop", {})
					if not sd.is_empty() and int(sd["section"]) == sec:
						for id in it.set_pool(sd).slice(0, 1):
							it.add(id, 1)
			var kinds: Array = []
			for s in it.bags:
				if s != null and it.item(s["id"])["piece"] == "weapon":
					kinds.append(it.item(s["id"])["wkind"])
			var want := "sword" if sp == "gladiator" else "dagger"
			_ok(kinds == [want, want] and it.bag_size() - it.free_slots() == 12, "%s section %d: weapons %s, %d pieces" % [sp, sec, str(kinds), it.bag_size() - it.free_slots()])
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
		P.rage = cb.rage_max()
		P.swing_off = 0.9
		P.hp = P.max_hp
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
				if a.has("venom_burst") and cb.venom_on(P.target) < 5:
					continue
				if k in ["fan", "caltrops"] and alive.size() < 2:
					continue
				if k == "crossguard" and P.hp > P.max_hp * 0.8:
					continue
				if k == "garrote" and P.target.buffs.any(func(x): return x["id"] == "garrote"):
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
			for sp in ["", "gladiator", "assassin"]:
				_be("stalker", step[2])
				if sp != "":
					main.talents.choose_spec(sp)
					for id in FULL[sp]:
						_buy(id)
				_wear(step[3], sp)
				var order: Array = {"": ["fan", "evis", "garrote", "cut"], "gladiator": ["crossguard", "thumbs_down", "twinstrike", "fan", "evis", "cut"], "assassin": ["caltrops", "rouse", "fan", "evis", "garrote", "cut"]}[sp]
				res[sp] = _fight(step[0], step[1], count, order)
			print("[stk] floor %d, level %d, %d at once: no talents %d%% lost in %.0f s | Gladiator %d%% in %.0f s | Assassin %d%% in %.0f s" % [step[0], step[2], count,
				res[""][0] * 100, res[""][1], res["gladiator"][0] * 100, res["gladiator"][1], res["assassin"][0] * 100, res["assassin"][1]])
			_ok(res["gladiator"][0] < res[""][0], "a Gladiator should lose less than a plain Stalker")
			_ok(res["assassin"][1] < res[""][1], "an Assassin should kill faster than a plain Stalker")
	done += 1
