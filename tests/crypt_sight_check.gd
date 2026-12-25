extends SceneTree
## In the crypt the sun is off and the camera sees no further than the crypt needs (crypt.gd _dark): both save
## the graphics card work nobody can see. Checks that no floor has a longer view than that, that light and sight
## come back outside, and that the stone keeps its painting out of what corner shading draws first.
##   godot --headless --path . --script res://tests/crypt_sight_check.gd
const Crypt = preload("res://scripts/crypt.gd")
const CAMERA_BACK := 12.0   # the camera stands behind the player
var bad := 0


func _initialize() -> void:
	_run()


func _say(ok: bool, what: String) -> void:
	print("[sight] ", "ok   " if ok else "FAIL ", what)
	if not ok:
		bad += 1


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## The longest straight view over a floor's open tiles, in metres.
func _longest(wd, x0: int, x1: int) -> float:
	var best := 0
	for y in wd.CH:
		for x in range(x0, x1):
			if not wd.crypt_floor(x, y) or (wd.crypt_floor(x - 1, y) and wd.crypt_floor(x + 1, y) and wd.crypt_floor(x, y - 1) and wd.crypt_floor(x, y + 1)):
				continue   # the longest views start at a wall
			for k in 90:
				var step := Vector2.from_angle(k * PI / 45.0) * 0.5
				var p := Vector2(x + 0.5, y + 0.5)
				var n := 0
				while wd.crypt_floor(int(p.x), int(p.y)):
					p += step
					n += 1
				best = maxi(best, n)
	return best * 0.5 * wd.C


func _run() -> void:
	var g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	await _frames(3)
	g.start_new("T", "#d5a074", "#2a1d14")
	await _frames(5)
	var out_x: float = g.P.x
	var out_z: float = g.P.z
	var far_out: float = g.gfx.view_distance + 80.0
	_say(g.sky.sun.visible and is_equal_approx(g.cam.far, far_out), "outside the sun is on and the view is %d m" % g.cam.far)
	for li in g.wd.cr["level_info"]:
		var m := _longest(g.wd, int(li["x"]), int(li["x"]) + int(li["w"]))
		_say(m + CAMERA_BACK <= Crypt.FARTHEST, "%s: longest view %d m" % [li["name"], m])
	var st: Array = g.wd.cr["level_info"][0]["start"]
	var p: Vector3 = g.wd.ct(float(st[0]), float(st[1]))
	g.P.x = p.x
	g.P.z = p.z
	while g.sky.under < 1.0:
		await process_frame
	await _frames(2)
	_say(not g.sky.sun.visible and g.cam.far <= Crypt.FARTHEST, "in the crypt the sun is off and the view is %d m" % g.cam.far)
	g.apply_gfx()   # changing the graphics setting down there
	await _frames(2)
	_say(not g.sky.sun.visible and g.cam.far <= Crypt.FARTHEST, "and still after a change of graphics")
	g.P.x = out_x
	g.P.z = out_z
	while g.sky.under > 0.0:
		await process_frame
	await _frames(2)
	_say(g.sky.sun.visible and is_equal_approx(g.cam.far, g.gfx.view_distance + 80.0), "outside again both are back")
	for f in ["crypt_wall", "crypt_floor"]:
		var code := FileAccess.get_file_as_string("res://assets/shaders/%s.gdshader" % f)
		_say(code.contains("crypt_stone_light.gdshaderinc") and not code.contains("NORMAL =") and code.count("ROUGHNESS =") == 1, f + " leaves its painting out of the first drawing")
	print("[sight] ", "PASS" if bad == 0 else "FAIL")
	quit(0 if bad == 0 else 1)
