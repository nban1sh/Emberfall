extends SceneTree
## Crypt layout check: every floor can be walked from its stair to everything on it, creatures and
## braziers stand on open floor, each floor builds with its decor, and lighting a brazier with T works.
## Prints [crypt] lines; exit code 1 if something fails.
var main
var f := 0
var fails := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[crypt] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		for li in main.wd.cr["level_info"]:
			_floor(li)
		_light()
		_old_save()
		print("[crypt] ", "PASS" if fails == 0 else "%d FAILED" % fails)
		quit(1 if fails > 0 else 0)
	return false


func _tile(at: Array) -> Vector2i:
	return Vector2i(roundi(float(at[0])), roundi(float(at[1])))


func _open(t: Vector2i) -> bool:
	var wd = main.wd
	return wd.crypt_floor(t.x, t.y) and not wd.cmap[t.y * wd.CW + t.x] in [wd.RO, wd.WL]


## Every tile that can be walked to from a floor's stair.
func _reach(li: Dictionary) -> Dictionary:
	var seen := {}
	var todo: Array = [_tile(li["start"])]
	seen[todo[0]] = true
	while not todo.is_empty():
		var t: Vector2i = todo.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if _open(t + d) and not seen.has(t + d):
				seen[t + d] = true
				todo.append(t + d)
	return seen


func _floor(li: Dictionary) -> void:
	var wd = main.wd
	var n := int(li["n"])
	_ok(_open(_tile(li["start"])), "floor %d starts inside rock" % n)
	# hidden rooms: shut off until opened, and then they add themselves and nothing else
	var shut := _reach(li)
	var extra := 0
	var rooms := 0
	for s in wd.secrets:
		if int(s["level"]) == n:
			rooms += 1
			for t in wd.secret_tiles(s):
				_ok(not shut.has(t) and wd.crypt_level(t.x) == n, "floor %d: %s isn't shut off" % [n, s["id"]])
			extra += wd.secret_tiles(s).size()
			wd.open_secret(s)
	_ok(rooms == 2, "floor %d has %d hidden rooms" % [n, rooms])
	var seen := _reach(li)
	_ok(seen.size() == shut.size() + extra, "floor %d: hidden rooms opened %d tiles, not %d" % [n, seen.size() - shut.size(), extra])
	for s in wd.secrets:
		wd.open_secret(s, false)
	var on := func(at: Array) -> bool: return wd.crypt_level(float(at[0])) == n
	var near := func(at: Array) -> bool:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if seen.has(_tile(at) + Vector2i(dx, dy)):
					return true
		return false
	for k in ["stairs", "chests", "waystones", "lore"]:
		for d in wd.cr[k]:
			if on.call(d["at"]):
				_ok(near.call(d["at"]), "floor %d: %s at %s can't be reached" % [n, k, str(d["at"])])
	for s in wd.cr["stairs"]:
		if on.call(s["to"]):
			_ok(seen.has(_tile(s["to"])), "floor %d: stair %s arrives in rock" % [n, s["id"]])
	var mobs := 0
	for t in wd.cr["spawns"]:
		for p in wd.cr["spawns"][t]:
			if on.call(p):
				mobs += 1
				var q: Vector3 = wd.ct(float(p[0]), float(p[1]))
				_ok(near.call(p) and wd.walkable(q.x, q.z, 0.3), "floor %d: a %s at %s is stuck" % [n, t, str(p)])
	var cb = main.crypt.cb
	var node: Node3D = cb.build_level(n)
	var lit := 0
	for b in cb.beacons:
		if int(b["level"]) == n:
			lit += 1
			_ok(near.call([b["pos"].x / wd.C - wd.CT0 - 0.5, b["pos"].z / wd.C - wd.CZ0 - 0.5]), "floor %d: a brazier can't be reached" % n)
	_ok(lit > 0, "floor %d has no braziers" % n)
	var pieces := 0
	for m in node.find_children("*", "MultiMeshInstance3D", true, false):
		if (m as MultiMeshInstance3D).visibility_range_end > 0.0:
			pieces += (m as MultiMeshInstance3D).multimesh.instance_count
	_ok(pieces > 150, "floor %d has only %d pieces of decor" % [n, pieces])
	print("[crypt] floor %d: %d tiles, %d creatures, %d braziers, %d pieces of decor" % [n, seen.size(), mobs, lit, pieces])


func _light() -> void:
	var cr = main.crypt
	cr.level = 2
	var b = null
	for q in cr.cb.beacons:
		if int(q["level"]) == 2 and not q["lit"]:
			b = q
			break
	if b == null:
		cr._beacons()
		for q in cr.cb.beacons:   # not the ones in the boss room, which start lit
			if int(q["level"]) == 2 and not q["lit"]:
				b = q
	_ok(b != null and not b["lit"], "floor 2's braziers should start cold")
	main.P.x = b["pos"].x + 9.0
	main.P.z = b["pos"].z
	cr.light_key()
	main.P.x = b["pos"].x + 1.5
	cr.light_key()
	_ok(b["lit"] and (b["light"] as OmniLight3D).visible, "T beside a brazier should light it")
	_ok(not cr.deep.has("torch_n") and not cr.deep.has("torches"), "planted torches should be gone")


## A character saved in the crypt before the floors were enlarged wakes at the start of the same floor.
func _old_save() -> void:
	var wd = main.wd
	for old in [[1, 420.0], [2, 660.0]]:
		main._save()
		var sv: Dictionary = main._read_save()
		sv["map"] = old[0]
		sv["x"] = float(old[1]) + (76.0 * 4.0 + 27.0) * wd.C
		sv["z"] = (wd.CZ0 + 40.0) * wd.C
		var fa := FileAccess.open(main.SAVE_PATH, FileAccess.WRITE)
		fa.store_string(JSON.stringify(sv))
		fa.close()
		main.continue_game()
		_ok(wd.crypt_level(main.P.x / wd.C - wd.CT0) == 5 and wd.walkable(main.P.x, main.P.z, 0.4), "a floor 5 save from map %d woke on floor %d" % [old[0], wd.crypt_level(main.P.x / wd.C - wd.CT0)])
