extends SkeletonModifier3D
## Brings the left hand onto the handle of a two-handed weapon held in the right hand, after the
## animation has played: a two-bone reach (upper arm, forearm) to a point on the handle, keeping the
## elbow on the side the animation bent it.
## The weapon sits in the right hand bone's frame (weapon_in_hand), so the point follows the swing.

var upper := -1
var lower := -1
var hand := -1
var rhand := -1
var weapon_in_hand := Transform3D.IDENTITY   # weapon node in the right hand bone's frame
var along_m := 0.12                          # metres up the handle (weapon +Y) from the right hand


func setup(skel: Skeleton3D, right_hand: int, left_hand: int, in_hand: Transform3D, offset_m: float) -> bool:
	rhand = right_hand
	hand = left_hand
	lower = skel.get_bone_parent(hand) if hand != -1 else -1
	# Skip twist or roll bones between the hand and the forearm.
	while lower != -1 and (skel.get_bone_name(lower).to_lower().contains("twist") or skel.get_bone_name(lower).to_lower().contains("roll")):
		lower = skel.get_bone_parent(lower)
	upper = skel.get_bone_parent(lower) if lower != -1 else -1
	while upper != -1 and (skel.get_bone_name(upper).to_lower().contains("twist") or skel.get_bone_name(upper).to_lower().contains("roll")):
		upper = skel.get_bone_parent(upper)
	weapon_in_hand = in_hand
	along_m = offset_m
	return rhand != -1 and hand != -1 and lower != -1 and upper != -1


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or upper == -1:
		return
	var rh := sk.get_bone_global_pose(rhand)
	var wp := rh * weapon_in_hand
	var up := wp.basis.y.normalized()
	var units := maxf(sk.global_transform.basis.get_scale().x, 0.0001)
	var t := wp.origin + up * (along_m / units)
	var a := sk.get_bone_global_pose(upper).origin
	var b := sk.get_bone_global_pose(lower).origin
	var c := sk.get_bone_global_pose(hand).origin
	var l1 := (b - a).length()
	var l2 := (c - b).length()
	if l1 < 0.0001 or l2 < 0.0001:
		return
	var d := t - a
	var dist := clampf(d.length(), absf(l1 - l2) + 0.001, (l1 + l2) * 0.999)
	var dir := d.normalized()
	var pole := (b - a) - dir * (b - a).dot(dir)
	if pole.length() < 0.0001:
		pole = Vector3(0, -1, 0) - dir * dir.y
	pole = pole.normalized()
	var ca := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var elbow := a + dir * l1 * ca + pole * l1 * sqrt(1.0 - ca * ca)
	var gu := sk.get_bone_global_pose(upper)
	var q1 := Quaternion((b - a).normalized(), (elbow - a).normalized())
	gu.basis = Basis(q1) * gu.basis
	sk.set_bone_global_pose(upper, gu)
	var gl := sk.get_bone_global_pose(lower)
	var hp := sk.get_bone_global_pose(hand).origin
	var q2 := Quaternion((hp - gl.origin).normalized(), (a + dir * dist - gl.origin).normalized())
	gl.basis = Basis(q2) * gl.basis
	sk.set_bone_global_pose(lower, gl)
