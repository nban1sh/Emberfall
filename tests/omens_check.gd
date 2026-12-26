extends SceneTree
## Omens check: the random twist each crypt floor gets on a trip, what each one does, and how the loot
## luck of a trip grows, is saved and is lost. Prints [omens] lines; exit code 1 if something fails.
## "-- shots=<folder>" (needs a display) also saves pictures of the omen on screen, of falling stones and of the pale light.
var main
var cb
var om
var fails := 0
var shots := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
	root.size = Vector2i(1920, 1080)
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	print("[omens] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## The player at the start of a floor, or outside the crypt (0), as the game notices it.
func _go(fl: int) -> void:
	var p: Vector3 = main.wd.tw(float(main.wd.d["spawn"][0]), float(main.wd.d["spawn"][1]))
	if fl > 0:
		var s: Array = main.wd.cr["level_info"][fl - 1]["start"]
		p = main.wd.ct(float(s[0]), float(s[1]))
	main.P.x = p.x
	main.P.z = p.z
	main.crypt._process(0.05)
	om.tick_fight(0.0)


func _wait(secs: float) -> void:
	for i in ceili(secs / 0.1):
		main.crypt._process(0.1)


## Puts a floor under an omen and the player on it.
func _under(fl: int, id: String) -> void:
	_go(0)
	om.trip["on"] = true
	om.trip["omens"][str(fl)] = id
	_go(fl)


func _foe(type := "skeleton", dx := 1.0):
	var m = cb.spawn_mob(type, [main.P.x / main.wd.C - 0.5 + dx, main.P.z / main.wd.C - 0.5, 6, 6])
	main.crypt._floor_toughness(m)
	cb.add_threat(m, main.P, 1.0)
	return m


func _kill(m) -> void:
	m.tag = "p"
	cb.kill(m)


func _gone(m) -> void:
	cb.mobs.erase(m)
	main.ents.erase(m)
	m.m["root"].queue_free()


func _run() -> void:
	await _frames(5)
	main.hud.sel_class = "warrior"
	main.start_new("Tester", "#d5a074", "#2a1d14")
	await _frames(3)
	main.hud.close_panels()
	main.set_process(false)
	main.crypt.set_process(false)
	cb = main.combat
	om = main.omens
	main.P.lv = main.combat.level_for_power(8)
	main.P.max_hp = 1000.0
	main.P.hp = 1000.0
	_trips()
	_effects()
	_braziers_stay_lit()
	_champions()
	if shots != "":
		await _pictures()
	print("[omens] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


func _trips() -> void:
	_ok(om.luck(main.P) == 0.0, "no luck outside")
	_go(1)
	var first: String = om.id()
	_ok(first != "" and om.trip["on"], "the first floor has an omen: " + first)
	_ok(is_equal_approx(om.luck(main.P), float(om.current()["luck"])), "its luck counts on the floor")
	_ok(is_equal_approx(main.items.odds.luck(main.P), om.luck(main.P)), "the loot odds count it")
	_go(0)
	_wait(5.0)
	_go(1)
	_ok(om.trip["on"] and om.id() == first, "stepping out for a moment changes nothing")
	_go(0)
	_wait(21.0)
	_ok(not om.trip["on"], "the trip ends after a while outside")
	_go(1)
	_ok(om.id() == first, "a trip that was over in a moment keeps its omen")
	var sur = main.crypt.surprises
	var was_there: Dictionary = sur.plan[1]
	_go(0)
	_wait(21.0)
	_go(1)
	_ok(is_same(sur.plan[1], was_there), "and its surprises")
	var harsh := 0
	for i in 40:
		_go(0)
		om._end()
		om.trip["fell"] = true
		_go(1)
		harsh += int(sur.plan[1]["hunts"] and om.current().get("no_hunter", false)) + int(not sur.plan[1]["captive"].is_empty() and om.current().get("no_prisoner", false))
	_ok(not is_same(sur.plan[1], was_there) and harsh == 0, "a new trip has new ones, picked to go with the omen")
	# whole trips: never the same omen as last time, nor as on the floors just above
	var before: Dictionary = om.trip["omens"].duplicate()
	var again := 0
	var near := 0
	var early := 0
	var seen := {}
	for i in 60:
		om.trip["fell"] = true
		om._begin()
		for fl in range(1, 16):
			var o: String = om._draw(fl)
			om.trip["omens"][str(fl)] = o
			seen[o] = true
			again += int(before.get(str(fl), "") == o)
			early += int(fl < int(om.defs[o]["min_floor"]))
			for k in range(1, 4):
				near += int(om.trip["omens"].get(str(fl - k), "") == o)
		before = om.trip["omens"].duplicate()
	_ok(again == 0 and near == 0 and early == 0, "no omen comes twice running or too early (%d, %d, %d)" % [again, near, early])
	_ok(seen.size() == om.defs.size(), "all %d omens turn up" % om.defs.size())
	# luck: grows with bosses, once each, not from weak ones, up to a limit
	_go(0)
	_go(1)
	var bosses := {}
	for b in main.fights.arenas:
		bosses[int(main.fights.arenas[b]["level"])] = b
	var own := float(om.current()["luck"])
	var boss = cb.spawn_mob(bosses[1], [main.P.x / main.wd.C, main.P.z / main.wd.C, 5, 5])
	_kill(boss)
	_ok(is_equal_approx(om.luck(main.P), own + 0.1), "a floor boss adds a tenth")
	om.beaten(boss)
	_ok(is_equal_approx(om.trip_luck(), 0.1), "but only once")
	om.trip["won"] = []
	main.P.lv = main.combat.level_for_power(30)
	om.beaten(boss)
	main.P.lv = main.combat.level_for_power(8)
	_ok(om.trip_luck() == 0.0, "a boss far below the player adds nothing")
	om.trip["won"] = ["1", "2", "3", "4", "5", "6", "7"]
	_ok(is_equal_approx(om.trip_luck(), 0.5), "it stops at a half")
	_gone(boss)
	# saved and read back
	om.trip["won"] = ["1", "2"]
	om._save()
	var was: Dictionary = om.trip["omens"].duplicate()
	om.from_save({})
	main.crypt._load_deep()
	_ok(om.trip["on"] and om.trip["omens"] == was and is_equal_approx(om.trip_luck(), 0.2), "the trip is in the crypt save")
	main.crypt.level = 0
	_go(1)
	cb.kill(main.P)
	_ok(om.trip_luck() == 0.0 and om.trip["on"], "death takes the luck, not the trip")
	main.P.dead = false
	main.P.hp = 1000.0
	main.hud.show_death(false)


func _effects() -> void:
	# The Fallen Rise
	_under(2, "risen")
	om.now = om.current().duplicate()
	var m = _foe()
	om.rising = []
	m.tag = "p"
	for i in 100:   # until its turn comes up
		if om.rising.is_empty():
			om.on_kill(m)
	m.dead = true
	var kills: int = main.items.corpses.size()
	om.tick_fight(3.0)
	var up: Array = cb.mobs.filter(func(x): return x.ex.get("risen", false))
	_ok(up.size() == 1 and up[0].hp <= up[0].max_hp * 0.36 and up[0].mob_type == m.mob_type, "one of the fallen rises at a third of its health")
	if not up.is_empty():
		var xp: int = main.P.xp
		om.rising = []
		_kill(up[0])
		_ok(main.P.xp == xp and main.items.corpses.size() == kills and om.rising.is_empty(), "the second time it gives nothing and stays down")
		_gone(up[0])
	_gone(m)
	# Restless Blood, Thin Veil, The Listening Dark
	_under(2, "restless")
	m = _foe()
	_ok(is_equal_approx(cb.speed_mult(m), 1.15) and cb.speed_mult(main.P) == 1.0, "restless creatures are faster, the player isn't")
	m.ex["no_omen"] = true
	_ok(cb.speed_mult(m) == 1.0, "no_omen keeps a creature out of it")
	m.ex.erase("no_omen")
	main.fights.active.append(m)
	om.tick_fight(0.0)
	_ok(cb.speed_mult(m) == 1.0, "omens pause during a boss fight")
	main.fights.active.clear()
	_under(2, "thin_veil")
	_ok(is_equal_approx(om.harm(m, main.P), 1.25) and is_equal_approx(om.harm(main.P, m), 1.25), "both sides hit harder under the thin veil")
	_under(2, "listening")
	_ok(is_equal_approx(om.senses(), 1.4), "the listening dark hears further")
	# Blood Price
	_under(2, "blood_price")
	_ok(not om.fires_warm(), "braziers give no warmth under Blood Price")
	main.P.hp = 500.0
	_kill(m)
	_ok(main.P.hp > 500.0, "a kill gives some back (%d)" % int(main.P.hp))
	_gone(m)
	# Bursting Corpses
	_under(2, "bursting")
	main.P.hp = 1000.0
	m = _foe("skeleton", 0.3)
	var by = _foe("skeleton", 0.6)
	var hp: float = by.hp
	_kill(m)
	_ok(om.marks.size() == 1, "a corpse leaves a marked spot")
	om.tick_fight(2.0)
	_ok(om.marks.is_empty() and main.P.hp < 1000.0 and by.hp < hp, "it hurts the player and the creature beside it")
	main.P.hp = 1000.0
	_gone(m)
	m = _foe("skeleton", 0.3)
	_kill(m)
	main.P.x += 8.0
	om.tick_fight(2.0)
	_ok(main.P.hp == 1000.0, "stepping away avoids it")
	main.P.x -= 8.0
	_gone(m)
	_gone(by)
	# Loose Stones
	_under(2, "loose_stones")
	main.P.combat_t = cb.now
	main.P.hp = 1000.0
	om._stone_t = 0.1
	om.tick_fight(0.2)
	_ok(om.marks.size() >= 1 and om.marks[0]["rock"] != null, "stones fall in a fight")
	om.tick_fight(1.7)
	_ok(is_equal_approx(main.P.hp, 880.0), "one hits whoever stays under it (%d)" % int(main.P.hp))
	main.P.hp = 1000.0
	_new_ones()
	_go(0)
	_ok(om.marks.is_empty() and om.now.is_empty(), "leaving the floor clears it all")


## The Dead Hold Grudges, Heavy Tread, Grave Goods, Pale Light.
func _new_ones() -> void:
	_under(2, "grudge")
	var foes := []
	for i in 6:
		foes.append(_foe("skeleton", 0.4 + 0.2 * i))
	var last = foes[5]
	_ok(om.harm(last, main.P) == 1.0, "nobody holds a grudge at first")
	_kill(foes[0])
	_ok(is_equal_approx(om.harm(last, main.P), 1.12) and om.harm(main.P, last) == 1.0, "a death makes the others hit harder")
	for i in range(1, 5):
		_kill(foes[i])
	_ok(is_equal_approx(om.harm(last, main.P), 1.36), "three times at most")
	last.threat.clear()
	om.tick_fight(0.0)
	_ok(om.harm(last, main.P) == 1.0, "the grudge ends with the fight")
	for m in foes:
		_gone(m)
	_under(3, "heavy_tread")
	var m = _foe()
	_ok(is_equal_approx(cb.speed_mult(m), 0.8) and is_equal_approx(om.harm(m, main.P), 1.35) and om.harm(main.P, m) == 1.0, "heavy creatures are slow and hit hard")
	_gone(m)
	_under(2, "grave_goods")
	m = _foe()
	_ok(is_equal_approx(om.harm(main.P, m), 1.0 / 1.15) and om.harm(m, main.P) == 1.0, "Grave Goods makes creatures sturdier")
	var gold: float = main.talents.mod("gold_find")
	main.fights.active.append(m)
	om.tick_fight(0.0)
	_ok(is_equal_approx(gold - main.talents.mod("gold_find"), 1.0), "and twice as rich, bosses aside")
	main.fights.active.clear()
	_under(2, "pale_light")
	main.P.combat_t = cb.now
	om._light_t = 0.1
	om.tick_fight(0.2)
	_ok(not om.light.is_empty() and not om.in_light() and om.harm(main.P, m) == 1.0, "a pale light falls near the player")
	var was := Vector2(main.P.x, main.P.z)
	if not om.light.is_empty():
		main.P.x = om.light["x"]
		main.P.z = om.light["z"]
		_ok(is_equal_approx(om.harm(main.P, m), 1.3) and om.harm(m, main.P) == 1.0, "the player hits harder in it")
		main.P.x = was.x
		main.P.z = was.y
	om.tick_fight(10.0)
	_ok(om.light.is_empty(), "it goes out")
	_gone(m)


## Nick, Dec 25: nothing puts a lit brazier out. The Dying Flames omen is gone, also from saves made under it.
func _braziers_stay_lit() -> void:
	var cr = main.crypt
	_ok(not om.defs.has("embers_die") and not om.defs.values().any(func(o): return o.has("burn")), "no omen burns braziers out")
	_go(0)
	om.trip["on"] = true
	om.trip["omens"] = {"2": "embers_die", "3": "risen"}
	om.trip["before"] = {"2": "embers_die"}
	om._save()
	om.from_save({})
	cr._load_deep()
	_ok(om.trip["omens"] == {"3": "risen"} and om.trip["before"].is_empty(), "a save made under it loads without it")
	cr.level = 0
	_go(2)
	_ok(om.id() != "" and om.id() != "embers_die" and om.defs.has(om.id()), "and that floor draws another omen: " + om.id())
	var bs: Array = cr.cb.beacons.filter(func(b): return int(b["level"]) == 2)
	cr.deep["lit"] = []
	cr.deep["lifted"].erase(2)
	cr._beacons()
	cr._light_beacon(bs[0])
	for i in 30:
		om.tick(20.0)
	cr._beacons()
	_ok(bs[0]["lit"] and bs.slice(1).all(func(b): return not b["lit"]), "a lit brazier still burns ten minutes later")
	for b in bs:
		cr._light_beacon(b)
	cr._beacons()
	_ok(cr.deep["lifted"].has(2) and bs.all(func(b): return b["lit"]), "lighting them all lifts the dark")


func _champions() -> void:
	var usual := 0
	var more := 0
	_under(1, "champions")   # those of a floor the player has left wait there, apart from the ones below
	for fl in [2, 5, 8, 11]:
		_under(fl, "listening")
		var here := func(): return cb.mobs.filter(func(m): return not m.dead and not m.elite.is_empty() and main.wd.in_crypt(m.x, m.z)).size()
		usual += here.call()
		var before: Array = cb.mobs.filter(func(m): return m.elite.is_empty() and not m.dead)
		var dmg := {}
		for m in before:
			main.crypt._floor_toughness(m)
			dmg[m] = m.dmg / main.crypt._few_dmg(m, main.wd.cr["level_info"][fl - 1])
		_under(fl, "champions")
		more += here.call()
		var made: Array = om._raised.filter(func(m): return cb.mobs.has(m))
		_ok(made.all(func(m): return absf(m.dmg / dmg[m] - float(main.elites.data["dmg_mult"])) < 0.01), "floor %d: new elites hit as hard as others" % fl)
		_under(fl, "listening")
		_ok(made.all(func(m): return not cb.mobs.has(m)) and made.all(func(m): return not om._raised.has(m)), "floor %d: they are gone when the omen is" % fl)
	_under(1, "risen")
	_ok(om._raised.is_empty(), "those left waiting go when the player comes back under another omen")
	print("[omens] elites a floor: %.1f as usual, %.1f under the champions omen" % [usual / 4.0, more / 4.0])
	_ok(more > usual * 1.4 and more < usual * 4 + 8, "clearly more elites")


func _pictures() -> void:
	main.set_process(true)
	main.crypt.set_process(true)
	main.god_mode = true
	_under(2, "loose_stones")
	om.trip["won"] = ["1", "2"]
	main.pitch = 0.5
	main.dist = 11.0
	await _frames(20)
	root.disable_3d = false   # only now: drawing is slow without a graphics card
	await _frames(2)
	main.P.combat_t = cb.now
	om._stones()
	for k in om.marks:
		k["t"] = 0.12
	main.set_process(false)
	main.crypt.set_process(false)
	for k in om.marks:
		om._fall(k, 0.0)
	await _frames(2)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join("omen.png"))
	print("[omens] saved ", shots.path_join("omen.png"))
	root.disable_3d = true
	_under(2, "pale_light")
	main.P.combat_t = cb.now
	om._light_t = 0.0
	om.tick_fight(0.01)
	om.tick_fight(0.01)
	main.set_process(true)
	await _frames(3)
	root.disable_3d = false
	await _frames(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join("pale_light.png"))
	print("[omens] saved ", shots.path_join("pale_light.png"))
