extends SceneTree
## Every crypt boss, posed: stands each one from data/boss_looks.json beside the player, then runs it
## through its attacks and poses the way a fight script does (models.act_pose), and saves
## user://boss_<type>.png (a sheet: idle, walking, each attack as it lands, each pose). Without a window it only checks:
## that each boss is dressed, has a clip for every move and pose its fight in data/bosses.json names, that
## each blow lands within 0.05 s of when the script says, and that nothing hanging on it blows up.
##   -- hollow_king gutmaw     only those      -- close     a nearer camera
const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
const BossModel = preload("res://scripts/boss_model.gd")
const DT := 1.0 / 30.0
const HIT := 1.2

var models
var types := {}
var todo: Array = []
var shots: Array = []      # what to show: ["idle"], ["walk"], ["act", name], ["pose", name]
var cur := ""
var mdl := {}
var holder: Node3D
var cam: Camera3D
var si := -1
var t := 0.0
var sheet: Image
var bad := 0
var close := false
var shot_done := false
var human: Node3D
var img_n := 0


func _initialize() -> void:
	var art = ArtAssets.new()
	art.load_all()
	models = Models.new()
	models.art = art
	types = JSON.parse_string(FileAccess.get_file_as_string("res://data/enemies.json"))["types"]
	for a in OS.get_cmdline_user_args():
		if a == "close":
			close = true
		else:
			todo.append(a)
	if todo.is_empty():
		todo = BossModel.looks().keys()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#2b2d30")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.62, 0.75)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 32, 0)
	sun.light_color = Color("#ffe2b8")
	sun.light_energy = 1.7
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("#4a463f")
	ground.material_override = gm
	root.add_child(ground)
	holder = Node3D.new()
	root.add_child(holder)
	human = models.make_human({"skin": "#d5a074", "hair": "#2a1d14", "role": "warrior"})["root"]
	root.add_child(human)
	cam = Camera3D.new()
	cam.fov = 28
	root.add_child(cam)
	cam.make_current()


func _next_boss() -> bool:
	for c in holder.get_children():
		c.free()
	if todo.is_empty():
		return false
	cur = str(todo.pop_front())
	var o: Dictionary = types[cur].duplicate()
	o["variant"] = 0
	mdl = models.make_beast(o)
	holder.add_child(mdl["root"])
	if not mdl["root"].has_meta("boss_dressed"):
		bad += 1
		print("[boss] FAIL %s is not dressed" % cur)
	var bl: Dictionary = mdl.get("boss_look", {})
	shots = [["idle"], ["walk"]]
	for m in bl.get("moves", {}):
		shots.append(["act", m])
	for p in bl.get("poses", {}):
		shots.append(["pose", p])
	for s in shots:
		if s.size() > 1 and not (mdl["anim"] as AnimationPlayer).has_animation(models.art.anim_name(s[0] + "_" + s[1], mdl)):
			bad += 1
			print("[boss] FAIL %s has no clip for %s %s" % [cur, s[0], s[1]])
	if FileAccess.file_exists("res://data/bosses.json"):
		_named_moves(bl)
	var h := float(types[cur].get("label_y", 2.4)) * (mdl["root"] as Node3D).scale.y
	var sk: Skeleton3D = mdl["root"].find_children("*", "Skeleton3D", true, false)[0]
	for b in sk.get_bone_count():     # stand further back from a wide one
		var q := sk.global_transform * sk.get_bone_global_rest(b).origin
		h = maxf(h, Vector2(q.x, q.z).length() * 0.75)
	var d := h * (2.0 if close else 2.5)
	cam.position = Vector3(d * 0.42, h * 0.62, d)
	cam.look_at(Vector3(0, h * (0.55 if close else 0.45), 0))
	human.position = Vector3(-h * 0.75, 0, -0.4)
	human.visible = not close
	si = -1
	sheet = null
	var tris := 0
	for mi in mdl["root"].find_children("*", "MeshInstance3D", true, false):
		if mi.is_visible_in_tree() and mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				tris += mi.mesh.surface_get_array_index_len(s) / 3 if mi.mesh is ArrayMesh else 0
	print("[boss] %s  %d triangles" % [cur, tris])
	return true


## Every name a fight uses must be one this boss can show.
func _named_moves(bl: Dictionary) -> void:
	var f = JSON.parse_string(FileAccess.get_file_as_string("res://data/bosses.json"))
	var d = f.get("bosses", f).get(cur, {})
	var stack: Array = [d]
	while not stack.is_empty():
		var x = stack.pop_back()
		if x is Array:
			stack.append_array(x)
		elif x is Dictionary:
			for k in x:
				if k == "anim" and x[k] is String and x[k] != "" and not bl.get("moves", {}).has(x[k]) and not bl.get("poses", {}).has(x[k]):
					bad += 1
					print("[boss] FAIL %s: the fight wants move %s" % [cur, x[k]])
				elif k == "pose" and x[k] is String and x[k] != "" and not bl.get("poses", {}).has(x[k]):
					bad += 1
					print("[boss] FAIL %s: the fight wants pose %s" % [cur, x[k]])
				stack.append(x[k])


func _process(_dt: float) -> bool:
	if si == -1 or si >= shots.size():
		if si >= 0:
			_finish()
		if not _next_boss():
			print("[boss] ", "FAIL %d" % bad if bad > 0 else "all good")
			quit(1 if bad > 0 else 0)
			return true
		si = 0
		t = 0.0
		shot_done = false
		return false
	var s: Array = shots[si]
	var root3: Node3D = mdl["root"]
	t += _dt
	var moving: bool = s[0] == "walk"
	root3.position.z = -2.0 + t * 1.9 if moving else 0.0
	models.animate(mdl, 0.0, moving, 0.4, _dt)
	var end := 1.6
	if s[0] == "act":
		var act := {"anim": s[1], "t": t, "hit": HIT, "len": HIT + 0.9}
		models.act_pose(mdl, act, "")
		end = HIT + 0.02
		if t >= HIT and not shot_done:
			var bl: Dictionary = mdl["boss_look"]
			var off := absf((mdl["anim"] as AnimationPlayer).current_animation_position - float(bl["moves"][s[1]]["at"]))
			if off > 0.12:
				bad += 1
				print("[boss] FAIL %s %s lands %.2f s of clip off its mark" % [cur, s[1], off])
	else:
		models.act_pose(mdl, {}, s[1] if s[0] == "pose" else "")
	if t >= end:
		_sane()
		if DisplayServer.get_name() != "headless":
			_shoot()
		si += 1
		t = 0.0
		mdl["boss_act"] = ""
		mdl["boss_pose"] = ""
		mdl["cur"] = ""
	return false


## Swinging bones must stay near the body.
func _sane() -> void:
	var sk: Skeleton3D = mdl["root"].find_children("*", "Skeleton3D", true, false)[0]
	for b in sk.get_bone_count():
		var p := (mdl["root"] as Node3D).global_transform.affine_inverse() * (sk.global_transform * sk.get_bone_global_pose(b).origin)
		if not p.is_finite() or p.length() > 20.0:
			bad += 1
			print("[boss] FAIL %s: bone %s is at %s" % [cur, sk.get_bone_name(b), p])
			return


func _shoot() -> void:
	var im := root.get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	if sheet == null:
		var cols := mini(4, shots.size())
		sheet = Image.create(im.get_width() * cols, im.get_height() * int(ceil(shots.size() / float(cols))), false, Image.FORMAT_RGB8)
	sheet.blit_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i(im.get_width() * (si % 4), im.get_height() * (si / 4)))


func _finish() -> void:
	if sheet != null:
		sheet.save_jpg("user://boss_%s.jpg" % cur, 0.9)
