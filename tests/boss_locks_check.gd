extends "res://tests/talents_check.gd"
## Boss doors and quest kinds (scripts/boss_locks.gd, data/bosses.json "locks", quests.json "main"):
## every floor's boss has a lock, each lock opens for a quest that asks for that boss, the main story
## never needs a door it hasn't opened yet, Vurn's door stays sealed until The Restless Dead is handed
## in and The Bonecaller's Song taken (and seals again if it is abandoned), nobody is shut inside, and
## main and side quests come apart in the log and the tracker.
##   godot --headless --path . --script res://tests/boss_locks_check.gd
## Prints [lock] lines; exit code 1 if something fails.


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[lock] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Lock Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		_be("warrior", 40)
		var parts := [_data, _story_order, _vurn, _pressed, _kinds]
		for p in parts:
			p.call()
		_ok(done == parts.size(), "%d of %d parts ran to the end" % [done, parts.size()])
		print("[lock] %s" % ("PASS" if fails == 0 else "%d FAILED" % fails))
		quit(1 if fails > 0 else 0)
	return false


func _kills(q: Dictionary, boss: String) -> bool:
	return (q["objectives"] as Array).any(func(o): return str(o["kind"]) == "kill" and str(o["target"]) == boss)


func _data() -> void:
	var lk = main.fights.locks
	var qs = main.qs
	for b in main.fights.arenas:
		_ok(lk.locks.has(b), b + " has no lock")
		var ids: Array = lk.locks.get(b, [])
		_ok(ids.any(func(id): return qs.by_id.has(str(id)) and _kills(qs.by_id[str(id)], b)), b + ": none of its quests asks for it")
		for id in ids:
			_ok(qs.by_id.has(str(id)), "%s: no quest %s" % [b, id])
			if qs.by_id.has(str(id)):
				_ok(lk.keys.has(str(qs.by_id[str(id)]["giver"])), "%s: %s's giver hands over nothing named" % [b, id])
		# a boss that only a side quest asks for must also open for a main one, so no side quest is needed
		if not ids.any(func(id): return qs.by_id.has(str(id)) and qs.is_main(qs.by_id[str(id)])):
			_ok(false, b + " opens only for side quests")
	done += 1


## The floor each objective of a quest is on, or 0 for one up in the woods or the fort.
func _floors(q: Dictionary) -> Array:
	var wd = main.wd
	var out: Array = []
	for o in q["objectives"]:
		match str(o["kind"]):
			"kill", "loot":
				var types: Array = [str(o["target"])] + o.get("also", [])
				var best := 99
				for m in main.crypt.all_mobs():
					if types.has(str(m.mob_type)):
						best = mini(best, _step(wd.crypt_level(m.x / wd.C - wd.CT0)))
				if best < 99:
					out.append(best)
			"read":
				for l in wd.cr.get("lore", []):
					if str(l["id"]) == str(o["target"]):
						out.append(_step(int(l["level"])))
			"light", "floor":
				out.append(_step(int(o["target"])))
	return out


## How many stairs down a floor is, counting from floor 1 (the floor numbers are not in that order).
var _descent: Array = []
func _step(floor_n: int) -> int:
	if _descent.is_empty():
		var wd = main.wd
		var cur := 1
		_descent = [1]
		while true:
			var s: Array = wd.cr["stairs"].filter(func(x): return str(x["dir"]) == "down" and int(x["level"]) == cur)
			if s.is_empty() or _descent.size() > 20:
				break
			cur = wd.crypt_level(float(s[0]["to"][0]))
			_descent.append(cur)
	return _descent.find(floor_n)


## Playing the main story in order, with each quest and those before it taken, every boss on the
## floors above where its objectives are has its door open.
func _story_order() -> void:
	var qs = main.qs
	var lk = main.fights.locks
	var boss_at := {}   # descent step -> boss
	for b in main.fights.arenas:
		boss_at[_step(int(main.fights.arenas[b]["level"]))] = b
	var n := 0
	for q in qs.list:
		if not qs.is_main(q):
			continue
		var fl := _floors(q)
		if fl.is_empty():
			continue
		n += 1
		main.quests = {}
		var chain := [q]
		for c in chain:   # grows as it goes
			for r in qs.needs(c):
				if not chain.has(qs.by_id[str(r)]):
					chain.append(qs.by_id[str(r)])
		for c in chain:
			main.quests[str(c["id"])] = {"s": "a" if c == q else "d", "p": []}
		for k in range(0, fl.max()):
			var b: String = boss_at.get(k, "")
			_ok(b == "" or lk.is_open(b), "%s needs %s's door, which it hasn't opened" % [q["id"], b])
	main.quests = {}
	_ok(n >= 20, "only %d main quests go into the crypt" % n)
	done += 1


func _gate_open(a: Dictionary) -> bool:
	var g: Array = a["gate"][a["gate"].size() / 2]
	var p: Vector3 = main.wd.ct(float(g[0]), float(g[1]))
	return main.wd.walkable(p.x, p.z, 0.3)


func _put(at: Array) -> void:
	var p: Vector3 = main.wd.ct(float(at[0]), float(at[1]))
	main.P.x = p.x
	main.P.z = p.z


func _run(secs: float) -> void:
	for i in int(secs / 0.05):
		main.P.hp = main.P.max_hp * 20.0
		main.combat.tick(0.05)


## Nick, Dec 25, got into Hollis's room without Edda's key: whoever walked right up to a sealed door counted as standing
## in its doorway, and it opened. Pressed against any sealed door, with no quests, the player stays outside.
func _pressed() -> void:
	var fi = main.fights
	var wd = main.wd
	var P = main.P
	for b in fi.arenas:
		var a: Dictionary = fi.arenas[b]
		main.quests = {}
		main.crypt._park(int(a["level"]))
		main.crypt.level = int(a["level"])
		for g in a["gate"]:
			_put([g[0], g[1] + 4])
			_run(0.1)
			_ok(not _gate_open(a), "%s's door should be sealed" % b)
			var edge: float = wd.ct(float(g[0]), float(g[1]) + 0.5).z
			P.z = edge + main.PLAYER_R + 0.01
			_run(0.1)
			_ok(not _gate_open(a), "%s's door opens to someone who leans on it at %s" % [b, str(g)])
		# whoever is in the room or its doorway is let out, and then it shuts behind them
		for at in [a["inside"], a["gate"][a["gate"].size() / 2]]:
			_put(at)
			_run(0.1)
			_ok(_gate_open(a) or main.crypt.last_door.arena.get("boss", "") == b, "%s's door shuts someone in at %s" % [b, str(at)])
		_put([a["inside"][0], a["gate"][0][1] + 4])
		_run(0.1)
		_ok(not _gate_open(a), "%s's door should shut again behind whoever walks out" % b)
	main.quests = {}
	done += 1


## Nick's example: no Vurn before The Restless Dead is handed in and The Bonecaller's Song taken.
func _vurn() -> void:
	var fi = main.fights
	var lk = fi.locks
	var qs = main.qs
	var b := "bonecaller"
	var a: Dictionary = fi.arenas[b]
	main.quests = {}
	main.crypt._park(int(a["level"]))
	main.crypt.level = int(a["level"])
	fi._wipe_t = 0.0
	var g: Array = a["gate"][a["gate"].size() / 2]
	_put([g[0], g[1] + 2])
	_run(0.5)
	_ok(not lk.is_open(b) and not _gate_open(a), "Vurn's door should be sealed with no quests")
	_ok(lk.veils.has(b), "a sealed door should show its veil")
	_ok(lk.need_text(b).contains("The Restless Dead") and lk.need_text(b).contains("The Bonecaller's Song"), "the door should say what to do: " + lk.need_text(b))
	_ok(lk.need_text(b).contains("Brother Aldous's blessing"), "the door should name the blessing: " + lk.need_text(b))
	# The Restless Dead under way is not enough; handed in, and the next one not taken, isn't either
	qs.accept("barrow_dead")
	_run(0.3)
	_ok(not _gate_open(a), "Vurn's door opened with only The Restless Dead under way")
	main.quests["barrow_dead"]["s"] = "d"
	_run(0.3)
	_ok(not _gate_open(a), "Vurn's door opened before The Bonecaller's Song was taken")
	_ok(not lk.need_text(b).contains("Hand in"), "with The Restless Dead in, the door should only ask for the next quest")
	qs.accept("barrow_song")
	_run(0.5)
	_ok(lk.is_open(b) and _gate_open(a), "taking The Bonecaller's Song should open Vurn's door")
	_ok(not lk.veils.has(b), "an open door should lose its veil")
	_put([a["inside"][0], a["inside"][1] - 1.0])
	_run(0.5)
	var m = null
	for x in main.combat.mobs:
		if x.mob_type == b and not x.ex.get("add", false):
			m = x
	_ok(m != null and fi.active.has(m), "the fight should start once the door is open")
	# abandoning seals it again, but not on someone standing inside
	if m != null and fi.active.has(m):
		fi.reset(m)
	qs.abandon("barrow_song")
	_run(0.5)
	_ok(not lk.is_open(b), "an abandoned quest should take the blessing with it")
	_ok(lk.veils.is_empty() and _gate_open(a), "nobody should be shut inside a sealed room")
	_put([g[0], g[1] + 3])
	_run(0.5)
	_ok(not _gate_open(a), "the door should seal behind them once they are out")
	# handed in for good keeps it open
	main.quests["barrow_song"] = {"s": "d", "p": []}
	_run(0.5)
	_ok(_gate_open(a), "a handed-in quest should keep the door open")
	main.quests = {}
	main.crypt.level = 0
	_run(0.2)
	done += 1


func _kinds() -> void:
	var qs = main.qs
	_ok(qs.is_main(qs.by_id["barrow_song"]) and qs.is_main(qs.by_id["vault_emberfall"]), "the crypt story should be main")
	_ok(not qs.is_main(qs.by_id["wren_carvings"]) and qs.is_main(qs.by_id["ember_cold"]) and not qs.is_main(qs.by_id["ember_links"]) and not qs.is_main(qs.by_id["haunch"]), "lighting the forge should be main; Wren, the rest of the forge and the fort's errands side quests")
	main.quests = {}
	for id in ["haunch", "barrow_dead", "mendroot", "wolves"]:
		qs.accept(id)
	var order: Array = qs.main_first(qs.active()).map(func(q): return str(q["id"]))
	_ok(order == ["barrow_dead", "wolves", "haunch", "mendroot"] or order == ["wolves", "barrow_dead", "haunch", "mendroot"], "main quests should come first: " + str(order))
	var hud = main.hud
	hud.refresh_quests()
	var texts: Array = hud.tracker.get_children().filter(func(c): return not c.is_queued_for_deletion() and c is Label).map(func(c): return c.text)
	_ok(texts.has("MAIN STORY") and texts.has("SIDE QUESTS") and texts.find("MAIN STORY") < texts.find("SIDE QUESTS"), "the tracker should have both headings, main first: " + str(texts))
	_ok(texts.any(func(t): return t.begins_with("\u25c6 The Restless Dead")) and texts.any(func(t): return t.begins_with("\u25c7 Meat for the Pot")), "the tracker should mark main and side quests: " + str(texts))
	var lines: Array = hud.journal._active()
	var groups: Array = lines.filter(func(e): return e.has("group")).map(func(e): return e["group"])
	_ok(groups == ["Main Story", "Side Quests"], "the journal should group main then side: " + str(groups))
	main.quests = {}
	hud.refresh_quests()
	done += 1
