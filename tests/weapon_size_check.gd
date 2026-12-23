extends SceneTree
## Weapon sizes: checks that the weapon in every person's and monster's hand is as long as its data says
## (weapon_length, or the kind's length_m in data/art.json) from end to end, and runs straight along the
## handle. A model that leans in its file fails both. No world is built, so it takes seconds.
## With a window (xvfb-run) it also saves a line-up of the fort's armed people and the companions to
## user://weapon_sizes_<n>.png. Exit code 1 if a check fails.

const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")

var art
var models
var bad := 0
var seen := {}


func _initialize() -> void:
	_run()


func _json(file: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/" + file))


func _run() -> void:
	art = ArtAssets.new()
	art.load_all()
	models = Models.new()
	models.art = art
	var npcd := _json("npcs.json")
	var line: Array = []
	for n in npcd["npcs"]:
		_check(str(n["name"]), n["look"])
		if str(n["look"].get("role", "")) == "guard":
			line.append([str(n["name"]), n["look"]])
	_check("Fort Guard", npcd["guard_look"])
	line.append(["Fort Guard", npcd["guard_look"]])
	for a in _json("adventurers.json")["roster"]:
		_check(str(a["name"]), a["look"])
		line.append([str(a["name"]), (a["look"] as Dictionary).merged({"role": str(a["class"])})])
	var mobs := _json("enemies.json")
	mobs = mobs.get("types", mobs)
	for k in mobs:
		if mobs[k] is Dictionary and not mobs[k].has("boss_look"):
			var kind := str(mobs[k].get("art_kind", ""))
			var held := str(art.cfg["monsters"]["kinds"].get(kind, {}).get("weapon", mobs[k].get("weapon", "")))
			_check(k, {"weapon": held})
	print("[sizes] ", seen.size(), " different weapons, ", bad, " problems")
	if DisplayServer.get_name() != "headless":
		await _pictures(line)
	quit(1 if bad > 0 else 0)


func _check(who: String, look: Dictionary) -> void:
	for hand in ["weapon", "off_weapon"]:
		var kind := str(look.get(hand, ""))
		var file := str(look.get(hand + "_model", ""))
		var want := float(look.get(hand + "_length", 0.0))
		var spec: Dictionary = art.cfg["weapons"]["kinds"].get(kind, {})
		if spec.is_empty():
			continue
		if want <= 0.0:
			want = float(spec["length_m"])
		var key := "%s|%s|%.2f" % [kind, file, want]
		if seen.has(key):
			continue
		seen[key] = true
		var node: Node3D = art.weapon_node(kind, file, want)
		if node == null:
			_fail(who, kind + ": no model")
			continue
		var mi: MeshInstance3D = node.get_child(0)
		var pts := PackedVector3Array()
		for s in mi.mesh.get_surface_count():
			for v in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				pts.append(mi.transform * (v as Vector3))
		var step := maxi(1, pts.size() / 500)
		var far := Vector3.ZERO
		var lo := 99.0
		var hi := -99.0
		for i in range(0, pts.size(), step):
			lo = minf(lo, pts[i].y)
			hi = maxf(hi, pts[i].y)
			for j in range(i + step, pts.size(), step):
				if pts[i].distance_squared_to(pts[j]) > far.length_squared():
					far = pts[i] - pts[j]
		var lean := rad_to_deg(acos(clampf(absf(far.normalized().y), 0.0, 1.0)))
		print("[sizes] %s: %s should be %.2f m, is %.2f m end to end, leans %.0f degrees" % [who, kind, want, far.length(), lean])
		if far.length() > want * 1.12 or hi - lo < want * 0.9:
			_fail(who, "%s is %.2f m, not %.2f m" % [kind, far.length(), want])
		elif lean > 25.0:   # a wide axe head leans the farthest line by up to 20
			_fail(who, "%s leans %.0f degrees" % [kind, lean])
		node.free()


func _fail(who: String, why: String) -> void:
	bad += 1
	print("[sizes] FAIL ", who, ": ", why)


func _pictures(line: Array) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#8997a4")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.78, 0.9)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 30, 0)
	sun.light_energy = 1.5
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 32.0
	root.add_child(cam)
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X
	for i in range(0, line.size(), 4):
		var stage := Node3D.new()
		root.add_child(stage)
		var some: Array = line.slice(i, i + 4)
		for j in some.size():
			var look: Dictionary = (some[j][1] as Dictionary).duplicate()
			look["name"] = some[j][0]
			var m: Dictionary = models.make_human(look)
			var r: Node3D = m["root"]
			stage.add_child(r)
			r.position.x = (j - (some.size() - 1) / 2.0) * 1.7
			r.rotation.y = 0.35
			if m.has("anim"):
				(m["anim"] as AnimationPlayer).play(str(m["roles"].get("idle", "idle")))
		cam.look_at_from_position(Vector3(0, 1.4, 6.4), Vector3(0, 1.1, 0))
		for f in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://weapon_sizes_%d.png" % (i / 4))
		stage.queue_free()
		await process_frame
