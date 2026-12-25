extends SceneTree
## Pictures of crypt floors from where a player would stand, and what each view costs to draw.
## Needs a display:
##   xvfb-run -a godot --path . --resolution 1280x720 --script res://tests/crypt_views.gd -- out=<folder> at=1239,82,180;1217,45,90 lit=1
## ui=0 leaves the interface and name tags out. open=1 shows the stairs down as they are once their bosses have fallen.
## at: tile x, tile y and the way the player faces (0 = down the map, 180 = up it), one picture each.
var main
var arg := {"out": "user://", "at": "1239,82,180", "gfx": "Medium", "lit": "1", "back": "7", "ui": "1", "open": "0"}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		arg[a.get_slice("=", 0)] = a.get_slice("=", 1)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await _frames(2)
	main.start_new("Tester", "#d5a074", "#2a1d14")
	main.gfx.current = arg["gfx"]
	main.apply_gfx()
	var P = main.P
	P.lv = main.combat.level_for_power(36)
	main.combat.init_player(P, main.combat.level_for_power(36), 0)
	P.max_hp = 99999.0
	P.hp = P.max_hp
	var i := 0
	for s in str(arg["at"]).split(";"):
		var v := s.split(",")
		var p: Vector3 = main.wd.ct(float(v[0]), float(v[1]))
		P.x = p.x
		P.z = p.z
		P.face = deg_to_rad(float(v[2]))
		main.yaw = P.face + PI
		await _frames(6)
		if arg["lit"] == "1" and main.crypt.cb != null:
			for b in main.crypt.cb.beacons:
				if not b["lit"]:
					main.crypt.deep["lit"].append(str(b["id"]))
			main.crypt._beacons()
		if arg["open"] == "1":
			for q in main.wd.cr["stairs"]:
				if q.has("sealed_by") and not main.crypt.deep["seals"].has(str(q["sealed_by"])):
					main.crypt.deep["seals"].append(str(q["sealed_by"]))
		root.disable_3d = false
		root.scaling_3d_scale = 0.25   # small while everything settles, then one frame at full size
		await _frames(6)
		main.set_process(false)
		root.scaling_3d_scale = 1.0
		await _frames(2)
		var vr := root.get_viewport_rid()
		var n: Array = []
		for ty in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]:
			for what in [RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME]:
				n.append(RenderingServer.viewport_get_render_info(vr, ty, what))
		print("[look] %s: %d + %d shadow draws, %dk + %dk triangles" % [s, n[0], n[2], n[1] / 1000, n[3] / 1000])
		if arg["ui"] == "0":   # the picture alone
			for c in root.find_children("*", "CanvasLayer", true, false):
				c.visible = false
			for l in root.find_children("*", "Label3D", true, false):
				l.visible = false
			await _frames(1)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/crypt_%d.png" % [arg["out"], i])
		main.set_process(true)
		root.disable_3d = true
		i += 1
	quit(0)
