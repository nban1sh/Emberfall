extends SceneTree
## Crypt surprises check (scripts/crypt_surprises.gd): on every floor there is room for all of them and
## the way out can be walked; bargains, oil, traps, the hunter and the prisoner do what they say; and a
## new trip or quitting leaves nothing behind. Prints [surprises] lines; exit code 1 if something fails.
##   -- floors=1,2,3   only these floors, so the rest can run beside it (each its own XDG_DATA_HOME)
var main
var f := 0
var fails := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[surprises] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		main.crypt.set_process(false)
		var only: Array = range(1, 16)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("floors="):
				only = Array(a.trim_prefix("floors=").split(",")).map(func(s): return int(s))
		for n in only:
			_places(n)
		_visit(only[0])
		_shrine(only[0])
		_oil_and_spikes(only)
		_prisoner(only[0])
		_hunter(only[-1])
		_leave()
		print("[surprises] ", "PASS" if fails == 0 else "%d FAILED" % fails)
		quit(1 if fails > 0 else 0)
	return false


## The buffs a bargain could have left. Unchained is left out: clearing the floor, as _visit does, earns
## it, and it has nothing to do with the shrine.
func _buffs() -> Array:
	return main.P.buffs.filter(func(x): return x["id"] != "unchained")


func _go(p: Vector3) -> void:
	main.P.x = p.x
	main.P.z = p.z


func _run(secs: float, fight := false) -> void:
	for i in int(secs / 0.1):
		if fight:
			main.combat.tick(0.1)
		main.crypt._process(0.1)


func _visit(n: int) -> void:
	main.P.dead = false
	main.P.max_hp = 1e6
	main.P.hp = 1e6
	var s: Array = main.wd.cr["level_info"][n - 1]["start"]
	_go(main.wd.ct(float(s[0]), float(s[1])))
	main.crypt._process(0.1)
	# nobody else about
	for m in main.combat.mobs.duplicate():
		if not m.dead and main.wd.in_crypt(m.x, m.z):
			m.dead = true
			m.respawn_at = INF


## Eight rolls of a floor: everything finds a place, apart, where it can be reached.
func _places(n: int) -> void:
	_visit(n)
	var su = main.crypt.surprises
	su._clear_floor(su.plan[n])   # the floor as it is without a shrine
	su.plan.erase(n)
	su._maps = {}
	var reach: Dictionary = su._reached(n)
	_ok(reach.size() > 300, "floor %d: only %d tiles can be reached" % [n, reach.size()])
	var none := 0
	for i in 8:
		su.new_trip()
		var p: Dictionary = su.plan[n]
		_ok(not p["shrine"].is_empty() and p["oils"].size() == 2, "floor %d: no room for its shrine or oil" % n)
		var cap: Dictionary = su._roll_captive(n, su._kept_clear(n), main.crypt._homes(n))
		if cap.is_empty():
			none += 1
		else:
			_ok(su._reached(n).has(su._tile(cap["at"])), "floor %d: the prisoner can't be reached" % n)
		if not p["shrine"].is_empty():
			var at: Vector3 = p["shrine"]["pos"]
			_ok(not main.wd.walkable(at.x, at.z, 0.3), "floor %d: the shrine isn't solid" % n)
			# it doesn't wall anything off
			var t: Vector2i = p["shrine"]["tile"]
			var now: Dictionary = su._reached(n)
			var lost: Array = reach.keys().filter(func(q): return not now.has(q) and maxi(absi(q.x - t.x), absi(q.y - t.y)) > 1)
			_ok(lost.is_empty(), "floor %d: the shrine on %s blocks the way to %d tiles" % [n, t, lost.size()])
	_ok(none == 0, "floor %d: no place for a prisoner in %d of 8" % [n, none])


func _shrine(n: int) -> void:
	_visit(n)
	var su = main.crypt.surprises
	su.new_trip()
	main.items._refresh_stats()
	var P = main.P
	var full: float = P.max_hp
	var s: Dictionary = su.plan[n]["shrine"]
	var at = su._around(s["pos"], 1.6, 2.6)
	_go(at if at != null else s["pos"])
	_ok(main.keys.fill("[{interact}] Bargain") in su.hud_text(), "no prompt at the shrine")
	main.crypt.light_key()
	_ok(main.crypt.panel.visible, "T doesn't open the shrine")
	var b: Dictionary = main.crypt.surprises.data["shrine"]["bargains"][0]
	su.strike_bargain(s, b)
	_ok(absf(P.max_hp / full - 0.8) < 0.01 and main.talents.mod("all_dmg") >= 0.2, "the Blood Price gives %d of %d health" % [P.max_hp, full])
	var row: Array = main.hud.pf_status.effects(P).filter(func(x): return x["name"] == b["name"])
	_ok(row.size() == 1 and row[0]["left"] < 0.0 and row[0]["tex"] != null, "the bargain has no icon")
	_ok(not su.use(), "a used shrine works again")
	su.enter(n + 1 if n < 15 else 1)
	_ok(P.max_hp == full and su.mod("all_dmg") == 0.0 and _buffs().is_empty(), "the bargain outlives the floor")
	su.enter(n)
	_new_bargains(n)


## The Stone Vow, the Dry Cup, the Robber's Share and the Borrowed Breath.
func _new_bargains(n: int) -> void:
	var su = main.crypt.surprises
	var P = main.P
	var cb = main.combat
	var full: float = P.max_hp
	for b in su.data["shrine"]["bargains"]:
		var s: Dictionary = {"used": false, "pos": su._me(), "heart": Node3D.new()}
		su.strike_bargain(s, b)
		s["heart"].free()
		_ok(absf(P.max_hp / full - (1.0 - float(b["health"]))) < 0.01, "%s takes the wrong health" % b["name"])
		match str(b["id"]):
			"stone_vow":
				_ok(_buffs()[0].get("dr", 0.0) == 0.1 and is_equal_approx(su.mod("speed"), -0.12), "the Stone Vow doesn't hold")
			"dry_cup":
				P.hp = 1.0
				cb.heal(P, 100.0)
				_ok(absf(P.hp - 1.0 - 50.0 * (1.0 + main.talents.mod("healed"))) <= 1.0, "the Dry Cup lets %d of 100 health through" % (P.hp - 1.0))
			"robbers_share":
				var om = main.omens
				var here: bool = om.floor_n > 0 and om.trip["on"]
				_ok(not here or om.luck(P) >= 0.25, "the Robber's Share gives no luck")
				_ok(is_equal_approx(om._shrine_luck(), 0.25), "the Robber's Share gives %.2f luck" % om._shrine_luck())
			"borrowed_breath":
				P.hp = 0.0
				main.talents.casters.rescue(P)
				_ok(P.hp == roundf(P.max_hp * 0.4), "the Borrowed Breath leaves %d of %d health" % [P.hp, P.max_hp])
				P.buffs = P.buffs.filter(func(x): return float(x["t"]) > 0.0)   # as the next tick does
				P.hp = 0.0
				main.talents.casters.rescue(P)
				_ok(P.hp == 0.0 and P.buffs.any(func(x): return x["id"] == "bargain"), "the Borrowed Breath works twice")
	su._end_bargain()
	P.hp = P.max_hp
	_ok(P.max_hp == full and _buffs().is_empty(), "a bargain leaves something behind")


func _foe(at: Vector3, kind := "skeleton"):
	var wd = main.wd
	var m = main.combat.spawn_mob(kind, [at.x / wd.C - 0.5, at.z / wd.C - 0.5, 4, 4])
	m.x = at.x
	m.z = at.z
	return m


func _oil_and_spikes(only: Array) -> void:
	_visit(only[0])
	var su = main.crypt.surprises
	var o: Dictionary = su.plan[only[0]]["oils"][0]
	var by = su._around(o["pos"], 4.0, 7.0)
	_go(by)
	var idle = _foe(o["pos"])
	var foe = _foe(o["pos"])
	var elite = _foe(o["pos"])
	main.elites.promote(elite, ["swift"])
	for m in [foe, elite]:
		main.combat.add_threat(m, main.P, 1.0)
	_ok("oil now! (2 monsters" in su.hud_text(), "no prompt for the oil: " + su.hud_text())
	_ok(main.lessons._due("oil"), "no card explains the oil while it can be lit")
	main.crypt.light_key()
	_ok(o["state"] == "burning", "T doesn't light the oil")
	_run(2.05)
	_ok(foe.hp < foe.max_hp * 0.85, "the fire hardly hurts: %d of %d" % [foe.hp, foe.max_hp])
	_ok(absf((1.0 - elite.hp / elite.max_hp) * 2.0 - (1.0 - foe.hp / foe.max_hp)) < 0.03, "an elite doesn't take half")
	_ok(idle.hp == idle.max_hp, "the fire hurts a creature that isn't fighting")
	_run(6.0)
	_ok(o["state"] == "spent", "the oil burns for ever")
	foe.hp = 1.0
	var xp: int = main.P.kills
	su.hurt(foe, 0.1)
	_ok(foe.dead and main.P.kills == xp + 1, "a trap's kill isn't the player's")
	for m in [idle, elite]:
		main.combat.kill(m)
	for n in only:
		var traps: Array = main.crypt.cb.traps.filter(func(t): return main.wd.crypt_level(float(t["tile"].x)) == n)
		if traps.is_empty():
			continue
		_visit(n)
		var t: Dictionary = traps[0]
		var m = _foe(t["pos"])
		_go(t["pos"] + Vector3(6, 0, 0))
		main.combat.add_threat(m, main.P, 1.0)
		_run(float(t["period"]) * 1.1)
		_ok(m.hp < m.max_hp, "floor %d: its %s don't hurt monsters" % [n, t["kind"]])
		main.combat.kill(m)
		return


func _prisoner(n: int) -> void:
	_visit(n)
	var su = main.crypt.surprises
	var P = main.P
	for ending in ["dies", "fails", "saved"]:
		su.force("prisoner")
		if su.escort.is_empty():
			_ok(false, "no prisoner")
			return
		var e = su.escort["e"]
		_go(su._pos(e) + Vector3(0.8, 0, 0))
		main.combat.now += 30.0
		main.crypt.light_key()
		_ok(su.escort["state"] == "led" and su.escort["waves"].size() == su.data["prisoner"]["ambush_at"].size(), "T doesn't free the prisoner")
		var box = main.hud.speech
		_ok(box.visible and box.who.text == e.name and box.said.get_child_count() >= 1, "what they say on being freed isn't in the box")
		_ok(e.bubble == null or not e.bubble.visible, "the line is over their head as well")
		if ending == "dies":
			main.combat.kill(e)
			_run(0.3)
			_ok(su.escort["state"] == "lost" and su.plan[n]["captive"]["done"], "a dead prisoner is still led")
			_ok(not box.visible, "the dead still talk")
			continue
		if ending == "fails":
			P.dead = true
			su.tick(0.1)
			_ok(su.escort["state"] == "bound", "the prisoner isn't back in irons after the player dies")
			P.dead = false
			continue
		_no_rushing(e)
		# walk them out, killing what comes
		var way: Array = su.escort["way"].duplicate()
		var paid: int = main.items.money
		var met := 0
		for p in way + [su._exit()]:
			_go(p)
			for i in 4:
				su.tick(0.1)
			for m in main.combat.mobs.duplicate():
				if not m.dead and m.ex.get("add", false):
					met += 1
					_ok(main.wd.walkable(m.x, m.z, 0.3), "an ambusher stands in the rock")
					main.combat.kill(m)
		main.combat.now += 30.0
		for i in 100:
			su.tick(0.1)
		var due := 0
		for k in su.data["prisoner"]["ambush_size"][su._section(n) - 1]:
			due += int(k)
		_ok(met == due, "%d lay in wait, not %d" % [met, due])
		_ok(main.items.money > paid and su.plan[n]["captive"]["done"] and su.escort.is_empty(), "the prisoner was not saved: %s" % str(su.escort.get("state")))
		var home: Array = main.crypt.deep["rescued"]
		_ok(home.has(e.name), "%s isn't remembered as led out" % e.name)
		_ok(main.ents.any(func(o): return o.kind == "npc" and o.name == e.name and not main.wd.in_crypt(o.x, o.z)), "%s isn't in the fort" % e.name)
		_ok(range(40).all(func(_i): return su._pick_captive()["name"] != e.name), "%s is locked up again" % e.name)
		main.crypt.deep["rescued"] = su.data["prisoner"]["people"].map(func(w): return w["name"])
		su.settle()
		su.settle()
		for w in su.data["prisoner"]["people"]:
			var there: Array = main.ents.filter(func(o): return o.kind == "npc" and o.name == w["name"])
			_ok(there.size() == 1 and main.wd.walkable(there[0].x, there[0].z, 0.3), "%s isn't standing in the fort once" % w["name"])
			if there.size() == 1:
				_ok(main.ents.all(func(o): return o == there[0] or o.patrol or Vector2(o.x - there[0].x, o.z - there[0].z).length() > 1.2), "%s stands on somebody" % w["name"])
		_ok(su._pick_captive() in su.data["prisoner"]["others"], "nobody else is found once they are all home")
		main.crypt.deep["rescued"] = home


## A prisoner stands still while something awake is near, and when the player runs off without them.
func _no_rushing(e) -> void:
	var su = main.crypt.surprises
	var from: Vector3 = su._pos(e)
	var way: Array = su.escort["way"]
	_go(way[mini(8, way.size() - 1)])
	var m = main.combat.spawn_mob("skeleton", [from.x / main.wd.C + 0.5, from.z / main.wd.C - 0.5, 4, 4])
	main.combat.add_threat(m, main.P, 1.0)
	for i in 10:
		su.tick(0.1)
	_ok(su._flat(from, su._pos(e)) < 0.1, "the prisoner walks on with a monster beside them")
	main.combat.mobs.erase(m)
	m.m["root"].queue_free()
	main.ents.erase(m)
	_go(way[-1])
	for i in 10:
		su.tick(0.1)
	_ok(su._flat(from, su._pos(e)) < 0.1, "the prisoner follows a player who has run far ahead")
	su.escort["trail"].clear()
	_go(from + Vector3(0.8, 0, 0))


func _hunter(n: int) -> void:
	_visit(n)
	var su = main.crypt.surprises
	var P = main.P
	su.force("hunter")
	var li: Array = main.crypt.cb.beacons.filter(func(b): return int(b["level"]) == n)
	for b in li:
		b["lit"] = false
	main.crypt.deep["lit"] = []
	# an open spot to be hunted in
	var spot = su.plan[n]["oils"][0]["pos"]
	_go(spot)
	var states := {}
	for i in 3000:
		main.combat.now += 0.1
		su.tick(0.1)
		states[su.hunt["state"]] = true
		if su.hunt["state"] == "strike":
			break
	_ok(states.has("glimpse") and states.has("strike"), "the hunter never came: %s" % str(states))
	if not states.has("strike"):
		return
	var e = su.hunt["e"]
	_ok(main.elites.rank(e) == "elite" and main.elites.shown(e).size() == 1, "the hunter isn't an elite")
	for k in 2:
		e.hp = e.max_hp * (0.6 - 0.33 * k)
		su.tick(0.1)
		_ok(su.hunt["state"] == "wait" and not main.combat.mobs.has(e) and not e.m["root"].visible, "it doesn't slip away at %d%%" % (e.hp / e.max_hp * 100))
		# it won't come while the player stands by a fire
		li[0]["lit"] = true
		var was: Vector3 = su._me()
		_go(li[0]["pos"] + Vector3(1, 0, 0))
		su.hunt["seen"] = 99
		for i in 700:
			main.combat.now += 0.1
			su.tick(0.1)
		_ok(su.hunt["state"] == "wait", "it attacks someone by a brazier")
		li[0]["lit"] = false
		_go(was)
		for i in 100:
			main.combat.now += 0.1
			su.tick(0.1)
			if su.hunt["state"] == "strike":
				break
		_ok(su.hunt["state"] == "strike" and main.combat.mobs.count(e) == 1 and main.ents.count(e) == 1, "it doesn't come back")
	var corpses: int = main.items.corpses.size()
	e.tag = "p"
	main.combat.kill(e)
	su.tick(0.1)
	_ok(su.hunt.is_empty() and not su.plan[n]["hunts"] and main.items.corpses.size() == corpses + 1, "its death leaves nothing")


func _leave() -> void:
	var su = main.crypt.surprises
	su.new_trip()
	var at: Vector3 = su.plan[su.floor_n]["shrine"]["pos"]
	su.tidy()
	_ok(su.plan.is_empty() and main.wd.walkable(at.x, at.z, 0.3), "quitting leaves a shrine's solid tile behind")
