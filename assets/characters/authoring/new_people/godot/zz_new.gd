extends SceneTree
## fast close-ups, no world. tag= warm (sun) and dusk (crypt-like). 
const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
const CAST := [[false, 0.0, 1, "#d8a07a", "#6b3b22", "#526f9d"], [false, 0.75, 0, "#d8a07a", "#6b3b22", "#526f9d"], [false, -0.6, 0, "#a8724a", "#171311", "#76502f"],
	[true, 0.0, 0, "#d8a07a", "#6b3b22", "#4f86b8"], [true, 0.75, 0, "#d8a07a", "#6b3b22", "#4f86b8"], [true, -0.6, 0, "#6f4a30", "#171311", "#5a4a2a"]]
const MOVES := ["", "Smile_01", "Angry_01", "Angry_01,Jaw_Open", "Blink", "Brow_Up"]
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
	cam.fov = 9.6 if a.mode == "body" else 11.6
	cam.near = 0.05
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.60, 5.0), Vector3(0, 1.575, 0)) if a.mode != "body" else cam.look_at_from_position(Vector3(0, 1.2, 13.4), Vector3(0, 0.88, 0))
	if a.mode == "moves": cam.fov = 10.6
	root.msaa_3d = Viewport.MSAA_4X
	var i := 0
	var cast := CAST.duplicate()
	if a.mode == "moves":
		cast = []
		for f in [false, true]:
			for k in 6: cast.append([f, 0.12, 0, "#d8a07a", "#6b3b22", "#3f86c0" if f else "#5a4430"])
	for c in cast:
		var m: Dictionary = models.make_human({"role": "villager", "female": c[0], "face_style": 0, "hair_style": 1, "beard_style": c[2], "skin": c[3], "hair": c[4], "_set": "guard",
			"parts": {"body": "naked_body_01"} if a.mode != "body" else {"body": "naked_body_01", "legs": "naked_legs_01", "feet": "naked_boots_01", "hands": "naked_gauntlets_S_01"}, "colors": {"eyes": c[5]}})
		var r: Node3D = m["root"]
		root.add_child(r)
		r.position = Vector3((i - 2.5) * (0.36 if a.mode != "body" else 0.95), 0.12 if c[0] else 0.0, 0)
		r.rotation.y = c[1] if a.mode != "body" else c[1] * (1.0 if absf(c[1]) != 0.75 else 4.18)
		m["anim"].play(str(m["roles"]["idle"]))
		m["anim"].seek(0.0, true)
		m["anim"].speed_scale = 0.0
		if a.mode == "moves":
			for mi in r.find_children("*", "MeshInstance3D", true, false):
				if not (str(mi.name).begins_with("head_") or str(mi.name).begins_with("hair_male") or str(mi.name).begins_with("hair_fem")): mi.visible = false
				for k in str(MOVES[i % 6]).split(",", false):
					var b: int = mi.find_blend_shape_by_name(k)
					if b >= 0: mi.set_blend_shape_value(b, 1.0)
		var sk: Skeleton3D = r.find_children("*", "Skeleton3D", true, false)[0]
		i += 1
		for w in 3: await process_frame
		var h: Vector3 = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("PT_Head"))).origin
		r.position += Vector3((i - 3.5) * (0.36 if a.mode != "body" else 0.95) - h.x, (1.55 if a.mode != "body" else h.y) - h.y, -h.z)
		if a.mode == "moves": r.position += Vector3((-6 * 0.36 if i > 6 else 0.0), (0.19 if i <= 6 else -0.21), 0)
	for f in 5: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [a.shots, a.tag])
	quit(0)
