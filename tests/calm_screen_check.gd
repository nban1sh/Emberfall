extends SceneTree
## What the screen shows in a fight: the braziers and the boss's strength under the small map, the quest
## list that makes room, and the action bar's signs for "ready again" and "out of reach". Prints [calm]
## lines; exit code 1 if something fails.
##   godot --headless --path . --script res://tests/calm_screen_check.gd
## "-- shots=<folder>" (needs a display) also saves pictures at 1920 x 1055; add "big" for the largest interface.
var main
var cb
var hud
var fails := 0
var shots := ""
var scale := 1.0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
		if a == "big":
			scale = 1.15
	root.size = Vector2i(1920, 1055)
	root.disable_3d = true   # the world is only drawn for the pictures (_shot)
	root.scaling_3d_scale = 0.5
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	print("[calm] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


## fight: keeps the fight on while the picture is drawn, which can take seconds without a graphics card.
func _shot(nm: String, fight := false, flash = null) -> void:
	if shots == "":
		return
	root.disable_3d = false
	var at := Vector2(main.P.x, main.P.z)
	var foe_at := Vector2(main.P.target.x, main.P.target.z) if main.P.target != null else Vector2.ZERO
	main.set_process(true)
	main.crypt.set_process(true)
	for i in 8:
		if fight:
			cb._fought = cb.now
			main.P.target.x = foe_at.x   # it would walk off meanwhile
			main.P.target.z = foe_at.y
		if flash != null:
			flash.set_meta("ready", 0.8)
			flash.queue_redraw()
		await process_frame
	main.set_process(false)
	main.crypt.set_process(false)
	main.P.x = at.x
	main.P.z = at.y
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join(nm + ".png"))
	root.disable_3d = true


func _tick() -> void:
	hud.update_combat(main.P, main.P.target, cb)
	hud.refresh_minimap()


## Long enough for a fade.
func _settle() -> void:
	_tick()
	await create_timer(0.4).timeout
	await _frames()


func _stand(fl: int) -> void:
	var s: Array = main.wd.cr["level_info"][fl - 1]["start"]
	var p: Vector3 = main.wd.ct(float(s[0]), float(s[1]))
	main.P.x = p.x
	main.P.z = p.z
	main.P.moving = false
	main.crypt._process(0.1)


func _run() -> void:
	await _frames(5)
	root.size = Vector2i(1920, 1055)   # again: main.gd has opened the window its own way
	await _frames()
	hud = main.hud
	hud.sel_class = "warrior"
	main.start_new("Tester", "#d5a074", "#2a1d14")
	await _frames(5)
	hud.hide_title()
	hud.close_panels()
	cb = main.combat
	main.ui_scale = scale
	main._apply_ui_scale()
	var P = main.P
	var cr = main.crypt
	var fs = hud.floor_status
	main.quests.clear()
	for id in main.qs.qd["story"].slice(0, 1) + main.qs.list.slice(3, 6).map(func(q): return q["id"]):
		main.quests[str(id)] = {"s": "a", "p": main.qs.by_id[str(id)]["objectives"].map(func(_o): return 0)}
	hud.refresh_quests()
	P.lv = 6
	P.max_hp = 90000.0
	P.hp = P.max_hp
	await create_timer(1.0).timeout
	main.set_process(false)
	cr.set_process(false)
	cb.spawn_rest()
	_tick()
	await _frames()
	_ok(not fs.visible and hud.map_foot.visible, "outdoors: the clock, and no braziers")
	var out_top: float = hud.tracker.position.y

	# ---- the floor's braziers and boss
	var silent: Array = []
	for n in range(1, 16):
		_stand(n)
		_tick()
		if not fs.visible or fs.floor_n != n or fs.total != 5 or fs.lit != 0 or fs.beaten or fs.more != roundi((cr.boss_mult(n) - 1.0) * 100.0) or fs.more != 150:
			silent.append([n, fs.floor_n, fs.total, fs.lit, fs.beaten, fs.more])
	_ok(silent.is_empty(), "every floor shows five cold braziers and its boss alive and 150% stronger " + str(silent))
	_stand(1)
	var ids: Array = cr.brazier_ids(1)
	cr.deep["lit"].append_array(ids.slice(0, 3))
	_tick()
	_ok(fs.lit == 3 and fs.boss_line()[0] == "Boss +60% stronger", "three lit: %s" % [fs.boss_line()])
	_ok(not hud.map_foot.visible and not cr.lit_label.text.contains("stronger") and not cr.lit_label.text.contains("Braziers lit"), "said once, not again at the top: '%s'" % cr.lit_label.text)
	await _frames()
	var mm: Control = hud.mini.get_parent().get_parent()
	_ok(hud.tracker.get_global_rect().position.y >= mm.get_global_rect().end.y and hud.tracker.position.y >= out_top, "the quests stay clear of the map's panel")
	var screen := Rect2(Vector2.ZERO, hud.ui_root.size).grow(1.0)
	_ok(hud.tracker.get_children().all(func(c): return c.is_queued_for_deletion() or not c.visible or screen.encloses(c.get_global_rect())), "and on the screen")

	# ---- the quest list
	cb._fought = -100.0
	await _settle()
	_ok(hud.tracker.visible and is_equal_approx(hud.tracker.modulate.a, 1.0) and not hud.tracker_line.visible, "at peace the whole quest list shows")
	await _shot("1_peace")
	if scale > 1.0 and shots != "":
		quit(1 if fails > 0 else 0)
		return
	var foes: Array = cb.mobs.filter(func(m): return cb.alive(m) and m.mob_type != "bonecaller" and main.wd.crypt_level(m.x / main.wd.C - main.wd.CT0) == 1)
	var foe = foes[0]
	foe.x = P.x + 2.0
	foe.z = P.z - 1.5
	main._place(foe, 0.0, 0.0)
	P.target = foe
	cb._fought = cb.now
	await _settle()
	_ok(not hud.tracker.visible and hud.tracker_line.visible and hud.tracker_line.text != "", "in a fight it is one line: '%s'" % hud.tracker_line.text)
	_ok(hud.tracker_line.get_line_count() == 1 and screen.encloses(hud.tracker_line.get_global_rect()), "which stays one line on the screen")

	# ---- the action bar
	var strike := ""
	for id in hud.slots:
		if str(cb.abil[id].get("range", "melee")) == "melee" and int(cb.abil[id].get("level", 1)) <= 6 and float(cb.abil[id].get("cooldown", 0)) >= hud.READY_MIN:
			strike = id
	P.rage = 100.0
	P.cds = {strike: 3.0}
	_tick()
	var b: Button = hud.slots[strike]
	_ok(float(b.get_meta("ready", 0.0)) == 0.0 and not bool(b.get_meta("far")), "%s waits, in reach" % strike)
	P.cds[strike] = 0.0
	_tick()
	await process_frame
	await process_frame
	_ok(float(b.get_meta("ready", 0.0)) > 0.0, "and lights up when it is ready again")
	_ok(not hud.slots["charge"].has_meta("ready") and bool(hud.slots["charge"].get_meta("far")), "Charge is too close, and nothing else lights up")
	await _shot("2_fight", true, b)
	if shots == "":
		await create_timer(0.7).timeout
	else:
		b.set_meta("ready", 0.0)
	_ok(is_zero_approx(float(b.get_meta("ready"))), "for a moment only")
	foe.x = P.x + 12.0
	main._place(foe, 0.0, 0.0)
	P.rage = 0.0
	_tick()
	_ok(bool(b.get_meta("far")) and not bool(hud.slots["charge"].get_meta("far")), "a far target turns the key red, also without Rage, and Charge can reach it")
	P.rage = 100.0
	await _settle()
	await _shot("3_far", true)
	_ok(not hud.out_of_reach({"range": 40, "target": "ally"}, P, foe, cb), "a heal goes to the player when an enemy is the target")

	# ---- a boss fight
	var boss = cb.mobs.filter(func(m): return m.mob_type == "bonecaller")[0]
	var a: Dictionary = main.fights.arenas["bonecaller"]
	var at: Vector3 = main.wd.ct(float(a["inside"][0]), float(a["inside"][1]) - 1.0)
	P.x = at.x
	P.z = at.z
	P.max_hp = 90000.0
	P.hp = P.max_hp
	P.target = boss
	for i in 30:
		cb.tick(0.1)
		cr._process(0.1)
	await _settle()
	_ok(main.fights.busy() and not hud.tracker.visible and not hud.tracker_line.visible, "a boss fight hides the quests")
	_ok(is_equal_approx(1.0 + fs.more / 100.0, float(boss.ex.get("cold_mult", 0.0))), "the number is the strength the boss fights with")
	await _shot("4_boss", true)
	main.calm_quests = false
	await _settle()
	_ok(hud.tracker.visible, "unless Settings keeps them open")
	main.calm_quests = true
	await _settle()
	boss.buffs = []
	for i in 400:
		if boss.dead:
			break
		boss.evading = false
		cb.deal(P, boss, 99999999.0)
		cb.tick(0.1)
	cb.tick(0.1)
	await _settle()
	_ok(boss.dead and fs.beaten and fs.boss_line()[0] == "Boss beaten", "a beaten boss is marked")
	_ok(hud.tracker_line.visible, "after the boss the line is back first")
	for i in 60:
		cb.tick(0.1)
		P.hp = P.max_hp
		if not cb.in_fight():
			break
	await _settle()
	_ok(hud.tracker.visible and is_equal_approx(hud.tracker.modulate.a, 1.0), "and then the whole list")

	# ---- the switch is kept
	hud.settings._toggle_quests()
	main.calm_quests = true
	main._load_settings()
	_ok(not main.calm_quests and hud.settings.quests_btn.text.ends_with("Stays open"), "Settings remembers the choice")
	hud.settings._toggle_quests()
	print("[calm] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
