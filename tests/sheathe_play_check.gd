extends SceneTree
## Weapons put away in the real game (main.gd _sheathe): away in Fort Aldmere from the start, in the hand in the
## very next frame when a swing or spell starts there, away again once it is quiet, still away after changing
## gear, and in the hand outside the walls and in the crypt. Prints [sheathe] lines; exit code 1 if something
## fails. "-- shots=<folder>" (needs a display) saves pictures.
var main
var fails := 0
var shots := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
	root.size = Vector2i(1280, 720)
	root.disable_3d = shots == ""
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	print("[sheathe] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


func _wait(s: float) -> void:
	var t := 0.0
	while t < s:
		await process_frame
		t += main.get_process_delta_time()


func _away() -> bool:
	var s = main.P.m.get("sheathe")
	return s != null and s.away


func _go(tx: float, ty: float) -> void:
	var p: Vector3 = main.wd.tw(tx, ty)
	main.P.x = p.x
	main.P.z = p.z


func _shot(nm: String) -> void:
	if shots != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(nm + ".png"))


func _run() -> void:
	await _wait(0.1)
	main.hud.sel_class = "warrior"
	main.start_new("Tester", "#d5a074", "#2a1d14")
	await _wait(0.2)
	main.hud.close_panels()
	_ok(main._music_place() == "fort" and _away(), "a new character starts in the fort with weapons away")
	await _wait(1.0)
	await _shot("fort")
	main.P.atk_t = main.combat.SWING_ANIM
	main.P.combat_t = main.combat.now
	await process_frame
	await process_frame
	_ok(not _away(), "a swing in the fort has the sword in hand at once")
	_ok(str(main.P.m["roles"].get("idle", "")) != "bow_unarmed_idle_01", "and the class's own moves are back")
	await _shot("swing")
	main.P.combat_t = -99.0
	await _wait(2.5)
	_ok(_away(), "quiet again, they are put away")
	main.refresh_gear_look()
	await process_frame
	await process_frame
	_ok(_away(), "changing gear leaves them away")
	_go(main.wd.F1 + 12.0, (main.wd.G0 + main.wd.G1) / 2.0)
	await _wait(1.0)
	_ok(main._music_place() == "woods" and not _away(), "outside the walls they are in hand")
	var sp: Array = main.wd.d["spawn"]
	_go(float(sp[0]), float(sp[1]))
	await _wait(2.5)
	_ok(_away(), "back in the fort they are put away")
	print("[sheathe] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
