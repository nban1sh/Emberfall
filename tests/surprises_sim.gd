extends "res://tests/boss_sim.gd"
## Fights the crypt's hunters, or the two ambushes on a prisoner's way out, with every class and branch,
## alone, in the gear someone has on that floor. For each strike or ambush the player starts rested.
## A tuning aid for data/surprises.json.
##   -- what=hunter|ambush  floors=2,5  runs=3  spec=bulwark,pyre  gear=last|half|full
## Prints wins, seconds spent fighting, the lowest health on average, and for ambushes how often the
## prisoner lived.


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		main.crypt.set_process(false)
		arg["runs"] = "3"
		arg["what"] = "hunter"
		arg["floors"] = "2,5,8,11,14"
		for a in OS.get_cmdline_user_args():
			arg[a.get_slice("=", 0)] = a.get_slice("=", 1)
		for n in arg["floors"].split(","):
			_floor(int(n))
		quit(0)
	return false


func _floor(n: int) -> void:
	var boss := ""
	for b in main.fights.arenas:
		if int(main.fights.arenas[b]["level"]) == n:
			boss = b
	var su = main.crypt.surprises
	var start: Array = main.wd.cr["level_info"][n - 1]["start"]
	for sp in SPECS:
		if arg["spec"] != "" and not sp in arg["spec"].split(","):
			continue
		var won := 0
		var saved := 0
		var secs := 0.0
		var low := 0.0
		var hurt := 0.0
		for i in int(arg["runs"]):
			var at: Vector3 = main.wd.ct(float(start[0]), float(start[1]))
			main.P.x = at.x
			main.P.z = at.z
			main.crypt._process(0.1)
			for m in main.combat.mobs.duplicate():
				if main.wd.in_crypt(m.x, m.z):
					main.combat.mobs.erase(m)
			_ready_up(sp, boss)
			for b in main.crypt.cb.beacons:
				b["lit"] = false
			for e in main.party.advs:
				e.in_party = false
			su.new_trip()
			su.force("prisoner" if arg["what"] == "ambush" else "hunter")
			var r: Array = _escort(sp) if arg["what"] == "ambush" else _hunted(sp)
			won += int(r[0])
			secs += r[1]
			low += r[2]
			saved += int(r[3])
			hurt += r[4]
		var k := float(arg["runs"])
		print("[%s] floor %2d %-10s won %d/%d %3.0f s low %3d%%%s" % [arg["what"], n, sp, won, int(k), secs / k, low / k * 100, " prisoner lived %d/%d, lowest %d%%" % [saved, int(k), hurt / k * 100] if arg["what"] == "ambush" else ""])


func _rest() -> void:
	var P = main.P
	_fresh()
	P.dead = false
	P.hp = P.max_hp
	P.buffs = []
	P.rage = 0.0 if main.combat.res_kind() == "rage" else main.combat.rage_max()
	potions = 1
	main.items.potion_cd = 0.0
	main.combat.now += 30.0


## Three strikes, a rest between them.
func _hunted(sp: String) -> Array:
	var su = main.crypt.surprises
	var P = main.P
	var spot: Vector3 = su.plan[su.floor_n]["oils"][0]["pos"]
	P.x = spot.x
	P.z = spot.z
	var secs := 0.0
	var low := 1.0
	var strikes := 0
	while not su.hunt.is_empty() and strikes < 5:
		_rest()
		su.hunt["seen"] = 99
		if su.hunt["e"] == null:
			su._make_hunter(su._around(spot, 9.0, 14.0))
		su.hunt["t"] = 0.0
		for i in 60:
			su.tick(0.05)
			if su.hunt["state"] == "strike":
				break
		if su.hunt["state"] != "strike":
			break
		strikes += 1
		var e = su.hunt["e"]
		while not su.hunt.is_empty() and su.hunt["state"] == "strike" and not P.dead and secs < 400.0:
			main.items.potion_cd = maxf(0.0, main.items.potion_cd - DT)
			_think(sp, e)
			main.combat.tick(DT)
			su.tick(DT)
			secs += DT
			low = minf(low, P.hp / P.max_hp)
		if P.dead:
			break
	var won: bool = not P.dead and su.hunt.is_empty()
	P.dead = false
	main.hud.show_death(false)
	return [won, secs, maxf(low, 0.0), false, 0.0]


func _escort(sp: String) -> Array:
	var su = main.crypt.surprises
	var P = main.P
	var e = su.escort["e"]
	var ward := 1.0
	P.x = e.x
	P.z = e.z
	su.free_captive()
	var secs := 0.0
	var low := 1.0
	for k in su.escort["waves"].size():
		var at: Vector3 = su.escort["waves"][k]
		P.x = at.x
		P.z = at.z
		e.x = at.x
		e.z = at.z
		_rest()
		su.escort["trail"].clear()
		su.tick(0.05)
		while not P.dead:
			var foes: Array = main.combat.mobs.filter(func(m): return not m.dead and not m.threat.is_empty())
			if foes.is_empty() or secs > 300.0:
				break
			foes.sort_custom(func(a, b): return main.combat.dist(P, a) < main.combat.dist(P, b))
			main.items.potion_cd = maxf(0.0, main.items.potion_cd - DT)
			_think(sp, foes[0])
			main.combat.tick(DT)
			su.tick(DT)
			secs += DT
			low = minf(low, P.hp / P.max_hp)
			ward = minf(ward, e.hp / e.max_hp)
		if P.dead or e.dead:
			break
	var out := [not P.dead, secs, maxf(low, 0.0), not e.dead and not P.dead, maxf(ward, 0.0)]
	P.dead = false
	main.hud.show_death(false)
	return out
