extends SceneTree
## How a staff is carried: an Arcanist with a crypt staff and one with an ordinary staff, posed at eight
## moments of each standing and moving clip. For every moment it measures the staff's lean from upright,
## how far its foot is off the ground and how near the shaft comes to the head, trunk and legs, and fails
## when a carried staff lies over, drags or passes through the body. With a window (xvfb-run) it also saves
## user://staff_<clip>.png: the eight moments from the side and from the front. "-- run idle" picks clips,
## "cleric" and "woman" change who holds it, "robes" puts them in the Cinderweave set, "two" gives them the
## two-handed staff and scythe, one or two item ids (shepherds_staff) other staves, and "hand" looks at the
## fist close up.
## No world is built, so it takes seconds. Exit code 1 if a check fails.

const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
const ROLES := ["idle", "walk", "run", "walk_back", "run_back", "strafe_left", "strafe_right", "run_left", "run_right", "jump", "fall", "attack", "cast", "hit"]
const CARRIED := ["idle", "walk", "run", "walk_back", "run_back", "strafe_left", "strafe_right", "run_left", "run_right", "fall"]
const N := 8
const STAVES := ["cinderweave_staff", "apprentice_staff"]
const TWO_HANDED := ["stormglass_staff", "moonreap_scythe"]
const MAX_LEAN := 60.0        # degrees from upright, for a carried staff (at a run it leans forward)
const HEAD_CLEAR := 0.2       # metres from the shaft to the middle of the neck and head
const TRUNK_CLEAR := 0.22
const LEG_CLEAR := 0.1

var art
var models
var cls := "arcanist"
var picks: Array = []
var staves: Array = STAVES
var flags := {}
var items := {}
var ri := -1
var wait := 0
var bad := 0
var stage: Node3D
var cam: Camera3D
var people: Array = []


func _initialize() -> void:
	art = ArtAssets.new()
	art.load_all()
	models = Models.new()
	models.art = art
	var args := Array(OS.get_cmdline_user_args())
	for fl in ["cleric", "woman", "robes", "two", "hand"]:
		flags[fl] = args.has(fl)
		args.erase(fl)
	if flags["cleric"]:
		cls = "cleric"
	if flags["two"]:
		staves = TWO_HANDED
	items = JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json"))["items"]
	var named: Array = args.filter(func(a): return items.has(a))
	if not named.is_empty():
		staves = [named[0], named[-1]]
	picks = args.filter(func(a): return not items.has(a))
	if picks.is_empty():
		picks = ROLES
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#8997a4")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.78, 0.9)
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 30, 0)
	sun.light_energy = 1.5
	root.add_child(sun)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	root.add_child(cam)
	cam.make_current()
	cam.size = 5.0
	cam.position = Vector3(6.3, 0.15, 12)


func _person(id: String, at: Vector3, turn: float) -> Dictionary:
	var look := {"role": cls, "female": flags["woman"], "skin": "#d5a074", "hair": "#2a1d14", "shield": false, "weapon": "staff",
		"parts": {"head": "head_01", "hair": "", "beard": ""}, "colors": {}, "models": {}, "_set": "magic" if cls == "arcanist" else "holy"}
	if flags["robes"]:
		for i in items:
			if items[i].get("set", "") != items["cinderweave_staff"]["set"] or not items[i].has("look") or items[i]["piece"] == "weapon":
				continue
			var lk: Dictionary = items[i]["look"]
			look["parts"].merge(lk.get("parts", {}), true)
			look["colors"].merge(lk.get("colors", {}), true)
			for k in lk.get("fine", {}):
				look["models"][k] = lk["fine"][k]
				if k != "wrists":
					look["parts"][k] = ""
	look.merge(items[id]["look"], true)
	look["two_hand"] = bool(items[id].get("two_hand", false))
	var m: Dictionary = models.make_human(look)
	stage.add_child(m["root"])
	m["root"].position = at
	m["root"].rotation.y = turn
	return m


func _show(role: String) -> void:
	if stage != null:
		stage.free()
	stage = Node3D.new()
	root.add_child(stage)
	people.clear()
	for row in 2:
		for i in N:
			var m := _person(staves[row], Vector3(i * 1.8, 0.2 - row * 2.4, 0), PI / 2 if row == 0 else 0.0)
			var ap: AnimationPlayer = m["anim"]
			var nm: String = art.anim_name(role, m)
			ap.play(nm)
			ap.seek(ap.get_animation(nm).length * i / N, true)
			ap.pause()
			var sk: Skeleton3D = (m["root"] as Node).find_children("*", "Skeleton3D", true, false)[0]
			var pp := {"m": m, "sk": sk, "pose": {}, "clip": nm}
			# the pose as drawn, with the hand's and arm's corrections in it
			sk.skeleton_updated.connect(func():
				for b in sk.get_bone_count():
					pp["pose"][b] = sk.get_bone_global_pose(b))
			people.append(pp)


func _bone(sk: Skeleton3D, n: String) -> int:
	for b in sk.get_bone_count():
		if sk.get_bone_name(b).to_lower().trim_prefix("pt_") == n:
			return b
	return -1


func _measure(role: String) -> void:
	for row in 2:
		var rows := []
		for i in N:
			var p: Dictionary = people[row * N + i]
			var r: Node3D = p["m"]["root"]
			var sk: Skeleton3D = p["sk"]
			var wn: Node3D = r.get_meta("weapon_node")
			var mi: MeshInstance3D = wn.get_child(0)
			var inv := r.global_transform.affine_inverse()
			var up := (inv.basis * wn.global_basis.y).normalized()
			var lo := 9.0
			var hi := -9.0
			var o := inv * wn.global_position
			var bb := mi.mesh.get_aabb()
			for c in 8:
				var h := (inv * (mi.global_transform * bb.get_endpoint(c)) - o).dot(up)
				lo = minf(lo, h)
				hi = maxf(hi, h)
			var a := o + up * lo
			var b := o + up * hi
			var near := {}
			for seg in [["neck", "head", "head"], ["hips", "neck", "trunk"], ["leftupleg", "leftleg", "legs"], ["rightupleg", "rightleg", "legs"], ["leftleg", "leftfoot", "legs"], ["rightleg", "rightfoot", "legs"]]:
				var s0 := _bone(sk, seg[0])
				var s1 := _bone(sk, seg[1])
				if s0 == -1 or s1 == -1:
					continue
				var q0: Vector3 = inv * sk.global_transform * (p["pose"].get(s0, sk.get_bone_global_pose(s0)) as Transform3D).origin
				var q1: Vector3 = inv * sk.global_transform * (p["pose"].get(s1, sk.get_bone_global_pose(s1)) as Transform3D).origin
				if seg[2] == "head":
					q1 += (q1 - q0).normalized() * 0.15
				var cl := Geometry3D.get_closest_points_between_segments(a, b, q0, q1)
				near[seg[2]] = minf(near.get(seg[2], 9.0), cl[0].distance_to(cl[1]))
			if CARRIED.has(role):
				var lean := rad_to_deg(up.angle_to(Vector3.UP))
				var why := ""
				if lean > MAX_LEAN:
					why = "lies over at %d degrees" % int(lean)
				elif a.y < -0.02:
					why = "goes %.2f m into the ground" % -a.y
				elif not flags["two"] and (near.get("head", 0.0) < HEAD_CLEAR or near.get("trunk", 0.0) < TRUNK_CLEAR or near.get("legs", 0.0) < LEG_CLEAR):
					why = "comes too near the body: head %.2f, trunk %.2f, legs %.2f" % [near.get("head", 0.0), near.get("trunk", 0.0), near.get("legs", 0.0)]
				if why != "":
					bad += 1
					print("[staff] FAIL ", role, " ", i, "/", N, ": the staff ", why)
			if flags["two"] and CARRIED.has(role):
				var lh := _bone(sk, "lefthandmiddle1")
				var lp: Vector3 = inv * sk.global_transform * (p["pose"][lh] as Transform3D).origin
				var off := (lp - o - up * (lp - o).dot(up)).length()
				if off > 0.07:
					bad += 1
					print("[staff] FAIL %s %d/%d: the left knuckles are %.2f m off the handle" % [role, i, N, off])
			rows.append("%d/%d/%d f%.2f y%.2f h%.2f t%.2f l%.2f" % [int(rad_to_deg(up.angle_to(Vector3.UP))), int(rad_to_deg(atan2(up.z, up.y))), int(rad_to_deg(atan2(up.x, up.y))), a.y, o.y, near.get("head", 9), near.get("trunk", 9), near.get("legs", 9)])
		print("[staff] ", role, " (", people[row * N]["clip"], ") ", staves[row])
		for x in rows:
			print("   ", x)


func _process(_d: float) -> bool:
	if wait > 0:
		wait -= 1
		if wait == 1:
			_measure(picks[ri])
		if wait == 2 and flags["hand"]:
			var h: Vector3 = (people[2]["m"]["root"].get_meta("weapon_node") as Node3D).global_position
			cam.size = 0.8
			cam.position = h + Vector3(-0.6, 0.3, 2.0)
			cam.look_at(h)
		if wait == 0 and DisplayServer.get_name() != "headless":
			root.get_texture().get_image().save_png("user://staff_%s.png" % picks[ri])
		return false
	ri += 1
	if ri >= picks.size():
		print("[staff] ", bad, " problems")
		quit(1 if bad > 0 else 0)
		return true
	_show(picks[ri])
	wait = 7
	return false
