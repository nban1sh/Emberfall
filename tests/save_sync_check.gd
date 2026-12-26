extends SceneTree
## Syncing saves (save_sync.gd) between two pretend computers that share a folder, and the window for it on the
## title screen. Prints [sync] lines; exit code 1 if something fails. With a window (xvfb-run) it also saves
## pictures of the window to user://sync_shots/.
const SaveSync = preload("res://scripts/save_sync.gd")
var top := OS.get_temp_dir().path_join("emberfall_sync_check_%d" % OS.get_process_id())   # outside user://, which is refused
var cloud := top.path_join("cloud drive/Spiele Ü")   # a space and a letter outside English, as on real computers
var fails := 0
var tick := 0


func _initialize() -> void:
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	print("[sync] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


func _wipe(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for d in DirAccess.get_directories_at(dir):
		_wipe(dir.path_join(d))
	var da := DirAccess.open(dir)
	if da != null:
		da.include_hidden = true
		for f in da.get_files():
			da.remove(f)
		DirAccess.remove_absolute(dir)


## A computer, just started: its state is read from its files again.
func _pc(nm: String, notes := 5) -> SaveSync:
	var home := top.path_join(nm)
	DirAccess.make_dir_recursive_absolute(home)
	var s := SaveSync.new()
	s.setup(home, 6, 8, notes)
	s.computer = nm
	return s


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _play(pc: SaveSync, n: int, who: String, lv: int) -> void:
	tick += 1
	_write(pc._save_path(n), JSON.stringify({"name": who, "class": "cleric", "lv": lv, "xp": 0.1 + tick, "power_scale": 1, "map": 8, "skin": "#d5a074", "hair": "#2a1d14"}))
	_write(pc._deep_path(n), JSON.stringify({"name": who, "seals": [lv], "map": 5}))


func _lv(pc: SaveSync, n: int) -> int:
	return int(pc.local(n).get("lv", -1))


func _files() -> Array:
	var at := cloud.path_join(SaveSync.FOLDER)
	return Array(DirAccess.get_files_at(at)) if DirAccess.dir_exists_absolute(at) else []


func _run() -> void:
	_wipe(top)
	DirAccess.make_dir_recursive_absolute(cloud)
	var a := _pc("mac")
	var b := _pc("windows")
	_play(a, 1, "Aldric", 5)
	a.run()
	_ok(_files().is_empty() and not a.on(), "nothing happens before a folder is picked")
	_ok(a.choose(ProjectSettings.globalize_path("res://").path_join("saves")) != "", "the game's own folder is refused")
	_ok(a.choose(cloud) == "" and b.choose(cloud.path_join(SaveSync.FOLDER)) == "" and a.folder == b.folder, "picking the folder or the one inside it is the same")

	# there and back
	a.run()
	_ok(_files().size() == 1, "one file for a character")
	_play(b, 1, "Brenna", 3)
	b.run()
	_ok(_lv(b, 1) == 3 and _lv(b, 2) == 5 and b.questions.is_empty(), "Aldric goes in the free slot 2, Brenna stays in slot 1")
	_ok(b.local(2)["save"] == a.local(1)["save"] and b.local(2)["deep"] == a.local(1)["deep"], "both saves arrive exactly as they were")
	_play(b, 2, "Aldric", 6)
	b.send(2)
	a = _pc("mac")
	a.run()
	_ok(_lv(a, 1) == 6 and a.questions.is_empty() and a.changed, "played there, up to date here without a question")
	_ok(_lv(a, 2) == 3, "Brenna came along")
	_ok(DirAccess.get_directories_at(top.path_join("mac").path_join(SaveSync.BACKUPS)).size() == 1, "the save before it is in the backups")
	a.run()
	_ok(not a.changed and a.said.is_empty(), "looking again changes nothing")

	# a wrong clock doesn't matter, only what grew out of what
	_play(a, 1, "Aldric", 7)
	a.send(1)
	b = _pc("windows")
	b._shared = {}
	b.run()
	_ok(_lv(b, 2) == 7, "and back again")

	# both played
	for what in ["take", "keep", "both"]:
		var lv := _lv(a, 1)
		_play(a, 1, "Aldric", lv + 1)
		a.send(1)
		_play(b, 2, "Aldric", lv + 2)
		b.send(2)
		_ok(_lv(b, 2) == lv + 2 and b.questions.is_empty(), "both played (%s): leaving the game replaces nothing" % what)
		b.run()
		_ok(b.questions.size() == 1 and b.questions[0]["kind"] == "split" and _lv(b, 2) == lv + 2, "  it asks")
		_ok(b.answer(b.questions[0], what) == "" and b.questions.is_empty(), "  the answer settles it")
		a.run()
		_ok(a.questions.is_empty(), "  the other computer has nothing to ask")
		match what:
			"take": _ok(_lv(a, 1) == lv + 1 and _lv(b, 2) == lv + 1, "  both have the folder's")
			"keep": _ok(_lv(a, 1) == lv + 2 and _lv(b, 2) == lv + 2, "  both have the one kept")
			"both": _ok(_lv(a, 1) == lv + 1 and _lv(a, 3) == lv + 2 and _lv(b, 2) == lv + 2 and _lv(b, 3) == lv + 1, "  both computers have both")

	# a cloud drive that kept two copies because both were offline
	b.run()
	var dir := a.folder
	var one := ""
	for f in _files():
		if f.contains(a.links[2]["uid"]):
			one = dir.path_join(f)
	var before := FileAccess.get_file_as_string(one)
	_play(b, 1, "Brenna", 9)
	b.send(1)
	var theirs := FileAccess.get_file_as_string(one)
	_write(one, before)
	_play(a, 2, "Brenna", 8)
	a.send(2)
	_write(one.get_basename() + " 2.json", theirs)
	a.run()
	_ok(a.questions.size() == 1 and int(a.questions[0]["there"]["lv"]) == 9, "a second copy made by the cloud drive is found and asked about")
	a.answer(a.questions[0], "take")
	b.run()
	_ok(_lv(a, 2) == 9 and _lv(b, 1) == 9 and a.questions.is_empty() and b.questions.is_empty(), "settled on both")

	# half-arrived, still online only, damaged
	var whole := FileAccess.get_file_as_string(one)
	_play(a, 2, "Brenna", 10)
	_write(one, whole.left(whole.length() / 2))
	a.run()
	_ok(FileAccess.get_file_as_string(one).length() == whole.length() / 2 and _lv(a, 2) == 10 and a.said.size() == 1, "a half-arrived copy is left alone")
	DirAccess.rename_absolute(one, dir.path_join("." + one.get_file() + ".icloud"))
	a.run()
	_ok(not FileAccess.file_exists(one) and a.said.size() == 1, "so is one that iCloud has not fetched")
	var c := _pc("third")
	c.choose(cloud)
	_play(c, 1, "Brenna", 2)
	c.run()
	_ok(not c.links.has(1) and _lv(c, 1) == 2, "a new computer waits for it as well")
	DirAccess.remove_absolute(dir.path_join("." + one.get_file() + ".icloud"))
	DirAccess.remove_absolute(one.get_basename() + " 2.json")
	a.run()
	_ok(FileAccess.file_exists(one), "a missing copy is put back")

	# the same name on a computer that never synced
	c.run()
	_ok(c.questions.size() == 1 and c.questions[0]["kind"] == "same_name" and _lv(c, 1) == 2, "two called Brenna: it asks")
	c.answer(c.questions[0], "both")
	_ok(_lv(c, 1) == 2 and range(2, 7).any(func(n): return _lv(c, n) == 10), "both are kept")
	b.run()   # both meet c's own Brenna
	a.run()

	# deleting, and making another with the same name in the same slot
	for path in [a._save_path(2), a._save_path(2) + ".bak", a._deep_path(2)]:
		DirAccess.remove_absolute(path)
	a.forget(2)
	_play(a, 2, "Brenna", 1)
	a.run()
	b.run()
	_ok(_lv(b, 1) == 10 and _lv(a, 2) == 1 and a.questions.is_empty(), "a deleted character stays on the other computer, and a new one of that name doesn't replace it")
	var old: Array = a.waiting.filter(func(w): return w["lv"] == 10)
	_ok(old.size() == 1, "the deleted one is offered, not brought back")
	for path in [a._save_path(2), a._save_path(2) + ".bak", a._deep_path(2)]:
		DirAccess.remove_absolute(path)
	a.forget(2)
	_ok(a.bring(old[0]) == "" and _lv(a, 2) == 10, "and can be brought back")

	# an older game
	_play(b, 1, "Brenna", 11)
	b.notes = 6
	b.send(1)
	a.run()
	_ok(_lv(a, 2) == 10 and a.questions.size() == 1 and a.answer(a.questions[0], "take") != "" and _lv(a, 2) == 10, "a copy from a newer game waits until this one is updated")
	a.notes = 6
	a.run()
	_ok(_lv(a, 2) == 11, "then it comes")

	# the folder is gone (USB stick out)
	DirAccess.rename_absolute(dir, dir + " away")
	a.run()
	_ok(a.trouble != "" and _lv(a, 2) == 11 and not DirAccess.dir_exists_absolute(dir), "without the folder nothing is touched")
	DirAccess.rename_absolute(dir + " away", dir)
	await _window()
	_wipe(top)
	print("[sync] done, %d failed" % fails)
	quit(1 if fails > 0 else 0)


func _shot(nm: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for _i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://sync_shots")
	root.get_texture().get_image().save_png("user://sync_shots/%s.png" % nm)


## The real game, with its own saves in user://.
func _window() -> void:
	for n in range(1, 7):
		for path in ["user://emberfall_slot_%d.json" % n, "user://emberfall_slot_%d.json.bak" % n, "user://emberfall_deep_%d.json" % n]:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_wipe(cloud)
	DirAccess.make_dir_recursive_absolute(cloud)
	var main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 10:
		await process_frame
	var ui = main.hud.title_screen.sync_ui
	ui.toggle()
	await _shot("1-start")
	ui.picked(cloud)
	_ok(main.sync.on() and ui.visible, "the window takes the folder")
	var d := _pc("a Windows PC", main.sync.notes)
	d.choose(cloud)
	_play(d, 1, "Aldric", 12)
	d.run()
	ui.told = ""
	ui._check()
	ui.refresh()
	_ok(str(main.slot_list()[0].get("name", "")) == "Aldric", "Aldric is on the character list")
	await _shot("2-added")
	_play(d, 1, "Aldric", 13)
	d.send(1)
	_play(main.sync, 1, "Aldric", 12)
	main.hud.title_screen.play()
	_ok(ui.visible and not main.hud.select_box.visible, "Play shows the question first")
	await _shot("3-both-played")
	main.hud.title_screen.play()
	_ok(main.hud.select_box.visible, "a second Play goes on without an answer")
	main.hud.show_front()
	ui._done(main.sync.answer(main.sync.questions[0], "take"))
	_ok(int(main.slot_list()[0]["lv"]) == 13, "the answer loads the other one")
	main.select_slot(1)
	main.continue_game()
	main.P.lv = 14
	main.save_now()
	d.run()
	_ok(_lv(d, 1) == 14, "Save Game sends it over")
	main.delete_slot(1)
	_ok(main.sync.links.is_empty() and _files().size() == 1, "deleting here leaves the copy in the folder")
	main.sync.stop()
