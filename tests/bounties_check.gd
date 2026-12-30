extends SceneTree
## The bounty board (scripts/bounties.gd) and the side quests' colour. Prints [bounty] lines; exit code 1 if
## something fails. It writes and removes slot 6.
##   godot --headless --path . --script res://tests/bounties_check.gd
## "-- shots=<folder>" (needs a display) also saves pictures.
const SLOT := 6
var main
var bo
var fails := 0
var shots := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
	root.size = Vector2i(1600, 900)
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	fails += 0 if cond else 1
	print("[bounty] ", "ok   " if cond else "FAIL ", msg)


func _go(fl: int) -> void:
	var o: Array = main.wd.cr["entrance"]["outside_tile"]
	var p: Vector3 = main.wd.tw(float(o[0]), float(o[1]))
	if fl > 0:
		var s: Array = main.wd.cr["level_info"][fl - 1]["start"]
		p = main.wd.ct(float(s[0]), float(s[1]))
	_stand(p.x, p.z)
	main.crypt._process(0.05)


func _stand(x: float, z: float) -> void:
	main.P.x = x
	main.P.z = z


func _shot(nm: String, world := false) -> void:
	if shots == "":
		return
	main.hud.banner_label.modulate.a = 0.0
	main.hud.notices.visible = false
	root.disable_3d = not world
	if world:
		main.set_process(true)
		main.crypt.set_process(true)   # it dresses the undead
	for i in 8 if world else 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join(nm + ".png"))
	main.set_process(false)
	main.crypt.set_process(false)
	root.disable_3d = true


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
	main.god_mode = true
	main.lessons.set_on(false)
	main.time_of_day = 0.45
	main.set_process(false)
	main.crypt.set_process(false)
	bo = main.bounties
	var qs = main.qs
	var board: Vector2 = bo.at
	var wd = main.wd

	# the colours
	var marks: Dictionary = qs.npc_marks()
	_ok(marks["vane"]["c"] == qs.YELLOW and marks["kell"]["c"] == qs.SIDE_COL, "the story's ! is yellow, a side quest's turquoise")
	qs.accept("haunch")
	_ok(qs.quest_areas(qs.by_id["haunch"]).all(func(a): return not main.hud._story_area(a)), "a side quest's circles are turquoise")

	# the notices
	for d in bo.data["hunts"]:
		_ok(range(1, 16).any(func(f): return bo._suits(d, f)), "%s has a floor to be on" % d["name"])
	for d in bo.data["finds"]:
		_ok(ResourceLoader.exists("res://assets/" + str(d["model"])), "%s has a model" % d["name"])
	for f in range(1, 16):
		_ok(bo.data["hunts"].any(func(d): return bo._suits(d, f)) and bo.data["finds"].any(func(d): return bo._suits(d, f)), "floor %d has work of both kinds" % f)
	bo._t = 0.0
	bo.tick(0.3)
	_ok(bo.offers.is_empty() and not bo._mark.visible, "nothing before the first trip")
	var ok_place: bool = wd.walkable(board.x, board.y + 1.6, 0.4)
	_ok(ok_place, "there is room to stand in front of the board")
	_stand(board.x, board.y + 1.6)
	main.P.face = PI
	_ok(bo.use() and main.bounty_ui.is_open(), "the board opens")
	await _shot("empty")
	main.hud.close_panels()

	_go(1)
	_go(2)
	_go(0)
	bo._t = 0.0
	bo.tick(0.3)
	_ok(bo.offers.size() == 3 and bo._mark.visible and bo._mark.text == "!", "three notices after it, and a ! over the board")
	for i in 60:
		bo.renew()
		if not (bo.offers.all(func(o): return int(o["floor"]) <= 2) and bo.offers.any(func(o): return o["kind"] == "hunt") and bo.offers.any(func(o): return o["kind"] == "find")):
			_ok(false, "%s" % [bo.offers])
	_ok([bo.pay({"floor": 1}), bo.pay({"floor": 15})] == [42, 246], "42 silver on floor 1, 246 on floor 15")
	main.crypt.deep["walked"].append(15)
	main.P.lv = 18
	_ok(not bo.floors().is_empty() and bo.floors().size() <= 5 and not 1 in bo.floors(), "no floors the player has outgrown: %s" % [bo.floors()])
	main.P.lv = 1
	main.crypt.deep["walked"].erase(15)

	# a hunt
	bo.offers = [{"kind": "hunt", "id": "oswin", "floor": 2, "powers": ["burning"], "paid": false}, {"kind": "find", "id": "scout_pack", "floor": 1, "powers": [], "paid": false}, {"kind": "find", "id": "fathers_tools", "floor": 2, "powers": [], "paid": false}]
	_stand(board.x, board.y + 1.6)
	bo.use()
	bo.take(1)
	bo.take(0)
	_ok(bo.taken == 0 and qs.active().any(func(q): return str(q["id"]) == "bounty") and str(qs.by_id["bounty"]["title"]) == "Bounty: Oswin Redhand", "taken, then changed for another")
	main.bounty_ui.refresh()
	main.hud.refresh_quests()
	for i in 6:
		await process_frame
	_ok(main.hud.panels["bounties"].size.y < 640.0, "the window is as tall as its notices: %d" % main.hud.panels["bounties"].size.y)
	await _shot("window")
	main.hud.close_panels()
	main.hud.journal.tab = "active"
	main.hud.journal.chosen["active"] = "bounty"
	main.hud.toggle_panel("quests")
	await _shot("journal")
	main.hud.close_panels()
	_go(1)
	_ok(bo.foe == null, "not on another floor")
	_go(2)
	var foe = bo.foe
	_ok(foe != null and foe.name == "Oswin Redhand" and foe.elite == ["burning"] and wd.crypt_level(foe.x / wd.C - wd.CT0) == 2, "the elite is on its floor")
	_ok(not main.omens.goals._own(2).has(foe), "the side goals don't count it")
	qs.areas = qs.objective_areas()
	main.hud.toggle_panel("map")
	await _shot("map")
	main.hud.close_panels()
	_go(1)
	_go(2)
	_ok(bo.foe == foe and main.combat.mobs.has(foe), "still the same one after a look at the floor above")
	foe.evading = true
	foe.x = foe.hx
	foe.z = foe.hz
	main.combat._mob_ai(foe, 0.1)
	_ok(not foe.dead and foe.ex.get("bounty", false), "it goes home after a chase and stays")

	# saved and loaded half-way
	main._save()
	var sv: Dictionary = JSON.parse_string(JSON.stringify(main._read_save()))
	bo.from_save(sv["bounties"], sv["quests"])
	_ok(bo.taken == 0 and qs.by_id.has("bounty") and bo.foe == null and not main.combat.mobs.has(foe), "the contract is in the save")
	bo.enter(2)
	foe = bo.foe
	if shots != "":
		_stand(foe.x + 2.0, foe.z + 3.0)
		main.yaw = 0.0
		await _shot("foe", true)
	bo.trip_over()
	_ok(str(bo.now()["id"]) == "oswin" and bo.offers.size() == 3, "a trip's end leaves the contract under way")
	var xp: int = main.P.xp
	foe.tag = "p"
	main.combat.kill(foe)
	bo.tick(0.3)
	_ok(bo.ready() and main.P.xp == xp, "dead: ready to be paid, and no experience for it")
	main.combat._respawn(foe)
	_ok(not main.combat.mobs.any(func(m): return m.name == "Oswin Redhand"), "it doesn't come back")
	_ok(bo.areas()[0]["ready"] and bo.areas()[0]["p"] == board, "the map leads to the board")
	bo.take(1)
	_ok(bo.taken == 0, "no other contract before it is paid")
	_go(0)
	var money: int = main.items.money
	bo.collect()
	bo.collect()
	_ok(main.items.money - money == bo.pay({"floor": 2}), "paid once: %d silver" % (main.items.money - money))
	_ok(bo.taken == -1 and not main.quests.has("bounty") and qs.active().size() == 1, "and gone from the log")

	# something lost
	bo.offers[1] = {"kind": "find", "id": "alms_box", "floor": 1, "powers": [], "paid": false}
	bo.take(1)
	_go(1)
	_ok(not bo.lost.is_empty() and main.crypt.surprises._reached(1).has(main.crypt.surprises._tile(bo.lost["pos"])), "it lies where one can walk to")
	_stand(bo.lost["pos"].x, bo.lost["pos"].z + 1.4)
	_ok(bo.hud_text() != "", "the key is named beside it")
	await _shot("lost", true)
	_go(2)
	_ok(bo.hud_text() == "" and not bo.lost["node"].visible, "not seen from another floor")
	_go(1)
	_stand(bo.lost["pos"].x, bo.lost["pos"].z + 1.4)
	main.combat.now += 100.0
	_ok(bo.use() and bo.ready() and bo.lost.is_empty(), "picked up")
	if shots != "":
		main.hud.close_panels()
	qs.abandon("bounty")
	_ok(bo.taken == -1 and not qs.by_id.has("bounty") and not bo.ready(), "given up in the log")

	# the ends of trips
	var was: Array = bo.offers
	main.omens.trip.merge({"on": true, "t": 9999.0}, true)
	main.omens._end()
	_ok(bo.offers != was and bo.offers.all(func(o): return not o["paid"]), "new notices after a trip")
	was = bo.offers
	main.omens.trip.merge({"on": true, "t": 0.0, "won": [], "fell": false}, true)
	main.omens._end()
	_ok(bo.offers == was, "but not after a look inside")
	bo.from_save(null, {})
	_ok(bo.offers.is_empty() and bo.taken == -1, "a save from before the board loads")
	if shots != "":
		_go(0)
		bo.renew()
		bo._t = 0.0
		_stand(board.x + 1.2, board.y + 2.2)
		bo.tick(0.3)
		main.yaw = 0.0
		await _shot("board", true)
	main.delete_slot(SLOT)
	print("[bounty] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
