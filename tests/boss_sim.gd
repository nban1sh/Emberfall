extends "res://tests/caster_talents_check.gd"
## Plays every scripted boss fight with every class and branch, alone or with companions, through the
## real combat code: a made-up player who steps out of marked attacks (not always), breaks what has
## to be broken, heals and drinks potions. Prints one line a boss
## (hit: marked blows taken a fight / how often they filled the wound, see boss_fights.gd _strike); this is what data/bosses.json
## "hp" and "dmg" are set with.
##   -- boss=gutmaw,skrag  spec=bulwark,pyre  lv=8 (instead of the usual level)  runs=6  party=0|1|2  skill=good|fair|none  gear=last|half|full|shelf (half, and what one visit to Hilde's shelf improves)  mates_gear=on|off (companions wear their own share of the same gear, or none)  mates=sela,brannoc  sets=on|off (set bonuses)  lit=5 (braziers lit on the boss's floor; cold ones make the boss stronger)  per_cold=0.2 (instead of barrow.json's)  again=1 (Vurn beaten before, so nothing wards him)  fixate=off|12,18,6 (first turn, seconds between turns, seconds each lasts, for the bosses that have one)  harder=1.3,1.2 (health and blow of every boss, instead of bosses.json's)  tune=1.0,0.9 (times the health and blow of the bosses fought)  feed=20,0.05 (Gutmaw's ledge: seconds, health back for each left alive)  party_hp=0.3 (instead of bosses.json's)  help=on|off (help fallen companions up, when no mark is near)  numb=0.06 (Assassin: softer blows for each dose of venom)  evis=0.12 (Stalker: health Eviscerate gives back)  log=hits|1|party|dps|gear
const STK := preload("res://tests/stalker_talents_check.gd")
const LV := {"bonecaller": 6, "gutmaw": 8, "hollow_king": 11, "keeper_hollis": 14, "mother_wrack": 16, "gaoler": 19, "gorrak": 22, "brood_queen": 24, "skrag": 27,
	"court_captain": 29, "pale_huntsman": 32, "queen_ysmere": 34,
	"ashen_abbot": 36, "cinderhulk": 37, "vhalgrath": 39}
const SPECS := {"bulwark": "warrior", "reaver": "warrior", "pyre": "arcanist", "rime": "arcanist", "gladiator": "stalker", "assassin": "stalker", "vigil": "cleric", "reckoning": "cleric"}
const PRESS := {
	"warrior": ["charge", "bash", "sweep", "thunder", "strike"], "bulwark": ["charge", "retribution", "bash", "sweep", "thunder", "strike"], "reaver": ["charge", "sever", "reave", "bash", "sweep", "thunder", "strike"],
	"arcanist": ["ward", "flamestrike", "blast", "bolt"], "pyre": ["ward", "flashover", "cinderfall", "flamestrike", "blast", "bolt"], "rime": ["ward", "shatter", "deep_winter", "hailstorm", "splinter", "rimebolt"],
	"stalker": ["fan", "evis", "garrote", "cut"], "gladiator": ["crossguard", "thumbs_down", "evis", "twinstrike", "fan", "cut"], "assassin": ["rouse", "evis", "fan", "garrote", "cut"],
	"cleric": ["bulwark", "sear", "holynova", "smite"], "vigil": ["bulwark", "daybreak", "sear", "holynova", "smite"], "reckoning": ["bulwark", "hammerfall", "wings_of_dawn", "sear", "holynova", "hallowed_strike"]}
const SAVERS := {"wind": 0.55, "wall": 0.45, "evasion": 0.5, "sanctuary": 0.4}
const DT := 0.05
const SPEC_LV := 7   # where the specializations begin (spec_level in data/talents.json)
var arg := {"boss": "", "spec": "", "lv": "", "runs": "4", "party": "0", "skill": "good", "gear": "half", "mates": "sela,brannoc", "log": "", "sets": "on", "lit": "5", "per_cold": "", "again": "0", "harder": "", "fixate": "", "mates_gear": "on", "tune": "", "feed": "", "party_hp": "", "help": "on", "numb": "", "evis": ""}
var potions := 0


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		for a in OS.get_cmdline_user_args():
			arg[a.get_slice("=", 0)] = a.get_slice("=", 1)
		if arg["per_cold"] != "":
			main.wd.cr["light_loop"]["boss_per_cold"] = float(arg["per_cold"])
		if arg["harder"] != "":
			main.fights.rules["harder"] = {"hp": float(arg["harder"].get_slice(",", 0)), "dmg": float(arg["harder"].get_slice(",", 1))}
		for k in main.fights.data:
			if arg["fixate"] == "off":
				main.fights.data[k].erase("fixate")
			elif arg["fixate"] != "" and main.fights.data[k].has("fixate"):
				var v: PackedStringArray = arg["fixate"].split(",")
				main.fights.data[k]["fixate"] = {"first": float(v[0]), "every": float(v[1]), "secs": float(v[2])}
		_try_numbers()
		main.crypt.deep["seals"] = LV.keys() if arg["again"] == "1" else []
		if arg["sets"] == "off":
			main.sets.data["sets"] = {}
		for b in LV:
			if arg["boss"] == "" or b in arg["boss"].split(","):
				_boss(b)
		quit(0)
	return false


## Numbers to try out, given on the command line, in place of the data's own.
func _try_numbers() -> void:
	var fights = main.fights
	if arg["party_hp"] != "":
		fights.rules["party_hp"] = float(arg["party_hp"])
	if arg["numb"] != "":
		main.talents.data["trees"]["stalker"]["specs"]["assassin"]["mods"]["venom_numb"] = float(arg["numb"])
	if arg["evis"] != "":
		main.combat.cd["classes"]["stalker"]["abilities"]["evis"]["heal_pct"] = float(arg["evis"])
	if arg["tune"] != "":
		var v: PackedStringArray = arg["tune"].split(",")
		for k in LV:
			fights.data[k]["hp"] = float(fights.data[k]["hp"]) * float(v[0])
			fights.data[k]["dmg"] = float(fights.data[k]["dmg"]) * float(v[1])
	if arg["feed"] != "":
		var v: PackedStringArray = arg["feed"].split(",")
		for ph in fights.data["gutmaw"]["phases"]:
			for st in ph.get("do", []):
				if st.has("perch"):
					st["time"] = float(v[0])
					st["heal"] = float(v[1])


## Helps a fallen companion up while nothing is about to land. True when that is what this instant is for.
func _helping(m) -> bool:
	var P = main.P
	var up = main.party.pick_up
	if arg["help"] != "on" or int(arg["party"]) == 0 or P.cast != null or P.hp < P.max_hp * 0.5:
		return false
	var down: Array = main.party.members().filter(func(e): return e.dead)
	if down.is_empty() or m.dead or not m.ex.get("st", {}).get("adds", []).filter(func(a): return not a.dead).is_empty():
		return false
	var e = down[0]
	P.auto = null
	if up.lifting != null:
		return true
	if up.beside() == null:
		main._move_toward(P, e.x, e.z, 7.5 * main.combat.speed_mult(P), DT)
		P.moving = true
	elif P.gcd <= 0.0:
		up.start()
	return true


func _boss(b: String) -> void:
	var line := "[sim] %-13s" % b
	for sp in SPECS:
		if arg["spec"] != "" and not sp in arg["spec"].split(","):
			continue
		_ready_up(sp, b)
		var won := 0
		var secs := 0.0
		var low := 0.0
		var left := 0.0
		var hits := 0
		var full := 0
		var fell := 0
		for i in int(arg["runs"]):
			var r := _play(sp, b)
			won += int(r[0])
			secs += r[1]
			low += r[2]
			left += r[3]
			hits += r[4][0]
			full += r[4][1]
			fell += r[5]
		var n := float(arg["runs"])
		line += " %s %d/%d %3.0fs low%3d%% hit %.1f/%.1f fell %.1f%s |" % [sp.left(5), won, int(n), secs / n, low / n * 100, hits / n, full / n, fell / n, "" if won == int(n) else " left%2d%%" % (left / maxf(1.0, n - won) * 100)]
	print(line)


## Level, talents and gear someone would have at this boss: the last section's set, with the pieces
## the floors above in this section have dropped ("half"), none of those ("last"), or the whole set ("full").
func _ready_up(sp: String, b: String) -> void:
	var lv: int = _lv(b)
	var cls: String = SPECS[sp]
	main.P.xp = 0
	_be(cls, lv)
	if lv >= 10:
		main.talents.choose_spec(sp)
	for id in (FULL.get(sp, []) + STK.FULL.get(sp, []) + BUILD.get(sp, [])):
		_buy(id)
	var it = main.items
	var fl: int = main.fights.arenas[b]["level"]
	var sec: int = (fl - 1) / 3
	it._empty_bags()
	it.equip = {}
	if sec == 0:
		it.reset_new(cls)
		# what the woods have given someone by now
		for id in [{"warrior": "warden_blade", "arcanist": "sparkwood_staff", "stalker": "whisper_blades", "cleric": "dawn_mace"}[cls], "boarhide_gloves", "pathfinder_boots"]:
			for i in 2 if id == "whisper_blades" else 1:
				it.equip[it.slot_for(id)] = id
	var got := _set_pieces(cls, sp, fl, lv >= 10)
	for id in got:
		for i in 2 if it.defs[id].get("pair", false) else 1:
			it.equip[it.slot_for(id)] = id
	if arg["gear"] == "shelf":
		_shop(sec)
	# companions get a roll of their own from every kill (party_gear.gd), so they keep about level with the player
	main.party.gear.worn = {}
	if arg["mates_gear"] == "on":
		for e in main.party.advs:
			var mine := {}
			var n_ring := 0
			for id in _set_pieces(e.cls_id, "", fl, false):
				var slot: String = it.defs[id]["slot"]
				if slot == "ring":
					n_ring += 1
					slot = "ring%d" % n_ring
				mine[slot] = id
				if it.defs[id].get("pair", false):
					mine["offhand"] = id
			main.party.gear.worn[e.adv_id] = mine
	it._refresh_stats()
	if arg["log"] == "gear":
		var P = main.P
		print("[gear] %s %s lv %d hp %d armor %d wd %s bonus %s talents %d free %s\n   %s" % [sp, b, P.lv, P.max_hp, P.armor, str(P.get("dmg")), str(it.get("bonus")), main.talents.taken.size() if "taken" in main.talents else -1, main.talents.spec if "spec" in main.talents else "?", str(it.equip)])


## The set pieces a class has by floor fl: the last section's, and those of this one that gear= says.
func _set_pieces(cls: String, sp: String, fl: int, spec: bool) -> Array:
	var out := []
	var sec: int = (fl - 1) / 3
	for s in [sec, sec + 1]:
		var pieces: Array = []
		if s == sec or arg["gear"] == "full":
			pieces = ["feet", "hands", "wrists", "ring_a", "legs", "back", "head", "ring_b", "chest", "neck", "weapon", "shield", "great", "arms", "off"]
		elif arg["gear"] in ["half", "shelf"]:
			if fl % 3 != 1:
				pieces += ["feet", "hands", "wrists"]
			if fl % 3 == 0:
				pieces += ["legs", "head", "back"]
		if s == 0:
			continue
		for id in main.items.defs:
			var d: Dictionary = main.items.defs[id]
			if int(d.get("section", 0)) != s or not cls in d["classes"] or (sp != "" and d.has("specs") and not sp in d["specs"]) or (s != sec and not d["piece"] in pieces):
				continue
			if str(d["piece"]) in (["weapon", "shield"] if sp == "reaver" and spec else ["great"]):
				continue
			out.append(id)
	return out


## Buys whatever is better than what is worn from one of Hilde's shelves (smith_shelf.gd).
func _shop(sec: int) -> void:
	var it = main.items
	var lv: int = mini(main.P.lv, int(it.shelf.conf()["section_ends"][sec]))
	if lv < int(it.shelf.conf()["from_level"]):
		return
	for id: String in it.shelf._rolled(lv):
		var d: Dictionary = it.item(id)
		var slot: String = str(d["slot"])
		if it._worth(d) > it._worth(it.item(str(it.equip.get(slot, "")))):
			it.equip[slot] = id
			if main.p_class == "stalker" and slot == "mainhand":
				it.equip["offhand"] = id


## One fight. Returns [won, seconds, the player's lowest health, the boss's health left].
func _play(sp: String, b: String) -> Array:
	var cb = main.combat
	var P = main.P
	var fights = main.fights
	_clear()
	for c in main.items.corpses.duplicate():
		main.items._drop_corpse(c)
	fights._wipe_t = 0.0
	main.party.pick_up.lifting = null
	var ar: Dictionary = fights.arenas[b]
	main.crypt.level = int(ar["level"])
	# the floor's braziers: the first "lit" of them burn, the rest are cold (crypt.gd boss_mult)
	var ids: Array = main.crypt.brazier_ids(int(ar["level"]))
	main.crypt.deep["lifted"].erase(int(ar["level"]))
	for id in ids:
		main.crypt.deep["lit"].erase(id)
	main.crypt.deep["lit"].append_array(ids.slice(0, int(arg["lit"])))
	var at: Vector3 = main.wd.ct(float(ar["inside"][0]), float(ar["inside"][1]) - 1.0)
	P.x = at.x
	P.z = at.z
	P.dead = false
	_fresh()
	P.hp = P.max_hp
	P.rage = 0.0 if cb.res_kind() == "rage" else cb.rage_max()
	P.buffs = []
	P.xp = 0
	potions = 3
	main.items.potion_cd = 0.0
	main.talents.resolve = 0
	main.talents.crown = 0
	main.talents.slain = {}
	var names: Array = arg["mates"].split(",").slice(0, int(arg["party"]))
	for e in main.party.advs:
		e.in_party = e.adv_id in names
		e.dead = false
		e.lv = P.lv
		main.party._restat(e)
		e.hp = e.max_hp
		e.foe = null
		e.buffs = []
		if e.in_party:
			main.party._bring(e)
	var pt: Array = main.wd.cr["spawns"][b][0]
	var m = cb.spawn_mob(b, [float(main.wd.CT0) + float(pt[0]), float(main.wd.CZ0) + float(pt[1]), int(pt[2]), int(pt[3])])
	var t := 0.0
	var low := 1.0
	var left := 1.0
	var said := ""
	var who_t := {}
	var caught := [0, 0]
	var fell := {}   # companions who died at some point
	var trail := []   # distance to the boss, > walking, c casting, r rooted, ! in a mark, ? in one it has missed
	while t < 420.0 and not P.dead and not m.dead:
		main.items.potion_cd = maxf(0.0, main.items.potion_cd - DT)
		_think(sp, m)
		var h0: float = P.hp
		var b0: float = m.hp / m.max_hp
		cb.tick(DT)
		main._fall(DT)      # main isn't running, and nobody casts in mid-air
		if int(arg["party"]) > 0:
			main.party.tick(DT)
			for e in main.party.members():
				if e.dead:
					fell[e.adv_id] = true
		if arg["log"] == "1":
			var st: Dictionary = m.ex.get("st", {})
			var now := "phase %s, %s %s" % [st.get("phase", "-"), str(st.get("cur", {}).get("mv", {}).get("name", "")), st.get("name", "")]
			if now != said or h0 - P.hp > P.max_hp * 0.1:
				said = now
				print("   %5.1f s  %s  me %d%%  boss %d%%  adds %d things %d  hit %d%%" % [t, now, P.hp / P.max_hp * 100, m.hp / m.max_hp * 100, st.get("adds", []).filter(func(a): return not a.dead).size(), st.get("objects", []).size(), (h0 - P.hp) / P.max_hp * 100])
		t += DT
		if arg["log"] == "party" and fights.active.has(m):
			var who: String = fights._target(m).name
			who_t[who] = float(who_t.get(who, 0.0)) + DT
			for e in main.party.members():
				if e.dead:
					who_t["dead " + e.name] = float(who_t.get("dead " + e.name, 0.0)) + DT
				who_t["low " + e.name] = minf(float(who_t.get("low " + e.name, 1.0)), e.hp / e.max_hp)
		if arg["log"] == "hits":   # each marked blow that landed, and the player's last second and a half before it
			if m.ex.has("st") and int(m.ex["st"].get("struck", 0)) > caught[0]:
				print("[hit] %s %s %.1f s %s: %s" % [sp, b, t, m.ex["st"].get("cur", {}).get("mv", {}).get("name", "-"), " ".join(trail.slice(-32))])
			var over: Array = [] if not m.ex.has("st") else m.ex["st"]["marks"].filter(func(w): return fights.inside(w, P.x, P.z))
			trail.append("%.1f%s%s%s" % [cb.dist(P, m), "r" if cb.rooted(P) else "", ">" if P.moving else ("c" if P.cast != null else ""), "" if over.is_empty() else ("!" if over.any(func(w): return not w.get("roll", false)) else "?")])
		if m.ex.has("st"):
			caught = [int(m.ex["st"].get("struck", 0)), int(m.ex["st"].get("filled", 0))]
		low = minf(low, P.hp / P.max_hp)
		left = 0.0 if m.dead else b0
	if arg["log"] == "dps":
		var w := []
		for e in main.party.advs.slice(0, 4):
			e.lv = P.lv
			e.in_party = true
			main.party._restat(e)
			w.append("%s hp%d dmg%d ar%d" % [e.cls_id.left(4), e.max_hp, e.dmg, e.armor])
			e.in_party = false
		print("[dps] %s %s lv%d g%d me hp%d ar%d dps%d | boss hp%d hit%d | %s" % [sp, b, _lv(b), main.items.gear_levels(), P.max_hp, P.armor, (m.max_hp - m.hp) / t, m.max_hp, m.dmg, str(w)])
	if arg["log"] == "party":
		print("[who] %s %s: %s" % [sp, b, str(who_t)])
	var out := [m.dead, t, maxf(low, 0.0), left, caught, fell.size()]
	if not m.dead and fights.active.has(m):
		fights.reset(m)
	P.dead = false
	main.hud.show_death(false)
	P.lv = main.combat.level_for_power(_lv(b))
	return out


func _lv(b: String) -> int:
	return int(arg["lv"]) if arg["lv"] != "" else int(LV[b])   # on the old curve, as is lv=; _be moves it


## What the player does this instant.
func _think(sp: String, m) -> void:
	var cb = main.combat
	var P = main.P
	var fights = main.fights
	P.moving = false
	if P.dead or cb.stunned(P):
		return
	var st: Dictionary = m.ex.get("st", {})
	var melee: bool = SPECS[sp] in ["warrior", "stalker"] or sp == "reckoning" and P.lv >= SPEC_LV
	# whom to hit
	var t = null
	if not m.dead and not m.evading:
		t = m
	var adds: Array = st.get("adds", []).filter(func(a): return not a.dead)
	var things: Array = st.get("objects", []).filter(func(a): return not a.dead and not a.ex.get("echo", false))
	var walled: bool = m.buffs.any(func(x): return x["id"] == "guard" and float(x.get("dr", 0.0)) > 0.3)
	var pick: Array = things if not things.is_empty() else (adds if walled or m.evading or adds.size() > 1 else [])
	if not pick.is_empty():
		pick.sort_custom(func(x, y): return cb.dist(P, x) < cb.dist(P, y))
		t = pick[0]
	P.target = t
	P.auto = t if t != null and P.auto != null else P.auto
	# step out of the marks it has noticed
	if arg["skill"] != "none" and _noticed(P) and fights.dodge(P, DT, 0.45 if arg["skill"] == "good" else 0.75):
		P.moving = true
		return
	# stay healthy
	if P.hp < P.max_hp * 0.35 and potions > 0 and main.items.potion_cd <= 0.0:
		potions -= 1
		main.items.potion_cd = 30.0
		cb.heal(P, P.max_hp * 0.35)
	var frac: float = P.hp / P.max_hp
	for k: String in SAVERS:
		if cb.abil.has(k) and frac < float(SAVERS[k]):
			_try(k)
	if SPECS[sp] == "cleric" and P.cast == null:
		P.target = P
		if frac < 0.75 and not P.buffs.any(func(x): return x["id"] == "renew"):
			_try("renew")
		if frac < 0.55:
			_try("mend")
		P.target = t
	if t == null:
		return
	if _helping(m):
		return
	# get into reach, but not into fire
	var reach: float = (2.2 + t.r) if melee else 20.0
	var d: float = cb.dist(P, t)
	if d > reach and P.cast == null and not cb.rooted(P):
		var sp_now: float = 7.5 * cb.speed_mult(P)
		var nx: float = P.x + (t.x - P.x) / d * 1.2
		var nz: float = P.z + (t.z - P.z) / d * 1.2
		if arg["skill"] == "none" or not fights.danger(nx, nz, 1.35):
			main._move_toward(P, t.x, t.z, sp_now, DT)
			P.moving = true
			if melee:
				return
	if not cb.alive(t):
		return
	P.auto = t
	var foes: Array = cb.mobs.filter(func(x): return not x.dead and not x.evading and cb.dist(x, t) < 5.0)
	for k: String in PRESS[sp if P.lv >= SPEC_LV else SPECS[sp]]:
		if P.cast != null:
			break
		if not cb.alive(t) or not cb.abil.has(k):
			continue
		if not _worth(k, t, foes):
			continue
		if str(cb.abil[k].get("target", "")) == "ally":
			P.target = P
		_try(k)
		P.target = t if cb.alive(t) else null


func _try(k: String) -> void:
	var cb = main.combat
	var P = main.P
	var a: Dictionary = cb.abil.get(k, {})
	if a.is_empty() or (P.gcd > 0.0 and bool(a.get("gcd", true))) or float(P.cds.get(k, 0.0)) > 0.0 or P.rage < float(a.get("cost", 0)) or P.lv < int(a.get("level", 1)) or (P.moving and a.has("cast")):
		return
	cb.use_ability(k)


func _worth(k: String, t, foes: Array) -> bool:
	var a: Dictionary = main.combat.abil[k]
	var P = main.P
	if a.has("execute") and t.hp > t.max_hp * float(a["execute"]):
		return false
	if a.get("resolve_cost", false) and main.talents.resolve < 3:
		return false
	if a.has("venom_burst") and main.combat.venom_on(t) < 5:
		return false
	if a.has("min_range") and main.combat.dist(P, t) < float(a["min_range"]):
		return false
	match k:
		"sweep", "fan":
			return foes.size() > 1 and main.combat.dist(P, t) < 3.5
		"crossguard":
			return P.hp < P.max_hp * 0.8
		"garrote":
			return not t.buffs.any(func(x): return x["id"] == "garrote")
		"charge":
			return main.combat.dist(P, t) > 6.0 and (arg["skill"] == "none" or not main.fights.danger(t.x, t.z))
	if SPECS.values().has(main.p_class) and main.p_class in ["arcanist", "cleric"]:
		P.target = t
		return _sensible(k, foes)
	return true


## A person misses some marks: "good" about one in eight, "fair" one in three.
func _noticed(P) -> bool:
	var miss: float = {"good": 0.12, "fair": 0.33}[arg["skill"]]
	var any := false
	for m in main.fights.active:
		for w in m.ex["st"]["marks"] + m.ex["st"]["pools"]:
			if not w.has("roll"):
				w["roll"] = randf() < miss
			if main.fights.inside(w, P.x, P.z) and not w["roll"]:
				any = true
	return any
