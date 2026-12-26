extends SceneTree
## Six heads close up on a plain ground, three men and three women.
##   xvfb-run -a godot --path . --resolution 2000x640 --script res://tests/faces_look.gd -- shots=<folder> tag=<name>
const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
const CAST := [[false, 0, 1, 1, "#e3b78f", "#7a3522"], [false, 1, 2, 5, "#a8724a", "#171311"], [false, 7, 6, 0, "#c28760", "#2a1d14"],
	[true, 0, 3, 0, "#f0d3b6", "#d6b878"], [true, 3, 5, 0, "#6f4a30", "#171311"], [true, 5, 7, 0, "#d5a074", "#452a19"]]
var a := {"shots": "user://faces", "tag": "faces"}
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
	var i := 0
	for c in CAST:
		var m: Dictionary = models.make_human({"role": "villager", "female": c[0], "face_style": c[1], "hair_style": c[2], "beard_style": c[3], "skin": c[4], "hair": c[5], "_set": "guard",
			"parts": {"body": "naked_body_01"}, "colors": {"eyes": ["#526f9d", "#76502f", "#526e4b", "#6fa0c4", "#37302b", "#8a7a3a"][i]}})
		var r: Node3D = m["root"]
		root.add_child(r)
		r.position = Vector3((i - 2.5) * 0.285, 0.12 if c[0] else 0.0, 0)
		r.rotation.y = 0.12
		m["anim"].play(str(m["roles"]["idle"]))
		m["anim"].seek(0.0, true)
		m["anim"].speed_scale = 0.0
		var sk: Skeleton3D = r.find_children("*", "Skeleton3D", true, false)[0]
		i += 1
		await process_frame
		var h: Vector3 = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("PT_Head"))).origin
		r.position += Vector3((i - 3.5) * 0.285 - h.x, 1.55 - h.y, -h.z)
	for f in 5: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [a.shots, a.tag])
	quit(0)
