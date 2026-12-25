extends SceneTree
## Travelling by waystone to a floor that isn't worked out yet: the bar follows the real work, it doesn't
## queue behind another floor, and floors with a waystone the player knows are made ahead of time.
## Prints [wait] lines; exit code 1 if something fails.
var main
var fails := 0


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
	print("[wait] ", "ok " if cond else "FAIL ", msg)


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	_run()


func _run() -> void:
	for i in 3:
		await process_frame
	main.start_new("Wait", "#d5a074", "#2a1d14")
	main.god_mode = true
	var cb = main.wb.crypt_build
	var crypt = main.crypt
	var start: Array = main.wd.cr["level_info"][0]["start"]
	main.teleport(main.wd.ct(float(start[0]), float(start[1])), 0.0)
	while not cb.prebuild_busy():   # floor 2 is being made ahead
		await process_frame
	var way := ""
	for w in cb.waystones:
		if int(w["level"]) == 4:
			way = str(w["id"])
	var t := Time.get_ticks_msec()
	crypt.set_out(way)
	_ok(cb._jobs.has(4) and cb._jobs.has(2), "floor 4 is worked on beside floor 2, not after it")
	var bar: Array = []
	while crypt.going != "" and Time.get_ticks_msec() - t < 60000:
		await process_frame
		if crypt.going != "":
			bar.append(crypt.going_k)
	t = Time.get_ticks_msec() - t
	await process_frame
	await process_frame
	_ok(crypt.level == 4, "the player stands on floor 4 after %d ms" % t)
	var back := 0
	for i in range(1, bar.size()):
		if bar[i] < bar[i - 1]:
			back += 1
	_ok(back == 0 and bar[-1] == 1.0, "the bar only goes up, and is full when the player leaves")
	var half: float = bar[bar.size() / 2]
	_ok(half > 0.25 and half < 0.8, "the bar is %d%% full halfway through the wait" % roundi(half * 100.0))
	crypt.deep["attuned"] = []
	for w in cb.waystones:
		if int(w["level"]) == 7:
			crypt.deep["attuned"].append(str(w["id"]))
	var until := Time.get_ticks_msec() + 60000
	while not cb.ready(7) and Time.get_ticks_msec() < until:
		await process_frame
	_ok(cb.ready(7), "floor 7, whose waystone the player knows, is made ahead of time")
	while cb.prebuild_busy():
		await process_frame
	print("[wait] ", "ALL OK" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
