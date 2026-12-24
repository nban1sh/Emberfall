extends SceneTree
## Shields on the arm: every shield model, every pair of gloves a warrior can wear, both bodies, the guards'
## uniforms and the companions that carry one (no monster does), in each move of a fight. Fails when the arm goes
## through the boards, when the boards hang away from it, when it isn't inside its strap, or when the fist
## leaves the grip. Headless it takes under a minute.
## With a window (xvfb-run) it saves pictures to user:// instead: shield_<n>.png, a row of people with the
## left arm close up. "-- ids=steel_heater,thanesworn_shield" picks shields, "gloves=throneguard_gauntlets"
## what the arms wear, "who=guards" or "who=companions" someone else, "clips=ss_run@0.3" the
## moves and moments, "whole" shows the whole body.

const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
const ShieldFit = preload("res://scripts/shield_fit.gd")
const CLIPS := ["ss_idle@0", "ss_walk@0.3", "ss_run@0.3", "ss_run@0.7", "ss_slash@0.4", "ss_slash_3@0.5", "ss_casting_2@0.5", "ss_impact@0.4"]
const THROUGH_M := 0.002     # the arm may go this far into the boards
const AWAY_M := 0.015        # and the nearest part of it may be this far from them
const ELBOW_M := 0.08       # at the sharpest bend of a slash the upper arm may come this far into them
const SLIP_M := 0.008        # how far the fist may be from the grip

var art
var models
var items := {}
var args := {}
var cast: Array = []         # {"name", "root", "skel", "shield", "strap"}
var clips: Array = CLIPS
var ci := -1
var wait := 0
var bad := 0
var poses := {}              # skeleton -> its bones after every modifier has run
var cam: Camera3D


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		args[a.get_slice("=", 0)] = a.get_slice("=", 1)
	art = ArtAssets.new()
	art.load_all()
	models = Models.new()
	models.art = art
	items = JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json"))["items"]
	if args.has("clips"):
		clips = Array(args["clips"].split(","))
	var who := str(args.get("who", ""))
	if who == "":
		_warriors()
	if who == "guards" or (who == "" and args.is_empty()):
		var n: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/npcs.json"))
		_add("guard", n["guard_look"])
		_add("guard, woman", (n["guard_look"] as Dictionary).merged({"female": true}, true))
		for p in n["npcs"]:
			if p.get("look", {}).get("shield", false):
				_add(str(p["name"]), p["look"])
	if who == "companions" or (who == "" and args.is_empty()):
		for p in JSON.parse_string(FileAccess.get_file_as_string("res://data/adventurers.json"))["roster"]:
			if p["look"].get("shield", false):
				_add(str(p["name"]), p["look"])
	if DisplayServer.get_name() != "headless":
		_light()


## Each shield on a bare arm of both bodies, then each pair of gloves with its set's bracers and chest.
func _warriors() -> void:
	var gloves := ""
	var arms: Array = []
	for id in items:
		if items[id].get("slot", "") == "hands" and (items[id].get("classes", ["warrior"]) as Array).has("warrior"):
			arms.append(id)
	if args.has("gloves"):
		gloves = str(args["gloves"])
	var ids: Array = items.keys().filter(func(i): return items[i].get("look", {}).has("shield_model"))
	if args.has("ids"):
		ids = Array(str(args["ids"]).split(","))
	for id in ids:
		for f in [false, true]:
			_add("%s, %s" % [id, "woman" if f else "man"], _warrior(id, gloves, f))
	if args.is_empty():
		for g in arms:
			for f in [false, true]:
				_add("%s, %s" % [g, "woman" if f else "man"], _warrior("steel_heater", g, f))


func _warrior(shield: String, gloves: String, female: bool) -> Dictionary:
	var look := {"role": "warrior", "female": female, "skin": "#d5a074", "hair": "#2a1d14", "weapon": "sword", "shield": true, "_set": "sword",
		"parts": {"head": "head_01", "hair": "", "beard": "", "body": "cloth_00_body", "hands": "naked_gauntlets_S_01"}, "colors": {}, "models": {}}
	look.merge(items[shield]["look"], true)
	if gloves == "":
		return look
	var worn: Array = [gloves, "strapped_bracers"]
	var s := str(items[gloves].get("set", ""))
	if s != "":
		worn = items.keys().filter(func(i): return str(items[i].get("set", "")) == s and items[i].get("slot", "") in ["hands", "wrists", "chest"] and (items[i].get("classes", ["warrior"]) as Array).has("warrior"))
	for i in worn:
		var lk: Dictionary = items[i]["look"].duplicate(true)
		for k in lk.get("fine", {}):
			lk.get_or_add("models", {})[k] = lk["fine"][k]
			if k != "wrists":
				lk.get_or_add("parts", {})[k] = ""
		for k in ["parts", "models"]:
			(look[k] as Dictionary).merge(lk.get(k, {}), true)
	return look


func _add(who: String, look: Dictionary) -> void:
	var m: Dictionary = models.make_human(look)
	var r: Node3D = m["root"]
	root.add_child(r)
	r.position.x = cast.size() * 1.5
	r.rotation.y = deg_to_rad(float(args.get("turn", "0")))
	var strap: MeshInstance3D = r.get_meta("shield_strap") if r.has_meta("shield_strap") else null
	if strap == null:
		_fail(who, "the shield has no strap on this body")
		return
	var skel: Skeleton3D = null
	var n: Node = strap
	while skel == null:
		n = n.get_parent()
		skel = n as Skeleton3D
	skel.skeleton_updated.connect(func():
		var p: Array[Transform3D] = []
		for b in skel.get_bone_count():
			p.append(skel.get_bone_global_pose(b))
		poses[skel] = p)
	cast.append({"name": who, "root": r, "skel": skel, "shield": r.get_meta("shield_node"), "strap": strap})


func _fail(who: String, why: String) -> void:
	bad += 1
	print("[shield] FAIL ", who, ": ", why)


func _play(q: Dictionary, clip: String) -> void:
	var word := clip.get_slice("@", 0)
	var at := float(clip.get_slice("@", 1))
	for p in (q["root"] as Node).find_children("*", "AnimationPlayer", true, false):
		var ap: AnimationPlayer = p
		for a in ap.get_animation_list():
			if String(a) == word or String(a).ends_with("/" + word):
				ap.play(a)
				ap.seek(ap.get_animation(a).length * at, true)
				ap.pause()
				return


func _process(_d: float) -> bool:
	if wait > 0:
		wait -= 1
		if wait > 0:
			return false
		if cam == null:
			for q in cast:
				_check(q)
		else:
			root.get_texture().get_image().save_png("user://shield_%d.png" % ci)
	ci += 1
	if ci >= clips.size():
		print("[shield] ", cast.size(), " shield bearers in ", clips.size(), " moments, ", bad, " problems")
		quit(1 if bad > 0 else 0)
		return true
	for q in cast:
		_play(q, clips[ci])
	wait = 3
	if cam != null:
		wait = 8
		_aim.call_deferred()
	return false


# ---------------- the checks ----------------
func _check(q: Dictionary) -> void:
	var skel: Skeleton3D = q["skel"]
	var pose: Array = poses[skel]
	var strap: MeshInstance3D = q["strap"]
	var holder: Node3D = strap.get_parent().get_parent()     # X down the arm, Y out, Z across, in metres
	var fb: int = art._forearm_bone(skel, false)
	var to_arm: Transform3D = ((pose[fb] as Transform3D) * holder.transform).affine_inverse()
	var box: AABB = strap.mesh.get_aabb()
	var hb: int = art._hand_bone(skel, false)
	# The fist against the grip: where the hand holds things now, and where it did when the grip was made.
	var was: Transform3D = (skel.get_bone_global_rest(fb) * holder.transform).affine_inverse() * skel.get_bone_global_rest(hb)
	var now: Transform3D = to_arm * (pose[hb] as Transform3D)
	var units: float = was.basis.get_scale().x
	var slip := 0.0
	for p in [Vector3.ZERO, Vector3(0.09, 0, 0) / units, Vector3(0, 0.09, 0) / units, Vector3(0, 0, 0.09) / units]:
		slip = maxf(slip, (was * p).distance_to(now * p))
	if slip > SLIP_M:
		_fail(q["name"], "%s: the fist is %.0f mm off the grip" % [clips[ci], slip * 1000.0])
	# The arm against the boards and the strap.
	var sh: Node3D = q["shield"]
	var back := _boards(sh)
	var near := 9.0
	var wide := 0.0
	for p: Vector3 in _arm_points(q["root"], skel, pose, to_arm, [fb, hb]):
		if p.x < 0.045:
			continue
		var clear = ShieldFit._clear(back, sh.transform, p)
		if clear != null:
			near = minf(near, clear)
		wide = maxf(wide, box.position.y - p.y) if absf(p.x - box.position.x - 0.02) < 0.02 else wide
	if near < -THROUGH_M:
		_fail(q["name"], "%s: the arm is %.0f mm through the shield" % [clips[ci], -near * 1000.0])
	elif near > AWAY_M:
		_fail(q["name"], "%s: the shield is %.0f mm off the arm" % [clips[ci], near * 1000.0])
	if wide > 0.0:
		_fail(q["name"], "%s: the arm is %.0f mm outside its strap" % [clips[ci], wide * 1000.0])
	var deep := 0.0
	for p: Vector3 in _arm_points(q["root"], skel, pose, to_arm, [skel.get_bone_parent(fb)]):
		var clear = ShieldFit._clear(back, sh.transform, p)
		if clear != null and clear > -0.2:
			deep = maxf(deep, -clear)
	if deep > ELBOW_M:
		_fail(q["name"], "%s: the upper arm is %.0f mm through the shield" % [clips[ci], deep * 1000.0])
	if ci == 0 and args.has("list"):
		print("[shield] %-40s %.0f mm between the arm and the boards" % [q["name"], near * 1000.0])


func _boards(sh: Node3D) -> Dictionary:
	for key in ShieldFit._plates:
		for mi in sh.find_children("*", "MeshInstance3D", true, false):
			if ShieldFit._plates[key]["mesh"] == mi.mesh:
				return ShieldFit._plates[key]["back"]
	return ShieldFit._plates["code"]["back"]


## Skin and armour that hangs from these bones, where the pose has it, in the arm's frame.
func _arm_points(body: Node, skel: Skeleton3D, pose: Array, to_arm: Transform3D, bones: Array) -> Array:
	var out: Array = []
	for n in body.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		if mi.skin == null or not mi.is_visible_in_tree() or mi.get_node_or_null(mi.skeleton) != skel:
			continue
		var bone := PackedInt32Array()
		var turn: Array[Transform3D] = []
		for i in mi.skin.get_bind_count():
			var bn := String(mi.skin.get_bind_name(i))
			var b := skel.find_bone(bn) if bn != "" else mi.skin.get_bind_bone(i)
			bone.append(b)
			turn.append(to_arm * (pose[maxi(b, 0)] as Transform3D) * mi.skin.get_bind_pose(i))
		for si in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var per := bs.size() / vs.size()
			for i in vs.size():
				if not bones.has(bone[bs[i * per]]) or ws[i * per] < 0.6:
					continue
				var p := Vector3.ZERO
				for k in per:
					if ws[i * per + k] > 0.0:
						p += (turn[bs[i * per + k]] * vs[i]) * ws[i * per + k]
				out.append(p)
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
	sun.rotation_degrees = Vector3(-38, 30, 0)
	sun.light_energy = 1.5
	root.add_child(sun)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	root.add_child(cam)
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X


## People in a row; close up, each is moved so the left forearms line up and is turned to show the arm.
func _aim() -> void:
	for i in 3:
		await process_frame
	var whole := args.has("whole")
	var gap := 1.5 if whole else 0.75
	for i in cast.size():
		var r: Node3D = cast[i]["root"]
		r.position = Vector3(i * gap, 0, 0)
		if not whole:
			r.position += Vector3(i * gap, 1.0, 0) - ((cast[i]["strap"] as Node3D).get_parent().get_parent() as Node3D).to_global(Vector3(0.18, 0, 0))
	cam.size = maxf(2.3 if whole else 0.75, cast.size() * gap / (float(root.size.x) / root.size.y))
	cam.position = Vector3((cast.size() - 1) * gap / 2.0, 1.0, 8)
