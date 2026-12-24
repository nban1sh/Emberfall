extends SceneTree
## Eadric, the wight at the crypt door: stands on open ground clear of the Hooded Trader and the way in,
## calls out once when the player comes near, and has new things to say the deeper they have been.
## Run with: godot --headless --path . --script res://tests/wight_check.gd
## With a window (xvfb-run) and "-- shots=<folder>" it also saves pictures of him by day and by night.
const FROM := [0, 1, 4, 7, 10, 13, 16]
const MAX_WORDS := 425   # letters the talk window holds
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
		print("[wight] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		_run()
	return false


func _npc(id: String):
	for e in main.ents:
		if str(e.get("npc_id")) == id:
			return e
	return null


func _flat(a, b) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _run() -> void:
	main.set_process(false)
	var e = _npc("eadric")
	_ok(e != null, "he is in the world")
	if e != null:
		_place(e)
		_depths(e)
		_words(e)
		_hails(e)
		if shots != "":
			await _pictures(e)
	print("[wight] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


func _place(e) -> void:
	_ok(main.wd.walkable(e.x, e.z, 0.4), "he stands on open ground")
	var out: Array = main.wd.cr["entrance"]["outside_tile"]
	var way: Vector3 = main.wd.tw(float(out[0]), float(out[1]))
	_ok(_flat(e, way) > 3.0 and _flat(e, way) < 14.0, "he is beside the way in, not on it (%.1f m)" % _flat(e, way))
	for o in main.ents:
		if o != e and o.kind == "npc":
			_ok(_flat(e, o) > main.TALK_RANGE * 2.0, "he has room from " + o.name)


## Each step down the crypt moves him on, and only then.
func _depths(e) -> void:
	var c = main.crypt
	_ok(c.deep_loaded, "the crypt's save is read before anyone asks")
	_ok(c.deepest_reached() == 0, "a new character has not been in (%d)" % c.deepest_reached())
	for n in range(1, 16):
		c.deep["walked"] = [n]
		var want: int = FROM.filter(func(x): return x <= n).max()
		_ok(int(main._by_depth(e)["from"]) == want, "floor %d uses the words from %d" % [n, want])
	c.deep["walked"] = []
	c.deep["seals"] = ["hollow_king"]
	_ok(int(main._by_depth(e)["from"]) == 4, "Morcant's death is news to him, without the stair being taken")
	c.deep["seals"] = []
	main.items.odds.beaten = [5]
	_ok(int(main._by_depth(e)["from"]) == 16, "he knows when Vhalgrath is dead")
	main.items.odds.beaten = []
	c.deep["walked"] = [2.0]
	c._save_deep()
	c.deep["walked"] = []
	c._load_deep()
	_ok(c.deepest_reached() == 2, "how deep the player has been is kept in the save")
	c.forget_deep()
	c._load_deep()
	_ok(c.deepest_reached() == 0, "a new character starts from nothing")


func _words(e) -> void:
	var seen := {}
	var froms: Array = []
	for d in e.get_meta("by_depth"):
		froms.append(int(d["from"]))
		_ok(str(d["hail"]) != "" and d["lines"].size() >= 2 and d["services"].size() >= 2, "enough to say from floor %d" % int(d["from"]))
		for s in d["services"]:
			_ok(str(s["reply"]).length() <= MAX_WORDS, "fits the window: " + str(s["label"]))
			_ok(not seen.has(s["reply"]), "said once: " + str(s["label"]))
			seen[s["reply"]] = true
	_ok(froms == FROM, "a set of words for each part of the crypt")
	main.crypt.deep["walked"] = [7]
	main._talk(e)
	_ok(main.hud.dialog_open(), "talking opens his window")
	_ok(main.npc_services(e).size() == 4, "who he is, and three questions")
	_ok("Is that smoke I can smell on you? I didn't think I could still smell anything." in e.lines, "his greeting fits the floor")
	main.hud.close_dialog()
	main.crypt.deep["walked"] = []


func _hails(e) -> void:
	main.P.x = e.x - 3.0
	main.P.z = e.z + 3.0
	if e.has_meta("hailed"):
		e.remove_meta("hailed")
	main._hail(e)
	_ok(e.bubble.visible and e.bubble.text == "Don't be scared. I just want to talk.", "he calls out to a new player")
	e.bubble.visible = false
	main._hail(e)
	_ok(not e.bubble.visible, "but only once")
	main.crypt.deep["walked"] = [1]
	main._hail(e)
	_ok(e.bubble.visible and e.bubble.text == "You came back up. I'm glad.", "and again when there is something new to say")
	main.crypt.deep["walked"] = []


func _pictures(e) -> void:
	DirAccess.make_dir_recursive_absolute(shots)
	main.set_process(true)
	main._talk(e)
	main.use_service(e, main.npc_services(e)[1])
	for i in 6:
		await process_frame
	root.get_texture().get_image().save_png(shots + "/window.png")
	main.hud.close_dialog()
	e.bubble.text = "Is that smoke I can smell on you? I didn't think I could still smell anything."
	e.bubble.visible = true
	e.say_t = 60.0
	for t in [["day", 0.5], ["night", 0.0]]:
		main.time_of_day = t[1]
		main.P.x = e.x + sin(e.home_face) * 6.0
		main.P.z = e.z + cos(e.home_face) * 6.0
		for c in root.find_children("*", "CanvasLayer", true, false):
			c.visible = false
		for i in 25:
			await process_frame
		for v in [["near", 3.2, 1.7], ["far", 13.0, 4.0]]:
			var cam := Camera3D.new()
			root.add_child(cam)
			var a: float = e.home_face + (0.4 if v[0] == "near" else -0.25)
			cam.global_position = Vector3(e.x + sin(a) * v[1], e.y + v[2], e.z + cos(a) * v[1])
			cam.look_at(Vector3(e.x, e.y + 1.2, e.z))
			cam.make_current()
			for i in 4:
				await process_frame
			root.get_texture().get_image().save_png("%s/%s_%s.png" % [shots, t[0], v[0]])
			cam.queue_free()
