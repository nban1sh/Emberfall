extends SceneTree
## Pictures of the crypt's sections as a player sees them, without the interface.
## Run it with a window:
##   xvfb-run -a godot --path . --resolution 1280x720 --script res://tests/crypt_look.gd
## Options after "--": a preset (Low Medium High), "at=<waystone>" for one or more (barrow gaol deep vault).
## Saves user://crypt_<waystone>_<preset>_<0 to 3>.png, one for each way of looking.

const SPOTS := ["barrow", "gaol", "deep", "vault"]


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
	for s in SPOTS:
		if args.any(func(a): return a.begins_with("at=")) and not args.has("at=" + s):
			continue
		game.crypt.travel(s)
		game.pitch = 0.2
		await _frames(20)   # the floor is built and filled first
		for k in 4:
			game.yaw = k * PI * 0.5
			await _frames(3)
			for c in root.find_children("*", "CanvasLayer", true, false):
				c.visible = false
			for l in root.find_children("*", "Label3D", true, false):
				l.visible = false
			await _frames(1)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("user://crypt_%s_%s_%d.png" % [s, game.gfx.current, k])
		print("[look] ", s)
	game.queue_free()
	await _frames(2)
	quit(0)
