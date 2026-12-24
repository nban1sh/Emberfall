extends SceneTree
## Unit frames check: the player's, target's, companions' and boss's frames show the right numbers,
## colours and words, keep clear of each other, and answer to clicks. Prints [frames] lines; exit
## code 1 if something fails. "-- shots=<folder>" (needs a display) saves pictures of them in play.
var main
var cb
var hud
var fails := 0
var shots := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
	root.size = Vector2i(1920, 1080)
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	print("[frames] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _shot(nm: String) -> void:
	if shots != "":
		await _frames()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(nm + ".png"))


## The panel with its portrait's ring.
func _area(f) -> Rect2:
	var r: float = f.portrait.hole * 1.6
	return f.get_rect().merge(Rect2(f.position + f.portrait.position - Vector2(r, r), Vector2(r, r) * 2.0))


func _click(f) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	f.gui_input.emit(ev)


func _run() -> void:
	await _frames(5)
	hud = main.hud
	hud.sel_class = "cleric"
	main.start_new("Tester", "#d5a074", "#2a1d14")
	await _frames(5)
	hud.close_panels()
	hud.hide_title()
	cb = main.combat
	var P = main.P
	var F = hud.UnitFrame
	var pf = hud.pf_box
	var tf = hud.tf_box

	_ok(pf.visible and not tf.visible and not main.party.frames[0].visible, "alone: only your own frame")
	_ok(not pf._res.is_empty() and pf._res[2].begins_with("Mana"), "a cleric's second bar is mana")
	_ok(pf.portrait.target == P, "your own portrait is taken")

	for e in main.party.advs.slice(0, 2):
		main.party.invite(e)
	main.set_process(false)   # nobody moves or heals from here on
	var mates: Array = main.party.members()
	var fr: Array = main.party.frames
	_tick()
	await _frames()
	_tick()
	_ok(fr[0].visible and fr[1].visible and fr[1].who == mates[1], "a frame for each companion")
	_click(fr[1])
	_ok(P.target == mates[1], "clicking a companion's frame targets them")
	_click(pf)
	_ok(P.target == P, "clicking your own frame targets you")

	# a loss: the bar drops at once, the pale part follows later
	P.max_hp = 1000.0
	P.hp = 1000.0
	_tick()
	P.hp = 600.0
	_tick()
	_ok(is_equal_approx(pf._hp, 0.6) and pf._trail > 0.95 and not pf.low(), "a hit leaves a pale trail")
	for i in 400:
		await process_frame
		_tick()
		if pf._trail <= 0.6:
			break
	_ok(is_equal_approx(pf._trail, 0.6), "which shrinks away")
	mates[0].hp = mates[0].max_hp * 0.2
	_tick()
	_ok(fr[0].low() and not fr[1].low(), "a badly hurt companion's bar glows")
	cb.buff(P, {"id": "absorb", "dur": 30.0, "absorb": 250.0})
	cb.buff(P, {"id": "bleed_wolf", "status": "bleed", "dur": 6.0, "dot": 1.0, "tick": 2.0, "acc": 0.0, "src": P, "thr": 0.0})
	cb.buff(mates[0], {"id": "bleed_wolf", "status": "bleed", "dur": 6.0, "dot": 1.0, "tick": 2.0, "acc": 0.0, "src": P, "thr": 0.0})
	_ok(F.shield(P) == 250.0, "shields are counted")

	# a creature: colours by level, and who it is after
	var m = cb.mobs.filter(func(x): return cb.alive(x) and x.mob_type == "wolf" and x.elite.is_empty())[0]
	P.target = m
	var seen := {}
	for lv in [1, 20, 50]:
		m.lv = lv
		P.lv = 20
		seen[F.danger_color(cb, m, P)] = true
	_ok(seen.size() == 3, "far below, equal and far above each have their colour")
	m.lv = 21
	m.neutral = false
	m.max_hp = 700.0
	m.hp = 430.0
	m.threat = {P: 5.0, mates[1]: 9.0}
	P.combat_t = cb.now
	_tick()
	_ok(tf.sub == "Hostile" and tf._look["note"][0] == "on " + mates[1].name.get_slice(" ", 0), "the target's frame says who it is after: %s" % [tf._look.get("note")])
	m.threat[P] = 20.0
	_tick()
	_ok(tf._look["note"][0] == "on you", "and when that is you")
	cb.buff(m, {"id": "stun", "from": "bash", "dur": 3.0, "stun": true})
	_tick()

	var areas := {"yours": _area(pf), "your effects": Rect2(hud.pf_status.position, Vector2(7 * 34 - 4, 30)), "target": _area(tf), "target's effects": Rect2(hud.tf_status.position, Vector2(7 * 34 - 4, 30)), "companion 1": _area(fr[0]), "companion 2": _area(fr[1])}
	var keys := areas.keys()
	var clash: Array = []
	for i in keys.size():
		for j in range(i + 1, keys.size()):
			# an effects row tucks in beside its own portrait's ring, so the square around that doesn't count
			if keys[j].contains("effects") and keys[j].begins_with(keys[i].left(4)):
				continue
			if areas[keys[i]].intersects(areas[keys[j]]):
				clash.append([keys[i], keys[j]])
	_ok(clash.is_empty(), "no frame lies over another " + ("" if clash.is_empty() else "%s %s" % [clash, areas]))
	_ok(Rect2(0, 0, 1920, 290).encloses(areas["companion 2"]) and areas["companion 1"].position.x >= 0.0, "all above the talk window")
	await create_timer(0.7).timeout
	for i in 6:   # each portrait waits for its own frame
		await process_frame
		_tick()
	await _shot("party_fight")

	# a boss: its own bar at the top
	var b = cb.spawn_mob("hollow_king", [float(main.wd.CT0) + 8.0, float(main.wd.CZ0) + 8.0, 21, 21])
	b.ex["st"] = {}
	b.hp = b.max_hp
	P.target = b
	main.fights.bar.show_for(b)
	b.hp = b.max_hp * 0.55
	for i in 5:
		await process_frame
		_tick()
		main.fights.bar.show_for(b)
	_ok(tf.sub == "Boss" and tf.portrait.rank == "boss", "a boss's frame")
	_ok(main.fights.bar.visible and main.fights.bar.get_rect().end.y < 145.0, "the boss bar stays above the attack warnings")
	await _shot("boss")
	P.target = null
	_tick()
	_ok(not tf.visible and not hud.tf_status.visible, "no target, no frame")
	print("[frames] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


func _tick() -> void:
	hud.update_combat(main.P, main.P.target, cb)
	main.party._update_frames()
