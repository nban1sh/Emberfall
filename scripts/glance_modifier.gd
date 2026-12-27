extends SkeletonModifier3D
## A look over the shoulder: turns the neck and head toward a point after the clip has played, while the
## body stays at its work. main.gd says when and where to (glance_at), and it fades in and out by itself.

const MAX_YAW := 1.15          # radians to either side of where the body faces
const MAX_PITCH := 0.45
const GIVE_UP := 2.0           # someone further round than this is behind them: no glance
const NECK_SHARE := 0.35
# Someone bent over their work: the upper back lifts for part of the way, and the head stops at what a neck can do.
const BENT := 0.7              # radians the chest leans before the back helps
const MAX_LIFT := 0.5
const MAX_BACK := 0.95         # the most the head turns away from the chest

var head := -1
var neck := -1
var chest := -1
var facing: Node3D = null      # the person's root: its +Z is ahead
var at := Vector3.ZERO         # where to look, in the world
var wanted := false
var strength := 0.0
var _yaw := 0.0
var _pitch := 0.0


func setup(skel: Skeleton3D, body: Node3D) -> bool:
	for b in skel.get_bone_count():
		var nm := skel.get_bone_name(b).to_lower()
		if head == -1 and nm.ends_with("head"):
			head = b
	if head == -1:
		return false
	neck = skel.get_bone_parent(head)
	chest = skel.get_bone_parent(neck) if neck != -1 else -1
	facing = body
	active = false
	return true


func glance_at(point: Vector3, on: bool) -> void:
	at = point
	wanted = on
	if on:
		active = true


## Called every frame while the person is drawn.
func step(dt: float) -> void:
	if active:
		strength = move_toward(strength, 1.0 if wanted else 0.0, dt * 2.5)
		if strength <= 0.0 and not wanted:
			active = false


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or head == -1 or strength <= 0.0 or not is_instance_valid(facing):
		return
	var hp := sk.get_bone_global_pose(head)
	var eye: Vector3 = facing.to_local(sk.global_transform * hp.origin)
	var to: Vector3 = facing.to_local(at) - eye
	var yaw := atan2(to.x, to.z)
	if wanted:
		if absf(yaw) > GIVE_UP:
			wanted = false
		else:
			_yaw = clampf(yaw, -MAX_YAW, MAX_YAW)
			_pitch = clampf(-atan2(to.y, Vector2(to.x, to.z).length()), -MAX_PITCH, MAX_PITCH)
	# The head's own rest pose looks straight ahead, so aim that and blend from the clip.
	var into := (sk.global_transform.basis.orthonormalized().inverse() * facing.global_transform.basis.orthonormalized())
	var turn := into * Basis.from_euler(Vector3(_pitch, _yaw, 0.0)) * into.inverse()
	var k := smoothstep(0.0, 1.0, strength)
	var goal := (turn * sk.get_bone_global_rest(head).basis).orthonormalized().get_rotation_quaternion()
	if chest != -1:
		goal = _ease_bent(sk, goal, into, k)
		hp = sk.get_bone_global_pose(head)
	var now := hp.basis.orthonormalized().get_rotation_quaternion()
	var part := Quaternion.IDENTITY.slerp(goal * now.inverse(), k)
	if neck != -1:
		var np := sk.get_bone_global_pose(neck)
		np.basis = Basis(Quaternion.IDENTITY.slerp(part, NECK_SHARE)) * np.basis
		sk.set_bone_global_pose(neck, np)
		hp = sk.get_bone_global_pose(head)
		part = Quaternion.IDENTITY.slerp(part, 1.0 - NECK_SHARE)
	hp.basis = Basis(part) * hp.basis
	sk.set_bone_global_pose(head, hp)


## Lifts a bent chest, and returns the goal for the head held to what the neck can reach from there.
func _ease_bent(sk: Skeleton3D, goal: Quaternion, into: Basis, k: float) -> Quaternion:
	var cp := sk.get_bone_global_pose(chest)
	var lean := cp.basis.orthonormalized() * sk.get_bone_global_rest(chest).basis.orthonormalized().inverse()
	var up := (into * Vector3.UP).normalized()
	var tilted := lean * up
	var bend := tilted.angle_to(up)
	if bend <= BENT:
		return goal
	var axis := tilted.cross(up).normalized()
	var lift := minf(MAX_LIFT, (bend - BENT) * 0.8)
	# the arms keep to their work: they rise with the shoulders but point where they did
	var arms := {}
	for c in sk.get_bone_children(chest):
		if c != neck:
			for arm in sk.get_bone_children(c):
				arms[arm] = sk.get_bone_global_pose(arm).basis
	cp.basis = Basis(axis, lift * k) * cp.basis
	sk.set_bone_global_pose(chest, cp)
	for arm in arms:
		sk.set_bone_global_pose(arm, Transform3D(arms[arm], sk.get_bone_global_pose(arm).origin))
	# where the head would be if it simply followed the lifted chest
	var straight := (Basis(axis, lift) * lean * sk.get_bone_global_rest(head).basis).orthonormalized().get_rotation_quaternion()
	var away := straight.angle_to(goal)
	return goal if away <= MAX_BACK else straight.slerp(goal, MAX_BACK / away)
