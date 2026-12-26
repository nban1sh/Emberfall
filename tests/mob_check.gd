extends SceneTree
## Outdoor mob check (green-area thread): mobs stand clear of obstacles, wander near home,
## chase the player round obstacles without getting stuck, and don't pile into one spot.
## Prints [mob] lines; exit code 1 if something fails.
## Run it with --fixed-fps 30: it counts time in frames, so without that a busy or fast computer gives
## the pack less time to spread out and it can report stacked mobs with nothing wrong.
var main
var f := 0
var fails := 0
var outdoor: Array = []
var stats := {"wander_max": 0.0, "blocked_spawns": 0}
## Broad boulders that creatures used to get stuck behind: who chases, from which tile, and the player's.
const ROCKS := [["Goblin Skirmisher", Vector2(253.5, 194.5), Vector2(253.53, 198.23)], ["Bristleback Boar", Vector2(232.96, 17.64), Vector2(233.15, 19.39)]]
var phase := 0
var trial := 0
var trials: Array = []
var t0 := 0
var at_rock := {}   # the trials at a boulder
var res := {"reached": 0, "evaded": 0, "tried": 0, "overlaps": 0, "max_stuck": 0.0}
func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[mob] FAIL ", msg)
func _process(_d: float) -> bool:
	f += 1
	if f == 3 and FileAccess.file_exists("user://emberfall_save.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://emberfall_save.json"))
	if f == 10:
		main.start_new("Tester", "#d5a074", "#2a1d14")
		main.P.hp = 1.0e9
		main.P.max_hp = 1.0e9
		for m in main.combat.mobs:
			if not main.wd.in_crypt(m.x, m.z):
				outdoor.append(m)
				if not main.wd.walkable(m.x, m.z, 0.3):
					stats["blocked_spawns"] += 1
					print("[mob] spawn inside an obstacle: ", m.name, " at tile ", Vector2(m.x, m.z) / main.wd.C)
				# in the fort's safe area a creature gives up every fight at once, so none may live there
				_ok(not main.combat.near_fort(m.hx, m.hz), "%s lives in the fort's safe area, at tile %s" % [m.name, Vector2(m.hx, m.hz) / main.wd.C])
		print("[mob] outdoor mobs: ", outdoor.size())
		# park the player inside the fort so nothing aggroes during the wander phase
		var fp: Vector3 = main.wd.tw(main.wd.FX, main.wd.FY)
		main.P.x = fp.x; main.P.z = fp.z
	# wander phase: 40 s
	if f > 10 and f < 10 + 30 * 40:
		for m in outdoor:
			if m.dead: continue
			# one that fights a passing adventurer may chase it as far as its leash: that is no wandering
			if m.threat.is_empty() and not m.evading:
				var d := Vector2(m.x - m.hx, m.z - m.hz).length()
				stats["wander_max"] = maxf(stats["wander_max"], d)
			if not main.wd.walkable(m.x, m.z, 0.25):
				stats["blocked_spawns"] += 1
	if f == 10 + 30 * 40:
		print("[mob] wander: farthest from home %.1f m, positions inside obstacles: %d" % [stats["wander_max"], stats["blocked_spawns"]])
		_ok(stats["wander_max"] < 24.0, "a mob wandered %.1f m from home" % stats["wander_max"])
		_ok(stats["blocked_spawns"] == 0, "mobs stood inside obstacles")
		# one chase trial per spawn group: player 9 m away on the far side of the nearest obstacle if any
		var seen := {}
		for m in outdoor:
			var key := str(Vector2i(int(m.hx / 12.0), int(m.hz / 12.0)))
			if seen.has(key) or m.dead: continue
			seen[key] = true
			trials.append(m)
		for rock in ROCKS:
			var by: Array = outdoor.filter(func(o): return o.name == rock[0] and not o.dead)
			# the one that lives nearest: far from home it would turn back
			by.sort_custom(func(a, b): return Vector2(a.hx, a.hz).distance_to(rock[1] * main.wd.C) < Vector2(b.hx, b.hz).distance_to(rock[1] * main.wd.C))
			_ok(not by.is_empty(), "no %s left to send round a boulder" % rock[0])
			if not by.is_empty():
				trials.append(by[0])
				at_rock[trials.size() - 1] = rock
		phase = 1
		trial = 0
		t0 = f
	if phase == 1:
		if trial >= trials.size():
			phase = 2
			print("[mob] chase: %d tried, %d reached the player, %d gave up, worst stuck %.1f s, overlapping pairs %d" % [res["tried"], res["reached"], res["evaded"], res["max_stuck"], res["overlaps"]])
			_ok(res["reached"] >= res["tried"] - 1, "mobs failed to reach the player")
			_ok(res["overlaps"] == 0, "mobs stacked inside each other")
			print("[mob] DONE fails=", fails)
			quit(1 if fails > 0 else 0)
			return true
		var m = trials[trial]
		if f == t0:
			# reset everything, then stand the player 9 m from this mob on walkable ground
			for o in outdoor:
				o.threat.clear(); o.evading = false
				o.max_hp = 1.0e9; o.hp = 1.0e9
			var best := Vector2.INF
			if at_rock.has(trial):
				var from: Vector2 = at_rock[trial][1] * main.wd.C
				m.x = from.x; m.z = from.y
				best = at_rock[trial][2] * main.wd.C
			for k in 16:
				if best != Vector2.INF: break
				var a := k * TAU / 16.0
				var px: float = m.x + sin(a) * 9.0
				var pz: float = m.z + cos(a) * 9.0
				if main.wd.walkable(px, pz, 0.4) and not main.combat.near_fort(px, pz):
					best = Vector2(px, pz); break
			if best == Vector2.INF:
				trial += 1; t0 = f + 1; return false
			main.P.x = best.x; main.P.z = best.y
			main.P.dead = false
			main.P.hp = 1.0e9
			main.combat.add_threat(m, main.P, 1.0)
			res["tried"] += 1
		elif f > t0:
			main.P.hp = 1.0e9
			for o in outdoor:
				o.hp = 1.0e9
			res["max_stuck"] = maxf(res["max_stuck"], m.chase_stuck)
			if (f - t0) % 60 == 59 and linger == 0:
				print("[mob]   t=", (f - t0) / 30, " ", m.name, " at ", (Vector2(m.x, m.z) / main.wd.C).snapped(Vector2(0.1, 0.1)), " moving=", m.moving, " stuck=", snappedf(m.chase_stuck, 0.1), " walkable=", main.wd.walkable(m.x, m.z, 0.3), " stunned=", main.combat.stunned(m), " rooted=", main.combat.rooted(m))
			var d: float = Vector2(m.x - main.P.x, m.z - main.P.z).length()
			var busy := false
			for e in m.threat:
				if e != main.P and not e.dead and Vector2(m.x - e.x, m.z - e.z).length() < 1.4 + m.r + 1.2:
					busy = true
			if linger > 0 or d < 1.4 + m.r + 0.9 or busy:
				if linger == 0:
					res["reached"] += 1
				# overlap check among everyone engaged
				var eng: Array = []
				for o in outdoor:
					if not o.dead and not o.threat.is_empty(): eng.append(o)
				_end_trial(eng)
			elif m.evading or f - t0 > 30 * 12:
				res["evaded"] += 1
				_ok(not at_rock.has(trial), "%s can't get round the boulder" % m.name)
				print("[mob] could not reach (evading=", m.evading, " threat=", m.threat.size(), " dead=", m.dead, " home_d=", Vector2(m.x - m.hx, m.z - m.hz).length(), " near_fort=", main.combat.near_fort(m.x, m.z), "): ", m.name, " from tile ", Vector2(m.x, m.z) / main.wd.C, " to ", Vector2(main.P.x, main.P.z) / main.wd.C)
				_end_trial([])
	return false
var linger := 0
const STACKED := 15   # frames: two that cross paths are close for up to 6, two that stand in one spot stay
var close := {}   # pair -> how many frames in a row it has been within half a metre
func _end_trial(eng: Array) -> void:
	# let the pack settle around the player for 2 s, then look for mobs that stay stacked
	if not eng.is_empty():
		linger += 1
		for i in eng.size():
			for j in range(i + 1, eng.size()):
				var pair := [eng[i].get_instance_id(), eng[j].get_instance_id()]
				if Vector2(eng[i].x - eng[j].x, eng[i].z - eng[j].z).length() < 0.5:
					close[pair] = int(close.get(pair, 0)) + 1
				else:
					close.erase(pair)
		# a pair that is close as the 2 s end gets the time to walk on
		if linger < 60 or (linger < 60 + STACKED and close.values().any(func(n): return n < STACKED)): return
		for n in close.values():
			if n >= STACKED:
				res["overlaps"] += 1
	close.clear()
	linger = 0
	trial += 1
	t0 = f + 1
