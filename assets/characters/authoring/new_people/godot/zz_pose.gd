extends SceneTree
## fast close-ups, no world. tag= warm (sun) and dusk (crypt-like). 
const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
const CAST := [[false, 0.3, 1, "#d8a07a", "#6b3b22", "#526f9d", "run", 0.3], [false, 0.3, 0, "#a8724a", "#171311", "#76502f", "attack", 0.35], [false, 0.3, 0, "#d8a07a", "#2a1d14", "#76502f", "cast", 0.5],
	[true, 0.3, 0, "#d8a07a", "#6b3b22", "#4f86b8", "run", 0.3], [true, 0.3, 0, "#6f4a30", "#171311", "#5a4a2a", "attack", 0.35], [true, 0.3, 0, "#f0d3b6", "#c9a468", "#4f86b8", "cast", 0.5]]
var a := {"shots": "/tmp/look/face", "tag": "now", "mode": "face"}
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
	cam.fov = 9.6 if a.mode != "face" else 13.4
	cam.near = 0.05
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.56, 5.0), Vector3(0, 1.545, 0)) if a.mode == "face" else cam.look_at_from_position(Vector3(0, 1.4, 13.4), Vector3(0, 0.95, 0))
	root.msaa_3d = Viewport.MSAA_4X
	var i := 0
	for c in CAST:
		var m: Dictionary = models.make_human({"role": "villager", "female": c[0], "face_style": 0, "hair_style": 1, "beard_style": c[2], "skin": c[3], "hair": c[4], "_set": "guard",
			"parts": {"body": "naked_body_01"} if a.mode == "face" else {"body": "naked_body_01", "legs": "naked_legs_01", "feet": "naked_boots_01", "hands": "naked_gauntlets_S_01"}, "colors": {"eyes": c[5]}})
		var r: Node3D = m["root"]
		root.add_child(r)
		r.position = Vector3((i - 2.5) * (0.36 if a.mode == "face" else 0.95), 0.12 if c[0] else 0.0, 0)
		r.rotation.y = c[1] if a.mode == "face" else c[1] * (1.0 if absf(c[1]) != 0.75 else 4.18)
		print(m["roles"].keys())
		var an := str(m["roles"].get(c[6], m["roles"]["idle"]))
		m["anim"].play(an)
		m["anim"].seek(m["anim"].get_animation(an).length * float(c[7]), true)
		m["anim"].speed_scale = 0.0
		var sk: Skeleton3D = r.find_children("*", "Skeleton3D", true, false)[0]
		i += 1
		await process_frame
		var h: Vector3 = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("PT_Head"))).origin
		r.position += Vector3((i - 3.5) * (0.36 if a.mode == "face" else 0.95) - h.x, (1.55 if a.mode == "face" else h.y) - h.y, -h.z)
	for f in 5: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [a.shots, a.tag])
	quit(0)
