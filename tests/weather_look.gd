extends SceneTree
## Pictures of the woods in each kind of weather. Run it with a window:
##   xvfb-run -a godot --path . --resolution 1280x720 --fixed-fps 15 --script res://tests/weather_look.gd
## Options after "--": out=<folder> (user:// without one), tile=119,186, yaw=0.0, gfx=Medium,
## times=0.5,0.27,0.0 (noon, sunrise, midnight).
var game: Node


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _arg(key: String, or_else: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(key + "="):
			return a.trim_prefix(key + "=")
	return or_else


func _run() -> void:
	root.disable_3d = true   # nothing to see until the world is built
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await _frames(2)
	game.start_new("Test", game.p_skin, game.p_hair)
	game.gfx.current = _arg("gfx", "Medium")
	game.apply_gfx()
	for c in root.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	var at := _arg("tile", "119,186").split(",")
	var w: Vector3 = game.wd.tw(float(at[0]), float(at[1]))
	var fs: Vector2 = game.wd.free_spot(w.x, w.z, 0.4)
	game.P.x = fs.x
	game.P.z = fs.y
	game.pitch = 0.16
	game.yaw = float(_arg("yaw", "0.0"))
	root.disable_3d = false
	for t in _arg("times", "0.4").split(","):
		for kind in ["", "mist", "rain", "wind"]:
			game.sky.weather.force(kind)
			game.time_of_day = float(t)
			game.sky.update(game.time_of_day, 0.0, true)
			await _frames(3)
			await RenderingServer.frame_post_draw
			var vp := root.get_viewport()
			print("[look] %s %-5s draws %d triangles %d" % [t, kind if kind != "" else "clear", vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME), vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)])
			root.get_texture().get_image().save_png("%s/weather_%s_%s.png" % [_arg("out", "user:/"), t, kind if kind != "" else "clear"])
	game.queue_free()
	await _frames(2)
	quit(0)
