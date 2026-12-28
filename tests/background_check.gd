extends SceneTree
## Backgrounds (data/backgrounds.json): each gives its bonus and words, is kept in the save and shown on
## the character list; a character without one is as before.
##   godot --headless --path . --script res://tests/background_check.gd
## Prints [background] lines; exit code 1 if something fails.
var main
var f := 0
var fails := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[background] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 10:
		main.set_process(false)
		_run()
		print("[background] PASS" if fails == 0 else "[background] %d failed" % fails)
		quit(1 if fails > 0 else 0)
	return false


func _start(bg: String) -> void:
	main.start_new("Background Tester", "#d5a074", "#2a1d14", false, 0, 1, 1, "", {}, bg)
	return


func _welcome() -> Dictionary:
	for q in main.qs.qd["quests"]:
		if str(q["id"]) == "welcome":
			return q
	return {}


func _run() -> void:
	var bgs = main.backgrounds
	_start("")
	var plain: float = main.P.max_hp
	_ok(bgs.id == "" and "hold a line" in main.qs.text_of(_welcome()), "none: the class remark stays")
	_ok(bgs.coins(100) == 100 and bgs.say("hilde", "Hi.") == "Hi.", "none: nothing changes")
	for b in bgs.list():
		var id := str(b["id"])
		main.delete_slot(main.slot)
		_start(id)
		_ok(bgs.id == id and str(b["vane"]) in main.qs.text_of(_welcome()), id + ": Vane's line")
		_ok(str(main._read_slot(main.slot).get("background", "")) == id, id + ": saved")
		_ok(str(main.slot_list()[main.slot - 1].get("background", "")) == str(b["name"]), id + ": on the list")
		for npc in b["say"]:
			_ok(bgs.say(npc, "Hi.") != "Hi.", id + ": " + npc + " says something")
		bgs.pick("")
		main.continue_game()
		_ok(bgs.id == id, id + ": loads again")
		_ok(is_equal_approx(main.P.max_hp, roundf(plain * bgs.health_mult())), id + ": health %d of %d" % [main.P.max_hp, plain])
	for t in bgs.data["dead"]:
		_ok(main.combat.ed["types"].has(t), "dead list: no creature " + t)
	var foe = main.P.get_script().new()
	foe.mob_type = "zombie"
	bgs.pick("specialist")
	_ok(is_equal_approx(bgs.out_mult(foe), 1.05), "specialist against the dead")
	foe.mob_type = "wolf"
	_ok(is_equal_approx(bgs.out_mult(foe), 1.0), "specialist against a wolf")
	bgs.pick("thrill_seeker")
	main.P.hp = main.P.max_hp * 0.4
	_ok(is_equal_approx(bgs.out_mult(foe), 1.1), "thrill seeker below half")
	main.P.hp = main.P.max_hp
	_ok(is_equal_approx(bgs.out_mult(foe), 1.0), "thrill seeker above half")
	bgs.pick("bounty_hunter")
	var got := 0
	for i in 100:
		got += bgs.coins(3)
	_ok(got == 315, "bounty hunter: %d from 300" % got)
