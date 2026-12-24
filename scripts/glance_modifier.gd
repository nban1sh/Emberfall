extends SkeletonModifier3D
## A look over the shoulder: turns the neck and head toward a point after the clip has played, while the
## body stays at its work. main.gd says when and where to (glance_at), and it fades in and out by itself.

const MAX_YAW := 1.15          # radians to either side of where the body faces
const MAX_PITCH := 0.45
const GIVE_UP := 2.0           # someone further round than this is behind them: no glance
const NECK_SHARE := 0.35

var head := -1
var neck := -1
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
	var goal := (turn * sk.get_bone_global_rest(head).basis).orthonormalized().get_rotation_quaternion()
	var now := hp.basis.orthonormalized().get_rotation_quaternion()
	var k := smoothstep(0.0, 1.0, strength)
	var part := Quaternion.IDENTITY.slerp(goal * now.inverse(), k)
	if neck != -1:
		var np := sk.get_bone_global_pose(neck)
		np.basis = Basis(Quaternion.IDENTITY.slerp(part, NECK_SHARE)) * np.basis
		sk.set_bone_global_pose(neck, np)
		hp = sk.get_bone_global_pose(head)
		part = Quaternion.IDENTITY.slerp(part, 1.0 - NECK_SHARE)
	hp.basis = Basis(part) * hp.basis
	sk.set_bone_global_pose(head, hp)
