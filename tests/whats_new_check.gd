extends SceneTree
## The title screen and its list of changes: every file in data/whats_new can be read and is written for
## players, what counts as new is right for a new player, an old one and a returning one, and the buttons
## lead where they say. Prints [news] lines; exit code 1 if something fails.
const Updates = preload("res://scripts/updates.gd")
var main
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	print("[news] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


func _files() -> void:
	var day := RegEx.create_from_string("^20\\d\\d-(0[1-9]|1[0-2])-(0[1-9]|[12]\\d|3[01])$")
	var inside := RegEx.create_from_string("(?i)\\bPR ?#?\\d|#\\d|\\.gd\\b|\\.json\\b|_check\\b")
	var keys = load("res://scripts/keys.gd").new()
	var ids := {}
	for f in DirAccess.get_files_at(Updates.DIR):
		var d = JSON.parse_string(FileAccess.get_file_as_string(Updates.DIR.path_join(f)))
		if not f.ends_with(".json") or not (d is Dictionary):
			_ok(false, f + " is a JSON file that can be read")
			continue
		var bad: Array = []
		if day.search(str(d.get("date", ""))) == null:
			bad.append("date")
		for k in d:
			if k != "date" and not ["new", "changed", "fixed"].has(k):
				bad.append("unknown list " + k)
		if Updates.count([d]) == 0:
			bad.append("no notes")
		for k in Updates.KINDS:
			for n in d.get(k[0], []):
				if not (n is String) or n.length() > 240 or n.strip_edges() == "" or inside.search(n) != null or keys.fill(n).contains("{"):
					bad.append(str(n))
		_ok(bad.is_empty(), "%s: %d notes %s" % [f, Updates.count([d]), bad if not bad.is_empty() else ""])


func _new_to(has_characters: bool) -> Array:
	Updates._fresh = null   # as if the game had been closed
	return Updates.fresh(Updates.all(), has_characters).keys()


func _run() -> void:
	_files()
	var list := Updates.all()
	_ok(list[0]["date"] >= list[-1]["date"], "the newest day comes first")
	if FileAccess.file_exists(Updates.seen_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Updates.seen_path))
	_ok(_new_to(false).is_empty(), "nothing is marked new for a new player")
	var text := Updates.text(list, {})
	_ok(text.contains(Updates.day_name(list[0]["date"])) and not text.contains(Updates.day_name(list[-1]["date"])), "who sees the latest day only")
	var latest: Array = list.filter(func(d): return d["date"] == list[0]["date"]).map(func(d): return d["id"])
	_ok(_new_to(true) == latest, "someone with characters gets the latest day as new")
	Updates.mark_seen(list)
	_ok(_new_to(true).is_empty(), "nothing is new once it has been shown")
	# a pull that brings an older day's change after a newer one was seen
	Updates.mark_seen(list.slice(0, -1))
	_ok(_new_to(true) == [list[-1]["id"]], "a change with an earlier date that arrives later is still new")

	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	var hud = main.hud
	var ts = hud.title_screen
	_ok(ts.visible and not hud.select_box.visible and not hud.title_box.visible, "the game opens on the title screen")
	_ok(ts.size == hud.ui_root.size and ts.get_child(0).size == ts.size, "which fills the window: %s" % ts.size)
	_ok(ts.news_box.visible and ts.notes.get_parsed_text().contains("New since you last played"), "with the news open")
	ts.open_settings()
	await process_frame
	_ok(hud.panels["settings"].is_visible_in_tree(), "Settings opens over the title screen")
	hud.close_panel("settings")
	await process_frame
	await process_frame
	_ok(hud.panels["settings"].get_parent() == hud.game_box, "and goes back to the game when closed")
	ts.play()
	_ok(not ts.visible and hud.title_box.visible, "Play with no characters opens character creation")
	hud.cont_btn.pressed.emit()
	_ok(ts.visible and not hud.title_box.visible, "and Back leads to the title screen")
	_ok(ts.news_box.visible, "where the marks stay until the game is closed")
	_ok(_new_to(true).is_empty(), "and the next start has nothing new")
	ts.play()
	main.start_new("Tester", "#d5a074", "#2a1d14")
	_ok(not ts.visible and hud.game_box.visible, "entering the world leaves the title screen")
	hud.toggle_panel("settings")
	_ok(hud.panels["settings"].is_visible_in_tree(), "Settings still opens in the game")
	print("[news] done, %d failed" % fails)
	quit(1 if fails > 0 else 0)
