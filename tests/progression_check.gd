extends SceneTree
## Crypt progression check: gear slots and armour sets, floor boss drops, the experience falloff in
## each section, and real duels against each section's creatures with and without the last set.
## Prints [prog] lines; exit code 1 if something fails.
const STAT := {"warrior": "str", "arcanist": "int", "ranger": "agi", "stalker": "agi", "cleric": "int"}
const PIECES := ["head", "back", "chest", "wrists", "hands", "legs", "feet", "neck", "ring_a", "ring_b"]
const FIGHT_FLOORS := [4, 7, 10, 13]
const FIGHT_LEVELS := {4: 12, 7: 20, 10: 28, 13: 36}
const DUELS := 6
var main
var f := 0
var fails := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[prog] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		_sets()
		_drops()
		_falloff()
		_few()
		_duels()
		print("[prog] ", "PASS" if fails == 0 else "%d FAILED" % fails)
		quit(1 if fails > 0 else 0)
	return false


func _be(cls: String, lv: int) -> void:
	lv = main.combat.level_for_power(lv)   # the checks give levels on the old curve (classes.json power_curve)
	main.p_class = cls
	main.combat.set_class(cls)
	main.P.dead = false
	main.combat.init_player(main.P, lv, 0)


## Whether a character without a specialization gets this set piece.
func _mine(d: Dictionary) -> bool:
	return not d.has("specs") or "" in d["specs"]


func _wear(section: int) -> void:
	var it = main.items
	it._empty_bags()
	it.equip = {}
	if section > 0:
		for id in it.defs:
			var d: Dictionary = it.defs[id]
			if int(d.get("section", 0)) == section and main.p_class in d["classes"] and d["piece"] != "great" and _mine(d):
				for i in 2 if d.get("pair", false) else 1:
					it.equip[it.slot_for(id)] = id
	else:
		it.reset_new(main.p_class)
	it._refresh_stats()


func _sets() -> void:
	var it = main.items
	for cls in STAT:
		for sec in [1, 2, 3, 4, 5]:
			var got := []
			for id in it.defs:
				var d: Dictionary = it.defs[id]
				if int(d.get("section", 0)) == sec and cls in d["classes"] and _mine(d):
					got.append(d["piece"])
					_ok(d["stats"].has(STAT[cls]), id + " lacks its main stat")
			for p in PIECES + ["weapon"]:
				_ok(got.count(p) == 1, "%s section %d has %d of %s" % [cls, sec, got.count(p), p])
	_be("warrior", 50)
	_wear(1)
	_ok(it.equip.size() == 12, "a full set fills %d of 12 slots" % it.equip.size())
	# rings: both fingers, and a better ring replaces the worse one
	it.add("oathchain_signet", 1)
	it.use_bag(0)
	it.add("oathchain_oathring", 1)
	for i in it.bags.size():
		if it.bags[i] != null and it.bags[i]["id"] == "oathchain_oathring":
			it.use_bag(i)
			break
	_ok(it.equip["ring1"].begins_with("oathchain_") and it.equip["ring2"].begins_with("oathchain_"), "both new rings should be worn")
	_ok(it.count("thanesworn_signet") + it.count("thanesworn_oathring") == 2, "the old rings should be in the bags")
	var sv: Dictionary = JSON.parse_string(JSON.stringify(it.to_save()))
	var before: Dictionary = it.equip.duplicate()
	it.from_save(sv)
	_ok(it.equip.size() == 12 and it.equip["ring1"] == before["ring1"], "worn gear should survive a save")
	_be("warrior", 9)
	_ok(it.can_equip("oathchain_helm") != "", "a level below the second set should be too low for it")


func _drops() -> void:
	var it = main.items
	for cls in STAT:
		_be(cls, 35)
		for sec in [1, 2, 3, 4, 5]:
			it._empty_bags()
			it.equip = {}
			var runs := 0
			while runs < 40:
				runs += 1
				var any := false
				for t in it.data["loot"]:
					var sd: Dictionary = it.data["loot"][t].get("set_drop", {})
					if sd.is_empty() or int(sd["section"]) != sec:
						continue
					for id in it.set_pool(sd).slice(0, 1):
						any = true
						_ok(it.owned(id) < (2 if it.item(id).get("pair", false) else 1), "a boss dropped a piece already owned: " + id)
						it.add(id, 1)
				if not any:
					break
			var n := 0
			for s in it.bags:
				if s != null:
					n += 1
			_ok(n == (12 if cls in ["warrior", "stalker"] else 11), "%s section %d: bosses gave %d pieces" % [cls, sec, n])


func _falloff() -> void:
	for sec in 5:
		var li: Dictionary = main.wd.cr["level_info"][sec * 3]
		var p: Vector3 = main.wd.ct(float(li["start"][0]), float(li["start"][1]))
		var cap := int(main.wd.cr["xp_sections"]["soft_cap"][sec])
		var seen := []
		for lv in [cap - 2, cap - 1, cap, cap + 1, cap + 2]:
			main.P.lv = lv
			seen.append(main.combat.section_xp(p.x, p.z))
		_ok(seen == [1.0, 0.5, 0.2, 0.05, 0.0], "section %d falloff is %s" % [sec + 1, str(seen)])


## In the deep floors creatures in small groups hit harder; elites, bosses and called ones don't.
func _few() -> void:
	var cr: Dictionary = main.wd.cr
	for fl in range(1, 16):
		var li: Dictionary = cr["level_info"][fl - 1]
		var few: Array = li.get("few_dmg", [])
		_ok(few.is_empty() == (fl < 7), "floor %d few_dmg" % fl)
		var homes: Array = main.crypt._homes(fl)
		_ok(homes.size() >= 5, "floor %d has %d creatures" % [fl, homes.size()])
		var seen := {}
		for h: Vector2 in homes:
			var n: int = homes.filter(func(o): return h.distance_to(o) < main.combat.rf("link_range", 6)).size()
			if seen.has(n):
				continue
			seen[n] = true
			for how in ["plain", "elite", "add"]:
				var m = main.combat.spawn_mob("skeleton", [float(main.wd.CT0) + float(li["start"][0]), float(main.wd.CZ0) + float(li["start"][1]), 11, 11])
				m.hx = h.x
				m.hz = h.y
				if how == "elite":
					m.elite = ["swift"]
				m.ex["add"] = how == "add"
				var was: float = m.dmg
				main.crypt._floor_toughness(m)
				var want: float = float(li["mob_dmg"]) * (float(few[n - 1]) if how == "plain" and n <= few.size() else 1.0) * (float(cr["trash_dmg"]) if how != "add" else 1.0)
				_ok(is_equal_approx(m.dmg, was * want) and is_equal_approx(m.ex["base_dmg"], m.dmg), "floor %d, %s among %d: %.2f times the damage, not %.2f" % [fl, how, n, m.dmg / was, want])
				main.combat.mobs.erase(m)
				main.ents.erase(m)
				m.m["root"].queue_free()


## A plain creature of the floor against the player, both trading blows through the real combat code.
## Returns [health lost per fight as a share of the maximum, seconds per fight].
func _duel(floor_n: int, type: String, kit: Array) -> Array:
	var cb = main.combat
	var P = main.P
	var li: Dictionary = main.wd.cr["level_info"][floor_n - 1]
	var lost := 0.0
	var secs := 0.0
	for i in DUELS:
		for m in cb.mobs.duplicate():
			main.ents.erase(m)
			m.m["root"].queue_free()
		cb.mobs.clear()
		var at: Vector3 = main.wd.ct(float(li["start"][0]), float(li["start"][1]))
		P.x = at.x
		P.z = at.z
		P.max_hp = maxf(P.max_hp, 1.0)
		P.dead = false
		P.xp = 0
		P.buffs.clear()
		P.cds.clear()
		P.cast = null
		P.gcd = 0.0
		P.rage = cb.rage_max() if cb.res_kind() != "rage" else 0.0
		var full: float = P.max_hp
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
			P.hp = full   # never dies, so the loss can be over one whole health bar
			cb.tick(0.05)
			lost += maxf(0.0, full - P.hp) / full
			t += 0.05
		_ok(m.dead, "a floor %d duel never ended" % floor_n)
		secs += t
	return [lost / DUELS, secs / DUELS]


func _duels() -> void:
	var kits := {"warrior": ["strike"], "arcanist": ["blast", "bolt"], "stalker": ["evis", "cut"]}
	var types := {4: "gaol_skeleton", 7: "deep_goblin", 10: "palace_guard", 13: "ember_dead"}
	for cls in kits:
		for fl in FIGHT_FLOORS:
			var lv: int = FIGHT_LEVELS[fl]   # on the old curve; _be moves it
			var sec: int = (fl - 1) / 3
			_be(cls, lv)
			_wear(sec)
			var a := _duel(fl, types[fl], kits[cls])
			_wear(sec - 1)
			var b := _duel(fl, types[fl], kits[cls])
			print("[prog] %s level %d on floor %d: with the last set loses %d%% of health a fight (%.0f s), without it %d%% (%.0f s)" % [cls, lv, fl, a[0] * 100, a[1], b[0] * 100, b[1]])
			_ok(b[0] > a[0] * 1.5, "%s floor %d: skipping the last set should hurt more" % [cls, fl])
			_ok(a[0] < 0.6, "%s floor %d: too hard even with the last set" % [cls, fl])
