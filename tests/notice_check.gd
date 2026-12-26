extends SceneTree
## On-screen event lines (hud.event, scripts/notice.gd): they show, take turns, reach the log, and do
## not sit on the banner or the unit frames. Prints [notice] lines; exit code 1 if something fails.
## With a display, "-- shots=<folder>" also saves a picture.
var main
var hud
var fails := 0
var shots := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
	root.size = Vector2i(1920, 1080)
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	print("[notice] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	await _frames(5)
	hud = main.hud
	hud.sel_class = "warrior"
	main.start_new("Tester", "#d5a074", "#2a1d14")
	await _frames(5)
	hud.close_panels()
	var n = hud.notices
	n.waiting.clear()
	n.secs = 0.0
	n.set_process(false)

	var first := "Behind you, on the stair, something else takes a step."
	var second := "Something whispers behind the wall."
	hud.event(first)
	hud.event(first)
	hud.event(second)
	_ok(n.waiting.size() == 2, "the same line is not queued twice")
	_ok(hud.chat_log.get_parsed_text().contains(second), "the line is in the log too")
	n._process(0.5)
	_ok(n.text == first and n.modulate.a > 0.99, "the first line is on screen")
	hud.event(first)
	_ok(n.waiting.size() == 1, "the line on screen is not queued again")
	var t := 0.5
	while n.text == first and t < 20.0:
		n._process(0.1)
		t += 0.1
	_ok(n.text == second and t > 3.0, "the next one follows after %.1f s" % t)
	for i in 30:
		n._process(0.5)
	_ok(n.modulate.a == 0.0 and n.waiting.is_empty(), "then the screen is clear")
	for i in 8:
		hud.event("Line %d" % i)
	_ok(n.waiting.size() == n.MAX_WAITING and n.waiting.back() == "Line 7", "a flood keeps the newest")

	n.waiting.clear()
	hud.banner("The curse wakes", "Kill its guards to open the chest")
	hud.event("The chains draw tight, and something answers. The guards will not rest until you or they are dead.")
	n._process(0.5)
	await _frames(3)
	var r: Rect2 = n.get_global_rect()
	_ok(not r.intersects(hud.banner_label.get_global_rect()), "clear of the banner " + str(r))
	_ok(not r.intersects(hud.tf_box.get_global_rect()) and r.end.y < root.get_visible_rect().size.y * 0.45, "clear of the frames and the middle")

	# coming to a floor: the banner has a third line, for the omen
	n.waiting.clear()
	n.secs = 0.0
	hud.banner("The Broken Stair", "The Broken Deep, level 7 of 15\nOmen: The Listening Dark")
	hud.event("The masonry ends in broken rock. These caves were never dug by men, and something has been digging in them since.")
	n._process(0.5)
	await _frames(3)
	r = n.get_global_rect()
	_ok(not r.intersects(hud.banner_label.get_global_rect()), "clear of a banner of three lines " + str(r))
	_ok(r.end.y < root.get_visible_rect().size.y * 0.45, "and still above the middle")
	if shots != "":
		root.disable_3d = false
		await _frames(4)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join("notice.png"))
	hud.banner_label.modulate.a = 0.0
	n.secs = 0.0
	hud.event("Something whispers behind the wall.")
	n._process(0.5)
	_ok(n.offset_top == n.home.x, "with the banner gone the next line is back in its place")
	print("[notice] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
