extends SceneTree
## Pictures of the same four spots on each graphics preset, for checking lighting bugs
## (white flares on High, black models on Low). Run it with a window, on Forward+:
##   xvfb-run -a godot --path . --resolution 1280x720 --script res://tests/gfx_look.gd -- High
## Options after "--": one preset (Low Medium High), "at=<spot>" (meadow woods fort crypt) for one spot,
## "out=<folder>" (default user://). Saves <out>/gfx_<spot>_<preset>.png and prints how many pixels
## are pure white or pure black, which is where flares and black models show up.

const WD = preload("res://scripts/world_data.gd")
var game: Node


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _arg(prefix: String, def: String) -> String:
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with(prefix):
			return str(a).substr(prefix.length())
	return def


func _run() -> void:
	var args := Array(OS.get_cmdline_user_args())
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await _frames(2)
	game.start_new("Test", game.p_skin, game.p_hair)
	for c in root.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	if args.has("nanball"):
		_nan_balls()
	if args.has("nan"):
		_nan_probe()
	if args.has("oldlow"):
		# Low as it was on Dec 18, when the black models were seen: no sun shadows, 3/4 render scale.
		var low: Dictionary = game.gfx.presets["Low"].duplicate()
		low["shadows"] = false
		low["render_scale"] = 0.75
		low["fog_density"] = 0.01
		game.gfx.presets["OldLow"] = low
		game.gfx.order.append("OldLow")
	var presets: Array = []
	for p in ["OldLow", "Low", "Medium", "High"]:
		if args.has(p) or (args.has("all") and p != "OldLow") or (p == "OldLow" and args.has("oldlow")):
			presets.append(p)
	if presets.is_empty():
		presets.append(game.gfx.current)
	for p in presets:
		game.gfx.current = p
		game.apply_gfx()
		await _shoot(args)
	game.queue_free()
	await _frames(2)
	quit(0)


func _shoot(args: Array) -> void:
	var out := _arg("out=", "user://")
	var only := _arg("at=", "")
	var well: Array = game.wd.d["courtyard"]["well"]
	var e: Dictionary = game.wd.cr["entrance"] if game.wd.has_crypt() else {}
	var spots := [
		["meadow", game.wd.tw(game.wd.W * 0.5, game.wd.H * 0.6), 0.25, 0.4],
		["woods", game.wd.tw(game.wd.W * 0.5, game.wd.H * 0.42), 0.3, 0.7],
		["fort", game.wd.tw(float(well[0]) + 3.0, float(well[1]) + 3.0), 0.35, 3.9],
	]
	if not e.is_empty():
		spots.append(["crypt", game.wd.ct(float(e["inside_tile"][0]), float(e["inside_tile"][1])), 0.35, deg_to_rad(float(e.get("inside_face_deg", 180))) + PI])
	for s in spots:
		if only != "" and only != s[0]:
			continue
		var w: Vector3 = s[1]
		if s[0] == "crypt":
			game.teleport(w, float(s[3]) - PI)
		else:
			var fs: Vector2 = game.wd.free_spot(w.x, w.z, 0.4)
			game.P.x = fs.x
			game.P.z = fs.y
			game.P.y = game.wd.floor_y(fs.x, fs.y)
		game.pitch = float(s[2])
		game.yaw = float(s[3])
		game.time_of_day = float(_arg("tod=", "0.42"))
		await _frames(40 if s[0] == "crypt" else 12)
		if args.has("sweep"):
			await _sweep(str(s[0]), out, float(s[3]))
			continue
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		var path: String = out.path_join("gfx_%s_%s%s.png" % [s[0], game.gfx.current, "_nan" if args.has("nan") else ""])
		img.save_png(path)
		var white := 0
		var black := 0
		var nan := 0
		var hot := 0
		for y in range(0, img.get_height(), 2):
			for x in range(0, img.get_width(), 2):
				var c := img.get_pixel(x, y)
				if c.r > 0.7 and c.g < 0.2 and c.b > 0.7:
					nan += 1
				elif c.r < 0.2 and c.g > 0.7 and c.b > 0.7:
					hot += 1
				if c.r > 0.985 and c.g > 0.985 and c.b > 0.985:
					white += 1
				elif c.r < 0.012 and c.g < 0.012 and c.b < 0.012:
					black += 1
		print("[gfx] %s %s white=%d black=%d nan=%d hot=%d -> %s" % [s[0], game.gfx.current, white, black, nan, hot, path])


## "nanball" option: two small balls a metre up in front of the start of each spot whose shader
## takes pow() of a slightly negative number, which most graphics cards turn into NaN. Shows what
## a NaN pixel looks like on each preset.
func _nan_balls() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
uniform float neg = -0.02;
void fragment() { ALBEDO = pow(vec3(neg), vec3(2.2)); }
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	var sm := SphereMesh.new()
	sm.radius = 0.06
	sm.height = 0.12
	sm.material = m
	var red := StandardMaterial3D.new()
	red.albedo_color = Color.RED
	for i in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = sm
		if i == 2:
			mi.material_override = red   # an ordinary red ball beside them, to show where they should be
		mi.name = "NanBall%d" % i
		game.cam.add_child(mi)
		mi.position = Vector3(-1.2 + i * 1.2, 0.0, -6.0)
		mi.scale = Vector3.ONE * 3.0


## "nan" option: a sheet in front of the camera that paints any pixel holding NaN or infinity
## magenta and any pixel brighter than 8 cyan, before glow spreads it. Everything else turns grey.
func _nan_probe() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled, fog_disabled;
uniform sampler2D scr : hint_screen_texture, filter_nearest;
void vertex() { POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0); }
void fragment() {
	vec3 c = textureLod(scr, SCREEN_UV, 0.0).rgb;
	bool bad = any(isnan(c)) || any(isinf(c));
	float l = max(c.r, max(c.g, c.b));
	ALBEDO = bad ? vec3(1.0, 0.0, 1.0) : (l > 8.0 ? vec3(0.0, 1.0, 1.0) : vec3(clamp(l, 0.0, 1.0) * 0.3));
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	var q := QuadMesh.new()
	q.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.extra_cull_margin = 16384.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.cam.add_child(mi)
	mi.position = Vector3(0, 0, -1)


## "sweep" option: turn the camera round in 16 steps at three heights and count NaN and over-bright
## pixels in each frame (use with "nan"). Frames with any are saved.
func _sweep(spot: String, out: String, yaw0: float) -> void:
	var tot_nan := 0
	var tot_hot := 0
	for pi in [0.05, 0.3, 0.6]:
		for k in 16:
			game.pitch = pi
			game.yaw = yaw0 + TAU * k / 16.0
			await _frames(3)
			await RenderingServer.frame_post_draw
			var img: Image = root.get_texture().get_image()
			var nan := 0
			var hot := 0
			for y in range(0, img.get_height(), 2):
				for x in range(0, img.get_width(), 2):
					var c := img.get_pixel(x, y)
					if c.r > 0.7 and c.g < 0.2 and c.b > 0.7:
						nan += 1
					elif c.r < 0.2 and c.g > 0.7 and c.b > 0.7:
						hot += 1
			tot_nan += nan
			tot_hot += hot
			if nan + hot > 0:
				img.save_png(out.path_join("sweep_%s_%s_p%d_k%d.png" % [spot, game.gfx.current, int(pi * 100), k]))
				print("[sweep] %s %s pitch %.2f step %d nan=%d hot=%d" % [spot, game.gfx.current, pi, k, nan, hot])
	print("[sweep] %s %s total nan=%d hot=%d" % [spot, game.gfx.current, tot_nan, tot_hot])
