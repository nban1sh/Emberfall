extends "res://tests/talents_check.gd"
## What comes back between fights in the crypt (classes.json "crypt_rest"), and the woods' numbers:
## no health by itself, mana up to a floor and once a fight, free heals only in a fight, a brazier's
## and a waystone's warmth once a trip, and finds in the woods that suit the level they drop at.


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		main.crypt.set_process(false)
		for p in [_rest, _fires, _woods_finds]:
			p.call()
		_ok(done == 3, "%d of 3 parts ran to the end" % done)
		print("[rest] ", "PASS" if fails == 0 else "%d FAILED" % fails)
		quit(1 if fails > 0 else 0)
	return false


func _wait(s: float) -> void:
	for i in roundi(s / 0.1):
		main.combat.tick(0.1)


func _go(fl: int) -> void:
	var li: Dictionary = main.wd.cr["level_info"][fl - 1]
	var at: Vector3 = main.wd.ct(float(li["start"][0]), float(li["start"][1]))
	main.P.x = at.x
	main.P.z = at.z
	main.crypt.level = fl
	_clear()


func _rest() -> void:
	var cb = main.combat
	var P = main.P
	_be("warrior", 8)
	P.x = 113.0
	P.z = 129.4
	_clear()
	P.hp = 50.0
	_wait(5.0)
	_ok(P.hp > 80.0, "health still comes back outdoors (%d)" % P.hp)
	_ok(cb.needs_fight(cb.abil["wind"]) == false, "Second Wind works any time outdoors")
	_go(2)
	P.hp = 50.0
	_wait(20.0)
	_ok(is_equal_approx(P.hp, 50.0), "no health comes back by itself in the crypt (%d)" % P.hp)
	P.gcd = 0.0
	cb.use_ability("wind")
	_ok(is_equal_approx(P.hp, 50.0) and not P.cds.has("wind"), "Second Wind needs a fight there")
	P.combat_t = cb.now   # as after a sweep at nothing
	cb.use_ability("wind")
	_ok(is_equal_approx(P.hp, 50.0), "swinging at the air is no fight")
	var m = _mob("skeleton", 5)
	cb.deal(P, m, 1.0)
	cb.use_ability("wind")
	_ok(P.hp > 100.0, "Second Wind works in a fight (%d)" % P.hp)
	_clear()
	# mana: up to the floor, once a fight
	for c in ["arcanist", "cleric"]:
		_be(c, 8)
		_go(2)
		P.rage = 0.0
		_wait(30.0)
		var top: float = cb.rage_max() * float(cb.crypt_rest()["mana_floor"])
		_ok(absf(P.rage - top) < 1.0, "%s: mana comes back to the floor (%d of %d)" % [c, P.rage, top])
		P.rage = 0.0
		_wait(10.0)
		_ok(P.rage < 1.0, "%s: only once after a fight" % c)
		cb._fought = cb.now
		cb.tick(0.1)
		_wait(30.0)
		_ok(P.rage > top * 0.9, "%s: another fight brings it back again" % c)
	P.rage = cb.rage_max()
	P.hp = 50.0
	_ok(cb.cost_of(cb.abil["mend"]) > float(cb.abil["mend"]["cost"]) and cb.cost_of(cb.abil["smite"]) == float(cb.abil["smite"]["cost"]), "healing between fights costs a share of all mana, a blow doesn't")
	cb._fought = cb.now
	_ok(cb.cost_of(cb.abil["mend"]) == float(cb.abil["mend"]["cost"]), "in a fight it costs what it says")
	done += 1


func _fires() -> void:
	var cb = main.combat
	var P = main.P
	_be("warrior", 8)
	_go(2)
	main.crypt.cb.build_level(2)
	main.omens.enter(2)
	main.omens.trip["omens"]["2"] = "risen"
	main.omens.trip["warmed"] = []
	var b: Dictionary = main.crypt.cb.beacons.filter(func(x): return int(x["level"]) == 2)[0]
	b["lit"] = true
	P.x = b["pos"].x + 1.5
	P.z = b["pos"].z
	P.hp = P.max_hp
	main.crypt._warm()
	_ok(main.omens.trip["warmed"].is_empty(), "a brazier isn't used up on someone in good health")
	P.hp = 50.0
	main.crypt._warm()
	var h: float = P.hp
	_ok(h > 50.0, "a burning brazier heals (%d)" % h)
	P.hp = 50.0
	main.crypt._warm()
	_ok(is_equal_approx(P.hp, 50.0), "but once a trip")
	main.omens.trip["warmed"] = []
	main.omens.trip["omens"]["2"] = "blood_price"
	main.crypt._warm()
	_ok(is_equal_approx(P.hp, 50.0), "and not under Blood Price")
	main.omens.trip["omens"]["2"] = "risen"
	main.crypt.cb.build_level(4)
	main.omens.trip["warmed"] = []
	var way: Dictionary = {}
	for w in main.crypt.cb.waystones:
		if int(w["level"]) == 4:
			way = w
	_ok(not way.is_empty() and way["node"] != null, "floor 4 has a waystone")
	if not way.is_empty() and way["node"] != null:
		main.crypt.level = 4
		P.x = way["pos"].x
		P.z = way["pos"].z
		main.crypt.near_way = ""
		main.crypt._waystones()
		_ok(is_equal_approx(P.hp, P.max_hp), "a waystone heals fully (%d of %d)" % [P.hp, P.max_hp])
		P.hp = 50.0
		main.crypt.near_way = ""
		main.crypt._waystones()
		_ok(is_equal_approx(P.hp, 50.0), "once a trip as well")
	done += 1


func _woods_finds() -> void:
	var it = main.items
	for c in ["warrior", "arcanist", "stalker", "cleric"]:
		_be(c, 1)
		for lv in [2, 3, 5]:
			var most := 2 if lv < 4 else 3
			for i in 150:
				var d: Dictionary = it.item(it.finds.roll([0, 0], {"min_rarity": "rare", "lv": lv}))
				if int(d["tier"]) > most:
					_ok(false, "%s: a level %d creature dropped %s of tier %d" % [c, lv, d["name"], int(d["tier"])])
	_ok(main.combat._woods("hp", 1) == 1.0 and main.combat._woods("dmg", 1) == 1.0, "level 1 creatures stay as they were")
	done += 1
