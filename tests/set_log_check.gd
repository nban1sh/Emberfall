extends SceneTree
## The armour set collection: a set piece stays found once it is sold, what is owned now is told apart, an old
## save starts with what the player has, gear kept elsewhere counts, bosses not met are not named, and every
## set of every class has a page whose pieces all drop somewhere.
## Prints [sets] lines; exit code 1 if something fails.
## With "-- shots=<folder>" (needs a display) it also saves pictures of the page.
var main
var it
var lg
var j
var fails := 0
var shots := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
	if shots != "":
		root.size = Vector2i(1920, 1080)
		root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[sets] FAIL ", msg)


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


## Every word on the open page.
func _words() -> String:
	await _frames(2)
	return "\n".join(j.page.find_children("*", "Label", true, false).filter(func(c): return not c.is_queued_for_deletion()).map(func(c): return c.text))


func _shot(nm: String) -> void:
	if shots == "":
		return
	await _frames(30)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join(nm + ".png"))


func _run() -> void:
	await _frames(5)
	main.hud.sel_class = "warrior"
	main.start_new("Set Tester", "#d5a074", "#2a1d14")
	await _frames(15)
	main.set_process(false)
	it = main.items
	lg = it.set_log
	j = main.hud.journal
	_finding()
	_saves()
	_stores()
	await _pages()
	await _sources()
	print("[sets] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


func _finding() -> void:
	_ok(lg.found.is_empty(), "a new character has found nothing: %s" % [lg.found.keys()])
	it.add("thanesworn_helm", 1)
	it.add("warden_blade", 1)
	it._changed()
	it.tick(0.0)
	_ok(lg.found.keys() == ["thanesworn_helm"], "a set piece is noted and other gear is not: %s" % [lg.found.keys()])
	_ok(lg.copy_of("thanesworn_helm").get("where", "") == "in your bags", "it is in the bags")
	var own: String = it.make_own("thanesworn_helm")
	_ok(lg.copy_of("thanesworn_helm").get("id", "") == own, "a tempered copy is still that piece")
	it.remove(own, 1)
	it._changed()
	it.tick(0.0)
	_ok(lg.has("thanesworn_helm") and lg.copy_of("thanesworn_helm").is_empty(), "once lost it stays found, and is not owned")
	# trying whether a reward fits must not count as finding it
	var before: int = lg.found.size()
	it.reward_fits({"id": "x", "set_piece": 1})
	it._changed()
	it.tick(0.0)
	_ok(lg.found.size() == before, "a reward that was only tried for size is not found")


func _saves() -> void:
	lg.meet("gutmaw")
	lg.meet("wolf")
	it.add("thanesworn_cloak", 1)
	it._changed()
	it.tick(0.0)
	var sv = JSON.parse_string(JSON.stringify(it.to_save()))
	it.from_save(sv)
	_ok(lg.has("thanesworn_helm") and lg.has("thanesworn_cloak") and lg.met.keys() == ["gutmaw"], "the collection is saved")
	sv.erase("collection")
	it.from_save(sv)
	_ok(lg.found.keys() == ["thanesworn_cloak"], "an old save starts with what is owned: %s" % [lg.found.keys()])


func _stores() -> void:
	var chest := ["thanesworn_greaves"]
	it.stores["test"] = {"where": "in a test chest", "ids": func(): return chest}
	_ok(it.owned_piece("thanesworn_greaves") == 1 and not it.set_pool({"section": 1}).has("thanesworn_greaves"), "gear kept elsewhere is owned, so bosses don't drop it again")
	it._changed()
	it.tick(0.0)
	_ok(lg.has("thanesworn_greaves") and lg.copy_of("thanesworn_greaves")["where"] == "in a test chest", "and is in the collection")
	var rolled: String = it.finds.add_record({"base": "thanesworn_bracers"})
	chest.append(rolled)
	_ok(JSON.stringify(it.to_save()["finds"]).contains(rolled), "a piece with a record of its own keeps it there")
	it.stores.erase("test")


func _pages() -> void:
	j.open_sets()
	_ok(main.hud.panels["quests"].visible and j.tab == "sets", "the character sheet's button opens the page")
	var seen := {}
	for i in 4:
		var cls: String = j.sets._class()
		var fams: Array = lg.families(cls)
		_ok(fams.size() == (10 if cls == "stalker" else 5), "%s has its sets: %d" % [cls, fams.size()])
		for f in fams:
			j._turn_to(f["name"])
			var words: String = await _words()
			var ps: Array = lg.pieces(f["name"], cls)
			_ok(ps.size() >= 11 and lg.outfit(f["name"], cls).size() >= 11, "%s %s: all its pieces: %d" % [cls, f["name"], ps.size()])
			for id in ps:
				seen[id] = true
				_ok(words.contains(str(it.defs[id]["name"])), "%s is on the page" % id)
				_ok(not lg.sources(id).is_empty(), "%s drops somewhere" % id)
			for b in main.sets.bonuses(f["name"]):
				_ok(words.contains(str(b["desc"])), "%s: tells its bonus %s" % [f["name"], b["name"]])
		j.sets._next_class()
	_ok(j.sets._class() == "warrior", "the class button comes round")
	# nothing in items.json is missing from the pages, but the retired Ranger's bows and the greatswords
	for id in it.defs:
		var d: Dictionary = it.defs[id]
		if d.has("set") and d["piece"] != "great" and d["classes"] != ["ranger"]:
			_ok(seen.has(id), "%s is on some page" % id)
	_ok(j.sets.doll != null, "the set is shown worn")
	j.show_tab("lore")
	_ok(j.sets.doll == null, "leaving the page puts the figure away")


func _sources() -> void:
	lg.reset()
	main.crypt.deep["seals"] = []
	it.odds.beaten = []
	j.open_sets()
	j._turn_to("Emberforged")
	var words: String = await _words()
	_ok(not words.contains("Vhalgrath") and words.contains("A boss you haven't met, floor 15"), "a boss not met is not named")
	lg.meet("vhalgrath")
	j.refresh()
	words = await _words()
	_ok(words.contains("Vhalgrath the Emberfall, floor 15"), "a boss met is named")
	main.crypt.deep["seals"] = ["bonecaller"]
	_ok(lg.knows("bonecaller") and not lg.knows("gutmaw"), "a boss beaten before the collection was kept is known")
	# for the pictures: a character partway through the first set
	main.P.lv = 20
	for id in ["thanesworn_helm", "thanesworn_gauntlets", "thanesworn_sabatons", "thanesworn_signet"]:
		it.add(id, 1)
		it.equip_from_bag(it.bags.find_custom(func(s): return s != null and s["id"] == id))
	it.add("thanesworn_longsword", 1)
	lg.found["thanesworn_greaves"] = true
	it._changed()
	j._turn_to("Thanesworn")
	it.tick(0.0)   # the open page follows the gear
	words = await _words()
	_ok(words.contains("Found, no longer yours") and words.contains("Yours, in your bags") and words.contains("Yours, worn"), "found and owned are told apart")
	await _shot("thanesworn")
	if shots != "":
		j.sets._next_class()
		j._turn_to("Cinderweave")
		await _shot("cinderweave")
