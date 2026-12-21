extends SkeletonModifier3D
## Two-handed hold, after the animation has played.
##
## When the clip itself brings both hands together (the great sword moves), the weapon is turned so
## its handle runs from one palm to the other, starting at the lower hand, so both fists close round
## the grip wherever the clip puts them. When the clip keeps the hands apart (moves made for a sword
## and shield), the left arm reaches instead: a two-bone reach to a point along_m up the handle.

var upper := -1
var lower := -1
var hand := -1
var rhand := -1
var holder: Node3D = null                     # the weapon's holder node under the right hand
var holder_rest := Transform3D.IDENTITY       # its one-handed place in the right hand bone's frame
var weapon_local := Transform3D.IDENTITY      # the weapon node inside the holder
var right_grip := Vector3.ZERO                # palm point of the right hand, in its bone frame
var left_grip := Vector3.ZERO                 # palm point of the left hand, in its bone frame
var along_m := 0.12                           # reach fallback: metres up the handle from the right hand
var max_gap_m := 0.45                         # palms further apart than this: use the reach instead
var lift_m := 0.0                             # the lower hand sits this far up from the grip point


func setup(skel: Skeleton3D, right_hand: int, left_hand: int, hold: Node3D, w_local: Transform3D, r_grip: Vector3, l_grip: Vector3, offset_m: float) -> bool:
	rhand = right_hand
	hand = left_hand
	lower = skel.get_bone_parent(hand) if hand != -1 else -1
	while lower != -1 and (skel.get_bone_name(lower).to_lower().contains("twist") or skel.get_bone_name(lower).to_lower().contains("roll")):
		lower = skel.get_bone_parent(lower)
	upper = skel.get_bone_parent(lower) if lower != -1 else -1
	while upper != -1 and (skel.get_bone_name(upper).to_lower().contains("twist") or skel.get_bone_name(upper).to_lower().contains("roll")):
		upper = skel.get_bone_parent(upper)
	holder = hold
	holder_rest = hold.transform if hold != null else Transform3D.IDENTITY
	weapon_local = w_local
	right_grip = r_grip
	left_grip = l_grip
	along_m = offset_m
	return rhand != -1 and hand != -1 and lower != -1 and upper != -1 and holder != null


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or upper == -1 or not is_instance_valid(holder):
		return
	var units := maxf(sk.global_transform.basis.get_scale().x, 0.0001)
	var rh := sk.get_bone_global_pose(rhand)
	var lh := sk.get_bone_global_pose(hand)
	var pr := rh * right_grip
	var pl := lh * left_grip
	var d := pl - pr
	# The one-handed weapon frame, in skeleton space.
	var w0 := rh * holder_rest * weapon_local
	var up0 := w0.basis.y.normalized()
	if d.length() * units <= max_gap_m and d.length() > 0.0001:
		# Both palms on the handle: turn the weapon so the handle runs through both.
		var dn := d.normalized()
		var lower_p := pr
		var axis := dn
		if dn.dot(up0) < 0.0:
			# The left hand is on the pommel side: it is the lower hand.
			lower_p = pl
			axis = -dn
		var q := Quaternion(up0, axis)
		var w := Transform3D(Basis(q) * w0.basis, lower_p + axis * (lift_m / units))
		holder.transform = rh.affine_inverse() * w * weapon_local.affine_inverse()
		return
	holder.transform = holder_rest
	_reach(sk, rh, units)


## The left arm reaches to a point along_m up the handle from the right hand.
func _reach(sk: Skeleton3D, rh: Transform3D, units: float) -> void:
	var wp := rh * holder_rest * weapon_local
	var t := wp.origin + wp.basis.y.normalized() * (along_m / units)
	var a := sk.get_bone_global_pose(upper).origin
	var b := sk.get_bone_global_pose(lower).origin
	var c := sk.get_bone_global_pose(hand).origin
	var l1 := (b - a).length()
	var l2 := (c - b).length()
	if l1 < 0.0001 or l2 < 0.0001:
		return
	var dd := t - a
	var dist := clampf(dd.length(), absf(l1 - l2) + 0.001, (l1 + l2) * 0.999)
	var dir := dd.normalized()
	var pole := (b - a) - dir * (b - a).dot(dir)
	if pole.length() < 0.0001:
		pole = Vector3(0, -1, 0) - dir * dir.y
	pole = pole.normalized()
	var ca := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var elbow := a + dir * l1 * ca + pole * l1 * sqrt(1.0 - ca * ca)
	var gu := sk.get_bone_global_pose(upper)
	gu.basis = Basis(Quaternion((b - a).normalized(), (elbow - a).normalized())) * gu.basis
	sk.set_bone_global_pose(upper, gu)
	var gl := sk.get_bone_global_pose(lower)
	var hp := sk.get_bone_global_pose(hand).origin
	gl.basis = Basis(Quaternion((hp - gl.origin).normalized(), (a + dir * dist - gl.origin).normalized())) * gl.basis
	sk.set_bone_global_pose(lower, gl)
