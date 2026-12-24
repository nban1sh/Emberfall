extends SceneTree
## Uniforms of the fort's guards and the rangers, and the townspeople's work clothes: checks that everyone in
## data/npcs.json has an outfit and that its model loads, counts the meshes and
## triangles each person costs, and with a window (xvfb-run) saves pictures of them from the front and the back.
## godot --path . --script res://tests/uniforms_look.gd -- shots=<folder> [only=brom,hilde] [near] [low] [move=walk]
## Exit code 1 if a uniform is missing or costs too much.

const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
const MAX_TRIANGLES := 53000   # one person with weapon and shield up close; the far versions cut it down from a few metres on

var shots := "user://uniforms"
var only: PackedStringArray = []
var near := false
var move := "idle"
var bad := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	var art = ArtAssets.new()
	art.load_all()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
		elif a.begins_with("only="):
			only = a.trim_prefix("only=").split(",")
		elif a.begins_with("move="):
			move = a.trim_prefix("move=")
		elif a == "near":
			near = true
		elif a == "low":
			art.smooth_parts = false
	var models = Models.new()
	models.art = art
	var npcd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/npcs.json"))
	var line: Array = [["patrol", "Fort Guard", npcd["guard_look"]]]
	for n in npcd["npcs"]:
		if n["look"].has("monster"):
			continue   # a goblin or a wight has a creature's body and no outfit
		line.append([str(n["id"]), str(n["name"]), n["look"]])
	for n in npcd["patrols"]:
		if n.has("look"):
			line.append([str(n["id"]), str(n["name"]), n["look"]])
	if not only.is_empty():
		line = line.filter(func(l: Array) -> bool: return only.has(l[0]))
	var people: Array = []
	for l in line:
		var look: Dictionary = (l[2] as Dictionary).duplicate(true)
		look["name"] = l[1]
		var m: Dictionary = models.make_human(look)
		people.append([l[0], m])
		_count(l[0], look, m["root"])
	if DisplayServer.get_name() != "headless":
		await _pictures(people)
	quit(1 if bad > 0 else 0)


func _count(who: String, look: Dictionary, r: Node3D) -> void:
	var draws := 0
	var tris := 0
	var uniform := false
	var stack: Array = [r]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is Node3D and not (n as Node3D).visible:
			for c in n.get_children():
				stack.erase(c)
			continue
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mesh: Mesh = (n as MeshInstance3D).mesh
			draws += mesh.get_surface_count()
			for s in mesh.get_surface_count():
				var arrays := mesh.surface_get_arrays(s)
				var ix = arrays[Mesh.ARRAY_INDEX]
				tris += (ix.size() if ix != null else arrays[Mesh.ARRAY_VERTEX].size()) / 3
			if n.has_meta("uniform"):
				uniform = true
	print("[uniforms] %s: %d draws, %d triangles" % [who, draws, tris])
	if not look.has("uniform"):
		bad += 1
		print("[uniforms] FAIL %s: has no outfit, so wears the plain tunic" % who)
	elif not uniform:
		bad += 1
		print("[uniforms] FAIL %s: the uniform did not load" % who)
	elif tris > MAX_TRIANGLES:
		bad += 1
		print("[uniforms] FAIL %s: over %d triangles" % [who, MAX_TRIANGLES])


func _pictures(people: Array) -> void:
	DirAccess.make_dir_recursive_absolute(shots)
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
	sun.shadow_enabled = true
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 26.0
	root.add_child(cam)
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X
	var per := 1 if near else 5
	for i in range(0, people.size(), per):
		var some: Array = people.slice(i, i + per)
		var stage := Node3D.new()
		root.add_child(stage)
		for j in some.size():
			var r: Node3D = some[j][1]["root"]
			stage.add_child(r)
			r.position.x = (j - (some.size() - 1) / 2.0) * 1.5
			if some[j][1].has("anim"):
				var ap: AnimationPlayer = some[j][1]["anim"]
				ap.play(str(some[j][1]["roles"].get(move, some[j][1]["roles"].get("idle", "idle"))))
				ap.seek(0.35, true)
		var d := 5.2 if near else 6.2
		cam.look_at_from_position(Vector3(0, 1.4, d), Vector3(0, 1.12, 0))
		for side in [["front", 0.4], ["back", PI + 0.4]]:
			for p in some:
				(p[1]["root"] as Node3D).rotation.y = side[1]
			for f in 6:
				await process_frame
			await RenderingServer.frame_post_draw
			var nm := "%s_%s%s.png" % [some[0][0] if near else "line%d" % (i / per), side[0], "" if move == "idle" else "_" + move]
			root.get_texture().get_image().save_png(shots.path_join(nm))
		stage.queue_free()
		await process_frame
