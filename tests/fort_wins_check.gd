extends SceneTree
## Fort wins check: the square is bare for a new character, gets one banner for each part of the crypt whose
## last boss is dead, and goes bare again for the next character. People speak of a win only once it is won,
## first of all and then in turn with their own lines. Prints [wins] lines; exit code 1 if something fails.
var main
var f := 0
var fails := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[wins] FAIL ", msg)


func _who(id: String):
	for e in main.ents:
		if e.npc_id == id:
			return e
	return null


## What someone says each of the next n times they are talked to.
func _talk(e, n: int) -> Array:
	var out: Array = []
	for i in n:
		out.append(str(e.lines[e.li % e.lines.size()]))
		e.li += 1
	return out


func _tris(wins) -> int:
	return wins.root.get_node("Banners").mesh.get_faces().size() / 3 if wins.root != null else 0


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f < 20:
		return false
	main.set_process(false)
	var wins = main.house.wins
	var parts: Array = wins.cfg["parts"]
	var poles: Array = wins.cfg["poles"].map(func(t): return main.wb.fort._w(t))
	var own := {}
	wins.tick()
	_ok(wins.root == null, "banners hang for a new character")
	for p in poles:
		_ok(main.wd.walkable(p.x, p.y, 0.4), "something stands at %s before the first win" % p)
	for p in parts:
		_ok(not wins._sign(str(p["sign"])).is_empty(), "no picture for the sign " + str(p["sign"]))
		for id in p["lines"]:
			var e = _who(id)
			_ok(e != null, "nobody is called " + str(id))
			if e != null:
				own[id] = e.lines.duplicate()
				_ok(not e.has_meta("win_line"), "%s has a line about a win already" % id)
	var last := 0
	for i in parts.size():
		main.talents.slain[str(parts[i]["boss"])] = true
		wins.tick()
		_ok(_tris(wins) > last, "no new banner for " + str(parts[i]["boss"]))
		last = _tris(wins)
		for id in parts[i]["lines"]:
			var e = _who(id)
			var want: String = parts[i]["lines"][id]
			var heard := _talk(e, own[id].size() + 1)
			_ok(heard[0] == want, "%s starts with '%s'" % [id, heard[0]])
			_ok(heard.slice(1) == own[id], "%s no longer says their own lines" % id)
			wins.tick()
			_ok(_talk(e, 1)[0] == want and e.lines.size() == own[id].size() + 1, "%s lost their turn or kept an old win" % id)
		for later in parts.slice(i + 1):
			for id in later["lines"]:
				_ok(not _who(id).lines.has(later["lines"][id]), "%s speaks of %s too soon" % [id, later["boss"]])
	for p in poles:
		_ok(not main.wd.walkable(p.x, p.y, 0.4), "the pole at %s can be walked through" % p)
	print("[wins] %d triangles of cloth in %d meshes" % [last, wins.root.get_child_count()])
	main.talents.slain.clear()     # the next character
	wins.tick()
	_ok(wins.root == null and main.world_root.get_node_or_null("FortWins") == null, "the banners stay for the next character")
	for p in poles:
		_ok(main.wd.walkable(p.x, p.y, 0.4), "the pole at %s still blocks the way" % p)
	for id in own:
		_ok(_who(id).lines == own[id], "%s still speaks of the last character's wins" % id)
	print("[wins] ", "PASS" if fails == 0 else "%d failed" % fails)
	quit(0 if fails == 0 else 1)
	return true
