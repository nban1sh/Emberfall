extends SceneTree
## Plays a new character's way from the fort to the bottom of the barrow by the "Next" line alone: at
## every step it says something and points somewhere, the quest it names can be done, and the people it
## sends you to say what they should. Then the one-time cards: each has its words, comes up when it
## should, once, and is remembered in the save.
##   godot --headless --path . --script res://tests/first_hour_check.gd
## Prints [hour] lines; exit code 1 if something fails.
## With "-- shots=<folder>" (needs a display) it also saves pictures.
var main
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
		print("[hour] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Hour Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		_run()
	return false


func _run() -> void:
	main.lessons.reset()
	await _shot("start", true)
	await _opening()
	_story()
	await _below()
	_side_work()
	_skipped()
	_cards()
	_memory()
	print("[hour] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


func _shot(nm: String, tick := false) -> void:
	if shots == "":
		return
	if tick:
		main.lessons.tick(5.0)
		main.lessons.tick(1.0)
	main._update_camera()
	main.hud.refresh_minimap()
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [shots, nm], 0.9)


func _go(p: Vector2) -> void:
	main.P.x = p.x
	main.P.z = p.y
	main.guide.refresh()


func _npc(id: String):
	return main.qs._npc_ent(id)


## The first minutes as the player sees them: Vane, then round the fort.
func _opening() -> void:
	var g = main.guide
	main.guide.refresh()
	_ok(str(g.step["text"]).contains("Captain Elsbeth Vane"), "a new character is sent to Vane: %s" % g.step)
	_ok(not main.qs.available(main.qs.by_id["wolves"]), "the wolves wait until the fort has been seen")
	_go(Vector2(_npc("vane").x, _npc("vane").z + 2.0))
	main.qs.accept("welcome")
	await _shot("quest", true)
	var hilde = _npc("hilde")
	_go(Vector2(hilde.x + 2.0, hilde.z))
	_ok(str(g.step["text"]).contains("Hilde"), "the nearest of the four is named: %s" % g.step["text"])
	main._talk(hilde)
	_ok(main.hud.dlg_say.begins_with("Let me have a look at you"), "Hilde talks about your kit")
	await _shot("hilde")
	main.hud.close_dialog()
	main._talk(hilde)
	_ok(main.hud.dlg_say == "", "and only the first time")
	main.hud.close_dialog()
	main.quests = {}
	main._place(main.P, 0.1, 0.0)


func _do(q: Dictionary) -> void:
	var objs: Array = q["objectives"]
	for i in objs.size():
		main.qs.prog(str(q["id"]), i, int(objs[i]["count"]))


func _story() -> void:
	var qs = main.qs
	var g = main.guide
	var home := Vector2(main.P.x, main.P.z)
	for id in qs.qd["story"]:
		var q: Dictionary = qs.by_id[str(id)]
		main.P.lv = int(q["level"])
		_go(home)
		_ok(qs.available(q), "%s can be taken when its turn comes" % id)
		_ok(str(g.step.get("text", "")) == "Speak with " + _npc(str(q["giver"])).name and g.step.has("p"), "%s: go to its giver (%s)" % [id, g.step])
		qs.accept(str(id))
		_go(home)
		_ok(g.step.has("p") and str(g.step["text"]) != "", "%s: its first step points somewhere (%s)" % [id, g.step])
		var in_fort: bool = q["objectives"].any(func(o): return str(o["kind"]) in ["talk", "temper"])
		if not in_fort and (int(q.get("section", 0)) > 0 or str(id) in ["barrow_dead", "hollow_king"]):
			_ok(str(g.step["text"]).contains("Forgotten Sanctuary"), "%s: from the woods, to the barrow door" % id)
		print("[hour] %s: %s" % [id, g.label.text])
		var shown: Array = main.hud.tracker.get_children().filter(func(c): return not c.is_queued_for_deletion())
		_ok(shown.size() > 2 and shown[0] == g.label and str(shown[1].text) == "MAIN STORY" and str(shown[2].text).begins_with(qs.mark_of(q) + str(q["title"])), "%s leads the tracker" % id)
		_do(q)
		g.refresh()
		_ok(str(g.step.get("text", "")).ends_with(_npc(qs.turn_in_of(q)).name), "%s: then hand it in (%s)" % [id, g.step])
		main.P.lv = 1
		main.P.xp = 0
		qs.complete(str(id))
	g.refresh()
	_ok(g.step.is_empty() and not g.label.visible, "the line is gone once Morcant is dealt with")
	for q in qs.list:
		for o in q["objectives"]:
			if str(o["kind"]) == "talk" and str(o["target"]) != qs.turn_in_of(q):
				_ok(str(o.get("say", "")) != "", "%s: %s has something to say" % [q["id"], o["target"]])


## Down in the barrow the line names what is left on this floor and points to it.
func _below() -> void:
	main.quests = {}
	main.P.lv = 5
	main.qs.accept("barrow_dead")
	var home := Vector2(main.P.x, main.P.z)
	var at: Vector3 = main.wd.ct(39.0, 81.0)
	main.P.x = at.x
	main.P.z = at.z
	main.crypt._process(0.1)
	main.guide.refresh()
	print("[hour] on floor %d: %s" % [main.crypt.level, main.guide.label.text])
	_ok(main.crypt.level == 1 and main.guide.step.has("p") and str(main.guide.step["text"]).begins_with("Barrow"), "on the first floor: %s" % main.guide.step)
	await _shot("barrow", true)
	_do(main.qs.by_id["barrow_dead"])
	main.guide.refresh()
	_ok(main.guide.step.has("p") and main.wd.in_crypt(main.guide.step["p"].x, main.guide.step["p"].y), "then to the way out: %s" % main.guide.step)
	main.P.x = home.x
	main.P.z = home.y
	main.crypt._process(0.1)
	main.quests = {}


## Too low for the next step: other work is named, taken quests before new ones.
func _side_work() -> void:
	main.quests = {}
	for id in ["welcome", "wolves", "report"]:
		main.quests[id] = {"s": "d", "p": [9, 9, 9, 9]}
	main.P.lv = 2
	main.guide.refresh()
	_ok(str(main.guide.step["text"]).begins_with("Reach level 3. Speak with "), "below the Alpha's level: %s" % main.guide.step["text"])
	main.qs.accept("haunch")
	main.guide.refresh()
	_ok(str(main.guide.step["text"]) == "Reach level 3. Bristleback Haunches: 0/4", "a quest under way comes first: %s" % main.guide.step["text"])
	main.P.lv = 3
	main.guide.refresh()
	_ok(str(main.guide.step["text"]) == "Speak with Ranger Maeve", "and at that level, on with the story")


## Someone who went straight to the barrow isn't sent back to be shown round the fort.
func _skipped() -> void:
	main.quests = {"barrow_dead": {"s": "d", "p": [8, 1]}}
	main.P.lv = 5
	main.guide.refresh()
	_ok(str(main.guide.step["text"]) == "Speak with Captain Elsbeth Vane", "skipping ahead: %s" % main.guide.step["text"])
	_forge_road()
	main.quests = {}
	main.P.lv = 1


## The way by the Ember Forge: its first quest and Vurn's go together, Morcant waits for the weapon, and
## characters from before it was part of the story aren't stuck or sent back.
func _forge_road() -> void:
	var qs = main.qs
	var g = main.guide
	var say := func(): g.refresh(); return str(g.step.get("text", ""))
	var d := {"s": "d", "p": [9, 9, 9]}
	main.quests = {"barrow_dead": d, "forge_word": d}
	qs.accept("ember_cold")
	_ok(say.call() == "Speak with Brother Aldous", "before going down for cinders, Vurn's quest too: %s" % g.step)
	qs.accept("barrow_song")
	_ok(say.call().contains("Forgotten Sanctuary"), "then down for both: %s" % g.step)
	main.P.lv = 6
	main.quests = {"barrow_dead": d, "barrow_song": d}
	_ok(not qs.available(qs.by_id["hollow_king"]), "no Morcant before the forge")
	_ok(say.call() == "Speak with Captain Elsbeth Vane", "an old character who has dealt with Vurn goes to the forge next: %s" % g.step)
	main.quests["ember_cold"] = d
	_ok(not qs.available(qs.by_id["forge_word"]) and say.call() == "Speak with Old Ansgar", "one who knows Ansgar isn't sent to meet him: %s" % g.step)
	main.quests = {"barrow_dead": d, "barrow_song": d, "hollow_king": d}
	_ok(say.call() == "", "nobody is sent back once Morcant is dead: %s" % g.step)
	_ok(not qs.available(qs.by_id["forge_word"]) and qs.available(qs.by_id["ember_cold"]), "but the forge can still be lit")
	main.quests["ember_cold"] = d
	main.quests["ember_barrow"] = d
	_ok(not qs.available(qs.by_id["ember_blade"]), "and there is no blade to make for a dead thane")


func _cards() -> void:
	var le = main.lessons
	var P = main.P
	le.reset()
	le.set_on(true)
	var src := FileAccess.get_file_as_string("res://scripts/lessons.gd")
	# an ability that is on this character's bar, whichever class the saved character is
	var on_bar := ""
	for s in main.bar.slots:
		if s != null and str(s) != "" and str(s) != str(main.bar.POTION):
			on_bar = str(s)
			break
	for c in le.data["cards"]:
		_ok(src.contains("\"%s\"" % c["when"]), "%s: lessons.gd knows \"%s\"" % [c["id"], c["when"]])
		le._due(str(c["when"]))   # runs
		le.learned = on_bar
		_ok(not le.words(c).contains("{") and not le.words(c).contains("?"), "%s: every key is filled in" % c["id"])
		le.show(c)
		var h: float = le.box.get_combined_minimum_size().y
		_ok(h < 200.0, "%s: the card is small (%d)" % [c["id"], h])
	le.reset()
	main.items._empty_bags()   # the story's rewards
	main.items.add("healing_draught", 2)
	P.lv = 1
	P.kills = 0
	# in the fort, one at a time
	var got := _run_cards(60.0)
	_ok(got == ["move", "talk"], "a new character is told to move, then to talk: %s" % [got])
	main.qs.accept("welcome")
	got = _run_cards(40.0)
	_ok(got == ["quest"], "with a quest, how quests work: %s" % [got])
	# out by the wolves
	for m in main.combat.mobs:   # an elite that happens to stand here would bring its own card
		m.elite = m.elite.duplicate()
		m.elite.clear()
	var wolf = main.combat.mobs.filter(func(m): return m.mob_type == "wolf" and not m.dead)[0]
	var home := Vector2(P.x, P.z)
	P.x = wolf.x + 6.0
	P.z = wolf.z
	got = _run_cards(30.0)
	_ok(got == ["fight"], "near a wolf, how to fight: %s" % [got])
	P.combat_t = main.combat.now
	P.hp = P.max_hp * 0.3
	le.seen.erase("fight")
	le.show(le._card("fight"))
	le.left = 1.0   # it has been read
	_run_cards(0.75)
	_ok(le.showing == "hurt", "badly hurt, the potion at once, over the card on fighting: %s" % le.showing)
	_ok(le.body.text.contains("[b]6[/b]"), "on its key")
	P.hp = 0.0
	P.dead = true
	_run_cards(0.75)
	_ok(le.showing == "death", "on dying, what now: %s" % le.showing)
	P.dead = false
	P.hp = P.max_hp
	P.combat_t = -99.0
	P.kills = 1
	le._hide()
	P.x = home.x
	P.z = home.y
	main.items._empty_bags()
	got = _run_cards(60.0)
	_ok(got == ["talent"], "after a kill, the first talent: %s" % [got])
	le._hide()
	main.items.add("militia_longsword", 1)
	P.lv = 2   # what the sword asks for
	got = _run_cards(60.0)
	_ok(got == ["gear"], "with something to wear, the bags: %s" % [got])
	got = _run_cards(60.0)
	_ok(got.is_empty(), "and nothing twice: %s" % [got])
	main.items._empty_bags()
	le.reset()
	le.set_on(false)
	_ok(_run_cards(30.0).is_empty(), "none with tips off")
	le.set_on(true)


## The cards that come up in this many seconds.
func _run_cards(secs: float) -> Array:
	var le = main.lessons
	var got: Array = []
	for i in int(secs / 0.25):
		le.tick(0.25)
		if le.showing != "" and not le.showing in got:
			got.append(le.showing)
	return got


func _memory() -> void:
	var le = main.lessons
	le.reset()
	le.seen["omen"] = true
	main._save()
	le.from_save(main._read_save().get("lessons"), 1)
	_ok(le.seen.has("omen") and le.seen.size() == 1, "the save remembers what was shown")
	le.from_save(null, 12)
	_ok(le.seen.has("move") and le.seen.has("talent") and not le.seen.has("omen"), "an old character is spared the basics only")
	le.from_save(null, 1)
	_ok(le.seen.is_empty(), "a new one isn't")
