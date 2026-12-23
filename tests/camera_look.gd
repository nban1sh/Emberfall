extends SceneTree
## Checks that the camera can tilt up and look at the sky, outdoors and in the crypt, without going
## under the ground or through the crypt ceiling, and takes a picture at each spot.
##   xvfb-run -a godot --path . --resolution 1280x720 --script res://tests/camera_look.gd
## Options after "--": "out=<folder>" (default user://) for the pictures, "at=<spot>" (meadow fort crypt)
## for one spot.
## Prints one [cam] line per spot and pitch, then "[cam] PASS" or "[cam] FAIL ..." lines.

var game: Node
var fails: Array = []


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _arg(prefix: String, def: String) -> String:
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with(prefix):
			return str(a).substr(prefix.length())
	return def


func _run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await _frames(2)
	game.start_new("Test", game.p_skin, game.p_hair)
	for c in root.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	var out := _arg("out=", "user://")
	var e: Dictionary = game.wd.cr["entrance"] if game.wd.has_crypt() else {}
	var spots := [
		["meadow", game.wd.tw(game.wd.W * 0.5, game.wd.H * 0.6), 0.4],
		["fort", game.wd.tw(float(game.wd.d["courtyard"]["well"][0]) + 3.0, float(game.wd.d["courtyard"]["well"][1]) + 3.0), 3.9],
	]
	if not e.is_empty():
		spots.append(["crypt", game.wd.ct(float(e["inside_tile"][0]), float(e["inside_tile"][1])), deg_to_rad(float(e.get("inside_face_deg", 180))) + PI])
	var only := _arg("at=", "")
	for s in spots:
		if only != "" and only != s[0]:
			continue
		var w: Vector3 = s[1]
		if s[0] == "crypt":
			game.teleport(w, float(s[2]) - PI)
		else:
			var fs: Vector2 = game.wd.free_spot(w.x, w.z, 0.4)
			game.P.x = fs.x
			game.P.z = fs.y
			game.P.y = game.wd.floor_y(fs.x, fs.y)
		game.yaw = float(s[2])
		game.time_of_day = 0.42
		game.dist = 11.0
		for p in [game.PITCH_MAX, 0.42, 0.0, -0.4, -0.7, game.PITCH_MIN]:
			game.pitch = p
			await _frames(40 if s[0] == "crypt" else 25)
			_check(str(s[0]), p)
			if is_equal_approx(p, -0.7) or is_equal_approx(p, 0.42):
				await RenderingServer.frame_post_draw
				var img: Image = root.get_texture().get_image()
				var path: String = out.path_join("cam_%s_%s.png" % [s[0], "up" if p < 0.0 else "normal"])
				img.save_png(path)
				print("[cam] picture -> %s" % path)
	if fails.is_empty():
		print("[cam] PASS")
	else:
		for f in fails:
			print("[cam] FAIL " + f)
	game.queue_free()
	await _frames(2)
	quit(0 if fails.is_empty() else 1)


func _check(spot: String, p: float) -> void:
	var cam: Camera3D = game.cam
	var pos := cam.global_position
	var floor_y: float = game._cam_floor(pos.x, pos.z)
	var look_y := -cam.global_basis.z.y
	var d: float = pos.distance_to(Vector3(game.P.x, game.P.y + 1.6, game.P.z))
	print("[cam] %s pitch=%.2f above_ground=%.2f look_up=%.2f dist=%.2f" % [spot, p, pos.y - floor_y, look_y, d])
	if pos.y < floor_y + 0.2:
		fails.append("%s pitch %.2f: camera under the ground" % [spot, p])
	if game.wd.in_crypt(game.P.x, game.P.z):
		var top: float = game.wd.CRY_Y + float(game.wd.cr.get("ceiling_h", 6.0))
		if pos.y > top - 0.3:
			fails.append("%s pitch %.2f: camera through the ceiling" % [spot, p])
	if p <= -0.4 and look_y < 0.3:
		fails.append("%s pitch %.2f: camera doesn't look up (%.2f)" % [spot, p, look_y])
	if d < 0.8:
		fails.append("%s pitch %.2f: camera inside the player (%.2f)" % [spot, p, d])
