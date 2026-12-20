extends SkeletonModifier3D
## Closes one hand into a fist around a held weapon, after the animation has played.
## The pose is worked out once from the rest pose: each finger joint turns about the axis
## across the knuckles so its tip moves into the palm. bones = [[bone id, Quaternion], ...].

var bones: Array = []


## thumb_aim: when set (a point in the hand bone's rest frame, normally just past the far side of
## the handle), the thumb's root turns so the thumb reaches round the handle toward it, and its two
## outer joints bend by thumb_curl, so the thumb closes over the curled fingers as in a real fist.
func setup(skel: Skeleton3D, hb: int, curl: Array, thumb_curl: float, thumb_base: float = 0.0, thumb_wrap: bool = false, thumb_aim = null) -> bool:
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
	# Thumb aim, worked out in the hand's frame from the rest pose.
	var aim_q := Quaternion.IDENTITY
	var aim_axis := Vector3.ZERO
	var aim_on := thumb_aim is Vector3
	if aim_on:
		var chain: Array = [tb]
		while chain.size() < 3 and skel.get_bone_children(chain[-1]).size() > 0:
			chain.append(skel.get_bone_children(chain[-1])[0])
		var p1 := inv * skel.get_bone_global_rest(tb).origin
		var pl := inv * skel.get_bone_global_rest(chain[-1]).origin
		var pp := inv * skel.get_bone_global_rest(chain[-2] if chain.size() > 1 else tb).origin
		var tip := pl + (pl - pp)
		var d0 := (tip - p1).normalized()
		var d1 := ((thumb_aim as Vector3) - p1).normalized()
		aim_q = Quaternion(d0, d1)
		aim_axis = d1.cross(g).normalized()
	for c in skel.get_bone_children(hb):
		var thumb := skel.get_bone_name(c).to_lower().contains("thumb")
		var b := c
		var seg := 0
		while b != -1 and seg < 3:
			if thumb and aim_on:
				var bbt := skel.get_bone_global_rest(b).basis
				var rq := skel.get_bone_rest(b).basis.get_rotation_quaternion()
				if seg == 0:
					var ah := aim_q.get_axis()
					var aa := aim_q.get_angle()
					if aa > 0.0001:
						var axb := (bbt.inverse() * (hrest * ah)).normalized()
						bones.append([b, rq * Quaternion(axb, aa)])
				elif thumb_curl != 0.0:
					var axc := (bbt.inverse() * (hrest * aim_axis)).normalized()
					bones.append([b, rq * Quaternion(axc, deg_to_rad(thumb_curl))])
				var kt := skel.get_bone_children(b)
				b = kt[0] if kt.size() > 0 else -1
				seg += 1
				continue
			var ang := (thumb_base if seg == 0 else thumb_curl) if thumb else float(curl[mini(seg, curl.size() - 1)])
			if ang != 0.0:
				# The axis in this bone's own frame.
				var bb := skel.get_bone_global_rest(b).basis
				var ax := (bb.inverse() * (hrest * ax_hand)).normalized()
				if thumb and not thumb_wrap:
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
