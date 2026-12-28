extends SceneTree
## Pictures of the found, bought and crafted armor that belongs to no set, worn whole, from the front and the back.
##   xvfb-run -a godot --path . --resolution 1800x900 --script res://tests/pieces_look.gd -- shots=<folder> [women] [before] [crypt] [close[=<height>]] [rows=0,2] [pose=run]
## before: the shared shapes these pieces had until 2026-12-28. close: heads and shoulders, or what is at that height.
const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
const WorldData = preload("res://scripts/world_data.gd")
const PER := 6
## What each person wears: head, chest, hands, legs, feet. The smith's come as "smith<tier>_<weight>".
const WORN := [
	["smith1_heavy", "smith2_heavy", "smith3_heavy", "smith4_heavy", "smith5_heavy", "chain_coif squire_hauberk riveted_gauntlets footman_greaves ironshod_boots"],
	["smith1_medium", "smith2_medium", "smith3_medium", "smith4_medium", "smith5_medium", "thornwood_cap trapper_vest boarhide_gloves ranger_leggings pathfinder_boots"],
	["smith1_light", "smith3_light", "smith5_light", "barrowguard_helm banded_hauberk gravewarden_grips cryptstone_greaves riveted_sabatons", "crested_helm ridged_breastplate plated_gauntlets smith4_heavy_legs smith4_heavy_feet", "nightrunners_hood scouts_leathers lampblack_gloves ranger_leggings smith3_medium_feet"],
	["wayfarers_cowl trapper_vest scribes_gloves pilgrims_leggings felt_shoes", "smith1_light_head smith1_medium_chest smith1_light_hands smith1_light_legs smith1_light_feet", "smith4_light_head smith4_medium_chest smith4_light_hands smith4_light_legs smith4_light_feet", "wayfarers_cowl novice_robe scribes_gloves pilgrims_leggings felt_shoes", "crested_helm hollow_kings_mantle gravewarden_grips footman_greaves riveted_sabatons", "chain_coif alphahide_hauberk boarhide_gloves cryptstone_greaves pathfinder_boots"],
]
var shots := "user://sets"


func _initialize() -> void:
	_run()


## The things worn, added up as main.gd look_in does. now: false leaves the detailed models out, except on the chest.
func _look(data: Dictionary, ids: Array, female: bool, now: bool) -> Dictionary:
	var out := {"female": female, "face_style": 1, "hair_style": 1, "beard_style": 1, "skin": "#d9a87c", "hair": "#4a2a18",
		"parts": {}, "models": {}, "colors": {}, "role": "warrior", "_set": "guard"}
	for id in ids:
		var d: Dictionary = data["items"][id]
		var lk: Dictionary = d.get("look", {})
		for k in lk:
			if lk[k] is Dictionary and k != "fine":
				if not out.has(k):
					out[k] = {}
				(out[k] as Dictionary).merge(lk[k], true)
			elif k != "fine":
				out[k] = lk[k]
		if lk.has("fine") and (now or str(d["slot"]) == "chest"):
			for k in lk["fine"]:
				out["models"][k] = lk["fine"][k]
				out["parts"][k] = ""
	return out


func _run() -> void:
	var art = ArtAssets.new()
	art.load_all()
	var rows: Array = range(WORN.size())
	var before := false
	var pose := "idle"
	var close := false
	var look_y := 1.62
	var women := false
	var crypt := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
		elif a.begins_with("rows="):
			rows = Array(a.trim_prefix("rows=").split(",")).map(func(x): return int(x))
		elif a == "women":
			women = true
		elif a.begins_with("pose="):
			pose = a.trim_prefix("pose=")
		elif a == "before":
			before = true
		elif a.begins_with("close"):
			close = true
			look_y = float(a.trim_prefix("close=")) if a.contains("=") else 1.62
		elif a == "crypt":
			crypt = true
	DirAccess.make_dir_recursive_absolute(shots)
	var models = Models.new()
	models.art = art
	var data: Dictionary = WorldData.load_json("res://data/items.json")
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
	if close:
		cam.fov = 8.5
	cam.look_at_from_position(deep + Vector3(0, look_y + 0.08 if close else 1.1, 6.4), deep + Vector3(0, look_y if close else 0.98, 0))
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X
	for row in rows:
		var people: Array = []
		for i in PER:
			var worn: Array = str(WORN[row][i]).split(" ")
			if worn.size() == 1:
				worn = ["head", "chest", "hands", "legs", "feet"].map(func(x): return "%s_%s" % [WORN[row][i], x])
			var m: Dictionary = models.make_human(_look(data, worn, women, not before))
			var r: Node3D = m["root"]
			root.add_child(r)
			r.position = deep + Vector3((i - (PER - 1) * 0.5) * (0.36 if close else 0.74), 0, 0)
			var ap: AnimationPlayer = m["anim"]
			ap.play(str(m["roles"].get(pose, m["roles"]["idle"])))
			ap.seek(0.35, true)
			ap.speed_scale = 0.0
			people.append(r)
		for side in ["front", "back"]:
			for r in people:
				r.rotation.y = 0.35 if side == "front" else PI + 0.35
			for f in 5:
				await process_frame
			await RenderingServer.frame_post_draw
			var file := "%d_%s.png" % [row, side]
			root.get_texture().get_image().save_png(shots.path_join(file))
			print("[look] ", file)
		for r in people:
			r.queue_free()
	quit(0)
