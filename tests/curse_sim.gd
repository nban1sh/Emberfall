extends "res://tests/boss_sim.gd"
## Fights the guards of the cursed chests with every class and branch, alone, in the gear someone has
## on that floor: whether a lone player can win, how long it takes and how low they get. A tuning aid
## for the "waves" in art-src/crypt-secrets/place_secrets.py.
##   -- floors=1,4  runs=4  spec=bulwark,pyre  gear=last|half|full


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		main.crypt.set_process(false)
		main.crypt._load_deep()
		for a in OS.get_cmdline_user_args():
			arg[a.get_slice("=", 0)] = a.get_slice("=", 1)
		for s in main.wd.secrets:
			if str(s["kind"]) == "cursed" and (not arg.has("floors") or str(int(s["level"])) in arg["floors"].split(",")):
				_curse(s)
		quit(0)
	return false


func _curse(s: Dictionary) -> void:
	var boss := ""
	for b in main.fights.arenas:
		if int(main.fights.arenas[b]["level"]) == int(s["level"]):
			boss = b
	var line := "[curse] floor %2d" % int(s["level"])
	for sp in SPECS:
		if arg["spec"] != "" and not sp in arg["spec"].split(","):
			continue
		_ready_up(sp, boss)
		var won := 0
		var secs := 0.0
		var low := 0.0
		for i in int(arg["runs"]):
			var r := _guards(sp, s)
			won += int(r[0])
			secs += r[1]
			low += r[2]
		var n := float(arg["runs"])
		line += " %s %d/%d %3.0fs low%3d%% |" % [sp.left(5), won, int(n), secs / n, low / n * 100]
	print(line)


## One try at the chest. Returns [won, seconds, the player's lowest health].
func _guards(sp: String, s: Dictionary) -> Array:
	var cb = main.combat
	var P = main.P
	var se = main.crypt.secrets
	var id := str(s["id"])
	_clear()
	se.live.clear()
	for k in ["found", "uncursed", "looted"]:
		main.crypt.deep[k] = []
	main.crypt.deep["found"].append(id)
	main.wd.open_secret(s)
	main.crypt.level = int(s["level"])
	var at: Vector3 = se._chest(s) + Vector3(-float(s["dir"][0]), 0, -float(s["dir"][1])) * 1.6
	P.x = at.x
	P.z = at.z
	P.dead = false
	_fresh()
	P.hp = P.max_hp
	P.rage = 0.0 if cb.res_kind() == "rage" else cb.rage_max()
	P.buffs = []
	potions = 1
	main.items.potion_cd = 0.0
	for e in main.party.advs:
		e.in_party = false
	se.use()
	var t := 0.0
	var low := 1.0
	while t < 240.0 and not P.dead and not main.crypt.deep["uncursed"].has(id):
		main.items.potion_cd = maxf(0.0, main.items.potion_cd - DT)
		for m in se.live[id]["mobs"]:
			main.crypt._floor_toughness(m)
		var foes: Array = se.live[id]["mobs"].filter(func(m): return not m.dead)
		foes.sort_custom(func(a, b): return cb.dist(P, a) < cb.dist(P, b))
		if not foes.is_empty():
			_think(sp, foes[0])
		cb.tick(DT)
		se._fight(s, DT)
		if not se.live[id]["on"] and not main.crypt.deep["uncursed"].has(id):
			break
		t += DT
		low = minf(low, P.hp / P.max_hp)
	var won: bool = main.crypt.deep["uncursed"].has(id)
	P.dead = false
	main.hud.show_death(false)
	return [won, t, maxf(low, 0.0)]
