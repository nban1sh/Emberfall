extends SceneTree
## Pictures of the hidden rooms that are more than a chest (scripts/crypt_rooms.gd): the candle puzzle, the
## trapped vault with its floor marked and its spikes up, and the ghost, also with its window. Run it with a window:
##   xvfb-run -a godot --path . --resolution 1280x720 --script res://tests/secret_rooms_look.gd -- room=treasure_1 shots=<folder>
## Options: room=<id of a puzzle, vault or ghost room>, a preset (Low Medium High).
var game


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## hud: with the interface, for the ghost's window.
func _shot(path: String, hud := false) -> void:
	for c in root.find_children("*", "CanvasLayer", true, false):
		c.visible = hud
	root.disable_3d = false
	await _frames(5)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	root.disable_3d = true
	print("[look] ", path)


func _run() -> void:
	var args := Array(OS.get_cmdline_user_args())
	var opt := {"room": "treasure_1", "shots": "user://rooms"}
	for a in args:
		if a.contains("="):
			opt[a.get_slice("=", 0)] = a.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(opt["shots"])
	root.disable_3d = true
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await _frames(2)
	game.start_new("Test", game.p_skin, game.p_hair)
	for p in ["Low", "Medium", "High"]:
		if args.has(p):
			game.gfx.current = p
	game.apply_gfx()
	game.god_mode = true
	var se = game.crypt.secrets
	var s: Dictionary = se.by_id(opt["room"])
	var out := Vector3(-float(s["dir"][0]), 0, -float(s["dir"][1]))
	var chest: Vector3 = se._chest(s)
	var back := 3.2 if str(s["kind"]) == "ghost" else 5.8
	var from: Vector3 = se._mouth(s) + out * 2.0
	game.teleport(from, atan2(-out.x, -out.z))
	await _frames(12)
	for m in game.combat.mobs.duplicate():     # nobody else in the picture
		if game.wd.in_crypt(m.x, m.z):
			game.combat.mobs.erase(m)
			game.ents.erase(m)
			m.m["root"].visible = false
	var h: Dictionary = game.crypt.cb.hidden[opt["room"]]
	se.open(s)
	h["wall"].visible = false
	h["sinking"] = false
	game.wd.open_secret(s)
	from = chest + out * back
	game.teleport(from, atan2(-out.x, -out.z))
	game.pitch = 0.5
	game.dist = 6.5
	await _frames(6)
	game.crypt.set_process(false)       # the scene is stepped by hand from here
	var name := "%s/%s" % [opt["shots"], opt["room"]]
	match str(s["kind"]):
		"puzzle":
			se.rooms.reset()
			while se.rooms.games.get(opt["room"], {}).get("mode", "") != "show":
				se.tick(0.1)
			se.tick(0.2)
			await _shot(name + "_puzzle.png")
			se.unseal(s, "The candles burn", "The chest is yours", "")
			se.tick(0.1)
			await _shot(name + "_solved.png")
		"vault":
			game.teleport(chest + out * 2.6, atan2(out.x, out.z))      # toward the gate
			await _frames(3)
			se.rooms.begin(s)
			await _frames(3)
			for i in 9:
				se.tick(0.1)
			await _shot(name + "_marked.png")
			while not se.rooms.runs[opt["room"]]["up"]:
				se.tick(0.05)
			se.tick(0.1)
			await _shot(name + "_spikes.png")
		"ghost":
			for i in 5:
				se.tick(0.1)
			await _shot(name + "_ghost.png")
			game.items.money = 3000
			se.rooms.begin(s)
			await _shot(name + "_window.png", true)
	quit(0)
