extends SceneTree
## Armour set bonuses check: the data fits together, each set has its number of pieces, every bonus wakes when it should and does
## what it says in real blows, copies and tempered pieces count right, and the tooltip shows the whole set.
## "-- only=<class>" also measures what the bonuses are worth in fights, "-- only=rules" (or nothing)
## doesn't. Prints [sets] lines; exit code 1 if something fails.
const CLASSES := ["warrior", "arcanist", "stalker", "cleric"]
## The specializations to try each set with.
const SPECS := {"warrior": ["bulwark", "reaver"], "arcanist": ["pyre", "rime"], "stalker": ["assassin", "gladiator"], "cleric": ["vigil", "reckoning"]}
const KNOWN_MODS := ["armor", "hit_dr", "max_hp", "auto_dmg", "swing_haste", "energy_regen", "crit", "max_mana", "all_dmg", "healing", "mana_regen", "gold_find", "gaolers_due"]
## How many pieces each kind of set has, and when its bonuses wake.
const SMALL := {"Grave-King's Hoard": [3, [2, 3]], "Twin Manacles": [2, [2]], "Lurker's Shroud": [5, [3, 5]], "Queen's Jewels": [3, [2, 3]], "Demon's Due": [2, [2]]}
const FIVE := ["Deepstone", "Chitinhide", "Riftscale", "Deepglow", "Skull Shaman"]
var main
var it
var cb
var sets
var f := 0
var fails := 0
var only := "rules"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.trim_prefix("only=")
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[sets] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		it = main.items
		cb = main.combat
		sets = main.sets
		if only == "rules":
			_data()
			_waking()
			_abilities()
			_effects()
			_tooltip()
		else:
			_power()
		print("[sets] ", "PASS" if fails == 0 else "%d FAILED" % fails)
		quit(1 if fails > 0 else 0)
	return false


func _be(cls: String, spec: String, lv: int = 34) -> void:
	lv = main.combat.level_for_power(lv)   # the checks give levels on the old curve (classes.json power_curve)
	it.equip = {}
	it._empty_bags()
	main.p_class = cls
	main.talents.reset()
	main.talents.spec = spec
	cb.set_class(cls)
	main.P.dead = false
	main.P.buffs = []
	cb.init_player(main.P, lv, 0)


## The pieces of a section's gear for the player's class and branch, in items.json's order. Give a set's
## name for that set's alone.
func _pieces(section: int, nm: String = "") -> Array:
	var great: bool = main.talents.wants_two_hand()
	return it.defs.keys().filter(func(id):
		var d: Dictionary = it.defs[id]
		return int(d.get("section", 0)) == section and main.p_class in d["classes"] and (not d.has("specs") or main.talents.spec in d["specs"]) \
			and not str(d["piece"]) in (["weapon", "shield"] if great else ["great"]) and (nm == "" or str(d.get("bonus_set", "")) == nm))


func _wear(section: int, nm: String = "", most: int = 99) -> void:
	it.equip = {}
	for id in _pieces(section, nm).slice(0, most):
		for i in 2 if it.defs[id].get("pair", false) else 1:
			it.equip[it.slot_for(id)] = id
	it._refresh_stats()


## The sets a section has for the player's class and branch: the armour first.
func _names(section: int) -> Array:
	var out: Array = []
	for id in _pieces(section):
		var nm := str(it.defs[id].get("bonus_set", ""))
		if nm != "" and not nm in out:
			out.append(nm)
	out.sort_custom(func(a, b): return not SMALL.has(a) and SMALL.has(b))
	return out


func _ats(nm: String) -> Array:
	return SMALL[nm][1] if SMALL.has(nm) else ([2, 3, 5] if nm in FIVE else [3, 5, 7])


func _data() -> void:
	var names := {}
	for id in it.defs:
		if it.defs[id].has("bonus_set"):
			names[str(it.defs[id]["bonus_set"])] = true
	for nm in names:
		_ok(sets.data["sets"].has(nm), nm + " has bonuses")
	var ids := {}
	for nm in sets.data["sets"]:
		_ok(names.has(nm), nm + " is a set in items.json")
		_ok(sets.lore(nm) != "", nm + " has its line")
		_ok(sets.bonuses(nm).map(func(b): return int(b["at"])) == _ats(nm), "%s has bonuses at %s" % [nm, _ats(nm)])
		for b in sets.bonuses(nm):
			_ok(int(b.has("mods")) + int(b.has("abil")) + int(b.has("proc")) == 1, "%s: one kind of effect" % b["name"])
			for k in b.get("mods", {}):
				_ok(k in KNOWN_MODS, "%s: %s is a bonus the game reads" % [b["name"], k])
			if b.has("proc"):
				_ok(not ids.has(b["id"]) and not main.enchants.by_id.has(b["id"]) and not main.tempering.by_id.has(b["id"]), "%s: its id is its own" % b["name"])
				ids[b["id"]] = true
				_ok(main.hud.painting(str(b["icon"][2])) != null, "%s: its painting exists" % b["name"])


func _waking() -> void:
	for cls in CLASSES:
		for spec in SPECS[cls]:
			_be(cls, spec)
			for sec in [1, 2, 3, 4, 5]:
				var here := _names(sec)
				_ok(here.size() == 2 and SMALL.has(here[1]), "%s section %d has an armour set and a small one: %s" % [spec, sec, here])
				for nm in here:
					var all := _pieces(sec, nm)
					var want: int = SMALL[nm][0] if SMALL.has(nm) else (5 if nm in FIVE else 7)
					_ok(all.size() == want, "%s %s has %d pieces, got %d" % [spec, nm, want, all.size()])
					for n in range(0, want + 1):
						_wear(sec, nm, n)
						_ok(sets.on.size() == _ats(nm).filter(func(at): return n >= at).size(), "%s %s: %d pieces wake %d bonuses" % [spec, nm, n, sets.on.size()])
					var ps: Array = sets.pieces(all[0])
					_ok(ps.map(func(p): return p["id"]) == all and ps.all(func(p): return p["worn"]), "%s %s: the tooltip lists what is worn" % [spec, nm])
				_wear(sec)
				_ok(sets.on.size() == _ats(here[0]).size() + _ats(here[1]).size(), "%s section %d: both sets fit together" % [spec, sec])
	# two of one ring are one piece; a tempered copy is still that piece
	_be("warrior", "bulwark")
	it.equip = {"ring1": "thanesworn_signet", "ring2": "thanesworn_signet"}
	it._refresh_stats()
	_ok(sets.worn("Grave-King's Hoard") == 1 and sets.on.is_empty(), "the same ring twice is one piece")
	it.equip = {"head": "thanesworn_helm", "feet": "thanesworn_sabatons", "hands": "thanesworn_gauntlets"}
	it._refresh_stats()
	var arm: float = main.P.armor
	_ok(sets.on.size() == 1, "three pieces wake the first bonus")
	it.make_own("thanesworn_helm")
	it._refresh_stats()
	_ok(sets.worn("Thanesworn") == 3 and sets.on.size() == 1, "a tempered piece still counts")
	# through the bags, as a player does it
	it.unequip("hands")
	_ok(sets.on.is_empty() and main.P.armor < arm, "taking a piece off puts it to sleep")
	var i: int = it.bags.find_custom(func(s): return s != null and s["id"] == "thanesworn_gauntlets")
	_ok(sets.swap("thanesworn_gauntlets")[0].size() == 1, "the tooltip can tell what a piece would wake")
	it.equip_from_bag(i)
	_ok(sets.on.size() == 1, "and putting it back wakes it")
	# a fight's stored Resolve outlives a swap, and nothing is left on the next character
	_wear(1)
	main.talents.resolve = 3
	for slot in ["head", "back", "chest"]:
		it.unequip(slot)
	_ok(not cb.abil["charge"].has("absorb") and main.talents.resolve == 3, "an ability goes back to normal, stored Resolve stays")
	_wear(1)
	_ok(cb.abil["charge"].has("absorb"), "and changes again")
	it.reset_new("warrior")
	cb.init_player(main.P, 1, 0)
	_ok(sets.on.is_empty() and not cb.abil["charge"].has("absorb"), "a new character starts without")


## Every changed ability: in each branch at least one of those named changes, and it says or shows how.
func _abilities() -> void:
	for cls in CLASSES:
		for spec in SPECS[cls]:
			_be(cls, spec)
			for sec in [1, 2, 3, 4, 5]:
				var nm: String = _names(sec)[0]
				_wear(sec, nm, _ats(nm)[1] - 1)
				var before: Dictionary = cb.abil.duplicate(true)
				_wear(sec, nm, _ats(nm)[1])
				var b: Dictionary = sets.on[-1]
				if not b.has("abil"):
					continue
				var hit := 0
				for id in b["abil"]:
					if id in cb.kit:
						hit += int(cb.abil[id] != before[id])
						_ok(cb.abil[id] != before[id], "%s %s changes %s" % [spec, b["name"], id])
						for k in b["abil"][id].get("mul", {}):
							if k != "dot_damage":
								var was: float = float(before[id][k][0]) if before[id][k] is Array else float(before[id][k])
								var now: float = float(cb.abil[id][k][0]) if before[id][k] is Array else float(cb.abil[id][k])
								_ok(is_equal_approx(now, was * (1.0 + float(b["abil"][id]["mul"][k]))), "%s: %s %s is multiplied" % [b["name"], id, k])
				_ok(hit > 0, "%s %s does something" % [spec, b["name"]])
	# Thane's Charge really shields
	_be("warrior", "bulwark")
	_wear(1)
	var m = _foe(0.0, 8.0)
	main.P.target = m
	cb.use_ability("charge")
	_ok(main.P.buffs.any(func(x): return float(x.get("absorb", 0.0)) > 20.0), "Charge leaves a shield")
	main.P.charging = null
	# White Heat burns
	_wear(5)
	m = _foe()
	main.P.target = m
	main.P.gcd = 0.0
	main.P.rage = 100.0
	cb.use_ability("strike")
	_ok(m.buffs.any(func(x): return x.has("dot") and x["status"] == "burn"), "Sundering Strike sets alight")


func _foe(dx: float = 0.0, dz: float = 1.0):
	var li: Dictionary = main.wd.cr["level_info"][0]
	var at: Vector3 = main.wd.ct(float(li["start"][0]), float(li["start"][1]))
	main.P.x = at.x
	main.P.z = at.z
	var m = cb.spawn_mob("skeleton", [float(main.wd.CT0) + float(li["start"][0]) + dx, float(main.wd.CZ0) + float(li["start"][1]) - 1.0, 7, 7])
	m.x = at.x + dx
	m.z = at.z - dz
	m.max_hp = 1.0e6
	m.hp = m.max_hp
	return m


func _clear_foes() -> void:
	for m in cb.mobs.duplicate():
		main.ents.erase(m)
		m.m["root"].queue_free()
	cb.mobs.clear()


## [section, set] for each set of the player's whose last bonus is a power.
func _procs_here() -> Array:
	var out: Array = []
	for sec in [1, 2, 3, 4, 5]:
		for nm in _names(sec):
			if sets.bonuses(nm)[-1].has("proc"):
				out.append([sec, nm])
	return out


## Every full-set power goes off, does each thing it lists, shows its icon and keeps its wait.
func _effects() -> void:
	var row = load("res://scripts/status_row.gd").new(main)
	var P = main.P
	var en = main.enchants
	for cls in CLASSES:
		for spec in SPECS[cls]:
			_be(cls, spec)
			for nm0 in _procs_here():
				_wear(nm0[0], nm0[1])
				var e: Dictionary = sets.on[-1]
				var pr: Dictionary = e["proc"]
				var nm := "%s %s" % [spec, e["name"]]
				_clear_foes()
				var a = _foe()
				var b = _foe(1.0)
				P.buffs = []
				P.rage = 0.0
				P.hp = P.max_hp * (float(pr["below"]) - 0.05 if pr["on"] == "low" else 0.7)
				var did := false
				for i in 300:
					en.cds = {}
					P.hp = minf(P.hp, P.max_hp * 0.7)
					P.rage = 0.0
					var was := [a.hp, b.hp, P.hp]
					match str(pr["on"]):
						"hit", "crit":
							cb.deal(P, a, 1.0)
						_:
							cb.deal(a, P, 1.0)
					if float(en.cds.get(e["id"], 0.0)) <= 0.0:
						continue
					did = true
					_ok(float(en.cds[e["id"]]) == float(pr["cd"]), nm + " waits its time")
					if pr.has("damage"):
						_ok(was[0] - a.hp > 5.0 and (not pr.has("radius") or was[1] - b.hp > 5.0), nm + " does damage")
					if pr.has("heal_pct"):
						_ok(P.hp - was[2] > P.max_hp * float(pr["heal_pct"]) * 0.7, nm + " heals")
					if pr.has("resource") or pr.has("resource_pct"):
						_ok(P.rage > 0.0, nm + " gives " + cb.res_name())
					break
				_ok(did, nm + " happens")
				for k in ["dot", "slow", "root"]:
					if pr.has(k):
						_ok(a.buffs.any(func(x): return x.has(k)), "%s leaves a %s" % [nm, k])
						_ok(row.effects(a).any(func(x): return x["name"] == e["name"] and x["tex"] != null), nm + " shows on the enemy")
				for k in {"absorb_pct": "absorb", "more": "more", "haste": "haste"}:
					if pr.has(k):
						var key: String = {"absorb_pct": "absorb"}.get(k, k)
						_ok(P.buffs.any(func(x): return x.has(key)), "%s gives %s" % [nm, key])
						_ok(row.effects(P).any(func(x): return x["name"] == e["name"] and x["tex"] != null and x["good"]), nm + " shows on you")
				if pr.has("more"):
					var strong: float = main.talents.out_mult(a)
					var buffs: Array = P.buffs
					P.buffs = buffs.filter(func(x): return not x.has("more"))
					_ok(is_equal_approx(strong - main.talents.out_mult(a), float(pr["more"][0])), nm + " strengthens you by its share")
					P.buffs = buffs
				if pr.has("haste"):
					_ok(main.talents.haste() >= 1.0 + float(pr["haste"][0]), nm + " quickens you")
	_clear_foes()
	row.free()


func _tooltip() -> void:
	_be("warrior", "bulwark")
	_wear(1, "Thanesworn", 4)
	it.add("thanesworn_greaves", 1)
	var bb: String = it.ui.tip_bb("thanesworn_helm", "worn")
	for p in ["The Thanesworn Set", "4 of 7 worn", "Breastplate", "Greaves (in your bags)", "3 pieces: Cairn-Hardened", "5 pieces: Thane's Charge", "1 more to wake it", "7 pieces: Last of the Line"]:
		_ok(bb.contains(p), "the tooltip says " + p)
	_ok(not bb.contains("Signet") and not bb.contains("Longsword"), "the armour set is armour only")
	bb = it.ui.tip_bb("thanesworn_helm", "worn", true)
	_ok(not bb.contains("Breastplate") and bb.contains("Cairn-Hardened"), "the short form leaves the pieces out")
	bb = it.ui.tip_bb("thanesworn_signet")
	_ok(bb.contains("The Grave-King's Hoard") and bb.contains("0 of 3 worn") and bb.contains(" [color=#%s]Torc" % it.ui.T_FAR.to_html(false)), "the jewellery is a set of its own")
	_ok(not it.ui.tip_bb("thanesworn_longsword").contains("pieces:"), "a weapon without a set says nothing of sets")
	bb = it.ui.tip_bb("emberforged_torc")
	_ok(bb.contains("Longsword") and not bb.contains("Greatsword"), "a shield fighter is shown the longsword")
	bb = it.ui.tip_bb("emberforged_greatsword")
	_ok(bb.contains("0 of 2 worn") and not bb.contains("Longsword"), "pointing at the greatsword shows the set with it")
	_wear(1, "Thanesworn", 3)
	bb = it.ui.tip_bb("oathchain_helm")
	_ok(bb.contains("Lose: Cairn-Hardened (Thanesworn, 3 pieces)"), "the comparison warns of a bonus lost")
	it.unequip("head")
	_ok(it.ui.tip_bb("thanesworn_helm").contains("Gain: Cairn-Hardened (Thanesworn, 3 pieces)"), "an empty slot shows the bonus a piece would wake")
	_be("stalker", "assassin", 39)
	_wear(5)
	bb = it.ui.tip_bb("ashstalker_pendant")
	_ok(bb.contains("2 of 2 worn") and bb.contains("Dagger") and not bb.contains("Crossblade"), "each branch sees its own weapon")


## A plain creature of the next section fought with this section's sets, with their bonuses and
## without. Prints how much shorter and less painful the fights get.
func _power() -> void:
	var kits := {"warrior": ["thunder", "strike"], "arcanist": ["blast", "splinter", "bolt", "rimebolt"], "stalker": ["evis", "twinstrike", "cut"], "cleric": ["hallowed_strike", "smite"]}
	var types := {4: "gaol_skeleton", 7: "deep_goblin", 10: "palace_guard", 13: "ember_dead", 15: "ember_dead"}
	var levels := {4: 12, 7: 20, 10: 28, 13: 36, 15: 39}
	var all: Dictionary = sets.data["sets"]
	for spec in SPECS[only]:
		for fl in types:
			var sec: int = (fl - 1) / 3 + int(fl == 15)
			_be(only, spec, levels[fl])
			_wear(sec)
			var nm: String = " and ".join(_names(sec))
			var with := _duel(fl, types[fl], kits[only])
			sets.data["sets"] = {}
			_wear(sec)
			var plain := _duel(fl, types[fl], kits[only])
			sets.data["sets"] = all
			print("[sets] %s, %s, floor %d: fight %.1f s, %d%% of health lost; without bonuses %.1f s, %d%%  (%+d%% damage, %+d%% taken a second)" % [spec, nm, fl,
				with[1], with[0] * 100, plain[1], plain[0] * 100, (plain[1] / with[1] - 1.0) * 100, ((with[0] / with[1]) / (plain[0] / plain[1]) - 1.0) * 100])
			_ok(with[1] < plain[1] * 1.04 and with[1] > plain[1] * 0.7, "%s %s: the bonuses help, within reason" % [spec, nm])


func _duel(floor_n: int, type: String, kit: Array) -> Array:
	var P = main.P
	var li: Dictionary = main.wd.cr["level_info"][floor_n - 1]
	var lost := 0.0
	var secs := 0.0
	const N := 12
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
		P.hp = P.max_hp * 0.6
		var lv := int(round((float(li["mob_levels"][0]) + float(li["mob_levels"][1])) / 2.0))
		var m = cb.spawn_mob(type, [float(main.wd.CT0) + float(li["start"][0]), float(main.wd.CZ0) + float(li["start"][1]) - 0.8, lv, lv])
		main.crypt._floor_toughness(m)
		cb.add_threat(m, P, 5.0)
		P.target = m
		P.auto = m
		var t := 0.0
		while not m.dead and t < 180.0:
			for k in kit:
				if cb.abil.has(k) and float(P.cds.get(k, 0.0)) <= 0.0 and P.gcd <= 0.0 and P.cast == null and P.rage >= float(cb.abil[k].get("cost", 0)):
					cb.use_ability(k)
					break
			var h0: float = P.hp
			cb.tick(0.05)
			lost += (h0 - P.hp) / P.max_hp
			P.hp = P.max_hp * 0.6
			t += 0.05
		secs += t
	return [lost / N, secs / N]
