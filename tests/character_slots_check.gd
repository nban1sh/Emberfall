extends SceneTree
## Character slots and test characters: the save from before slots moves into a slot with its crypt
## save, each slot keeps its own character, a test character's F keys work (and nobody else's),
## and deleting a slot removes only that character. Prints [slots] lines; exit code 1 if something fails.
## Run with --fixed-fps 30. With a window (not --headless) it also saves pictures of the screens to
## user://slot_shots/.
var main
var f := 0
var fails := 0
var shots := "user://slot_shots"


func _initialize() -> void:
	# start from no characters at all, then leave a save the old way, as the game did before slots
	for n in range(1, 7):
		for path in ["user://emberfall_slot_%d.json" % n, "user://emberfall_slot_%d.json.bak" % n, "user://emberfall_deep_%d.json" % n]:
			_rm(path)
	for path in ["user://emberfall_save.json.bak", "user://emberfall_deep.json", "user://emberfall_imported.json"]:
		_rm(path)
	_write("user://emberfall_save.json", {"name": "Oldtimer", "lv": 7, "xp": 10, "class": "warrior", "map": 4,
		"skin": "#d5a074", "hair": "#2a1d14", "items": {"bags": [], "equip": {}, "money": 4321}})
	# the save before it holds another character, made before Oldtimer replaced it
	_write("user://emberfall_save.json.bak", {"name": "Barrett", "lv": 9, "class": "arcanist", "map": 4,
		"skin": "#d5a074", "hair": "#6b3e1e"})
	_write("user://emberfall_deep.json", {"name": "Oldtimer", "map": 4, "seals": [], "attuned": ["barrow"], "read": ["heart"]})
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(shots))
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _rm(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _write(path: String, d: Dictionary) -> void:
	var fa := FileAccess.open(path, FileAccess.WRITE)
	fa.store_string(JSON.stringify(d))
	fa.close()


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[slots] FAIL ", msg)
	else:
		print("[slots] ok ", msg)


func _shot(nm: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for _i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join(nm + ".png"))


func _process(_d: float) -> bool:
	f += 1
	if f == 10:
		_run()
	return false


func _run() -> void:
	var hud = main.hud
	# the old save is now character 1, with its crypt save beside it, and the .bak's character is 2
	_ok(FileAccess.file_exists("user://emberfall_save.json"), "the old save file stays for the old game")
	_ok(FileAccess.file_exists(main.slot_path(1)), "the old save is slot 1")
	_ok(FileAccess.file_exists(main.deep_path(1)), "the old crypt save is slot 1's")
	var list: Array = main.slot_list()
	_ok(str(list[0].get("name", "")) == "Oldtimer" and int(list[0].get("lv", 0)) == 5, "slot 1 shows Oldtimer, level 7 on the old curve, so 5 now")
	_ok(str(list[1].get("name", "")) == "Barrett" and str(list[1].get("class", "")) == "Arcanist", "slot 2 shows Barrett from the save before")
	_ok(not FileAccess.file_exists(main.deep_path(2)), "Barrett doesn't get Oldtimer's crypt save")
	main._move_old_save()
	_ok(main.slot_list().filter(func(c): return not c.is_empty()).size() == 2, "a second start copies nobody twice")
	main.delete_slot(2)
	main._move_old_save()
	_ok(main.slot_list()[1].is_empty(), "a deleted character doesn't come back from the old save")
	_ok(hud.title_screen.visible and not hud.select_box.visible, "the game opens on the title screen")
	hud.title_screen.play()
	_ok(hud.select_box.visible and not hud.title_screen.visible and not hud.title_box.visible, "Play opens the character list")
	_ok(main.crypt.DEEP_SAVE == main.deep_path(1), "the crypt saves into slot 1")

	# a new test character goes in the next free slot
	hud._new_character(main.free_slot())
	_ok(hud.title_box.visible and hud.cont_btn.visible, "New Character opens creation with a way back")
	hud._toggle_test()
	hud.name_edit.text = "Testy"
	await _shot("2-create-test-on")
	hud._on_start()
	_ok(main.movie != null, "a character just made sees the opening")
	main.movie.finish()
	_ok(main.slot == 2 and main.SAVE_PATH == main.slot_path(2), "the new character goes in the free slot 2")
	_ok(main.test_mode, "the new character is a test character")
	_ok(FileAccess.file_exists(main.deep_path(1)), "making a character leaves the other one's crypt save alone")

	# the test keys
	var lv: int = main.P.lv
	main._test_key(KEY_F1)
	_ok(main.P.lv == lv + 1, "F1 gives a level (%d to %d)" % [lv, main.P.lv])
	var money: int = main.items.money
	main._test_key(KEY_F2)
	_ok(main.items.money == money + 10000, "F2 gives 100 gold")
	main._test_key(KEY_F4)
	var hp: float = main.P.hp
	var mob = main.combat.mobs[0]
	mob.dead = false
	main.combat.deal(mob, main.P, 500.0)
	_ok(main.god_mode and main.P.hp == hp, "F4 stops damage")
	main._test_key(KEY_F4)
	main._test_key(KEY_F3)
	_ok(main.crypt.panel != null and main.crypt.panel.visible, "F3 opens travel")
	_ok(main.crypt.deep["attuned"].size() == main.crypt.cb.waystones.size() or main.crypt.deep["attuned"].size() > 1, "F3 attunes the waystones")
	await _shot("4-test-travel")
	main.crypt.panel.visible = false
	main._save()
	list = main.slot_list()
	_ok(bool(list[1].get("test", false)) and int(list[1].get("lv", 0)) == lv + 1, "slot 2 is saved as a test character")

	# back on the list, then into the old character
	hud.show_select()
	await _shot("1-select")
	main.select_slot(1)
	main.continue_game()
	_ok(main.P.name == "Oldtimer" and main.P.lv == 5 and main.items.money == 4321, "slot 1 loads Oldtimer as left")
	_ok(not main.test_mode and not main.god_mode, "Oldtimer is not a test character")
	_ok(main.crypt.deep["read"].has("heart"), "Oldtimer keeps what was read in the crypt")
	var before: int = main.items.money
	main._unhandled_input(_key(KEY_F2))
	_ok(main.items.money == before, "F2 does nothing for an ordinary character")

	# slot 2 again keeps its own progress
	main.select_slot(2)
	main.continue_game()
	_ok(main.P.name == "Testy" and main.P.lv == lv + 1 and main.test_mode, "slot 2 loads Testy as left")

	# deleting slot 2 leaves slot 1
	main.delete_slot(2)
	list = main.slot_list()
	_ok(list[1].is_empty() and not list[0].is_empty(), "deleting slot 2 leaves only slot 1")
	_ok(not FileAccess.file_exists(main.deep_path(2)), "deleting slot 2 removes its crypt save")

	# a Reckoning Cleric's plate stays on while they stand by the list, and on entering the world
	var plate := ""
	for id in main.items.defs:
		var it: Dictionary = main.items.defs[id]
		if str(it.get("slot", "")) == "chest" and str(it.get("weight", "")) == "heavy" and not it.has("classes"):
			plate = str(id)
			break
	_write(main.slot_path(3), {"name": "Brother Oswin", "lv": 20, "class": "cleric", "map": 4,
		"talents": {"picks": [], "spec": "reckoning", "powers": {}, "slain": []},
		"items": {"bags": [], "equip": {"chest": plate}, "money": 0, "pairs": true}})
	main.started = false
	main.select_slot(3)
	_ok(plate != "" and str(main.items.equip.get("chest", "")) == plate, "a Reckoning Cleric stands by the list in their plate")
	main.continue_game()
	_ok(str(main.items.equip.get("chest", "")) == plate, "a Reckoning Cleric enters the world in their plate")
	main.delete_slot(3)
	print("[slots] done, %d failed" % fails)
	quit(1 if fails > 0 else 0)


func _key(code: int) -> InputEventKey:
	var k := InputEventKey.new()
	k.keycode = code
	k.pressed = true
	return k
