extends SkeletonModifier3D
## Keeps the feet of a walking or running person on the ground, after the animation has played.
##
## Every walk or run clip was made to cover the ground at one speed, straight ahead or straight back,
## and people here move faster than that, sideways and at a slant. models.gd _animate_rigged plays the
## clip at the rate this works out (stride_for), and this then:
## - lengthens or shortens the stride, so that a planted foot moves back exactly as fast as the person
##   goes forward;
## - turns the hips and legs the way the person is really going, with the chest following half way and
##   the head looking ahead, so running sideways is a run and not a shuffle;
## - keeps the legs running under a swing, a spell or a flinch made on the move;
## - on a turn on the spot, leaves the feet where they stand and brings them round one step at a time.
## Everything is worked out in the skeleton's own space: the model faces +Z with its left hand toward +X.

const CADENCE_SHARE := 0.55     # of the extra speed, how much comes from quicker steps (the rest: longer ones)
const CADENCE := [0.7, 1.45]
const STRIDE := [0.6, 1.55]
const CHEST := [0.8, 0.62, 0.45]     # how far each spine bone, hips to chest, turns with the legs
const NECK := 0.3
const HEAD := 0.12
const TURN_RATE := 13.0         # how fast the legs come round to a new direction, per second
const MAX_TURN_DEG := 100.0
const MAX_DROP := 0.09          # the hips sink at most this share of a leg's length to reach a long stride
const REACH := 0.985            # a leg never straightens beyond this
const TWIST_FREE_DEG := 70.0    # a move that turns the chest further than this takes the legs with it
const LAG_DEG := 50.0           # standing, the body turns this far before the feet have to step
const STEP_S := 0.2             # seconds a foot takes to step round
const STEP_LIFT := 0.09         # and how high it lifts, as a share of a leg's length
const FAR_M := 45.0             # further off than this only the clip's speed is matched

var ap: AnimationPlayer
var b := {}                     # bone ids: hips, spine (array), neck, head, l and r (thigh, shin, foot, toe)
var leg_len := 1.0              # skeleton units
var skel_path := ""

# set by models.gd each frame
var going := false              # on the move, on the ground
var over := false               # another move (a swing, a spell) is playing on the way
var clip := ""                  # the walk or run clip under way
var phase := 0.0                # how far through it, 0 to 1
var stride := 1.0
var heading := 0.0              # where the person is going, from where the body faces, radians
var back := false

var _yaw := 0.0
var _stride := 1.0
var _legs := 0.0                # how much of the legs comes from the walk or run clip during another move
var _on := 0.0
var _drop := 0.0
var _face := INF                # the body's turn in the world, last frame
var _feet := [0.0, 0.0]         # how far each foot stands from where the body faces
var _step := [-1.0, -1.0]       # a foot's step round, 0 to 1; -1 is standing
var _from := [0.0, 0.0]
var _still := 0.0


## False when the body has no pair of human legs, or its skeleton lies in some other direction.
func setup(skel: Skeleton3D, player: AnimationPlayer, path: String, upright: Basis) -> bool:
	if not upright.orthonormalized().is_equal_approx(Basis.IDENTITY):
		return false
	ap = player
	skel_path = path
	var id := {}
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i).to_lower().replace(":", "_").replace("toebase", "toe")
		for w in ["hips", "neck", "head", "leftupleg", "leftleg", "leftfoot", "lefttoe", "rightupleg", "rightleg", "rightfoot", "righttoe"]:
			if not id.has(w) and (n == w or n.ends_with("_" + w)):
				id[w] = i
	for w in ["hips", "neck", "head", "leftupleg", "leftleg", "leftfoot", "rightupleg", "rightleg", "rightfoot"]:
		if not id.has(w):
			return false
	b = {"hips": id["hips"], "neck": id["neck"], "head": id["head"]}
	for s in ["left", "right"]:
		var leg := [id[s + "upleg"], id[s + "leg"], id[s + "foot"], id.get(s + "toe", -1)]
		if skel.get_bone_parent(leg[0]) != b["hips"] or skel.get_bone_parent(leg[1]) != leg[0] or skel.get_bone_parent(leg[2]) != leg[1]:
			return false
		b[s] = leg
	var spine := []
	var at := skel.get_bone_parent(b["neck"])
	while at != -1 and at != b["hips"]:
		spine.push_front(at)
		at = skel.get_bone_parent(at)
	if at == -1 or spine.is_empty() or skel.get_bone_parent(b["hips"]) != -1:
		return false
	b["spine"] = spine
	var l: Array = b["left"]
	leg_len = skel.get_bone_rest(l[1]).origin.length() + skel.get_bone_rest(l[2]).origin.length()
	active = false
	return leg_len > 0.0001


## A leg bone's place in a clip: [rotation, or its rest when the clip leaves it alone].
func _turn_at(a: Animation, sk: Skeleton3D, bone: int, t: float) -> Quaternion:
	var tr := a.find_track(NodePath(skel_path + ":" + sk.get_bone_name(bone)), Animation.TYPE_ROTATION_3D)
	return a.rotation_track_interpolate(tr, t) if tr != -1 else sk.get_bone_rest(bone).basis.get_rotation_quaternion()


func _place_at(a: Animation, sk: Skeleton3D, bone: int, t: float) -> Vector3:
	var tr := a.find_track(NodePath(skel_path + ":" + sk.get_bone_name(bone)), Animation.TYPE_POSITION_3D)
	return a.position_track_interpolate(tr, t) if tr != -1 else sk.get_bone_rest(bone).origin


## The speed a clip was made for, in skeleton units a second: how fast its lower foot goes back while
## it is down. Worked out once for each clip and kept on it. 0 when the feet don't walk.
func pace(clip_name: String) -> float:
	var a := ap.get_animation(clip_name)
	if a.has_meta("gait_pace"):
		return float(a.get_meta("gait_pace"))
	var sk := get_skeleton()
	const N := 40
	var feet := [[], []]
	var low := INF
	for i in N + 1:
		var t := a.length * i / N * 0.9999
		var hips := Transform3D(Basis(_turn_at(a, sk, b["hips"], t)), _place_at(a, sk, b["hips"], t))
		for s in 2:
			var x := hips
			for bone in b[["left", "right"][s]]:
				if bone != -1:
					x = x * Transform3D(Basis(_turn_at(a, sk, bone, t)), sk.get_bone_rest(bone).origin)
			feet[s].append(x.origin)
			low = minf(low, x.origin.y)
	var got := []
	for i in N:
		var s := 0 if feet[0][i].y < feet[1][i].y else 1
		if minf(feet[s][i].y, feet[s][i + 1].y) - low < leg_len * 0.04:
			got.append(absf(feet[s][i + 1].z - feet[s][i].z) * N / a.length)
	got.sort()
	var p: float = got[got.size() / 2] if not got.is_empty() else 0.0
	a.set_meta("gait_pace", p)
	return p


## How fast to play a clip made for `made` so that it covers `speed`, and how long its strides are then.
static func stride_for(speed: float, made: float, stretch: bool) -> Vector2:
	var r := speed / maxf(made, 0.01)
	if not stretch:
		return Vector2(clampf(r, 0.5, 1.7), 1.0)
	var c := clampf(pow(r, CADENCE_SHARE), CADENCE[0], CADENCE[1])
	return Vector2(c, clampf(r / c, STRIDE[0], STRIDE[1]))


## Called every frame by models.gd before the pose is made. free: standing or walking, with no other
## move under way. face: the body's turn in the world.
func tick(dt: float, face: float, free: bool, near: bool) -> void:
	var turned := 0.0 if _face == INF else wrapf(face - _face, -PI, PI)
	_face = face
	var want := 0.0
	if going:
		want = wrapf(heading - (PI if back else 0.0), -PI, PI)
		want = clampf(want, -deg_to_rad(MAX_TURN_DEG), deg_to_rad(MAX_TURN_DEG))
	if going and _on < 0.05:
		_yaw = want                 # setting off: straight away the right way
	# not lerp_angle: from one side to the other the legs swing through the front
	_yaw = lerpf(_yaw, want, 1.0 - exp(-TURN_RATE * dt))
	_stride = lerpf(_stride, stride if going else 1.0, 1.0 - exp(-10.0 * dt))
	_on = move_toward(_on, 1.0 if going else 0.0, dt * 7.0)
	_legs = move_toward(_legs, 1.0 if going and over else 0.0, dt * 8.0)
	_turn_feet(dt, turned, free and not going)
	active = near and (_on > 0.0 or _legs > 0.0 or _feet[0] != 0.0 or _feet[1] != 0.0)
	if not active:
		_drop = 0.0


## Feet stay put while the body turns above them, until it has turned too far or has come to rest.
func _turn_feet(dt: float, turned: float, standing: bool) -> void:
	_still = 0.0 if absf(turned) > 0.002 else _still + dt
	for i in 2:
		if not standing:
			_step[i] = -1.0
			_feet[i] = move_toward(_feet[i], 0.0, dt * 8.0)
			continue
		if absf(turned) > 1.5:      # put down somewhere else, not turned
			_feet[i] = 0.0
			_step[i] = -1.0
			continue
		var lim := deg_to_rad(LAG_DEG) * 1.6
		if _step[i] >= 0.0:
			_step[i] += dt / STEP_S
			_from[i] = clampf(_from[i] - turned, -lim, lim)
			_feet[i] = _from[i] * (1.0 - smoothstep(0.0, 1.0, _step[i]))
			if _step[i] >= 1.0:
				_step[i] = -1.0
				_feet[i] = 0.0
			continue
		_feet[i] = clampf(_feet[i] - turned, -lim, lim)
		var far: bool = absf(_feet[i]) > deg_to_rad(LAG_DEG)
		var tidy: bool = _still > 0.12 and absf(_feet[i]) > deg_to_rad(4.0)
		# one foot at a time, starting with the one on the side it turns to
		var first: bool = _step[1 - i] < 0.0 and (absf(_feet[i]) > absf(_feet[1 - i]) + 0.01 or (i == 0) == (_feet[i] < 0.0))
		if (far or tidy) and first:
			_step[i] = 0.0
			_from[i] = _feet[i]


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or b.is_empty():
		return
	var hips := sk.get_bone_global_pose(b["hips"])
	var spine: Array = b["spine"]
	var torso := []
	for s in spine:
		torso.append(sk.get_bone_global_pose(s).basis.orthonormalized())
	var neck := sk.get_bone_global_pose(b["neck"]).basis.orthonormalized()
	var head := sk.get_bone_global_pose(b["head"]).basis.orthonormalized()

	# During another move the legs and hips come from the walk or run clip, and the chest stays as posed.
	var w := smoothstep(0.0, 1.0, _legs)
	if w > 0.0 and clip != "" and ap.has_animation(clip):
		var a := ap.get_animation(clip)
		var t := fposmod(phase, 1.0) * a.length
		var hq := _turn_at(a, sk, b["hips"], t)
		var twist := absf(wrapf(hips.basis.get_euler().y - Basis(hq).get_euler().y, -PI, PI))
		w *= 1.0 - smoothstep(deg_to_rad(TWIST_FREE_DEG), deg_to_rad(TWIST_FREE_DEG + 50.0), twist)
		hips = Transform3D(Basis(hips.basis.get_rotation_quaternion().slerp(hq, w)), hips.origin.lerp(_place_at(a, sk, b["hips"], t), w))
		for side in ["left", "right"]:
			for bone in b[side]:
				if bone != -1:
					sk.set_bone_pose_rotation(bone, sk.get_bone_pose_rotation(bone).slerp(_turn_at(a, sk, bone, t), w))

	# The hips turn the way the legs are going, or stay with the feet on a turn on the spot.
	var lag := (float(_feet[0]) + float(_feet[1])) * 0.5
	var yaw := _yaw * _on
	var turn := Basis(Vector3.UP, yaw + lag * 0.6)
	var was := hips
	hips.basis = turn * hips.basis.orthonormalized()

	# Where each ankle goes: the clip's own place, turned with the legs and stretched along the way.
	var way := Vector3(sin(yaw), 0, cos(yaw))
	var ik: bool = absf(_stride - 1.0) * _on > 0.004 or _feet[0] != 0.0 or _feet[1] != 0.0
	var ankles := []
	var soles := []
	var need := 0.0
	if ik:
		for i in 2:
			var leg: Array = b[["left", "right"][i]]
			var x := was
			for k in 3:
				x = x * sk.get_bone_pose(leg[k])
			var r := Basis(Vector3.UP, yaw + float(_feet[i]))
			var from := r * (x.origin - was.origin)
			from += way * from.dot(way) * (_stride - 1.0) * _on
			if _step[i] >= 0.0:
				from.y += sin(PI * clampf(_step[i], 0.0, 1.0)) * STEP_LIFT * leg_len * clampf(absf(_from[i]) / 0.6, 0.3, 1.0)
			ankles.append(hips.origin + from)
			soles.append(r * x.basis.orthonormalized())
			# only a foot near the ground pulls the hips down
			var top := hips * sk.get_bone_rest(leg[0]).origin
			var d: Vector3 = ankles[i] - top
			var flat := Vector2(d.x, d.z).length()
			var tall := sqrt(maxf(0.0, pow(leg_len * REACH, 2) - flat * flat))
			if x.origin.y < leg_len * 0.2:
				need = maxf(need, -d.y - tall)
		_drop = lerpf(_drop, clampf(need, 0.0, MAX_DROP * leg_len), 0.35)
		hips.origin.y -= _drop
	sk.set_bone_pose_position(b["hips"], hips.origin)
	sk.set_bone_pose_rotation(b["hips"], hips.basis.get_rotation_quaternion())

	# The spine unwinds bone by bone, and the head looks where the body faces.
	var pb := hips.basis
	for i in spine.size():
		var share: float = CHEST[mini(i, 2)] if spine.size() > 1 else CHEST[2]
		var g: Basis = Basis(Vector3.UP, yaw * share) * torso[i]
		sk.set_bone_pose_rotation(spine[i], (pb.inverse() * g).get_rotation_quaternion())
		pb = g
	var ng := Basis(Vector3.UP, yaw * NECK) * neck
	sk.set_bone_pose_rotation(b["neck"], (pb.inverse() * ng).get_rotation_quaternion())
	if sk.get_bone_parent(b["head"]) == b["neck"]:
		sk.set_bone_pose_rotation(b["head"], (ng.inverse() * (Basis(Vector3.UP, yaw * HEAD) * head)).get_rotation_quaternion())

	if ik:
		for i in 2:
			_reach(sk, hips, b[["left", "right"][i]], ankles[i], soles[i])


## Bends one leg so that its ankle comes to `to`, the knee keeping the side it was bent to.
func _reach(sk: Skeleton3D, hips: Transform3D, leg: Array, to: Vector3, sole: Basis) -> void:
	var thigh := hips * sk.get_bone_pose(leg[0])
	var shin := thigh * sk.get_bone_pose(leg[1])
	var foot := shin * sk.get_bone_pose(leg[2])
	var l1 := (shin.origin - thigh.origin).length()
	var l2 := (foot.origin - shin.origin).length()
	var d := to - thigh.origin
	var dist := clampf(d.length(), absf(l1 - l2) + 0.001, (l1 + l2) * REACH)
	d = d.normalized()
	var old := (foot.origin - thigh.origin).normalized()
	var swing := Basis(Quaternion(old, d))
	var pole := swing * (shin.origin - thigh.origin)
	pole -= d * pole.dot(d)
	if pole.length() < 0.001 * leg_len:
		pole = hips.basis.z - d * hips.basis.z.dot(d)
	pole = pole.normalized()
	var ca := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var knee := thigh.origin + d * l1 * ca + pole * l1 * sqrt(1.0 - ca * ca)
	var ankle := thigh.origin + d * dist
	var tb := swing * thigh.basis.orthonormalized()
	tb = Basis(Quaternion((swing * (shin.origin - thigh.origin)).normalized(), (knee - thigh.origin).normalized())) * tb
	var sb := tb * Basis(sk.get_bone_pose_rotation(leg[1]))
	sb = Basis(Quaternion((sb * sk.get_bone_pose_position(leg[2])).normalized(), (ankle - knee).normalized())) * sb
	sk.set_bone_pose_rotation(leg[0], (hips.basis.orthonormalized().inverse() * tb).get_rotation_quaternion())
	sk.set_bone_pose_rotation(leg[1], (tb.inverse() * sb).get_rotation_quaternion())
	sk.set_bone_pose_rotation(leg[2], (sb.inverse() * sole).get_rotation_quaternion())
