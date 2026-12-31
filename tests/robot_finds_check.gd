extends SceneTree
## Bugs the robot player (tests/playthrough.gd) found, so that they stay fixed. Prints [finds] lines; exit
## code 1 if something fails.
var main
var fails := 0


func _initialize() -> void:
	for path in ["user://emberfall_slot_1.json", "user://emberfall_slot_1.json.bak", "user://emberfall_deep_1.json"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	_run()


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
	print("[finds] ", "ok " if cond else "FAIL ", msg)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## Quits to the title and loads the character again.
func _again() -> void:
	var old = main
	main.quit_to_title()
	while current_scene == null or current_scene == old:
		await process_frame
	main = current_scene
	await _frames(3)
	main.select_slot(1)
	main.continue_game()
	await _frames(15)
	main.combat.spawn_rest()
	main.god_mode = true


func _to_floor(n: int) -> void:
	main.wb.crypt_build.build_level(n)
	var st: Array = main.wd.cr["level_info"][n - 1]["start"]
	main.teleport(main.wd.ct(float(st[0]), float(st[1])), 0.0)
	await _frames(10)


func _run() -> void:
	await _frames(5)
	main.use_slot(1)
	main.start_new("Robot", "#d5a074", "#2a1d14")
	await _frames(30)
	main.combat.spawn_rest()
	main.god_mode = true

	# chests being filled is nobody's death
	_ok(main.items.shelf.slain == 0, "a new character has slain nothing for Hilde's shelf (%d)" % main.items.shelf.slain)
	main.party.advs[0].in_party = true
	var worn := str(main.party.gear.worn)
	for i in 3:
		await _again()
	_ok(main.items.shelf.slain == 0, "nor after loading three times (%d)" % main.items.shelf.slain)

	# a trip outlives loading twice, with nothing but a reading in between
	await _to_floor(1)
	var m = main.combat.mobs.filter(func(x): return not x.dead and main.crypt.fallen.key_of(x) != "")[0]
	m.tag = "p"
	main.combat.kill(m)
	await _frames(10)
	var omen: String = main.omens.id()
	var dead: int = main.omens.trip["dead"].size()
	_ok(dead == 1 and omen != "", "one dead on a trip with an omen")
	await _again()
	_ok(main.omens.trip["dead"].size() == dead and main.omens.id() == omen, "loaded once, the trip goes on")
	main.crypt.mark("robot")   # anything that writes the crypt's save by itself: a brazier, a reading, a waystone
	await _again()
	_ok(main.omens.trip["dead"].size() == dead and main.omens.id() == omen, "loaded twice, it still does")
	print("[finds] ", "all good" if fails == 0 else "%d FAILED" % fails)
	quit(mini(fails, 1))
