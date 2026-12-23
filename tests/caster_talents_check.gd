extends "res://tests/talents_check.gd"
## The same check for the Arcanist's and Cleric's trees: every row, spell and boss power, and
## simulated fights that compare the specializations with a character without talents.
## `-- only=<part>` runs one part (rules, powers, arcanist, cleric), so they can run side by side.
const BUILD := {
	"pyre": ["practiced_hand", "biting_cold", "quick_spark", "wide_burn", "piercing_sight", "dry_tinder", "hungry_flame", "wide_blaze", "falling_star"],
	"rime": ["practiced_hand", "biting_cold", "thick_ward", "wide_burn", "piercing_sight", "numbing_cold", "flying_shards", "quick_freeze", "endless_winter"],
	"vigil": ["fervor", "gentle_hand", "flaring_nova", "quiet_mind", "guiding_light", "long_vigil", "deep_lamp", "harsh_dawn", "sure_guardian"],
	"reckoning": ["hale", "lasting_burn", "stout_light", "ready_refuge", "unbroken", "blessed_mail", "stern_sentence", "undying_zeal", "long_dawn"]}
const CLASS_OF := {"pyre": "arcanist", "rime": "arcanist", "vigil": "cleric", "reckoning": "cleric"}


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		main.sets.data["sets"] = {}   # armour set bonuses would blur the numbers; armor_sets_check.gd has those
		var parts := {"rules": [_rows, _pyre, _rime, _vigil, _reckoning], "powers": [_boss_powers], "arcanist": [_fights.bind("arcanist")], "cleric": [_fights.bind("cleric")]}
		var only := ""
		for a in OS.get_cmdline_user_args():
			if a.begins_with("only="):
				only = a.trim_prefix("only=")
		var n := 0
		for k in parts:
			if only == "" or only == k:
				for p in parts[k]:
					n += 1
					p.call()
		_ok(done == n and n > 0, "%d of %d parts ran to the end" % [done, n])
		print("[tal] ", "PASS" if fails == 0 else "%d FAILED" % fails)
		quit(1 if fails > 0 else 0)
	return false


func _dress(section: int) -> void:
	var it = main.items
	it._empty_bags()
	it.equip = {}
	for id in it.defs:
		var d: Dictionary = it.defs[id]
		if int(d.get("section", 0)) == section and main.p_class in d["classes"]:
			it.equip[it.slot_for(id)] = id
	it._refresh_stats()


func _as(sp: String, lv: int, full := false) -> void:
	_be(CLASS_OF[sp], lv)
	main.talents.choose_spec(sp)
	if full:
		for id in BUILD[sp]:
			_buy(id)
	_dress(2)
	_clear()
	_fresh()


func _fresh() -> void:
	var P = main.P
	P.cds = {}
	P.gcd = 0.0
	P.cast = null
	P.hp = P.max_hp
	P.rage = main.combat.rage_max()


## Uses an ability at once, whatever its cast time, cooldown and cost.
func _cast(id: String, t) -> void:
	main.P.cds = {}
	main.P.rage = main.combat.rage_max()
	main.combat._resolve(id, t)


func _tough(off := -0.8):
	var m = _mob("gaol_skeleton", 20, off)
	m.max_hp = 1.0e7
	m.hp = m.max_hp
	main.combat.add_threat(m, main.P, 1.0)
	return m


func _secs(m, s: float) -> void:
	for i in roundi(s / 0.05):
		main.combat._tick_buffs(m, 0.05)


func _rows() -> void:
	var t = main.talents
	for sp in BUILD:
		_be(CLASS_OF[sp], 50)
		for r in t.tree()["trunk"] + t.tree()["specs"][sp]["rows"]:
			_ok(r["options"].size() == 2, "every row should offer two talents")
		# each talent on its own must be takeable and change something
		for r in t.tree()["trunk"] + t.tree()["specs"][sp]["rows"]:
			for o in r["options"]:
				_be(CLASS_OF[sp], 50)
				t.choose_spec(sp)
				var before := str(main.combat.abil) + str(t.mods)
				_buy(str(o["id"]))
				_ok(t.picks.has(o["id"]) and str(main.combat.abil) + str(t.mods) != before, "%s %s changes nothing" % [sp, o["id"]])
				for k in o.get("abil", {}):
					_ok(main.combat.cd["classes"][CLASS_OF[sp]]["abilities"].has(k) or t.tree()["abilities"].has(k), "%s names an unknown ability %s" % [o["id"], k])
		_as(sp, 50, true)
		_ok(t.waiting() == 0 and t.picks.size() == 9, "%s: all nine rows should be picked, not %d" % [sp, t.picks.size()])
		_ok(main.combat.kit.size() == 9 and t.gear_ok(), "%s bar is %s" % [sp, main.combat.kit])
		var sv: Dictionary = JSON.parse_string(JSON.stringify(t.to_save()))
		var had: Dictionary = t.picks.duplicate()
		t.from_save(sv, 50)
		_ok(t.spec == sp and t.picks == had, "%s should survive a save" % sp)
	# trunk numbers
	_be("arcanist", 20)
	var mana: float = main.combat.rage_max()
	var bolt: float = main.combat.abil["bolt"]["damage"][1]
	_buy("deep_reserves")
	_ok(is_equal_approx(main.combat.rage_max(), mana * 1.15), "Deep Reserves should add mana")
	main.items.money = 100000
	main.combat.now += 100.0
	t.respec()
	_buy("practiced_hand")
	_ok(is_equal_approx(main.combat.abil["bolt"]["damage"][1], bolt * 1.06), "Practiced Hand should add damage")
	_be("cleric", 20)
	_buy("lasting_burn")
	_ok(main.combat.abil["sear"]["dot"][2] == 15 and is_equal_approx(main.combat.abil["sear"]["dot"][1], 1.3 * 1.25), "Lasting Burn should burn harder, not longer")
	# what the player reads under the health bars
	var row = main.hud.tf_status
	_as("pyre", 30)
	var m = _tough()
	t.casters.kindle(m, 3)
	var s: Array = row.effects(m)
	_ok(s.size() == 1 and s[0]["name"] == "Kindling" and s[0]["n"] == 3 and not s[0]["good"] and s[0]["tex"] != null, "Kindling should show its stacks")
	_as("rime", 30)
	for type in ["gaol_skeleton", "gaoler"]:
		m = _mob(type, 20)
		t.casters.chill(m, 2)
		s = row.effects(m)
		_ok(s.size() == 1 and s[0]["name"] == "Chill" and s[0]["n"] == 2 and not s[0]["good"], "Chill should show its stacks")
		t.casters.freeze(m, 3.0)
		s = row.effects(m)
		_ok(s.size() == 1 and s[0]["name"] == "Frozen" and not s[0]["good"], "%s: Frozen should show as harmful" % type)
	_as("vigil", 30)
	_cast("guardian_light", main.P)
	s = row.effects(main.P)
	_ok(s.size() == 1 and s[0]["name"] == "Guardian Light" and s[0]["good"] and s[0]["tex"] != null, "Guardian Light should show")
	done += 1


func _pyre() -> void:
	var cb = main.combat
	var cs = main.talents.casters
	_as("pyre", 30)
	_ok(cb.kit[1] == "scorch" and cb.kit.slice(7) == ["flashover", "cinderfall"], "Pyre bar is " + str(cb.kit))
	var m = _tough()
	var m2 = _tough(-1.6)
	main.P.target = m
	cb.use_ability("flashover")
	_ok(float(main.P.cds.get("flashover", 0)) <= 0.0, "Flashover needs Kindling")
	for i in 7:
		_cast("bolt", m)
	_ok(cs.count(m, "kindling") == 5, "Kindling should stop at 5, not %d" % cs.count(m, "kindling"))
	var h: float = m.hp
	_secs(m, 2.1)
	_ok(m.hp < h, "Kindling should burn")
	_cast("flashover", m)
	_ok(cs.count(m, "kindling") == 0 and cs.count(m2, "kindling") == 5, "Flashover should pass its Kindling on")
	_secs(m2, 9.0)
	_ok(cs.count(m2, "kindling") == 0, "Kindling should burn out")
	# from the dead to the living, but only to those already fighting
	var idle = _mob("gaol_skeleton", 20, -1.2)
	cs.kindle(m, 5)
	m.tag = "p"
	cb.kill(m)
	_ok(cs.count(m2, "kindling") == 3, "a dead enemy's Kindling should leap on, by half")
	_ok(cs.count(idle, "kindling") == 0, "it should not wake those who aren't fighting")
	# a kill with Flashover itself
	_clear()
	m = _tough()
	m2 = _tough(-1.6)
	cs.kindle(m, 4)
	m.hp = 1.0
	m.tag = "p"
	_cast("flashover", m)
	_ok(m.dead and cs.count(m2, "kindling") == 4, "a killing Flashover should pass on all of it, once")
	_as("pyre", 50)
	_buy("ember_ward")
	m = _tough()
	cb.deal(m, main.P, 10.0)
	_ok(cs.count(m, "kindling") == 0, "no ward, no Ember Ward")
	_cast("ward", null)
	cb.deal(m, main.P, 10.0)
	_ok(cs.count(m, "kindling") == 1, "Ember Ward should catch who strikes you")
	done += 1


func _rime() -> void:
	var cb = main.combat
	var cs = main.talents.casters
	_as("rime", 30)
	_ok(cb.kit == ["rimebolt", "lance", "nova", "blink", "ward", "splinter", "hailstorm", "shatter", "deep_winter"], "Rime bar is " + str(cb.kit))
	var m = _tough()
	var m2 = _tough(-1.6)
	for i in 4:
		_cast("rimebolt", m)
	_ok(cs.count(m, "chill") == 4 and not cs.frozen(m) and is_equal_approx(cb.speed_mult(m), 0.68), "four Chill should slow by 32%")
	_cast("rimebolt", m)
	_ok(cs.frozen(m) and cb.stunned(m), "five Chill should freeze")
	_ok(is_equal_approx(main.talents.out_mult(m), 1.2), "a frozen enemy should take more")
	_cast("shatter", m)
	_ok(not cs.frozen(m) and not cb.stunned(m), "Shatter should end the freeze")
	_ok(m2.hp < m2.max_hp, "Shatter should throw shards")
	cs.freeze(m, 3.0)
	_secs(m, 3.1)
	_ok(not cs.frozen(m), "a freeze should thaw")
	_cast("nova", null)
	_ok(cs.frozen(m) and not cb.stunned(m), "Frost Nova's hold should count as frozen")
	_cast("deep_winter", null)
	_ok(cb.stunned(m) and cb.stunned(m2), "Deep Winter should freeze everyone")
	var boss = _mob("gaoler", 25)
	cs.freeze(boss, 3.0)
	_ok(cs.frozen(boss) and not cb.stunned(boss), "a boss should turn brittle but not stop")
	_as("rime", 50)
	_buy("numbing_cold")
	_buy("frost_ward")
	m = _tough()
	_cast("ward", null)
	cb.deal(m, main.P, 10.0)
	_ok(cs.count(m, "chill") == 1 and is_equal_approx(main.talents.in_mult(true, m), 0.88), "Frost Ward and Numbing Cold")
	done += 1


func _vigil() -> void:
	var cb = main.combat
	var t = main.talents
	var P = main.P
	_as("vigil", 30)
	_ok(cb.kit.slice(7) == ["daybreak", "guardian_light"], "Vigil bar is " + str(cb.kit))
	var m = _tough()
	P.target = m
	cb.use_ability("daybreak")
	_ok(float(P.cds.get("daybreak", 0)) <= 0.0, "Daybreak needs Radiance")
	P.hp = P.max_hp
	_cast("mend", P)
	var sh: Dictionary = t.casters._find(P, "overflow")
	_ok(t.resolve == 1 and float(sh.get("absorb", 0)) > 0.0, "a wasted heal should store Radiance and leave a shield")
	for i in 20:
		_cast("mend", P)
	_ok(t.resolve == 5 and float(t.casters._find(P, "overflow")["absorb"]) <= P.max_hp * 0.2 + 1.0, "both should have a limit")
	# a companion near by is healed as well
	var friend = main.party.advs[0]
	friend.in_party = true
	friend.dead = false
	friend.x = P.x + 1.0
	friend.z = P.z
	friend.hp = friend.max_hp * 0.3
	P.hp = P.max_hp * 0.3
	var h: float = m.hp
	_cast("daybreak", null)
	_ok(t.resolve == 0 and m.hp < h and P.hp > P.max_hp * 0.3 and friend.hp > friend.max_hp * 0.3, "Daybreak should burn and heal")
	# Guardian Light saves either of them, once
	for who in [P, friend]:
		who.buffs = []
		_cast("guardian_light", who)
		cb.deal(m, who, 1.0e6)
		_ok(not who.dead and absf(who.hp - who.max_hp * 0.5) < 2.0, "Guardian Light should save " + who.name)
		cb.deal(m, who, 1.0e6)
		_ok(who.dead, "but only once")
		who.dead = false
		who.hp = who.max_hp
	main.hud.show_death(false)
	_as("vigil", 50)
	_buy("shared_light")
	_buy("open_doors")
	friend.hp = friend.max_hp * 0.3
	_cast("mend", P)
	_ok(friend.hp > friend.max_hp * 0.3, "Shared Light should reach a friend")
	friend.hp = friend.max_hp * 0.3
	_cast("sanctuary", null)
	_ok(friend.hp > friend.max_hp * 0.75, "Open Doors should heal a friend")
	friend.in_party = false
	done += 1


func _reckoning() -> void:
	var cb = main.combat
	var t = main.talents
	var P = main.P
	_be("cleric", 30)
	_dress(2)
	var plain: float = P.wdmg
	var armor: float = P.armor
	_as("reckoning", 30)
	_ok(cb.kit[0] == "hallowed_strike" and cb.kit.slice(7) == ["hammerfall", "wings_of_dawn"], "Reckoning bar is " + str(cb.kit))
	_ok(P.wdmg > plain * 1.3 and is_equal_approx(P.armor, armor * 1.3), "Zeal should make the mace and armor better")
	var m = _tough()
	m.dmg = 0.0
	P.target = m
	P.auto = m
	for i in 200:
		cb.tick(0.05)
		P.auto = m
	_ok(t.resolve >= 3, "swings should store Zeal, not %d" % t.resolve)
	t.resolve = 5
	_ok(is_equal_approx(t.in_mult(true, m), 0.9), "five Zeal should take a tenth off")
	P.hp = P.max_hp * 0.5
	_cast("hammerfall", m)
	_ok(t.resolve == 0 and absf(P.hp - P.max_hp * 0.6) < 3.0, "Hammerfall should spend Zeal and heal")
	_cast("hallowed_strike", m)
	_ok(t.resolve == 1, "Hallowed Strike should give Zeal")
	_cast("wings_of_dawn", null)
	_ok(is_equal_approx(t.casters.haste(), 1.4), "Wings of Dawn should quicken swings")
	var h: float = P.hp
	cb.deal(P, m, 200.0)
	_ok(P.hp > h, "Wings of Dawn should heal on damage")
	done += 1


func _boss_powers() -> void:
	var cb = main.combat
	var t = main.talents
	var P = main.P
	for sp in ["pyre", "rime", "vigil"]:
		for b in main.talents.data["trees"][CLASS_OF[sp]]["boss_powers"]:
			_as(sp, 30)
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
				_fresh()
				var m = _tough()
				var fire := func(): return m.hp < m.max_hp
				var worked := true
				match str(o["id"]):
					"shackle":
						_cast("blink" if CLASS_OF[sp] == "arcanist" else "holynova", null)
						worked = cb.rooted(m)
					"eat_the_fire":
						_cast("ward" if CLASS_OF[sp] == "arcanist" else "sanctuary", null)
						worked = fire.call()
					"dragonfire":
						_cast({"pyre": "flamestrike", "rime": "hailstorm", "vigil": "holynova"}[sp], m)
						worked = m.buffs.any(func(x): return x.has("dot") and x["id"] != "kindling")
				_ok(worked, "%s: %s did not do its job" % [sp, o["id"]])
	main.hud.show_death(false)
	done += 1


## What to press, best first, for each specialization ("" is a character without talents).
const ORDER := {
	"arcanist": {"": ["ward", "flamestrike", "blast", "bolt"], "pyre": ["ward", "flashover", "cinderfall", "flamestrike", "blast", "bolt"],
		"rime": ["ward", "shatter", "deep_winter", "hailstorm", "splinter", "rimebolt"]},
	"cleric": {"": ["bulwark", "sear", "holynova", "smite"], "vigil": ["bulwark", "daybreak", "sear", "holynova", "smite"],
		"reckoning": ["bulwark", "hammerfall", "wings_of_dawn", "sear", "holynova", "hallowed_strike"]}}


## Whether a player with any sense would press this now.
func _sensible(k: String, foes: Array) -> bool:
	var cs = main.talents.casters
	var t = main.P.target
	match k:
		"flamestrike", "hailstorm", "holynova":
			return foes.size() > 1
		"cinderfall":
			return t.hp > t.max_hp * 0.5
		"deep_winter":
			return foes.size() > 1 and not cs.frozen(t)
		"flashover":
			return cs.count(t, "kindling") >= int(main.talents.mod("max_kindling")) - 1
		"shatter":
			return cs.frozen(t)
		"sear":
			return cs._find(t, "sear").is_empty()
		"daybreak", "hammerfall":
			return main.talents.resolve >= int(main.talents.mod("max_resolve"))
		"bulwark", "ward":
			return cs._find(main.P, "absorb").is_empty()
	return true


## Fights count plain creatures of a floor. Casters start 20 yards away and stand still.
## Returns [share of health lost, seconds, share of mana spent].
func _battle(floor_n: int, type: String, count: int, order: Array, melee: bool) -> Array:
	var cb = main.combat
	var P = main.P
	var res := [0.0, 0.0, 0.0]
	var runs := 8
	var li: Dictionary = main.wd.cr["level_info"][floor_n - 1]
	var lv := int(round((float(li["mob_levels"][0]) + float(li["mob_levels"][1])) / 2.0))
	for i in runs:
		_clear()
		var at: Vector3 = main.wd.ct(float(li["start"][0]), float(li["start"][1]))
		P.x = at.x
		P.z = at.z
		P.dead = false
		_fresh()
		main.talents.resolve = 0
		main.talents.crown = 0
		var foes: Array = []
		for k in count:
			var m = cb.spawn_mob(type, [float(main.wd.CT0) + float(li["start"][0]) + 0.5 * k - 0.25 * (count - 1), float(main.wd.CZ0) + float(li["start"][1]) - 0.8, lv, lv])
			main.crypt._floor_toughness(m)
			cb.add_threat(m, P, 5.0)
			# the walk to a caster, as time before the first blow
			if not melee:
				cb.buff(m, {"id": "walk", "dur": 3.0, "stun": true})
			foes.append(m)
		var t := 0.0
		var took := 0.0
		while t < 240.0:
			var alive := foes.filter(func(x): return not x.dead)
			if alive.is_empty():
				break
			P.target = alive[0]
			P.auto = alive[0]
			var r0: float = P.rage
			for k in order:
				var a: Dictionary = cb.abil[k]
				if P.gcd > 0.0 or P.cast != null:
					break
				if float(P.cds.get(k, 0.0)) > 0.0 or P.rage < float(a.get("cost", 0)) or P.lv < int(a.get("level", 1)) or not _sensible(k, alive):
					continue
				if a.get("target", "") == "ally":
					P.target = P
				cb.use_ability(k)
				P.target = alive[0]
			var h0: float = P.hp
			cb.tick(0.05)
			took += maxf(0.0, h0 - P.hp)
			res[2] += maxf(0.0, r0 - P.rage) / cb.rage_max() / runs
			P.hp = maxf(P.hp, P.max_hp * 0.4)
			if P.dead:
				P.dead = false
				P.hp = P.max_hp * 0.4
			t += 0.05
		res[0] += took / P.max_hp / runs
		res[1] += t / runs
	return res


func _fights(cls: String) -> void:
	for step in [[4, "gaol_skeleton", 12, 1], [7, "deep_goblin", 20, 2], [10, "palace_guard", 30, 3]]:
		for count in [1, 3]:
			var line := "[tal] floor %d, level %d, %d at once:" % [step[0], step[2], count]
			var got := {}
			for sp in ORDER[cls]:
				_be(cls, step[2])
				if sp != "":
					main.talents.choose_spec(sp)
					for id in BUILD[sp]:
						_buy(id)
				_dress(step[3])
				got[sp] = _battle(step[0], step[1], count, ORDER[cls][sp], sp == "reckoning")
				line += "  %s %d%% lost, %.0f s, %d%% mana;" % ["plain" if sp == "" else sp, got[sp][0] * 100, got[sp][1], got[sp][2] * 100]
			print(line)
			for sp in got:
				if sp != "":
					_ok(got[sp][1] < got[""][1] * 1.02, "%s should not be slower than no talents" % sp)
	done += 1
