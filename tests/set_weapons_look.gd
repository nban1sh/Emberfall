extends SceneTree
## Crypt set weapons: checks that every set weapon and shield a class can still earn has a model of its own
## (assets/weapons/sets), that its handle runs through the fist, and what it costs to draw. With a window
## (xvfb-run) it also saves pictures to user://: weapons_rack_<n>.png with every model, and
## weapons_worn_<item>.png with its set worn at rest and in a swing, and weapons_grip_<item>.png with the hand
## on the handle. No world is built, so it takes
## seconds. "-- rack", "-- Oathchain Penitent" or "-- low" (the Low preset's armour) picks what is drawn.
## Exit code 1 if a check fails.

const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
const MAX_TRIS := 5600
const SET_DIR := "weapons/sets/"

var art
var models
var items := {}
var bad := 0
var cam: Camera3D
var stage: Node3D
var shots: Array = []   # [name, Callable]
var si := -1
var aim: Node3D
var wait := 0


func _initialize() -> void:
	art = ArtAssets.new()
	art.load_all()
	models = Models.new()
	models.art = art
	items = JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json"))["items"]
	var classes: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/classes.json"))["order"]
	var held: Array = []
	var fams := {}   # [set, class, spec] -> true
	for id in items:
		var d: Dictionary = items[id]
		if not d.has("set") or not (str(d.get("piece", "")) in ["weapon", "great", "shield"]):
			continue
		var who: Array = d.get("classes", classes).filter(func(c): return classes.has(c))
		if who.is_empty():
			continue
		held.append(id)
		fams["%s|%s|%s|%s" % [d["set"], who[0], id, str(d["piece"])]] = d
		_check(id, d)
	print("[weapons] ", held.size(), " set weapons and shields, ", bad, " problems")
	if DisplayServer.get_name() == "headless":
		quit(1 if bad > 0 else 0)
		return
	_light()
	var pick := Array(OS.get_cmdline_user_args())
	if pick.has("low"):
		art.smooth_parts = false
		pick.erase("low")
	var small: Array = held.filter(func(i): return float(items[i]["section"]) > 0 and items[i]["piece"] != "shield")
	small.sort_custom(func(a, b): return _size(a) < _size(b))
	if pick.is_empty() or pick.has("rack"):
		var n := 0
		for set_ids in [small.slice(0, 8), small.slice(8, 20), small.slice(20), held.filter(func(i): return items[i]["piece"] == "shield")]:
			shots.append(["rack_%d" % n, _rack.bind(set_ids)])
			n += 1
	for k in fams:
		var q: PackedStringArray = k.split("|")
		if q[3] == "shield" or not (pick.is_empty() or pick.has(q[0]) or pick.has(q[2])):
			continue
		shots.append(["worn_" + q[2], _worn.bind(q[2], q[1])])
		shots.append(["grip_" + q[2], _grip.bind(q[2], q[1])])


func _size(id: String) -> float:
	return (art.static_mesh("res://assets/" + str(items[id]["look"]["weapon_model"]))["aabb"] as AABB).size.y


func _fail(id: String, why: String) -> void:
	bad += 1
	print("[weapons] FAIL ", id, ": ", why)


func _check(id: String, d: Dictionary) -> void:
	var look: Dictionary = d.get("look", {})
	var shield: bool = d["piece"] == "shield"
	var file := str(look.get("shield_model" if shield else "weapon_model", ""))
	if not file.begins_with(SET_DIR) or not ResourceLoader.exists("res://assets/" + file):
		_fail(id, "no set model: " + file)
		return
	var r: Dictionary = art.static_mesh("res://assets/" + file)
	var mesh: Mesh = r["mesh"]
	if int(r["tris"]) > MAX_TRIS:
		_fail(id, "%d triangles" % r["tris"])
	if mesh.get_surface_count() != 1:
		_fail(id, "%d surfaces (one draw each)" % mesh.get_surface_count())
	if shield:
		return
	# The handle within the fist: centred on the origin and as thick as the fingers close round.
	var lo := Vector2(9, 9)
	var hi := Vector2(-9, -9)
	for v in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if absf(v.y) < 0.035 and Vector2(v.x, v.z).length() < 0.035:   # a knuckle bow is further out
			lo = lo.min(Vector2(v.x, v.z))
			hi = hi.max(Vector2(v.x, v.z))
	var c := (lo + hi) / 2.0
	var w := hi - lo
	if c.length() > 0.004:
		_fail(id, "handle is %.1f mm off the middle of the fist" % (c.length() * 1000.0))
	if minf(w.x, w.y) < 0.020 or maxf(w.x, w.y) > 0.042:
		_fail(id, "handle is %.0f x %.0f mm thick" % [w.x * 1000.0, w.y * 1000.0])


func _light() -> void:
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
	sun.light_color = Color("#fff0d8")
	sun.light_energy = 1.5
	root.add_child(sun)
	cam = Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X


func _node(id: String) -> Node3D:
	var look: Dictionary = items[id]["look"]
	if items[id]["piece"] == "shield":
		var s: Node3D = art.shield_model_node(str(look["shield_model"]))
		(s.get_child(0) as Node3D).transform = Transform3D.IDENTITY
		return s
	return art.weapon_node(str(items[id]["icon"][0]), str(look["weapon_model"]))


func _rack(ids: Array) -> void:
	var h := 0.0
	var x := 0.0
	var lo := 9.0
	for id in ids:
		var n := _node(id)
		stage.add_child(n)
		var bb: AABB = (n.get_child(0) as MeshInstance3D).mesh.get_aabb()
		n.position.x = x - bb.position.x
		n.rotation.y = -0.35
		x += bb.size.x + (0.12 if bb.size.y > 0.5 else 0.05)
		h = maxf(h, bb.end.y)
		lo = minf(lo, bb.position.y)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	var asp := float(root.size.x) / root.size.y
	cam.size = maxf((h - lo) * 1.08, (x + 0.1) / asp)
	cam.position = Vector3((x - 0.08) / 2.0, (h + lo) / 2.0, 4)
	cam.rotation = Vector3.ZERO


## The look of a character wearing a whole set, put together the way main.gd _player_look does.
func _dressed(id: String, cls: String, female: bool) -> Dictionary:
	var w: Dictionary = items[id]
	var specs: Array = w.get("specs", [""])
	var look := {"role": cls, "female": female, "skin": "#d5a074", "hair": "#2a1d14", "shield": false,
		"parts": {"head": "head_01", "hair": "", "beard": ""}, "colors": {}, "models": {}}
	var worn: Array = [id]
	for i in items:
		var d: Dictionary = items[i]
		if d.get("set", "") != w["set"] and not (int(d.get("section", 0)) == int(w["section"]) and d.has("specs") and w.has("specs")):
			continue
		if d.has("specs") and w.has("specs") and not d["specs"].any(func(s): return specs.has(s)):
			continue
		if not (d.get("classes", [cls]) as Array).has(cls) or d["piece"] in ["weapon", "great"]:
			continue
		if d["piece"] == "shield" and w["piece"] == "great":
			continue
		worn.append(i)
	for i in worn:
		var d: Dictionary = items[i]
		var lk: Dictionary = d.get("look", {}).duplicate(true)
		if lk.has("fine") and art.smooth_parts:
			for k in lk["fine"]:
				lk.get_or_add("models", {})[k] = lk["fine"][k]
				if k != "wrists":
					lk.get_or_add("parts", {})[k] = ""
		for k in ["parts", "models", "colors"]:
			if lk.has(k):
				var m: Dictionary = look[k].duplicate()
				m.merge(lk[k], true)
				lk[k] = m
		look.merge(lk, true)
		if d["piece"] == "shield":
			look["shield"] = true
	look["weapon"] = str(w["icon"][0])
	look["two_hand"] = bool(w.get("two_hand", false))
	look["_set"] = "great" if look["two_hand"] else {"stalker": "dual", "arcanist": "magic", "cleric": "sword"}.get(cls, "sword")
	if w.get("pair", false):
		look["off_weapon"] = look["weapon"]
		look["off_weapon_model"] = w["look"]["weapon_model"]
	return look


func _pose(m: Dictionary, words: Array, at: float) -> void:
	for p in (m["root"] as Node).find_children("*", "AnimationPlayer", true, false):
		var ap: AnimationPlayer = p
		for w in words:
			for a in ap.get_animation_list():
				if String(a).to_lower().contains(w):
					ap.play(a)
					ap.seek(ap.get_animation(a).length * at, true)
					ap.pause()
					return


## Four of the class in the set (the second one a woman): three at rest, one seen from behind, and one in a swing.
func _worn(id: String, cls: String) -> void:
	var great: bool = bool(items[id].get("two_hand", false))
	var rest: Array = ["gs_idle"] if great else (["mag_standing_idle"] if cls == "arcanist" else ["ss_idle"])
	var swing: Array = ["gs_slash"] if great else (["mag_standing_2h_cast"] if cls == "arcanist" else ["ss_slash"])
	for i in 4:
		var m: Dictionary = models.make_human(_dressed(id, cls, i == 1))
		var r: Node3D = m["root"]
		stage.add_child(r)
		r.position.x = i * 1.7
		r.rotation.y = [-0.6, 0.45, 0.0, PI - 0.5][i]
		_pose(m, swing if i == 2 else rest, 0.35 if i == 2 else 0.0)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.7
	cam.position = Vector3(2.55, 1.15, 8)
	cam.rotation = Vector3.ZERO


## Close-up of the hand on the handle, from the knuckle side and from the palm side.
func _grip(id: String, cls: String) -> void:
	var great: bool = bool(items[id].get("two_hand", false))
	var m: Dictionary = models.make_human(_dressed(id, cls, false))
	stage.add_child(m["root"])
	_pose(m, ["gs_idle"] if great else (["mag_standing_idle"] if cls == "arcanist" else ["ss_idle"]), 0.0)
	aim = (m["root"] as Node).get_meta("weapon_node")
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 0.75 if great else 0.5


func _process(_d: float) -> bool:
	if shots.is_empty():
		return false
	if wait > 0:
		wait -= 1
		if wait == 4 and aim != null:   # the hand is where the pose put it by now
			var c := aim.global_position + aim.global_basis.y.normalized() * (0.12 if cam.size > 0.6 else 0.03)
			cam.position = c + Vector3(-0.7, 0.45, 1.0)
			cam.look_at(c)
		if wait == 0:
			var f := "user://weapons_%s.png" % shots[si][0]
			root.get_texture().get_image().save_png(f)
		return false
	si += 1
	if si >= shots.size():
		quit(1 if bad > 0 else 0)
		return true
	if stage != null:
		stage.free()
	aim = null
	stage = Node3D.new()
	root.add_child(stage)
	(shots[si][1] as Callable).call()
	wait = 6
	return false
