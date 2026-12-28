extends SceneTree
## The opening a new character sees: it plays to its end by itself, any key ends it, and either way the
## player, the camera, the hour, the names and the screen are as the game left them and nothing was saved on the way.
##   godot --headless --path . --script res://tests/opening_check.gd
## Prints [opening] lines; exit code 1 if something fails.
const Opening := preload("res://scripts/opening.gd")
const RidePose := preload("res://scripts/ride_pose.gd")
var main
var f := 0
var fails := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[opening] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 10:
		main.set_process(false)
		_run()
	return false


func _state() -> Array:
	var P = main.P
	var hidden := 0
	for e in main.ents:
		if e.m.get("root") != null:
			hidden += e.m["root"].find_children("*", "GeometryInstance3D", true, false).filter(func(n): return n.layers == 0).size()
	return [hidden, main.cam.cull_mask, main.find_children("*", "OmniLight3D", false, false).filter(func(n): return not n.is_queued_for_deletion()).size(), P.x, P.z, P.y, P.face, main.time_of_day, main.cam.fov, main.hud.visible, main.combat.ring.layers, P.label.layers if P.label != null else 0,
		P.m["root"].visible, P.m["gait"].active, P.m["root"].find_children("*", "Skeleton3D", true, false)[0].get_children().filter(func(n): return n is RidePose).size()]


func _run() -> void:
	for how in ["to the end", "black", "ride", "flight", "dusk", "gate"]:
		main.start_new("Opening Tester", "#d5a074", "#2a1d14", how == "ride")
		main.crypt.set_process(false)
		var before := _state()
		var saved: Dictionary = main._read_slot(main.slot)
		Opening.play(main)
		_ok(main.movie != null and not main.hud.visible, "%s: it plays" % how)
		var seen := {}
		var ready := 0
		var guard := 0
		while main.movie != null and guard < 1200:
			guard += 1
			main._process(0.05)
			if main.movie == null:
				break
			seen[main.movie.part] = true
			ready = main.movie.ready_n
			if main.movie.part == how and main.movie.t > 1.0:
				main._save()
				var e := InputEventKey.new()
				e.keycode = KEY_SPACE
				e.pressed = true
				main.movie._input(e)
		_ok(main.movie == null, "%s: it ends" % how)
		if how == "to the end":
			_ok(ready == Opening.READY_VIEWS.size(), "every view was made ready behind the words: %d" % ready)
			_ok(seen.size() == 5, "every part plays: %s" % [seen.keys()])
			_ok(guard > 700 and guard < 900, "about 40 seconds: %.1f" % (guard * 0.05))
		var after := _state()
		for i in before.size():
			_ok(absf(float(before[i]) - float(after[i])) < 0.005, "%s: put back, number %d: %s, was %s" % [how, i, after[i], before[i]])
		_ok(JSON.stringify(main._read_slot(main.slot)) == JSON.stringify(saved), "%s: nothing saved on the way" % how)
		await process_frame
		await process_frame
		_ok(main.find_child("Opening", false, false) == null, "%s: nothing left behind" % how)
		main.delete_slot(main.slot)
	print("[opening] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
