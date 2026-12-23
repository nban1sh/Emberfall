extends SceneTree
## Do the feet slide? Moves people over flat ground at the game's own speeds and measures how fast the
## foot that is down travels over the ground. Fails when that is more than SLIDE of the walking speed.
## Covers each set of moves, men and women, every direction the keys allow, a swing on the run and a turn on
## the spot. Headless, under a minute. "-- old" leaves the correction out, for comparison.
## With a window (xvfb-run) "-- film" saves user://gait/<n>.jpg instead, 30 a second: the moves in turn, seen
## from behind as in play. "-- film great woman" picks the set and who; add "side" to look from the side.

const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
const DT := 1.0 / 60.0
const SLIDE := 0.15
const SETS := [["sword", "sword", false], ["sword", "sword", true], ["great", "sword", false], ["magic", "staff", true], ["holy", "mace", false], ["dual", "dagger", false], ["bow", "bow", false]]
# name, direction from where the body faces (degrees, left is +), speed key, "move"
const WAYS := [["run", 0, "run_speed", "fwd"], ["left", 90, "run_speed", "left"], ["right", -90, "run_speed", "right"],
	["ahead and left", 45, "run_speed", "fwd"], ["ahead and right", -45, "run_speed", "fwd"],
	["back", 180, "backpedal_speed", "back"], ["back and left", 152, "backpedal_speed", "back"], ["back and right", -152, "backpedal_speed", "back"],
	["walk", 0, "walk_speed", "fwd"], ["walk left", 90, "walk_speed", "left"], ["run, swinging", 0, "run_speed", "fwd"]]

var art
var models
var game: Dictionary
var old := false
var bad := 0

func _initialize() -> void:
	old = OS.get_cmdline_user_args().has("old")
	game = JSON.parse_string(FileAccess.get_file_as_string("res://data/game.json"))
	process_frame.connect(_film if OS.get_cmdline_user_args().has("film") else _go, CONNECT_ONE_SHOT)


func _person(st: Array) -> Dictionary:
	var m: Dictionary = models.make_human({"role": "warrior", "female": st[2], "skin": "#d5a074", "hair": "#2a1d14", "shield": false,
		"weapon": st[1], "parts": {"body": "01_A_body", "cape": "01_A_cape"}, "colors": {}, "models": {}, "_set": st[0]})
	root.add_child(m["root"])
	(m["anim"] as AnimationPlayer).callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var sk: Skeleton3D = m["root"].find_children("*", "Skeleton3D", true, false)[0]
	sk.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	m["sk"] = sk
	m["seen"] = {}
	sk.skeleton_updated.connect(func():
		for n in ["PT_LeftToe", "PT_RightToe", "PT_LeftFoot", "PT_RightFoot", "PT_Hips"]:
			m["seen"][n] = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(n)).origin)
	if old:
		m["gait"].free()
		m["gait"] = null
	return m


func _step(m: Dictionary, vel: Vector2, amount: float) -> void:
	var r: Node3D = m["root"]
	r.position += Vector3(vel.x, 0, vel.y) * DT
	var f := r.rotation.y
	m["ground"] = Vector2(vel.x * cos(f) - vel.y * sin(f), vel.x * sin(f) + vel.y * cos(f))
	models.animate(m, 0.0, vel != Vector2.ZERO, clampf(amount, 0.35, 1.0), DT)
	(m["anim"] as AnimationPlayer).advance(DT)
	(m["sk"] as Skeleton3D).advance(DT)
	(m["sk"] as Skeleton3D).notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)   # now, not at the end of the frame


## How fast the planted foot goes over the ground: the middle value, and one near the worst.
func _slide(m: Dictionary, vel: Vector2, amount: float, swing: bool) -> Array:
	var got := []
	var last := {}
	var low := {}
	var rows := []
	for i in 150:
		if swing:
			models.attack_pose(m, 1.0 if i % 60 < 30 else 0.0)
		_step(m, vel, amount)
		if i >= 40:
			rows.append((m["seen"] as Dictionary).duplicate())
	for s in ["PT_LeftToe", "PT_RightToe"]:
		low[s] = rows.map(func(r): return r[s].y).min()
	for i in range(1, rows.size()):
		for s in low:
			if maxf(rows[i][s].y, rows[i - 1][s].y) < low[s] + 0.03:
				var d: Vector3 = rows[i][s] - rows[i - 1][s]
				got.append(Vector2(d.x, d.z).length() / DT)
	got.sort()
	return [got[got.size() / 2], got[got.size() * 4 / 5], got.size()] if not got.is_empty() else [99.0, 99.0, 0]


func _open() -> Camera3D:
	art = ArtAssets.new()
	art.load_all()
	models = Models.new()
	models.art = art
	var cam := Camera3D.new()
	cam.position = Vector3(0, 2, 6)
	root.add_child(cam)
	cam.make_current()
	return cam


func _film() -> void:
	var args := Array(OS.get_cmdline_user_args())
	var cam := _open()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#8997a4")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.78, 0.9)
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 150, 0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	root.add_child(sun)
	# one-metre squares, to see the feet hold still on them
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(160, 160)
	var sh := Shader.new()
	sh.code = "shader_type spatial; varying vec3 w; void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; } void fragment() { float c = mod(floor(w.x) + floor(w.z), 2.0); ALBEDO = mix(vec3(0.16, 0.24, 0.12), vec3(0.24, 0.33, 0.17), c); ROUGHNESS = 1.0; }"
	var sm := ShaderMaterial.new()
	sm.shader = sh
	plane.material = sm
	floor_mesh.mesh = plane
	root.add_child(floor_mesh)
	var st: Array = SETS[0]
	for x in SETS:
		if args.has(x[0]) and (not args.has("woman") or x[2]):
			st = x
			break
	var m := _person(st)
	var r: Node3D = m["root"]
	r.rotation.y = PI
	DirAccess.make_dir_recursive_absolute("user://gait")
	var n := 0
	# [seconds, degrees from straight ahead, speed, move, swinging, turning]
	for part in [[0.4, 0, "", "fwd", false, 0], [1.6, 0, "run_speed", "fwd", false, 0], [1.6, 90, "run_speed", "left", false, 0], [1.6, -90, "run_speed", "right", false, 0],
			[1.4, 45, "run_speed", "fwd", false, 0], [1.4, 180, "backpedal_speed", "back", false, 0], [1.6, 0, "run_speed", "fwd", true, 0], [1.4, 0, "walk_speed", "fwd", false, 0], [1.6, 0, "", "fwd", false, 90], [0.6, 0, "", "fwd", false, 0]]:
		var steps := int(float(part[0]) * 60.0)
		for i in steps:
			r.rotation.y += deg_to_rad(float(part[5])) * DT
			var sp := float(game[part[2]]) if part[2] != "" else 0.0
			var a: float = r.rotation.y + deg_to_rad(float(part[1]))
			m["move"] = part[3]
			if part[4]:
				models.attack_pose(m, 1.0 if i % 60 < 30 else 0.0)
			_step(m, Vector2(sin(a), cos(a)) * sp, sp / 7.5)
			if i % 2 == 0:
				var eye := Vector3(3.2, 1.2, 0.3) if args.has("side") else Vector3(0.9, 2.1, 3.6)
				cam.position = r.position + eye
				cam.look_at(r.position + Vector3(0, 0.85, 0))
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_jpg("user://gait/%04d.jpg" % n, 0.9)
				n += 1
	print("[gait] ", n, " frames")
	quit()


func _go() -> void:
	_open()
	for st in SETS:
		print("[gait] ", st[0], ", ", "woman" if st[2] else "man")
		for w in WAYS:
			var m := _person(st)
			var sp := float(game[w[2]])
			var a := deg_to_rad(float(w[1]))
			m["move"] = w[3]
			var r := _slide(m, Vector2(sin(a), cos(a)) * sp, sp / 7.5, str(w[0]).ends_with("swinging"))
			var ok: bool = r[0] <= sp * SLIDE and r[2] > 10
			if not ok:
				bad += 1
			print("   %-16s %.1f m/s, planted foot slides %.2f (worst fifth %.2f) %s" % [w[0], sp, r[0], r[1], "" if ok else "FAIL"])
			m["root"].free()
	_turning()
	print("[gait] ", "passed" if bad == 0 else "%d failed" % bad)
	quit(0 if bad == 0 else 1)


## Turning on the spot: feet hold still or step, and end up under the body.
func _turning() -> void:
	var m := _person(SETS[0])
	for i in 30:
		_step(m, Vector2.ZERO, 0.0)
	var was: Dictionary = m["seen"].duplicate()
	var dragged := 0.0
	var gone := 0.0
	for i in 150:
		if i < 75:
			(m["root"] as Node3D).rotation.y += deg_to_rad(120.0) * DT
		_step(m, Vector2.ZERO, 0.0)
		for s in ["PT_LeftFoot", "PT_RightFoot"]:
			var d: Vector3 = m["seen"][s] - was[s]
			var flat := Vector2(d.x, d.z).length()
			gone += flat
			if m["seen"][s].y < 0.115:
				dragged += flat
		was = m["seen"].duplicate()
	var share := dragged / maxf(gone, 0.01)
	print("[gait] turning on the spot: feet went %.2f m, %.2f m of it along the ground" % [gone, dragged])
	if share > 0.45:
		bad += 1
		print("   FAIL")
