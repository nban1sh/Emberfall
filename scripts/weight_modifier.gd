extends SkeletonModifier3D
## Gives a person weight, on top of whatever clip is playing: they lean into a start and a turn, rock back
## when they pull up, jolt when struck (also in the middle of a swing or a spell), and breathe.
## Runs right after gait_modifier.gd and shares its bones. The model faces +Z with its left hand toward +X.

const LEAN_START := 0.016       # radians for each metre a second squared of speeding up
const LEAN_TURN := 0.017        # radians for each (radian a second x metre a second) of turning
const LEAN_MAX := 0.24
const STIFF := 150.0            # how fast the body comes back upright after a blow
const DAMP := 13.0
const BREATH := 0.016

var gait                        # gait_modifier.gd on the same skeleton
var _face := INF
var _v := Vector2.ZERO
var _lean := Vector2.ZERO       # forward, to the left
var _jolt := Vector3.ZERO       # pitch, turn, sideways
var _jolt_v := Vector3.ZERO
var _t := randf() * 10.0
var _breath := 0.0


## A blow lands. hard: 1 is an ordinary one. side: -1 to 1, from the right or from the left.
func strike(hard: float, side: float) -> void:
	_jolt_v += Vector3(-4.6, side * 4.2, side * 2.4) * hard


func tick(dt: float, face: float, ground: Vector2, still: bool, near: bool) -> void:
	active = near
	if dt <= 0.0:
		return
	var turned := 0.0 if _face == INF else wrapf(face - _face, -PI, PI) / dt
	_face = face
	if absf(turned) > 12.0:         # put down somewhere else, not turned
		turned = 0.0
	var acc := (ground - _v) / dt
	_v = _v.lerp(ground, 1.0 - exp(-9.0 * dt))
	acc = (ground - _v) * 9.0
	var want := Vector2(acc.y * LEAN_START, acc.x * LEAN_START + turned * ground.y * LEAN_TURN)
	_lean = _lean.lerp(want.limit_length(LEAN_MAX), 1.0 - exp(-9.0 * dt))
	var left := dt
	while left > 0.0:               # small steps, so that a slow frame can't fling the body about
		var h := minf(left, 0.012)
		_jolt_v += (-_jolt * STIFF - _jolt_v * DAMP) * h
		_jolt += _jolt_v * h
		left -= h
	_jolt = _jolt.clampf(-0.55, 0.55)
	_t += dt
	_breath = move_toward(_breath, 1.0 if still else 0.25, dt * 1.5)


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or gait == null or gait.b.is_empty():
		return
	var b: Dictionary = gait.b
	# The whole body tips from the feet, the spine carries on from there, and the head stays nearly level.
	var tip := Basis(Vector3.RIGHT, _lean.x * 0.45 + _jolt.x * 0.18) * Basis(Vector3.BACK, -_lean.y * 0.7 - _jolt.z * 0.2)
	var hips := sk.get_bone_global_pose(b["hips"])
	var order := []
	var was := []
	for s in b["spine"]:
		order.append(s)
		was.append(sk.get_bone_global_pose(s).basis.orthonormalized())
	order.append(b["neck"])
	was.append(sk.get_bone_global_pose(b["neck"]).basis.orthonormalized())
	var linked: bool = sk.get_bone_parent(b["head"]) == b["neck"]
	if linked:
		order.append(b["head"])
		was.append(sk.get_bone_global_pose(b["head"]).basis.orthonormalized())
	hips = Transform3D(tip, Vector3.ZERO) * hips
	sk.set_bone_pose_position(b["hips"], hips.origin)
	sk.set_bone_pose_rotation(b["hips"], hips.basis.orthonormalized().get_rotation_quaternion())
	var pb := hips.basis.orthonormalized()
	var chest: int = b["spine"].size()
	var air := sin(_t * 1.75) * BREATH * _breath
	for i in order.size():
		var g: Basis
		if i < chest:
			var k := float(i + 1) / chest
			g = Basis(Vector3.UP, _jolt.y * k) * Basis(Vector3.RIGHT, lerpf(_lean.x * 0.45, _lean.x, k) + _jolt.x * k - air * k) * Basis(Vector3.BACK, -_lean.y * lerpf(0.7, 0.9, k) - _jolt.z * k)
		else:
			# the head lags a blow a little, and keeps its eyes ahead on a lean
			g = Basis(Vector3.UP, _jolt.y * 0.35) * Basis(Vector3.RIGHT, _lean.x * 0.35 + _jolt.x * 0.7 + air * 0.4) * Basis(Vector3.BACK, -_lean.y * 0.35 - _jolt.z * 1.2)
		var to: Basis = g * was[i]
		sk.set_bone_pose_rotation(order[i], (pb.inverse() * to).get_rotation_quaternion())
		pb = to


## When in a clip the weapon hand moves fastest: the blow itself. Worked out once for each clip.
func blow_at(clip_name: String) -> float:
	var a: Animation = gait.ap.get_animation(clip_name)
	if a.has_meta("blow_at"):
		return float(a.get_meta("blow_at"))
	var sk := get_skeleton()
	var hand := -1
	for i in sk.get_bone_count():
		if sk.get_bone_name(i).to_lower().ends_with("righthand"):
			hand = i
	var chain := []
	while hand != -1:
		chain.push_front(hand)
		hand = sk.get_bone_parent(hand)
	const N := 60
	var best := 0.0
	var at := a.length * 0.4
	var last := Vector3.INF
	for i in N + 1:
		var t := a.length * i / N * 0.999
		var x := Transform3D.IDENTITY
		for bone in chain:
			x = x * Transform3D(Basis(gait._turn_at(a, sk, bone, t)), gait._place_at(a, sk, bone, t))
		if last != Vector3.INF and x.origin.distance_to(last) > best:
			best = x.origin.distance_to(last)
			at = t
		last = x.origin
	a.set_meta("blow_at", at)
	return at


## How fast to play a swing at this point in it: a quick wind-up, a fast blow, a beat where it lands, then easing out.
func swing_rate(clip_name: String, at: float) -> float:
	var d := at - blow_at(clip_name)
	if d < -0.16:
		return 1.55
	if d < 0.05:
		return 2.1
	if d < 0.09:
		return 0.35
	return lerpf(1.0, 1.4, smoothstep(0.09, 0.5, d))
