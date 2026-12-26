extends SceneTree
## Pictures of the four classes in the gear they start with, front and back, men and women, on a plain ground.
##   xvfb-run -a godot --path . --resolution 1600x900 --script res://tests/starters_look.gd -- shots=<folder> [low]
const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
const WorldData = preload("res://scripts/world_data.gd")
const CLASSES := ["warrior", "arcanist", "stalker", "cleric"]
const LOOKS := {"warrior": [0, 1, 5, "#e3b78f", "#7a3522"], "arcanist": [3, 4, 0, "#f0d3b6", "#d6b878"], "stalker": [7, 6, 2, "#c28760", "#2a1d14"], "cleric": [1, 2, 1, "#a8724a", "#452a19"]}
var shots := "user://starters"


func _initialize() -> void:
	_run()


## The look a class starts in: its starting gear's parts, models and colours added up, as main.gd look_in does.
func _look(data: Dictionary, cls: String, female: bool) -> Dictionary:
	var l: Array = LOOKS[cls]
	var out := {"role": cls, "female": female, "face_style": l[0], "hair_style": l[1], "beard_style": l[2], "skin": l[3], "hair": l[4],
		"parts": {}, "models": {}, "colors": {}, "_set": "guard"}
	for id in data["starting_gear"][cls]:
		var lk: Dictionary = data["items"][id].get("look", {})
		for k in ["parts", "models", "colors"]:
			(out[k] as Dictionary).merge(lk.get(k, {}), true)
	return out


func _run() -> void:
	var art = ArtAssets.new()
	art.load_all()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
		elif a == "low":
			art.smooth_parts = false
	DirAccess.make_dir_recursive_absolute(shots)
	var models = Models.new()
	models.art = art
	var data: Dictionary = WorldData.load_json("res://data/items.json")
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
	sun.light_color = Color(1.0, 0.95, 0.87)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 14.0
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 20.0
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.1, 6.6), Vector3(0, 0.92, 0))
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X
	for female in [false, true]:
		var people: Array = []
		for i in CLASSES.size():
			var m: Dictionary = models.make_human(_look(data, CLASSES[i], female))
			var r: Node3D = m["root"]
			root.add_child(r)
			r.position.x = (i - 1.5) * 1.0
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
			root.get_texture().get_image().save_png(shots.path_join("%s_%s.png" % ["women" if female else "men", side]))
			print("[look] ", "women " if female else "men ", side)
		for r in people:
			r.queue_free()
	quit(0)
