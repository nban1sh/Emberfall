extends SceneTree
## The same question as gait_check.gd, in the real game: starts a new character, presses the movement keys
## and measures how fast the planted foot goes over the ground. Headless, about a minute:
##   godot --headless --fixed-fps 60 --path . --script res://tests/gait_play_check.gd
## "-- tile=60,40" runs somewhere else.

const SLIDE := 0.16
# name, keys, with the right mouse button held (the body faces the camera's way)
const RUNS := [["W", [KEY_W], false], ["A", [KEY_A], false], ["D", [KEY_D], false], ["W and A", [KEY_W, KEY_A], false], ["W and A, mouse", [KEY_W, KEY_A], true],
	["W and D, mouse", [KEY_W, KEY_D], true], ["S", [KEY_S], false], ["S and A", [KEY_S, KEY_A], false], ["S and D, mouse", [KEY_S, KEY_D], true]]
const FRAMES := 80
const FROM := 25          # the first frames are the change of direction

var main
var sk: Skeleton3D
var f := 0
var run := -1
var t := 0
var home := Vector2.ZERO
var rows := []
var bad := 0
var seen := {}


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _press(keys: Array, down: bool) -> void:
	for k in keys:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		Input.parse_input_event(e)


func _mouse(down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_RIGHT
	e.pressed = down
	e.position = Vector2(400, 300)
	Input.parse_input_event(e)


func _next() -> void:
	if run >= 0:
		_press(RUNS[run][1], false)
		if RUNS[run][2]:
			_mouse(false)
		_judge()
	run += 1
	t = 0
	rows.clear()
	if run >= RUNS.size():
		print("[gait] ", "passed" if bad == 0 else "%d failed" % bad)
		quit(0 if bad == 0 else 1)
		return
	main.P.x = home.x
	main.P.z = home.y
	_press(RUNS[run][1], true)
	if RUNS[run][2]:
		_mouse(true)


func _judge() -> void:
	var got := []
	var low := INF
	var way := Vector3.ZERO
	for r in rows:
		low = minf(low, minf(r["l"].y, r["r"].y))
	for i in range(1, rows.size()):
		way += (rows[i]["at"] - rows[i - 1]["at"]) * 60.0 / (rows.size() - 1)
		for s in ["l", "r"]:
			if maxf(rows[i][s].y, rows[i - 1][s].y) < low + 0.03:
				var d: Vector3 = rows[i][s] - rows[i - 1][s]
				got.append(Vector2(d.x, d.z).length() * 60.0)
	got.sort()
	var sp := Vector2(way.x, way.z).length()
	var slide: float = got[got.size() / 2] if not got.is_empty() else 99.0
	var ok := slide <= sp * SLIDE and sp > 2.0
	if not ok:
		bad += 1
	var g = main.P.m["gait"]
	print("[gait] %-15s %.1f m/s, planted foot slides %.2f; going %d degrees from where the body faces, legs turned %d %s" % [RUNS[run][0], sp, slide, int(rad_to_deg(g.heading)), int(rad_to_deg(g._yaw)), "" if ok else "FAIL"])


func _process(_d: float) -> bool:
	f += 1
	if f == 10:
		main.start_new("Tester", "#d5a074", "#2a1d14")
		main.P.hp = 1.0e9
		main.P.max_hp = 1.0e9
		sk = main.P.m["root"].find_children("*", "Skeleton3D", true, false)[0]
		var tile := Vector2(main.P.x, main.P.z)
		for a in OS.get_cmdline_user_args():
			if str(a).begins_with("tile="):
				var n := str(a).trim_prefix("tile=").split(",")
				var p: Vector3 = main.wd.tw(float(n[0]), float(n[1]))
				tile = Vector2(p.x, p.z)
		home = _open_ground(tile)
		sk.skeleton_updated.connect(func():
			for s in [["l", "PT_LeftToe"], ["r", "PT_RightToe"]]:
				seen[s[0]] = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(s[1])).origin)
	if f == 20:
		_next()
	elif f > 20 and run < RUNS.size():
		t += 1
		if RUNS[run][2]:
			main.dragging = true
			main.P.face = main.yaw + PI
		if t > FROM and seen.size() == 2:
			var r := seen.duplicate()
			var at: Vector3 = main.P.m["root"].position
			for s in ["l", "r"]:
				r[s].y -= at.y          # up and down hill
			r["at"] = at
			rows.append(r)
		if t >= FRAMES:
			_next()
	return false


## The nearest spot with 12 metres clear all round.
func _open_ground(near: Vector2) -> Vector2:
	for ring in 60:
		for k in 16:
			var c := near + Vector2.from_angle(TAU * k / 16.0) * ring * 3.0
			var clear := true
			for d in 16:
				for m in [2.0, 4.0, 6.0, 8.0, 10.0, 12.0]:
					var q := c + Vector2.from_angle(TAU * d / 16.0) * float(m)
					if not main.wd.walkable(q.x, q.y, 0.4) or main.wd.tile_at(q.x, q.y) == main.wd.WA:
						clear = false
						break
				if not clear:
					break
			if clear:
				return c
	return near
