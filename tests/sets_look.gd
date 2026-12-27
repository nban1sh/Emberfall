extends SceneTree
## Pictures of every armor set worn whole, from the front and the back, on a plain ground.
##   xvfb-run -a godot --path . --resolution 1800x900 --script res://tests/sets_look.gd -- shots=<folder> [only=Emberforged,Deepglow] [women] [low] [crypt]
const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
const WorldData = preload("res://scripts/world_data.gd")
const PER := 6
var shots := "user://sets"


func _initialize() -> void:
	_run()


## Everything of one set, added up as main.gd look_in does.
func _look(data: Dictionary, set_name: String, female: bool, fine: bool) -> Dictionary:
	var out := {"female": female, "face_style": 1, "hair_style": 1, "beard_style": 1, "skin": "#d9a87c", "hair": "#4a2a18",
		"parts": {}, "models": {}, "colors": {}, "_set": "guard"}
	for id in data["items"]:
		var d: Dictionary = data["items"][id]
		if str(d.get("set", "")) != set_name or not d.has("section") or not str(d["slot"]) in ["head", "back", "chest", "wrists", "hands", "legs", "feet"]:
			continue
		var lk: Dictionary = d.get("look", {})
		for k in lk:
			if lk[k] is Dictionary and k != "fine":
				if not out.has(k):
					out[k] = {}
				(out[k] as Dictionary).merge(lk[k], true)
			elif k != "fine":
				out[k] = lk[k]
		if lk.has("fine") and fine:
			for k in lk["fine"]:
				out["models"][k] = lk["fine"][k]
				out["parts"][k] = ""
		if str(d["slot"]) == "chest":
			out["role"] = str(d["classes"][-1])
	return out


func _run() -> void:
	var art = ArtAssets.new()
	art.load_all()
	var only: PackedStringArray = []
	var women := false
	var crypt := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
		elif a.begins_with("only="):
			only = a.trim_prefix("only=").split(",")
		elif a == "women":
			women = true
		elif a == "low":
			art.smooth_parts = false
		elif a == "crypt":
			crypt = true
	DirAccess.make_dir_recursive_absolute(shots)
	var models = Models.new()
	models.art = art
	var data: Dictionary = WorldData.load_json("res://data/items.json")
	var names: Array = []
	for id in data["items"]:
		var d: Dictionary = data["items"][id]
		if d.has("section") and str(d.get("slot", "")) == "chest" and d.has("set") and (only.is_empty() or str(d["set"]) in only):
			names.append([int(d["section"]), str(d["set"])])
	names.sort_custom(func(a, b): return a[0] < b[0])
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#1c1826") if crypt else Color("#59626b")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#6a5c96") if crypt else Color(0.72, 0.78, 0.9)
	env.ambient_light_energy = 0.6 if crypt else 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 38, 0)
	sun.light_color = Color(1.0, 0.72, 0.45) if crypt else Color(1.0, 0.95, 0.87)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 14.0
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 20.0
	root.add_child(cam)
	var deep := Vector3(0, -40, 0) if crypt else Vector3.ZERO   # the shaders dim pale things in the crypt, by the camera's height
	RenderingServer.global_shader_parameter_set("crypt_in", 1.0 if crypt else 0.0)
	cam.look_at_from_position(deep + Vector3(0, 1.1, 6.4), deep + Vector3(0, 0.98, 0))
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X
	for at in range(0, names.size(), PER):
		var people: Array = []
		for i in mini(PER, names.size() - at):
			var m: Dictionary = models.make_human(_look(data, names[at + i][1], women, art.smooth_parts))
			var r: Node3D = m["root"]
			root.add_child(r)
			r.position = deep + Vector3((i - (PER - 1) * 0.5) * 0.74, 0, 0)
			var ap: AnimationPlayer = m["anim"]
			ap.play(str(m["roles"]["idle"]))
			ap.seek(0.35, true)
			ap.speed_scale = 0.0
			people.append(r)
		for side in ["front", "back"]:
			for r in people:
				r.rotation.y = 0.35 if side == "front" else PI + 0.35
			for f in 5:
				await process_frame
			await RenderingServer.frame_post_draw
			var file := "%02d_%s.png" % [at / PER + 1, side]
			root.get_texture().get_image().save_png(shots.path_join(file))
			print("[look] ", file, " ", names.slice(at, at + PER))
		for r in people:
			r.queue_free()
	quit(0)
