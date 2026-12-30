extends "res://tests/talents_check.gd"
## The rules of the scripted boss fights (scripts/boss_fights.gd, data/bosses.json), no balance:
## every floor has a closed room before its stair down, the gate shuts and opens, a lost fight starts
## over clean, a won one opens the stair, marks hurt only who stands in them, companions step out of
## them, every move and step in the data works, saves from before the boss rooms keep their way down,
## and each cold brazier on a floor makes its boss stronger.


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		_be("warrior", 40)
		_data()
		_old_saves()
		_cold()
		for b in main.fights.arenas:
			_round(b)
		_marks()
		_vurn_ward()
		_ledge()
		_hooked()
		_wrack()
		_turns()
		_smashed_shards()
		print("[boss] %s" % ("PASS" if fails == 0 else "%d FAILED" % fails))
		quit(1 if fails > 0 else 0)
	return false


func _boss(b: String):
	for m in main.combat.mobs:
		if m.mob_type == b and not m.ex.get("add", false):
			return m
	return null


func _put(at: Array) -> void:
	var p: Vector3 = main.wd.ct(float(at[0]), float(at[1]))
	main.P.x = p.x
	main.P.z = p.z


func _run(secs: float) -> void:
	for i in int(secs / 0.05):
		main.P.hp = main.P.max_hp * 20.0   # starter gear: two marks landing at once would kill them
		main.combat.tick(0.05)
	if not main.P.dead:
		main.P.hp = main.P.max_hp


func _data() -> void:
	var fi = main.fights
	var types: Dictionary = main.combat.ed["types"]
	_ok(fi.arenas.size() == 15 and fi.data.size() == 15, "fifteen bosses with a room and a fight each")
	for b in fi.data:
		var a: Dictionary = fi.arenas.get(b, {})
		_ok(not a.is_empty() and types.has(b) and types[b].get("boss", false), b + " has no room or is not marked as a boss")
		var stair: Array = main.wd.cr["stairs"].filter(func(s): return str(s.get("sealed_by", "")) == b)
		if int(a["level"]) < 15:
			_ok(stair.size() == 1 and int(stair[0]["level"]) == int(a["level"]), b + " should hold the stair down")
			if stair.size() == 1:
				var s: Array = stair[0]["at"]
				_ok(float(s[0]) >= a["x"] and float(s[0]) < a["x"] + a["w"] and float(s[1]) >= a["y"] and float(s[1]) < a["y"] + a["h"], b + "'s stair is not in the boss's room")
		var moves: Dictionary = fi.data[b]["moves"]
		var used := {}
		for ph in fi.data[b]["phases"]:
			var ids: Array = ph.get("moves", []).duplicate()
			for d in ph.get("do", []):
				ids += d.get("moves", [])
				for k in ["starved", "fed"]:
					if d.has(k):
						ids.append(d[k])
				for k in ["summon", "object", "decoys", "perch"]:
					if d.has(k):
						_ok(types.has(d[k]), "%s calls a %s, which doesn't exist" % [b, d[k]])
				if d.has("fail"):
					ids.append(d["fail"])
				if d.has("move"):
					ids.append(d["move"])
			for id in ids:
				used[id] = true
				_ok(moves.has(id), "%s has no move %s" % [b, id])
		var wound: Dictionary = fi.data[b].get("wound", {})
		for id in moves.keys() + ([str(wound["then"])] if wound.has("then") else []):
			var after = moves.get(id, {}).get("then", "")
			for nx in (after if after is Array else [str(after)]) + [str(wound.get("then", "")), str(moves.get(id, {}).get("near", {}).get("move", ""))]:
				if nx != "":
					used[nx] = true
					_ok(moves.has(nx), "%s has no move %s" % [b, nx])
		if wound.has("burst"):
			_ok(types.has(wound["burst"]["type"]), b + "'s wound lets out something that doesn't exist")
		for id in moves:
			_ok(used.has(id), "%s never uses %s" % [b, id])


## One fight from the door to the end, against somebody who can't die until told to.
func _round(b: String) -> void:
	var fi = main.fights
	var P = main.P
	var a: Dictionary = fi.arenas[b]
	main.crypt._park(int(a["level"]))   # creatures of the other floors are put away
	var m = _boss(b)
	_ok(m != null, b + " is not in the crypt")
	if m == null:
		return
	main.crypt.level = int(a["level"])
	fi._wipe_t = 0.0
	for id in fi.locks.locks.get(b, []):   # its quest is taken, so its door is open (boss_locks_check.gd has the doors)
		main.quests[str(id)] = {"s": "a", "p": [0, 0, 0]}
	var g: Array = a["gate"][a["gate"].size() / 2]
	var gate: Vector3 = main.wd.ct(float(g[0]), float(g[1]))
	_put([g[0], g[1] + 2])
	_run(0.5)
	_ok(not fi.busy() and main.wd.walkable(gate.x, gate.z, 0.3), b + ": the gate should stand open before the fight")
	_put([a["inside"][0], a["inside"][1] - 1.0])
	_run(0.5)
	_ok(fi.active.has(m), b + ": the fight should start inside")
	_ok(not main.wd.walkable(gate.x, gate.z, 0.3), b + ": the gate should shut")
	_run(4.0)
	# every phase, with everything it calls up
	var mobs0: int = main.combat.mobs.filter(func(x): return x.ex.get("add", false)).size()
	for i in fi.data[b]["phases"].size():
		if not m.ex.has("st"):
			break
		for x in m.ex["st"]["objects"] + m.ex["st"]["adds"]:
			fi._crumble(x)   # broken in time, so the boss moves on
		_run(1.0)
		m.hp = minf(m.hp, m.max_hp * (float(fi.data[b]["phases"][i]["at"]) - 0.02))
		_run(14.0)
		if m.ex.has("st"):
			_ok(int(m.ex["st"]["phase"]) >= i, "%s: phase %d did not begin" % [b, i])
	_ok(fi.active.has(m), b + ": the fight should still be on")
	_ok(fi.in_arena(m, m.x, m.z), b + " left its room")
	_ok(fi.in_arena(m, P.x, P.z), b + ": the player was thrown out of the room")
	# the player falls: all of it starts over
	P.hp = 0.0
	P.dead = true
	main.combat.tick(0.05)
	_ok(not fi.busy() and m.hp == m.max_hp and not m.ex.has("st"), b + " should be whole again after a lost fight")
	_ok(main.wd.walkable(gate.x, gate.z, 0.3), b + ": the gate should open after a lost fight")
	main.combat.release()
	var st: Array = main.wd.cr["level_info"][int(a["level"]) - 1]["start"]
	var home: Vector3 = main.wd.ct(float(st[0]), float(st[1]))
	_ok(not P.dead and Vector2(P.x - home.x, P.z - home.z).length() < 3.0, b + ": should wake at the start of the floor")
	_run(6.0)
	_ok(main.combat.mobs.filter(func(x): return x.ex.get("add", false)).size() <= mobs0, b + ": what it called should be gone")
	var back := float(fi.data[b].get("seat", {}).get("seat", 0.0))     # one with a throne waits on it
	_ok(Vector2(m.x - m.hx, m.z - (m.hz - back)).length() < 1.5, b + " should be back at its place")
	# and once more, to the end
	_put([a["inside"][0], a["inside"][1] - 1.0])
	_run(4.0)
	_ok(fi.active.has(m), b + ": the second try should start")
	m.hp = 1.0
	m.buffs = []
	for i in 400:
		if m.dead:
			break
		m.evading = false
		main.combat.deal(P, m, 99999.0)
		_run(0.1)
	_run(1.0)
	_ok(m.dead and not fi.busy(), b + " should be dead and the fight over")
	_ok(main.wd.walkable(gate.x, gate.z, 0.3), b + ": the gate should open after the win")
	if int(a["level"]) < 15:
		main.crypt.cb.build_level(int(a["level"]))
		main.crypt._seals()
		_ok(main.crypt.deep["seals"].has(b), b + "'s stair should open")


## Nick, Dec 24: braziers still cold when a floor's boss is fought make it stronger in health, damage
## and armour, 30% for each. With all lit it is as strong as it always is, and a lost
## fight leaves it as it was before.
func _cold() -> void:
	var fi = main.fights
	var cr = main.crypt
	var b := "bonecaller"
	var a: Dictionary = fi.arenas[b]
	var n := int(a["level"])
	cr.level = n
	cr._park(n)
	var ids: Array = cr.brazier_ids(n)
	_ok(ids.size() == 5, "floor %d should have five braziers, not %d" % [n, ids.size()])
	var keep: Array = cr.deep["lit"].duplicate()
	cr.deep["lifted"].erase(n)
	var m = _boss(b)
	if fi.get("locks") != null:   # a boss whose door waits for a quest (boss_locks.gd): its quest is taken
		for id in fi.locks.locks.get(b, []):
			main.quests[str(id)] = {"s": "a", "p": [0, 0, 0]}
	var seen := {}
	for k in [5, 2, 0]:
		for id in ids:
			cr.deep["lit"].erase(id)
		cr.deep["lit"].append_array(ids.slice(0, k))
		fi._wipe_t = 0.0
		var g: Array = a["gate"][1]
		_put([g[0], g[1] + 3])
		_run(0.5)
		_put([a["inside"][0], a["inside"][1] - 1.0])
		_run(0.3)
		_ok(fi.active.has(m), "%s: the fight should start with %d braziers lit" % [b, k])
		seen[k] = [m.max_hp, float(m.ex["base_dmg"]), m.armor]
		_ok(cr.boss_text(n) == ("" if k == 5 else "%s: +%d%% health, damage and armour (30%% for each brazier you haven't lit)" % [m.name, roundi((cr.boss_mult(n) - 1.0) * 100.0)]), "the brazier line should tell how much stronger it is (%s)" % cr.boss_text(n))
		fi.reset(m)
		_ok(is_equal_approx(m.armor, float(m.ex["plain_armor"])) and is_equal_approx(float(m.ex["base_dmg"]), float(m.ex["plain_dmg"])), "%s should be its plain self after a lost fight" % b)
	# boss_per_cold 0.3: three of five cold is 1.9, all five cold is 2.5
	for i in 3:
		_ok(absf(seen[0][i] / seen[5][i] - 2.5) < 0.03 and absf(seen[2][i] / seen[5][i] - 1.9) < 0.03,
			"%s with 5, 2 and 0 braziers lit: %s should go 1, 1.9, 2.5 (%.0f %.0f %.0f)" % [b, ["health", "damage", "armour"][i], seen[5][i], seen[2][i], seen[0][i]])
	cr.deep["lifted"].append(n)
	_ok(cr.boss_mult(n) == 1.0, "a floor whose dark has lifted has no cold braziers")
	cr.deep["lifted"].erase(n)
	cr.deep["lit"] = keep
	fi._wipe_t = 0.0


## A mark hurts whoever stands in it when it lands and nobody else; companions walk out.
func _marks() -> void:
	var fi = main.fights
	var P = main.P
	var b := "keeper_hollis"
	var a: Dictionary = fi.arenas[b]
	main.crypt.level = int(a["level"])
	main.crypt._park(int(a["level"]))
	fi._wipe_t = 0.0
	var m = main.combat.spawn_mob(b, main.wd.cr["spawns"][b][0].duplicate())
	m.x = main.wd.ct(float(main.wd.cr["spawns"][b][0][0]), float(main.wd.cr["spawns"][b][0][1])).x
	m.z = main.wd.ct(float(main.wd.cr["spawns"][b][0][0]), float(main.wd.cr["spawns"][b][0][1])).z
	m.hx = m.x
	m.hz = m.z
	var e = main.party.advs[0]
	e.in_party = true
	e.dead = false
	main.party.tick(0.05)   # a companion in the party takes the player's level, as it does in play
	_put([a["inside"][0], a["inside"][1] - 1.0])
	main.combat.tick(0.05)
	_ok(m.ex.has("st"), "the second Hollis should fight")
	if not m.ex.has("st"):
		return
	m.ex["st"]["intro"] = 0.0
	m.ex["st"]["gap"] = 99.0
	m.swing = 99.0
	P.hp = P.max_hp
	P.buffs = []
	var here := Vector2(P.x, P.z)
	fi._mark(m, m.ex["st"], {"shape": "circle", "radius": 3.0, "mult": 1.0}, here + Vector2(8, 0), 0.0, 0.5)
	for i in 14:
		main.combat.tick(0.05)
	_ok(P.hp == P.max_hp, "a mark somewhere else should not hurt")
	fi._mark(m, m.ex["st"], {"shape": "circle", "radius": 3.0, "mult": 1.0}, here, 0.0, 0.5)
	for i in 14:
		main.combat.tick(0.05)
	_ok(P.hp < P.max_hp, "a mark underfoot should hurt")
	e.x = P.x
	e.z = P.z - 1.0
	e.dead = false        # the mark before this one can catch and kill them: outside a party's tick they have little health
	e.hp = e.max_hp
	# a companion's Shield Bash would stun Hollis, and the mark's count waits while the boss is stunned
	m.ex["st"]["stun_ok"] = INF
	fi._mark(m, m.ex["st"], {"shape": "circle", "radius": 3.0, "mult": 1.0}, here, 0.0, 1.8)
	for i in 34:
		main.combat.tick(0.05)
		main.party.tick(0.05)
	_ok(Vector2(e.x, e.z).distance_to(here) > 3.0, "a companion should step out of the mark")
	_chains(m)
	fi.reset(m)
	_wounds()


## Hollis's chains hang ready before the fight, reach the floor in the tick their rows hurt and not
## before, only over the rows that hurt, and go back up after.
func _chains(m) -> void:
	var fi = main.fights
	var P = main.P
	var c = fi.chains.get("keeper_hollis")
	_ok(c != null, "Hollis's chains should hang before the fight")
	if c == null:
		return
	var marks: Array = fi.data["keeper_hollis"]["moves"]["slam"]["marks"]
	for w in m.ex["st"]["marks"]:
		fi._drop(w)
	m.ex["st"]["marks"].clear()
	for half in 2:
		_ok(c.rows[half].size() > 30, "each half of the rows should have its chains (%d)" % c.rows[half].size())
		for o in 2:
			var w := {"mk": marks[o], "x": 0.0, "z": 0.0, "arena": m.ex["arena"]}
			_ok(c.rows[half].all(func(p): return fi.inside(w, p.x, p.y) == (o == half)), "chains %d should hang over their own rows only" % half)
		P.buffs = []
		P.x = c.rows[half][20].x
		P.z = c.rows[half][20].y
		P.hp = P.max_hp
		fi._mark(m, m.ex["st"], marks[half], Vector2(m.x, m.z), 0.0, 1.6)
		var hurt := -1
		var down := -1
		for i in 60:
			main.combat.tick(0.05)
			if hurt < 0 and P.hp < P.max_hp:
				hurt = i
			if down < 0 and c.up[half] < 0.01:
				down = i
			P.hp = maxf(P.hp, P.max_hp * 0.8)
			P.dead = false
		_ok(hurt > 0 and hurt == down, "chains %d should land as they hurt (hurt in tick %d, down in tick %d)" % [half, hurt, down])
		_ok(c.up[half] == c.REST, "chains %d should be hauled up again" % half)


## Marked blows wound the player: the next one hits harder, healing does less, and a full count
## brings the Gaoler's sentence or lets the Brood Queen's young out. All of it goes with the fight.
func _wounds() -> void:
	var fi = main.fights
	var P = main.P
	for b in ["gutmaw", "gaoler", "brood_queen"]:
		var a: Dictionary = fi.arenas[b]
		main.crypt.level = int(a["level"])
		main.crypt._park(int(a["level"]))
		fi._wipe_t = 0.0
		var at: Array = main.wd.cr["spawns"][b][0].duplicate()
		var m = main.combat.spawn_mob(b, at)
		var home: Vector3 = main.wd.ct(float(at[0]), float(at[1]))
		m.x = home.x
		m.z = home.z
		m.hx = m.x
		m.hz = m.z
		_put([a["inside"][0], a["inside"][1] - 1.0])
		main.combat.tick(0.05)
		_ok(m.ex.has("st"), b + ": the wounds fight should start")
		if not m.ex.has("st"):
			continue
		var st: Dictionary = m.ex["st"]
		var w: Dictionary = fi.wound(m)
		P.buffs = []
		P.hp = P.max_hp * 20.0
		var adds: int = st["adds"].size()
		for i in int(w["full"]) - 1:
			fi._strike(m, st, P, 1.0)
			_ok(fi.wounds(P) == i + 1, "%s: %d wounds after %d blows" % [b, fi.wounds(P), i + 1])
		var h: float = P.max_hp * 0.2
		P.hp = 1.0
		main.combat.heal(P, h)
		_ok(P.hp < h * 0.8, b + ": wounds should weaken healing")
		P.hp = P.max_hp * 20.0
		fi._strike(m, st, P, 1.0)
		if w.has("then"):
			_ok(fi.wounds(P) == 0 and st["todo"].size() == 1 and st["todo"][0].get("move") == w["then"], b + ": a full count should bring its answer")
		elif w.has("burst"):
			_ok(fi.wounds(P) == 0 and st["adds"].size() == adds + int(w["burst"]["n"]), b + ": a full count should burst")
		else:
			fi._strike(m, st, P, 1.0)
			_ok(fi.wounds(P) == int(w["full"]), b + ": wounds should stop at a full count")
		fi._strike(m, st, P, 0.1)
		fi.reset(m)
		_ok(fi.wounds(P) == 0, b + ": wounds should go with the fight")
		P.hp = P.max_hp


## A fresh boss with the player in its room and the opening over.
func _face(b: String):
	var fi = main.fights
	for x in fi.active.duplicate():
		fi.reset(x)
	var a: Dictionary = fi.arenas[b]
	main.crypt.level = int(a["level"])
	main.crypt._park(int(a["level"]))
	fi._wipe_t = 0.0
	main.P.buffs = []
	var at: Array = main.wd.cr["spawns"][b][0]
	var m = main.combat.spawn_mob(b, [float(main.wd.CT0) + float(at[0]), float(main.wd.CZ0) + float(at[1]), int(at[2]), int(at[3])])
	_put([a["inside"][0], a["inside"][1] - 1.0])
	_run(4.0)
	_ok(fi.active.has(m), b + " should fight")
	return m


## Runs until this holds, at most secs. Returns whether it did.
func _until(secs: float, what: Callable) -> bool:
	for i in int(secs / 0.05):
		if what.call():
			return true
		_run(0.05)
	return what.call()


## A boss with "fixate" turns on another of the party for a few seconds, never on a player who is alone.
func _turns() -> void:
	var fi = main.fights
	var P = main.P
	for e in main.party.advs:
		e.in_party = false
	var m = _face("gutmaw")
	var st: Dictionary = m.ex["st"]
	st["fix_in"] = 0.0
	_ok(not fi._fixate(m, st) and fi._target(m) == P, "a boss fought alone should not turn")
	var e = main.party.advs[0]
	e.in_party = true
	e.dead = false
	e.x = P.x + 1.0
	e.z = P.z
	m.threat = {P: 100.0, e: 1.0}
	_ok(fi._fixate(m, st) and fi._target(m) == e, "it should turn on the companion")
	fi._fixate_time(st, float(fi.data["gutmaw"]["fixate"]["secs"]) + 0.1)
	_ok(fi._target(m) == P, "then go back to whoever holds it")
	_ok(not fi._fixate(m, st), "and wait before turning again")
	e.in_party = false
	fi.reset(m)


## A smashed shard takes its fire and lamp off the crypt's flicker lists. Left there, they stopped the game.
func _smashed_shards() -> void:
	var flames: int = main.wb.flames.size()
	var lamps: int = main.wb.crypt_lights.size()
	var o: Dictionary = main.fights.make_object({"shape": "shard"})
	main.world_root.add_child(o["root"])
	_ok(main.wb.flames.size() > flames and main.wb.crypt_lights.size() > lamps, "a shard should burn and light the room")
	o["root"].free()
	_ok(main.wb.flames.size() == flames and main.wb.crypt_lights.size() == lamps, "a smashed shard left its fire on the flicker lists")
	main._animate_props(0.016)


## Nick, Dec 24: nothing hurts Vurn while a bone heap stands, until he has been beaten once.
func _vurn_ward() -> void:
	var fi = main.fights
	var P = main.P
	var seals: Array = main.crypt.deep["seals"].duplicate()
	for again in [false, true]:
		main.crypt.deep["seals"].erase("bonecaller")
		if again:
			main.crypt.deep["seals"].append("bonecaller")
		var m = _face("bonecaller")
		m.hp = m.max_hp * 0.69
		_ok(_until(15.0, func(): return m.ex["st"]["objects"].size() == 3), "Vurn should raise three heaps")
		_run(0.1)
		var h: float = m.hp
		main.combat.deal(P, m, 50.0)
		if again:
			_ok(m.hp < h, "a beaten Vurn can be rushed")
			fi.reset(m)
			continue
		_ok(m.hp == h and fi.warded(m), "nothing should hurt Vurn while the heaps stand")
		var heaps: Array = m.ex["st"]["objects"].duplicate()
		for i in 2:
			main.combat.deal(P, heaps[i], 99999.0)
		_run(0.1)
		_ok(fi.warded(m), "one heap is enough to ward him")
		main.combat.deal(P, heaps[2], 99999.0)
		_run(0.1)
		main.combat.deal(P, m, 50.0)
		_ok(m.hp < h and not fi.warded(m) and not m.buffs.any(func(b): return b["id"] == "ward"), "with the heaps broken he can be hurt")
		fi.reset(m)
	main.crypt.deep["seals"] = seals


## Nick, Dec 25: Brannoc's hook always brings the player in, from anywhere in the room and over whatever
## stands in it, holds them a moment, and leaves enough time after that to run from the Bonebreaker.
func _hooked() -> void:
	var fi = main.fights
	var P = main.P
	var pit: Vector3 = main.wd.ct(538.55, 15.83)
	for uv in [[0.05, 0.9], [0.5, 0.95], [0.95, 0.9], [0.5, 0.52]]:
		var m = _face("gaoler")
		var st: Dictionary = m.ex["st"]
		st["cds"] = {}
		for w in st["marks"]:
			fi._drop(w)
		st["marks"].clear()
		st.erase("cur")
		var p: Vector2 = fi._spot(m, uv)
		if uv[1] == 0.52:      # the pit in the middle of the room right between them
			p = Vector2(pit.x, pit.z + 6.0)
			m.x = pit.x
			m.z = pit.z - 6.0
		P.x = p.x
		P.z = p.y
		fi._begin(m, st, P, "pull")
		_ok(_until(4.0, func(): return st.get("cur", {}).has("down")), "the hook should bring the player in from %s" % str(uv))
		_ok(main.combat.dist(m, P) < 4.0 and main.wd.walkable(P.x, P.z, 0.3) and main.combat.rooted(P), "from %s they should lie at his feet, held (%.1f m)" % [str(uv), main.combat.dist(m, P)])
		_ok(_until(1.0, func(): return str(st.get("cur", {}).get("mv", {}).get("name", "")) == "Bonebreaker"), "the Bonebreaker should follow")
		_ok(_until(1.5, func(): return not main.combat.rooted(P)), "the chain should let go")
		var left: float = 0.0
		for w in st["marks"]:
			left = float(w["secs"]) - float(w["t"])
		var run: float = (6.0 - main.combat.dist(m, P)) / 7.5
		_ok(left > run + 0.3 and left < 1.4, "%.2f s to run %.2f s from the Bonebreaker" % [left, run])
		fi.reset(m)
		_ok(not main.combat.rooted(P), "the hook should go with the fight")
	# someone who stands right by him is kicked away first
	var b = _face("gaoler")
	var bt: Dictionary = b.ex["st"]
	for w in bt["marks"]:
		fi._drop(w)
	bt["marks"].clear()
	bt.erase("cur")
	P.x = b.x
	P.z = b.z + 3.0
	fi._choose(b, bt, P, ["pull"] if float(bt["cds"].get("pull", 0.0)) <= 0.0 else [])
	bt["cds"]["pull"] = 0.0
	if not bt.has("cur"):
		fi._choose(b, bt, P, ["pull"])
	_ok(str(bt["cur"]["mv"]["name"]) == "Gaoler's Boot", "he should kick away someone close first")
	_ok(_until(3.0, func(): return str(bt.get("cur", {}).get("mv", {}).get("name", "")) == "Haul In") and main.combat.dist(b, P) > 7.0, "and then throw the hook (%.1f m)" % main.combat.dist(b, P))
	fi.reset(b)


## Nick, Dec 24: Gutmaw jumps on his ledge, out of reach, while the dead come in. Those left alive
## feed him; with all of them killed he falls off and lies open.
func _ledge() -> void:
	var fi = main.fights
	var P = main.P
	var top: Array = fi.data["gutmaw"]["ledge"]["at"]
	var a: Dictionary = fi.arenas["gutmaw"]
	var spot: Vector3 = main.wd.ct(float(a["x"]) + float(top[0]), float(a["y"]) + float(top[1]))
	_ok(not main.wd.walkable(spot.x, spot.z, 0.3), "nobody should walk into the ledge")
	for kill in [true, false]:
		var m = _face("gutmaw")
		m.ex["st"]["phase"] = 1
		m.hp = m.max_hp * 0.55
		_ok(_until(15.0, func(): return m.ex["st"]["adds"].size() == 4), "Gutmaw should call four of the dead")
		_ok(m.evading and Vector2(m.x - spot.x, m.z - spot.z).length() < 0.1 and float(m.ex["lift"]) == float(fi.data["gutmaw"]["ledge"]["up"]), "he should stand on the ledge")
		var h: float = m.hp
		main.combat.deal(P, m, 50.0)
		_ok(m.hp == h, "nobody can reach him there")
		for x in m.ex["st"]["adds"].duplicate():
			if kill:
				main.combat.deal(P, x, 99999.0)
		if kill:
			_run(0.2)
			_ok(m.hp == h and not m.evading, "with the dead killed he gets nothing")
			_run(1.6)
			_ok(m.buffs.any(func(b): return b["id"] == "staggered"), "and falls off the ledge")
		else:
			var meal: Dictionary = fi.data["gutmaw"]["phases"].filter(func(p): return p.get("do", []).any(func(d): return d.has("perch")))[0]["do"][0]
			_ok(_until(float(meal["time"]) + 1.0, func(): return not m.evading), "his time up there should end")
			_ok(m.hp > h + m.max_hp * float(meal["heal"]) * 3.0, "the ones left alive should feed him")
			_ok(m.ex["st"]["adds"].filter(func(x): return not x.dead).is_empty(), "he should have eaten them")
			_run(3.0)
		_ok(float(m.ex.get("lift", 0.0)) == 0.0 and main.wd.walkable(m.x, m.z, 0.3), "he should be back on the floor")
		fi.reset(m)


## Nick, Dec 25: Mother Wrack weeps on the ground until someone comes, then floats; she flies at people and
## comes up under them, and never goes back to her weeping pose while she fights.
func _wrack() -> void:
	var fi = main.fights
	var P = main.P
	var m = _face("mother_wrack")
	var up := float(fi.data["mother_wrack"]["float"]["up"])
	_run(4.0)
	_ok(str(m.ex["pose"]) != "weep" and absf(float(m.ex["lift"]) - up) < 0.7, "Mother Wrack should be in the air once the fight is on")
	var st: Dictionary = m.ex["st"]
	for mv in ["swoop_3", "dive"]:
		st.erase("cur")
		st["gap"] = 99.0
		m.x = m.hx
		m.z = m.hz
		var from := Vector2(m.x, m.z)
		var far := 0.0
		var low := 0.0
		var safe := true
		fi._begin(m, st, P, mv)
		for i in 400:
			if not st.has("cur"):
				break
			_run(0.05)
			far = maxf(far, from.distance_to(Vector2(m.x, m.z)))
			low = minf(low, float(m.ex["lift"]))
			safe = safe and (float(m.ex["lift"]) > -1.4 or m.evading)
		_ok(not st.has("cur") and far > 3.0, "%s should carry her across the room and end" % mv)
		_ok(fi.in_arena(m, m.x, m.z) and main.wd.walkable(m.x, m.z, 0.2), "%s should leave her on open floor" % mv)
		_ok((low < -3.0) == (mv == "dive") and safe, "only the dive takes her under, and nothing reaches her there")
		_run(1.5)
		_ok(not m.evading and not m.ex.has("under") and float(m.ex["lift"]) > 0.5, "after %s she should float in reach again" % mv)
	fi._begin(m, st, P, "dive")
	_run(1.6)
	fi.reset(m)
	_ok(float(m.ex["lift"]) == 0.0 and str(m.ex["pose"]) == "weep" and not m.ex.has("under"), "after a lost fight she weeps on the ground again")


## A character from before the boss rooms, whose deepest sign is on floor 6, may still go down to it.
func _old_saves() -> void:
	var cr = main.crypt
	var way: Array = main.wd.cr["waystones"].filter(func(w): return int(w["level"]) == 6)
	if way.is_empty():
		way = main.wd.cr["waystones"].filter(func(w): return int(w["level"]) > 2)
	var deep: int = int(way[0]["level"])
	var fl := FileAccess.open(cr.DEEP_SAVE, FileAccess.WRITE)
	fl.store_string(JSON.stringify({"name": main.P.name, "map": 3, "seals": [], "attuned": [way[0]["id"]], "read": [], "parts": [], "lit": [], "lifted": []}))
	fl.close()
	cr._load_deep()
	for s in main.wd.cr["stairs"]:
		if str(s.get("sealed_by", "")) != "":
			_ok(cr.deep["seals"].has(s["sealed_by"]) == (int(s["level"]) < deep), "an old save that reached floor %d: stair %s" % [deep, s["id"]])
	cr.deep["seals"] = []
