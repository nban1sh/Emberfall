extends Node3D
## What the goblins of Sourroot Camp do with themselves. The goblin model only has moves for walking and fighting, so
## the clips are worked out here from its bones: where the hips, hands and feet are at each moment, with the elbows and
## knees bent to suit (npcs.json look "moves"). An instance of this script is the tool in the right hand.
##   sit    in a chair, now and then a bite of root      warm   on a log, hands to the fire
##   doze   on cushions, nodding off and waking up       stir   standing at the pot with a ladle
##   tinker standing at the bench with a hammer          idle   as ever, only without the dagger
## Lengths are in the model's own units: about a centimetre, the goblin 134 tall, looking down +z with its left at +x.

const SEATED := ["sit", "warm", "doze"]
const LENGTH := {"sit": 10.0, "warm": 6.0, "doze": 9.0, "stir": 3.2, "tinker": 4.0}
const TOOLS := {"stir": "ladle", "tinker": "hammer"}
const UPPER := ["Spine02", "Spine01", "Spine", "LeftShoulder", "RightShoulder", "neck", "Head"]
const STEP := 0.1            # seconds between keys

var skel: Skeleton3D
var body: Node3D
var hand := -1
var tool := ""


## Gives a goblin its clip for kind ("" when there is none), and the tool that goes with it. seat: how high it sits, in metres.
static func give(ap: AnimationPlayer, sk: Skeleton3D, idle: String, kind: String, seat: float, unit: float) -> String:
	if not LENGTH.has(kind):
		return ""
	var nm := "camp_%s_%d" % [kind, roundi(seat / unit)]
	var lib: AnimationLibrary = ap.get_animation_library(ap.get_animation_library_list()[0])
	if not lib.has_animation(nm):
		lib.add_animation(nm, _clip(ap.get_animation(idle), sk, kind, seat / unit))
	var prefix := String(ap.get_animation_library_list()[0])
	return nm if prefix == "" else prefix + "/" + nm


static func _clip(idle: Animation, sk: Skeleton3D, kind: String, seat: float) -> Animation:
	var out: Animation = idle.duplicate()
	var len_s: float = LENGTH[kind]
	var turn := {}               # bone -> the idle's rotation track
	var hips_at := -1
	var path := ""
	for t in idle.get_track_count():
		var p := idle.track_get_path(t)
		if p.get_subname_count() == 0:
			continue
		var b := sk.find_bone(p.get_subname(0))
		if idle.track_get_type(t) == Animation.TYPE_ROTATION_3D and b >= 0:
			turn[b] = t
			path = String(p).get_slice(":", 0)
		elif idle.track_get_type(t) == Animation.TYPE_POSITION_3D and b == 0:
			hips_at = t
	for t in range(out.get_track_count() - 1, -1, -1):
		if turn.values().has(t) or t == hips_at:
			out.remove_track(t)
	out.length = len_s
	out.loop_mode = Animation.LOOP_LINEAR
	var tracks: Array = []
	for b in sk.get_bone_count():
		var t := out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(t, "%s:%s" % [path, sk.get_bone_name(b)])
		tracks.append(t)
	var ht := out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(ht, "%s:%s" % [path, sk.get_bone_name(0)])
	var n := roundi(len_s / STEP)
	for i in n + 1:
		var at := i * STEP
		var p := _pose(kind, 0.0 if i == n else at, seat)
		# the breathing of the idle goes on underneath; it has to end where it began
		var breath := idle.length * (0.5 - 0.5 * cos(TAU * at / len_s)) * 0.5
		var rots := _solve(sk, idle, turn, breath, p)
		for b in rots.size():
			out.rotation_track_insert_key(tracks[b], at, rots[b])
		out.position_track_insert_key(ht, at, p["hips"])
	return out


## Where everything is, t seconds in: the hips, how far the back leans, how the head hangs and turns, hands and feet.
static func _pose(kind: String, t: float, seat: float) -> Dictionary:
	var w: float = TAU * t / float(LENGTH[kind])
	var sway := sin(w)
	match kind:
		"stir":
			var a := w * 2.0
			return {"hips": Vector3(sway * 2.0, 69.5, -2), "lean": 0.16 + 0.05 * sin(a), "nod": 0.28, "look": 0.1 * sway,
				"hands": [Vector3(21, 80, 14), Vector3(-6 + 8 * cos(a), 107, 38 + 7 * sin(a))], "out": 0.7,
				"feet": [Vector3(15, 10.7, 0), Vector3(-16, 10.7, -9)], "knees": Vector3(0, 0, 1)}
		"tinker":
			# three taps, then a look at it
			var tap := 0.0
			for k in 3:
				tap = maxf(tap, 1.0 - absf(t - 0.55 - k * 0.6) / 0.28)
			var up := smoothstep(0.0, 1.0, tap)
			var peer := smoothstep(2.2, 2.6, t) * (1.0 - smoothstep(3.4, 3.9, t))
			return {"hips": Vector3(0, 68.0, -3), "lean": 0.22 + 0.14 * peer, "nod": 0.4 + 0.1 * peer, "look": 0.35 * peer,
				"hands": [Vector3(9, 90 + 3 * peer, 33), Vector3(-10 - 5 * up, 92 + 11 * up - 2 * peer, 36 - 4 * up)], "out": 0.8,
				"feet": [Vector3(14, 10.7, 6), Vector3(-15, 10.7, -8)], "knees": Vector3(0, 0, 1)}
		"doze":
			# the chin sinks, and comes up with a start
			var sink := smoothstep(0.5, 6.2, t) * (1.0 - smoothstep(6.5, 6.85, t))
			var start := smoothstep(6.5, 6.8, t) * (1.0 - smoothstep(7.2, 8.8, t))
			return {"hips": Vector3(0, seat + 9.0, -6), "lean": -0.1 + 0.34 * sink - 0.1 * start, "nod": 0.1 + 0.62 * sink - 0.25 * start,
				"look": 0.5 * start * sin(t * 4.0), "hands": [Vector3(17, seat + 22 - 2 * sink, 15), Vector3(-19, seat + 21 - 2 * sink, 13)], "out": 1.0, "calm": 0.8,
				"feet": [Vector3(15, maxf(10.7, seat * 0.8), 36), Vector3(-20, maxf(10.7, seat * 0.8), 31)], "knees": Vector3(0, 1, 0.3), "splay": 0.35}
	# Far enough forward for the knees to clear the front of the seat, with the thighs on it and the feet on the floor.
	var hy := seat + 11.5
	var hz := 9.0 if kind == "sit" else 3.0
	var p := {"hips": Vector3(0, hy, hz), "lean": 0.02 + 0.03 * sway, "nod": 0.06, "look": 0.35 * sin(w), "out": 1.6, "calm": 0.8,
		"hands": [Vector3(31, hy + 12, hz + 4), Vector3(-31, hy + 12, hz + 4)],      # on the arms of the chair
		"feet": [Vector3(13, 10.7, hz + 24), Vector3(-14, 10.7, hz + 26)], "knees": Vector3(0, 0.5, 1), "splay": 0.15}
	if kind == "sit":            # a bite of root, and a chew
		var bite := smoothstep(5.6, 6.6, t) * (1.0 - smoothstep(7.4, 8.4, t))
		p["hands"][1] = (p["hands"][1] as Vector3).lerp(Vector3(-7, hy + 25, hz + 21), bite)
		p["nod"] = 0.06 + 0.14 * bite + (0.04 * sin(t * 14.0) if t > 7.2 and t < 9.4 else 0.0)
	else:                        # hands to the fire, rubbed together now and then
		var rub := smoothstep(3.6, 4.0, t) * (1.0 - smoothstep(5.2, 5.7, t))
		var r := 2.5 * sin(t * 13.0) * rub
		p["out"] = 0.8
		p["lean"] = 0.2 + 0.03 * sway
		p["look"] = 0.12 * sway
		p["hands"] = [Vector3(lerpf(12, 4, rub), hy + 13 + 1.5 * sway, 35 + r), Vector3(lerpf(-12, -4, rub), hy + 13 - 1.5 * sway, 35 - r)]
	return p


## Every bone's own rotation for a pose.
static func _solve(sk: Skeleton3D, idle: Animation, turn: Dictionary, at: float, p: Dictionary) -> Array:
	var n := sk.get_bone_count()
	var out: Array = []
	var g: Array = []            # each bone's rotation and place in the model
	var pos: Array = []
	out.resize(n)
	g.resize(n)
	pos.resize(n)
	var aim := {}                # bone -> the way it has to point
	var level := {}              # feet stay flat on what they stand on
	var lean := Quaternion(Vector3.RIGHT, float(p["lean"]))
	var calm: float = p.get("calm", 0.0)      # how far the back and neck come up out of the idle's fighting crouch
	var id := func(nm: String) -> int: return sk.find_bone(nm)
	for b in n:
		var par := sk.get_bone_parent(b)
		var rest := sk.get_bone_rest(b)
		var own: Quaternion = idle.rotation_track_interpolate(turn[b], at) if turn.has(b) else rest.basis.get_rotation_quaternion()
		if calm > 0.0 and sk.get_bone_name(b) in UPPER:
			own = own.slerp(rest.basis.get_rotation_quaternion(), calm)
		var pg: Quaternion = g[par] if par >= 0 else Quaternion.IDENTITY
		pos[b] = (pos[par] as Vector3) + pg * rest.origin if par >= 0 else p["hips"]
		var nm := sk.get_bone_name(b)
		for s in 2:
			var side: String = ["Left", "Right"][s]
			var sg := 1.0 if s == 0 else -1.0
			if nm == side + "Arm":
				_bend(sk, aim, b, id.call(side + "ForeArm"), id.call(side + "Hand"), pos[b], p["hands"][s], Vector3(sg * float(p["out"]), -1.0, -0.35))
			elif nm == side + "UpLeg":
				_bend(sk, aim, b, id.call(side + "Leg"), id.call(side + "Foot"), pos[b], p["feet"][s], (p["knees"] as Vector3) + Vector3(sg * float(p.get("splay", 0.0)), 0, 0))
			elif nm == side + "Foot":
				level[b] = Quaternion(Vector3.UP, sg * 0.25)
		var free := pg * own
		var rest_g := sk.get_bone_global_rest(b).basis.get_rotation_quaternion()
		if b == 0:
			free = Quaternion(Vector3.RIGHT, float(p["lean"]) * 0.3) * rest_g
		elif nm == "Spine01":
			free = lean * free
		elif nm == "Head":
			free = Quaternion(Vector3.UP, float(p["look"])) * Quaternion(Vector3.RIGHT, float(p["nod"])) * free
		elif aim.has(b):
			free = Quaternion((aim[b][0] as Vector3).normalized(), (aim[b][1] as Vector3).normalized()) * rest_g
		elif level.has(b):
			free = level[b] * rest_g
		g[b] = free.normalized()
		out[b] = (pg.inverse() * free).normalized()
	return out


## Two bones from a to b to end, reaching for goal, with the joint pushed out toward pole.
static func _bend(sk: Skeleton3D, aim: Dictionary, a: int, b: int, end: int, from: Vector3, goal: Vector3, pole: Vector3) -> void:
	var ra := sk.get_bone_global_rest(a).origin
	var rb := sk.get_bone_global_rest(b).origin
	var re := sk.get_bone_global_rest(end).origin
	var l1 := ra.distance_to(rb)
	var l2 := rb.distance_to(re)
	var way := goal - from
	var d := clampf(way.length(), absf(l1 - l2) + 0.5, l1 + l2 - 0.2)
	way = way.normalized()
	var side := (pole - way * pole.dot(way)).normalized()
	var along := (l1 * l1 + d * d - l2 * l2) / (2.0 * d)
	var joint := way * along + side * sqrt(maxf(l1 * l1 - along * along, 0.0))
	aim[a] = [rb - ra, joint]
	aim[b] = [re - rb, way * d - joint]


# ---------------- the tool ----------------
## Puts kind's tool in the right hand; it leads the way the work needs, whatever the wrist does.
func hold(sk: Skeleton3D, model_root: Node3D, kind: String) -> void:
	tool = str(TOOLS[kind])
	skel = sk
	body = model_root
	hand = sk.find_bone("RightHand")
	sk.add_child(self)
	top_level = true
	var parts: Array = [["#70543b", 0.017, 0.62, Vector3(0, 0.2, 0)], ["#4a4947", 0.05, 0.05, Vector3(0, 0.51, 0)]] if tool == "ladle" \
		else [["#70543b", 0.016, 0.3, Vector3(0, 0.08, 0)], ["#6b6864", 0.034, 0.13, Vector3(0, 0.23, 0)]]
	for i in parts.size():
		var c := CylinderMesh.new()
		c.top_radius = parts[i][1]
		c.bottom_radius = parts[i][1]
		c.height = parts[i][2]
		c.radial_segments = 8
		c.rings = 1
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(str(parts[i][0]))
		m.roughness = 0.85
		var mi := MeshInstance3D.new()
		mi.mesh = c
		mi.material_override = m
		mi.position = parts[i][3]
		if tool == "hammer" and i == 1:
			mi.rotation.x = PI / 2.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 30.0
		add_child(mi)
	sk.skeleton_updated.connect(_follow)


func _follow() -> void:
	if not is_inside_tree() or not body.is_inside_tree():
		return
	var b := body.global_transform.basis.orthonormalized()
	var h := skel.global_transform * skel.get_bone_global_pose(hand)
	var arm := skel.global_transform * skel.get_bone_global_pose(skel.get_bone_parent(hand))
	var f := (h.origin - arm.origin).normalized()      # the way the forearm points
	var up := (b * Vector3(0, -0.85, 0.5)).normalized() if tool == "ladle" else b.x.cross(f).normalized() * -1.0
	if tool == "hammer":
		up = (up + f * 0.5).normalized()
	var z := b.x.cross(up).normalized()
	global_transform = Transform3D(Basis(up.cross(z), up, z), h.origin + f * 0.06)
