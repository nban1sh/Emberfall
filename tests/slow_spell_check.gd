extends SceneTree
## The F10 report's list of slow spells (speed_test.gd), and floors made ahead leaving the graphics card's own
## preparation its place among the worker threads.
##   godot --headless --path . --script res://tests/slow_spell_check.gd
var bad := 0


func _initialize() -> void:
	_run()


func _say(ok: bool, what: String) -> void:
	print("[slow] ", "ok   " if ok else "FAIL ", what)
	if not ok:
		bad += 1


func _run() -> void:
	var g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	for i in 3:
		await process_frame
	g.start_new("T", "#d5a074", "#2a1d14")
	var st = g.speed_test
	st.set_process(false)
	st.spells.clear()
	st._spell = {}
	st._note_second(60.0, 5.0, 3, false)
	_say(st.spells.is_empty() and str(st._spell_lines()[0]).ends_with("none"), "a fast second is not noted")
	st._note_second(15.0, 30.0, 4, true)
	st._note_second(11.0, 20.0, 2, false)
	st._note_second(40.0, 9.0, 0, false)
	st._note_second(18.0, 9.0, 0, false)
	_say(st.spells.size() == 2, "two slow spells with a fast second between")
	_say(st.spells[0]["secs"] == 2 and is_equal_approx(st.spells[0]["fps"], 11.0) and st.spells[0]["materials"] == 6 and st.spells[0]["floors"] == 1, "the first adds up: " + str(st._spell_lines()[1]))
	for i in 20:
		st._note_second(10.0, 9.0, 0, false)
		st._note_second(50.0, 9.0, 0, false)
	_say(st.spells.size() == st.SPELLS_KEPT, "only the latest are kept")
	# hold a floor in the making, then ask for a low priority task, as the engine does for new materials
	while g.crypt.cb.prebuild_busy():
		await process_frame
	g.crypt.cb.CryptCave.hurry_by(1)          # floors made ahead stand aside, so this one waits
	g.crypt.cb.prebuild(9)
	var done := [false]
	var low := WorkerThreadPool.add_task(func(): done[0] = true)
	var until := Time.get_ticks_msec() + 3000
	while not WorkerThreadPool.is_task_completed(low) and Time.get_ticks_msec() < until:
		await process_frame
	_say(done[0] and g.crypt.cb.prebuild_busy(), "new materials are made ready while a floor is in the making")
	g.crypt.cb.CryptCave.hurry_by(-1)
	WorkerThreadPool.wait_for_task_completion(low)
	while g.crypt.cb.prebuild_busy():
		await process_frame
	print("[slow] ", "PASS" if bad == 0 else "FAIL")
	quit(0 if bad == 0 else 1)
