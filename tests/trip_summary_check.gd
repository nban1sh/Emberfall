extends SceneTree
## The card that sums up a crypt trip (scripts/trip_summary.gd): what it counts, when it shows, and that
## it stays away in a fight. Prints [trip] lines; exit code 1 if something fails. It writes and removes slot 6.
##   godot --headless --path . --script res://tests/trip_summary_check.gd
## "-- shots=<folder>" (needs a display) also saves a picture of the card.
const SLOT := 6
var main
var cb
var su
var fails := 0
var shots := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
	root.size = Vector2i(1600, 900)
	root.disable_3d = not "world" in OS.get_cmdline_user_args()   # "world": with the woods behind it, slow
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	fails += 0 if cond else 1
	print("[trip] ", "ok   " if cond else "FAIL ", msg)


## The player at the start of a floor, or by the crypt's door outside (0).
func _go(fl: int) -> void:
	var o: Array = main.wd.cr["entrance"]["outside_tile"]
	var p: Vector3 = main.wd.tw(float(o[0]), float(o[1]))
	if fl > 0:
		var s: Array = main.wd.cr["level_info"][fl - 1]["start"]
		p = main.wd.ct(float(s[0]), float(s[1]))
	main.P.x = p.x
	main.P.z = p.z
	main.crypt._process(0.05)


func _wait(secs: float) -> void:
	for i in ceili(secs / 0.1):
		main.crypt._process(0.1)


func _on(fl: int) -> Array:
	return main.crypt.all_mobs().filter(func(m): return not m.dead and main.crypt.fallen.key_of(m) != "" and main.wd.crypt_level(m.hx / main.wd.C - main.wd.CT0) == fl)


func _kill(m) -> void:
	m.tag = "p"
	cb.kill(m)


func _shown() -> bool:
	return su.box != null and su.box.visible


func _peace() -> void:
	cb._fought = -100.0


func _run() -> void:
	for i in 5:
		await process_frame
	main.hud.sel_class = "warrior"
	main.slot = SLOT
	main.delete_slot(SLOT)
	main.start_new("Tester", "#d5a074", "#2a1d14")
	for i in 3:
		await process_frame
	main.hud.close_panels()
	main.set_process(false)
	main.crypt.set_process(false)
	cb = main.combat
	su = main.omens.summary

	# a look inside and out again is no trip to speak of
	_go(1)
	_go(0)
	_wait(1.0)
	_ok(not _shown(), "nothing done, no card")
	main.items._pop(main.items.defs.keys().filter(func(id): return main.items.defs[id].has("slot"))[0], 1)
	_ok(su._tally()["best"].is_empty(), "what is found outside doesn't count")

	# floor 1 emptied, a few killed on floor 2, and two finds
	_go(1)
	var foes := _on(1)
	for m in foes:
		_kill(m)
	_go(2)
	var some := _on(2).filter(func(m): return not cb.ed["types"][m.mob_type].get("boss", false)).slice(0, 3)
	for m in some:
		_kill(m)
	var gear: Array = main.items.defs.keys().filter(func(id): return main.items.defs[id].has("slot"))
	var of := func(r: String): return gear.filter(func(id): return str(main.items.defs[id].get("rarity", "")) == r)[0]
	main.items._pop(of.call("rare"), 1)
	main.items._pop(of.call("uncommon"), 1)
	main.items._pop(main.items.potion_id(), 1)
	_ok(str(su._tally()["best"]["id"]) == of.call("rare"), "the rarest gear is the best find")
	var want := [["Floors visited", "2"], ["Floors cleared", "1"], ["Bosses beaten", "1"], ["Creatures slain", str(foes.size() + 3)]]
	_ok(su.lines() == want, "the count: %s" % [su.lines()])

	# out in the middle of a fight
	cb._fought = cb.now
	_go(0)
	_wait(2.0)
	_ok(not _shown(), "no card while fighting")
	_peace()
	_wait(1.0)
	_ok(_shown(), "it shows once the fight is over")
	cb._fought = cb.now
	_wait(0.1)
	_ok(not _shown(), "and goes the moment another starts")
	_peace()
	main.hud.toggle_panel("bags")
	_wait(0.1)
	_ok(not _shown(), "it keeps out of the way of a window")
	main.hud.close_panels()
	_wait(0.1)
	_ok(_shown() and not paused, "back again, and the game never stops")
	for i in 2:
		await process_frame
		_wait(0.1)
	_ok(su.box.size.y < 330.0, "it is no taller than its lines (%d)" % su.box.size.y)
	if shots != "":
		for c in [main.hud.notices, main.hud.banner_label, main.hud.loot_feed]:
			c.visible = false
		if not root.disable_3d:
			main.yaw = PI
			for i in 5:
				main._process(0.05)
			su.left_s = su.STAY / 2.0
			_peace()
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join("trip_summary.png"))
	_wait(su.STAY)
	_ok(not _shown(), "it goes away by itself")

	# back within the trip's grace is the same trip
	main.omens.away = 0.0
	_go(2)
	_go(0)
	_wait(0.5)
	_ok(not _shown(), "in and out with nothing new shows nothing")
	main.omens.away = 0.0
	_go(2)
	_kill(_on(2)[0])
	main.crypt.fallen.flush()

	# quitting and loading keeps the count
	var before: Array = su.lines()
	main.crypt._load_deep()
	_ok(su.lines() == before, "loading keeps the count")
	_go(1)
	_ok(su.lines() == before, "and a floor seen before the save isn't counted twice")
	_go(0)
	_wait(0.5)
	_ok(_shown(), "one more kill, and the card comes again")
	_go(1)
	_ok(not _shown(), "going back in takes it away")

	# a new trip starts from nothing
	_go(0)
	_wait(25.0)
	_go(1)
	_ok(int(su._tally()["slain"]) == 0 and su._tally()["best"].is_empty(), "a new trip counts from nothing")

	# a save from before this card
	var old: Dictionary = main.omens.trip.duplicate(true)
	old.erase("tally")
	main.omens.from_save(old)
	main.omens.floor_n = 1
	_ok(su.lines()[0][1] == "0", "a trip from an older save loads")
	main.delete_slot(main.slot)
	print("[trip] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
