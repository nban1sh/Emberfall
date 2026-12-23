extends SkeletonModifier3D
## Carries a staff, after the animation has played.
##
## The spell moves are made for empty hands: the right hand sits by the ear or swings overhead, so a
## staff fixed in it lies across the face and flies along level at a run. This puts the right arm and
## the staff where someone carrying one would hold them, and leaves the legs, body and left arm alone:
## - "carry" moves (standing, walking, running, a flinch, a jump): the arm holds the staff at the side,
##   upright at rest and leaning forward at a run, swinging a little against the legs;
## - "aim" moves (attack, cast): the hand goes where the clip takes it, but the staff keeps its head up
##   and stays clear of the body;
## - any other move (death) plays as it is.
## The poses are in data/art.json, weapons kinds staff "carry". The rig's own axes are used: the model
## faces +Z with its right hand toward -X.

const EASE := 9.0                    # how fast one hold turns into the next, per second
const MAX_TURN := 10.0               # radians per second the held hand may turn, so it never snaps round
const MIN_WRIST_DEG := 40.0          # the staff never comes nearer than this to the forearm's line

var poses := {}                      # pose name -> {"at": [out, up, forward], "lean": [forward, inward] ...}
var role_of := {}                    # clip name -> pose name
var ap: AnimationPlayer
var foot_m := 0.7                    # from the fist down to the staff's foot, in metres
var grip := Transform3D.IDENTITY     # the handle's frame in the hand bone (art_assets.gd _grip_frame)
var reach: SkeletonModifier3D        # for a staff held in both hands: two_hand_modifier.gd
var left_fist: SkeletonModifier3D    # and the left hand's fist_modifier.gd
var b := {}                          # bone ids
var _rest := {}                      # each arm bone's rest rotation in its parent's frame
var _now := {}                       # the hold as eased: on, carry, swing, out, at, dir

var _hand_was = null                 # the hand's turn in the last frame


func setup(skel: Skeleton3D, hand: int, grip_frame: Transform3D, player: AnimationPlayer, roles: Dictionary, spec: Dictionary, foot: float) -> bool:
	poses = spec.get("poses", {})
	var of: Dictionary = spec.get("roles", {})
	for r in of:
		if roles.has(r):
			role_of[str(roles[r])] = str(of[r])
	ap = player
	foot_m = foot
	grip = grip_frame
	b["hand"] = hand
	b["fore"] = skel.get_bone_parent(hand)
	b["arm"] = skel.get_bone_parent(b["fore"]) if b["fore"] != -1 else -1
	if b["arm"] == -1:
		return false
	for k in ["arm", "fore", "hand"]:
		_rest[k] = skel.get_bone_rest(b[k]).basis.orthonormalized()
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i).to_lower()
		for w in ["hips", "leftfoot", "rightfoot"]:
			if n.ends_with(w):
				b[w] = i
	return b.has("hips") and b.has("leftfoot") and b.has("rightfoot") and not role_of.is_empty()


## The hold the playing clip asks for.
func _want() -> Dictionary:
	var p: Dictionary = poses.get(str(role_of.get(String(ap.current_animation if ap.current_animation != "" else ap.assigned_animation), "")), {})
	if p.is_empty():
		return {"on": 0.0}
	var at: Array = p.get("at", [0.12, -0.4, 0.2])
	var lean: Array = p.get("lean", [0, 0])
	return {
		"on": 1.0,
		"carry": 0.0 if bool(p.get("aim", false)) else 1.0,
		"swing": float(p.get("swing", 0.0)),
		"out": float(p.get("out_min", 0.36)),
		"at": Vector3(-float(at[0]), float(at[1]), float(at[2])),
		"dir": Vector3(tan(deg_to_rad(float(lean[1]))), 1.0, tan(deg_to_rad(float(lean[0])))).normalized(),
	}


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or not is_instance_valid(ap):
		return
	var want := _want()
	if _now.is_empty():
		_now = want.duplicate()
	var k := 1.0 - exp(-EASE * delta)
	for key in want:
		_now[key] = lerp(_now[key], want[key], k) if _now.has(key) else want[key]
	# The left hand lets go for an attack or a cast, and makes the clip's gesture.
	var both := clampf(float(_now["on"]) * float(_now.get("carry", 0.0)), 0.0, 1.0)
	if reach != null:
		reach.strength = both
	if left_fist != null:
		left_fist.influence = both
	if not _now.has("dir") or float(_now["on"]) < 0.01:
		_hand_was = null
		return
	var units := maxf(sk.global_transform.basis.get_scale().x, 0.0001)
	var arm := sk.get_bone_global_pose(b["arm"])
	var fore := sk.get_bone_global_pose(b["fore"])
	var hand := sk.get_bone_global_pose(b["hand"])
	var was := [sk.get_bone_pose_rotation(b["arm"]), sk.get_bone_pose_rotation(b["fore"]), sk.get_bone_pose_rotation(b["hand"])]
	var hips := sk.get_bone_global_pose(b["hips"]).origin
	var dir: Vector3 = (_now["dir"] as Vector3).normalized()

	# Where the fist goes: beside the body for a carry, wherever the clip has it for an attack or a cast.
	var clip_at := hand * grip.origin
	var at: Vector3 = arm.origin + (_now["at"] as Vector3) / units
	var step := (sk.get_bone_global_pose(b["leftfoot"]).origin.z - sk.get_bone_global_pose(b["rightfoot"]).origin.z)
	at.z += step * float(_now["swing"])
	at = clip_at.lerp(at, float(_now["carry"]))
	# Clear of the body, unless the hand is well out in front of it.
	var ahead := smoothstep(0.25, 0.45, (at.z - hips.z) * units) * (1.0 - float(_now["carry"]))
	at.x = minf(at.x, lerpf(hips.x - float(_now["out"]) / units, at.x, ahead))
	# The foot of the staff stays out of the ground.
	at.y = maxf(at.y, foot_m * dir.y / units)

	# The arm reaches there with its elbow back and down, and the hand closes round the staff with the
	# wrist as straight as it will go. The palm sits off the wrist, so settle the two together.
	var l1 := (fore.origin - arm.origin).length()
	var l2 := (hand.origin - fore.origin).length()
	var wrist := hand.origin
	var elbow := fore.origin
	var hb := hand.basis.orthonormalized()
	var gb := grip.basis.orthonormalized()
	var line := (hand.origin - fore.origin).normalized()
	for i in 6:
		if i < 5:
			var up := _off_line(dir, line)
			var f := (line - up * line.dot(up)).normalized()
			hb = Basis(-f, up, (-f).cross(up)) * gb.inverse()
		elif _hand_was != null:
			var q0: Quaternion = _hand_was
			var q1 := hb.get_rotation_quaternion()
			var ang := q0.angle_to(q1)
			if ang > MAX_TURN * delta:
				hb = Basis(q0.slerp(q1, MAX_TURN * delta / ang))
		wrist = at - hb * grip.origin
		var d := wrist - arm.origin
		var dist := clampf(d.length(), absf(l1 - l2) + 0.001, (l1 + l2) * 0.995)
		d = d.normalized()
		wrist = arm.origin + d * dist
		var pole := Vector3(-0.35, -0.6, -1.0)
		pole = (pole - d * pole.dot(d)).normalized()
		var ca := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
		elbow = arm.origin + d * l1 * ca + pole * l1 * sqrt(1.0 - ca * ca)
		line = (wrist - elbow).normalized()

	_hand_was = hb.get_rotation_quaternion()

	# Turn each bone the shortest way from its rest, so the sleeve isn't wrung by the clip's own twist;
	# half of the hand's turn is taken up along the forearm.
	var pb := sk.get_bone_global_pose(sk.get_bone_parent(b["arm"])).basis.orthonormalized()
	var ab: Basis = pb * _rest["arm"]
	ab = Basis(Quaternion((ab * sk.get_bone_rest(b["fore"]).origin).normalized(), (elbow - arm.origin).normalized())) * ab
	var fb: Basis = ab * _rest["fore"]
	fb = Basis(Quaternion((fb * sk.get_bone_rest(b["hand"]).origin).normalized(), line)) * fb
	var turn: Quaternion = (hb * (fb * _rest["hand"]).inverse()).get_rotation_quaternion()
	var tw := 2.0 * atan2(Vector3(turn.x, turn.y, turn.z).dot(line), turn.w)
	fb = Basis(line, wrapf(tw, -PI, PI) * 0.5) * fb
	var on := smoothstep(0.0, 1.0, float(_now["on"]))
	var to := [(pb.inverse() * ab).get_rotation_quaternion(), (ab.inverse() * fb).get_rotation_quaternion(), (fb.inverse() * hb).get_rotation_quaternion()]
	for i in 3:
		sk.set_bone_pose_rotation(b[["arm", "fore", "hand"][i]], (was[i] as Quaternion).slerp(to[i], on))


## The staff's direction, tipped forward off the forearm's line when the two come too close for a wrist.
func _off_line(dir: Vector3, line: Vector3) -> Vector3:
	var least := deg_to_rad(MIN_WRIST_DEG)
	var ang := dir.angle_to(line)
	if ang >= least and ang <= PI - least:
		return dir
	# The nearer they come, the more it tips forward; at the limit it is where it was going anyway.
	var close := 1.0 - (ang if ang < PI / 2 else PI - ang) / least
	var away := Vector3(0, 0, 0.6 * close)
	var axis := line.cross((dir - line * dir.dot(line)) + away)
	axis = (axis - line * axis.dot(line)).normalized()
	return line.rotated(axis, least if ang < PI / 2 else PI - least)
