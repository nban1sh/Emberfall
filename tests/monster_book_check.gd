extends SceneTree
## The monster book: every creature that can be beaten has a page and a line for each of its moves, a kill is
## counted and a boss's double or eggs are not, the count is saved, a save from before the book loads with its
## bosses known, and creatures not beaten yet are not named.
## Prints [book] lines; exit code 1 if something fails.
## With "-- shots=<folder>" (needs a display) it only draws pictures of pages: of every page, or of those in "only=wolf,boar".
var main
var book
var j
var fails := 0
var shots := ""
var only: Array = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
		if a.begins_with("only="):
			only = Array(a.trim_prefix("only=").split(","))
	if shots != "":
		root.size = Vector2i(1920, 1080)
		root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[book] FAIL ", msg)


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _words() -> String:
	await _frames(2)
	return "\n".join(j.page.find_children("*", "Label", true, false).filter(func(c): return not c.is_queued_for_deletion()).map(func(c): return c.text))


func _shot(nm: String) -> void:
	await _frames(4)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().get_region(Rect2i(490, 200, 940, 680)).save_png(shots.path_join(nm + ".png"))


func _run() -> void:
	await _frames(5)
	main.hud.sel_class = "warrior"
	main.start_new("Book Tester", "#d5a074", "#2a1d14")
	await _frames(15)
	main.set_process(false)
	main.crypt.set_process(false)
	book = main.items.beasts
	j = main.hud.journal
	if shots != "":
		await _pictures()
		quit()
		return
	_data()
	await _counting()
	_saves()
	await _pages()
	print("[book] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


func _data() -> void:
	var types: Dictionary = main.combat.ed["types"]
	for t in types:
		var wanted: bool = not types[t].get("object", false) and not types[t].get("echo", false)
		_ok(book.has_page(t) == wanted, "%s has a page: %s" % [t, wanted])
	for t in book.data["types"]:
		_ok(types.has(t), "%s is a creature" % t)
		if not types.has(t):
			continue
		_ok(str(book.data["types"][t]["text"]) != "", "%s has words" % t)
		var named: Dictionary = book.names(t)
		var told := {}
		for id in book.data["types"][t].get("moves", {}):
			_ok(named.has(id) and named[id] != "", "%s has a move %s with a name" % [t, id])
			told[named.get(id, "")] = true
		for id in named:
			_ok(told.has(named[id]), "%s: %s (%s) is explained" % [t, named[id], id])
		_ok(not book.floors(t).is_empty() or main.combat.ed["spawns"].has(t) or book.data["places"].has(t), "%s lives somewhere" % t)
	var listed := 0
	for g in book.groups():
		listed += g["types"].size()
	_ok(listed == book.data["types"].size(), "every creature is in one group")


## Beats one of a type, as the player.
func _beat(type: String) -> void:
	var m = main.combat.spawn_mob(type, [60, 60])
	m.tag = "p"
	main.combat.kill(m)


func _counting() -> void:
	_ok(book.beaten.is_empty() and book.total()[0] == 0, "a new character's book is empty")
	j.tab = "monsters"
	main.hud.toggle_panel("quests")
	await _frames(2)
	_ok((await _words()).contains("Beat a creature"), "an empty book says how to fill it")
	_beat("wolf")
	_beat("wolf")
	_beat("bone_heap")
	_beat("wrack_echo")
	_ok(book.beaten == {"wolf": 2}, "two wolves are counted, a bone heap and a double are not: %s" % [book.beaten])
	var other = main.combat.spawn_mob("boar", [60, 60])
	main.combat.kill(other)
	_ok(not book.knows("boar"), "someone else's kill is not counted")
	_ok((await _words()).contains("Beaten 2 times"), "the open page follows the count")
	var titles := "\n".join(j.entries("monsters").map(func(e): return str(e.get("title", ""))))
	_ok(titles.contains("Grey Wolf") and not titles.contains("Boar") and not titles.contains("Vurn"), "creatures not beaten are not named: %s" % titles)


func _saves() -> void:
	var sv = JSON.parse_string(JSON.stringify(main.items.to_save()))
	main.items.from_save(sv)
	_ok(book.beaten == {"wolf": 2}, "the count is saved: %s" % [book.beaten])
	# a save with a creature the game no longer has, and a broken number
	sv["beasts"] = {"wolf": 3, "gone_beast": 4, "boar": -1}
	main.items.from_save(sv)
	_ok(book.beaten == {"wolf": 3}, "what makes no sense is left out: %s" % [book.beaten])
	# a save from before the book: all else in it loads as it did
	var bags: String = JSON.stringify(main.items.to_save()["bags"])
	sv.erase("beasts")
	main.items.from_save(sv)
	_ok(book.beaten.is_empty() and JSON.stringify(main.items.to_save()["bags"]) == bags, "an old save loads, with an empty book")
	main.crypt.deep["seals"] = ["bonecaller"]
	main.talents.slain = {"hollow_king": true}
	_ok(book.knows("bonecaller") and book.knows("hollow_king") and not book.knows("gutmaw") and not book.knows("skeleton"), "and with the bosses it had beaten")
	# the whole way through the file, as the game does it
	main._save()
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(main.SAVE_PATH))
	_ok(file["items"].has("beasts"), "the book is in the save file")


func _pages() -> void:
	j.show_tab("monsters")
	j._turn_to("bonecaller")
	var words: String = await _words()
	_ok(words.contains("Beaten before you kept this book") and words.contains("Bone Spikes"), "a boss from an old save has its page")
	for t in book.data["types"]:
		book.beaten[t] = 1 + absi(hash(t)) % 60
	for t in book.data["types"]:
		j._turn_to(t)
		words = await _words()
		_ok(words.contains(str(book.def(t)["name"])) and words.contains(str(book.data["types"][t]["text"])), "%s has its page" % t)
		_ok(j.monsters.view != null and not j.monsters.view._model.is_empty(), "%s has its picture" % t)
	j.show_tab("lore")
	_ok(j.monsters.view == null, "leaving the page puts the picture away")


func _pictures() -> void:
	for t in book.data["types"]:
		book.beaten[t] = 1 + absi(hash(t)) % 60
	j.tab = "monsters"
	main.hud.toggle_panel("quests")
	for t in book.data["types"]:
		if only.is_empty() or t in only:
			j._turn_to(t)
			await _shot(t)
