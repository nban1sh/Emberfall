## The crypt bosses' own bodies and moves. data/boss_looks.json says, per boss:
##   parts      pieces from assets/undead/boss_parts.glb (art-src/bosses), skinned to the undead's rig
##   under      what is underneath: "bones", "body_gaunt" (barrow_dead.glb) or "none"
##   colours    skin, bone, cloth, iron, gold (they multiply the painted ones), eyes, glow
##   anims      clips for the usual roles (idle, walk, attack ...), over the art_kind's own set
##   moves      clip and the second its blow lands, for each attack a fight script names
##   poses      clips to hold while a fight script asks: channel, eat, stagger ...
##   heft       how heavy it is: footfalls shake the ground, turns lean, blows rock it back
## Cloth, hair, chains and keys hang on extra bones that nothing animates. They are added to the rig here
## and swung as springs (SWING), so they follow every step, turn and blow.
extends RefCounted

const PARTS := "res://assets/undead/boss_parts.glb"
const CHAINS := "res://assets/undead/boss_chains.json"
const LOOKS := "res://data/boss_looks.json"
const GRAIN := "res://assets/undead/boss_grain.png"
const SHADER := "res://assets/shaders/boss_look.gdshader"
const SkeletonModel = preload("res://scripts/skeleton_model.gd")
const DeadModel = preload("res://scripts/dead_model.gd")
const Motion = preload("res://scripts/boss_motion.gd")

## How each kind of hanging thing swings: stiffness, drag, gravity, thickness in metres, and whether it
## has to stay outside the body.
const SWING := {
	"cape": [0.35, 0.42, 5.0, 0.03, true], "cloth": [0.7, 0.45, 5.0, 0.03, true], "strap": [0.45, 0.35, 6.5, 0.025, true],
	"hair": [0.3, 0.4, 4.5, 0.015, true], "veil": [0.35, 0.5, 2.6, 0.02, true], "heavy": [0.05, 0.16, 11.0, 0.03, true],
	"charm": [0.05, 0.2, 9.0, 0.015, false], "plate": [1.4, 0.4, 7.0, 0.04, true], "tongue": [0.5, 0.25, 8.0, 0.03, false],
	"censer": [0.0, 0.1, 10.0, 0.05, false], "flesh": [6.0, 0.16, 2.0, 0.0, false]}
## Grain channel, tiles a metre, depth, roughness, metalness, per kind of surface.
const SURFACE := {
	"skin": [Vector4(1, 0, 0, 0), 2.6, 0.010, 0.72, 0.0], "bone": [Vector4(0, 1, 0, 0), 2.6, 0.007, 0.78, 0.0],
	"cloth": [Vector4(0, 0, 1, 0), 3.2, 0.0025, 1.0, 0.0], "iron": [Vector4(0, 0, 0, 1), 2.4, 0.006, 0.5, 0.45],
	"gold": [Vector4(0, 0, 0, 1), 3.0, 0.005, 0.42, 0.5]}

static var _looks := {}
static var _chains := {}
static var _parts := {}      # part name -> {"mesh", "kinds", "who": bones it uses, "joints"}
static var _joints := {}
static var _loaded := false
static var _mats := {}


static func looks() -> Dictionary:
	if _looks.is_empty() and FileAccess.file_exists(LOOKS):
		_looks = JSON.parse_string(FileAccess.get_file_as_string(LOOKS)).get("bosses", {})
	return _looks


## The look a creature asks for with "boss_look" in data/enemies.json, or {}.
static func look(o: Dictionary) -> Dictionary:
	return looks().get(str(o.get("boss_look", "")), {})


## Roles for the animation library: the kind's own set, then the boss's clips, moves and poses.
static func roles(base: Dictionary, bl: Dictionary) -> Dictionary:
	var out := base.duplicate()
	for r in bl.get("anims", {}):
		out[r] = str(bl["anims"][r])
	for mv in bl.get("moves", {}):
		out["act_" + str(mv)] = str(bl["moves"][mv]["clip"])
	for p in bl.get("poses", {}):
		out["pose_" + str(p)] = str(bl["poses"][p]["clip"])
	return out


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if not ResourceLoader.exists(PARTS) or not FileAccess.file_exists(CHAINS):
		return
	_chains = JSON.parse_string(FileAccess.get_file_as_string(CHAINS))
	var sc := load(PARTS) as PackedScene
	if sc == null:
		return
	var sn := sc.instantiate()
	for mi0 in sn.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = mi0
		var sk := mi.get_node_or_null(mi.skeleton) as Skeleton3D
		if sk == null or mi.skin == null:
			continue
		if _joints.is_empty():
			for b in sk.get_bone_count():
				_joints[String(sk.get_bone_name(b))] = sk.get_bone_global_rest(b).origin
		var binds: Array = []
		for i in mi.skin.get_bind_count():
			var n := String(mi.skin.get_bind_name(i))
			if n == "":
				n = String(sk.get_bone_name(mi.skin.get_bind_bone(i)))
			binds.append(n)
		var kinds: Array = []
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			kinds.append(String(m.resource_name).to_lower() if m != null else "cloth")
		_parts[String(mi.name)] = {"mesh": mi.mesh, "kinds": kinds, "binds": binds}
	sn.free()


## Dresses a rigged body as the boss bl describes and gives it its physics. False, leaving the body as it
## was, when the files or a usable rig are missing.
static func dress(mdl: Dictionary, bl: Dictionary) -> bool:
	var root: Node3D = mdl["root"]
	if root.has_meta("boss_dressed"):
		return true
	_load()
	var sks := root.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return false
	var sk: Skeleton3D = sks[0]
	if not bl.get("parts", []).is_empty():
		if not _wear(root, sk, bl):
			return false
	root.set_meta("boss_dressed", true)
	root.set_meta("bones_dressed", true)   # crypt.gd leaves it alone
	root.set_meta("deep_dressed", true)
	var mo := Motion.new()
	mo.name = "BossMotion"
	sk.add_child(mo)
	mo.setup(sk, root, bl)
	mdl["boss"] = mo
	mdl["boss_look"] = bl
	var springs := sk.get_node_or_null("BossSprings")
	if springs != null:
		sk.move_child(springs, -1)       # after the pose is final
	return true


static func _wear(root: Node3D, sk: Skeleton3D, bl: Dictionary) -> bool:
	for p in bl["parts"]:
		if not _parts.has(str(p)):
			push_warning("[boss] no part called " + str(p))
			return false
	var bones := SkeletonModel._bone_map(sk)
	for need in ["Hips", "Head", "Neck", "Spine2"]:
		if not bones.has(need):
			return false
	var eye := Color(str(bl.get("eyes", "#ffb060")))
	match str(bl.get("under", "none")):
		"bones":
			SkeletonModel.dress(root, eye, Color(str(bl.get("bone", "#ffffff"))), false)
		"none":
			SkeletonModel._hide_body(root, sk)
		var body:
			DeadModel.dress(root, {"wear": [body], "skin": bl.get("skin", "#ffffff"), "eyes": bl.get("eyes", "#ffb060")})
	# where each joint of the sculpt sits on this body, and how much bigger the body is
	var s: float = (sk.get_bone_global_rest(bones["Head"]).origin - sk.get_bone_global_rest(bones["Hips"]).origin).length() / maxf((_joints["Head"] - _joints["Hips"]).length(), 0.001)
	var used := {}
	for p in bl["parts"]:
		for n in _parts[str(p)]["binds"]:
			var c := str(n).rstrip("0123456789")
			if _chains.has(c):
				used[c] = true
	var maps := {}
	for n in bones:
		if _joints.has(n):
			maps[n] = _map(sk, bones, n, s)
	for c in used:
		_grow(sk, bones, maps, c, s)
	for p in bl["parts"]:
		var pd: Dictionary = _parts[str(p)]
		var skin := Skin.new()
		for n in pd["binds"]:
			var bone: String = n if bones.has(n) else "Hips"
			skin.add_bind(int(bones[bone]), sk.get_bone_global_rest(bones[bone]).affine_inverse() * (maps[bone] as Transform3D))
		var mi := MeshInstance3D.new()
		mi.name = "Boss_" + str(p)
		mi.mesh = pd["mesh"]
		mi.skin = skin
		mi.set_meta("no_char_style", true)
		sk.add_child(mi)
		mi.skeleton = mi.get_path_to(sk)
		for i in pd["kinds"].size():
			mi.set_surface_override_material(i, SkeletonModel._eye_mat(eye) if pd["kinds"][i] == "eye" else surface(str(pd["kinds"][i]), bl))
	_swing(sk, bones, used.keys(), s, float(bl.get("girth", 1.0)))
	return true


## Takes a point of the sculpt at rest to where bone n carries it on this body: from joint to joint, sized
## with the body, and squeezed along the fingers of a rig whose hands were shortened.
static func _map(sk: Skeleton3D, bones: Dictionary, n: String, s: float) -> Transform3D:
	var from: Vector3 = _joints[n]
	var to := sk.get_bone_global_rest(bones[n]).origin
	var b := Basis.IDENTITY.scaled(Vector3.ONE * s)
	if n.contains("Hand"):
		var nx := n + "Middle1" if n.ends_with("Hand") else n.left(n.length() - 1) + str(int(n.right(1)) + 1)
		if _joints.has(nx) and bones.has(nx):
			var d: Vector3 = _joints[nx] - from
			var k := (sk.get_bone_global_rest(bones[nx]).origin - to).length() / maxf(d.length(), 0.001)
			var ax := d.normalized()
			# s across, k along ax
			for i in 3:
				b[i] = b[i] + ax * ax[i] * (k - s)
	return Transform3D(b, to - b * from)


## Adds a chain's bones to the rig.
static func _grow(sk: Skeleton3D, bones: Dictionary, maps: Dictionary, c: String, s: float) -> void:
	var par := str(_chains[c]["parent"])
	var xf: Transform3D = maps[par]
	for i in int(_chains[c]["n"]):
		var n := c + str(i + 1)
		var at := xf * (_joints[n] as Vector3)
		var b := sk.get_bone_count()
		sk.add_bone(n)
		sk.set_bone_parent(b, int(bones[par]))
		var rest := sk.get_bone_global_rest(bones[par]).affine_inverse() * Transform3D(Basis.IDENTITY, at)
		sk.set_bone_rest(b, rest)
		sk.set_bone_pose(b, rest)
		bones[n] = b
		maps[n] = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s), at - (_joints[n] as Vector3) * s)
		par = n


static func _swing(sk: Skeleton3D, bones: Dictionary, chains: Array, s: float, girth: float) -> void:
	if chains.is_empty():
		return
	var sim := SpringBoneSimulator3D.new()
	sim.name = "BossSprings"
	sk.add_child(sim)
	sim.setting_count = chains.size()
	for i in chains.size():
		var c := str(chains[i])
		var sw: Array = SWING.get(str(_chains[c]["kind"]), SWING["cloth"])
		sim.set_root_bone(i, int(bones[c + "1"]))
		sim.set_end_bone(i, int(bones[c + str(int(_chains[c]["n"]))]))
		sim.set_extend_end_bone(i, false)
		sim.set_stiffness(i, float(sw[0]))
		sim.set_drag(i, float(sw[1]))
		sim.set_gravity(i, float(sw[2]))
		sim.set_radius(i, float(sw[3]) * s)
		var loose := Curve.new()
		loose.add_point(Vector2(0.0, 1.0))
		loose.add_point(Vector2(1.0, 0.25))
		sim.set_stiffness_damping_curve(i, loose)
		sim.set_enable_all_child_collisions(i, bool(sw[4]))
	for side in ["Left", "Right"]:
		_solid(sim, sk, bones, side + "UpLeg", side + "Leg", 0.085 * girth * s)
		_solid(sim, sk, bones, side + "Leg", side + "Foot", 0.065 * girth * s)
	_solid(sim, sk, bones, "Hips", "Spine1", 0.115 * girth * s)
	_solid(sim, sk, bones, "Spine1", "Neck", 0.135 * girth * s)
	_solid(sim, sk, bones, "Head", "HeadTop_End", 0.09 * s)


static func _solid(sim: SpringBoneSimulator3D, sk: Skeleton3D, bones: Dictionary, from: String, to: String, r: float) -> void:
	if not bones.has(from) or not bones.has(to):
		return
	var rest := sk.get_bone_global_rest(bones[from])
	var a := rest.origin
	var b := sk.get_bone_global_rest(bones[to]).origin
	var c := SpringBoneCollisionCapsule3D.new()
	c.radius = r
	c.height = a.distance_to(b) + r
	sim.add_child(c)
	c.bone = int(bones[from])
	c.position_offset = rest.affine_inverse() * ((a + b) * 0.5)
	c.rotation_offset = rest.basis.orthonormalized().get_rotation_quaternion().inverse() * Quaternion(Vector3.UP, (b - a).normalized())


static func surface(kind: String, bl: Dictionary) -> ShaderMaterial:
	if not SURFACE.has(kind):
		kind = "cloth"
	var tint := Color(str(bl.get(kind, "#ffffff")))
	var glow := Color(str(bl.get("glow", "#ff5a14")))
	var k := kind + tint.to_html() + glow.to_html()
	if not _mats.has(k):
		var sf: Array = SURFACE[kind]
		var m := ShaderMaterial.new()
		m.shader = load(SHADER)
		m.set_shader_parameter("grain", load(GRAIN) if ResourceLoader.exists(GRAIN) else null)
		m.set_shader_parameter("channel", sf[0])
		m.set_shader_parameter("grain_scale", sf[1])
		m.set_shader_parameter("grain_depth", sf[2])
		m.set_shader_parameter("base_rough", sf[3])
		m.set_shader_parameter("metal", sf[4])
		m.set_shader_parameter("spec_strength", {"iron": 0.35, "gold": 0.35, "cloth": 0.0}.get(kind, 0.06))
		m.set_shader_parameter("rough_min", 0.95 if kind == "cloth" else 0.0)
		m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
		m.set_shader_parameter("glow_color", glow)
		_mats[k] = m
	return _mats[k]


# ---------------- moves and poses ----------------
## Where in its clip a move should be, t seconds in: a slow draw back, held a moment, then the blow, which
## lands (at) exactly when the script says (hit); a beat of stillness as it bites, then the follow-through.
static func _clip_time(t: float, hit: float, length: float, at: float, from: float, to: float) -> float:
	if t < hit:
		var u := t / maxf(hit, 0.01)
		var k: float
		if u < 0.78:
			k = 0.7 * sin(u / 0.78 * PI * 0.5)
		else:
			k = 0.7 + 0.3 * pow((u - 0.78) / 0.22, 1.5)
		return lerpf(from, at, k)
	var a := t - hit - 0.07
	if a <= 0.0:
		return at
	return minf(to, at + a * clampf((to - at) / maxf(length - hit - 0.07, 0.05), 0.6, 1.6))


## Drives a boss through what its fight script asks for this frame. act = {"anim", "t", "hit", "len"} or {},
## pose = a lasting stance or "". Returns false when there is nothing to show, so the usual walk, attack and
## idle go on.
static func act_pose(models, mdl: Dictionary, act, pose: String) -> bool:
	if str(mdl.get("kind", "")) != "rigged" or str(mdl.get("act", "")) == "dead":
		return false
	var ap: AnimationPlayer = mdl["anim"]
	var bl: Dictionary = mdl.get("boss_look", {})
	var mo = mdl.get("boss")
	if act is Dictionary and not (act as Dictionary).is_empty():
		var nm := str(act.get("anim", ""))
		var clip: String = models.art.anim_name("act_" + nm, mdl)
		var spec: Dictionary = bl.get("moves", {}).get(nm, {})
		if clip == "" or not ap.has_animation(clip):
			clip = models.art.anim_name("attack", mdl)
			spec = {}
		if clip != "" and ap.has_animation(clip):
			var t := float(act.get("t", 0.0))
			var full := ap.get_animation(clip).length
			var at := float(spec.get("at", full * 0.45))
			var fresh: bool = str(mdl.get("boss_act", "")) != nm or t < float(mdl.get("boss_t", 0.0))
			if fresh:
				ap.play(clip, 0.2)
				ap.seek(float(spec.get("from", 0.0)), false)
				mdl["cur"] = clip
				mdl["boss_act"] = nm
			mdl["boss_t"] = t
			var dt := maxf(ap.get_process_delta_time(), 0.001)
			var want := _clip_time(t + dt, float(act.get("hit", 1.0)), float(act.get("len", full)), at, float(spec.get("from", 0.0)), minf(float(spec.get("to", full)), full - 0.02))
			ap.speed_scale = clampf((want - ap.current_animation_position) / dt, -6.0, 12.0)
			mdl["act"] = "boss"
			mdl["act_t"] = 0.1
			if mo != null:
				mo.stoop = float(spec.get("stoop", 0.0))
				mo.strike(t, float(act.get("hit", 1.0)), float(spec.get("force", 0.0)))
			return true
	mdl["boss_act"] = ""
	mdl["boss_t"] = 0.0
	if pose != "":
		var clip2: String = models.art.anim_name("pose_" + pose, mdl)
		var ps: Dictionary = bl.get("poses", {}).get(pose, {})
		if clip2 != "" and ap.has_animation(clip2):
			var a := float(ps.get("from", 0.0))
			var b := float(ps.get("to", 0.0))
			if str(mdl.get("boss_pose", "")) != pose or mdl["cur"] != clip2:
				ap.play(clip2, 0.3)
				ap.seek(a, false)
				mdl["cur"] = clip2
				mdl["boss_pose"] = pose
				ap.speed_scale = 1.0
			var sp := float(ps.get("speed", 1.0))
			if b > a:       # a stretch of a clip, there and back
				if ap.current_animation_position >= b:
					sp = -sp
				elif ap.current_animation_position > a and ap.speed_scale < 0.0:
					sp = -sp
			ap.speed_scale = sp
			mdl["act"] = "boss"
			mdl["act_t"] = 0.1
			if mo != null:
				mo.stoop = float(ps.get("stoop", 0.0))
				mo.heat = float(ps.get("heat", 0.0))
			return true
	if str(mdl.get("boss_pose", "")) != "" or str(mdl.get("act", "")) == "boss":
		mdl["boss_pose"] = ""
		mdl["act"] = ""
		mdl["act_t"] = 0.0
		ap.speed_scale = 1.0
		if mo != null:
			mo.stoop = 0.0
			mo.heat = 0.0
	return false
