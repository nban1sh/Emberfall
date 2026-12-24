extends "res://tests/boss_sim.gd"
## Fights the ordinary creatures of the crypt floors, in the groups they really stand in, with every
## class and branch, alone and without potions, in the gear someone has on that floor. A tuning aid for
## barrow.json level_info "mob_hp", "mob_dmg" and "few_dmg". One line a floor and group size: how many
## fights are won, how long they take and how much health they cost (as a share of a full bar; healing
## in between is not taken off, so it can pass 100%).
## With omen=risen,bursting the floor is under each of those omens in turn (data/omens.json; "all", "none"), to see how much harder it gets.
##   -- floors=7,8  runs=6  spec=bulwark,pyre  sizes=1,2,3  gear=last|half|full  dmg=1.0


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		main.crypt.set_process(false)
		arg["runs"] = "6"
		arg["sizes"] = "1,2,3"
		arg["dmg"] = "1.0"
		for a in OS.get_cmdline_user_args():
			arg[a.get_slice("=", 0)] = a.get_slice("=", 1)
		for fl in range(1, 16):
			if not arg.has("floors") or str(fl) in arg["floors"].split(","):
				var omens: PackedStringArray = arg.get("omen", "none").split(",")
				if "none" in omens:
					_floor(fl)
				for o in main.omens.defs:
					if (o in omens or "all" in omens) and fl >= int(main.omens.defs[o]["min_floor"]):
						main.omens.floor_n = fl
						main.omens.trip["omens"] = {str(fl): o}
						print("[pull] ", o)
						_floor(fl)
				main.omens.floor_n = 0
		quit(0)
	return false


## Every group on this floor by size: a creature and those close enough to join it (rules "link_range").
func _groups(fl: int) -> Dictionary:
	var cr: Dictionary = main.wd.cr
	var li: Dictionary = cr["level_info"][fl - 1]
	var here := []
	for t in cr["spawns"]:
		var d: Dictionary = main.combat.ed["types"][t]
		if d.get("boss", false) or d.get("rare", false):
			continue
		for p in cr["spawns"][t]:
			if float(p[0]) >= float(li["x"]) and float(p[0]) < float(li["x"]) + float(li["w"]):
				var v: Vector3 = main.wd.tw(float(main.wd.CT0) + float(p[0]), float(main.wd.CZ0) + float(p[1]))
				here.append([str(t), Vector2(v.x, v.z)])
	var out := {}
	for a in here:
		var g := []
		for b in here:
			if b == a or (a[1] as Vector2).distance_to(b[1]) < main.combat.rf("link_range", 6):
				g.append(b)
		if not out.has(g.size()):
			out[g.size()] = []
		out[g.size()].append(g)
	return out


func _floor(fl: int) -> void:
	var boss := ""
	for b in main.fights.arenas:
		if int(main.fights.arenas[b]["level"]) == fl:
			boss = b
	var groups := _groups(fl)
	for n: String in arg["sizes"].split(","):
		if not groups.has(int(n)):
			continue
		var line := "[pull] floor %2d, %s at once" % [fl, n]
		var all := 0.0
		var specs := 0
		for sp in SPECS:
			if arg["spec"] != "" and not sp in arg["spec"].split(","):
				continue
			seed(fl * 100 + int(n))
			main.combat.rng.seed = fl * 100 + int(n)
			_ready_up(sp, boss)
			var won := 0
			var secs := 0.0
			var lost := 0.0
			var gs: Array = groups[int(n)]
			for i in int(arg["runs"]):
				var r := _pull(sp, fl, gs[i * gs.size() / int(arg["runs"]) if gs.size() > int(arg["runs"]) else i % gs.size()])
				won += int(r[0])
				secs += r[1]
				lost += r[2]
			var k := float(arg["runs"])
			line += " | %s %d/%d %.0fs %d%%" % [sp.left(5), won, int(k), secs / k, lost / k * 100]
			all += lost / k
			specs += 1
		print(line, " | all %d%%" % (all / maxf(1, specs) * 100))


## Returns [won, seconds, health lost as a share of a full bar].
func _pull(sp: String, fl: int, group: Array) -> Array:
	var cb = main.combat
	var P = main.P
	_clear()
	for c in main.items.corpses.duplicate():
		main.items._drop_corpse(c)
	main.crypt.level = fl
	main.omens.marks.map(func(k): k["node"].free())
	main.omens.marks = []
	main.omens.rising = []
	main.omens.tick_fight(0.0)
	var li: Dictionary = main.wd.cr["level_info"][fl - 1]
	var at: Vector3 = main.wd.ct(float(li["start"][0]), float(li["start"][1]))
	P.x = at.x
	P.z = at.z
	P.dead = false
	P.buffs = []
	_fresh()
	P.rage = 0.0 if cb.res_kind() == "rage" else cb.rage_max()
	P.xp = 0
	potions = 0
	main.talents.resolve = 0
	main.talents.crown = 0
	main.talents.slain = {}
	for e in main.party.advs:
		e.in_party = false
	var foes := []
	for i in group.size():
		var lv: Array = li["mob_levels"]
		var m = cb.spawn_mob(group[i][0], [float(main.wd.CT0) + float(li["start"][0]), float(main.wd.CZ0) + float(li["start"][1]), int(lv[0]), int(lv[1])])
		m.hx = group[i][1].x   # where it really stands: that decides how hard it hits
		m.hz = group[i][1].y
		main.crypt._floor_toughness(m)
		m.dmg *= float(arg["dmg"])
		m.ex["base_dmg"] = m.dmg
		# a ring of open spots round the player, about as far as they notice someone
		for k in 24:
			var a := TAU * (k + i) / 24.0
			var far: float = 6.0 - (k / 12) * 3.0
			if main.wd.walkable(at.x + sin(a) * far, at.z + cos(a) * far, 0.4):
				m.x = at.x + sin(a) * far
				m.z = at.z + cos(a) * far
				break
		m.hx = m.x
		m.hz = m.z
		cb.add_threat(m, P, 1.0)
		foes.append(m)
	var t := 0.0
	var lost := 0.0
	while t < 180.0 and not P.dead:
		for m in cb.mobs:
			if m.ex.get("risen", false) and not m in foes:
				foes.append(m)
		var up: Array = foes.filter(func(m): return not m.dead)
		if up.is_empty() and main.omens.rising.is_empty():
			break
		up.sort_custom(func(a, b): return a.hp < b.hp)
		if not up.is_empty():
			_think(sp, up[0])
		var h0: float = P.hp
		cb.tick(DT)
		lost += maxf(0.0, h0 - P.hp) / P.max_hp
		t += DT
	var won: bool = not P.dead and foes.all(func(m): return m.dead)
	P.dead = false
	main.hud.show_death(false)
	P.lv = main.combat.level_for_power(LV[_boss_of(fl)])
	return [won, t, lost]


func _boss_of(fl: int) -> String:
	for b in main.fights.arenas:
		if int(main.fights.arenas[b]["level"]) == fl:
			return b
	return ""
