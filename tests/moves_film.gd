extends SceneTree
## Films the four classes in their starting gear: standing, running and turning, stopping, attacking, hit, casting.
##   xvfb-run -a godot --path . --fixed-fps 30 --resolution 1200x420 --script res://tests/moves_film.gd -- out=<folder>
const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
const WorldData = preload("res://scripts/world_data.gd")
const CLASSES := ["warrior", "arcanist", "stalker", "cleric"]
const LOOKS := {"warrior": [0, 1, 0, "#e3b78f", "#7a3522"], "arcanist": [3, 4, 0, "#d5a074", "#d6b878"], "stalker": [7, 6, 0, "#c28760", "#2a1d14"], "cleric": [1, 2, 1, "#a8724a", "#452a19"]}
var out := "user://moves"
var people := []
var models
var n := -20
var busy := false
func _initialize() -> void:
	for s in OS.get_cmdline_user_args():
		if s.begins_with("out="): out = s.trim_prefix("out=")
	DirAccess.make_dir_recursive_absolute(out)
	var art = ArtAssets.new(); art.load_all()
	models = Models.new(); models.art = art
	var data: Dictionary = WorldData.load_json("res://data/items.json")
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#59626b")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.78, 0.9)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	var we := WorldEnvironment.new(); we.environment = env; root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 30, 0); sun.light_color = Color(1.0, 0.95, 0.87); sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 16.0
	root.add_child(sun)
	var fl := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(40, 40); fl.mesh = pm
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color("#6d6a5c"); fl.material_override = fm; root.add_child(fl)
	var cam := Camera3D.new(); cam.fov = 22.0; root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.9, 9.0), Vector3(0, 0.95, 0)); cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X
	for i in 4:
		var cls: String = CLASSES[i]; var l: Array = LOOKS[cls]
		var o := {"role": cls, "female": i % 2 == 1, "face_style": l[0], "hair_style": l[1], "beard_style": l[2], "skin": l[3], "hair": l[4], "parts": {}, "models": {}, "colors": {}}
		var k := 0
		for id in data["starting_gear"][cls]:
			var d: Dictionary = data["items"][id]; var lk: Dictionary = d.get("look", {})
			for q in ["parts", "models", "colors"]: (o[q] as Dictionary).merge(lk.get(q, {}), true)
			if d.get("slot") == "mainhand":
				if k == 0:
					o["weapon"] = str(d["icon"][0]); o.merge(lk, false)
				else:
					o["off_weapon"] = str(d["icon"][0])
					for q in ["model", "length", "texture", "axis", "flip", "tint"]:
						if lk.has("weapon_" + q): o["off_weapon_" + q] = lk["weapon_" + q]
				k += 1
			elif d.get("slot") == "offhand": o["shield"] = true; o.merge(lk, false)
		var m: Dictionary = models.make_human(o); var r: Node3D = m["root"]; root.add_child(r)
		r.position.x = (i - 1.5) * 2.0
		r.rotation.y = 0.75
		people.append(m)
		print("[mv] ", cls, " cast=", art.anim_name("cast", m), " attack=", art.anim_name("attack", m), " hit=", art.anim_name("hit", m))
func _process(dt: float) -> bool:
	n += 1
	var t := n / 30.0
	for m in people:
		var run: bool = t > 1.0 and t < 3.0
		var r: Node3D = m["root"]
		m["fighting"] = t > 3.0
		if t > 1.8 and t < 2.4: r.rotation.y += 2.6 * dt
		if t > 3.0 and t < 3.4: r.rotation.y -= 3.9 * dt
		m["ground"] = Vector2(0, 7.0 if run else 0.0)
		models.animate(m, 0.0, run, 0.93 if run else 0.0, dt)
		if n in [105, 180, 270]: models.attack_pose(m, 1.0)
		if n in [150, 192, 250]: models.hit_react(m)
		if n > 195 and n < 245: models.cast_pose(m, 1.0)
	if n > 20 and not busy: _shot(n)
	if n >= 300: quit(0)
	return false
func _shot(k: int) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%04d.jpg" % [out, k], 0.92)
