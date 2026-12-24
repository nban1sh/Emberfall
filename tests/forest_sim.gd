extends "res://tests/boss_sim.gd"
## Plays the woods' fights (single beasts, the pairs they stand in, the goblins, the Thornwatch Alpha
## with the wolves that hear it howl) with every class at the levels they are met, alone and without
## draughts: how many are won, how long they take and the share of a full bar they cost. A tuning
## aid for enemies.json "woods" and the Alpha.
##   -- runs=10  cls=warrior,cleric  only=alpha  gear=start|usual|lucky (worst luck, an ordinary run, a rare two-hander or the like from an elite)
const FIGHTS := [
	# name, player level, gear, creatures [type, level]
	["one wolf", 1, "start", [["wolf", 1]]],
	["a boar", 1, "start", [["boar", 1]]],
	["two wolves", 1, "start", [["wolf", 1], ["wolf", 2]]],
	["two wolves", 2, "usual", [["wolf", 2], ["wolf", 2]]],
	["a boar", 2, "usual", [["boar", 3]]],
	["two wolves", 3, "usual", [["wolf", 3], ["wolf", 3]]],
	["two goblins", 3, "usual", [["goblin", 3], ["goblin", 4]]],
	["two wolves", 4, "usual", [["wolf", 4], ["wolf", 5]]],
	["the Alpha", 2, "usual", ["alpha"]],
	["the Alpha", 3, "usual", ["alpha"]],
	["the Alpha", 4, "usual", ["alpha"]],
	["the Alpha", 2, "lucky", ["alpha"]],
	["the Alpha", 3, "lucky", ["alpha"]]]
const LUCKY := {"warrior": "needle_lance", "arcanist": "barrowbone_staff", "stalker": "shadowmarrow_knives", "cleric": "gravelight_mace"}
const USUAL := {"warrior": "warden_blade", "arcanist": "sparkwood_staff", "stalker": "whisper_blades", "cleric": "dawn_mace"}
var cls := ""


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		arg["runs"] = "10"
		for a in OS.get_cmdline_user_args():
			arg[a.get_slice("=", 0)] = a.get_slice("=", 1)
		for fi in FIGHTS:
			if arg.has("only") and not str(arg["only"]) in str(fi[0]).to_lower():
				continue
			var line := "[woods] %-12s level %d, %-5s gear" % [fi[0], fi[1], fi[2]]
			for c in ["warrior", "arcanist", "stalker", "cleric"]:
				if arg.has("cls") and not c in arg["cls"].split(","):
					continue
				cls = c
				seed(7)
				main.combat.rng.seed = 7
				main.items.rng.seed = 7
				var n := int(arg["runs"])
				var won := 0
				var secs := 0.0
				var lost := 0.0
				for i in n:
					_dress_for(c, int(fi[1]), fi[2])
					var r := _woods(fi[3])
					won += int(r[0])
					secs += r[1]
					lost += r[2]
				line += " | %s %d/%d %3.0fs -%3d%%" % [c.left(4), won, n, secs / n, lost / n * 100]
			print(line)
		quit(0)
	return false


func _dress_for(c: String, lv: int, gear: String) -> void:
	main.P.xp = 0
	_be(c, lv)
	main.P.xp = -100000000
	var it = main.items
	it._empty_bags()
	it.equip = {}
	it.reset_new(c)
	if gear != "start":
		var wear := ["pathfinder_boots", "boarhide_gloves"]
		if lv >= 3:
			wear.append("ranger_leggings" if c != "warrior" else "riveted_gauntlets")
		var w: String = USUAL[c]
		if gear == "lucky":
			# the way the game makes a find in the woods: a middling roll of a rare piece
			w = it.finds.add_record({"base": LUCKY[c], "sec": 0, "depth": 0, "rarity": "rare", "q": 0.75, "stat": it.finds.data["classes"][c]["stat"],
				"props": [["keen", 0.5]], "lv": lv})
		for id in wear:
			if it.weight_ok(id):
				it.equip[it.slot_for(id)] = id
		it.equip["mainhand"] = w
		if c == "stalker":
			it.equip["offhand"] = w
		elif bool(it.item(w).get("two_hand", false)):
			it.equip.erase("offhand")
	it._refresh_stats()


## Returns [won, seconds, share of a full bar lost].
func _woods(who: Array) -> Array:
	var cb = main.combat
	var P = main.P
	_clear()
	for c in main.items.corpses.duplicate():
		main.items._drop_corpse(c)
	main.crypt.level = 0
	var den: Array = cb.ed["spawns"]["alpha"][0]
	var at: Vector3 = main.wd.tw(float(den[0]), float(den[1]))
	P.x = at.x
	P.z = at.z
	P.dead = false
	P.buffs = []
	_fresh()
	P.rage = 0.0 if cb.res_kind() == "rage" else cb.rage_max()
	potions = 0
	var foes := []
	for w in who:
		if w is String:
			foes.append(cb.spawn_mob(w, [float(den[0]), float(den[1])]))
			for p in cb.ed["spawns"]["wolf"]:   # the pack within earshot stands where it lives
				var v: Vector3 = main.wd.tw(float(p[0]), float(p[1]))
				if Vector2(v.x - at.x, v.z - at.z).length() < 20.0:
					cb.spawn_mob("wolf", p)
		else:
			foes.append(cb.spawn_mob(w[0], [float(den[0]), float(den[1]), w[1], w[1]]))
	for i in foes.size():
		var m = foes[i]
		for k in 16:
			var a := TAU * (k + i) / 16.0
			if main.wd.walkable(at.x + sin(a) * 9.0, at.z + cos(a) * 9.0, 0.4):
				m.x = at.x + sin(a) * 9.0
				m.z = at.z + cos(a) * 9.0
				break
		cb.add_threat(m, P, 1.0)
	var t := 0.0
	var lost := 0.0
	var skip := {}   # slams this player doesn't step out of
	while t < 180.0 and not P.dead:
		var up: Array = cb.mobs.filter(func(m): return not m.dead and m.threat.has(P))
		if up.is_empty():
			break
		up.sort_custom(func(a, b): return a.hp < b.hp)
		var out := false
		for m in up:
			var cur: Dictionary = m.ex.get("mv_cur", {})
			if str(cur.get("kind", "")) == "slam":
				if not skip.has(m):
					skip[m] = randf() < 0.33
				if not skip[m] and float(cur["t"]) > 0.4 and cb.dist(P, m) < float(cur["mv"]["radius"]) + 0.6:
					var d: float = maxf(0.1, cb.dist(P, m))
					main._move_toward(P, P.x + (P.x - m.x) / d * 3.0, P.z + (P.z - m.z) / d * 3.0, 7.5 * cb.speed_mult(P), DT)
					P.cast = null
					P.moving = true
					out = true
			else:
				skip.erase(m)
		if not out:
			_think({"warrior": "bulwark", "arcanist": "pyre", "stalker": "assassin", "cleric": "vigil"}[cls], up[0])
		var h0: float = P.hp
		cb.tick(DT)
		lost += maxf(0.0, h0 - P.hp) / P.max_hp
		t += DT
	var won: bool = not P.dead and foes.all(func(m): return m.dead)
	P.dead = false
	main.hud.show_death(false)
	return [won, t, lost]
