extends SceneTree
## "Quit to Title" keeps the world standing instead of building it again (main.gd leave_to_title). Plays a
## character, disturbs the world in the ways play does, quits, and checks that the next character finds it
## as new, twice over and then once more after deleting a character. Prints [quit] lines; exit code 1 if
## something fails.
var main
var fails := 0
var fresh := {}
var times: Array = []


func _initialize() -> void:
	for n in range(1, 7):
		for path in ["user://emberfall_slot_%d.json" % n, "user://emberfall_slot_%d.json.bak" % n, "user://emberfall_deep_%d.json" % n]:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	_run()


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
	print("[quit] ", "ok " if cond else "FAIL ", msg)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## What the world is made of, to compare before and after.
func _look() -> Dictionary:
	var cb = main.wb.crypt_build
	return {"map": hash(main.wd.map), "crypt map": hash(main.wd.cmap), "crypt data": hash(main.wd.cr), "zone data": hash(main.wd.d),
		"obstacles": main.wd.obs.size(), "scenery": main._scenery.size(),
		"scenery nodes": main._scenery.keys().reduce(func(a, n): return a + n.find_children("*", "", true, false).size(), 0),
		"flames": main.wb.flames.size(), "torches": main.wb.torch_lights.size(), "crypt lamps": main.wb.crypt_lights.size(),
		"flags": main.wb.flags.size(), "crypt floors": cb.levels.size(),
		"floor 1 nodes": cb.levels[1].find_children("*", "", true, false).size(),
		"urns": cb.urns.size(), "chests": cb.chests.size(), "braziers": cb.beacons.size(), "traps": cb.traps.size(), "stairs": cb.stairs.size(),
		"creatures": main.combat.mobs.size(), "villagers": main.ents.filter(func(e): return e.kind != "mob").size(),
		"forge": main.forge.shown <= 0, "insides shown": main.wb.fort.insides.filter(func(i): return i["node"].visible).size(),
		"lamps with shadows": (main.wb.torch_lights + main.wb.crypt_lights).filter(func(l): return l.shadow_enabled).size()}


func _compare(when: String) -> void:
	_ok(main.combat.mobs.size() < fresh["creatures"], when + ", the creatures arrive bit by bit")
	main.combat.spawn_rest()
	var now := _look()
	for k in fresh:
		if now[k] != fresh[k]:
			_ok(false, "%s, %s: %s, was %s" % [when, k, now[k], fresh[k]])
	_ok(now == fresh, when + ", the world is as it was built")
	var hud = main.hud
	_ok(not main.started and main.P == null, when + ", the title screen shows")


## Play for a while in ways that change the world.
func _play(nm: String) -> void:
	main.start_new(nm, "#d5a074", "#2a1d14")
	await _frames(20)
	main.god_mode = true
	main.forge.shown = 3
	main.forge.light.visible = true
	var li: Array = main.wd.cr["level_info"]
	for n in [1, 2]:
		var at: Vector3 = main.wd.ct(float(li[n - 1]["start"][0]), float(li[n - 1]["start"][1]))
		main.teleport(at, 0.0)
		await _frames(45)
	_ok(main.crypt.level == 2, nm + " is on crypt floor 2")
	var s: Dictionary = main.wd.secrets[0]
	main.wd.open_secret(s)
	main.crypt._break_urn(main.wb.crypt_build.urns[0])
	main.combat.kill(main.combat.mobs[0])
	for b in main.wb.crypt_build.beacons:
		if int(b["level"]) == 2:
			main.crypt._light_beacon(b)
	await _frames(20)
	_ok(_look() != fresh, nm + " has changed the world")


func _leave(how: Callable) -> void:
	var old = main
	var t := Time.get_ticks_msec()
	how.call()
	while current_scene == null or current_scene == old:
		await process_frame
	main = current_scene
	await _frames(3)
	times.append(Time.get_ticks_msec() - t)


func _run() -> void:
	await _frames(5)
	fresh = _look()
	var scenery: Array = main._scenery.keys()
	await _play("First")
	await _leave(func(): main.quit_to_title())
	_compare("after quitting once")
	_ok(main._scenery.keys() == scenery, "it is the same world, not a new one")
	_ok(main.slot_list().filter(func(x): return not x.is_empty()).size() == 1, "the character is on the list")
	await _leave(func(): main.quit_to_title())   # and straight on, with most creatures still to come
	main.continue_game()
	_ok(main.combat.mobs.size() == fresh["creatures"], "every creature is there when play starts")
	await _frames(20)
	_ok(main.started and main.P.name == "First" and main.crypt.level == 2, "the character goes on where they were, floor 2")
	await _leave(func(): main.quit_to_title())
	_compare("after quitting twice")
	var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	main.use_slot(main.free_slot())
	await _play("Second")
	await _leave(func(): main.delete_character())
	_compare("after deleting a character")
	var more := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) - nodes
	_ok(absi(more) < 300, "no nodes are left over (%+d)" % more)
	print("[quit] each way back took ", times, " ms")
	print("[quit] ", "ALL OK" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
