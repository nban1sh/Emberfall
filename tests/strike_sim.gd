extends "res://tests/talents_check.gd"
## Whether a Warrior does best with the whole kit or by pressing Sundering Strike over and over:
## damage a second over a long fight for each way of playing, and how often Rage sat full.
## One long-lived foe (or three) at the floor's own strength; the Warrior's health is held at 60%.
##   -- secs=60  foes=1,3
const STEPS := [[2, "gaol_skeleton", 7, 0], [4, "gaol_skeleton", 12, 1], [7, "deep_goblin", 20, 2], [10, "palace_guard", 28, 3]]
const ORDER := {"": ["bash", "sweep", "thunder", "strike"], "bulwark": ["retribution", "bash", "sweep", "thunder", "strike"], "reaver": ["reave", "bash", "sweep", "thunder", "strike"]}


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f < 20:
		return false
	main.set_process(false)
	main.sets.data["sets"] = {}
	var arg := {"secs": "60", "foes": "1,3"}
	for a in OS.get_cmdline_user_args():
		arg[a.get_slice("=", 0)] = a.get_slice("=", 1)
	for step in STEPS:
		for sp in ["", "bulwark", "reaver"]:
			if sp != "" and main.combat.level_for_power(step[2]) < 7:
				continue
			for n in arg["foes"].split(","):
				_row(step, sp, int(n), float(arg["secs"]))
	quit(0)
	return true


func _row(step: Array, sp: String, foes: int, secs: float) -> void:
	_be("warrior", step[2])
	if sp != "":
		main.talents.choose_spec(sp)
	for id in FULL["bulwark" if sp == "" else sp]:
		_buy(id)
	if step[3] > 0:
		_wear(step[3], sp == "reaver")
	var li: Dictionary = main.wd.cr["level_info"][step[0] - 1]
	var type: String = step[1]
	var all: Array = ORDER[sp]
	var out := []
	if foes == 1:   # on a single foe the wide blows only fill the gaps
		all = all.filter(func(k): return not k in ["sweep", "thunder"]) + ["sweep", "thunder"]
	for order in [[], ["strike"], all.filter(func(k): return k != "strike"), all]:
		out.append(_run(li, type, foes, order, secs))
	print("[strike] floor %2d lv %2d %-7s %d foe: swings %4.0f | Strike only %4.0f (%2.0f a min, rage full %2.0f%%) | no Strike %4.0f | all %4.0f (%2.0f Strikes a min, full %2.0f%%) | all / Strike only %.2f" % [step[0], main.P.lv, sp if sp != "" else "no spec", foes,
			out[0][0], out[1][0], out[1][1], out[1][2], out[2][0], out[3][0], out[3][1], out[3][2], out[3][0] / out[1][0]])


## Returns [damage a second, Strikes a minute, share of the time with 90 Rage or more].
func _run(li: Dictionary, type: String, count: int, order: Array, secs: float) -> Array:
	var cb = main.combat
	var P = main.P
	_clear()
	cb.rng.seed = 7
	var at: Vector3 = main.wd.ct(float(li["start"][0]), float(li["start"][1]))
	P.x = at.x
	P.z = at.z
	P.cds = {}
	P.gcd = 0.0
	P.cast = null
	P.rage = 0.0
	main.talents.resolve = 0
	var lv := int(round((float(li["mob_levels"][0]) + float(li["mob_levels"][1])) / 2.0))
	var mobs: Array = []
	for k in count:
		var m = cb.spawn_mob(type, [float(main.wd.CT0) + float(li["start"][0]) + 0.5 * k - 0.25 * (count - 1), float(main.wd.CZ0) + float(li["start"][1]) - 0.8, lv, lv])
		main.crypt._floor_toughness(m)
		m.max_hp = 1e7
		m.hp = 1e7
		cb.add_threat(m, P, 1e6)
		mobs.append(m)
	var t := 0.0
	var strikes := 0
	var full := 0.0
	while t < secs:
		P.dead = false
		P.hp = P.max_hp * 0.6
		P.target = mobs[0]
		P.auto = mobs[0]
		for k in order:
			var a: Dictionary = cb.abil.get(k, {})
			if a.is_empty() or P.gcd > 0.0 or P.cast != null:
				continue
			if float(P.cds.get(k, 0.0)) > 0.0 or P.rage < cb.cost_of(a) or P.lv < int(a.get("level", 1)) or (a.get("resolve_cost", false) and main.talents.resolve < 3):
				continue
			cb.use_ability(k)
			strikes += int(k == "strike")
		full += 0.05 * int(P.rage >= 90.0)
		cb.tick(0.05)
		t += 0.05
	var dealt := 0.0
	for m in mobs:
		dealt += 1e7 - m.hp
	return [dealt / secs, strikes * 60.0 / secs, full / secs * 100.0]
