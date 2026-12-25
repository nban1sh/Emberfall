extends SkeletonModifier3D
## Keeps a skeleton's face on what is in front of it. The shambling clips fold the body over and drop the
## head to the chest, so all you saw of the dead was the top of a skull. This straightens a back bent
## further than LEAN_DEG and lifts the face. Put on last by skeleton_model.gd.

const LEAN_DEG := 30.0     # how far the back may bend forward
const DOWN_DEG := 8.0      # how far the face may sink below level
const SIDE_DEG := 30.0     # and turn away from where the body faces
const MOST_DEG := 75.0     # a neck bends no further than this
const NECK_SHARE := 0.45

var spine := -1
var neck := -1
var head := -1
var ap: AnimationPlayer
var _k := 1.0


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or head == -1 or neck == -1 or spine == -1:
		return
	# The fallen lie as they fell.
	var down: bool = ap != null and String(ap.current_animation if ap.is_playing() else ap.assigned_animation).to_lower().contains("death")
	_k = move_toward(_k, 0.0 if down else 1.0, delta * 5.0)
	if _k <= 0.0:
		return
	var base := sk.get_bone_global_pose(spine)
	var back := sk.get_bone_global_pose(neck).origin - base.origin
	var lean := atan2(back.z, back.y) - deg_to_rad(LEAN_DEG)
	if lean > 0.0 and back.y > 0.0:
		base.basis = Basis(Vector3.RIGHT, -lean * _k) * base.basis
		sk.set_bone_global_pose(spine, base)
	# The rig faces +Z at rest, so what the head's rest turned forward shows where the face points now.
	var pose := sk.get_bone_global_pose(head).basis.orthonormalized()
	var face: Vector3 = pose * (sk.get_bone_global_rest(head).basis.orthonormalized().inverse() * Vector3.BACK)
	var flat := Vector2(face.x, face.z)
	var yaw := clampf(atan2(flat.x, flat.y), -deg_to_rad(SIDE_DEG), deg_to_rad(SIDE_DEG))
	var pitch := clampf(asin(clampf(face.y, -1.0, 1.0)), -deg_to_rad(DOWN_DEG), deg_to_rad(15.0))
	var want := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	var ang := face.angle_to(want)
	if ang < 0.01 or ang > 3.0:
		return
	var turn := face.cross(want).normalized()
	var by := minf(ang, deg_to_rad(MOST_DEG)) * _k
	for step in [[neck, NECK_SHARE], [head, 1.0 - NECK_SHARE]]:
		var g := sk.get_bone_global_pose(step[0])
		g.basis = Basis(turn, by * float(step[1])) * g.basis
		sk.set_bone_global_pose(step[0], g)
