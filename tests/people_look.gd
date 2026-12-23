extends SceneTree
## People up close: faces, hair, hands and bodies, and what each costs. With a window (xvfb-run) it saves pictures.
## godot --path . --script res://tests/people_look.gd -- shots=<folder> [views=face,side,body,hands] [only=m0,f0] [low] [size=1600x900]
## Exit code 1 if a head or body part is missing or a head costs more than MAX_HEAD triangles.

const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
const MAX_HEAD := 9000
const PLAIN := {"body": "naked_body_01", "legs": "naked_legs_01", "feet": "naked_boots_01", "hands": "naked_gauntlets_S_01", "helmet": "", "cape": ""}

var shots := "user://people"
var views: PackedStringArray = ["face", "side", "body", "hands"]
var only: PackedStringArray = []
var bad := 0
var more := false


func _initialize() -> void:
	_run()


## The looks a player can pick: [id, look].
func _cast() -> Array:
	var out: Array = []
	var skins := ["#e3b78f", "#a8724a", "#f1c9a5", "#6f4a30", "#c28760", "#d5a074", "#f0d3b6", "#8b5638"]
	var hairs := ["#452a19", "#171311", "#a95c32", "#171311", "#d6b878", "#807b78", "#7a3522", "#2a1d14"]
	var eyes := ["#526f9d", "#76502f", "#526e4b", "#37302b", "#6fa0c4", "#77949a", "#8a7a3a", "#806099"]
	for female in [false, true]:
		for i in 8:
			# every hairstyle, beard, tattoo and scar turns up on somebody (rows 0-7, then 8-15 with "more")
			var n: int = i + (8 if more else 0)
			out.append([("f" if female else "m") + str(i), {"role": "villager", "female": female, "skin": skins[i], "hair": hairs[i],
				"face_style": i, "hair_style": n % 14, "beard_style": (n + 1) % 9, "tattoo": n % 9, "body_tattoo": (n + 1) % 9,
				"ink": ["#1d2a33", "#6e1f1a", "#1f4a3a"][i % 3], "scar": (n + 3) % 5, "colors": {"eyes": eyes[i]}}])
	return out


func _run() -> void:
	var art = ArtAssets.new()
	art.load_all()
	var size := Vector2i(1600, 900)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
		elif a.begins_with("views="):
			views = a.trim_prefix("views=").split(",")
		elif a.begins_with("only="):
			only = a.trim_prefix("only=").split(",")
		elif a.begins_with("size="):
			size = Vector2i(int(a.get_slice("=", 1).get_slice("x", 0)), int(a.get_slice("x", 1)))
		elif a == "more":
			more = true
		elif a == "low":
			art.smooth_parts = false
	var models = Models.new()
	models.art = art
	var picture := DisplayServer.get_name() != "headless"
	if picture:
		root.mode = Window.MODE_WINDOWED
		root.size = size
		for f in 12:
			await process_frame
		_studio()
	var cast := _cast().filter(func(l: Array) -> bool: return only.is_empty() or only.has(l[0]))
	var people: Array = []
	for l in cast:
		for plain in [false, true]:
			var look: Dictionary = (l[1] as Dictionary).duplicate(true)
			if plain:
				look["parts"] = PLAIN.duplicate()
			var m: Dictionary = models.make_human(look)
			if not plain:
				_count(l[0], m["root"])
			people.append([l[0], m, plain])
			root.add_child(m["root"])
			m["root"].visible = false
			if m.has("anim"):
				(m["anim"] as AnimationPlayer).play(str(m["roles"].get("idle", "idle")))
				(m["anim"] as AnimationPlayer).seek(0.35, true)
				(m["anim"] as AnimationPlayer).speed_scale = 0.0
	if picture:
		DirAccess.make_dir_recursive_absolute(shots)
		for v in views:
			for sex in ["m", "f"]:
				await _picture(v, sex, people.filter(func(p: Array) -> bool: return str(p[0]).begins_with(sex) and p[2] == (v in ["body", "back", "hands"])))
	quit(1 if bad > 0 else 0)


func _count(who: String, r: Node3D) -> void:
	var tris := 0
	var head := 0
	var draws := 0
	for mi0 in r.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = mi0
		if not mi.visible or mi.mesh == null:
			continue
		var n := 0
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			n += (arrays[Mesh.ARRAY_INDEX].size() if arrays[Mesh.ARRAY_INDEX] != null else arrays[Mesh.ARRAY_VERTEX].size()) / 3
			draws += 1
		tris += n
		var low := String(mi.name).to_lower()
		if low.contains("head") or low.contains("face"):
			head = maxi(head, n)
	print("[people] %s: %d draws, %d triangles, head %d" % [who, draws, tris, head])
	if head == 0 or head > MAX_HEAD:
		bad += 1
		print("[people] FAIL %s: head has %d triangles" % [who, head])


func _studio() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#59626b")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.78, 0.9)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 38, 0)
	sun.light_energy = 1.0
	sun.light_color = Color(1.0, 0.95, 0.87)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 12.0
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.name = "Cam"
	cam.fov = 20.0
	cam.near = 0.02
	root.add_child(cam)
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X


func _picture(view: String, sex: String, some: Array) -> void:
	if some.is_empty():
		return
	var cam: Camera3D = root.get_node("Cam")
	var gap: float = {"face": 0.40, "side": 0.40, "hands": 0.95}.get(view, 0.95)
	var turn: float = {"face": -0.45, "side": 0.9, "back": PI + 0.4, "hands": 0.5}.get(view, 0.35)
	var tall := 1.72 if sex == "f" else 1.85
	var mid: float = {"face": tall * 0.86, "side": tall * 0.86, "hands": tall * 0.50}.get(view, tall * 0.5)
	var wide: float = gap * some.size() * 1.12
	var high: float = {"face": 0.5, "side": 0.5, "hands": 0.6}.get(view, tall * 1.12)
	var ratio := float(root.size.x) / root.size.y
	var d := maxf(high, wide / ratio) * 0.5 / tan(deg_to_rad(10.0))
	for j in some.size():
		var r: Node3D = some[j][1]["root"]
		r.visible = true
		r.position.x = (j - (some.size() - 1) / 2.0) * gap
		r.rotation.y = turn
	cam.look_at_from_position(Vector3(0, mid + d * 0.03, d), Vector3(0, mid, 0))
	for f in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join("%s_%s.png" % [view, sex]))
	for p in some:
		(p[1]["root"] as Node3D).visible = false
