extends "res://tests/pull_sim.gd"
## Clears whole crypt floors with every class and branch, alone, one group after another, keeping health,
## mana and cooldowns from one fight to the next: how many draughts a floor costs, how often the
## character dies and with how much mana the fights start. A tuning aid for classes.json "crypt_rest"
## (what comes back between fights in the crypt). The floor's boss is left out: boss_sim.gd has those.
## A character that is low drinks between fights, waits for the next draught when nearly dead, and a
## Cleric heals with the mana there is. After a death it comes back at full health where it was.
## kit=all: see pull_sim.gd.
##   -- floors=1,2  spec=bulwark,vigil  runs=1  gear=last|half|full  gap=8 (seconds between fights)
##      rest=old (health and mana come back as outdoors)  heal=0.15 mana=0.4 kill=0.03 light=0.15 (instead of crypt_rest's)
##      hp=1.0 dmg=1.0 (creatures' health and damage)
var drunk := 0
var deaths := 0
var fire := 0         # burning braziers passed that still have their warmth to give
var gifts := 0.0      # health from braziers, in full bars


func _floor(fl: int) -> void:
	var cb = main.combat
	_stay_dead()
	var rest: Dictionary = cb.cd["crypt_rest"]
	for k in {"heal": "brazier_health", "light": "brazier_mana", "mana": "mana_floor", "kill": "kill_mana"}:
		if arg.has(k):
			rest[{"heal": "brazier_health", "light": "brazier_mana", "mana": "mana_floor", "kill": "kill_mana"}[k]] = float(arg[k])
	if arg.get("rest", "") == "old":
		cb.cd["crypt_rest"] = {}
	var pulls := _route(fl)
	var fires := int(arg.get("fires", 5))   # what every floor has
	var line := "[run] floor %2d, %2d fights, %2d braziers" % [fl, pulls.size(), fires]
	if arg.has("cost"):
		rest["heal_cost"] = float(arg["cost"])
	if arg.has("floor"):
		rest["classes"]["cleric"]["mana_floor"] = float(arg["floor"])
	for sp in SPECS:
		if arg["spec"] != "" and not sp in arg["spec"].split(","):
			continue
		var n := int(arg["runs"]) if arg["runs"] != "6" else 2
		drunk = 0
		deaths = 0
		gifts = 0.0
		var secs := 0.0
		var mana := 0.0
		var hp := 0.0
		for i in n:
			seed(fl * 100 + i)
			cb.rng.seed = fl * 100 + i
			_ready_up(sp, _boss_of(fl))
			var r := _run(sp, fl, pulls, fires)
			secs += r[0]
			mana += r[1]
			hp += r[2]
		line += "\n   %-10s draughts %4.1f  deaths %3.1f  %4.1f min  starts fights at %3d%% health %3d%% mana  braziers gave %.1f bars" % [sp, float(drunk) / n, float(deaths) / n, secs / n / 60.0, hp / n * 100, mana / n * 100, gifts / n]
	print(line)


## The dead stay dead, as they do on a floor the player is working through (crypt_fallen.gd). That goes by
## the crypt's own places, which these made-up creatures don't have: they would get up again on top of the player.
func _stay_dead() -> void:
	var ed: Dictionary = main.combat.ed
	for k in ["respawn_min", "respawn_max", "rare_respawn"]:
		ed["rules"][k] = 1.0e9
	for t in ed["types"]:
		ed["types"][t]["respawn"] = 1.0e9


## The floor's groups in the order someone walking to the nearest living creature meets them.
func _route(fl: int) -> Array:
	var li: Dictionary = main.wd.cr["level_info"][fl - 1]
	var left := []
	for t in main.wd.cr["spawns"]:
		var d: Dictionary = main.combat.ed["types"][t]
		if d.get("boss", false) or d.get("rare", false):
			continue
		for p in main.wd.cr["spawns"][t]:
			if float(p[0]) >= float(li["x"]) and float(p[0]) < float(li["x"]) + float(li["w"]):
				var v: Vector3 = main.wd.tw(float(main.wd.CT0) + float(p[0]), float(main.wd.CZ0) + float(p[1]))
				left.append([str(t), Vector2(v.x, v.z)])
	var s: Vector3 = main.wd.ct(float(li["start"][0]), float(li["start"][1]))
	var at := Vector2(s.x, s.z)
	var out := []
	while not left.is_empty():
		left.sort_custom(func(a, b): return at.distance_to(a[1]) < at.distance_to(b[1]))
		var first: Array = left[0]
		var g: Array = left.filter(func(o): return o == first or _joins(first, o))
		left = left.filter(func(o): return not o in g)
		at = first[1]
		out.append(g)
	return out


func _run(sp: String, fl: int, pulls: Array, fires: int) -> Array:
	var cb = main.combat
	var P = main.P
	_clear()
	main.crypt.level = fl
	main.omens.floor_n = 0
	var li: Dictionary = main.wd.cr["level_info"][fl - 1]
	var at: Vector3 = main.wd.ct(float(li["start"][0]), float(li["start"][1]))
	P.dead = false
	P.buffs = []
	_fresh()
	P.rage = 0.0 if cb.res_kind() == "rage" else cb.rage_max()
	main.items.potion_cd = 0.0
	for e in main.party.advs:
		e.in_party = false
	var t := 0.0
	var mana := 0.0
	var hp := 0.0
	var lit := 0
	fire = 0
	for i in pulls.size():
		P.x = at.x
		P.z = at.z
		t += _between(sp)
		mana += P.rage / cb.rage_max()
		hp += P.hp / P.max_hp
		t += _clash(sp, fl, pulls[i], at)
		if P.dead:
			deaths += 1
			P.dead = false
			main.hud.show_death(false)
			P.hp = P.max_hp
			P.cds = {}
			P.buffs = []
			if cb.res_kind() != "rage":
				P.rage = cb.rage_max()
			_clear()
		while lit < (i + 1) * fires / pulls.size():   # the braziers on the way, evenly spread
			lit += 1
			fire += 1
	return [t, mana / pulls.size(), hp / pulls.size()]


## The walk to the next group, and whatever the character does to be ready for it.
func _between(sp: String) -> float:
	var cb = main.combat
	var P = main.P
	P.target = null
	P.auto = null
	P.moving = false
	var t := 0.0
	while t < 240.0:
		var frac: float = P.hp / P.max_hp
		var ready := frac >= 0.6
		if SPECS[sp] == "cleric" and P.cast == null and frac < 0.8:
			P.target = P
			if not P.buffs.any(func(x): return x["id"] == "renew"):
				_try("renew")
			elif frac < 0.6:
				_try("mend")
			P.target = null
		var r: Dictionary = cb.crypt_rest()
		if fire > 0 and not r.is_empty() and not cb.in_fight() and (frac < minf(0.7, 1.0 - float(r["brazier_health"])) or cb.res_kind() == "mana" and P.rage < 0.5 * cb.rage_max()):
			fire -= 1
			t += 6.0   # a walk back to it
			var h0: float = P.hp
			cb.refresh(float(r["brazier_health"]), float(r["brazier_mana"]))
			gifts += (P.hp - h0) / P.max_hp
			continue
		if frac < 0.5 and main.items.potion_cd <= 0.0 and P.cast == null and not (SPECS[sp] == "cleric" and P.rage > cb.rage_max() * (float(cb.crypt_rest().get("heal_cost", 0.0)) + 0.1)):
			_drink()
		if cb.crypt_rest().is_empty():
			ready = frac >= 0.9 and (cb.res_kind() != "mana" or P.rage > 0.8 * cb.rage_max())   # it only takes a moment
		if t >= float(arg.get("gap", "8")) and ready and P.cast == null:
			break
		P.moving = P.cast == null and t < float(arg.get("gap", "8"))
		cb.tick(DT)
		main.items.potion_cd = maxf(0.0, main.items.potion_cd - DT)
		t += DT
	return t


func _drink() -> void:
	var P = main.P
	drunk += 1
	main.items.potion_cd = 30.0
	main.combat.heal(P, P.max_hp * 0.35)


func _clash(sp: String, fl: int, group: Array, at: Vector3) -> float:
	var cb = main.combat
	var P = main.P
	for c in main.items.corpses.duplicate():
		main.items._drop_corpse(c)
	P.xp = -100000000   # no level, and no full heal with it
	var li: Dictionary = main.wd.cr["level_info"][fl - 1]
	var foes := []
	for i in group.size():
		var lv: Array = li["mob_levels"]
		var m = cb.spawn_mob(group[i][0], [float(main.wd.CT0) + float(li["start"][0]), float(main.wd.CZ0) + float(li["start"][1]), int(lv[0]), int(lv[1])])
		m.hx = group[i][1].x
		m.hz = group[i][1].y
		main.crypt._floor_toughness(m)
		m.dmg *= float(arg["dmg"])
		m.max_hp = roundf(m.max_hp * float(arg.get("hp", "1.0")))
		m.hp = m.max_hp
		m.ex["base_dmg"] = m.dmg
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
	_opening(foes)
	var t := 0.0
	potions = 1000
	while t < 180.0 and not P.dead:
		var up: Array = foes.filter(func(m): return not m.dead)
		if up.is_empty():
			break
		up.sort_custom(func(a, b): return a.hp < b.hp)
		main.items.potion_cd = maxf(0.0, main.items.potion_cd - DT)
		if not _whole_kit(up):
			_think(sp, up[0])
		cb.tick(DT)
		t += DT
	drunk += 1000 - potions
	return t
