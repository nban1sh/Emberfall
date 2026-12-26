extends SceneTree
## Plays every quest of the crypt from first to last against the crypt as it is built: each can be taken
## when its turn comes, its creatures, writings and braziers are where its words say, in the right section
## of the crypt and in sufficient number, and doing them finishes it. Also that no quest sends the player
## past a boss a later quest of its chain asks for (a boss shuts the stair until it falls, and takes 15
## minutes to come back), and that every class can use the gear quests give.
##   godot --headless --path . --script res://tests/crypt_quests_check.gd
## Prints [cq] lines; exit code 1 if something fails.
var main
var f := 0
var fails := 0
var done := {}


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[cq] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Quest Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		_run()
	return false


func _run() -> void:
	var qs = main.qs
	var todo: Array = qs.list.filter(func(q): return int(q.get("section", 0)) > 0 or str(q["id"]) in ["barrow_dead", "hollow_king", "house_key", "house_dust", "house_figures"])
	var n := todo.size()
	for l in main.wd.cr["level_info"]:
		main.crypt.cb.build_level(int(l["n"]))   # a floor's braziers are counted once it is built
	while not todo.is_empty():
		var open: Array = todo.filter(func(q): return qs.needs(q).all(func(r): return done.has(str(r))))
		if open.is_empty():
			_ok(false, "nothing opens these: " + ", ".join(todo.map(func(q): return str(q["id"]))))
			break
		for q in open:
			_play(q)
			done[str(q["id"])] = true
			todo.erase(q)
	_order()
	_rewards()
	_ok(main.forge.shown == 6, "the forge has come all the way, is at %d" % main.forge.shown)
	print("[cq] %d quests: %s" % [n, "PASS" if fails == 0 else "%d FAILED" % fails])
	quit(1 if fails > 0 else 0)


func _play(q: Dictionary) -> void:
	var id := str(q["id"])
	var qs = main.qs
	var cr = main.crypt
	var sec := int(q.get("section", 1))
	main.P.lv = int(q["level"])
	_ok(qs.available(q), id + " can be taken")
	for who in [str(q["giver"]), qs.turn_in_of(q)]:
		_ok(qs._npc_ent(who) != null, "%s: %s is somewhere" % [id, who])
	qs.accept(id)
	var objs: Array = q["objectives"]
	for i in objs.size():
		var o: Dictionary = objs[i]
		var what := "%s: %s" % [id, o["label"]]
		var need := int(o["count"])
		var at := 0      # the floor it is on
		match str(o["kind"]):
			"kill", "loot":
				var types: Array = [str(o["target"])] + o.get("also", [])
				var here: Array = cr.all_mobs().filter(func(m): return types.has(str(m.mob_type)) and _section(main.wd.crypt_level(m.x / main.wd.C - main.wd.CT0)) == sec)
				_ok(not here.is_empty(), what + " lives in section %d" % sec)
				# they come back after 5 minutes, but one trip should do for ordinary creatures
				_ok(need == 1 or here.size() * float(o.get("chance", 1.0)) >= need, what + ", only %d there" % here.size())
				for k in 400:
					if here.is_empty() or qs.prog_of(id, i) >= need:
						break
					qs.on_kill(here[k % here.size()])
			"read":
				for l in cr.cb.lore:
					if str(l["id"]) == str(o["target"]):
						at = int(l["level"])
				cr.deep["read"].append(str(o["target"]))
			"light":
				at = int(o["target"])
				var there: Array = cr.cb.beacons.filter(func(b): return int(b["level"]) == at)
				_ok(there.size() >= need, what + ", only %d there" % there.size())
				for b in there:
					main.crypt.deep["lit"].append(str(b["id"]))
			"floor":
				at = int(o["target"])
				cr.level = at
				qs._check_visit()
			"bless":
				cr.deep["blessed"].append(str(o["target"]))
			"temper":
				_temper(what)
			"house":
				for k in need:
					main.house._did(str(o["target"]))
			"talk":
				_ok(qs._npc_ent(str(o["target"])) != null, what)
				qs.on_talk(str(o["target"]))
		if str(o["kind"]) in ["read", "light", "floor"]:
			_ok(_section(at) == sec, what + " is on floor %d" % at)
			_words(what, str(o["label"]), at)
	qs._check_visit()
	for i in objs.size():
		_ok(qs.prog_of(id, i) >= int(objs[i]["count"]), "%s: %s gets done" % [id, objs[i]["label"]])
	main.items.money = maxi(main.items.money, int(q.get("cost", 0)))
	qs.complete(id)
	main.forge.refresh()
	_ok(str(qs.st(id).get("s", "")) == "d", id + " is finished")


## With no money and only what the quest before it pays, the weapon in hand can be heated.
func _temper(what: String) -> void:
	var it = main.items
	var tp = main.tempering
	var purse: int = it.money
	it.money = 0
	_ok(it.count("barrow_ember") > 0, what + ", with an ember to do it")
	var id := str(it.equip["mainhand"])
	_ok(tp.cost(id) == 0, what + ", for nothing the first time")
	id = tp.heat(id, 1)
	_ok(id != "" and tp.cost("militia_longsword") > 0, what + ", but only one piece")
	if id != "":
		main.qs._check_visit()
		_ok(not main.qs.is_ready(main.qs.by_id["ember_blade"]), what + ", not done before a change is picked")
		tp.pick(id, str(tp.offer_of(id)["of"][0]))
	it.money = purse


## The deepest floor an objective needs: where its writing or braziers are, or the floor by which there
## are enough of its creatures from the top down.
func _floor_of(o: Dictionary) -> int:
	match str(o["kind"]):
		"light", "floor":
			return int(o["target"])
		"read":
			for l in main.wd.cr["lore"]:
				if str(l["id"]) == str(o["target"]):
					return int(l["level"])
		"kill", "loot":
			var floors: Array = []
			for t in [str(o["target"])] + o.get("also", []):
				for p in main.wd.cr["spawns"].get(t, []):
					floors.append(main.wd.crypt_level(float(p[0])))
			floors.sort()
			var need := ceili(int(o["count"]) / float(o.get("chance", 1.0)))
			return 0 if floors.is_empty() else int(floors[mini(need, floors.size()) - 1])
	return 0


func _order() -> void:
	var boss_floor := {}
	for a in main.wd.cr["arenas"]:
		boss_floor[str(a["boss"])] = int(a["level"])
	for q in main.qs.list:
		for o in q["objectives"]:
			if str(o["kind"]) != "kill" or not boss_floor.has(str(o["target"])):
				continue
			var at := int(boss_floor[str(o["target"])])
			var chain := [q]
			for c in chain:   # grows as it goes
				for r in main.qs.needs(c):
					var before: Dictionary = main.qs.by_id[str(r)]
					if chain.has(before):
						continue
					chain.append(before)
					for b in before["objectives"]:
						_ok(_floor_of(b) <= at, "%s asks for %s on floor %d, but %s before it needs floor %d (%s)" % [q["id"], o["target"], at, before["id"], _floor_of(b), b["label"]])


func _rewards() -> void:
	var was: String = main.p_class
	for cls in ["warrior", "arcanist", "stalker", "cleric"]:
		main.p_class = cls
		for q in main.qs.list:
			var r = main.items.quest_item(q)
			if r == null:
				continue
			_ok(main.items.defs.has(str(r[0])), "%s: its reward %s exists" % [q["id"], r[0]])
			var w := str(main.items.item(str(r[0])).get("weight", ""))
			_ok(w == "" or w in main.items.weights_for(cls), "%s gives a %s %s armor (%s)" % [q["id"], cls, w, r[0]])
	main.p_class = was


func _section(floor: int) -> int:
	for l in main.wd.cr["level_info"]:
		if int(l["n"]) == floor:
			return int(l["section"])
	return 0


## Where a label names a floor, by number or by name, it is the right one.
func _words(what: String, label: String, at: int) -> void:
	var k := label.find("floor ")
	_ok(k < 0 or label.substr(k + 6).to_int() == at, what + " is really on floor %d" % at)
	for l in main.wd.cr["level_info"]:
		_ok(int(l["n"]) == at or not label.contains(str(l["name"]).trim_prefix("The ")), what + " is really on floor %d" % at)
