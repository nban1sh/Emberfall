extends SceneTree
## Pictures of the crypt's chests as crypt_builder.gd stands them: shut, then open.
## Run it with a window:
##   xvfb-run -a godot --path . --resolution 1600x600 --script res://tests/crypt_chests_look.gd
## Options after "--": "out=<folder>". Saves <out>/chests_<0 to 3>.png: each section's own, then hidden and cursed.
const Decor = preload("res://scripts/crypt_decor.gd")
const Secrets = preload("res://scripts/crypt_secrets.gd")
const Builder = preload("res://scripts/crypt_builder.gd")
const SHEETS := [["barrow", "gaol", "deep", "court"], ["vault", "treasure", "cursed"]]


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var out := OS.get_user_data_dir()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.get_slice("=", 1)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#15120f")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#8088a0")
	env.environment.ambient_light_energy = 0.55
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 35, 0)
	sun.light_color = Color("#ffc890")
	sun.light_energy = 2.2
	sun.shadow_enabled = true
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 26
	cam.position = Vector3(0, 3.6, 8.0)
	cam.current = true
	root.add_child(cam)
	cam.look_at_from_position(cam.position, Vector3(0, 0.45, 0))
	var wb = load("res://scripts/world_builder.gd").new()
	for i in SHEETS.size() * 2:
		var h := Node3D.new()
		root.add_child(h)
		wb.root = h
		var b = Builder.new()
		b.wb = wb
		b.root = h
		b.decor = Decor.new()
		b.decor.cb = b
		for k in SHEETS[i / 2].size():
			var kind: String = SHEETS[i / 2][k]
			b.theme = kind if Secrets.DRESS.has(kind) else "barrow"
			var c: Node3D = b._crypt_chest(Vector3((k - 1.5) * 1.75, 0, 0), 0.45, not Secrets.DRESS.has(kind), kind)
			if i % 2 == 1:
				c.get_meta("lid").rotation.x = Builder.LID_OPEN
				c.get_meta("coins").visible = true
			elif kind == "cursed":
				c.add_child(Secrets._chains(b))
		for f in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/chests_%d.png" % [out, i])
		print("[look] sheet ", i)
		h.queue_free()
	quit(0)
