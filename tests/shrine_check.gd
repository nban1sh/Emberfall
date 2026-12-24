extends SceneTree
## The Forgotten Shrine and the last door of the crypt (scripts/shrine.gd, scripts/last_door.gd): the
## door to Vhalgrath is shut to anyone who hasn't been blessed, on foot, jumping or by a spell; it says
## where to go; the shrine blesses who has a reason to ask, finishes Wenna's quest and sends them back;
## the door then opens and stays open; and whoever had beaten Vhalgrath before there was a door has it open.
##   godot --headless --path . --script res://tests/shrine_check.gd
## Prints [shr] lines; exit code 1 if something fails. With "-- shots=<folder>" (needs a display) it
## also saves pictures of the shrine and the door.
var main
var fails := 0
var shots := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
	_run()


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[shr] FAIL ", msg)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _key(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.pressed = true
	main._unhandled_input(e)


func _to(p: Vector3) -> void:
	main.teleport(p, PI)
	main.crypt._process(0.05)


func _shot(nm: String, yaw: float, pitch: float, dist: float, hide_player := true) -> void:
	if shots == "":
		return
	main.set_process(true)
	main.yaw = yaw
	main.pitch = pitch
	main.dist = dist
	main.P.m["root"].visible = not hide_player
	root.disable_3d = false
	await _frames(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [shots, nm], 0.92)
	root.disable_3d = true
	main.set_process(false)


## Whether anyone could get from in front of the door into the room beyond it.
func _way_through() -> bool:
	var wd = main.wd
	var c: Vector3 = main.crypt.last_door._middle()
	for feet in [-INF, wd.CRY_Y + 1.5]:   # on foot, and at the top of a jump
		for x in 41:
			var px: float = c.x + (x - 20) * 0.5
			if wd.walkable(px, c.z, 0.3, feet):
				return true
	return false


func _run() -> void:
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await _frames(2)
	main.start_new("Shrine Tester", "#d5a074", "#2a1d14")
	await _frames(15)
	main.set_process(false)
	main.crypt.set_process(false)
	var cr = main.crypt
	var sh = main.shrine
	var door = cr.last_door
	var altar: Vector3 = sh.root.position + Vector3(0, 0, 2.6)

	# a stranger at the shrine
	_to(altar)
	_ok(sh.tag.visible and "Look at the flame" in sh.tag.text, "the shrine shows what F does")
	_key(KEY_F)
	_ok(not sh.blessed(), "the shrine blesses nobody without a reason")
	_ok(not main.wd.walkable(sh.root.position.x, sh.root.position.z, 0.3), "the altar is solid")
	await _shot("shrine", 0.5, 0.3, 6.0)

	# the door, unblessed
	_ok(main.wd.walkable(door.front().x, door.front().z, 0.4), "there is room to stand before the door")
	_to(door.front())
	_ok(cr.level == 15 and door.shut and is_instance_valid(door.node), "the last door is shut")
	_ok(not _way_through(), "nobody gets past the shut door")
	_ok(cr.deep["blessed"] == ["door_seen"], "the door remembers turning the player away: %s" % [cr.deep["blessed"]])
	_ok(main.lessons._due("last_door"), "a tip card explains the door")
	await _shot("door", 0.0, 0.12, 7.0)
	main.combat._blink(20.0)
	_ok(main.P.z > door._middle().z, "Blink stops at the door")
	_to(door.front())
	# someone who is already in the room can walk out, and the door is shut again behind them
	var c: Vector3 = door._middle()
	_to(c - Vector3(0, 0, 6))
	_ok(not door.shut and main.wd.walkable(c.x, c.z, 0.3), "the door doesn't lock anyone in")
	_to(door.front())
	_ok(door.shut and not _way_through(), "the door shuts again")
	# off the floor its tiles are floor again, as the world is handed on to the next character
	_to(altar)
	_ok(not door.shut and main.wd.walkable(c.x, c.z, 0.3), "the door's tiles are put back")

	# Wenna's quest and the blessing
	var q: Dictionary = main.qs.by_id["vault_shrine"]
	main.P.lv = 18
	main.quests["vault_names"] = {"s": "d", "p": [12, 1]}
	_ok(main.qs.available(q), "Wenna has the quest once the Gate Script is read")
	main.qs.accept("vault_shrine")
	_ok(not main.qs.is_ready(q), "being near the shrine isn't enough")
	_ok(main.qs.quest_areas(q).size() == 1, "the shrine is marked on the map")
	cr.deep["attuned"].append("vault")
	_key(KEY_F)
	_ok(sh.blessed() and main.qs.is_ready(q), "F at the altar gives the blessing and finishes the quest")
	_ok(cr.panel != null and cr.panel.visible and cr.panel.find_children("*", "Button", true, false).size() >= 2, "the flame offers the ways back")
	await _shot("blessed", 0.5, 0.3, 6.0, false)
	cr.panel.visible = false
	cr._process(0.05)
	_ok(sh.shown == 1, "the flame stays tall")
	var sv = JSON.parse_string(FileAccess.get_file_as_string(cr.DEEP_SAVE))
	_ok("shrine" in sv["blessed"], "the blessing is saved")

	# back to the door with the flame
	cr.travel(cr.LAST_DOOR)
	cr._process(0.05)
	_ok(cr.level == 15 and not door.shut and door.is_open() and not cr.panel.visible, "the flame leads to the door, and it opens")
	_ok(main.wd.walkable(c.x, c.z, 0.3), "the way in is free")
	cr.travel("vault")
	cr._process(0.05)
	_ok(cr.level == 13, "the flame leads to the vault's waystone")
	cr._load_deep()
	_to(door.front())
	_ok(not door.shut and door.node == null, "the door stays open after loading")

	# characters from before there was a door
	for how in ["power", "quest", "smith", "none"]:
		var old := FileAccess.open(cr.DEEP_SAVE, FileAccess.WRITE)
		old.store_string(JSON.stringify({"name": main.P.name, "map": main.MAP_VERSION, "seals": ["cinderhulk"]}))
		old.close()
		main.talents.slain = {"vhalgrath": true} if how == "power" else {}
		main.quests = {"vault_emberfall": {"s": "a", "p": [0, 1]}} if how == "quest" else {"ember_fourth": {"s": "d", "p": [1]}} if how == "smith" else {}
		_to(altar)
		cr._load_deep()
		_to(door.front())
		_ok(door.shut == (how == "none"), "an old save (%s): door shut %s" % [how, door.shut])
	cr.forget_deep()
	_ok(cr.deep["blessed"].is_empty(), "a new character has no blessing")
	print("[shr] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
