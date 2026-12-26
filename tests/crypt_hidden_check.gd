extends SceneTree
## Checks that the rock which hides things in the crypt (crypt_cave.gd _core) stays inside the walls that are
## drawn, on every floor, so nothing in view is ever left out. Also when the fort's walls may hide things.
##   godot --headless --path . --script res://tests/crypt_hidden_check.gd
const CryptCave = preload("res://scripts/crypt_cave.gd")
const REACH := 0.15        # metres a wall's face must keep from it
var bad := 0


func _initialize() -> void:
	_run()


func _ok(good: bool, what: String) -> void:
	print("[hidden] %s %s" % ["ok  " if good else "FAIL", what])
	bad += int(not good)


func _run() -> void:
	var game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	var cb = game.wb.crypt_build
	var infos: Array = game.wd.cr["level_info"]
	var found: Array = []
	found.resize(infos.size())
	cb.prebuild_busy()
	var task := WorkerThreadPool.add_group_task(func(k: int):
		var li: Dictionary = infos[k]
		var x0 := int(li["x"])
		found[k] = cb._rough_compute(x0, x0 + int(li["w"]), str(li["theme"]), CryptCave.new())
		, infos.size(), 3)
	while not WorkerThreadPool.is_group_task_completed(task):
		await process_frame
	WorkerThreadPool.wait_for_group_task_completion(task)
	for k in infos.size():
		_floor(game, k + 1, found[k])
	_fort(game)
	print("[hidden] %s" % ("PASS" if bad == 0 else "%d FAILED" % bad))
	quit(int(bad > 0))


func _fort(game) -> void:
	var fort = game.wb.fort
	var sp: Array = game.wd.d["spawn"]
	var square: Vector3 = game.wd.tw(float(sp[0]), float(sp[1])) + Vector3(0, 3, 0)
	_ok(fort._core_v.size() > 40 and fort.hides(square, 240.0), "the fort's walls hide what is behind them")
	_ok(not fort.hides(square + Vector3(300, 0, 0), 240.0), "but not far away")
	_ok(not fort.hides(square + Vector3(80, 0, 0), 175.0), "nor where the camera's sight ends before the fort does")
	var ground: Array = game.world_root.get_node("Terrain").find_children("*", "GeometryInstance3D", true, false)
	_ok(ground.any(func(n): return n.ignore_occlusion_culling), "far ground is always drawn")
	for h in game.wd.d["fort"]["houses"]:
		var at: Vector3 = game.wd.tw(float(h["x"]), float(h["y"]))
		_ok(not fort.hides(Vector3(at.x, game.wd.FORT_LEVEL + 2.0, at.z), 240.0), "nor from inside the house at %s, %s" % [h["x"], h["y"]])


func _floor(game, n: int, pieces: Array) -> void:
	var core: Dictionary = pieces.filter(func(p): return p["kind"] == "core")[0]
	var map: PackedByteArray = core["map"]
	var wide: int = core["wide"]
	var at: Vector2 = core["at"]
	var cell := func(p: Vector2) -> bool:
		var c := ((p - at) / CryptCave.R).floor()
		var q := int(c.y) * wide + int(c.x)
		return c.x >= 0 and c.x < wide and q >= 0 and q < map.size() and map[q] == 1
	var inside := 0
	var looked := 0
	for p in pieces:
		if not str(p["kind"]) in ["wall", "hidden_wall"]:
			continue
		for s in p["mesh"].get_surface_count():
			for v: Vector3 in p["mesh"].surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				looked += 1
				for d in [Vector2(REACH, 0), Vector2(-REACH, 0), Vector2(0, REACH), Vector2(0, -REACH)]:
					if cell.call(Vector2(v.x, v.z) + d):
						inside += 1
						break
	var li: Dictionary = game.wd.cr["level_info"][n - 1]
	var walk := 0
	for y in game.wd.CH:
		for x in range(int(li["x"]), int(li["x"]) + int(li["w"])):
			var c: Vector3 = game.wd.ct(x, y)
			if game.wd.crypt_floor(x, y) and cell.call(Vector2(c.x, c.z)):
				walk += 1
	_ok(looked > 1000 and inside == 0 and walk == 0 and map.count(1) > 500, "floor %d: %d of %d wall points and %d walkable tiles too near the hidden rock (%d cells, %d sheets)" % [n, inside, looked, walk, map.count(1), core["index"].size() / 6])
