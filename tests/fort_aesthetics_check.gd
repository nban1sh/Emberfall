extends SceneTree

var game: Node
var failed := false


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	if game.wd == null:
		push_error("[fort] The game world did not initialize.")
		quit(1)
		return
	_check_fort_layout()
	if not failed:
		print("[fort] NPC, stable, smithy, well, and bench checks passed")
	quit(1 if failed else 0)


func _check_fort_layout() -> void:
	var well_tile: Array = game.wd.d["courtyard"]["well"]
	var well: Vector3 = game.wd.tw(float(well_tile[0]), float(well_tile[1]))
	_check(not game.wd.walkable(well.x, well.z, 0.25), "The well ring has no collision.")
	_check(game.wd.walkable(well.x + 2.0, well.z, 0.25), "The well still has a tile-sized invisible wall.")

	# Benches block where they are drawn, not by whole tiles.
	for extra in game.wd.d["courtyard"]["extras"]:
		if str(extra[0]).contains("public_bench") and int(extra[5]) == 1:
			_check(game.wd.is_soft(int(round(float(extra[1]))), int(round(float(extra[2])))), "A bench tile was not softened for fitted collision.")
	_check_places()

	var smithy: Dictionary = _building("smithy")
	var door: Dictionary = game.wd.door_of(smithy)
	_check(game.wd.walkable(float(door["x"]) - 0.8, float(door["z"]), 0.25), "The smithy entrance approach is blocked.")

	var inn: Dictionary = game.wd.d["fort"]["houses"].filter(func(h): return bool(h.get("stables", false)))[0]
	var gate_x: float = (float(inn["x"]) + 0.5) * game.wd.C - int(inn["nw"]) * game.wd.C / 2.0 - 10.0 + 4.7
	var gate_z: float = (float(inn["y"]) + 0.5) * game.wd.C + 4.7
	_check(game.wd.walkable(gate_x, gate_z, 0.25), "The stable yard's gate is blocked.")
	var stable_horse := game.world_root.find_child("StableHorse_1", true, false) as Node3D
	_check(stable_horse != null, "The stables have no visible horse.")
	if stable_horse != null:
		var ground_y: float = game.wd.floor_y(stable_horse.global_position.x, stable_horse.global_position.z)
		_check(absf(stable_horse.global_position.y - ground_y) < 0.25, "A stable horse is floating above or buried in the floor.")

	for npc_name in ["Hob", "Pip"]:
		var carrier = _npc(npc_name)
		_check(carrier != null and carrier.m["root"].find_child("CarriedCargo", true, false) != null, npc_name + " has no visible cargo.")

	var hilde = _npc("Hilde Tanner")
	_check(hilde != null and hilde.m.get("set") == "arms_folded", "The blacksmith is still using a combat pose.")
	_check(hilde != null and not hilde.m["root"].has_meta("weapon_node"), "The blacksmith is still carrying a combat weapon.")

	for npc_name in ["Private Rusk", "Private Aldo", "Piers"]:
		var seated = _npc(npc_name)
		if seated == null:
			_check(false, npc_name + " is missing.")
			continue
		var player = game.new_ent()
		player.x = seated.x + 2.0
		player.z = seated.z
		game.P = player
		game._update_ent(seated, 0.2)
		_check(is_equal_approx(seated.face, seated.home_face), npc_name + " turned away from the seated pose.")


## Everyone in the fort can be walked up to from where a new game starts, the old ward stands above the
## square with level ground under the keep and the Ember Forge's plot, and nobody who saved inside the
## fort's earlier, smaller walls wakes up shut in.
func _check_places() -> void:
	var wd = game.wd
	var sp: Vector3 = wd.tw(float(wd.d["spawn"][0]), float(wd.d["spawn"][1]))
	var seen := _flood(sp)
	for e in game.ents:
		if e.kind == "npc" and _in_fort(e.x, e.z):
			_check(_near_seen(seen, e.x, e.z, 2.5), "%s can't be reached at tile %.1f,%.1f." % [e.name, e.x / wd.C - 0.5, e.z / wd.C - 0.5])
			if not e.patrol and not e.m.get("set", "").begins_with("sit"):
				_check(wd.walkable(e.x, e.z, 0.2), "%s stands inside something." % e.name)
	var plot := [1e9, -1e9]
	for y in range(103, 110):
		for x in range(128, 135):
			var h: float = wd.tw(x, y).y
			plot = [minf(plot[0], h), maxf(plot[1], h)]
			if x >= 129 and x <= 133 and y >= 104 and y <= 108:
				_check(wd.walkable(wd.tw(x, y).x, wd.tw(x, y).z, 0.35) or wd.obs.is_empty() or _forge_built(), "The Ember Forge's plot isn't clear at %d,%d." % [x, y])
	_check(plot[1] - plot[0] < 0.1, "The Ember Forge's plot isn't level (%.2f m)." % (plot[1] - plot[0]))
	_check(wd.tw(120, 112).y - wd.tw(118, 126).y > 1.2, "The old ward doesn't stand above the square.")
	var shut := 0
	for y in range(99, 137):
		for x in range(96, 153):
			for o in [Vector2(0.3, 0.3), Vector2(0.8, 0.8)]:
				var fs: Vector2 = wd.free_spot((x + o.x) * wd.C, (y + o.y) * wd.C, 0.35)
				# (the gap behind the keep's kitchen barrels has always been shut: nobody can have saved there)
				# (nor the inn's stables, whose half doors and rails are jumped, not walked: fort_walk_check.gd jumps them,
				#  nor the barracks' bunks, behind a row of knee-high chests)
				if not _near_seen(seen, fs.x, fs.y, 0.6) and not _walks_out(seen, fs) and not str(wd.interior_at(fs.x, fs.y).get("kind", "")) in ["keep", "barracks"] and not _stables(game.wd).grow(0.4).has_point(fs):
					shut += 1
					print("[fort] shut in: tile %.1f,%.1f goes to %.1f,%.1f" % [x + o.x - 0.5, y + o.y - 0.5, fs.x / wd.C - 0.5, fs.y / wd.C - 0.5])
	_check(shut == 0, "%d places a save could be in are shut in." % shut)
	var rp: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/classes.json"))["release_point"]
	var r: Vector3 = wd.tw(float(rp[0]), float(rp[1]))
	_check(wd.walkable(r.x, r.z, 0.35) and _near_seen(seen, r.x, r.z, 0.6), "The chapel's release point is blocked.")


## The inn's stables and their yard, on the ground (stables.gd).
func _stables(wd) -> Rect2:
	var inn: Dictionary = wd.d["fort"]["houses"].filter(func(h): return bool(h.get("stables", false)))[0]
	var mid: Vector2 = (Vector2(float(inn["x"]), float(inn["y"])) + Vector2(0.5, 0.5)) * wd.C
	return Rect2(mid.x - int(inn["nw"]) * wd.C / 2.0 - 10.0, mid.y - 3.0, 10.0, 7.7)


func _forge_built() -> bool:
	return ResourceLoader.exists("res://scripts/ember_forge.gd")


func _in_fort(x: float, z: float) -> bool:
	var wd = game.wd
	return wd.poly_dist(Vector2(x, z) / wd.C - Vector2(0.5, 0.5), wd.fort_yard) < 3.0


const RES := 0.25


## Every spot the player's body can walk to from p without going far outside the fort.
func _flood(p: Vector3) -> Dictionary:
	var start := Vector2i(int(p.x / RES), int(p.z / RES))
	var seen := {start: true}
	var q: Array[Vector2i] = [start]
	var at := 0
	while at < q.size():
		var c := q[at]
		at += 1
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + o
			if seen.has(n) or not game.wd.walkable((n.x + 0.5) * RES, (n.y + 0.5) * RES, 0.35):
				continue
			if n.x * RES < 180 or n.x * RES > 316 or n.y * RES < 190 or n.y * RES > 286:
				continue
			seen[n] = true
			q.append(n)
	return seen


## The flood's steps are a quarter of a metre, so it can miss a gap that a walker gets through, such as
## the one between the inn's bench and the stable yard's rail. Before a spot is called shut in, walk out
## of it in finer steps until the flooded ground is met.
func _walks_out(seen: Dictionary, from: Vector2) -> bool:
	const FINE := 0.05
	var start := Vector2i((from / FINE).floor())
	var got := {start: true}
	var q: Array[Vector2i] = [start]
	var at := 0
	while at < q.size() and q.size() < 12000:   # about 30 square metres: more than any pocket
		var c := q[at]
		at += 1
		var here: Vector2 = (Vector2(c) + Vector2(0.5, 0.5)) * FINE
		if seen.has(Vector2i((here / RES).floor())):
			return true
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + o
			var p: Vector2 = (Vector2(n) + Vector2(0.5, 0.5)) * FINE
			if not got.has(n) and game.wd.walkable(p.x, p.y, 0.35):
				got[n] = true
				q.append(n)
	return false


func _near_seen(seen: Dictionary, x: float, z: float, r: float) -> bool:
	var k := int(ceil(r / RES))
	var c := Vector2i(int(x / RES), int(z / RES))
	for j in range(-k, k + 1):
		for i in range(-k, k + 1):
			if seen.has(c + Vector2i(i, j)) and Vector2(i, j).length() * RES <= r:
				return true
	return false


func _building(kind: String) -> Dictionary:
	for building in game.wd.d["buildings"]:
		if str(building["kind"]) == kind:
			return building
	return {}


func _npc(npc_name: String):
	for entity in game.ents:
		if entity.kind == "npc" and entity.name == npc_name:
			return entity
	return null


func _check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error("[fort] " + message)
