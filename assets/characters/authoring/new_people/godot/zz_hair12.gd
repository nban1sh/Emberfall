extends SceneTree
## fast close-ups, no world. tag= warm (sun) and dusk (crypt-like). 
const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
var CAST: Array = []
var a := {"shots": "/tmp/look/face", "tag": "now"}
func _initialize() -> void:
	for s in OS.get_cmdline_user_args(): a[s.get_slice("=", 0)] = s.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(a.shots)
	_run()
func _run() -> void:
	var art = ArtAssets.new()
	art.load_all()
	var models = Models.new()
	models.art = art
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#4d5348")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.70, 0.85)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 42, 0)
	sun.light_color = Color(1.0, 0.93, 0.80)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 8.0
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 14.0
	cam.near = 0.05
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.66, 2.3), Vector3(0, 1.60, 0))
	root.msaa_3d = Viewport.MSAA_4X
	var fem := str(a.get("sex", "male")) == "female"
	var list: Array = Array(str(a.get("list", "1,2,3,4,5,6,7,8,9,10,11,12")).split(","))
	var bl := str(a.get("mode", "hair")) == "beard"
	var cols := ["#7a3522", "#6b3b22", "#c9a468", "#8a5a30"]
	var NV := 3
	for kk in list.size():
		var k := kk % 8
		CAST.append([fem, 0, int(a.get("hair", "1")) if bl else int(list[kk]), int(list[kk]) if bl else 0, ["#e3b78f", "#d8a07a", "#c28760", "#f0d3b6", "#a8724a", "#6f4a30", "#e6bd98", "#b9805a"][k], cols[kk % 4]])
	var i := 0
	var sheet: Image = null
	for c in CAST:
		var m: Dictionary = models.make_human({"role": "villager", "female": c[0], "face_style": c[1], "hair_style": c[2], "beard_style": c[3], "skin": c[4], "hair": c[5], "_set": "guard",
			"parts": {"body": "naked_body_01"}, "colors": {"eyes": ["#526f9d", "#76502f", "#526e4b", "#6fa0c4", "#76502f", "#37302b", "#526e4b", "#8a7a3a"][i % 8]}})
		var r: Node3D = m["root"]
		root.add_child(r)
		r.position = Vector3(((i % 4) - 1.5) * 0.30, 0.12 if c[0] else 0.0, 0)
		r.rotation.y = float(a.get("turn", "0.12"))
		m["anim"].play(str(m["roles"]["idle"]))
		m["anim"].seek(0.0, true)
		m["anim"].speed_scale = 0.0
		var sk: Skeleton3D = r.find_children("*", "Skeleton3D", true, false)[0]
		i += 1
		await process_frame
		var h: Vector3 = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("PT_Head"))).origin
		r.position += Vector3(-h.x, 1.55 - h.y, -h.z)
		cam.fov = 13.0
		cam.look_at_from_position(Vector3(0, 1.66, 2.3), Vector3(0, 1.605, 0))
		for mi in r.find_children("*", "MeshInstance3D", true, false):
			for e in str(a.get("expr", "")).split(",", false):
				if mi.find_blend_shape_by_name(e) != -1: mi.set_blend_shape_value(mi.find_blend_shape_by_name(e), 1.0)
		for f in 3: await process_frame
		h = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("PT_Head"))).origin
		r.position += Vector3(-h.x, 1.55 - h.y, -h.z)
		for v in NV:
			r.rotation.y = [0.05, float(a.get("turn", "0.95")), 3.5][v]
			for f in 3: await process_frame
			await RenderingServer.frame_post_draw
			var im := root.get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			if sheet == null: sheet = Image.create(im.get_width() * CAST.size(), im.get_height() * NV, false, Image.FORMAT_RGB8)
			sheet.blit_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i((i - 1) * im.get_width(), v * im.get_height()))
		root.remove_child(r)
		r.queue_free()
	sheet.save_png("%s/%s.png" % [a.shots, a.tag])
	quit(0)
