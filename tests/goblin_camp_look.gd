extends SceneTree
## Pictures of Sourroot Camp on floor 7, as a player sees it (names over the goblins, no interface).
## Run it with a window:
##   xvfb-run -a godot --path . --resolution 1280x720 --script res://tests/goblin_camp_look.gd
## Options after "--": a preset (Low Medium High).
## Saves user://goblin_camp_<preset>_<0 to 2>.png: the camp from the waystone, Rikket's stall, Vosk by the fire.

# [where the player stands (tile), what the camera looks toward (tile), how far back, how high]
const VIEWS := [
	[[638.0, 80.4], [632.5, 78.5], 7.0, 0.3],
	[[631.8, 80.0], [630.6, 81.0], 3.0, 0.14],
	[[634.6, 78.6], [636.0, 77.0], 3.2, 0.14],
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
		(game.P.m["root"] as Node3D).visible = k == 0   # close up, the player would stand in the way
		await _frames(1)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://goblin_camp_%s_%d.png" % [game.gfx.current, k])
		print("[look] goblin camp ", k)
	game.queue_free()
	await _frames(2)
	quit(0)
