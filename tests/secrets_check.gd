extends SceneTree
## Hidden rooms check: on every floor the player finds both rooms, fights for the cursed chest, loots
## both chests, and finds all of it still so after loading the game. Prints [secrets] lines; exit code 1
## if something fails. Name floors after "--" (floors=1,2,3) to check only those: the whole crypt takes
## some minutes, so run a few at a time side by side, each with its own XDG_DATA_HOME.
var main
var f := 0
var fails := 0
var done: Array = []      # the hidden rooms gone through


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[secrets] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		main.crypt.set_process(false)
		main.P.max_hp = 1e6
		main.P.hp = 1e6
		main.crypt._load_deep()
		var only := ""
		for a in OS.get_cmdline_user_args():
			if a.begins_with("floors="):
				only = a.trim_prefix("floors=")
		for s in main.wd.secrets:
			if only == "" or str(int(s["level"])) in only.split(","):
				done.append(s)
				_room(s)
		_after_load()
		print("[secrets] ", "PASS" if fails == 0 else "%d FAILED" % fails)
		quit(1 if fails > 0 else 0)
	return false


func _go(p: Vector3) -> void:
	main.P.x = p.x
	main.P.z = p.z


## Runs the crypt for a while, as the game would.
func _run(seconds: float) -> void:
	for i in int(seconds / 0.1):
		main.crypt._process(0.1)


func _room(s: Dictionary) -> void:
	var cr = main.crypt
	var se = cr.secrets
	var id := str(s["id"])
	var out := Vector3(-float(s["dir"][0]), 0, -float(s["dir"][1]))
	var mouth: Vector3 = se._mouth(s)
	_go(mouth + out * 7.0)
	_run(0.8)
	_ok(cr.level == int(s["level"]), id + ": the player isn't on its floor")
	_ok(not se.use(), id + ": opened from 7 m off")
	var h: Dictionary = cr.cb.hidden[id]
	_ok(h["parts"].size() == 3 and h["parts"].all(func(n): return not n.visible), id + ": the room is drawn behind its wall")
	var box: AABB = (h["wall"].mesh as ArrayMesh).get_aabb()
	_ok(h["wall"].visible and box.size.y > 5.0 and maxf(box.size.x, box.size.z) > 3.5, id + ": its wall is only %s" % str(box.size))
	_ok(not main.wd.walkable(mouth.x - out.x * 2.0, mouth.z - out.z * 2.0, 0.3), id + ": the wall can be walked through")
	_go(mouth + out * 1.0)
	_ok(main.wd.walkable(main.P.x, main.P.z, 0.4), id + ": nowhere to stand before the wall")
	_run(0.2)
	_ok(h["crack"].visible and main.keys.fill("[{interact}] Push") in se.hud_text(), id + ": no crack or prompt")
	# the crack lies on the face of the rock, not inside it
	var reach: AABB = (h["crack"].mesh as ArrayMesh).get_aabb()
	_ok(reach.size.y > 2.0 and box.grow(0.1).encloses(reach), id + ": its crack is off the wall")
	cr.light_key()
	_ok(se.is_open(id), id + ": T didn't open it")
	main.wd.open_secret(s)      # the tween that does this needs real frames
	h["sinking"] = false
	_run(0.2)
	_ok(h["parts"].all(func(n): return n.visible), id + ": the open room isn't drawn")
	var chest: Vector3 = se._chest(s)
	_go(chest + out * 1.4)
	_ok(main.wd.walkable(main.P.x, main.P.z, 0.4), id + ": nowhere to stand by the chest")
	_run(0.8)
	if str(s["kind"]) == "cursed":
		_curse(s)
	var st: Dictionary = {}
	var stood: Node3D = null
	for i in cr.cb.chests.size():
		if cr.cb.chests[i]["secret"] == id:
			st = cr.chest_state[i]
			stood = cr.cb.chests[i]["node"]
	_ok(stood.has_meta("coins"), id + ": its painted chest is missing")
	_ok(not stood.get_meta("open", false), id + ": the chest stands open before it is looted")
	_ok(st["c"] != null, id + ": its chest is empty")
	if st["c"] != null:
		var n: int = st["c"]["items"].size()
		main.items._empty_bags()
		main.items.take_all(st["c"])
		_run(0.8)
		_ok(cr.deep["looted"].has(id), id + ": looting it isn't remembered")
		_ok(stood.get_meta("open", false) and not stood.get_meta("coins").visible, id + ": the looted chest isn't open and empty")
		print("[secrets] %s: %d things in the chest" % [id, n])


func _curse(s: Dictionary) -> void:
	var se = main.crypt.secrets
	var id := str(s["id"])
	_ok(not se.chest_ready(id), id + ": the cursed chest opens without a fight")
	_ok(se.use(), id + ": can't break the curse")
	var st: Dictionary = se.live[id]
	for m in st["mobs"]:
		_ok(main.wd.walkable(m.x, m.z, 0.3), id + ": a guard rises in the rock")
	# running off sends the guards away and keeps the chest shut
	var here := Vector3(main.P.x, 0, main.P.z)
	_go(here + Vector3(60, 0, 0))
	se._fight(s, 0.1)
	_ok(not st["on"] and st["mobs"].is_empty(), id + ": the guards stay when the player leaves")
	_go(here)
	_ok(se.use(), id + ": can't try the curse again")
	for w in s["waves"].size():
		_ok(st["mobs"].size() == s["waves"][w].size(), id + ": wave %d is short" % (w + 1))
		for m in st["mobs"]:
			main.combat.kill(m)
		_run(se.BREATH + 0.5)
	_ok(se.chest_ready(id), id + ": the curse didn't break")
	_run(0.8)


func _after_load() -> void:
	var cr = main.crypt
	var s: Dictionary = done[-1]
	_go(cr.secrets._chest(s) + Vector3(-float(s["dir"][0]), 0, -float(s["dir"][1])) * 1.4)
	var at := Vector2(main.P.x, main.P.z)
	main._save()
	for q in main.wd.secrets:
		main.wd.open_secret(q, false)
	for k in ["found", "uncursed", "looted"]:
		cr.deep[k] = []
	main.continue_game()
	_ok(Vector2(main.P.x, main.P.z).distance_to(at) < 0.1, "a save made in a hidden room wakes elsewhere")
	_run(0.8)
	for q in done:
		_ok(cr.secrets.is_open(str(q["id"])) and not cr.secrets.chest_ready(str(q["id"])), str(q["id"]) + " is not as it was left")
	main.crypt.forget_deep()
	main.start_new("Other", "#d5a074", "#2a1d14")
	_run(0.8)
	_ok(cr.deep["found"].is_empty(), "a new character starts with the last one's hidden rooms")
