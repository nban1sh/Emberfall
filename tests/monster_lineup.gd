extends SceneTree
## Monster line-up: stands every creature type from enemies.json beside the player, measures how tall
## each one really is on screen (posed, not the file's bounding box), and saves pictures to
## user://lineup_<group>.png when run with a window (xvfb-run). It builds the models without the world,
## so it runs in seconds ("-- woods barrow" picks groups). Exit code 1 if a creature breaks a rule in the checks at the bottom.

const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
const Crypt = preload("res://scripts/crypt.gd")
const SkeletonModel = preload("res://scripts/skeleton_model.gd")
const GROUPS := {
	"woods": ["wolf", "boar", "goblin", "alpha"],
	"barrow": ["skeleton", "ghoul", "zombie", "warden", "bonecaller", "gravewife", "gutmaw", "hollow_king"],
	"gaol": ["gaol_skeleton", "starved_prisoner", "chained_thrall", "gaol_warden", "keeper_hollis", "mother_wrack", "gaoler"],
	"deep": ["deep_goblin", "goblin_cutthroat", "goblin_brute", "cave_lurker", "gorrak", "skrag", "brood_queen"],
	"vault": ["ember_dead", "cinder_ghoul", "ash_priest", "ember_brute", "ashen_abbot", "cinderhulk"]}
# The Barrow (crypt floors 1-3) holds only the dead.
const UNDEAD_ONLY_FLOORS := 3
const GOBLINS := ["goblin", "deep_goblin", "goblin_cutthroat"]

var crypt = Crypt.new()
var models
var types := {}
var row: Node3D
var live: Array = []
var cam: Camera3D
var names: Array = GROUPS.keys()
var gi := -1
var wait := 0
var bad := 0
var human_h := 0.0


func _initialize() -> void:
	var art = ArtAssets.new()
	art.load_all()
	models = Models.new()
	models.art = art
	var pick := OS.get_cmdline_user_args()   # e.g. -- woods barrow: only those groups
	if not pick.is_empty():
		names = Array(pick)
	types = JSON.parse_string(FileAccess.get_file_as_string("res://data/enemies.json"))["types"]
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#59625f")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.7, 0.85)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 28, 0)
	sun.light_color = Color("#fff0d8")
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 40)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("#6d6a58")
	ground.material_override = gm
	root.add_child(ground)
	cam = Camera3D.new()
	cam.fov = 24
	root.add_child(cam)
	cam.make_current()


## Height of the posed skinned meshes: every vertex moved by its bones, as the renderer does.
func _posed_height(n: Node3D) -> float:
	var lo := 1.0e9
	var hi := -1.0e9
	for mi0 in n.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = mi0
		if not mi.is_visible_in_tree() or mi.skin == null or mi.mesh == null:
			continue
		var sk := mi.get_node_or_null(mi.skeleton) as Skeleton3D
		if sk == null:
			continue
		var mats: Array = []
		for b in mi.skin.get_bind_count():
			var bi := mi.skin.get_bind_bone(b)
			if String(mi.skin.get_bind_name(b)) != "":
				bi = sk.find_bone(mi.skin.get_bind_name(b))
			mats.append(sk.global_transform * sk.get_bone_global_pose(maxi(bi, 0)) * mi.skin.get_bind_pose(b))
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var per := bo.size() / maxi(v.size(), 1)
			for i in range(0, v.size(), 1 + v.size() / 6000):
				var y := 0.0
				for k in per:
					var wt := w[i * per + k]
					if wt > 0.0:
						y += wt * (mats[bo[i * per + k]] as Transform3D * v[i]).y
				lo = minf(lo, y)
				hi = maxf(hi, y)
	return hi - lo


func _make(t: String) -> Node3D:
	var look: Dictionary = types[t].duplicate()
	look["variant"] = 0
	var m: Dictionary = models.make_beast(look)
	var r: Node3D = m["root"]
	live.append(m)
	if types[t].has("dead") and not r.has_meta("dead_dressed"):
		bad += 1
		print("[lineup] FAIL %s has no body of its own" % t)
	if Crypt.BONY.has(t):
		SkeletonModel.dress(r, Crypt.BONY[t], Crypt.BONE_TINT.get(t, Color(1, 1, 1)), bool(types[t].get("bone_armor", false)))
	if Crypt.DEEP_LOOK.has(t):
		crypt._dress_deep({"m": m, "mob_type": t, "r": 0.5})
	return r


func _next() -> void:
	if row != null:
		row.free()
	row = Node3D.new()
	live.clear()
	root.add_child(row)
	var who: Array = GROUPS[names[gi]]
	var x := 0.0
	var human: Dictionary = models.make_human({"skin": "#d5a074", "hair": "#2a1d14", "role": "warrior"})
	row.add_child(human["root"])
	live.append(human)
	human["root"].set_meta("t", "player")
	for t in who:
		var r := _make(t)
		row.add_child(r)
		var gap := 1.5 if float(types[t].get("scale", 1.0)) < 1.3 else 2.1
		x += gap
		r.position.x = x
		r.rotation.y = 0.35 if str(types[t].get("model")) in ["goblin", "orc", "skeleton"] else 0.9
		r.set_meta("t", t)
		x += gap - 1.5
	var wide := x + 2.4
	var d := wide * 0.5 / tan(deg_to_rad(cam.fov * 0.5)) / (float(root.size.x) / root.size.y)
	cam.position = Vector3(x * 0.5, 1.5, maxf(d, 6.0))
	cam.look_at(Vector3(x * 0.5, 1.15, 0))


func _process(_dt: float) -> bool:
	wait += 1
	for m in live:
		models.animate(m, 0.0, false, 1.0, 0.05)
	if gi >= 0 and wait < 14:
		return false
	if gi >= 0:
		for r in row.get_children():
			var h := _posed_height(r)
			var t := str(r.get_meta("t"))
			if t == "player":
				human_h = h
			print("[lineup] %s %s height=%.2f" % [names[gi], t, h])
			if t in GOBLINS and h > human_h * 0.75:
				bad += 1
				print("[lineup] FAIL %s is %.0f%% of the player's height, goblins stay under 75%%" % [t, 100.0 * h / human_h])
		if DisplayServer.get_name() != "headless":
			root.get_texture().get_image().save_png("user://lineup_%s.png" % names[gi])
	gi += 1
	wait = 0
	if gi < names.size():
		_next()
		return false
	_check_barrow()
	print("[lineup] ", "FAIL %d" % bad if bad > 0 else "all good")
	quit(1 if bad > 0 else 0)
	return true


## Floors 1-3 may only spawn undead, from spawn points, ambushes and boss summons alike.
func _check_barrow() -> void:
	var b: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/barrow.json"))
	var found := {}
	for t in b["spawns"]:
		for p in b["spawns"][t]:
			if int(p[0] / 100.0) < UNDEAD_ONLY_FLOORS:
				found[t] = true
	for e in b["events"]:
		for s in e.get("spawn", []):
			if int(float(s[1]) / 100.0) < UNDEAD_ONLY_FLOORS:
				found[s[0]] = true
	for t in found.keys():
		if types[t].has("summon"):
			found[str(types[t]["summon"]["type"])] = true
	for t in found:
		if str(types[t].get("model")) != "skeleton":
			bad += 1
			print("[lineup] FAIL living creature on the Barrow floors: ", t)
