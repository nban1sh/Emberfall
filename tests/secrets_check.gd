extends SceneTree
## Hidden rooms check: on every floor the player finds both rooms, wins the sealed chests (a fight, a puzzle, a trapped vault or a bargain), loots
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
	match str(s["kind"]):
		"cursed":
			_curse(s)
		"puzzle":
			_puzzle(s)
		"vault":
			_vault(s)
		"ghost":
			_ghost(s)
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


func _puzzle(s: Dictionary) -> void:
	var se = main.crypt.secrets
	var id := str(s["id"])
	_ok(not se.chest_ready(id), id + ": the puzzle's chest opens by itself")
	se.rooms.reset()          # they may have begun while the player walked in
	_run(0.1)
	var g: Dictionary = se.rooms.games[id]
	for i in 12:
		if g["mode"] == "wait":
			_run(0.1)
	_ok(g["mode"] == "show", id + ": the candles don't show the order")
	_ok(se.hud_text().find("Light this") < 0, id + ": a candle can be lit while they show the order")
	var seen: Array = []      # what a player would see: one flame at a time
	var fires: Array = range(4).map(func(i): return main.crypt.cb.hidden[id]["room"].get_node("stand_%d/fire" % i))
	var was := -1
	while g["mode"] == "show":
		var on := range(4).filter(func(i): return fires[i].visible)
		_ok(on.size() <= 1, id + ": more than one flame shows the way")
		if on.size() == 1 and was != on[0]:
			seen.append(on[0])
		was = on[0] if on.size() == 1 else -1
		_run(0.1)
	_ok(seen == g["order"], id + ": the flames show %s, the order is %s" % [str(seen), str(g["order"])])
	# a wrong one hurts, never kills, and changes the order
	var hp: float = main.P.hp
	main.P.hp = 5.0
	var stand := func(i: int) -> void:
		_go(se.rooms.stand_at(s, se.rooms.STANDS[i]))
		_ok(main.wd.walkable(main.P.x, main.P.z, 0.4), id + ": candle %d can't be reached" % i)
		_run(0.1)
	stand.call((int(g["order"][0]) + 1) % 4)
	_ok(se.use() and g["mode"] == "out" and g["at"] == 0, id + ": a wrong candle goes unpunished")
	_ok(main.P.hp == 1.0 and not main.P.dead, id + ": a wrong candle left %s health" % str(main.P.hp))
	main.P.hp = hp
	for i in 200:
		if g["mode"] == "play":
			break
		_run(0.1)
	for k in g["order"].duplicate():
		stand.call(int(k))
		_ok(main.keys.fill("[{interact}] Light this candle") in se.hud_text(), id + ": no prompt at a candle")
		_ok(se.use(), id + ": a candle can't be lit")
	_ok(se.chest_ready(id), id + ": the right order doesn't open the chest")
	_run(0.8)
	_ok(fires.all(func(n): return n.visible), id + ": the candles don't burn once it is solved")


func _vault(s: Dictionary) -> void:
	var cr = main.crypt
	var se = cr.secrets
	var id := str(s["id"])
	var neck: Vector3 = se._mid(s, "neck")
	_ok(not se.chest_ready(id), id + ": the vault's chest opens by itself")
	_ok(se.use() and se.rooms.runs.has(id), id + ": the vault doesn't spring")
	_ok(not main.wd.walkable(neck.x, neck.z, 0.3), id + ": the way out stays open")
	main.P.hp = main.P.max_hp     # five vaults in a row would be the end of anyone who stands still
	# standing still is punished
	var here := Vector3(main.P.x, 0, main.P.z)
	var hp: float = main.P.hp
	for i in 60:
		_run(0.1)
	_ok(main.P.hp < hp, id + ": the spikes never hit someone who stands still")
	# leaving, however it is done, sets it back
	_go(here + Vector3(60, 0, 0))
	se.rooms._sweep(s, 0.1)
	_ok(not se.rooms.runs.has(id) and main.wd.walkable(neck.x, neck.z, 0.3) and not se.chest_ready(id), id + ": the trap goes on without the player")
	_go(here)
	_ok(se.use(), id + ": the vault can't be tried again")
	# someone who steps to the nearest floor that isn't marked, at a run, is never hit
	hp = main.P.hp
	var far := 0.0
	var secs := 0.0
	while se.rooms.runs.has(id) and secs < 60.0:
		var r: Dictionary = se.rooms.runs[id]
		if not r["up"] and r["now"].has(se.rooms._tile()):
			var best := Vector3.INF
			for t in r["tiles"]:
				var p: Vector3 = main.wd.ct(t.x, t.y)
				if not r["now"].has(t) and se._away(p) < se._away(best):
					best = p
			far = maxf(far, se._away(best))
			_go(best)
		_run(0.1)
		secs += 0.1
	_ok(far <= 3.0, id + ": safe floor is %.1f m away" % far)
	_ok(main.P.hp == hp, id + ": the spikes hit someone on safe floor")
	_ok(se.chest_ready(id), id + ": the lock never gives way")
	_ok(main.wd.walkable(neck.x, neck.z, 0.3), id + ": the gate stays down")
	print("[secrets] %s: %.0f seconds of spikes, at most %.1f m to safe floor" % [id, secs, far])
	_go(here)
	_run(0.8)


func _ghost(s: Dictionary) -> void:
	var se = main.crypt.secrets
	var it = main.items
	var id := str(s["id"])
	var ro = se.rooms
	_ok(not se.chest_ready(id) and ro.ghosts.has(id), id + ": no ghost, or its chest is open")
	# too poor, and nothing to give
	it._empty_bags()
	it.money = ro.price(s) - 1
	_ok(se.use() and main.crypt.panel.visible, id + ": the ghost doesn't speak")
	var bts: Array = main.crypt.panel.find_children("*", "Button", true, false).filter(func(b): return b.text.begins_with("Pay") or b.text.begins_with("Give"))
	_ok(bts.size() == 2 and bts.all(func(b): return b.disabled), id + ": a bargain is offered to someone with nothing")
	ro.strike(s, "money", [])
	ro.strike(s, "gear", [])
	_ok(not se.chest_ready(id) and it.money == ro.price(s) - 1, id + ": the ghost gave its chest away")
	if int(s["level"]) % 2 == 1:
		# gear: a locked piece and a set piece are never asked for
		var at := [1, 1]
		var mine: Array = range(4).map(func(_i): return it.finds.roll(at, {"min_rarity": "rare", "relic": 0.0}))
		mine = mine.filter(func(q): return str(it.item(q)["rarity"]) == "rare")
		while mine.size() < 3:
			var q: String = it.finds.roll(at, {"min_rarity": "rare", "relic": 0.0})
			if str(it.item(q)["rarity"]) == "rare":
				mine.append(q)
		mine = mine.slice(0, 3)
		for q in mine:
			it.add(q, 1)
		it.toggle_lock(mine[0])
		var sp: Array = ro.spares()
		_ok(sp.size() == 2 and not sp.has(mine[0]), id + ": it asks for %s" % str(sp))
		ro.strike(s, "gear", sp)
		_ok(it.count(mine[0]) == 1 and it.count(mine[1]) == 0 and it.count(mine[2]) == 0, id + ": it took the wrong gear")
		it.toggle_lock(mine[0])
	else:
		it.money = ro.price(s) + 7
		ro.strike(s, "money", [])
		_ok(it.money == 7, id + ": it left %d silver, not 7" % it.money)
	_ok(se.chest_ready(id) and not main.crypt.panel.visible, id + ": the bargain doesn't open the chest")
	_run(3.5)
	_ok(not ro.ghosts.has(id), id + ": the ghost never goes")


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
