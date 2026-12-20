extends SkeletonModifier3D
## Closes one hand into a fist around a held weapon, after the animation has played.
## The pose is worked out once from the rest pose: each finger joint turns about the axis
## across the knuckles so its tip moves into the palm. bones = [[bone id, Quaternion], ...].

var bones: Array = []


func setup(skel: Skeleton3D, hb: int, curl: Array, thumb_curl: float) -> bool:
	var inv := skel.get_bone_global_rest(hb).affine_inverse()
	var ib := -1
	var pb := -1
	var mb := -1
	var tb := -1
	for c in skel.get_bone_children(hb):
		var n := skel.get_bone_name(c).to_lower()
		if n.contains("index"): ib = c
		elif n.contains("pinky"): pb = c
		elif n.contains("middle"): mb = c
		elif n.contains("thumb"): tb = c
	if ib == -1 or pb == -1 or mb == -1 or tb == -1:
		return false
	var hrest := skel.get_bone_global_rest(hb).basis
	var f := (inv * skel.get_bone_global_rest(mb).origin).normalized()
	var g := inv * skel.get_bone_global_rest(ib).origin - inv * skel.get_bone_global_rest(pb).origin
	g = (g - f * g.dot(f)).normalized()
	var tc := skel.get_bone_children(tb)
	var t := inv * skel.get_bone_global_rest(tc[0] if tc.size() > 0 else tb).origin
	var pn := (t - f * t.dot(f) - g * t.dot(g)).normalized()
	# Axis (in the hand's frame) that turns the finger direction toward the palm.
	var ax_hand := f.cross(pn).normalized()
	for c in skel.get_bone_children(hb):
		var thumb := skel.get_bone_name(c).to_lower().contains("thumb")
		var b := c
		var seg := 0
		while b != -1 and seg < 3:
			var ang := thumb_curl * (0.0 if seg == 0 else 1.0) if thumb else float(curl[mini(seg, curl.size() - 1)])
			if ang != 0.0:
				# The axis in this bone's own frame.
				var bb := skel.get_bone_global_rest(b).basis
				var ax := (bb.inverse() * (hrest * ax_hand)).normalized()
				if thumb:
					ax = (bb.inverse() * (hrest * f)).normalized() * -1.0
				var q := skel.get_bone_rest(b).basis.get_rotation_quaternion() * Quaternion(ax, deg_to_rad(ang))
				bones.append([b, q])
			var kids := skel.get_bone_children(b)
			b = kids[0] if kids.size() > 0 else -1
			seg += 1
	return not bones.is_empty()


func _process_modification() -> void:
	var skel := get_skeleton()
	if skel == null:
		return
	for e in bones:
		skel.set_bone_pose_rotation(int(e[0]), e[1])
