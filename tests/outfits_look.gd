extends SceneTree
## Pictures of everyone in data/npcs.json who wears a uniform or working clothes, side by side on a plain ground, front and back.
##   xvfb-run -a godot --path . --resolution 1800x900 --script res://tests/outfits_look.gd -- shots=<folder> [only=hilde,brom] [low] [night] [near]
const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
const WorldData = preload("res://scripts/world_data.gd")
const PER := 6
var shots := "user://outfits"


func _initialize() -> void:
	_run()


func _run() -> void:
	var art = ArtAssets.new()
	art.load_all()
	var args := Array(OS.get_cmdline_user_args())
	var only: PackedStringArray = []
	for a in args:
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
		elif a.begins_with("only="):
			only = a.trim_prefix("only=").split(",")
	if args.has("low"):
		art.smooth_parts = false
	var night := args.has("night")
	var near := args.has("near")
	DirAccess.make_dir_recursive_absolute(shots)
	var models = Models.new()
	models.art = art
	var people: Array = []
	for n in WorldData.load_json("res://data/npcs.json")["npcs"]:
		if str(n["look"].get("uniform", "")) != "" and (only.is_empty() or str(n["id"]) in only):
			people.append(n)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#1c1826") if night else Color("#59626b")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#6a5c96") if night else Color(0.72, 0.78, 0.9)
	env.ambient_light_energy = 0.6 if night else 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 38, 0)
	sun.light_color = Color(1.0, 0.72, 0.45) if night else Color(1.0, 0.95, 0.87)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 14.0
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 20.0
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.35, 3.9) if near else Vector3(0, 1.1, 6.4), Vector3(0, 1.25, 0) if near else Vector3(0, 0.98, 0))
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X
	var per := 4 if near else PER
	for at in range(0, people.size(), per):
		var row: Array = []
		var names: Array = []
		for i in mini(per, people.size() - at):
			var look: Dictionary = (people[at + i]["look"] as Dictionary).duplicate(true)
			for k in ["weapon", "weapon_model", "shield", "shield_model", "sword"]:   # they would hide the clothes
				look.erase(k)
			var m: Dictionary = models.make_human(look)
			var r: Node3D = m["root"]
			root.add_child(r)
			r.position = Vector3((i - (per - 1) * 0.5) * 0.74, 0, 0)
			var ap: AnimationPlayer = m["anim"]
			ap.play(str(m["roles"]["idle"]))
			ap.seek(0.35, true)
			ap.speed_scale = 0.0
			row.append(r)
			names.append(str(people[at + i]["id"]))
		for side in ["front", "back"]:
			for r in row:
				r.rotation.y = 0.35 if side == "front" else PI + 0.35
			for f in 5:
				await process_frame
			await RenderingServer.frame_post_draw
			var file := "%02d_%s.png" % [at / per + 1, side]
			root.get_texture().get_image().save_png(shots.path_join(file))
			print("[look] ", file, " ", names)
		for r in row:
			r.queue_free()
	quit(0)
