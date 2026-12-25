extends SceneTree
## Lectern check: every journal in the crypt stands on a lectern with its back to the rock, the
## reader's side open, nothing else crowding it, and data/barrow.json's "at" where it really stands.
## Prints [lectern] lines; exit code 1 if something fails.
var main
var f := 0
var fails := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[lectern] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		var cb = main.crypt.cb
		var cr: Dictionary = main.wd.cr
		for li in cr["level_info"]:
			cb.build_level(int(li["n"]))
		var found := 0
		for l in cb.lore:
			if l["kind"] != "journal":
				continue
			found += 1
			var id: String = l["id"]
			var h: Node3D = l["node"]
			var at := Vector2(h.position.x, h.position.z)
			_ok(h.get_meta("behind", 99.0) <= 1.6, "%s stands %.2f m out from the rock" % [id, h.get_meta("behind", 99.0)])
			_ok(h.get_meta("ahead", 0.0) >= 2.5, "%s has only %.2f m of floor in front" % [id, h.get_meta("ahead", 0.0)])
			for d0 in cr["lore"]:
				if d0["id"] == id:
					var p: Vector3 = main.wd.ct(float(d0["at"][0]), float(d0["at"][1]))
					var off := at.distance_to(Vector2(p.x, p.z))
					_ok(off <= 0.9, "%s: barrow.json's \"at\" is %.2f m from where it stands" % [id, off])
			for list in ["chests", "braziers", "stairs", "waystones", "traps", "props", "corpses"]:
				for d in cr.get(list, []):
					var t: Array = d["at"] if d is Dictionary else d
					var q: Vector3 = main.wd.ct(float(t[0]), float(t[1]))
					_ok(at.distance_to(Vector2(q.x, q.z)) >= 1.2, "%s is crowded by one of the %s" % [id, list])
		_ok(found >= 8, "only %d lecterns" % found)
		print("[lectern] ", "PASS (%d lecterns)" % found if fails == 0 else "%d FAILED" % fails)
		quit(1 if fails > 0 else 0)
	return false
