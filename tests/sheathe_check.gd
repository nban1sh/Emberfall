extends SceneTree
## Weapons put away (scripts/sheathe.gd): one of each kind of weapon and shield, on people in shirts, in armour
## and in capes. Each puts their weapons away, stands, runs, and draws. Fails when what hangs on the body
## sinks into it or stands off it, when the cape comes through what hangs on the back, when a shaft drags on
## the ground, when the empty hands still play the weapon's moves, or when a fight finds the weapon anywhere
## but in the hand. No world is built. Run it with --fixed-fps 30; headless it takes under a minute.
## With a window it saves pictures to user:// instead: sheathe_<moment>_<side>.png. "-- only=2,5" picks people.

const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
const Sheathe = preload("res://scripts/sheathe.gd")
const DT := 1.0 / 30.0
const DEEP_M := {"stand": 0.03, "run": 0.07}   # a point of the body may be this far through a weapon or shield
const CAPE_M := 0.03
# [main hand, off hand, armour set, its class, cloak, woman, moves]
const PEOPLE := [
	["thanesworn_longsword", "thanesworn_shield", "", "warrior", "", false, "sword"],
	["throneguard_longsword", "gilded_templar_kite", "throneguard", "warrior", "throneguard_cloak", false, "sword"],
	["thanesworn_greatsword", "", "thanesworn", "warrior", "thanesworn_cloak", true, "great"],
	["crescent_halberd", "", "oathchain", "warrior", "oathchain_cloak", false, "polearm_axe"],
	["cairnlight_staff", "", "cairnlight", "arcanist", "cairnlight_cloak", true, "magic"],
	["lampkeeper_mace", "steel_roundel", "lampkeeper", "cleric", "lampkeeper_cloak", false, "holy"],
	["gravewind_knives", "gravewind_knives", "gravewind", "stalker", "", true, "dual"],
	["blackscale_thornblade", "", "blackscale", "stalker", "blackscale_cloak", false, "dual"],
]
const PLAN := [["away", 1.2], ["stand", 1.5], ["run", 1.6], ["fight", 0.4]]

var art
var models
var items := {}
var people: Array = []
var step := -1
var left := 0.0
var looked := false
var bad := 0
var said := {}
var cam: Camera3D
var shots: Array = []


func _initialize() -> void:
	art = ArtAssets.new()
	art.load_all()
	models = Models.new()
	models.art = art
	items = JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json"))["items"]
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.get_slice("=", 1)
	for i in PEOPLE.size():
		if only == "" or str(i) in only.split(","):
			_add(PEOPLE[i])
	if DisplayServer.get_name() != "headless":
		_light()


## The look main.gd _player_look gives a player with these things on.
func _look(q: Array) -> Dictionary:
	var look := {"role": q[3], "female": q[5], "skin": "#d5a074", "hair": "#2a1d14", "weapon": "", "shield": false, "sheathe": true, "_set": q[6],
		"parts": {"head": "head_01", "hair": "", "beard": "", "body": "cloth_00_body", "legs": "cloth_00_legs", "feet": "cloth_00_boots", "hands": "naked_gauntlets_S_01"}, "colors": {}, "models": {}}
	var worn: Array = [q[0], q[4]]
	if q[2] != "":
		worn.append_array(items.keys().filter(func(i): return i.begins_with(q[2] + "_") and not items[i].get("slot", "") in ["mainhand", "offhand", "back", "cloak"]))
	for i in worn:
		if i == "":
			continue
		var lk: Dictionary = items[i].get("look", {}).duplicate(true)
		for k in lk.get("fine", {}):
			lk.get_or_add("models", {})[k] = lk["fine"][k]
			if k != "wrists":
				lk.get_or_add("parts", {})[k] = ""
		for k in ["parts", "models"]:
			(look[k] as Dictionary).merge(lk.get(k, {}), true)
		for k in lk:
			if not k in ["parts", "models", "fine"]:
				look[k] = lk[k]
	var d: Dictionary = items[q[0]]
	look["weapon"] = "polearm" if str(d.get("wkind", "")) == "polearm" else str(d["icon"][0])
	look["two_hand"] = bool(d.get("two_hand", false))
	if items.has(q[1]) and items[q[1]].get("slot", "") == "offhand":
		look["shield"] = true
		look.merge(items[q[1]]["look"], true)
	elif q[6] == "dual":
		look["off_weapon"] = str(d["icon"][0])
		for k in ["model", "length", "texture", "axis", "flip", "tint"]:
			if d["look"].has("weapon_" + k):
				look["off_weapon_" + k] = d["look"]["weapon_" + k]
	return look


func _add(q: Array) -> void:
	var m: Dictionary = models.make_human(_look(q))
	root.add_child(m["root"])
	(m["root"] as Node3D).position.x = people.size() * 1.7
	var nm := "%s%s" % [q[0], " and " + q[1] if q[1] != "" else ""]
	var s = m.get("sheathe")
	if s == null:
		_fail(nm, "can't put anything away")
		return
	var sk: Skeleton3D = s.get_parent()
	var p := {"name": nm, "m": m, "s": s, "sk": sk, "pose": [], "z": 0.0}
	sk.skeleton_updated.connect(func():
		p["pose"] = range(sk.get_bone_count()).map(func(b): return sk.get_bone_global_pose(b)))
	people.append(p)
	models.sheathe(m, false, false)


func _fail(who: String, why: String) -> void:
	if said.has(who + why.left(18)):
		return
	said[who + why.left(18)] = true
	bad += 1
	print("[sheathe] FAIL ", who, ": ", why)


func _process(_d: float) -> bool:
	if not shots.is_empty():
		return _shoot()
	left -= DT
	if left <= 0.0 and step >= 0 and not looked:
		looked = true
		for p in people:
			_check(p, PLAN[step][0])
		if cam != null:
			shots = [["back", 180.0], ["side", 70.0]] if PLAN[step][0] != "fight" else [["front", 0.0]]
			_aim()
			return false
	if left <= 0.0:
		step += 1
		if step >= PLAN.size():
			return _done()
		left = PLAN[step][1]
		looked = false
		if PLAN[step][0] == "fight":
			for p in people:
				models.sheathe(p["m"], false, true)
				for it in p["s"]._items:
					if (it["node"] as Node).get_parent() != it["hand"][0]:
						_fail(p["name"], "a fight starts and the weapon isn't in the hand")
	for p in people:
		var m: Dictionary = p["m"]
		var what: String = PLAN[step][0]
		var r: Node3D = m["root"]
		if what != "fight":
			models.sheathe(m, true, false)
		m["fighting"] = what == "fight"
		m["ground"] = Vector2(0, 7.5) if what == "run" else Vector2.ZERO
		if what == "run":
			r.position.z += 7.5 * DT
		models.animate(m, 0.0, what == "run", 1.0 if what == "run" else 0.0, DT)
		if what == "fight":
			models.attack_pose(m, 1.0)
		elif not p["s"].away and left < 0.5 and what == "away":
			_fail(p["name"], "the weapons are still in the hands")
	return false


func _done() -> bool:
	print("[sheathe] ", people.size(), " people, ", bad, " problems")
	quit(1 if bad > 0 else 0)
	return true


# ---------------- the checks ----------------
func _check(p: Dictionary, what: String) -> void:
	var s = p["s"]
	if what == "fight":
		for it in s._items:
			if not (it["node"] as Node3D).transform.is_equal_approx(it["hand"][1]):
				_fail(p["name"], "the weapon isn't where the hand holds it")
		return
	if what == "away":
		return
	var clip := String((p["m"]["anim"] as AnimationPlayer).current_animation)
	if clip.begins_with("gs_") or clip.begins_with("ss_"):
		_fail(p["name"], "%s: empty hands play %s" % [what, clip])
	var sk: Skeleton3D = p["sk"]
	for it in s._items:
		var bone: int = s._b["chest"] if it["spot"] == "back" else s._b["hips"]
		var frame: Transform3D = (p["pose"][bone] as Transform3D) * (it["stow"][0] as Node3D).transform
		var place: Transform3D = it["stow"][1]
		var on_back: bool = it["spot"] == "back"
		var side := 1.0 if it["right"] else -1.0
		# the weapon's face toward the body, by cells
		var face := {}
		for v in Sheathe._cloud(it["node"]):
			var q: Vector3 = place * v
			var h := -q.z if on_back else q.x * side
			var c := Vector2i(floori((q.x if on_back else q.z) / 0.03), floori(q.y / 0.03))
			if not face.has(c) or face[c] > h:
				face[c] = h
			if (sk.transform * frame * q).y * 1.0 < 0.0 and what == "stand":
				_fail(p["name"], "it drags on the ground")
		var got := {false: -INF, true: -INF}      # the body, the cape
		for e in _points(p, frame.affine_inverse()):
			var q: Vector3 = e[0]
			var h := -q.z if on_back else q.x * side
			var c := Vector2i(floori((q.x if on_back else q.z) / 0.03), floori(q.y / 0.03))
			if h > 0.0 and face.has(c):
				got[e[1]] = maxf(got[e[1]], h - face[c])
		print("[sheathe] %-52s %-6s %-5s body %4.0f mm, cape %4.0f mm" % [p["name"], what, it["kind"], got[false] * 1000.0, got[true] * 1000.0])
		if got[false] > DEEP_M[what]:
			_fail(p["name"], "%s: the %s is %.0f mm into the body" % [what, it["kind"], got[false] * 1000.0])
		if got[true] > CAPE_M and on_back:
			_fail(p["name"], "%s: the cape comes %.0f mm through the %s" % [what, got[true] * 1000.0, it["kind"]])
		if what == "stand" and maxf(got[false], got[true]) < -0.08:
			_fail(p["name"], "the %s hangs %.0f mm off the body" % [it["kind"], -maxf(got[false], got[true]) * 1000.0])


## Points of the body but its arms, as posed, in a frame: [point, on the cape].
func _points(p: Dictionary, to: Transform3D) -> Array:
	var sk: Skeleton3D = p["sk"]
	var out: Array = []
	for n in (p["m"]["root"] as Node).find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		if mi.skin == null or not mi.is_visible_in_tree() or mi.get_node_or_null(mi.skeleton) != sk:
			continue
		var kind := PackedInt32Array()
		var turn: Array[Transform3D] = []
		for i in mi.skin.get_bind_count():
			var bn := String(mi.skin.get_bind_name(i))
			var b := sk.find_bone(bn) if bn != "" else mi.skin.get_bind_bone(i)
			var low := sk.get_bone_name(maxi(b, 0)).to_lower()
			kind.append(2 if low.contains("arm") or low.contains("hand") else (1 if low.contains("cape") else 0))
			turn.append(to * (p["pose"][maxi(b, 0)] as Transform3D) * mi.skin.get_bind_pose(i))
		for si in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var per := bs.size() / vs.size()
			for i in range(0, vs.size(), maxi(1, vs.size() / 3000)):
				var kd := kind[bs[i * per]]
				if kd == 2:
					continue
				var q := Vector3.ZERO
				for k in per:
					if ws[i * per + k] > 0.0:
						q += (turn[bs[i * per + k]] * vs[i]) * ws[i * per + k]
				out.append([q, kd == 1])
	return out


# ---------------- the pictures ----------------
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
	sun.light_energy = 1.5
	root.add_child(sun)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	root.add_child(cam)
	cam.add_child(sun)
	sun.rotation_degrees = Vector3(-38, 30, 0)
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X


var _wait := 0


## Everyone stops where they are and is looked at from each side.
func _aim() -> void:
	for p in people:
		(p["m"]["root"] as Node3D).process_mode = Node.PROCESS_MODE_DISABLED
		(p["m"]["root"] as Node3D).rotation.y = deg_to_rad(shots[0][1])
	cam.size = maxf(2.5, people.size() * 1.7 / (float(root.size.x) / root.size.y))
	cam.position = Vector3((people.size() - 1) * 0.85, 1.05, (people[0]["m"]["root"] as Node3D).position.z + 8)
	_wait = 3


func _shoot() -> bool:
	_wait -= 1
	if _wait > 0:
		return false
	var s: Array = shots.pop_front()
	root.get_texture().get_image().save_png("user://sheathe_%s_%s.png" % [PLAN[step][0], s[0]])
	if not shots.is_empty():
		_aim()
		return false
	for p in people:
		(p["m"]["root"] as Node3D).process_mode = Node.PROCESS_MODE_INHERIT
		(p["m"]["root"] as Node3D).rotation.y = 0.0
	return false
