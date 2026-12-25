extends SceneTree
## The Homeward Candle (scripts/portal.gd): where it can be lit, the way to Fort Aldmere and back to the
## same spot, what stays as it was in the crypt meanwhile, and what a save keeps. Prints [portal] lines;
## exit code 1 if something fails.
##   godot --headless --path . --script res://tests/portal_check.gd
## "-- shots=<folder>" (needs a display) also saves pictures of both doors, the bags and the tip.
var main
var po
var om
var fails := 0
var shots := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
	if shots == "":
		root.disable_3d = true
	else:
		root.size = Vector2i(1600, 900)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	print("[portal] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


func _step(secs: float) -> void:
	for i in ceili(secs / 0.1):
		main.combat.tick(0.1)
		po.tick(0.1)
		main.crypt._process(0.1)


func _stand(fl: int) -> void:
	var p: Vector3 = main.wd.tw(100.0, 160.0)
	if fl > 0:
		var s: Array = main.wd.cr["level_info"][fl - 1]["start"]
		p = main.wd.ct(float(s[0]), float(s[1]))
	var fs: Vector2 = main.wd.free_spot(p.x, p.z)
	main.P.x = fs.x
	main.P.z = fs.y
	main.P.moving = false
	_alone()
	_step(0.1)


## Nobody near enough to come and spoil it: a blow puts the candle out.
func _alone() -> void:
	main.P.buffs = []   # nor a bite that still bleeds
	for m in main.combat.mobs.duplicate():
		if Vector2(m.x - main.P.x, m.z - main.P.z).length() < 40.0:
			main.combat.remove(m)
			m.m["root"].queue_free()


func _light() -> void:
	_alone()
	main.combat._fought = -100.0
	po.light()
	_step(3.2)


func _home() -> bool:
	return main._music_place() == "fort"


func _shot(nm: String) -> void:
	if shots == "":
		return
	main.set_process(true)
	main.crypt.set_process(true)
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [shots, nm], 0.9)
	main.set_process(false)
	main.crypt.set_process(false)


func _run() -> void:
	for i in 3:
		await process_frame
	main.start_new("Tester", "#d5a074", "#2a1d14")
	po = main.portal
	om = main.omens
	for i in 5:
		await process_frame
	main.set_process(false)
	main.crypt.set_process(false)
	var P = main.P
	var it = main.items
	var id: String = po.item_id()
	P.max_hp = 1000.0
	P.hp = 1000.0
	it.add(id, 5)
	_ok(["marta", "rikket"].all(func(v): return it.data["vendors"][v]["goods"].has(id)), "Marta and Rikket sell it")
	for k in ["at", "to"]:
		var f: Vector3 = po._fort(k)
		_ok(main.wd.walkable(f.x, f.z, 0.6), "the fort's %s is open ground" % k)

	# where it won't light
	_light()
	_ok(po.way.is_empty() and it.count(id) == 5, "not in the fort")
	_stand(2)
	main.combat._fought = main.combat.now
	po.light()
	_ok(po.lighting < 0.0, "not in a fight")
	main.combat._fought = -100.0
	po.light()
	_step(1.0)
	P.moving = true
	po.tick(0.1)
	P.moving = false
	_ok(po.way.is_empty() and po.lighting < 0.0 and it.count(id) == 5, "a step puts it out, and the candle is kept")
	po.light()
	_step(1.0)
	main.combat._fought = main.combat.now
	_step(0.1)
	_ok(po.lighting < 0.0 and it.count(id) == 5, "so does a blow")
	main.crypt.surprises.escort = {"state": "led", "e": P}
	_ok(po.refusal() != "", "not while leading a prisoner")
	main.crypt.surprises.escort = {}
	var a: Dictionary = main.wd.cr["arenas"].filter(func(r): return int(r["level"]) == 2)[0]
	var spot := [P.x, P.z]
	var mid: Vector3 = main.wd.ct(float(a["inside"][0]), float(a["inside"][1]))
	P.x = mid.x
	P.z = mid.z
	main.combat._fought = -100.0
	_ok(po.refusal().contains("master"), "not in a living boss's room")
	var bosses: Array = main.combat.mobs.filter(func(m): return m.mob_type == str(a["boss"]))
	for m in bosses:
		m.dead = true
	_ok(not bosses.is_empty() and po.refusal() == "", "but once the boss is dead")
	for m in bosses:
		m.dead = false
	P.x = spot[0]
	P.z = spot[1]

	# there and back
	om.trip["omens"]["2"] = "risen"   # not the omen that puts braziers out
	var fire: Dictionary = main.crypt.cb.beacons.filter(func(b): return int(b["level"]) == 2)[0]
	main.crypt._light_beacon(fire)
	var foe = main.combat.mobs.filter(func(m): return main.crypt.fallen.key_of(m) != "" and not m in bosses)[0]
	main.combat.deal(P, foe, 1.0e9)
	om.trip["extra"] = 0.2
	P.hp = 400.0
	P.face = 1.0
	_light()
	_ok(not po.way.is_empty() and it.count(id) == 4 and not _home(), "it opens a door and is used up")
	_ok(po.node != null and po._flat(po.door()) < po.REACH, "the door stands beside the player")
	await _shot("crypt")
	var dead: int = om.trip["dead"].size()
	var omens: Dictionary = om.trip["omens"].duplicate()
	main.combat._fought = -100.0
	P.hp = 400.0
	main.interact()
	_step(0.2)
	_ok(_home() and po.holds() and main.crypt.level == 0, "the use key takes the player to the fort")
	await _shot("fort")
	P.hp = 400.0
	_step(60.0)
	_ok(om.trip["on"] and om.trip["dead"].size() == dead and dead > 0 and is_equal_approx(float(om.trip["extra"]), 0.2), "a minute later the trip still goes on, with its dead and its luck")
	_ok(is_equal_approx(P.hp, 400.0), "no health came back by itself (%d)" % P.hp)
	po.light()
	_ok(po.lighting < 0.0 and it.count(id) == 4, "no second candle while the door is open")

	# a save made in the fort keeps the way back
	main._save()
	var sv: Dictionary = main._read_save()
	main.continue_game()
	P = main.P
	P.max_hp = 1000.0
	P.hp = 400.0
	_step(30.0)
	_ok(po.holds() and om.trip["on"] and om.trip["dead"].size() == dead, "loading the save keeps the door and the trip: %s" % [sv.get("portal")])
	var at: Vector3 = po._fort("to")
	P.x = at.x
	P.z = at.z
	main.combat._fought = -100.0
	_ok(po.use() and main.crypt.panel.visible, "the fort's door asks")
	await _shot("choice")
	po.go_back()
	for i in 600:   # the floor may have to be made again
		if po.way.is_empty():
			break
		_step(0.1)
		await process_frame
	_step(0.2)
	_ok(main.crypt.level == 2 and Vector2(P.x - spot[0], P.z - spot[1]).length() < 0.1 and absf(P.face - 1.0) < 0.01, "back on the same spot, facing the same way")
	_ok(po.way.is_empty() and po.door() == null, "and the door is gone")
	_ok(om.trip["omens"] == omens and om.trip["dead"].size() == dead, "same omens, same dead")
	_ok(fire["lit"], "and the brazier still burns")

	# ways it ends
	_light()
	po.use()
	_step(0.2)
	_ok(po.holds(), "home again")
	po.close()
	P.hp = 400.0
	_step(5.0)
	_ok(P.hp > 400.0 and om.trip["on"], "with the door burned out, health comes back by itself")
	_step(20.0)
	_ok(not om.trip["on"], "and the trip ends")
	_stand(1)
	_light()
	po.use()
	_step(0.2)
	_ok(po.holds(), "home from floor 1")
	_stand(2)
	_ok(po.way.is_empty() and main.crypt.level == 2, "going down another way closes the door")
	_light()
	_ok(po.way.size() > 0, "a door left waiting")
	_stand(0)
	_step(25.0)
	_ok(po.way.is_empty() and not om.trip["on"], "goes out with the trip")

	# from the woods
	it.add(id, 1)
	_stand(0)
	var from := Vector2(P.x, P.z)
	_light()
	po.use()
	_step(0.2)
	P.hp = 400.0
	_step(5.0)
	_ok(_home() and not po.holds() and P.hp > 400.0, "from the woods, healing is as usual (%d health; %s)" % [P.hp, "home" if _home() else "%s, fighting %s" % [po.way, main.combat.in_fight()]])
	po.go_back()
	_step(0.1)
	_ok(Vector2(P.x, P.z).distance_to(from) < 0.1 and po.way.is_empty(), "and back to the woods")
	if shots != "":
		it.add(id, 2)
		main.lessons.reset()
		main.lessons.show(main.lessons._card("candle"))
		main.inv_ui.toggle_bags()
		await _shot("bags")

	# what drops one
	var n := 0
	_stand(1)
	var m = main.combat.mobs.filter(func(x): return main.wd.in_crypt(x.x, x.z) and x.elite.is_empty())[0]
	for i in 20000:
		n += 1 if po.dropped_by(m) else 0
	_ok(absf(n / 20000.0 - 0.015) < 0.005, "about 1 or 2 in 100 creatures leave one (%.2f%%)" % (n / 200.0))
	print("[portal] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
