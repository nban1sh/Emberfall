extends SceneTree
## Journal check: the J and L keys, quests moving from Active to Completed, abandoning, lore that
## unlocks as places are found and crypt writings are read, and that every page has words.
## Prints [jrn] lines; exit code 1 if something fails.
## With "-- shots=<folder>" (needs a display) it also saves a picture of each tab.
var main
var j
var f := 0
var fails := 0
var shots := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[jrn] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		# what an earlier character of the same name read must not carry over
		var old := FileAccess.open(main.crypt.DEEP_SAVE, FileAccess.WRITE)
		old.store_string(JSON.stringify({"name": "Journal Tester", "read": ["heart"], "map": 3}))
		old.close()
		main.start_new("Journal Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		_run()
	return false


func _run() -> void:
	j = main.hud.journal
	_keys()
	await _quests()
	await _lore()
	await _tips()
	print("[jrn] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


func _open() -> bool:
	return main.hud.panels["quests"].visible


func _press(key: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = key
	e.pressed = true
	main._unhandled_input(e)


## The words on the open page, once the frame has cleared the old ones.
func _page() -> String:
	await process_frame
	await process_frame
	return "\n".join(j.page.get_children().map(func(c): return c.text))


func _ids(tab: String) -> Array:
	return j.entries(tab).map(func(e): return str(e.get("id", ""))).filter(func(id): return id != "")


func _shot(name: String) -> void:
	if shots == "":
		return
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _keys() -> void:
	for key in [KEY_J, KEY_L]:
		_press(key)
		_ok(_open(), "%s opens the journal" % OS.get_keycode_string(key))
		_press(key)
		_ok(not _open(), "%s closes the journal" % OS.get_keycode_string(key))
	_press(KEY_J)
	_press(KEY_ESCAPE)
	_ok(not _open(), "Esc closes the journal")


func _quests() -> void:
	_press(KEY_J)
	_ok((await _page()).contains("You have no quests"), "an empty journal says so")
	for id in ["wolves", "letter", "mendroot"]:
		main.qs.accept(id)
	_ok(_ids("active").size() == 3, "accepted quests are listed")
	main.qs.prog("wolves", 0, 2)
	j._turn_to("wolves")
	var words: String = await _page()
	_ok(words.contains("Grey Wolves slain: 2/6"), "the open page follows progress")
	_ok(words.contains("Captain Elsbeth Vane"), "the page names the giver")
	await _shot("active")
	j._turn_to("letter")
	_ok((await _page()).contains("Hand it in to Harl Aldmere"), "the page says who takes the quest")

	j._turn_to("mendroot")
	j._abandon("mendroot")
	_ok(_ids("active").has("mendroot"), "one click doesn't abandon")
	j._abandon("mendroot")
	_ok(not _ids("active").has("mendroot"), "the second click abandons")

	main.qs.prog("wolves", 0, 4)
	j._turn_to("wolves")
	_ok((await _page()).contains("Return to Captain"), "a finished quest says where to go")
	main.qs.complete("wolves")
	main.qs.accept("welcome")
	for i in 4:
		main.qs.prog("welcome", i, 1)
	main.qs.complete("welcome")
	_ok(_ids("active") == ["letter"] and _ids("done").has("wolves") and _ids("done").size() == 2, "handed-in quests move to Completed")
	j.show_tab("done")
	j._turn_to("wolves")
	words = await _page()
	_ok(words.contains(str(main.qs.by_id["wolves"]["end"])) and words.contains("You earned") and not words.contains("bandon"), "a completed page has the ending and no Abandon")
	await _shot("completed")

	# every quest has a page that can be drawn, with its people's names known
	j.show_tab("active")
	for q in main.qs.list:
		main.quests[str(q["id"])] = {"s": "a", "p": q["objectives"].map(func(_o): return 0)}
		_ok(j._npc_name(str(q["giver"])) != str(q["giver"]), "%s: giver has a name" % q["id"])
		_ok(j._npc_name(main.qs.turn_in_of(q)) != main.qs.turn_in_of(q), "%s: taker has a name" % q["id"])
		j._turn_to(str(q["id"]))
		_ok((await _page()).contains(main.qs.text_of(q)), "%s: page has its text" % q["id"])


func _tips() -> void:
	var le = main.lessons
	le.reset()
	j.show_tab("tips")
	_ok(_ids("tips").is_empty() and (await _page()).contains("kept here"), "before any tip, the page says what it is for")
	for id in ["oil", "enchant"]:
		le.seen[id] = true
	_ok(_ids("tips") == ["enchant", "oil"], "only tips already shown are listed: %s" % [_ids("tips")])
	for id in ["enchant", "oil"]:
		j._turn_to(id)
		await _shot("tip_" + id)
	for c in le.data["cards"]:
		le.seen[str(c["id"])] = true
		j._turn_to(str(c["id"]))
		var words: String = await _page()
		_ok(words.contains(str(c["title"])) and not words.contains("{") and not words.contains("?"), "%s: can be read again, with its keys" % c["id"])
	le.reset()


func _lore() -> void:
	j.show_tab("lore")
	_ok(main.crypt.deep_loaded and main.crypt.deep["read"].is_empty(), "a new character has read nothing")
	main.disc = {"fort": true}
	var all: int = main.wd.landmarks.size() + main.wd.cr["lore"].size()
	_ok(j.lore_count() == [1, all], "a new character knows one place, got %s" % str(j.lore_count()))
	for l in main.wd.landmarks:
		if str(l["id"]) in ["mill", "stones", "barrow"]:
			main._discover(l, true)
	for l in main.crypt.cb.lore:
		if str(l["id"]) in ["barrow_door", "embalmer"]:
			main.crypt.read_lore(l)
			main.crypt.panel.visible = false
	_ok(_ids("lore").has("place:mill") and _ids("lore").has("text:embalmer"), "found places and writings are listed")
	_ok(not _ids("lore").has("text:heart") and not _ids("lore").has("place:tower"), "the rest stay hidden")
	j._turn_to("text:embalmer")
	_ok((await _page()).contains("Forty of his sworn men"), "a writing can be read again")
	await _shot("lore")
	j._turn_to("place:mill")
	await _shot("place")

	for l in main.wd.landmarks:
		main.disc[str(l["id"])] = true
	main.crypt.deep["read"] = main.wd.cr["lore"].map(func(l): return str(l["id"]))
	_ok(j.lore_count() == [all, all], "everything can be found")
	for id in _ids("lore"):
		j._turn_to(id)
		await _page()
		var texts: Array = j.page.get_children().map(func(c): return str(c.text))
		_ok(texts.size() >= 2 and not texts.has(""), "%s: page has words" % id)
	# a large interface on a small window still fits
	var size: Vector2 = main.hud.panels["quests"].size
	_ok(size.y <= main.hud.game_box.size.y, "the window fits the screen")
