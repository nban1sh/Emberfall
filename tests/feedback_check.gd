extends SceneTree
## The warnings, hit effects and death window: a warning shows for a boss's marked blow and turns red only
## while the player stands in it, every marked move has a name and advice, hits leave nothing behind on
## their target, and the death window names the right killer and reason. Prints [feedback] lines; exit
## code 1 if something fails. "-- shots=<folder>" (needs a display) saves pictures.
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
	print("[feedback] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


func _frames(n: int = 2) -> void:
	for i in n:
		await process_frame


func _shot(nm: String) -> void:
	if shots != "":
		root.disable_3d = false
		await _frames(3)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(nm + ".png"))
		root.disable_3d = true


func _run() -> void:
	await _frames(5)
	hud = main.hud
	hud.sel_class = "warrior"
	main.start_new("Tester", "#d5a074", "#2a1d14")
	await _frames(5)
	hud.close_panels()
	cb = main.combat
	main.set_process(false)
	_advice_for_all()
	await _hits()
	await _boss()
	await _deaths()
	print("[feedback] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


func _advice_for_all() -> void:
	var bare: Array = []
	for b in main.fights.data:
		for id in main.fights.data[b]["moves"]:
			var mv: Dictionary = main.fights.data[b]["moves"][id]
			if str(mv.get("name", "")) == "":
				bare.append(b + "/" + id)
			for mk in mv.get("marks", []):
				if main.fights.tip(mv, mk) == "":
					bare.append(b + "/" + id)
	_ok(bare.is_empty(), "every boss attack has a name and advice, missing " + str(bare))


## An ability, a critical hit and a kill on an ordinary creature: afterwards it is as it was.
func _hits() -> void:
	var P = main.P
	var m = cb.mobs.filter(func(x): return cb.alive(x) and x.elite.is_empty() and x.m.get("kind", "") == "rigged" and x.m.get("anim") != null)[0]
	m.max_hp = 100000.0
	m.hp = m.max_hp
	P.x = m.x + 1.5
	P.z = m.z
	P.y = m.y
	P.moving = false
	main.set_process(true)   # it wakes up
	await _frames(4)
	main.set_process(false)
	var body: Node3D = m.m["body"]
	var at := body.position
	var skins: Array = (m.m["root"] as Node3D).find_children("*", "MeshInstance3D", true, false)
	var was := skins.map(func(s): return s.material_overlay)
	var ap: AnimationPlayer = m.m["anim"]
	cb.impact.ability = true
	cb.deal(P, m, 500.0)
	cb.impact.ability = false
	var held := false
	var lit := false
	var pushed := false
	for i in 40:
		await process_frame
		held = held or not ap.active
		lit = lit or m.m.get("lit", false)
		pushed = pushed or body.position.distance_to(at) > 0.001
	await create_timer(0.7).timeout
	_ok(held and lit and pushed, "an ability's hit holds, lights and pushes its target (%s %s %s)" % [held, lit, pushed])
	_ok(ap.active and (P.m.get("anim") == null or P.m["anim"].active), "both move again afterwards")
	_ok(body.position.distance_to(at) < 0.001 and skins.map(func(s): return s.material_overlay) == was, "the target is back in place, with its own look")
	for i in 12:   # blows on top of each other
		cb.impact.ability = true
		cb.deal(P, m, 500.0)
		cb.impact.ability = false
		await process_frame
	await create_timer(0.7).timeout
	_ok(ap.active and body.position.distance_to(at) < 0.001 and skins.map(func(s): return s.material_overlay) == was, "the same after a dozen at once")
	m.hp = 1.0
	cb.deal(P, m, 500.0)
	await create_timer(0.7).timeout
	_ok(m.dead and ap.active, "a killing blow lets the body fall")


func _boss() -> void:
	var fi = main.fights
	var P = main.P
	P.max_hp = 1.0e7
	P.hp = P.max_hp
	var a: Dictionary = fi.arenas["bonecaller"]
	var p: Vector3 = main.wd.ct(float(a["inside"][0]), float(a["inside"][1]) - 2.0)
	P.x = p.x
	P.z = p.z
	main.set_process(true)
	await _frames(6)
	main.set_process(false)
	var w = fi.warning
	var inside := 0
	var outside := 0
	var wrong := 0
	var shot_in := false
	var shot_out := false
	for i in 1600:
		P.hp = P.max_hp
		cb.tick(0.05)
		if not fi.busy():
			continue
		var m = fi.active[0]
		m.hp = m.max_hp
		var marks: Array = m.ex["st"]["marks"].filter(func(k): return k["shown"])
		if marks.is_empty():
			continue
		var stands: bool = marks.any(func(k): return fi.inside(k, P.x, P.z))
		if w.now.is_empty() or w.now["in"] != stands or not w.now.has("left"):
			wrong += 1
		if stands:
			inside += 1
			if inside > 30 and not shot_in and float(w.now["left"]) < 0.7:
				shot_in = true
				await _shot("warning-in")
			if inside % 40 == 0:   # step out now and then
				P.x = p.x + (3.5 if P.x == p.x else 0.0)
		else:
			outside += 1
			if not shot_out and float(w.now["left"]) < 0.7:
				shot_out = true
				await _shot("warning-out")
		if inside > 60 and outside > 20 and shot_in and shot_out:
			break
	_ok(inside > 20 and outside > 5 and wrong == 0, "the warning says whether the player stands in a blow (in %d, out %d, wrong %d)" % [inside, outside, wrong])
	_ok(hud.banner_label.modulate.a < 1.0 or hud.banner_tween != null, "and the banner gives way")


func _deaths() -> void:
	var P = main.P
	var fi = main.fights
	var log = cb.hurt_log
	var m = fi.active[0]
	log.clear()
	P.max_hp = 300.0
	P.hp = 300.0
	P.buffs = []
	# caught by one marked blow, then killed by the next
	var n := 0
	while not P.dead and n < 4000:
		P.hp = minf(P.hp, 300.0)
		cb.tick(0.05)
		n += 1
	var s: Dictionary = hud.death_recap.story
	print("[feedback]      ", s)
	_ok(P.dead and hud.death_box.visible and hud.death_recap.visible and not s.is_empty(), "the death window tells the story")
	_ok(m.name in s["title"] and s["rows"].size() > 0 and s["advice"] != "", "and names the boss: " + s["title"])
	var sum := 0.0
	for r in s["rows"]:
		sum += float(r["share"])
	_ok(sum > 0.6 and sum < 1.001, "shares of the damage add up (%.2f)" % sum)
	_ok(str(main.items.item(main.items.potion_id())["name"]) in s["ready"] or main.items.count(main.items.potion_id()) == 0, "an unused draught is mentioned: %s" % [s["ready"]])
	await _frames(4)
	_ok(root.get_visible_rect().encloses(hud.death_box.get_global_rect()) and hud.death_box.size.y < 560.0, "the window fits the screen: %s" % hud.death_box.get_global_rect())
	await _shot("death")
	cb.release()
	_ok(log.hits.is_empty() and not hud.death_box.visible, "waking up clears it")

	# each kind of death gives its own reason
	var foes: Array = cb.mobs.filter(func(x): return cb.alive(x) and x.elite.is_empty() and not fi.owns(x)).slice(0, 4)
	for f in foes:
		f.lv = P.lv
	var tell := func(notes: Array) -> String:
		log.clear()
		for k in notes:
			log.note(k[0], k[1], k[2])
		return log.story().get("advice", "")
	_ok("enemies were on you" in tell.call([[foes[0], 10, {}], [foes[1], 10, {}], [foes[2], 10, {}]]), "many attackers")
	_ok("Ordinary hits" in tell.call([[foes[0], 10, {}]]), "a plain hit")
	foes[0].lv = P.lv + 5
	_ok("5 levels above" in tell.call([[foes[0], 10, {}]]), "too strong an enemy")
	foes[0].lv = P.lv
	_ok("left on the floor" in tell.call([[foes[0], 10, {"move": "Boiling Pot", "pool": true}]]), "a pool")
	_ok("25% harder" in tell.call([[m, 10, {"move": "Bone Spikes", "marked": 1.2, "tip": "Move!", "worse": 0.25}]]), "wounds")
	_ok("did 80%" in tell.call([[m, 80, {"move": "Bone Spikes", "marked": 1.2}], [m, 20, {}]]), "mostly marked attacks")
	_ok("steady beat" in tell.call([[null, 10, {"move": "Floor Spikes", "tip": "It rises and falls in a steady beat."}]]), "a trap")
	P.dead = false
	P.hp = 1.0
	cb.buff(P, {"id": "boss_burn", "status": "burn", "dur": 6.0, "dot": 50.0, "tick": 1.0, "acc": 0.0, "src": foes[0], "thr": 0.0})
	log.clear()
	cb._tick_buffs(P, 1.1)
	_ok(P.dead and "Burning" in hud.death_recap.story["title"], "a burn by its name: " + str(hud.death_recap.story.get("title", "")))
	log.clear()
	hud.show_death(true)
	_ok(not hud.death_recap.visible, "nothing known, nothing claimed")
