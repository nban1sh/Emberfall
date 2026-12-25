extends SceneTree
## The doorways between the crypt's floors (loads the game scene):
##   godot --headless --path . --script res://tests/crypt_stairs_check.gd
## Checks that every stair has solid rock to run into, that the cave's walls and floor are left out behind each arch
## and nowhere beside it, and that a stair's seal and its open way are never shown together. Exit 0 = pass.

const DEEP := 4.6        # metres the stairs reach into the rock (build_doors.py)
var fails := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	var game: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for i in 3:
		await process_frame
	game.start_new("Test", game.p_skin, game.p_hair)
	var wd = game.wd
	var cb = game.wb.crypt_build
	var infos: Array = wd.cr["level_info"]
	for n in range(1, infos.size() + 1):
		var x0 := int(infos[n - 1]["x"])
		for d in cb._doors(x0, x0 + int(infos[n - 1]["w"])):
			for deep: float in [0.5, 2.0, 3.5, DEEP]:
				for side: float in [-1.6, 0.0, 1.6]:
					var p: Vector2 = d[0] + d[1] * deep + Vector2(d[1].y, d[1].x) * side
					var t := Vector2i(roundi(p.x / wd.C - wd.CT0 - 0.5), 0)
					var c: Vector3 = wd.ct(t.x, 0)
					t += Vector2i(roundi((p.x - c.x) / wd.C), roundi((p.y - c.z) / wd.C))
					_expect(not wd.crypt_floor(t.x, t.y), "floor %d: the stair at %s runs into a room at tile %s" % [n, d[0], t])
	for n in [1, 4, 7, 10, 13]:           # one of each look
		cb.build_level(n)
		var x0 := int(infos[n - 1]["x"])
		var solid: Array = []
		for m in cb._rough_compute(x0, x0 + int(infos[n - 1]["w"]), str(infos[n - 1]["theme"])):
			if m["kind"] in ["wall", "floor"]:
				solid.append((m["mesh"] as Mesh).generate_triangle_mesh())
		for d in cb._doors(x0, x0 + int(infos[n - 1]["w"])):
			var into := Vector3(d[1].x, 0, d[1].y)
			var side := Vector3(d[1].y, 0, d[1].x)
			var at := Vector3(d[0].x, cb.y0, d[0].y)
			for s: float in [-1.15, 0.0, 1.15]:
				for h: float in [0.2, 1.2, 2.4]:
					var a := at + side * s + Vector3.UP * h
					_expect(not _hit(solid, a - into * 1.5, a + into * 4.0), "floor %d: rock in the doorway, %.1f m off its middle, %.1f m up" % [n, s, h])
				var b := at + side * s + into * 2.0
				_expect(not _hit(solid, b + Vector3.UP, b + Vector3.DOWN), "floor %d: the floor covers the stair" % n)
			for s: float in [-2.2, 2.2]:
				var a := at + side * s + Vector3.UP * 1.2
				_expect(_hit(solid, a - into * 1.5, a + into * 3.0), "floor %d: a hole in the wall beside the arch" % n)
	var barred := 0
	for s in cb.stairs:
		if s["seal"] == null:
			continue
		barred += 1
		for open in [false, true]:
			game.crypt.level = int(s["level"])
			game.crypt.deep["seals"] = [s["sealed_by"]] if open else []
			game.crypt._stairs()
			_expect((s["seal"] as Node3D).visible != open, "%s: the seal is wrong when open = %s" % [s["id"], open])
			if s["open"] != null:
				_expect((s["open"] as Node3D).visible == open, "%s: the way shows wrongly when open = %s" % [s["id"], open])
	_expect(barred == 5, "%d sealed stairs were built on five floors" % barred)
	print("[stairs] %s" % ("all good" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)


func _hit(solid: Array, a: Vector3, b: Vector3) -> bool:
	return solid.any(func(m): return not (m as TriangleMesh).intersect_segment(a, b).is_empty() or not (m as TriangleMesh).intersect_segment(b, a).is_empty())


func _expect(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL: " + what)
