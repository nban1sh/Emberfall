extends SceneTree
## Films a boss's chains, frame by frame, for a clip: Keeper Hollis letting his fall (Lock Down), or with
## "boss=gaoler move=pull far=14" Brannoc's hook ("move=spin far=3" his Chain Storm). Needs a display:
##   xvfb-run -a godot --path . --resolution 960x540 --fixed-fps 15 --script res://tests/chain_film.gd -- out=<folder>
## "still=1": only one picture of him close up, one before the blow and one as it lands.
var main
var arg := {"out": "user://", "gfx": "Medium", "boss": "keeper_hollis", "move": "slam", "far": "5", "secs": "4.4", "at": ""}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		arg[a.get_slice("=", 0)] = a.get_slice("=", 1)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await _frames(2)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [arg["out"], name], 0.92)


func _run() -> void:
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await _frames(2)
	main.start_new("Tester", "#d5a074", "#2a1d14")
	main.gfx.current = arg["gfx"]
	main.apply_gfx()
	var fi = main.fights
	var P = main.P
	main.combat.init_player(P, main.combat.level_for_power(30), 0)
	var a: Dictionary = fi.arenas[arg["boss"]]
	var p: Vector3 = main.wd.ct(float(a["inside"][0]), float(a["inside"][1]) - 2.5)
	P.x = p.x
	P.z = p.z
	P.face = PI
	main.yaw = 0.0
	await _frames(4)
	var t := 0.0
	while t < 4.0:
		main.combat.tick(0.05)
		P.max_hp = 99999.0
		P.hp = P.max_hp
		t += 0.05
	if fi.active.is_empty():
		print("[film] FAIL no fight")
		quit(1)
		return
	var m = fi.active[0]
	var st: Dictionary = m.ex["st"]
	for w in st["marks"]:
		fi._drop(w)
	st["marks"].clear()
	st.erase("cur")
	st["intro"] = 0.0
	st["gap"] = 99.0
	m.swing = 99.0
	m.x = P.x + 1.5
	m.z = P.z - float(arg["far"])
	m.face = 0.0
	main.set_process(true)
	root.disable_3d = false
	main.combat.tick(0.02)
	await _frames(3)
	print("[film] chains ", fi.chains.values().map(func(c): return [c.rows[0].size(), c.rows[1].size(), c._mesh.surface_get_array_len(0) / 3]))
	var i := 0
	if arg.has("still"):
		var cam := Camera3D.new()
		cam.fov = 32
		root.add_child(cam)
		main.hud.game_box.visible = false
		await _frames(20)
		var body: Node3D = m.m["root"]
		for v in [] if arg["at"] != "" else [[Vector3(1.3, 1.7, 6.2), 1.45], [Vector3(-0.8, 2.3, 3.2), 2.0], [Vector3(-2.5, 2.2, -5.5), 1.45]]:
			cam.position = body.global_position + Vector3(v[0]).rotated(Vector3.UP, m.face)
			cam.look_at(body.global_position + Vector3(0, v[1], 0))
			cam.make_current()
			await _shot("close_%d" % i)
			i += 1
		main.hud.game_box.visible = true
		cam.queue_free()
		main.cam.make_current()
	fi._begin(m, st, P, arg["move"])
	# from here the game runs itself, one step a picture (--fixed-fps)
	var wait: Array = [0.5, 1.4, 1.62, 2.75]
	if arg["at"] != "":      # "at=0.5,1.2": the moments to take with still=1
		wait = Array(arg["at"].split(",")).map(func(x): return float(x))
	var from := float(st["t"])
	i = 0
	while true:
		await process_frame
		P.hp = P.max_hp
		t = float(m.ex["st"]["t"]) - from if m.ex.has("st") else 99.0
		if t > float(arg["secs"]) or (arg.has("still") and wait.is_empty()):
			break
		if arg.has("still"):
			if t < wait[0]:
				continue
			wait.pop_front()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/f%03d.jpg" % [arg["out"], i], 0.92)
		i += 1
	quit(0)
