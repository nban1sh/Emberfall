extends SceneTree
## The crypt's dead stay dead for the whole trip and come back after it (scripts/crypt_fallen.gd), a trip
## has enough creatures for every quest, and no shrine cuts a floor in two. Prints [fallen] lines and what
## one trip is worth in experience; exit code 1 if something fails. It writes and removes slot 6.
const SLOT := 6
var main
var cb
var om
var fa
var fails := 0


func _initialize() -> void:
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	fails += 0 if cond else 1
	print("[fallen] ", "ok   " if cond else "FAIL ", msg)


## The player at the start of a floor, or outside (0).
func _go(fl: int) -> void:
	var p: Vector3 = main.wd.tw(float(main.wd.d["spawn"][0]), float(main.wd.d["spawn"][1]))
	if fl > 0:
		var s: Array = main.wd.cr["level_info"][fl - 1]["start"]
		p = main.wd.ct(float(s[0]), float(s[1]))
	main.P.x = p.x
	main.P.z = p.z
	main.crypt._process(0.05)


func _wait(secs: float) -> void:
	for i in ceili(secs / 0.1):
		main.crypt._process(0.1)


## The crypt's own creatures on a floor that are alive.
func _alive(fl: int) -> Array:
	return main.crypt.all_mobs().filter(func(m): return not m.dead and fa.key_of(m) != "" and main.wd.crypt_level(m.hx / main.wd.C - main.wd.CT0) == fl)


func _census() -> Dictionary:
	var out := {}
	for m in main.crypt.all_mobs():
		if not m.dead and fa.key_of(m) != "":
			out[fa.key_of(m)] = int(out.get(fa.key_of(m), 0)) + 1
	return out


func _kill(m) -> void:
	m.tag = "p"
	cb.kill(m)


## Time enough for every body to be cleared away and for anything due to come back.
func _later(secs: float) -> void:
	cb.now += secs
	for m in cb.mobs.duplicate():
		if m.dead and cb.now > m.respawn_at:
			cb._respawn(m)


func _run() -> void:
	for i in 5:
		await process_frame
	main.hud.sel_class = "warrior"
	main.slot = SLOT
	main.delete_slot(SLOT)
	main.start_new("Tester", "#d5a074", "#2a1d14")
	for i in 3:
		await process_frame
	main.hud.close_panels()
	main.set_process(false)
	main.crypt.set_process(false)
	cb = main.combat
	om = main.omens
	fa = main.crypt.fallen
	_trip()
	_ambush()
	_quests()
	_worth()
	_shrines()
	main.delete_slot(main.slot)
	print("[fallen] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


func _trip() -> void:
	var full := _census()
	_go(1)
	var foes := _alive(1)
	var boss = foes.filter(func(m): return fa._boss(m))[0]
	_ok(foes.size() > 20, "%d creatures on floor 1" % foes.size())
	for m in foes:
		_kill(m)
	_later(301.0)
	_ok(_alive(1).is_empty(), "nobody is back after five minutes")
	_go(2)
	_wait(1.0)
	_go(1)
	_later(1000.0)
	_ok(_alive(1).is_empty(), "nor after the stairs and sixteen minutes, the boss included")
	main.crypt._seals()
	var stair: Array = main.crypt.cb.stairs.filter(func(s): return int(s["level"]) == 1 and str(s.get("sealed_by", "")) == boss.mob_type)
	_ok(stair.size() == 1 and not main.crypt.is_sealed(stair[0]), "the stair down is open on the empty floor")

	# the player falls, wakes at the door and goes back in
	main.P.hp = 0.0
	cb.kill(main.P)
	_wait(30.0)
	cb.release()
	_wait(5.0)
	_go(1)
	_ok(om.trip["on"] and _alive(1).is_empty(), "dying doesn't bring them back")
	_ok(not main.crypt.is_sealed(stair[0]), "and the way down is still open")

	# quitting and loading: a fresh world, then the save
	fa.flush()
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(main.crypt.DEEP_SAVE))
	_ok(saved["trip"]["dead"].size() == foes.size(), "the save knows all %d" % foes.size())
	om.from_save({})
	fa.from_save()
	_ok(_census() == full, "another character finds everyone alive")
	main.crypt._load_deep()
	_ok(_alive(1).is_empty() and _census().size() < full.size(), "loading the save leaves them dead")
	main.crypt._load_deep()
	_ok(_alive(1).is_empty() and _alive(2).size() == _count(full, 2), "and loading twice changes nothing")

	# out of the crypt: twenty seconds, and it fills up
	_go(0)
	_wait(10.0)
	_ok(_alive(1).is_empty(), "ten seconds outside are not enough")
	_wait(15.0)
	_ok(not om.trip["on"] and _census() == full, "after the trip everyone is back in their place, once")
	_ok(cb.mobs.all(func(m): return not main.wd.in_crypt(m.x, m.z)), "and waits parked, out of the way")
	_go(1)
	_ok(_alive(1).size() == foes.size(), "the next trip meets a full floor")

	# a boss keeps its own time
	boss = _alive(1).filter(func(m): return fa._boss(m))[0]
	var small = _alive(1).filter(func(m): return not fa._boss(m))[0]
	_kill(boss)
	_kill(small)
	_go(0)
	_wait(25.0)
	_go(1)
	var now := _alive(1)
	_ok(now.size() == foes.size() - 1 and not now.any(func(m): return fa._boss(m)), "a boss killed a minute ago isn't back with the others")
	_later(1000.0)
	_ok(_census() == full, "but it is once its time has passed")
	_go(0)
	_wait(25.0)


func _count(census: Dictionary, fl: int) -> int:
	var n := 0
	for k in census:
		if main.wd.crypt_level(float(k.get_slice("@", 1).get_slice(",", 0))) == fl:
			n += census[k]
	return n


func _ambush() -> void:
	main.P.max_hp = 1e6
	main.P.hp = 1e6
	for ev in main.wd.cr["events"]:
		var id := str(ev["id"])
		var st: Dictionary = main.crypt.events[id]
		var c: Vector3 = main.wd.ct(float(ev["at"][0]), float(ev["at"][1]))
		_go(main.wd.crypt_level(float(ev["at"][0])))
		main.P.x = c.x
		main.P.z = c.z
		_wait(0.2)
		_ok(st["mobs"].size() == ev["spawn"].size(), "%s: the ambush springs" % id)
		for m in st["mobs"]:   # the player got away: they crumble as they do in combat.gd
			m.dead = true
			m.respawn_at = cb.now
		main.crypt._events(float(ev.get("reset", 300)) + 1.0)
		main.crypt._events(0.1)
		_ok(st["mobs"].size() == ev["spawn"].size() and st["mobs"].all(func(m): return not m.dead), "%s: crumbled, they lie in wait again" % id)
		for m in st["mobs"]:
			_kill(m)
		main.crypt._events(float(ev.get("reset", 300)) + 1.0)
		main.crypt._events(float(ev.get("reset", 300)) + 1.0)
		_ok(st["mobs"].all(func(m): return m.dead), "%s: killed, they stay dead" % id)
		_go(0)
		_wait(25.0)
		_ok(st["armed"] and not fa.is_sprung(id), "%s: the next trip has it again" % id)


## One trip must hold more than enough for a quest, however unlucky its drops.
func _quests() -> void:
	var n := {}
	for t in main.wd.cr["spawns"]:
		n[t] = main.wd.cr["spawns"][t].size()
	var short: Array = []
	for q in main.qs.list:
		for o in q["objectives"]:
			if not str(o["kind"]) in ["kill", "loot"]:
				continue
			var have := 0
			for t in [o["target"]] + o.get("also", []):
				have += int(n.get(str(t), 0))
			var need := float(o["count"]) / float(o.get("chance", 1.0))
			if have > 0 and int(o["count"]) > 1 and have < need * 1.9:
				short.append("%s: %d for %.0f" % [q["id"], have, need])
	_ok(short.is_empty(), "a trip has enough of every quest's creatures %s" % str(short))


## What killing everything once gives, a floor at a time, starting where the crypt does.
func _worth() -> void:
	var P = main.P
	P.lv = 4
	P.xp = 0
	for fl in range(1, 16):
		_go(fl)
		for m in _alive(fl):
			_kill(m)
		if fl % 3 == 0:
			print("[fallen] floors 1 to %d cleared once, nothing else done: level %d and %d%%" % [fl, P.lv, 100 * P.xp / maxi(1, cb.xp_need(P.lv))])
	_go(0)
	_wait(25.0)


func _shrines() -> void:
	var su = main.crypt.surprises
	_go(9)
	su.new_trip()
	su._clear_floor(su.plan[9])
	su.plan.erase(9)
	su._maps.erase(9)
	# a gap one tile wide in the only passage up to the boss, made for this check
	var wd = main.wd
	var was: Array = []
	for x in range(804, 820):
		was.append(wd.cmap[34 * wd.CW + x])
		if x != 810 and was[-1] != wd.WL:
			wd._cset(x, 34, wd.WL)
	su._maps.erase(9)
	_ok(su._reached(9).has(Vector2i(810, 30)), "floor 9's passage is walked through its gap")
	_ok(su._cuts_off(9, Vector2i(810, 34)), "a shrine in the gap at (810, 34) would cut floor 9 in two")
	for i in was.size():
		wd._cset(804 + i, 34, was[i])
	su._maps.erase(9)
	for fl in range(1, 16):
		main.crypt.cb.build_level(fl)
		var whole: int = su._reached(fl).size()
		var worst := 0
		for i in 12:
			var p: Dictionary = su._roll(fl)
			worst = maxi(worst, whole - su._reached(fl).size())
			su._clear_floor(p)
			su._maps.erase(fl)
		if worst > 9:
			_ok(false, "floor %d: a shrine put %d tiles out of reach" % [fl, worst])
	_ok(true, "looked at 12 rolls of every floor")
