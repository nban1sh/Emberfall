extends SceneTree
## Sound check: every event the scripts, abilities, spells and enemy voices ask for exists in data/audio.json,
## every file it names loads, and a fight plays what it should.
##   godot --headless --path . --fixed-fps 30 --script res://tests/sounds_check.gd
## Prints [sound] lines; exit code 1 on a failure.

var game: Node
var fails := 0


func _initialize() -> void:
	_run()


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[sound] FAIL ", msg)


## The events played since the last call.
func _heard() -> Array:
	var out: Array = game.audio._last.keys()
	game.audio._last.clear()
	return out


func _run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for i in 3:
		await process_frame
	game.start_new("Test", game.p_skin, game.p_hair)
	for i in 5:
		await process_frame
	var au = game.audio
	var cb = game.combat
	for ev in au.cfg["events"]:
		var want: Array = au.cfg["events"][ev]["files"]
		_ok(au.has(ev) and au.events[ev].size() == want.size(), "%s: a file is missing" % ev)
	# Everything named in a script.
	var re := RegEx.create_from_string("\\bsfx(_own)?\\(\"([a-z_]+)\"")
	var asked := 0
	for f in DirAccess.get_files_at("res://scripts"):
		if f.ends_with(".gd"):
			for m in re.search_all(FileAccess.get_file_as_string("res://scripts/" + f)):
				asked += 1
				_ok(au.has(m.get_string(2)), "%s asks for %s" % [f, m.get_string(2)])
	_ok(asked > 40, "only %d sounds found in the scripts" % asked)
	# Everything an ability or a class names, and every spell look.
	var lists: Array = []
	for c in cb.cd["classes"].values():
		lists.append(c["abilities"])
		for key in ["auto_sfx", "hit_sfx"]:
			_ok(not c.has(key) or au.has(str(c[key])), "%s: %s" % [c["name"], c.get(key)])
	for t in JSON.parse_string(FileAccess.get_file_as_string("res://data/talents.json"))["trees"].values():
		lists.append(t["abilities"])
	for l in lists:
		for id in l:
			var a = l[id]
			if not a is Dictionary:
				continue
			_ok(not a.has("sfx") or au.has(str(a["sfx"])), "%s: no sound %s" % [id, a.get("sfx")])
			if a.has("spell"):
				_ok(au.cfg["spells"].has(a["spell"]), "%s: the look %s has no sound" % [id, a["spell"]])
	for ev in au.cfg["spells"].values():
		_ok(ev == "" or au.has(ev), "spell sound " + ev)
	# Every enemy has a voice, apart from things (eggs, shards).
	for type in cb.ed["types"]:
		var model := str(cb.ed["types"][type].get("model", ""))
		if model != "object":
			for what in ["aggro", "hurt", "death"]:
				_ok(au.has(au.voice_of(type, model, model) + "_" + what), "%s has no %s voice" % [type, what])
	# A blow, a burn, the last breath.
	var P = game.P
	var m = cb.mobs.filter(func(x): return x.mob_type == "wolf" and cb.alive(x))[0]
	m.x = P.x + 1.5
	m.z = P.z
	m.y = P.y
	_heard()
	cb.deal(P, m, 1.0)
	await create_timer(0.25).timeout   # the hit sounds when the blade comes round (impact.gd)
	var h := _heard()
	_ok(h.has("hit") and h.has("wolf_hurt"), "hitting a wolf plays %s" % [h])
	cb._ticking = true
	cb.deal(P, m, 1.0)
	cb._ticking = false
	h = _heard()
	_ok(not h.has("hit"), "a burn sounds like a blow: %s" % [h])
	cb.kill(m)
	h = _heard()
	_ok(h.has("wolf_death") and h.has("death"), "a wolf dying plays %s" % [h])
	for woman in [false, true]:
		game.p_female = woman
		game.sfx_own("hurt")
		h = _heard()
		_ok(h == ["hurt_f" if woman else "hurt"], "hurt plays %s" % [h])
	# Footsteps by place, and never the same clip twice running.
	for place in ["fort", "woods", "crypt"]:
		au.set_ambience(place, 0.0)
		var prev := -1
		for i in 12:
			au._t += 1.0
			au.play("step")
			var ev: String = "step" if place == "woods" else "step_" + place
			_ok(au._last.has(ev), "%s: wrong footstep" % place)
			_ok(int(au._file.get(ev, -1)) != prev, "%s: the same footstep twice" % place)
			prev = int(au._file.get(ev, -1))
		au._last.clear()
	print("[sound] %d files, %d events, %d asked for in scripts: %s" % [au.loaded, au.events.size(), asked, "FAILED %d" % fails if fails > 0 else "all good"])
	quit(1 if fails > 0 else 0)
