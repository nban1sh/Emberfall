## Turns a rigged humanoid (any Mixamo-style rig) into a walking skeleton: hides the body and
## adds one skinned mesh of bones (skull, spine, ribs, pelvis, limbs) bound to the same rig, so it
## plays every animation the body did. The bones are the sculpted set in BONES_GLB (built by
## art-src/bones/build_bones.py on the Barrow Ghoul's rig), moved piece by piece onto whatever
## body wears them; without that file they are built from simple shapes in code.
## Owned by the crypt thread; crypt.gd calls dress() on crypt undead after they spawn.
extends RefCounted

const SkullGlare = preload("res://scripts/skull_glare.gd")
const BONES_GLB := "res://assets/undead/barrow_bones.glb"

static var _cache := {}      # rig signature -> {"mesh": ArrayMesh, "skin": Skin}
static var _ref := {}        # the sculpted bones, read once from BONES_GLB
static var _mat: StandardMaterial3D
static var _eye_mats := {}


## Hides the body meshes under root and adds bones on its Skeleton3D. eye is the glow in the
## sockets; tint shades the bone; armor adds the iron helm and breastplate (sculpted bones only).
## kit picks what a skeleton with a body of its own wears without armor (KITS).
## Returns false when root has no usable rig.
static func dress(root: Node3D, eye: Color = Color(1.0, 0.45, 0.15), tint: Color = Color(1, 1, 1), armor: bool = false, kit: int = 0) -> bool:
	if root.has_meta("bones_dressed"):
		return true
	if root.has_meta("bone_body"):
		return _dress_own(root, str(root.get_meta("bone_body")), eye, tint, ["Cloth", "Iron"] if armor else ["Cage"] + KITS[posmod(kit, KITS.size())])
	var sks := root.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return false
	var sk: Skeleton3D = sks[0]
	var bones := _bone_map(sk)
	for need in ["Hips", "Spine", "Head", "LeftArm", "LeftForeArm", "LeftHand", "LeftUpLeg", "LeftLeg", "LeftFoot"]:
		if not bones.has(need):
			return false
	var key := _rig_key(sk, bones) + ("|armor" if armor else "")
	if not _cache.has(key):
		var mesh := _fit(sk, bones, armor)
		if mesh == null:
			mesh = _build(sk, bones)
		_cache[key] = {"mesh": mesh, "skin": sk.create_skin_from_rest_transforms()}
	_hide_body(root, sk)
	var mi := MeshInstance3D.new()
	mi.name = "Bones"
	mi.mesh = _cache[key]["mesh"]
	mi.skin = _cache[key]["skin"]
	sk.add_child(mi)
	mi.skeleton = mi.get_path_to(sk)
	mi.set_surface_override_material(0, _bone_mat(tint))
	mi.set_surface_override_material(1, _eye_mat(eye))
	if mi.mesh.get_surface_count() > 2:
		mi.set_surface_override_material(2, _iron_mat())
	root.set_meta("bones_dressed", true)
	return true


# ---------------- skeletons with a body of their own ----------------
## What the plain dead still wear, so a room of them isn't one skeleton many times over.
const KITS := [["Cloth", "Scrap"], ["Cloth", "Cowl"], ["Cloth"], ["Cloth", "Cowl", "Scrap"]]
static var _bodies := {}     # file -> {mesh name: {"mesh": Mesh, "binds": bone names, "kinds": material names}}
static var _painted := {}


## Puts on a body sculpted for this very rig (art-src/bones/build_skeleton.py on the joints of
## skeleton_rig.scn). Its joints lie where the rig's do, so only the size differs, and the meshes keep the
## far versions Godot made on import.
static func _dress_own(root: Node3D, file: String, eye: Color, tint: Color, wear: Array) -> bool:
	var sks := root.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty() or not ResourceLoader.exists(file):
		return false
	var sk: Skeleton3D = sks[0]
	if not _bodies.has(file):
		_bodies[file] = _read_body(file)
	var body: Dictionary = _bodies[file]
	var bones := _bone_map(sk)
	if not body.has("Bones") or not bones.has("Head"):
		return false
	var size := Basis.IDENTITY.scaled(Vector3.ONE * sk.get_bone_global_rest(bones["Head"]).origin.y / float(body["head_y"]))
	for part in ["Bones"] + wear:
		var pd: Dictionary = body[part]
		if not pd.has("skin"):
			var skin := Skin.new()
			for n in pd["binds"]:
				var b: int = bones[n]
				skin.add_bind(b, sk.get_bone_global_rest(b).affine_inverse() * Transform3D(size, Vector3.ZERO))
			pd["skin"] = skin
		var mi := MeshInstance3D.new()
		mi.name = part
		mi.mesh = pd["mesh"]
		mi.skin = pd["skin"]
		mi.set_meta("no_char_style", true)
		sk.add_child(mi)
		mi.skeleton = mi.get_path_to(sk)
		for i in pd["kinds"].size():
			var kind: String = pd["kinds"][i]
			mi.set_surface_override_material(i, _eye_mat(eye) if kind == "eye" else _paint(kind, tint if kind == "bone" else Color(1, 1, 1)))
	var glare := SkullGlare.new()
	glare.name = "SkullGlare"
	glare.head = bones["Head"]
	glare.neck = bones["Neck"]
	glare.spine = bones["Spine"]
	var aps := root.find_children("*", "AnimationPlayer", true, false)
	glare.ap = aps[0] if not aps.is_empty() else null
	sk.add_child(glare)
	root.set_meta("bones_dressed", true)
	return true


static func _read_body(file: String) -> Dictionary:
	var out := {}
	var sc := (load(file) as PackedScene).instantiate()
	for mi0 in sc.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = mi0
		var sk := mi.get_node(mi.skeleton) as Skeleton3D
		out["head_y"] = sk.get_bone_global_rest(sk.find_bone("Head")).origin.y
		var binds := []
		for i in mi.skin.get_bind_count():
			var n := String(mi.skin.get_bind_name(i))
			binds.append(n if n != "" else sk.get_bone_name(mi.skin.get_bind_bone(i)))
		var kinds := []
		for i in mi.mesh.get_surface_count():
			kinds.append(mi.mesh.surface_get_material(i).resource_name.to_lower())
		out[String(mi.name)] = {"mesh": mi.mesh, "binds": binds, "kinds": kinds}
	sc.free()
	return out


## The colour is painted into the vertices, light and shade with it, so the surface itself stays dull.
static func _paint(kind: String, tint: Color) -> StandardMaterial3D:
	var key := kind + tint.to_html()
	if not _painted.has(key):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.albedo_color = tint
		m.roughness = 0.55 if kind in ["iron", "scrap"] else 0.9
		m.metallic = 0.25 if kind in ["iron", "scrap"] else 0.0
		m.metallic_specular = 0.45 if kind in ["iron", "scrap"] else 0.2
		_painted[key] = m
	return _painted[key]


## Hides the skinned body; weapons, shields and helmets on bone attachments stay.
static func _hide_body(root: Node3D, sk: Skeleton3D) -> void:
	for m0 in root.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = m0
		if m.skin != null or m.get_parent() == sk:
			m.visible = false


## Tells rigs apart, so each fitted mesh is built once per rig.
static func _rig_key(sk: Skeleton3D, bones: Dictionary) -> String:
	var key := str(sk.get_bone_count())
	if bones.has("Head"):
		key += "|" + str(sk.get_bone_global_rest(bones["Head"]).origin.snapped(Vector3(0.01, 0.01, 0.01)))
	if bones.has("RightHandMiddle1"):   # hands can be shortened per kind (art.json hand_scale)
		key += "|" + str(sk.get_bone_rest(bones["RightHandMiddle1"]).origin.snapped(Vector3(0.01, 0.01, 0.01)))
	return key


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


static var _iron: StandardMaterial3D


## Worn iron for the helm and breastplate; rust is painted into the vertex colours.
static func _iron_mat() -> StandardMaterial3D:
	if _iron == null:
		_iron = StandardMaterial3D.new()
		_iron.vertex_color_use_as_albedo = true
		_iron.albedo_color = Color(0.8, 0.78, 0.76)
		_iron.metallic = 0.3
		_iron.roughness = 0.62
		_iron.rim_enabled = true
		_iron.rim = 0.2
	return _iron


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


# ---------------- the sculpted bones ----------------
## Reads BONES_GLB once: every vertex in its rig's rest space, the bone it rides on, and the
## rig's joints. Empty when the file is missing.
static func _load_ref() -> Dictionary:
	if not _ref.is_empty():
		return _ref
	_ref = {"ok": false}
	if not ResourceLoader.exists(BONES_GLB):
		return _ref
	var ps := load(BONES_GLB) as PackedScene
	if ps == null:
		return _ref
	var sc := ps.instantiate()
	var mis := sc.find_children("*", "MeshInstance3D", true, false)
	var r := {} if mis.is_empty() else _read_mesh(mis[0])
	sc.free()
	if not r.is_empty():
		_ref = {"ok": true, "joints": r["joints"], "surfs": r["surfs"]}
	return _ref


## A skinned mesh from a Blender file as plain data: its rig's joints, and per surface the kind
## (from the material name), vertices in rest space, and up to four bones with weights per vertex.
static func _read_mesh(mi: MeshInstance3D) -> Dictionary:
	var sk := mi.get_node_or_null(mi.skeleton) as Skeleton3D
	if mi.skin == null or mi.mesh == null or sk == null:
		return {}
	var skin: Skin = mi.skin
	var bones := _bone_map(sk)
	var joints := {}
	for n in bones:
		joints[n] = sk.get_bone_global_rest(bones[n]).origin
	var by_index := {}
	for n in bones:
		by_index[bones[n]] = n
	# bind index -> (short bone name, rest transform of the vertices bound to it)
	var bind_name: Array = []
	var bind_xf: Array = []
	for i in skin.get_bind_count():
		var b := skin.get_bind_bone(i)
		if b < 0:
			b = sk.find_bone(skin.get_bind_name(i))
		bind_name.append(by_index.get(b, ""))
		bind_xf.append(sk.get_bone_global_rest(maxi(b, 0)) * skin.get_bind_pose(i))
	var surfs: Array = []
	for si in mi.mesh.get_surface_count():
		var a: Array = mi.mesh.surface_get_arrays(si)
		var m := mi.mesh.surface_get_material(si)
		var mname := String(m.resource_name).to_lower() if m != null else ""
		var kind := "bone"
		for w in ["eye", "iron", "skin", "cloth", "gold"]:
			if mname.contains(w):
				kind = w
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var cs: PackedColorArray = a[Mesh.ARRAY_COLOR] if a[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var bs = a[Mesh.ARRAY_BONES]
		var ws = a[Mesh.ARRAY_WEIGHTS]
		var per: int = bs.size() / maxi(vs.size(), 1)
		var pos := PackedVector3Array()
		var nrm := PackedVector3Array()
		var who := PackedStringArray()   # four per vertex, "" where unused
		var wgt := PackedFloat32Array()
		for v in vs.size():
			var bi := 0
			var best := -1.0
			var sum := 0.0
			for j in 4:
				var w := float(ws[v * per + j]) if j < per else 0.0
				who.append(bind_name[int(bs[v * per + j])] if w > 0.0 else "")
				wgt.append(w)
				sum += w
				if w > best:
					best = w
					bi = int(bs[v * per + j])
			for j in 4:
				wgt[v * 4 + j] /= maxf(sum, 0.0001)
			var xf: Transform3D = bind_xf[bi]
			pos.append(xf * vs[v])
			nrm.append((xf.basis * ns[v]).normalized())
		surfs.append({"kind": kind, "pos": pos, "nrm": nrm, "col": cs, "who": who, "wgt": wgt, "idx": a[Mesh.ARRAY_INDEX]})
	return {"joints": joints, "surfs": surfs}


## Where a bone's length runs to: the joint it hands on to, in Mixamo names.
const _NEXT := {"Neck": "Head", "LeftShoulder": "LeftArm", "RightShoulder": "RightArm",
	"LeftArm": "LeftForeArm", "RightArm": "RightForeArm", "LeftForeArm": "LeftHand", "RightForeArm": "RightHand",
	"LeftUpLeg": "LeftLeg", "RightUpLeg": "RightLeg", "LeftLeg": "LeftFoot", "RightLeg": "RightFoot",
	"LeftFoot": "LeftToeBase", "RightFoot": "RightToeBase", "Head": "HeadTop_End"}
## Bones that keep their own length (only turned and sized with the body), by the joint they face.
const _FACE := {"Head": "HeadTop_End", "LeftHand": "LeftHandMiddle1", "RightHand": "RightHandMiddle1",
	"LeftToeBase": "LeftToe_End", "RightToeBase": "RightToe_End"}
const _TORSO := ["Hips", "Spine", "Spine1", "Spine2"]


## The sculpted bones moved onto this rig: each piece follows its bone from the sculpt's joints to
## this body's joints, turned to the new bone direction, stretched along long bones, and sized with
## the body. The rib cage and pelvis move as one, between the hips and the neck. armor keeps the
## helm and breastplate. Surfaces come out bone, eye glow, then iron. Null without the file.
static func _fit(sk: Skeleton3D, bones: Dictionary, armor: bool = false) -> ArrayMesh:
	var ref := _load_ref()
	if not bool(ref.get("ok", false)):
		return null
	var order: Array = []
	for want in ["bone", "eye", "iron"]:
		if want == "iron" and not armor:
			continue
		for sf in ref["surfs"]:
			if sf["kind"] == want:
				order.append(sf)
	return _fit_surfaces(sk, bones, ref["joints"], order)


## Surfaces from _read_mesh moved from their own rig's joints (rj) onto this rig. A vertex shared by
## several bones lands between where each of them would put it.
static func _fit_surfaces(sk: Skeleton3D, bones: Dictionary, rj: Dictionary, order: Array) -> ArrayMesh:
	var tj := {}
	for n in bones:
		tj[n] = sk.get_bone_global_rest(bones[n]).origin
	for need in ["Hips", "Head", "Neck"]:
		if not rj.has(need) or not tj.has(need):
			return null
	var s: float = (tj["Head"] - tj["Hips"]).length() / maxf((rj["Head"] - rj["Hips"]).length(), 0.001)
	var maps := {}   # bone -> [ref origin, target origin, turn, unit axis, stretch along it]
	var _frame := func(n: String, a: String, b: String, stretch: bool, lo: float = 0.6) -> void:
		if not (rj.has(a) and rj.has(b) and tj.has(a) and tj.has(b)):
			return
		var dr: Vector3 = rj[b] - rj[a]
		var dt: Vector3 = tj[b] - tj[a]
		if dr.length() < 0.0001 or dt.length() < 0.0001:
			return
		var q := Quaternion(dr.normalized(), dt.normalized())
		var k := s
		if stretch:
			k = clampf(dt.length() / dr.length(), s * lo, s * 1.8)
		maps[n] = [rj[a], tj[a], q, dr.normalized(), k]
	for n in rj:
		if not tj.has(n):
			continue
		if _TORSO.has(n):
			_frame.call(n, "Hips", "Neck", true)
		elif _FACE.has(n):
			# hands stretch toward the knuckles, so a rig with short hands gets a short palm
			_frame.call(n, n, _FACE[n] if rj.has(_FACE[n]) else n, n.ends_with("Hand"), 0.3)
		elif _NEXT.has(n):
			_frame.call(n, n, _NEXT[n], true)
		else:
			# finger joints: stretch toward the next joint of the same finger
			var nx: String = ""
			if n.right(1).is_valid_int():
				nx = n.left(n.length() - 1) + str(int(n.right(1)) + 1)
			_frame.call(n, n, nx, true, 0.3)
		if not maps.has(n):
			maps[n] = [rj[n], tj[n], Quaternion.IDENTITY, Vector3.UP, s]
	var mesh := ArrayMesh.new()
	for sf in order:
		var pos: PackedVector3Array = sf["pos"]
		var nrm: PackedVector3Array = sf["nrm"]
		var who: PackedStringArray = sf["who"]
		var wgt: PackedFloat32Array = sf["wgt"]
		var cs: PackedColorArray = sf["col"]
		var vo := PackedVector3Array()
		var no := PackedVector3Array()
		var bo := PackedInt32Array()
		var wo := PackedFloat32Array()
		vo.resize(pos.size())
		no.resize(pos.size())
		bo.resize(pos.size() * 4)
		wo.resize(pos.size() * 4)
		for v in pos.size():
			var at := Vector3.ZERO
			var up := Vector3.ZERO
			for j in 4:
				var w := wgt[v * 4 + j]
				if w <= 0.0:
					continue
				var n: String = who[v * 4 + j]
				if not maps.has(n) or not bones.has(n):
					n = "Hips"
				var m: Array = maps[n]
				var off: Vector3 = pos[v] - m[0]
				var ax: Vector3 = m[3]
				var along := off.dot(ax)
				var local: Vector3 = ax * along * float(m[4]) + (off - ax * along) * s
				at += (m[1] + (m[2] as Quaternion) * local) * w
				up += ((m[2] as Quaternion) * nrm[v]) * w
				bo[v * 4 + j] = int(bones[n])
				wo[v * 4 + j] = w
			vo[v] = at
			no[v] = up.normalized()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = vo
		arr[Mesh.ARRAY_NORMAL] = no
		if cs.size() == pos.size():
			arr[Mesh.ARRAY_COLOR] = cs
		arr[Mesh.ARRAY_BONES] = bo
		arr[Mesh.ARRAY_WEIGHTS] = wo
		arr[Mesh.ARRAY_INDEX] = sf["idx"]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh
