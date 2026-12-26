extends SceneTree
## The comfort settings: the camera shake switch and the danger colors, in Settings, in the settings file
## and on everything that marks danger. Prints [comfort] lines; exit code 1 if something fails.
##   godot --headless --path . --script res://tests/comfort_check.gd
## "-- shots=<folder>" (needs a display) also saves the Settings window and one boss mark in every set of colors.
const Comfort = preload("res://scripts/comfort.gd")
var main
var cb
var hud
var fails := 0
var shots := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
	root.size = Vector2i(1280, 720)
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	print("[comfort] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _same(a: Color, b: Color) -> bool:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length() < 0.01


func _shot(nm: String, world := true) -> void:
	if shots == "":
		return
	root.disable_3d = not world
	await _frames(4)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [shots, nm])
	root.disable_3d = true


## The colors a boss's mark, a safe spot, a pool, an elite's circle and a creature's slam are drawn in.
func _drawn(m) -> Dictionary:
	var got := {}
	var fi = main.fights
	var w := {"mk": {"shape": "circle", "radius": 3.0, "color": "#6f9dff"}, "x": m.x, "z": m.z, "face": 0.0, "pts": [], "arena": {}}
	fi._draw(m, w)
	got["mark"] = w["mat"].get_shader_parameter("col")
	w["node"].queue_free()
	w["mk"] = {"shape": "safe", "radius": 3.0}
	w["pts"] = [Vector2(m.x, m.z)]
	fi._draw(m, w)
	got["safe"] = w["mat"].get_shader_parameter("col")
	w["node"].queue_free()
	main.elites._circle(m, "volatile")
	main.elites.tick_circles(0.01)
	got["elite"] = main.elites.circles[-1]["mat"].albedo_color
	got["blow"] = main.elites.circles[-1]["col"]
	main.elites.clear()
	m.ex["mv_cur"] = {}
	cb._move_begin(m, main.P, {"kind": "slam", "radius": 3.0})
	got["slam"] = m.ex["mv_cur"]["ring"].mesh.material.albedo_color
	cb._move_end(m)
	return got


func _run() -> void:
	await _frames()
	main.start_new("Tester", "#d5a074", "#2a1d14")
	await _frames()
	cb = main.combat
	hud = main.hud
	var P = main.P
	main.set_process(false)
	var file := FileAccess.get_file_as_string(main.SETTINGS_PATH)

	# ---- the shake
	Comfort.from_save({})
	main.shake_amt = 0.0
	main.shake(0.2)
	_ok(is_equal_approx(main.shake_amt, 0.2), "the camera shakes unless told not to")
	hud.settings._toggle_shake()
	_ok(main.shake_amt == 0.0, "switching it off stops a shake that is under way")
	main.shake(0.2)
	_ok(main.shake_amt == 0.0 and hud.settings.shake_btn.text.ends_with("Off"), "and the next ones")
	Comfort.shake = true
	main._load_settings()
	_ok(not Comfort.shake, "the settings file remembers it")
	hud.settings._toggle_shake()

	# ---- the colors
	var m = cb.mobs.filter(func(x): return not x.dead and not main.wd.in_crypt(x.x, x.z))[0]
	P.x = m.x + 1.0
	P.z = m.z
	var was := _drawn(m)
	_ok(_same(was["mark"], Color(1.0, 0.27, 0.12).lerp(Color("#6f9dff"), 0.45)) and _same(was["safe"], Color("#ffd070"))
		and _same(was["elite"], Color("#b6ff3a")) and _same(was["slam"], Color(1.0, 0.25, 0.15)), "the standard colors are the ones the game always had")
	for id in ["red_green", "blue_yellow"]:
		hud.settings._next_colors()
		_ok(Comfort.colors == id, "the button goes on to " + id)
		var got := _drawn(m)
		var d := Comfort.color("danger")
		_ok(_same(got["mark"], d) and _same(got["elite"], d) and _same(got["slam"], d), id + ": every danger has the one color")
		_ok(_same(got["safe"], Comfort.color("safe")), id + ": the safe spots have theirs")
		_ok(_same(got["blow"], was["blow"]), id + ": the blow itself looks as it always did")
		Comfort.colors = "standard"
		main._load_settings()
		_ok(Comfort.colors == id and hud.settings.patches["danger"].color == d, id + ": the settings file remembers it")
	hud.settings._next_colors()
	_ok(Comfort.colors == "standard", "and round to the standard ones")
	Comfort.from_save({"colors": "nonsense"})
	_ok(Comfort.colors == "standard", "an unknown choice in the file is the standard one")

	if shots != "":
		await _pictures()
	Comfort.from_save({})
	if file == "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.SETTINGS_PATH))
	else:
		FileAccess.open(main.SETTINGS_PATH, FileAccess.WRITE).store_string(file)
	print("[comfort] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


## The same moment in every set of colors: a boss's mark the player stands in, and a circle of light.
func _pictures() -> void:
	var P = main.P
	var fi = main.fights
	for id in Comfort.SETS:
		Comfort.colors = id
		hud.settings.refresh()
		hud.open_panel("settings") if hud.has_method("open_panel") else hud.toggle_panel("settings")
		await _shot("settings_" + id, false)
		hud.close_panels()
	paused = false
	var a: Dictionary = fi.arenas["bonecaller"]
	var p: Vector3 = main.wd.ct(float(a["inside"][0]), float(a["inside"][1]) - 2.0)
	P.x = p.x
	P.z = p.z
	P.face = PI
	P.max_hp = 99999.0
	P.hp = P.max_hp
	main.yaw = 0.0
	main.set_process(true)
	await _frames(4)
	for i in 100:
		if fi.busy():
			break
		cb.tick(0.05)
	main.set_process(false)
	var m = cb.mobs.filter(func(x): return x.mob_type == "bonecaller")[0]
	P.target = m
	for id in Comfort.SETS:
		Comfort.colors = id
		var made := []
		for mk in [[{"shape": "circle", "radius": 3.0, "mult": 1.0, "color": "#6f9dff"}, P.x, P.z], [{"shape": "safe", "radius": 2.2}, P.x + 4.5, P.z - 2.0]]:
			var w := {"mk": mk[0], "x": mk[1], "z": mk[2], "face": 0.0, "pts": [Vector2(mk[1], mk[2])], "arena": {}}
			fi._draw(m, w)
			w["mat"].set_shader_parameter("prog", 0.6)
			made.append(w)
		cb.update_ring() if cb.has_method("update_ring") else cb.tick(0.0)
		fi.warning.now = {"name": "Grave Bolt", "text": "Step out of the circle!", "in": true, "left": 0.8, "all": 1.6}
		fi.warning._edge = 0.6
		fi.warning.queue_redraw()
		await _shot("fight_" + id)
		for w in made:
			w["node"].queue_free()
	hud.toggle_panel("settings")
