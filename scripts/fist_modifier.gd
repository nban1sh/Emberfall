extends SkeletonModifier3D
## Closes one hand into a fist around a held weapon, after the animation has played.
## The pose is worked out once from the rest pose: each finger joint turns about the axis
## across the knuckles so its tip moves into the palm. bones = [[bone id, Quaternion], ...].

var bones: Array = []
## Fitted fists by rig and grip, since every character on one rig gets the same answer.
static var _fit_cache := {}
## Half the handle's thickness (across and out of the palm, bone units). When set, each joint closes until
## the finger touches the handle, so thick and thin handles are both held by their surface. finger_r and
## thumb_r are half the thickness of a finger and the thumb, skin how far the palm's skin is from the bones.
var handle := Vector2.ZERO
var finger_r := 0.0
var thumb_r := 0.0
var skin := 0.0


## thumb_aim: when set (a point in the hand bone's rest frame, normally just past the far side of
## the handle), the thumb's root turns so the thumb reaches round the handle toward it, and its two
## outer joints bend by thumb_curl, so the thumb closes over the curled fingers as in a real fist.
##
## grip: when set (the handle's frame in the hand bone's rest frame, +Y along the handle, +Z out of
## the palm), the fist is fitted to the handle instead of using fixed angles:
## - each finger's curl is scaled until its tip comes round to the palm side of the handle,
##   finger_tip (bone units) out from the handle's line, so the ring and pinky, which are shorter
##   and start further round, close on the handle like the index and middle;
## - the thumb is turned and bent until its tip lies across the curled fingers, thumb_tip
##   ([out from the handle, toward the index] in bone units), the way a thumb closes a real fist.
func setup(skel: Skeleton3D, hb: int, curl: Array, thumb_curl: float, thumb_base: float = 0.0, thumb_wrap: bool = false, thumb_aim = null, grip = null, finger_tip: float = 0.0, thumb_tip: Vector2 = Vector2.ZERO) -> bool:
	var inv := skel.get_bone_global_rest(hb).affine_inverse()
	var ib := -1
	var pb := -1
	var mb := -1
	var tb := -1
	var rb := -1
	for c in skel.get_bone_children(hb):
		var n := skel.get_bone_name(c).to_lower()
		if n.contains("index"): ib = c
		elif n.contains("pinky"): pb = c
		elif n.contains("middle"): mb = c
		elif n.contains("thumb"): tb = c
		elif n.contains("ring") and pb == -1: rb = c
	if pb == -1:
		pb = rb   # four-fingered rigs (the Mixamo ghoul) end at the ring finger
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
	if handle != Vector2.ZERO and grip is Transform3D:
		var k := "wrap|%s|%s|%s|%s|%s|%s" % [skel.get_bone_name(hb), str(skel.get_bone_global_rest(hb)), str(grip), str(handle), finger_r, thumb_r]
		if not _fit_cache.has(k):
			_fit_cache[k] = _wrap(skel, hb, f, ax_hand, hrest, grip)
		bones = (_fit_cache[k] as Array).duplicate()
		return not bones.is_empty()
	var fit := grip is Transform3D and finger_tip > 0.0
	var key := ""
	if fit:
		key = "%s|%s|%s|%s|%s|%s" % [skel.get_bone_name(hb), str(skel.get_bone_global_rest(hb)), str(grip), finger_tip, thumb_tip, str(curl)]
		if _fit_cache.has(key):
			bones = (_fit_cache[key] as Array).duplicate()
			return not bones.is_empty()
	for c in skel.get_bone_children(hb):
		if skel.get_bone_name(c).to_lower().contains("thumb"):
			var aim = thumb_aim
			var tcurl := thumb_curl
			if fit and thumb_aim is Vector3 and thumb_tip != Vector2.ZERO:
				var best := _fit_thumb(skel, hb, c, g, hrest, grip, thumb_tip, thumb_curl)
				aim = best[0]
				tcurl = best[1]
			bones.append_array(_thumb_entries(skel, hb, c, g, hrest, ax_hand, f, aim, tcurl, thumb_base, thumb_wrap))
			continue
		var sc := _finger_scale(skel, c, ax_hand, hrest, curl, grip, finger_tip, f) if fit else 1.0
		bones.append_array(_finger_entries(skel, c, ax_hand, hrest, curl, sc))
	if fit:
		_fit_cache[key] = bones.duplicate()
	return not bones.is_empty()


## Closes the hand on the handle the way a real one does: joint by joint from the knuckle, each until its
## part of the finger touches the handle; then the thumb comes round the other side as far as it reaches,
## over the fingers and never through them or the handle.
func _wrap(skel: Skeleton3D, hb: int, f: Vector3, ax_hand: Vector3, hrest: Basis, grip: Transform3D) -> Array:
	var gi := Transform3D(grip.basis.orthonormalized(), grip.origin).affine_inverse()
	var fwd := (gi.basis * f)
	fwd = Vector3(signf(fwd.x), 0, 0)
	var out: Array = []
	var parts: Array = []   # the closed fingers' pieces, in the handle's frame
	var tb := -1
	for c in skel.get_bone_children(hb):
		if skel.get_bone_name(c).to_lower().contains("thumb"):
			tb = c
			continue
		var most: Array = [88.0, 105.0, 75.0]
		var curl: Array = [0.0, 0.0, 0.0]
		for seg in 3:
			while curl[seg] < float(most[seg]):
				curl[seg] += 3.0
				var pts := _points(skel, c, _finger_entries(skel, c, ax_hand, hrest, curl, 1.0), gi)
				if pts.size() < seg + 2:
					break
				if _room(pts[seg], pts[seg + 1], finger_r * (1.0 - 0.1 * seg)) < 0.0 or (seg > 0 and pts[seg + 1].z < -handle.y + finger_r * 0.6):
					curl[seg] -= 3.0
					break
		var done := _finger_entries(skel, c, ax_hand, hrest, curl, 1.0)
		out.append_array(done)
		var pp := _points(skel, c, done, gi)
		for i in pp.size() - 1:
			parts.append([pp[i], pp[i + 1]])
	if tb == -1:
		return out
	var want := Vector3(fwd.x * handle.x * 0.6, 0.014 * finger_r / 0.013, handle.y + thumb_r * 0.95)
	var rest := _points(skel, tb, [], gi)
	var d0: Vector3 = (rest[-1] - rest[0]).normalized()
	var best: Array = [want, 20.0, 20.0]
	var best_cost := 1e9
	var step := 0.05 * finger_r / 0.013
	var cstep := 20.0
	for pass_i in 5:
		var from := best.duplicate()
		for i in range(-1, 2):
			for j in range(-1, 2):
				for k in range(-1, 2):
					var aim: Vector3 = from[0] + Vector3(i, j, k) * step
					for m in range(-1, 2):
						for n in range(-1, 2):
							var c1 := clampf(float(from[1]) + cstep * m, 0.0, 55.0)
							var c2 := clampf(float(from[2]) + cstep * n, 0.0, 65.0)
							var pts := _points(skel, tb, _thumb_round(skel, tb, hrest, gi, d0, (aim - rest[0]).normalized(), fwd, c1, c2), gi)
							var cost: float = (pts[-1] - want).length()
							cost += 0.35 * maxf(0.0, _room(pts[1], pts[2], thumb_r))   # the thumb lies along the handle, it doesn't stick out
							for sg in pts.size() - 1:
								cost += 6.0 * maxf(0.0, -_room(pts[sg], pts[sg + 1], thumb_r * (1.0 if sg < 2 else 0.9)))
								if sg > 0:
									for q in parts:
										var near := Geometry3D.get_closest_points_between_segments(pts[sg], pts[sg + 1], q[0], q[1])
										cost += 4.0 * maxf(0.0, (thumb_r + finger_r) * 0.88 - (near[0] - near[1]).length())
							if cost < best_cost:
								best_cost = cost
								best = [aim, c1, c2]
		step *= 0.6
		cstep *= 0.6
	out.append_array(_thumb_round(skel, tb, hrest, gi, d0, ((best[0] as Vector3) - rest[0]).normalized(), fwd, best[1], best[2]))
	return out


## The thumb turned at its root from d0 to d1 (handle's frame), its outer joints bent round the handle.
func _thumb_round(skel: Skeleton3D, tb: int, hrest: Basis, gi: Transform3D, d0: Vector3, d1: Vector3, fwd: Vector3, c1: float, c2: float) -> Array:
	var to_hand := gi.basis.inverse()
	var q := Quaternion(d0, d1)
	var bend := Vector3(0, 0, 1).cross(fwd).normalized()
	var out: Array = []
	var b := tb
	for seg in 3:
		if b == -1:
			break
		var bb := skel.get_bone_global_rest(b).basis.orthonormalized()
		var ax := q.get_axis() if seg == 0 else q.inverse() * bend
		var ang := q.get_angle() if seg == 0 else deg_to_rad(c1 if seg == 1 else c2)
		if ang > 0.0001:
			out.append([b, skel.get_bone_rest(b).basis.get_rotation_quaternion() * Quaternion((bb.inverse() * (hrest.orthonormalized() * (to_hand * ax))).normalized(), ang)])
		var kids := skel.get_bone_children(b)
		b = kids[0] if kids.size() > 0 else -1
	return out


## The joints of a finger and its tip, in the handle's frame, with these joint rotations.
func _points(skel: Skeleton3D, root_bone: int, entries: Array, gi: Transform3D) -> Array:
	var rot := {}
	for e in entries:
		rot[int(e[0])] = e[1]
	var out: Array = []
	var t := Transform3D.IDENTITY
	var b := root_bone
	var last := Vector3.ZERO
	while b != -1 and out.size() < 3:
		var rest := skel.get_bone_rest(b)
		t = t * Transform3D(Basis(rot.get(b, rest.basis.get_rotation_quaternion())), rest.origin)
		last = rest.origin
		out.append(gi * t.origin)
		var kids := skel.get_bone_children(b)
		b = kids[0] if kids.size() > 0 else -1
	out.append(gi * (t * (last * 0.8)))
	return out


## How far a piece of a finger, r thick, is from the handle's surface at its nearest (below 0: inside).
func _room(a: Vector3, b: Vector3, r: float) -> float:
	var least := 1e9
	for i in 5:
		var p := a.lerp(b, (i + 0.5) / 5.0)
		var v := Vector2(p.x, p.z)
		var l := maxf(v.length(), 0.00001)
		least = minf(least, l - 1.0 / Vector2(v.x / l / handle.x, v.y / l / handle.y).length() - r)
	return least


## One finger's joints bent by curl * scale (at most 115 degrees a joint).
func _finger_entries(skel: Skeleton3D, root_bone: int, ax_hand: Vector3, hrest: Basis, curl: Array, scale: float) -> Array:
	var out: Array = []
	var b := root_bone
	var seg := 0
	while b != -1 and seg < 3:
		var ang := minf(float(curl[mini(seg, curl.size() - 1)]) * scale, 115.0)
		if ang != 0.0:
			var bb := skel.get_bone_global_rest(b).basis
			var ax := (bb.inverse() * (hrest * ax_hand)).normalized()
			out.append([b, skel.get_bone_rest(b).basis.get_rotation_quaternion() * Quaternion(ax, deg_to_rad(ang))])
		var kids := skel.get_bone_children(b)
		b = kids[0] if kids.size() > 0 else -1
		seg += 1
	return out


## The thumb's joints: aimed at a point (root joint) and bent by curl (outer joints), or, without an
## aim, the older fixed bend (base at the root, curl further out).
func _thumb_entries(skel: Skeleton3D, hb: int, tb: int, g: Vector3, hrest: Basis, ax_hand: Vector3, f: Vector3, aim, curl: float, base: float, wrap: bool) -> Array:
	var out: Array = []
	var inv := skel.get_bone_global_rest(hb).affine_inverse()
	var aim_q := Quaternion.IDENTITY
	var aim_axis := Vector3.ZERO
	var aim_on := aim is Vector3
	if aim_on:
		var chain: Array = [tb]
		while chain.size() < 3 and skel.get_bone_children(chain[-1]).size() > 0:
			chain.append(skel.get_bone_children(chain[-1])[0])
		var p1 := inv * skel.get_bone_global_rest(tb).origin
		var pl := inv * skel.get_bone_global_rest(chain[-1]).origin
		var pp := inv * skel.get_bone_global_rest(chain[-2] if chain.size() > 1 else tb).origin
		var tip := pl + (pl - pp)
		var d0 := (tip - p1).normalized()
		var d1 := ((aim as Vector3) - p1).normalized()
		aim_q = Quaternion(d0, d1)
		aim_axis = d1.cross(g).normalized()
	var b := tb
	var seg := 0
	while b != -1 and seg < 3:
		var rq := skel.get_bone_rest(b).basis.get_rotation_quaternion()
		var bbt := skel.get_bone_global_rest(b).basis
		if aim_on:
			if seg == 0:
				var aa := aim_q.get_angle()
				if aa > 0.0001:
					var axb := (bbt.inverse() * (hrest * aim_q.get_axis())).normalized()
					out.append([b, rq * Quaternion(axb, aa)])
			elif curl != 0.0:
				var axc := (bbt.inverse() * (hrest * aim_axis)).normalized()
				out.append([b, rq * Quaternion(axc, deg_to_rad(curl))])
		else:
			var ang := base if seg == 0 else curl
			if ang != 0.0:
				var ax := (bbt.inverse() * (hrest * ax_hand)).normalized()
				if not wrap:
					ax = (bbt.inverse() * (hrest * f)).normalized() * -1.0
				out.append([b, rq * Quaternion(ax, deg_to_rad(ang))])
		var kids := skel.get_bone_children(b)
		b = kids[0] if kids.size() > 0 else -1
		seg += 1
	return out


## Where a finger or thumb tip ends up, in the hand's frame, with these joint rotations.
func _tip(skel: Skeleton3D, root_bone: int, entries: Array) -> Vector3:
	var rot := {}
	for e in entries:
		rot[int(e[0])] = e[1]
	var t := Transform3D.IDENTITY
	var b := root_bone
	while b != -1:
		var rest := skel.get_bone_rest(b)
		var q: Quaternion = rot.get(b, rest.basis.get_rotation_quaternion())
		t = t * Transform3D(Basis(q), rest.origin)
		var kids := skel.get_bone_children(b)
		b = kids[0] if kids.size() > 0 else -1
	return t.origin


## The curl scale that brings this finger's tip round the handle to the palm side: finger_tip out
## from the handle's line, on the side away from the knuckles and a little toward the palm.
func _finger_scale(skel: Skeleton3D, root_bone: int, ax_hand: Vector3, hrest: Basis, curl: Array, grip: Transform3D, finger_tip: float, f: Vector3) -> float:
	var gp := grip.origin
	var gd := grip.basis.y.normalized()
	var out_palm := grip.basis.z.normalized()
	var fwd := (f - gd * f.dot(gd)).normalized()
	var want := (-fwd * 0.92 - out_palm * 0.38).normalized() * finger_tip
	var best := 1.0
	var best_d := 1e9
	var s := 0.4
	while s <= 2.2:
		var rel := _tip(skel, root_bone, _finger_entries(skel, root_bone, ax_hand, hrest, curl, s)) - gp
		var d := ((rel - gd * rel.dot(gd)) - want).length()
		if d < best_d:
			best_d = d
			best = s
		s += 0.02
	return best


## The thumb aim and bend that lay its tip across the curled fingers: thumb_tip.x out from the
## handle on the far side from the palm, thumb_tip.y up the handle toward the index finger.
func _fit_thumb(skel: Skeleton3D, hb: int, tb: int, g: Vector3, hrest: Basis, grip: Transform3D, thumb_tip: Vector2, curl0: float) -> Array:
	var gp := grip.origin
	var gd := grip.basis.y.normalized()
	var out_palm := grip.basis.z.normalized()
	var side := grip.basis.x.normalized()
	var want := gp + out_palm * thumb_tip.x + gd * thumb_tip.y
	var unit := maxf(thumb_tip.length(), 0.0001)
	var best: Array = [want, curl0]
	var best_d := 1e9
	# Coarse search over where the thumb aims (out, along, across) and how far it bends, then a finer
	# one round the best.
	var step := unit * 0.5
	var centre := want
	var cstep := 20.0
	var ccen := 45.0
	for pass_i in 4:
		var found: Array = best
		for i in range(-2, 3):
			for j in range(-2, 3):
				for k in range(-2, 3):
					var aim := centre + out_palm * (step * i) + gd * (step * j) + side * (step * k)
					for m in range(-2, 3):
						var c := clampf(ccen + cstep * m, 0.0, 100.0)
						var tip := _tip(skel, tb, _thumb_entries(skel, hb, tb, g, hrest, Vector3.ZERO, Vector3.ZERO, aim, c, 0.0, true))
						var d := (tip - want).length()
						if d < best_d:
							best_d = d
							found = [aim, c]
		best = found
		centre = best[0]
		ccen = best[1]
		step *= 0.5
		cstep *= 0.5
	return best


func _process_modification() -> void:
	var skel := get_skeleton()
	if skel == null:
		return
	for e in bones:
		skel.set_bone_pose_rotation(int(e[0]), e[1])
