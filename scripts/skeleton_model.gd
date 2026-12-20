## Turns a rigged humanoid (any Mixamo-style rig) into a walking skeleton: hides the body and
## adds one skinned mesh of bones (skull, spine, ribs, pelvis, limbs) bound to the same rig, so it
## plays every animation the body did. Built from simple shapes in code, so it needs no art files.
## Owned by the crypt thread; crypt.gd calls dress() on crypt undead after they spawn.
extends RefCounted

static var _cache := {}      # rig signature -> {"mesh": ArrayMesh, "skin": Skin}
static var _mat: StandardMaterial3D
static var _eye_mats := {}


## Hides the body meshes under root and adds bones on its Skeleton3D. eye is the glow in the
## sockets; tint shades the bone. Returns false when root has no usable rig.
static func dress(root: Node3D, eye: Color = Color(1.0, 0.45, 0.15), tint: Color = Color(1, 1, 1)) -> bool:
	if root.has_meta("bones_dressed"):
		return true
	var sks := root.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return false
	var sk: Skeleton3D = sks[0]
	var bones := _bone_map(sk)
	for need in ["Hips", "Spine", "Head", "LeftArm", "LeftForeArm", "LeftHand", "LeftUpLeg", "LeftLeg", "LeftFoot"]:
		if not bones.has(need):
			return false
	var key := str(sk.get_bone_count()) + "|" + str(sk.get_bone_global_rest(bones["Head"]).origin.snapped(Vector3(0.01, 0.01, 0.01)))
	if not _cache.has(key):
		_cache[key] = {"mesh": _build(sk, bones), "skin": sk.create_skin_from_rest_transforms()}
	# Hide the skinned body; weapons, shields and helmets on bone attachments stay.
	for m0 in root.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = m0
		if m.skin != null or m.get_parent() == sk:
			m.visible = false
	var mi := MeshInstance3D.new()
	mi.name = "Bones"
	mi.mesh = _cache[key]["mesh"]
	mi.skin = _cache[key]["skin"]
	sk.add_child(mi)
	mi.skeleton = mi.get_path_to(sk)
	mi.set_surface_override_material(0, _bone_mat(tint))
	mi.set_surface_override_material(1, _eye_mat(eye))
	root.set_meta("bones_dressed", true)
	return true


## Bone index by short name ("Hips", "LeftArm"...), whatever prefix the rig uses.
static func _bone_map(sk: Skeleton3D) -> Dictionary:
	var out := {}
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		for sep in [":", "_"]:
			var k := n.find(sep)
			if n.begins_with("mixamorig") and k >= 0:
				n = n.substr(k + 1)
				break
		out[n] = i
	return out


static func _bone_mat(tint: Color) -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.albedo_color = Color("#d8cfb4")
		_mat.roughness = 0.7
		_mat.rim_enabled = true
		_mat.rim = 0.25
		_mat.rim_tint = 0.4
	if tint == Color(1, 1, 1):
		return _mat
	var m: StandardMaterial3D = _mat.duplicate()
	m.albedo_color = Color("#d8cfb4") * tint
	return m


static func _eye_mat(c: Color) -> StandardMaterial3D:
	var k := c.to_html()
	if not _eye_mats.has(k):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = c
		_eye_mats[k] = m
	return _eye_mats[k]


# ---------------- building the bone mesh ----------------
static var _st: SurfaceTool
static var _eyes: SurfaceTool


## Adds a primitive mesh, placed by xf, with every vertex bound to bone b.
static func _add(st: SurfaceTool, pm: PrimitiveMesh, xf: Transform3D, b: int, shade: float = 1.0) -> void:
	var a: Array = pm.get_mesh_arrays()
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var nb := xf.basis.inverse().transposed()
	var verts := []
	for i in vs.size():
		verts.append([xf * vs[i], (nb * ns[i]).normalized()])
	var c := Color(shade, shade * 0.97, shade * 0.92)
	for k in idx:
		st.set_color(c)
		st.set_bones(PackedInt32Array([b, 0, 0, 0]))
		st.set_weights(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
		st.set_normal(verts[k][1])
		st.add_vertex(verts[k][0])


## A rod of radius r from a to b (rest positions), bound to bone bi, with knobs at the ends.
static func _rod(a: Vector3, b: Vector3, r: float, bi: int, knob: float = 0.0, shade: float = 1.0) -> void:
	var d := b - a
	var L := d.length()
	if L < 0.001:
		return
	var c := CylinderMesh.new()
	c.top_radius = r * 0.85
	c.bottom_radius = r
	c.height = L
	c.radial_segments = 7
	c.rings = 1
	var up := d / L
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var fwd := side.cross(up)
	_add(_st, c, Transform3D(Basis(side, up, fwd), (a + b) * 0.5), bi, shade)
	if knob > 0.0:
		for p in [a, b]:
			var s := SphereMesh.new()
			s.radius = knob
			s.height = knob * 2.0
			s.radial_segments = 8
			s.rings = 4
			_add(_st, s, Transform3D(Basis(), p), bi, shade)


static func _ball(p: Vector3, r: Vector3, bi: int, shade: float = 1.0, st: SurfaceTool = null) -> void:
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 12
	s.rings = 7
	_add(st if st != null else _st, s, Transform3D(Basis().scaled(r), p), bi, shade)


static func _build(sk: Skeleton3D, bones: Dictionary) -> ArrayMesh:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_eyes = SurfaceTool.new()
	_eyes.begin(Mesh.PRIMITIVE_TRIANGLES)
	var P := func(n: String) -> Vector3:
		return sk.get_bone_global_rest(bones[n]).origin if bones.has(n) else Vector3.ZERO
	var B := func(n: String) -> int:
		return int(bones.get(n, bones["Hips"]))
	var hips: Vector3 = P.call("Hips")
	var head: Vector3 = P.call("Head")
	var neck: Vector3 = P.call("Neck") if bones.has("Neck") else head - Vector3(0, 0.08, 0)
	var top: Vector3 = P.call("HeadTop_End") if bones.has("HeadTop_End") else head + Vector3(0, 0.17, 0.05)
	var hh := maxf((top - head).length(), 0.12)          # head height
	var s := hh / 0.18                                    # body scale against a 1.8 m man
	# Skull: cranium, cheek bones, jaw, teeth, dark sockets and a glow in them.
	var sc := head + (top - head) * 0.45
	_ball(sc, Vector3(0.095, 0.11, 0.115) * s, B.call("Head"))
	_ball(sc + Vector3(0, -0.06, 0.06) * s, Vector3(0.07, 0.05, 0.07) * s, B.call("Head"), 0.95)
	var jaw := BoxMesh.new()
	jaw.size = Vector3(0.1, 0.035, 0.08) * s
	_add(_st, jaw, Transform3D(Basis(Vector3.RIGHT, 0.25), sc + Vector3(0, -0.12, 0.06) * s), B.call("Head"), 0.9)
	for sx in [-1.0, 1.0]:
		_ball(sc + Vector3(sx * 0.038, -0.005, 0.095) * s, Vector3(0.03, 0.028, 0.02) * s, B.call("Head"), 0.08)
		_ball(sc + Vector3(sx * 0.038, -0.005, 0.105) * s, Vector3(0.011, 0.011, 0.008) * s, B.call("Head"), 1.0, _eyes)
	_ball(sc + Vector3(0, -0.045, 0.11) * s, Vector3(0.012, 0.018, 0.01) * s, B.call("Head"), 0.1)
	# Neck and spine: a column of vertebrae.
	var spine_n := ["Hips", "Spine", "Spine1", "Spine2", "Neck"]
	var chain: Array = []
	for n in spine_n:
		if bones.has(n):
			chain.append(n)
	for i in chain.size() - 1:
		var a: Vector3 = P.call(chain[i])
		var b: Vector3 = neck if chain[i + 1] == "Neck" else P.call(chain[i + 1])
		var steps := 3
		for k in steps:
			var p := a.lerp(b, (k + 0.5) / steps) + Vector3(0, 0, -0.03 * s)
			_ball(p, Vector3(0.028, 0.02, 0.026) * s, B.call(chain[i]), 0.9)
		_rod(a + Vector3(0, 0, -0.03 * s), b + Vector3(0, 0, -0.03 * s), 0.013 * s, B.call(chain[i]))
	_rod(neck, head, 0.016 * s, B.call("Neck") if bones.has("Neck") else B.call("Head"), 0.02 * s, 0.9)
	# Ribcage: rings round the chest, narrowing downward, with a breastbone in front.
	var chest_b: int = B.call("Spine2") if bones.has("Spine2") else B.call("Spine")
	var chest_lo: Vector3 = P.call("Spine1") if bones.has("Spine1") else hips.lerp(neck, 0.5)
	var chest_hi: Vector3 = neck.lerp(chest_lo, 0.18)
	for i in 6:
		var f := float(i) / 5.0
		var p := chest_hi.lerp(chest_lo, f)
		var w := lerpf(0.13, 0.11, f) * s
		var t := TorusMesh.new()
		t.inner_radius = 0.86
		t.outer_radius = 1.0
		t.rings = 16
		t.ring_segments = 5
		var bi: int = chest_b if f < 0.6 else (B.call("Spine1") if bones.has("Spine1") else chest_b)
		var xf := Transform3D(Basis(Vector3.RIGHT, -0.25).scaled(Vector3(w, w * 0.9, w * 0.75)), p + Vector3(0, 0, 0.02 * s))
		_add(_st, t, xf, bi, 0.92)
	_rod(chest_hi + Vector3(0, -0.02, 0.1) * s, chest_lo + Vector3(0, 0.03, 0.085) * s, 0.012 * s, chest_b, 0.0, 0.95)
	# Pelvis: two wings and a ring.
	for sx in [-1.0, 1.0]:
		_ball(hips + Vector3(sx * 0.085, 0.03, -0.01) * s, Vector3(0.07, 0.065, 0.03) * s, B.call("Hips"), 0.92)
	var pt := TorusMesh.new()
	pt.inner_radius = 0.7
	pt.outer_radius = 1.0
	pt.rings = 14
	pt.ring_segments = 5
	_add(_st, pt, Transform3D(Basis(Vector3.RIGHT, 1.2).scaled(Vector3(0.07, 0.07, 0.05) * s), hips + Vector3(0, -0.04, 0.03) * s), B.call("Hips"), 0.9)
	# Arms and legs.
	for side in ["Left", "Right"]:
		if bones.has(side + "Shoulder"):
			_rod(neck.lerp(P.call(side + "Shoulder"), 0.3) + Vector3(0, -0.05, 0.05) * s, P.call(side + "Arm"), 0.011 * s, B.call(side + "Shoulder"), 0.0, 0.95)
			# The shoulder blade.
			_ball(P.call(side + "Shoulder").lerp(P.call(side + "Arm"), 0.4) + Vector3(0, -0.07, -0.07) * s, Vector3(0.05, 0.06, 0.012) * s, B.call(side + "Shoulder"), 0.88)
		_rod(P.call(side + "Arm"), P.call(side + "ForeArm"), 0.017 * s, B.call(side + "Arm"), 0.024 * s)
		var fa: Vector3 = P.call(side + "ForeArm")
		var hd: Vector3 = P.call(side + "Hand")
		for off in [-0.012, 0.012]:
			_rod(fa + Vector3(0, 0, off) * s, hd + Vector3(0, 0, off) * s, 0.009 * s, B.call(side + "ForeArm"))
		_ball(hd, Vector3(0.03, 0.015, 0.035) * s, B.call(side + "Hand"), 0.92)
		for f in ["Thumb", "Index", "Middle", "Ring"]:
			var f1: String = side + "Hand" + f + "1"
			var f4: String = side + "Hand" + f + "4"
			if bones.has(f1) and bones.has(f4):
				_rod(P.call(f1).lerp(hd, 0.4), P.call(f4), 0.006 * s, B.call(side + "Hand"))
		_rod(P.call(side + "UpLeg"), P.call(side + "Leg"), 0.022 * s, B.call(side + "UpLeg"), 0.03 * s)
		var kn: Vector3 = P.call(side + "Leg")
		var ft: Vector3 = P.call(side + "Foot")
		_rod(kn, ft, 0.016 * s, B.call(side + "Leg"), 0.0)
		_rod(kn + Vector3(0.02, 0, -0.015) * s, ft + Vector3(0.02, 0, -0.015) * s, 0.008 * s, B.call(side + "Leg"))
		_ball(kn + Vector3(0, 0, 0.03) * s, Vector3(0.025, 0.025, 0.015) * s, B.call(side + "Leg"), 0.95)
		var toe: Vector3 = P.call(side + "ToeBase") if bones.has(side + "ToeBase") else ft + Vector3(0, -0.1, 0.12) * s
		_rod(ft, toe, 0.02 * s, B.call(side + "Foot"), 0.022 * s, 0.9)
		if bones.has(side + "Toe_End"):
			_rod(toe, P.call(side + "Toe_End"), 0.012 * s, B.call(side + "ToeBase"), 0.0, 0.9)
	var mesh := ArrayMesh.new()
	_st.commit(mesh)
	_eyes.commit(mesh)
	_st = null
	_eyes = null
	return mesh
