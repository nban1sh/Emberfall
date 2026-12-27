extends SceneTree
## Crypt layout check: every floor can be walked from its stair to everything on it, creatures and
## braziers stand on open floor, each floor builds with its decor, and lighting a brazier with T works.
## Prints [crypt] lines; exit code 1 if something fails.
var main
var f := 0
var fails := 0
## Elisabeth, Dec 26: on these floors no more than four ordinary creatures live close enough to join one
## fight (enemies.json "link_range"). Packs of five to eight there killed most of those who died.
const SMALL_PACKS := [2, 7, 8, 9, 13]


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
		_embers()
		_light()
		_old_save()
		_doors_save()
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


## What hangs on a wall has open floor in front of it and rock right behind it, so that nobody is left
## hanging in the middle of a room that has been made wider.
func _on_walls(n: int) -> void:
	var wd = main.wd
	var hung: Array = wd.cr["corpses"].filter(func(d): return str(d.get("pose", "")) == "hang")
	hung += wd.cr["decor"].filter(func(d): return d.has("y"))
	for d in hung:
		if wd.crypt_level(int(d["at"][0])) != n:
			continue
		var a := deg_to_rad(float(d.get("rot", 0.0)))
		var out := Vector2(sin(a), cos(a))
		var at := Vector2(float(d["at"][0]), float(d["at"][1]))
		_ok(_open(_tile([at.x + out.x * 0.3, at.y + out.y * 0.3])), "floor %d: %s hangs inside rock" % [n, d["at"]])
		_ok(not _open(_tile([at.x - out.x * 0.6, at.y - out.y * 0.6])), "floor %d: %s hangs with no wall behind it" % [n, d["at"]])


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
	_on_walls(n)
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
	_furniture(n)
	if n in SMALL_PACKS:
		var homes: Array = main.crypt._homes(n)
		for h: Vector2 in homes:
			var pack: int = homes.filter(func(o): return h.distance_to(o) < main.combat.rf("link_range", 6)).size()
			_ok(pack <= 4, "floor %d: %d creatures live together at %s" % [n, pack, str(h)])
	var cb = main.crypt.cb
	var node: Node3D = cb.build_level(n)
	var lit := 0
	var arena: Dictionary = wd.cr["arenas"].filter(func(x): return int(x["level"]) == n)[0]
	_gate_only(li, arena)
	_doors_clear(n, node)
	var in_room := func(p: Vector3) -> bool:
		var tx: float = p.x / wd.C - wd.CT0
		var tz: float = p.z / wd.C - wd.CZ0
		return tx >= float(arena["x"]) and tx < float(arena["x"]) + float(arena["w"]) and tz >= float(arena["y"]) and tz < float(arena["y"]) + float(arena["h"])
	for b in cb.beacons:
		if int(b["level"]) == n:
			lit += 1
			_ok(near.call([b["pos"].x / wd.C - wd.CT0 - 0.5, b["pos"].z / wd.C - wd.CZ0 - 0.5]), "floor %d: a brazier can't be reached" % n)
			_ok(not in_room.call(b["pos"]), "floor %d: a brazier stands in the boss room" % n)
			_ok(wd.walkable(b["pos"].x, b["pos"].z, 0.3), "floor %d: a brazier stands in something" % n)
	# Nick, Dec 25: five braziers a floor, none in the boss room, which is lit by hung fire bowls, and the
	# first a good way from the stairs
	_ok(lit == 5, "floor %d has %d braziers, not five" % [n, lit])
	for b in cb.beacons:
		if int(b["level"]) == n:
			var from: Vector3 = wd.ct(float(li["start"][0]), float(li["start"][1]))
			var off := Vector2(b["pos"].x - from.x, b["pos"].z - from.z).length()
			_ok(off > 30.0, "floor %d: a brazier stands %d m from the stairs" % [n, roundi(off)])
	_ok(cb.lamps.filter(func(l): return int(l["level"]) == n and in_room.call(l["pos"])).size() > 0, "floor %d: no fire bowl lights the boss room" % n)
	var pieces := 0
	for m in node.find_children("*", "MultiMeshInstance3D", true, false):
		if (m as MultiMeshInstance3D).visibility_range_end > 0.0:
			pieces += (m as MultiMeshInstance3D).multimesh.instance_count
	_ok(pieces > 150, "floor %d has only %d pieces of decor" % [n, pieces])
	print("[crypt] floor %d: %d tiles, %d creatures, %d braziers, %d pieces of decor" % [n, seen.size(), mobs, lit, pieces])


## On the caves' floors tents, barrels, cages and boulders can't be walked through, and no creature lives inside one
## (art-src/goblin-floors/tidy_floors.py). The boss rooms and the safe camp are laid out by hand.
const FURNITURE := ["tent", "barrel", "crate", "sack_pile", "cage", "rock", "campfire", "pick_pile", "broken_wall"]


func _furniture(n: int) -> void:
	if not n in [7, 8, 9]:
		return
	var wd = main.wd
	var a: Dictionary = wd.cr["arenas"].filter(func(x): return int(x["level"]) == n)[0]
	var room := Rect2(float(a["x"]) - 1.0, float(a["y"]) - 1.0, float(a["w"]) + 2.0, float(a["h"]) + 5.0)
	for p in wd.cr["props"]:
		if int(p.get("level", 0)) != n or p.has("camp") or not FURNITURE.has(str(p["kind"])):
			continue
		var at := Vector2(float(p["at"][0]), float(p["at"][1]))
		if room.has_point(at):
			continue
		_ok(not _open(_tile(p["at"])), "floor %d: the %s at %s can be walked through" % [n, p["kind"], p["at"]])
		for t in wd.cr["spawns"]:
			for q in wd.cr["spawns"][t]:
				_ok(at.distance_to(Vector2(float(q[0]), float(q[1]))) >= 1.0, "floor %d: a %s lives inside the %s at %s" % [n, t, p["kind"], p["at"]])


## Nick, Dec 25: a passage had broken through Morcant's wall, past his gate. With the gate shut, no tile of a boss's
## room may be walked into from outside it.
func _gate_only(li: Dictionary, a: Dictionary) -> void:
	var wd = main.wd
	var r := Rect2i(int(a["x"]), int(a["y"]), int(a["w"]), int(a["h"]))
	var gate: Array = a["gate"].map(func(g): return _tile(g))
	var holes: Array = []
	for y in range(r.position.y - 1, r.end.y + 1):
		for x in range(r.position.x - 1, r.end.x + 1):
			var t := Vector2i(x, y)
			var corner := (x < r.position.x or x >= r.end.x) and (y < r.position.y or y >= r.end.y)
			if not r.has_point(t) and not corner and wd.crypt_floor(x, y) and not gate.has(t):
				holes.append(t)
	_ok(holes.is_empty(), "floor %d: the boss room is open beside its gate at %s" % [int(li["n"]), str(holes)])


## Elisabeth, Dec 27: sparks and glowing cracks begin on floor 9 and grow on every floor down to the last.
func _embers() -> void:
	var cb = main.crypt.cb
	var had := 0
	for n in range(1, main.wd.cr["level_info"].size() + 1):
		var many: int = cb.sparks(n)
		_ok(many == 0 if n < 9 else many > had, "floor %d has %d sparks in the air, after %d above it" % [n, many, had])
		had = many


## Nothing hangs in front of a stair or the way out (Nick, Dec 25: a chain in Morcant's stairwell).
func _doors_clear(n: int, node: Node3D) -> void:
	var cb = main.crypt.cb
	var names: Array = ["wall_irons_a", "wall_irons_b"]
	for h in cb.decor.HANG[cb.theme]:
		names.append(h[0])
	var hung: Array = names.map(func(k): return cb.decor.mesh(k, cb.theme))
	var at: Array = []
	for m in node.find_children("*", "MeshInstance3D", true, false):
		if hung.has(m.mesh):
			at.append(m.position)
	for m in node.find_children("*", "MultiMeshInstance3D", true, false):
		if hung.has(m.multimesh.mesh):
			for i in m.multimesh.instance_count:
				at.append(m.position + m.multimesh.get_instance_transform(i).origin)
	for d in cb._doors(cb.lx0, cb.lx1):
		for p in at:
			_ok((d[0] as Vector2).distance_to(Vector2(p.x, p.z)) > 3.0, "floor %d: something hangs in front of the stair at %s" % [n, str(d[0])])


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
		for q in cr.cb.beacons:
			if int(q["level"]) == 2 and not q["lit"]:
				b = q
	_ok(b != null and not b["lit"], "floor 2's braziers should start cold")
	_ok(cr.cb.beacons.filter(func(q): return int(q["level"]) == 2 and q["lit"]).is_empty(), "every brazier on floor 2 should start cold")
	# quests that ask for braziers start from nothing: none of them may be lit before the player comes
	for q in main.qs.list:
		for o in q["objectives"]:
			if str(o["kind"]) == "light":
				cr.deep_loaded = true
				_ok(main.qs._crypt_count(o) == 0, "%s: %d braziers count before any is lit" % [q["id"], main.qs._crypt_count(o)])
	_ok((b["ember"] as Node3D).visible and not (b["flame"] as Node3D).visible, "a cold brazier should show its embers")
	main.P.x = b["pos"].x + 9.0
	main.P.z = b["pos"].z
	cr.light_key()
	main.P.x = b["pos"].x + 1.5
	cr.light_key()
	_ok(b["lit"] and (b["light"] as OmniLight3D).visible, "T beside a brazier should light it")
	cr.deep["spotted"] = []
	cr._spot_braziers()
	_ok(cr.deep["spotted"].has(str(b["id"])) and cr.deep["spotted"].size() < 5, "only the braziers near the player go on the maps (%d)" % cr.deep["spotted"].size())
	_ok(not (b["ember"] as Node3D).visible, "a lit brazier should hide its embers")
	_ok(not main.wb.crypt_lights.has((b["ember"] as Node3D).get_child(-1)), "an ember glow shouldn't be in crypt_lights")
	_moved()
	_ok(not cr.deep.has("torch_n") and not cr.deep.has("torches"), "planted torches should be gone")


## A deep save from before the braziers moved (Dec 24): each brazier lit there that is gone now lights
## the nearest cold one on the same floor, and nothing is counted twice.
func _moved() -> void:
	var cr = main.crypt
	var ids: Array = cr.brazier_ids(1)
	var keep: Array = cr.deep["lit"].duplicate()
	var first: Array = main.wd.cr["braziers"].filter(func(bp): return main.wd.crypt_level(float(bp[0])) == 1)[0]
	# a gone brazier half a tile from the first one, another far off in a corner of floor 1, and junk
	var near_id: String = cr.cb.brazier_id(float(first[0]) + 1.0, float(first[1]) + 0.5)
	cr.deep["lit"] = [ids[1], near_id, "b1_1", "junk"]
	cr._moved_braziers()
	_ok(cr.deep["lit"].has(ids[0]) and cr.deep["lit"].has(ids[1]), "a gone brazier should light the nearest cold one on its floor (%s)" % str(cr.deep["lit"]))
	_ok(cr.deep["lit"].all(func(id): return main.wd.crypt_level(float(str(id).trim_prefix("b").get_slice("_", 0)) * 0.5) == 1), "and stay on its floor")
	_ok(cr.deep["lit"].size() == 3 and cr.cold_braziers(1) == 2, "each gone one lights one, once (%d cold)" % cr.cold_braziers(1))
	_ok(is_equal_approx(cr.boss_mult(1), 1.0 + 0.3 * 2.0), "two cold braziers make the boss 60%% stronger (%.2f)" % cr.boss_mult(1))
	# a save from when floors had ten: the same share stays lit, rounded up, on each floor by itself
	var two: Array = cr.brazier_ids(2)
	var at: float = main.wd.cr["level_info"][0]["x"]
	for had in [[1, 1], [4, 2], [5, 3], [9, 5]]:
		cr.deep["lit"] = range(int(had[0])).map(func(i): return cr.cb.brazier_id(at + 10.0 + i * 6.0, 50.0)) + [two[3]]
		cr._fewer_braziers(10)
		_ok(cr.cold_braziers(1) == 5 - int(had[1]) and cr.cold_braziers(2) == 4 and cr.deep["lit"].size() == int(had[1]) + 1,
			"%d of ten lit should leave %d of five lit (%s)" % [had[0], had[1], str(cr.deep["lit"])])
	cr.deep["lit"] = [ids[0], ids[1]]
	cr._fewer_braziers(5)
	_ok(cr.deep["lit"].size() == 2, "a save from floors of five keeps what it lit")
	cr.deep["lit"] = keep


## Map 7 only moved the ground before the bosses' doors: whoever stood where there is rock now wakes at the floor's
## stair, anyone else where they were.
func _doors_save() -> void:
	var wd = main.wd
	for q in [[223, 29, 3, true], [239, 20, 3, false], [325, 20, 4, true], [220, 57, 3, false]]:
		main._save()
		var sv: Dictionary = main._read_save()
		var at: Vector3 = wd.ct(float(q[0]), float(q[1]))
		sv["map"] = 6
		sv["x"] = at.x
		sv["z"] = at.z
		var fa := FileAccess.open(main.SAVE_PATH, FileAccess.WRITE)
		fa.store_string(JSON.stringify(sv))
		fa.close()
		main.continue_game()
		var start: Array = wd.cr["level_info"][q[2] - 1]["start"]
		var want: Vector3 = wd.ct(float(start[0]), float(start[1])) if q[3] else at
		_ok(Vector2(main.P.x - want.x, main.P.z - want.z).length() < 2.0, "a map 6 save at %s woke at %.0f, %.0f" % [str(q), main.P.x, main.P.z])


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
