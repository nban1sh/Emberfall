extends SkeletonModifier3D
## Carries and swings a polearm (spear, halberd, poleaxe, trident), after the animation has played.
##
## There are no clips made for a long shaft, so the body's own moves come from the poses in data/art.json
## (weapons kinds polearm "moves"), and the playing clip gives the time and the legs:
## - "carry" moves (standing, walking, running): the hands hold the shaft where the pose says, on top of
##   the clip's own steps. A pose can differ in a fight ("ready");
## - "strokes" (thrust, sweep, chop): keys along the clip, each a full pose of hands, shaft, chest and feet.
## The rear (right) hand holds the shaft near its foot, and the left slides along it, always within reach.
## With one_hand (a guard with a shield) only the right arm and the chest move, and only in strokes.
##
## A pose, everything seen from the body (the model faces +Z with its left hand toward +X):
##   at     where the right fist is, in metres from the middle of the shoulders [left, up, ahead]
##   aim    which way the head points, degrees [toward the left, up]
##   roll   degrees the edge is turned about the shaft; 0 is straight down on a level shaft
##   gap    metres from the right fist up to the left; left 0 lets the left arm go
##   slide  metres the shaft is pushed forward through the right fist
##   chest  degrees the chest turns [toward the left, forward]; torso 0 leaves it to the clip
##   lunge  metres the left foot steps ahead
##   follow 1 turns the whole pose with the clip's chest (a spin)

const EASE := 9.0                # how fast one carry turns into the next, per second
const MIN_WRIST_DEG := 52.0      # the shaft never comes nearer than this to the forearm's line,
const MAX_SLANT_DEG := 28.0      # but the fist slants across the shaft no more than this
const REACH := 0.985
const MIN_GAP := 0.16
const PLAIN := {"at": [-0.2, -0.45, 0.2], "aim": [0, 80], "roll": 0.0, "gap": 0.5, "left": 0.0, "slide": 0.0, "chest": [0, 0], "torso": 0.0, "lunge": 0.0, "follow": 0.0, "swing": 0.0, "on": 1.0}

var ap: AnimationPlayer
var gait = null                  # gait_modifier.gd: on the move the legs are its own
var left_fist: SkeletonModifier3D
var fighting := false               # in a fight (models.gd)
var one_hand := false
var b := {}
var units := 1.0                 # metres in a skeleton unit
var poses := {}
var strokes := {}
var role_of := {}                # clip name -> [carry pose, carry pose in a fight] or [stroke]
var holder: Node3D
var weapon_local := Transform3D.IDENTITY
var foot_m := 0.5                # from the fist down to the shaft's foot, metres
var tip_m := 1.2
var _holder_rest := Transform3D.IDENTITY
var _grip := {}                  # each hand's frame round the shaft, in the hand bone
var _rest := {}
var _now := {}
var _from := {}
var _stroke := ""
var _last_t := 0.0


func setup(skel: Skeleton3D, player: AnimationPlayer, roles: Dictionary, spec: Dictionary, hold: Node3D, w_local: Transform3D, rh: int, r_grip: Transform3D, lh: int, l_grip, single: bool) -> bool:
	ap = player
	one_hand = single
	holder = hold
	weapon_local = w_local
	_holder_rest = hold.transform
	units = 1.0 / maxf(r_grip.basis.x.length(), 0.000001)
	poses = {}
	for p in spec.get("poses", {}):
		poses[p] = _full(spec["poses"][p])
	for s in spec.get("strokes", {}):
		var keys := []
		var last := _full(poses.get("ready", {}))
		for k in spec["strokes"][s]["keys"]:
			last = _full(k, _full(poses.get(k["to"], {})) if k.has("to") else last)   # only names what changes
			keys.append(last)
		strokes[s] = keys
	var of: Dictionary = spec.get("one_hand" if single else "roles", {})
	for r in of:
		if roles.has(r):
			role_of[str(roles[r])] = of[r]
	for r in roles:                # a clip named after a stroke is that stroke, whatever the role
		if not single and strokes.has(str(roles[r])):
			role_of[str(roles[r])] = str(roles[r])
	b = {"r": [skel.get_bone_parent(skel.get_bone_parent(rh)), skel.get_bone_parent(rh), rh]}
	_grip["r"] = r_grip
	if lh != -1 and l_grip is Transform3D:
		b["l"] = [skel.get_bone_parent(skel.get_bone_parent(lh)), skel.get_bone_parent(lh), lh]
		_grip["l"] = l_grip
	elif not single:
		return false
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i).to_lower()
		for w in ["hips", "neck", "leftupleg", "leftleg", "leftfoot", "rightupleg", "rightleg", "rightfoot"]:
			if n.ends_with(w) and not b.has(w):
				b[w] = i
	for w in ["hips", "neck", "leftupleg", "leftleg", "leftfoot", "rightupleg", "rightleg", "rightfoot"]:
		if not b.has(w):
			return false
	var spine := []
	var at := skel.get_bone_parent(b["neck"])
	while at != -1 and at != b["hips"]:
		spine.push_front(at)
		at = skel.get_bone_parent(at)
	b["spine"] = spine
	for side in ["r", "l"]:
		for bone in b.get(side, []):
			if bone == -1:
				return false
			_rest[bone] = skel.get_bone_rest(bone).basis.orthonormalized()
	return at != -1 and not spine.is_empty() and not role_of.is_empty()


## How far the shaft reaches below and above the right fist, for keeping it out of the ground.
func measure(lo: float, hi: float) -> void:
	foot_m = maxf(0.0, -lo)
	tip_m = maxf(0.0, hi)


static func _full(p: Dictionary, base: Dictionary = PLAIN) -> Dictionary:
	var out := base.duplicate(true)
	for k in p:
		if not str(k).begins_with("_"):
			out[k] = p[k]
	return out


static func _mix(a: Dictionary, c: Dictionary, k: float) -> Dictionary:
	var out := {}
	for key in PLAIN:
		var x = a[key]
		var y = c[key]
		if x is Array:
			var v := []
			for i in x.size():
				v.append(lerpf(float(x[i]), float(y[i]), k))
			out[key] = v
		else:
			out[key] = lerpf(float(x), float(y), k)
	return out


## The pose this frame.
func _want(delta: float) -> void:
	var clip := String(ap.current_animation if ap.current_animation != "" else ap.assigned_animation)
	var r = role_of.get(clip)
	if r is String and strokes.has(r):
		# a clip that is paused, or over, stays where it was
		var t: float = ap.current_animation_position if ap.current_animation != "" else (_last_t if _stroke == r else ap.get_animation(clip).length)
		if _stroke != r or t < _last_t:
			_from = _now if not _now.is_empty() else (poses["ready"] as Dictionary)
			if one_hand and float(_from["on"]) < 0.5:
				_from = _full({"on": 0.0}, strokes[r][0])
			_from = _from.duplicate(true)
			var spun := float(_from["aim"][0])
			_from["aim"][0] = wrapf(spun, -180.0, 180.0)
			_stroke = r
		_last_t = t
		t /= maxf(ap.get_animation(clip).length, 0.01)
		var a := _from
		var ta := 0.0
		for key in strokes[r]:
			if t <= float(key["t"]):
				var k := clampf((t - ta) / maxf(float(key["t"]) - ta, 0.001), 0.0, 1.0)
				match str(key.get("ease", "")):
					"in": k = pow(k, 1.4)
					"out": k = 1.0 - (1.0 - k) * (1.0 - k)
					"line": pass
					_: k = smoothstep(0.0, 1.0, k)
				_now = _mix(a, key, k)
				return
			a = key
			ta = float(key["t"])
		_now = _mix(a, a, 0.0)
		return
	_stroke = ""
	var to: Dictionary
	if r is Array and poses.has(r[0]):
		to = poses[r[1] if fighting and r.size() > 1 else r[0]]
	else:
		to = _full({"on": 0.0}, _now if not _now.is_empty() else PLAIN)
	if _now.is_empty():
		_now = _mix(to, to, 0.0)
	_now["aim"][0] = wrapf(float(_now["aim"][0]), -180.0, 180.0)
	_now = _mix(_now, to, 1.0 - exp(-EASE * delta))


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or not is_instance_valid(ap) or not is_instance_valid(holder):
		return
	_want(delta)
	var on := smoothstep(0.0, 1.0, float(_now["on"]))
	if left_fist != null:
		left_fist.influence = on * float(_now["left"])
	if on < 0.01:
		holder.transform = _holder_rest
		return
	var was := {}
	for side in ["r", "l"]:
		for bone in b.get(side, []):
			was[bone] = sk.get_bone_pose_rotation(bone)
	var legs := 0.0 if gait != null and gait.going else 1.0
	var face := _body(sk, on, legs)

	# the shaft
	var aim: Array = _now["aim"]
	var turn := face * Basis(Vector3.UP, deg_to_rad(float(aim[0]))) * Basis(Vector3.RIGHT, -deg_to_rad(float(aim[1])))
	var dir := turn.z
	var mid := (sk.get_bone_global_pose(b["r"][0]).origin + sk.get_bone_global_pose(b["l"][0]).origin) * 0.5 if b.has("l") else sk.get_bone_global_pose(b["neck"]).origin
	var pa: Array = _now["at"]
	var at := mid + face * Vector3(pa[0], pa[1], pa[2]) / units
	if float(_now["swing"]) != 0.0:
		at.z += (sk.get_bone_global_pose(b["leftfoot"]).origin.z - sk.get_bone_global_pose(b["rightfoot"]).origin.z) * float(_now["swing"])
	# neither end goes into the ground
	var slide := float(_now["slide"])
	at.y = maxf(at.y, maxf((foot_m - slide) * dir.y, -(tip_m + slide) * dir.y) / units + 0.02 / units)
	# the left arm may be too short for the pose: the whole shaft comes nearer to it
	var l := 0.0 if one_hand or not b.has("l") else on * float(_now["left"])
	var gap := float(_now["gap"]) / units
	var near := 0.0
	var far := 0.0
	if l > 0.01:
		var sh := sk.get_bone_global_pose(b["l"][0]).origin
		far = _length(sk, "l") * REACH - 0.03 / units
		for i in 3:
			near = (sh - at).dot(dir)
			var hold := at + dir * clampf(near, MIN_GAP / units, maxf(gap, MIN_GAP / units))
			var short := hold.distance_to(sh) - far
			if short <= 0.0:
				break
			at += (sh - hold).normalized() * short * l
	_arm(sk, "r", at, dir)
	for i in 3:
		var bone: int = b["r"][i]
		sk.set_bone_pose_rotation(bone, (was[bone] as Quaternion).slerp(sk.get_bone_pose_rotation(bone), on))
	var hand := sk.get_bone_global_pose(b["r"][2])
	var fist := hand * (_grip["r"] as Transform3D).origin

	# the weapon in the fist
	var w := turn * Basis(Vector3.BACK, deg_to_rad(float(_now["roll"]))) * Basis(Vector3.UP, Vector3.BACK, Vector3.RIGHT)
	var held := hand.affine_inverse() * Transform3D(w.scaled(Vector3.ONE / units), fist + dir * slide / units) * weapon_local.affine_inverse()
	if on <= 0.99:
		# part way: whatever its slant, the shaft still runs through the fist
		held = _holder_rest.interpolate_with(held, on)
		held.origin = _holder_rest.origin + (held.basis * weapon_local.basis).y.normalized() * slide * on / units
	holder.transform = held

	# the left hand, as far up the shaft as asked or as the arm can reach
	if l < 0.01:
		return
	var sh := sk.get_bone_global_pose(b["l"][0]).origin
	near = (sh - fist).dot(dir)
	var side_off := (sh - fist - dir * near).length()
	var span := sqrt(maxf(0.0, far * far - side_off * side_off))
	gap = maxf(clampf(gap, near - span, near + span), MIN_GAP / units)
	for i in 5:
		var palm := _arm(sk, "l", fist + dir * gap, dir)
		if (palm - fist).cross(dir).length() * units < 0.008:
			break
		gap = maxf(lerpf(gap, near, 0.3), MIN_GAP / units)     # out of reach: closer to the shoulder
	for bone in b["l"]:
		sk.set_bone_pose_rotation(bone, (was[bone] as Quaternion).slerp(sk.get_bone_pose_rotation(bone), l))


func _length(sk: Skeleton3D, side: String) -> float:
	return sk.get_bone_rest(b[side][1]).origin.length() + sk.get_bone_rest(b[side][2]).origin.length()


## Turns the chest and hips and steps into the stroke. Returns the way the pose faces.
func _body(sk: Skeleton3D, on: float, legs: float) -> Basis:
	var spine: Array = b["spine"]
	var top: int = spine[-1]
	var front := sk.get_bone_global_pose(top).basis.orthonormalized() * sk.get_bone_global_rest(top).basis.orthonormalized().inverse()
	var yaw := atan2(front.z.x, front.z.z)
	var follow := float(_now["follow"])
	var face := Basis(Vector3.UP, yaw * follow) if follow > 0.0 else Basis.IDENTITY
	var chest: Array = _now["chest"]
	var torso := float(_now["torso"]) * on * (1.0 - follow)
	var lunge := float(_now["lunge"]) * on * legs / units
	if torso < 0.01 and absf(lunge) * units < 0.002:
		return face
	var turn := wrapf(deg_to_rad(float(chest[0])) - yaw, -PI, PI) * torso
	var lean := deg_to_rad(float(chest[1])) * torso
	var neck := sk.get_bone_global_pose(b["neck"]).basis.orthonormalized()
	var hips := sk.get_bone_global_pose(b["hips"])
	var ankles := []
	for s in ["left", "right"]:
		ankles.append(sk.get_bone_global_pose(b[s + "foot"]))
	# The chest's upright now, so that the lean asked for is the lean it gets.
	var stoop := atan2(front.y.z, front.y.y) if follow < 0.5 else 0.0
	if legs > 0.0:
		hips.basis = Basis(Vector3.UP, turn * 0.35 * legs) * hips.basis
		hips.origin += Vector3(0, -absf(lunge) * 0.24, lunge * 0.56)
		sk.set_bone_global_pose(b["hips"], hips)
	var left_turn := turn * (1.0 - 0.35 * legs) / spine.size()
	for s in spine:
		var g := sk.get_bone_global_pose(s)
		g.basis = Basis(Vector3.UP, left_turn) * g.basis
		sk.set_bone_global_pose(s, g)
	var across := Basis(Vector3.UP, deg_to_rad(float(chest[0])) * 0.5) * Vector3.RIGHT
	for s in spine:
		var g := sk.get_bone_global_pose(s)
		g.basis = Basis(across, (lean - stoop * torso) / spine.size()) * g.basis
		sk.set_bone_global_pose(s, g)
	# the eyes stay on the target
	var ng := sk.get_bone_global_pose(b["neck"])
	ng.basis = Basis(ng.basis.get_rotation_quaternion().slerp(neck.get_rotation_quaternion(), 0.85)).scaled(ng.basis.get_scale())
	sk.set_bone_global_pose(b["neck"], ng)
	if legs > 0.0:
		for i in 2:
			var a: Transform3D = ankles[i]
			if i == 0:
				a.origin.z += lunge
			_leg(sk, ["left", "right"][i], a)
	return face


## Bends a leg so that its ankle is at `to`, the knee keeping the side it was bent to.
func _leg(sk: Skeleton3D, s: String, to: Transform3D) -> void:
	var thigh := sk.get_bone_global_pose(b[s + "upleg"])
	var shin := sk.get_bone_global_pose(b[s + "leg"])
	var foot := sk.get_bone_global_pose(b[s + "foot"])
	var l1 := (shin.origin - thigh.origin).length()
	var l2 := (foot.origin - shin.origin).length()
	var d := to.origin - thigh.origin
	var dist := clampf(d.length(), absf(l1 - l2) + 0.001, (l1 + l2) * 0.995)
	d = d.normalized()
	var pole := Vector3(0.25 if s == "left" else -0.35, 0, 1)
	pole = (pole - d * pole.dot(d)).normalized()
	var ca := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var knee := thigh.origin + d * l1 * ca + pole * l1 * sqrt(1.0 - ca * ca)
	thigh.basis = Basis(Quaternion((shin.origin - thigh.origin).normalized(), (knee - thigh.origin).normalized())) * thigh.basis
	sk.set_bone_global_pose(b[s + "upleg"], thigh)
	shin = sk.get_bone_global_pose(b[s + "leg"])
	foot = sk.get_bone_global_pose(b[s + "foot"])
	shin.basis = Basis(Quaternion((foot.origin - shin.origin).normalized(), (thigh.origin + d * dist - shin.origin).normalized())) * shin.basis
	sk.set_bone_global_pose(b[s + "leg"], shin)
	foot = sk.get_bone_global_pose(b[s + "foot"])
	foot.basis = to.basis
	sk.set_bone_global_pose(b[s + "foot"], foot)


## Reaches with one arm until its palm is at `at`, closed round a shaft that runs along dir, elbow down
## and out. Returns where the palm ended up.
func _arm(sk: Skeleton3D, side: String, at: Vector3, dir: Vector3) -> Vector3:
	var arm: Transform3D = sk.get_bone_global_pose(b[side][0])
	var fore: int = b[side][1]
	var hand: int = b[side][2]
	var grip: Transform3D = _grip[side]
	var gb := grip.basis.orthonormalized()
	var out := 1.0 if side == "l" else -1.0
	var l1 := sk.get_bone_rest(fore).origin.length()
	var l2 := sk.get_bone_rest(hand).origin.length()
	var line := (at - arm.origin).normalized()
	var elbow := arm.origin
	var hb := Basis.IDENTITY
	for i in 7:
		var up := _slant(dir, line)
		var f := (line - up * line.dot(up)).normalized()
		# the fingers run on from the forearm, and the palm faces the other hand's side
		var x := f * out
		hb = Basis(x, up, x.cross(up)) * gb.inverse()
		var wrist := at - hb * grip.origin
		var d := wrist - arm.origin
		var dist := clampf(d.length(), absf(l1 - l2) + 0.001, (l1 + l2) * REACH)
		d = d.normalized()
		wrist = arm.origin + d * dist
		var pole := Vector3(out * 0.55, -1.0, -0.45)
		pole = (pole - d * pole.dot(d)).normalized()
		var ca := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
		elbow = arm.origin + d * l1 * ca + pole * l1 * sqrt(1.0 - ca * ca)
		line = line.lerp((wrist - elbow).normalized(), 0.7).normalized() if i < 5 else (wrist - elbow).normalized()
	# Each bone turns the shortest way from its rest, so the sleeve isn't wrung; half of the hand's turn is
	# taken up along the forearm.
	var pb := sk.get_bone_global_pose(sk.get_bone_parent(b[side][0])).basis.orthonormalized()
	var ab: Basis = pb * _rest[b[side][0]]
	ab = Basis(Quaternion((ab * sk.get_bone_rest(fore).origin).normalized(), (elbow - arm.origin).normalized())) * ab
	var fb: Basis = ab * _rest[fore]
	fb = Basis(Quaternion((fb * sk.get_bone_rest(hand).origin).normalized(), line)) * fb
	var q: Quaternion = (hb * (fb * _rest[hand]).inverse()).get_rotation_quaternion()
	var tw := 2.0 * atan2(Vector3(q.x, q.y, q.z).dot(line), q.w)
	fb = Basis(line, wrapf(tw, -PI, PI) * 0.5) * fb
	sk.set_bone_pose_rotation(b[side][0], (pb.inverse() * ab).get_rotation_quaternion())
	sk.set_bone_pose_rotation(fore, (ab.inverse() * fb).get_rotation_quaternion())
	sk.set_bone_pose_rotation(hand, (fb.inverse() * hb).get_rotation_quaternion())
	return sk.get_bone_global_pose(hand) * grip.origin


## The shaft's direction as the fist holds it: slanted across the palm when the shaft lies too close to the
## forearm's own line for a wrist to bend.
func _slant(dir: Vector3, line: Vector3) -> Vector3:
	var ang := dir.angle_to(line)
	var near := minf(ang, PI - ang)
	var least := deg_to_rad(MIN_WRIST_DEG)
	if near >= least:
		return dir
	var axis := line.cross(dir)
	if axis.length() < 0.001:
		axis = line.cross(Vector3.UP)
	axis = axis.normalized()
	var by := minf(least - near, deg_to_rad(MAX_SLANT_DEG))
	return dir.rotated(axis, by if ang < PI / 2 else -by)
