extends SceneTree
## Pictures of the boss rooms with a fight going on, and what each room costs to draw on Medium
## (limits: about 450 + 300 shadow draws, 1.2M triangles in all). Needs a display:
##   xvfb-run -a godot --path . --resolution 1280x720 --script res://tests/boss_look.gd -- out=<folder> boss=gutmaw,skrag secs=9 phase=0
var main
var arg := {"out": "user://", "boss": "", "secs": "9", "phase": "0", "gfx": "Medium"}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		arg[a.get_slice("=", 0)] = a.get_slice("=", 1)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	root.disable_3d = true   # nothing to see until the player stands in the room
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await _frames(2)
	main.start_new("Tester", "#d5a074", "#2a1d14")
	main.gfx.current = arg["gfx"]
	main.apply_gfx()
	var fi = main.fights
	var P = main.P
	P.lv = main.combat.level_for_power(30)
	main.combat.init_player(P, main.combat.level_for_power(30), 0)
	P.max_hp = 99999.0
	for b in fi.arenas:
		if arg["boss"] != "" and not b in arg["boss"].split(","):
			continue
		var a: Dictionary = fi.arenas[b]
		fi._wipe_t = 0.0
		var p: Vector3 = main.wd.ct(float(a["inside"][0]), float(a["inside"][1]) - 2.0)
		P.x = p.x
		P.z = p.z
		P.face = PI
		main.yaw = 0.0
		await _frames(4)
		# run the fight ahead without drawing it, up to a moment with a mark on the floor
		var t := 0.0
		while t < 60.0:
			main.combat.tick(0.05)
			P.hp = P.max_hp
			P.dead = false
			main.hud.show_death(false)
			t += 0.05
			if t > 3.5 and not fi.active.is_empty():
				var m = fi.active[0]
				m.hp = minf(m.hp, m.max_hp * (float(fi.data[b]["phases"][int(arg["phase"])]["at"]) - 0.02))
				if t > float(arg["secs"]) and m.ex["st"]["marks"].any(func(w): return w["shown"] and float(w["t"]) > float(w["secs"]) * 0.35):
					break
		var hold: bool = main.is_processing()
		main.set_process(false)
		await _frames(1)
		main.set_process(hold)
		root.disable_3d = false
		root.scaling_3d_scale = 0.25
		await _frames(2)
		var sum := [0, 0, 0, 0]
		for k in 4:
			main.yaw = k * PI * 0.5
			await _frames(2)
			var vr := root.get_viewport_rid()
			var i := 0
			for ty in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]:
				for what in [RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME]:
					sum[i] += RenderingServer.viewport_get_render_info(vr, ty, what) / 4
					i += 1
		print("[look] %s floor %d: %d + %d shadow draws, %dk + %dk triangles" % [b, int(a["level"]), sum[0], sum[2], sum[1] / 1000, sum[3] / 1000])
		main.yaw = 0.0
		root.scaling_3d_scale = 1.0
		await _frames(2)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s_%s.png" % [arg["out"], b, arg["phase"]])
		root.disable_3d = true
		for m in fi.active.duplicate():
			fi.reset(m)
	quit(0)
