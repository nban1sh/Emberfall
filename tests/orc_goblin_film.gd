extends SceneTree
## Films an orc slaver, or with kind=goblin a goblin, standing, setting off, walking, turning, charging, fighting, struck and dying, as main.gd drives it.
##   xvfb-run -a godot --path . --fixed-fps 30 --resolution 720x480 --script res://tests/orc_film.gd -- out=<folder> [every=6] [kind=goblin]
const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
var out := "user://orc"
var every := 1
var models
var m: Dictionary
var cam: Camera3D
var n := -20
var at := Vector2.ZERO
var face := 0.6
var kind := "orc"
var swing := 2.4        # seconds between blows
var tall := 1.0
var death := 0.0
func _initialize() -> void:
	for s in OS.get_cmdline_user_args():
		if s.begins_with("out="): out = s.trim_prefix("out=")
		if s.begins_with("every="): every = int(s.trim_prefix("every="))
		if s == "kind=goblin":
			kind = "goblin"
			swing = 1.6
			tall = 0.55
	DirAccess.make_dir_recursive_absolute(out)
	var art = ArtAssets.new()
	art.load_all()
	models = Models.new()
	models.art = art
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
	sun.rotation_degrees = Vector3(-42, 30, 0)
	sun.light_color = Color(1.0, 0.95, 0.87)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 24.0
	root.add_child(sun)
	# a floor of tiles, so that sliding feet show
	for x in range(-16, 17):
		for z in range(-16, 17):
			var fl := MeshInstance3D.new()
			var pm := PlaneMesh.new()
			pm.size = Vector2.ONE
			fl.mesh = pm
			fl.position = Vector3(x, 0, z)
			var fm := StandardMaterial3D.new()
			fm.albedo_color = Color("#6d6a5c") if (x + z) % 2 == 0 else Color("#7c7868")
			fl.material_override = fm
			root.add_child(fl)
	m = art.make_animal(kind, {})
	art.style(m["root"], "monster", art.animal_look(kind))
	root.add_child(m["root"])
	cam = Camera3D.new()
	cam.fov = 28.0
	root.add_child(cam)
	cam.make_current()
	cam.look_at_from_position(Vector3(0, 2.6, 9.0), Vector3(0, 1.1, 0))
	RenderingServer.render_loop_enabled = false
## What happens when, in seconds: standing to 1, walking to 3.5 (turning from 2), a charge to 5, blows from
## there, struck now and then, death at 11.
func _process(dt: float) -> bool:
	n += 1
	var t := n / 30.0
	var v := 0.0
	if t > 1.0 and t < 3.5: v = 1.5
	elif t > 3.8 and t < 5.0: v = 5.4
	if t > 2.0 and t < 3.0: face -= 1.9 * dt
	if t > 3.5 and t < 3.8: face += 6.0 * dt
	if t > 9.3 and t < 9.8: face += 2.4 * dt
	at += Vector2(sin(face), cos(face)) * v * dt
	var r: Node3D = m["root"]
	r.position = Vector3(at.x, 0, at.y)
	r.rotation.y = face
	m["ground"] = Vector2(0, v)
	m["fighting"] = t > 3.5
	models.animate(m, 0.0, v > 0.0, clampf(v / 6.0, 0.35, 1.0), dt)
	if t >= 11.0:
		if not models.death_pose(m) and m.has("fall_t"):
			death += dt
			m["fall_t"] = death
			r.rotation.z = 1.62 * pow(clampf(death / 0.55, 0.0, 1.0), 2.0)
	elif t > 4.4:
		# the first blow lands at 5.1
		var to: float = fposmod(5.1 - t, swing)
		if m.has("lead") and to < 0.6 and to > 0.0 and t < 9.95:
			models.wind_up(m, to)
		elif to > swing - 0.35 and t > 5.0:
			models.attack_pose(m, 0.5)
	if n in [15, 75, 192, 207, 260, 315]: models.hit_react(m)
	var c := Vector3(at.x, 0, at.y)
	cam.look_at_from_position(c + Vector3(3.0, 2.2, 6.0) * tall, c + Vector3(0, tall, 0))
	if n >= 0 and n % every == 0:
		RenderingServer.force_draw(false)
		root.get_texture().get_image().save_jpg("%s/%04d.jpg" % [out, n], 0.92)
	if n >= 390: quit(0)
	return false
