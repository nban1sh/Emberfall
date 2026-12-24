extends SceneTree
## Place sound check: the meadow, farm, stream, market, smithy and tavern sounds load, and each place
## in the world picks the right music and beds (scripts/place_sound.gd, data/audio.json "places").
##   godot --headless --path . --fixed-fps 30 --script res://tests/place_sound_check.gd
## Prints [place] lines; exit code 1 on a failure.

var game: Node
var fails := 0


func _initialize() -> void:
	_run()


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[place] FAIL ", msg)


## Puts the player on tile (tx, ty) and asks the ground what place it is.
func _at(tx: float, ty: float) -> String:
	var p: Vector3 = game.wd.tw(tx, ty)
	game.P.x = p.x
	game.P.z = p.z
	var ps = game.place_sound
	ps._want = ""
	return ps._look(game, game._music_place(), game.audio.cfg["places"])


func _beds_at(tx: float, ty: float, night: float) -> Dictionary:
	var p: Vector3 = game.wd.tw(tx, ty)
	game.P.x = p.x
	game.P.z = p.z
	return game.place_sound._spot_beds(game, game.audio.cfg["places"], night)


func _run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for i in 3:
		await process_frame
	game.start_new("Test", game.p_skin, game.p_hair)
	for i in 5:
		await process_frame
	var au = game.audio
	var pc: Dictionary = au.cfg["places"]
	# Every file the places name loads.
	var files: Array = au.cfg["music"]["tracks"].values() + au.cfg["ambience"]["day"].values()
	files.append(pc["water"]["file"])
	for s in pc["spots"]:
		files.append(s["file"])
	for f in files:
		_ok(au._music_stream(str(f)) != null, "%s does not load" % f)
	for k in pc["animal_calls"]["kinds"].values():
		_ok(au.has(str(k)), "no sound for the animal call %s" % k)
	# Places.
	var lm := {}
	for l in game.wd.landmarks:
		lm[str(l["name"])] = Vector2(float(l["x"]), float(l["y"]))
	_ok(_at(120, 122) == "fort", "the fort square is %s" % _at(120, 122))
	_ok(_at(240, 112) == "farm", "Aldmere Farmstead is %s" % _at(240, 112))
	for nm in ["Hunter's Lodge", "The Forgotten Sanctuary", "Woodcutters' Camp"]:
		if lm.has(nm):
			var v: Vector2 = lm[nm]
			_ok(_at(v.x, v.y) == "meadow", "%s is %s, not a meadow" % [nm, _at(v.x, v.y)])
	# Somewhere well inside the trees counts as woods, and most of the open map is not meadow.
	var woods := 0
	var meadow := 0
	for ty in range(20, 220, 9):
		for tx in range(20, 270, 9):
			var here := _at(tx, ty)
			woods += int(here == "woods")
			meadow += int(here == "meadow")
	print("[place] sampled outdoors: %d woods, %d meadow" % [woods, meadow])
	_ok(woods > 0 and meadow > 0, "outdoors is all one place")
	_ok(meadow < woods, "more meadow (%d) than woods (%d)" % [meadow, woods])
	# Spots.
	var stream: String = pc["water"]["file"]
	_ok(float(_beds_at(178, 146, 0.0).get(stream, 0.0)) > 0.5, "no stream at Mossbrook Bridge")
	_ok(not _beds_at(120, 110, 0.0).has(stream), "a stream inside the fort")
	var spot := {}
	for s in pc["spots"]:
		spot[str(s["name"])] = s
	var at: Array = spot["smithy"]["at"]
	_ok(float(_beds_at(at[0], at[1], 0.0).get(spot["smithy"]["file"], 0.0)) > 0.5, "no hammering at the smithy by day")
	_ok(float(_beds_at(at[0], at[1], 1.0).get(spot["smithy"]["file"], 0.0)) == 0.0, "hammering at night")
	at = spot["tavern"]["at"]
	_ok(float(_beds_at(at[0], at[1], 1.0).get(spot["tavern"]["file"], 0.0)) > 0.5, "no tavern music at night")
	at = spot["market"]["at"]
	_ok(float(_beds_at(at[0], at[1], 0.0).get(spot["market"]["file"], 0.0)) > 0.5, "no market by day")
	_ok(_beds_at(20, 20, 0.0).is_empty(), "spot sounds far out in the woods")
	# Meadow and farm share a track, so walking from one to the other keeps it playing.
	au.set_music("meadow")
	var cur = au._music_cur
	au.set_music("farm")
	_ok(au._music_cur == cur, "the music starts again between meadow and farm")
	# A farm animal near the player calls.
	_at(240, 112)
	var cow = null
	for e in game.ents:
		if e.kind == "farm":
			cow = e
			break
	_ok(cow != null, "no farm animals")
	if cow != null:
		game.P.x = cow.x + 1.0
		game.P.z = cow.z
		au._last.clear()
		game.place_sound._call_t = 0.0
		game.place_sound._animal_calls(game, pc, 0.1)
		_ok(not au._last.is_empty(), "a farm animal beside the player made no sound")
	print("[place] %s" % ("FAILED %d" % fails if fails > 0 else "all good"))
	quit(1 if fails > 0 else 0)
