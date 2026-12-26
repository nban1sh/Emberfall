extends SceneTree
## Pictures of Mother Wrack through her fight: weeping on the floor, risen, each way she moves, among her
## echoes and staggered. Needs a display:
##   xvfb-run -a godot --path . --resolution 960x720 --fixed-fps 20 --script res://tests/wrack_look.gd -- out=<folder> [only=hover,swoop] [gfx=Low]
## "film=1": instead every frame of a rush and a dive from the game's own camera, for a clip.
var main
var cam: Camera3D
var m
var arg := {"out": "user://", "gfx": "Medium", "only": ""}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		arg[a.get_slice("=", 0)] = a.get_slice("=", 1)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		main.P.hp = main.P.max_hp
		if m != null and m.ex.has("st"):
			m.ex["st"]["gap"] = 99.0       # she does only what she is told
			m.swing = 99.0


## A picture of her: from is where the camera is, seen from her front; y how high it looks. from null: the game's own view.
func _shot(name: String, from = null, y := 1.6) -> void:
	if arg["only"] != "" and not name in arg["only"].split(","):
		return
	var at: Vector3 = m.m["root"].global_position
	main.hud.game_box.visible = from == null
	if from != null:
		cam.global_position = at + (from as Vector3).rotated(Vector3.UP, m.face)
		cam.look_at(at + Vector3(0, y, 0))
		cam.make_current()
	else:
		main.cam.make_current()
	root.disable_3d = false
	main.set_process(false)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [arg["out"], name], 0.92)
	main.set_process(true)
	root.disable_3d = true


func _to(secs: float) -> void:
	await _frames(int(secs * 20.0))


func _run() -> void:
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.start_new("Tester", "#d5a074", "#2a1d14")
	main.gfx.current = arg["gfx"]
	main.apply_gfx()
	cam = Camera3D.new()
	cam.fov = 36
	root.add_child(cam)
	var fi = main.fights
	var P = main.P
	main.combat.init_player(P, main.combat.level_for_power(30), 0)
	P.max_hp = 99999.0
	var a: Dictionary = fi.arenas["mother_wrack"]
	var p: Vector3 = main.wd.ct(float(a["inside"][0]), float(a["inside"][1]) + 3.0)
	P.x = p.x
	P.z = p.z
	P.face = PI
	main.yaw = 0.0
	await _frames(20)
	for e in main.combat.mobs:
		if e.mob_type == "mother_wrack":
			m = e
	await _frames(30)
	await _shot("weep", Vector3(0.9, 1.5, 4.4), 0.9)
	await _shot("weep_side", Vector3(4.2, 1.2, 1.5), 0.9)
	p = main.wd.ct(float(a["inside"][0]), float(a["inside"][1]) - 2.5)
	P.x = p.x
	P.z = p.z
	await _frames(3)
	if fi.active.is_empty():
		print("[film] FAIL no fight")
		quit(1)
		return
	await _to(2.0)
	await _shot("rise", Vector3(0.9, 1.2, 5.6), 1.6)
	await _to(2.6)
	var st: Dictionary = m.ex["st"]
	st["cds"] = {}
	if arg.has("film"):
		await _film(fi, st)
		quit(0)
		return
	m.x = P.x + 1.0
	m.z = P.z - 6.5
	await _to(0.8)
	await _shot("game_hover")
	await _shot("hover", Vector3(0.9, 1.4, 5.6), 1.6)
	await _shot("hover_face", Vector3(0.7, 1.9, 3.0), 1.95)
	await _shot("hover_back", Vector3(-1.5, 1.6, -5.6), 1.4)
	for mv in [["swoop", 0.8, "swoop_draw"], ["swoop", 0.45, "swoop"], ["dive", 0.35, "sink"], ["dive", 1.6, "erupt"], ["slash", 0.8, "slash"], ["wail", 2.2, "wail"]]:
		if mv[2] in ["swoop_draw", "sink", "slash", "wail"]:
			st.erase("cur")
			m.x = P.x + 0.5
			m.z = P.z - (9.0 if mv[0] != "slash" else 3.5)
			await _to(1.0)
			fi._begin(m, st, P, mv[0])
		await _to(mv[1])
		if mv[2] == "erupt":
			while st.has("cur") and float(m.ex["lift"]) < 0.9:
				await _frames(1)
		await _shot(mv[2], Vector3(3.6, 1.6, 4.4), 1.4)
		await _shot("game_" + mv[2])
		if mv[2] in ["swoop", "erupt", "slash", "wail"]:
			while st.has("cur"):
				await _frames(1)
	m.hp = m.max_hp * 0.68
	await _to(1.5)
	await _shot("mourn", Vector3(0.9, 1.4, 5.0), 1.5)
	await _shot("game_mourn")
	m.hp = m.max_hp * 0.6
	await _to(1.5)
	await _shot("stagger", Vector3(0.9, 1.6, 4.6), 0.9)
	quit(0)


func _film(fi, st: Dictionary) -> void:
	var i := 0
	main.cam.make_current()
	root.disable_3d = false
	m.x = main.P.x + 1.0
	m.z = main.P.z - 8.0
	for mv in ["swoop_2", "dive"]:
		await _to(0.5)
		fi._begin(m, st, main.P, mv)
		while st.has("cur"):
			await _frames(1)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg("%s/f%03d.jpg" % [arg["out"], i], 0.9)
			i += 1
