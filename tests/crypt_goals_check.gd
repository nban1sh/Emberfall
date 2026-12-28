extends SceneTree
## The Stoneskin and Emberfire Draughts and the crypt's side goals (scripts/crypt_goals.gd). Prints [goals]
## lines; exit code 1 if something fails. It writes and removes slot 6.
##   godot --headless --path . --script res://tests/crypt_goals_check.gd
## "-- shots=<folder>" (needs a display) also saves pictures.
const SLOT := 6
var main
var cb
var it
var om
var goals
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
	print("[goals] ", "ok   " if cond else "FAIL ", msg)


func _go(fl: int) -> void:
	var o: Array = main.wd.cr["entrance"]["outside_tile"]
	var p: Vector3 = main.wd.tw(float(o[0]), float(o[1]))
	if fl > 0:
		var s: Array = main.wd.cr["level_info"][fl - 1]["start"]
		p = main.wd.ct(float(s[0]), float(s[1]))
	main.P.x = p.x
	main.P.z = p.z
	main.crypt._process(0.05)


func _shot(nm: String) -> void:
	if shots != "":
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(nm + ".png"))


func _goal(id: String) -> void:
	om.trip["goals"][str(om.floor_n)] = {"id": id, "done": false}
	goals._look = 0.0
	goals.tick(0.1)


## The boss of the floor the player is on, in a fight that has just begun.
func _fight():
	var b: String = main.crypt.boss_of(om.floor_n)
	var m = cb.mobs.filter(func(x): return x.mob_type == b and not x.dead)[0]
	main.fights._start(m)
	goals.tick(0.1)
	return m


func _kill(m) -> void:
	m.tag = "p"
	cb.kill(m)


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
	main.set_process(false)
	main.crypt.set_process(false)
	cb = main.combat
	it = main.items
	om = main.omens
	goals = om.goals
	var P = main.P

	# the Mana Draught: only for those with mana, and it shares the wait
	_ok(main.hud.painting("mana_draught", "gear") != null, "mana_draught has its picture")
	for v in ["pell", "marta", "rikket"]:
		_ok("mana_draught" in it.data["vendors"][v]["goods"], "%s sells mana_draught" % v)
	it.add("mana_draught", 2)
	var cls: Dictionary = cb.cls
	cb.cls = cls.duplicate()
	cb.cls["resource"] = "rage"
	it.use_item("mana_draught")
	_ok(it.count("mana_draught") == 2 and it.potion_cd == 0.0, "no mana, nothing drunk")
	cb.cls["resource"] = "mana"
	P.rage = 0.0
	it.use_item("mana_draught")
	_ok(it.count("mana_draught") == 1 and it.potion_cd == 30.0 and is_equal_approx(P.rage, cb.rage_max() * 0.4), "40% of the mana back, and the wait begins")
	it.use_item("mana_draught")
	_ok(it.count("mana_draught") == 1, "not again during the wait")
	it.remove("mana_draught", 1)
	cb.cls = cls
	it.potion_cd = 0.0
	P.rage = 0.0

	# the draughts
	for id in ["stoneskin_draught", "emberfire_draught"]:
		_ok(main.hud.painting(id, "gear") != null, id + " has its picture")
		for v in ["pell", "marta", "rikket"]:
			_ok(id in it.data["vendors"][v]["goods"], "%s sells %s" % [v, id])
	it.use_item("stoneskin_draught")
	_ok(P.buffs.is_empty() and it.potion_cd == 0.0, "none in the bags, nothing drunk")
	it.add("stoneskin_draught", 2)
	it.add("emberfire_draught", 2)
	var before: float = main.talents.out_mult(P)
	main.bar.put("emberfire_draught", 9)
	main.bar.use(9)
	_ok(it.count("emberfire_draught") == 1 and it.potion_cd == 30.0, "drunk from the action bar, and the wait begins")
	_ok(is_equal_approx(main.talents.out_mult(P) - before, 0.15), "15% more damage")
	it.use_item("stoneskin_draught")
	P.hp = 1.0
	var had: int = it.count(it.potion_id())
	it.drink_potion()
	_ok(it.count("stoneskin_draught") == 2 and it.count(it.potion_id()) == had, "the wait holds for all draughts")
	P.hp = P.max_hp
	if shots != "":
		main.hud.refresh_bar()
		main.inv_ui.toggle_bags()
		await _shot("draughts")
		main.hud.close_panels()
	P.buffs = []
	it.potion_cd = 0.0
	it.use_item("stoneskin_draught")
	_ok(P.buffs.size() == 1 and P.buffs[0]["dr"] == 0.25 and P.buffs[0]["dur"] == 12, "Stoneskin: 25% less damage for 12 seconds")
	cb._tick_buffs(P, 12.1)
	_ok(P.buffs.is_empty() and it.defs["stoneskin_draught"]["buff"].size() == 3, "it wears off, and the item is as it was")

	# the draw: a sealed boss is left out of it
	_go(1)
	var seen := {}
	for i in 40:
		om.trip["goals"] = {}
		goals.entered(1)
		seen[str(goals._now()["id"])] = true
	_ok(seen.keys() == ["sweep"] or goals._open(main.crypt.boss_of(1)), "with the boss behind a seal: %s" % [seen.keys()])
	for id in main.fights.locks.locks.values().map(func(l): return l[0]):
		main.qs.st(str(id))["s"] = "a"
	main.fights.locks.locks = {}
	seen = {}
	for i in 60:
		om.trip["goals"] = {}
		goals.entered(1)
		seen[str(goals._now()["id"])] = true
	_ok(seen.size() == 3, "with it open: %s" % [seen.keys()])
	var got: Dictionary = goals._now().duplicate()
	_go(2)
	_go(1)
	_ok(goals._now() == got, "a goal stays for the trip")
	_ok([goals.pay(1), goals.pay(15)] == [21, 123], "pays 21 silver on floor 1 and 123 on floor 15")

	# without a draught
	_goal("dry")
	it.potion_cd = 0.0
	it.use_item("stoneskin_draught")
	goals.tick(0.1)
	var m = _fight()
	_ok(goals._failed(), "one drunk just before the fight counts")
	main.fights.reset(m)
	P.buffs = []
	goals.tick(0.1)
	m = _fight()
	_ok(not goals._failed(), "a new try starts clean")
	var money: int = it.money
	var n: int = it.count("stoneskin_draught") + it.count("emberfire_draught")
	_kill(m)
	_ok(goals.done() and it.money - money == 21 and it.count("stoneskin_draught") + it.count("emberfire_draught") == n + 1, "done: 21 silver and a draught")
	main.crypt._load_deep()
	om.floor_n = 1
	_ok(goals.done(), "and still done after loading")

	# untouched
	_go(2)
	_goal("untouched")
	m = _fight()
	m.ex["st"]["struck"] = 1
	money = it.money
	_kill(m)
	_ok(not goals.done() and it.money == money, "a marked attack that wounds spoils Untouched")

	# the sweep, with full bags
	_go(3)
	_goal("sweep")
	var foes: Array = goals._own(3)
	_ok(goals.line() == "Clean Sweep: %d left" % foes.size(), goals.line())
	main.fights.active.clear()   # the fights' own tick isn't running to see that the last boss is dead
	main.crypt._process(0.05)
	_ok(om._box.visible and om._goal.text == goals.line(), "it stands beside the omen")
	main.hud.banner_label.modulate.a = 0.0
	await _shot("goal")
	for i in it.bags.size():
		it.bags[i] = {"id": "warden_blade", "n": 1}
	money = it.money
	for x in foes.slice(1):
		_kill(x)
	goals._look = 0.0
	goals.tick(0.1)
	_ok(not goals.done(), "one left")
	_kill(foes[0])
	goals._look = 0.0
	goals.tick(0.1)
	_ok(goals.done() and it.money - money == goals.pay(3) + 10, "all gone, and with full bags the draught comes as coins")
	goals.tick(1.0)
	_ok(it.money - money == goals.pay(3) + 10, "paid once")

	# a floor the player has outgrown, and an older save
	P.lv = 20
	om.trip["goals"] = {}
	goals.entered(1)
	_ok(goals._now().is_empty() or om.floor_n != 1, "nothing on an outgrown floor")
	_ok(om.trip["goals"]["1"].is_empty(), "its goal is empty")
	var old: Dictionary = om.trip.duplicate(true)
	old.erase("goals")
	om.from_save(old)
	om.floor_n = 1
	_ok(goals.line() == "", "a trip from an older save loads")
	main.delete_slot(SLOT)
	print("[goals] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
