extends SceneTree
## Pictures of Sourroot Camp on floor 7, as a player sees it (names over the goblins, no interface).
## Run it with a window:
##   xvfb-run -a godot --path . --resolution 1280x720 --script res://tests/goblin_camp_look.gd
## Options after "--": a preset (Low Medium High).
## Saves user://goblin_camp_<preset>_<n>.png: the way in from the stair, the gate, the camp from the gate, the fire,
## Rikket's stall, the huts, Cogg's bench, then Vosk, Snib, Cogg and Old Grub close to, without their names. A number after "--" takes only that picture.

# [where the player stands (tile), what the camera looks toward (tile), how far back, how high]
const VIEWS := [
	[[640.4, 84.4], [646.0, 82.0], 5.0, 0.2],
	[[648.6, 82.6], [653.0, 82.0], 3.5, 0.16],
	[[657.6, 80.6], [660.6, 77.4], 5.5, 0.32],
	[[660.0, 80.0], [660.0, 77.0], 4.0, 0.3],
	[[658.0, 77.6], [657.1, 75.8], 3.4, 0.2],
	[[661.5, 77.6], [663.2, 75.6], 3.6, 0.24],
	[[662.6, 78.4], [665.0, 79.0], 3.0, 0.24],
	[[660.2, 77.0], [659.95, 76.0], 1.6, 0.12],
	[[659.4, 78.9], [658.9, 79.0], 1.5, 0.14],
	[[664.3, 78.4], [664.3, 79.2], 1.4, 0.14],
	[[661.9, 77.0], [662.5, 76.7], 1.5, 0.16],
]


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var args := Array(OS.get_cmdline_user_args())
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await _frames(2)
	game.start_new("Test", game.p_skin, game.p_hair)
	for p in ["Low", "Medium", "High"]:
		if args.has(p):
			game.gfx.current = p
	game.apply_gfx()
	game.crypt.travel("deep")
	await _frames(30)   # the floor is built and filled first
	for k in VIEWS.size():
		if args.any(func(a): return str(a).is_valid_int()) and not args.has(str(k)):
			continue
		var v: Array = VIEWS[k]
		var at: Vector3 = game.wd.ct(float(v[0][0]), float(v[0][1]))
		var to: Vector3 = game.wd.ct(float(v[1][0]), float(v[1][1]))
		game.teleport(at, 0.0)
		game.yaw = atan2(at.x - to.x, at.z - to.z)
		game.dist = float(v[2])
		game.pitch = float(v[3])
		await _frames(12)
		for c in root.find_children("*", "CanvasLayer", true, false):
			c.visible = false
		if k > 6:
			for l in root.find_children("*", "Label3D", true, false):
				l.visible = false
		(game.P.m["root"] as Node3D).visible = k in [0, 2]   # close up, the player would stand in the way
		await _frames(1)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://goblin_camp_%s_%d.png" % [game.gfx.current, k])
		print("[look] goblin camp ", k)
	game.queue_free()
	await _frames(2)
	quit(0)
