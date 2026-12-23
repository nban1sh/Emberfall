extends SceneTree
## Close-up pictures of the crypt's props (assets/crypt/decor), a dozen to a sheet, under torch light.
## Run it with a window:
##   xvfb-run -a godot --path . --resolution 1600x900 --script res://tests/crypt_props_look.gd
## Options after "--": "theme=barrow" (gaol deep vault), "out=<folder>", "names=skull,barrel" for only those.
## Saves <out>/props_<theme>_<sheet>.png.

const Decor = preload("res://scripts/crypt_decor.gd")
const COLS := 4
const ROWS := 3
const NAMES := ["skull", "bones_a", "bones_b", "bone_heap", "remains", "barrel", "barrel_broken", "crate", "sacks", "bucket", "ball_chain", "cot",
	"sarcophagus", "sarcophagus_open", "coffin_wood", "coffin_open", "grave_a", "grave_b", "grave_c", "grave_d", "grave_plot", "stele", "grave_goods", "candelabra",
	"urn_a", "urn_b", "urn_c", "urn_broken", "candles_b", "brazier", "chair", "bench", "table_mess", "weapon_rack", "rack", "iron_maiden"]


func _initialize() -> void:
	_run()


func _run() -> void:
	var opt := {"theme": "barrow", "out": OS.get_user_data_dir(), "names": ",".join(NAMES)}
	for a in OS.get_cmdline_user_args():
		opt[a.get_slice("=", 0)] = a.get_slice("=", 1)
	var decor = Decor.new()
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#15120f")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#8088a0")
	env.environment.ambient_light_energy = 0.55
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	root.add_child(env)
	for l in [[Vector3(-35, 40, 0), Color("#ffc890"), 2.2], [Vector3(-20, -140, 0), Color("#6f86c0"), 0.5]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = l[0]
		sun.light_color = l[1]
		sun.light_energy = l[2]
		sun.shadow_enabled = l[2] > 1.0
		root.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = float(ROWS)
	cam.rotation_degrees.x = -22
	cam.position = cam.basis.z * 20.0
	cam.current = true
	root.add_child(cam)
	var names: PackedStringArray = opt["names"].split(",")
	var sheet := 0
	while sheet * COLS * ROWS < names.size():
		var h := Node3D.new()
		root.add_child(h)
		for i in COLS * ROWS:
			var k := sheet * COLS * ROWS + i
			if k >= names.size():
				break
			var m: Mesh = decor.mesh(names[k], opt["theme"])
			if m == null:
				continue
			# every prop fills its square of the sheet, turned a little so two sides show
			var box := m.get_aabb()
			var mi := MeshInstance3D.new()
			mi.mesh = m
			var b := Basis(Vector3.UP, 0.5).scaled(Vector3.ONE * 1.0 / maxf(box.size.length() * 0.8, 0.01))
			var at := cam.basis * Vector3((i % COLS - (COLS - 1) * 0.5) * 1.3, ((ROWS - 1) * 0.5 - i / COLS) * 1.0, 0)
			mi.transform = Transform3D(b, at - b * box.get_center())
			h.add_child(mi)
		for f in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/props_%s_%d.png" % [opt["out"], opt["theme"], sheet])
		print("[look] sheet ", sheet)
		h.queue_free()
		sheet += 1
	quit(0)
