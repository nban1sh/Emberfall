extends RefCounted
const DeadModel = preload("res://scripts/dead_model.gd")
const Rust = preload("res://scripts/rust.gd")
const BossModel = preload("res://scripts/boss_model.gd")
const LazySkin = preload("res://scripts/lazy_skin.gd")
## Procedural placeholder characters (humans, deer, birds).
## Each model is a Dictionary of named Node3D parts so code can animate it.
## These get replaced by rigged glTF models later; the part names stay the same.

var _mats := {}
var _meshes := {}
var art = null   # art_assets.gd, set by main; gives real rigged characters when present


const READY_S := 5.0     # after a blow or a spell, how long someone keeps their guard up

func mat(col: String, rough: float = 0.8) -> StandardMaterial3D:
	var k := col + str(rough)
	if _mats.has(k):
		return _mats[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col)
	m.roughness = rough
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	m.rim_enabled = true
	m.rim = 0.3
	m.rim_tint = 0.5
	if rough < 0.45:
		m.metallic = 0.55
		m.metallic_specular = 0.6
	_mats[k] = m
	return m


func sphere(r: float) -> SphereMesh:
	var k := "s%f" % r
	if not _meshes.has(k):
		var m := SphereMesh.new()
		m.radius = r
		m.height = r * 2.0
		m.radial_segments = 20
		m.rings = 12
		_meshes[k] = m
	return _meshes[k]


func capsule(r: float, h: float) -> CapsuleMesh:
	var k := "c%f_%f" % [r, h]
	if not _meshes.has(k):
		var m := CapsuleMesh.new()
		m.radius = r
		m.height = maxf(h, r * 2.0 + 0.01)
		m.radial_segments = 16
		m.rings = 6
		_meshes[k] = m
	return _meshes[k]


func cyl(rt: float, rb: float, h: float, seg: int = 12) -> CylinderMesh:
	var k := "y%f_%f_%f_%d" % [rt, rb, h, seg]
	if not _meshes.has(k):
		var m := CylinderMesh.new()
		m.top_radius = rt
		m.bottom_radius = rb
		m.height = h
		m.radial_segments = seg
		m.rings = 1
		_meshes[k] = m
	return _meshes[k]


func box(w: float, h: float, dd: float) -> BoxMesh:
	var k := "b%f_%f_%f" % [w, h, dd]
	if not _meshes.has(k):
		var m := BoxMesh.new()
		m.size = Vector3(w, h, dd)
		_meshes[k] = m
	return _meshes[k]


func part(parent: Node3D, mesh: Mesh, m: Material, pos: Vector3, scl: Vector3 = Vector3.ONE, rot: Vector3 = Vector3.ZERO, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func blob(parent: Node3D, r: float, m: Material, pos: Vector3, scl: Vector3 = Vector3.ONE, shadow: bool = true) -> MeshInstance3D:
	return part(parent, sphere(r), m, pos, scl, Vector3.ZERO, shadow)


## A limb that hangs down from a pivot (hip or shoulder) so it can swing.
func limb(parent: Node3D, r: float, h: float, m: Material, pos: Vector3) -> Node3D:
	var p := Node3D.new()
	p.position = pos
	parent.add_child(p)
	part(p, capsule(r, h), m, Vector3(0, -h / 2.0, 0))
	return p


func _o(o: Dictionary, key: String, def = null):
	return o[key] if o.has(key) else def


func torus(r_in: float, r_out: float) -> TorusMesh:
	var k := "t%f_%f" % [r_in, r_out]
	if not _meshes.has(k):
		var m := TorusMesh.new()
		m.inner_radius = r_in
		m.outer_radius = r_out
		m.rings = 24
		m.ring_segments = 8
		_meshes[k] = m
	return _meshes[k]


## A heroic, slightly stylized human: broad shoulders, big hands and boots, rounded armour.
func make_human(o: Dictionary) -> Dictionary:
	var proc := _make_human_proc(o)
	if art != null and art.has_characters():
		var r: Dictionary = art.make_character(o, proc)
		if not r.is_empty():
			art.style(r.get("root"), "character")
			LazySkin.watch(r.get("root"))
			return r
	return proc


func _make_human_proc(o: Dictionary) -> Dictionary:
	var shield_node: Node3D = null
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var sk := mat(_o(o, "skin", "#d5a074"), 0.7)
	var cl := mat(_o(o, "cloth", "#6a5a44"))
	var tr := mat(_o(o, "trim", "#3a2a1a"))
	var lg := mat(_o(o, "legs", "#3e3226"))
	var boot := mat("#4a3020", 0.75)
	var leather := mat("#5e3e26", 0.7)
	var gold := mat("#d4ad52", 0.35)
	var armored: bool = str(_o(o, "weapon", "")) in ["sword", "axe"] or _o(o, "helm", false)
	var plate := mat(_o(o, "plate", "#a7b0ba"), 0.32)
	var shoulder_m: Material = plate if armored else cl

	# legs: thigh, shin, knee and a chunky boot
	var legs: Array = []
	for sx in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(sx * 0.14, 0.88, 0)
		body.add_child(leg)
		part(leg, capsule(0.12, 0.5), lg, Vector3(0, -0.22, 0), Vector3(1.05, 1, 1))
		part(leg, capsule(0.095, 0.42), lg, Vector3(0, -0.56, 0.01))
		blob(leg, 0.085, plate if armored else lg, Vector3(0, -0.44, 0.07), Vector3(1, 1, 0.8))
		part(leg, cyl(0.12, 0.105, 0.34, 16), boot, Vector3(0, -0.7, 0.0))
		part(leg, torus(0.1, 0.15), leather, Vector3(0, -0.53, 0), Vector3(1, 1.6, 1))
		blob(leg, 0.12, boot, Vector3(0, -0.84, 0.08), Vector3(0.95, 0.55, 1.55))
		legs.append(leg)
	var leg_l: Node3D = legs[0]
	var leg_r: Node3D = legs[1]

	# hips, tunic skirt, waist and chest
	blob(body, 0.23, lg, Vector3(0, 0.93, 0), Vector3(1.2, 0.75, 0.9))
	part(body, cyl(0.26, 0.34, 0.36, 20), cl, Vector3(0, 0.8, 0), Vector3(1, 1, 0.78))
	part(body, torus(0.3, 0.36), tr, Vector3(0, 0.63, 0), Vector3(1, 0.6, 0.8))
	if _o(o, "robe", false):
		# a long robe that flares toward the ankles
		part(body, cyl(0.28, 0.43, 0.72, 22), cl, Vector3(0, 0.42, 0), Vector3(1, 1, 0.82))
		part(body, torus(0.4, 0.45), tr, Vector3(0, 0.07, 0), Vector3(1.04, 0.5, 0.84))
	blob(body, 0.25, cl, Vector3(0, 1.08, 0), Vector3(1.08, 1.0, 0.78))
	blob(body, 0.31, plate if armored else cl, Vector3(0, 1.33, 0.0), Vector3(1.15, 0.92, 0.72))
	part(body, cyl(0.29, 0.29, 0.1, 24), leather, Vector3(0, 0.96, 0), Vector3(1, 1, 0.8))
	blob(body, 0.055, gold, Vector3(0, 0.96, 0.24), Vector3(1.2, 1, 0.5))
	if _o(o, "tabard", false) or armored:
		var tab := mat(_o(o, "tabard_color", "#24427e"))
		part(body, cyl(0.15, 0.19, 0.8, 16), tab, Vector3(0, 0.86, 0.19), Vector3(1, 1, 0.14))
		part(body, cyl(0.15, 0.19, 0.8, 16), tab, Vector3(0, 0.86, -0.19), Vector3(1, 1, 0.14))
		blob(body, 0.055, gold, Vector3(0, 1.08, 0.215), Vector3(1, 1.2, 0.3))
	part(body, cyl(0.085, 0.11, 0.16, 12), sk, Vector3(0, 1.62, 0))

	# head
	var head := Node3D.new()
	head.position = Vector3(0, 1.6, 0)
	body.add_child(head)
	blob(head, 0.22, sk, Vector3(0, 0.24, 0), Vector3(1, 1.1, 1.02))
	blob(head, 0.16, sk, Vector3(0, 0.13, 0.02), Vector3(1.08, 0.85, 1))
	blob(head, 0.045, sk, Vector3(0, 0.2, 0.22), Vector3(0.9, 1.1, 1.1))
	var eye := mat("#1a140e")
	var white := mat("#f2ece0")
	for sx in [-1.0, 1.0]:
		blob(head, 0.038, white, Vector3(sx * 0.078, 0.255, 0.2), Vector3(1.1, 0.85, 0.6), false)
		blob(head, 0.022, eye, Vector3(sx * 0.078, 0.255, 0.222), Vector3(1, 1.1, 0.5), false)
		blob(head, 0.055, sk, Vector3(sx * 0.22, 0.23, 0), Vector3(0.5, 1, 0.8))
	var hair_col: String = _o(o, "hair", "#5a3a20")
	var hm2 := mat(hair_col)
	for sx in [-1.0, 1.0]:
		blob(head, 0.05, hm2, Vector3(sx * 0.08, 0.315, 0.205), Vector3(1.4, 0.3, 0.45), false)
	if _o(o, "helm", false):
		var hm := plate
		blob(head, 0.255, hm, Vector3(0, 0.3, -0.01), Vector3(1.02, 0.9, 1.05))
		part(head, torus(0.22, 0.27), hm, Vector3(0, 0.25, 0))
		part(head, box(0.045, 0.2, 0.05), hm, Vector3(0, 0.22, 0.25))
		part(head, box(0.04, 0.1, 0.3), mat("#b83a2a"), Vector3(0, 0.55, -0.02))
	elif _o(o, "hood", false):
		blob(head, 0.275, cl, Vector3(0, 0.28, -0.03), Vector3(1, 0.98, 1))
		blob(head, 0.2, cl, Vector3(0, 0.12, -0.14), Vector3(1.2, 1.1, 0.8))
	else:
		blob(head, 0.245, hm2, Vector3(0, 0.31, -0.02), Vector3(1.04, 0.78, 1.04))
		blob(head, 0.2, hm2, Vector3(0, 0.22, -0.1), Vector3(1.15, 1.05, 0.8))
		blob(head, 0.08, hm2, Vector3(0.1, 0.4, 0.14), Vector3(1.5, 0.6, 0.8))
		if _o(o, "long", false):
			blob(head, 0.18, hm2, Vector3(0, -0.02, -0.14), Vector3(1.15, 1.6, 0.6))
	if _o(o, "beard", false):
		blob(head, 0.16, hm2, Vector3(0, 0.06, 0.12), Vector3(1.05, 0.95, 0.75))

	# shoulders and arms: upper arm, forearm with bracer, big hand
	var arms: Array = []
	for sx in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(sx * 0.42, 1.47, 0)
		body.add_child(arm)
		part(arm, capsule(0.09, 0.38), cl, Vector3(0, -0.18, 0))
		blob(arm, 0.08, cl, Vector3(0, -0.38, 0))
		part(arm, capsule(0.08, 0.34), sk if not armored else cl, Vector3(0, -0.5, 0.0))
		part(arm, cyl(0.1, 0.088, 0.2, 14), leather if not armored else plate, Vector3(0, -0.56, 0))
		blob(arm, 0.1, sk, Vector3(0, -0.74, 0), Vector3(0.9, 1.1, 0.85))
		arms.append(arm)
		var pad := Node3D.new()
		pad.position = Vector3(sx * 0.42, 1.52, 0)
		body.add_child(pad)
		blob(pad, 0.18, shoulder_m, Vector3(sx * 0.03, 0.02, 0), Vector3(1.2, 0.85, 1.15))
		part(pad, torus(0.15, 0.2), tr if not armored else gold, Vector3(sx * 0.03, -0.06, 0), Vector3(1.1, 1.5, 1.05))
	var arm_l: Node3D = arms[0]
	var arm_r: Node3D = arms[1]

	var hand := Node3D.new()
	hand.position = Vector3(0, -0.74, 0.05)
	arm_r.add_child(hand)
	var wood := mat("#4a3121")
	var steel := mat("#d4dae0", 0.25)
	var wep: String = _o(o, "weapon", "")
	if wep in ["spear", "polearm"]:
		part(hand, cyl(0.025, 0.025, 2.4, 8), wood, Vector3(0, 0.5, 0))
		part(hand, cyl(0.0, 0.06, 0.32, 10), steel, Vector3(0, 1.86, 0))
	elif wep == "hammer":
		part(hand, cyl(0.03, 0.03, 0.7, 8), wood, Vector3(0, 0.2, 0.05), Vector3.ONE, Vector3(0.6, 0, 0))
		part(hand, cyl(0.1, 0.1, 0.32, 12), mat("#777777", 0.4), Vector3(0, 0.48, 0.25), Vector3.ONE, Vector3(0, 0, PI / 2.0))
	elif wep == "sword":
		part(hand, cyl(0.03, 0.03, 0.22, 8), leather, Vector3(0, 0, -0.04), Vector3.ONE, Vector3(PI / 2.0, 0, 0))
		blob(hand, 0.045, gold, Vector3(0, 0, -0.16))
		part(hand, capsule(0.035, 0.34), gold, Vector3(0, 0, 0.08), Vector3(1, 1, 0.8), Vector3(0, 0, PI / 2.0))
		part(hand, box(0.1, 0.022, 0.86), steel, Vector3(0, 0, 0.52))
		part(hand, cyl(0.0, 0.071, 0.16, 4), steel, Vector3(0, 0, 1.03), Vector3(1, 1, 0.31), Vector3(PI / 2.0, PI / 4.0, 0))
	elif wep == "axe":
		part(hand, cyl(0.032, 0.032, 0.8, 8), wood, Vector3(0, 0, 0.3), Vector3.ONE, Vector3(PI / 2.0, 0, 0))
		part(hand, cyl(0.2, 0.2, 0.04, 16), steel, Vector3(0, 0.15, 0.62), Vector3(1, 1, 0.75), Vector3(0, 0, PI / 2.0))
		part(hand, box(0.05, 0.12, 0.14), mat("#777777", 0.4), Vector3(0, 0.0, 0.62))
	elif wep == "staff":
		part(hand, cyl(0.03, 0.035, 1.9, 8), wood, Vector3(0, 0.45, 0.04))
		part(hand, torus(0.06, 0.1), gold, Vector3(0, 1.38, 0.04))
		var orb := mat("#ff9a3a", 0.2)
		orb.emission_enabled = true
		orb.emission = Color("#ff7a1a")
		orb.emission_energy_multiplier = 1.6
		blob(hand, 0.1, orb, Vector3(0, 1.48, 0.04), Vector3.ONE, false)
	elif wep == "mace":
		part(hand, cyl(0.028, 0.028, 0.62, 8), wood, Vector3(0, 0, 0.22), Vector3.ONE, Vector3(PI / 2.0, 0, 0))
		blob(hand, 0.13, mat("#b8b0a0", 0.35), Vector3(0, 0, 0.56))
		for k in 4:
			var an := TAU * k / 4.0
			blob(hand, 0.05, gold, Vector3(cos(an) * 0.12, sin(an) * 0.12, 0.56))
	elif wep == "dagger":
		for hnd in [hand, null]:
			var hn: Node3D = hnd
			if hn == null:
				hn = Node3D.new()
				hn.position = Vector3(0, -0.74, 0.05)
				arm_l.add_child(hn)
			part(hn, cyl(0.025, 0.025, 0.14, 8), leather, Vector3(0, 0, -0.02), Vector3.ONE, Vector3(PI / 2.0, 0, 0))
			part(hn, box(0.16, 0.025, 0.03), gold, Vector3(0, 0, 0.06))
			part(hn, box(0.06, 0.015, 0.4), steel, Vector3(0, 0, 0.27))
	elif wep == "bow":
		var bw := Node3D.new()
		bw.position = Vector3(0, -0.74, 0.08)
		bw.rotation.y = 0.6
		arm_l.add_child(bw)
		var bm := mat("#6a4a2a", 0.6)
		for k in 7:
			var an := -0.9 + 1.8 * k / 6.0
			var nx := an + 1.8 / 12.0
			var p0 := Vector3(0, sin(an) * 0.75, cos(an) * 0.38 - 0.1)
			var p1 := Vector3(0, sin(nx) * 0.75, cos(nx) * 0.38 - 0.1)
			if k < 6:
				var seg := part(bw, cyl(0.034, 0.034, p0.distance_to(p1) + 0.02, 6), bm, (p0 + p1) / 2.0)
				seg.basis = Basis(Quaternion(Vector3.UP, (p1 - p0).normalized()))
		part(bw, cyl(0.006, 0.006, 1.18, 4), mat("#e8e0d0"), Vector3(0, 0, 0.38 * cos(0.9) - 0.1))
		part(body, cyl(0.07, 0.06, 0.55, 10), leather, Vector3(0.18, 1.25, -0.26), Vector3.ONE, Vector3(0, 0, -0.35))
	if _o(o, "shield", false):
		var sh := Node3D.new()
		sh.position = Vector3(-0.12, -0.45, 0.05)
		sh.rotation = Vector3(0, 0, PI / 2.0)
		arm_l.add_child(sh)
		part(sh, sphere(0.36), mat(_o(o, "shield_color", "#24427e"), 0.6), Vector3.ZERO, Vector3(1.0, 0.13, 1.0))
		part(sh, torus(0.33, 0.39), gold, Vector3(0, 0, 0), Vector3(1, 1.2, 1))
		blob(sh, 0.09, gold, Vector3(0, 0.05, 0), Vector3(1, 0.6, 1))
		shield_node = sh
	if _o(o, "sword", false):
		part(body, cyl(0.04, 0.05, 0.9, 8), mat("#5a3d26"), Vector3(-0.3, 0.85, -0.18), Vector3.ONE, Vector3(0, 0, 0.3))
	if _o(o, "pack", false):
		blob(body, 0.22, mat("#6a4a2a"), Vector3(0, 1.2, -0.3), Vector3(1.05, 1.2, 0.6))
		part(body, cyl(0.09, 0.09, 0.5, 14), mat("#8a7050"), Vector3(0, 1.48, -0.3), Vector3.ONE, Vector3(0, 0, PI / 2.0))
		part(body, torus(0.02, 0.045), leather, Vector3(-0.18, 1.35, -0.05), Vector3(1, 6, 1), Vector3(0.3, 0, 0))
		part(body, torus(0.02, 0.045), leather, Vector3(0.18, 1.35, -0.05), Vector3(1, 6, 1), Vector3(0.3, 0, 0))

	var out := {"root": root, "body": body, "leg_l": leg_l, "leg_r": leg_r, "arm_l": arm_l, "arm_r": arm_r, "head": head, "hand": hand, "kind": "human"}
	if shield_node != null:
		out["shield"] = shield_node
	return out


func make_deer(o: Dictionary) -> Dictionary:
	if art != null:
		var ra: Dictionary = art.make_animal("stag" if _o(o, "stag", false) else "deer", o)
		if not ra.is_empty():
			art.style(ra.get("root"), "animal")
			LazySkin.watch(ra.get("root"))
			return ra
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var m := mat(_o(o, "color", "#9a6a42"))
	var dk := mat("#5a3a22")
	var lt := mat("#efe4cc")
	blob(body, 0.34, m, Vector3(0, 1.08, 0), Vector3(0.85, 0.9, 1.8))
	blob(body, 0.16, lt, Vector3(0, 1.12, -0.6), Vector3(1, 1, 0.6))
	blob(body, 0.2, lt, Vector3(0, 0.94, 0), Vector3(0.8, 0.5, 1.4))
	var neck := Node3D.new()
	neck.position = Vector3(0, 1.22, 0.48)
	body.add_child(neck)
	part(neck, cyl(0.1, 0.14, 0.62, 12), m, Vector3(0, 0.25, 0.05), Vector3.ONE, Vector3(0.4, 0, 0))
	var head := Node3D.new()
	head.position = Vector3(0, 0.6, 0.16)
	neck.add_child(head)
	blob(head, 0.15, m, Vector3(0, 0, 0.06), Vector3(0.9, 0.9, 1.5))
	blob(head, 0.06, mat("#1a1a1a"), Vector3(0, -0.03, 0.3))
	blob(head, 0.025, mat("#111111"), Vector3(-0.1, 0.05, 0.1), Vector3.ONE, false)
	blob(head, 0.025, mat("#111111"), Vector3(0.1, 0.05, 0.1), Vector3.ONE, false)
	for s in [-1.0, 1.0]:
		part(head, sphere(0.08), m, Vector3(s * 0.14, 0.13, -0.04), Vector3(0.4, 1, 0.7), Vector3(0, 0, s * -0.7))
		if _o(o, "stag", false):
			part(head, cyl(0.018, 0.03, 0.5, 8), lt, Vector3(s * 0.1, 0.36, 0), Vector3.ONE, Vector3(0, 0, s * -0.35))
			part(head, cyl(0.014, 0.02, 0.24, 8), lt, Vector3(s * 0.2, 0.48, 0.06), Vector3.ONE, Vector3(0.6, 0, 0))
			part(head, cyl(0.014, 0.02, 0.2, 8), lt, Vector3(s * 0.16, 0.56, -0.05), Vector3.ONE, Vector3(-0.6, 0, 0))
	var legs: Array = []
	for p in [Vector2(-1, 1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		legs.append(limb(body, 0.045, 0.86, dk, Vector3(p.x * 0.16, 0.88, p.y * 0.44)))
	root.scale = Vector3.ONE * float(_o(o, "scale", 1.0))
	return {"root": root, "body": body, "legs": legs, "head": neck, "kind": "deer"}


## Wolves and boars. Uses the deer's four-leg animation.
func make_beast(o: Dictionary) -> Dictionary:
	if str(_o(o, "model", "wolf")) == "skeleton":
		return make_skeleton(o)
	if art != null:
		var ak := str(_o(o, "art_kind", _o(o, "model", "wolf")))
		var bl: Dictionary = BossModel.look(o)
		if not bl.is_empty():
			o = o.duplicate()
			o["_boss"] = bl
		var ra: Dictionary = art.make_animal(ak, o)
		if not ra.is_empty():
			if not bl.is_empty():
				BossModel.dress(ra, bl, not art.smooth_parts or bool(o.get("echo", false)))
			art.style(ra.get("root"), "animal", art.animal_look(ak))
			LazySkin.watch(ra.get("root"))
			return ra
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var col: String = _o(o, "color", "#8b8f94")
	var m := mat(col)
	var dk := mat("#" + Color(col).darkened(0.4).to_html(false))
	var boar: bool = _o(o, "model", "wolf") == "boar"
	var ly := 0.5 if boar else 0.62
	if boar:
		blob(body, 0.36, m, Vector3(0, ly + 0.3, 0), Vector3(0.95, 0.9, 1.6))
		blob(body, 0.1, dk, Vector3(0, ly + 0.62, 0), Vector3(0.6, 0.8, 4.0))
	else:
		blob(body, 0.28, m, Vector3(0, ly + 0.28, -0.05), Vector3(0.85, 0.85, 1.9))
		blob(body, 0.27, m, Vector3(0, ly + 0.38, 0.3), Vector3(1.05, 1.1, 1.1))
		blob(body, 0.24, dk, Vector3(0, ly + 0.52, 0.42), Vector3(1.1, 0.9, 0.9))
		blob(body, 0.2, m, Vector3(0, ly + 0.25, -0.45), Vector3(0.95, 1, 1.1))
		blob(body, 0.16, mat("#" + Color(col).lightened(0.35).to_html(false)), Vector3(0, ly + 0.12, 0.25), Vector3(0.9, 0.6, 1.6))
	var head := Node3D.new()
	head.position = Vector3(0, ly + (0.36 if boar else 0.5), 0.55 if boar else 0.62)
	body.add_child(head)
	blob(head, 0.24 if boar else 0.19, m, Vector3.ZERO, Vector3(1, 0.95, 1.1))
	blob(head, 0.13 if boar else 0.1, dk, Vector3(0, -0.06, 0.25 if boar else 0.24), Vector3(1, 0.9, 1.6) if boar else Vector3(0.8, 0.7, 1.6))
	var eye := mat("#140c08")
	blob(head, 0.03, eye, Vector3(-0.1, 0.07, 0.13), Vector3.ONE, false)
	blob(head, 0.03, eye, Vector3(0.1, 0.07, 0.13), Vector3.ONE, false)
	for s in [-1.0, 1.0]:
		if boar:
			part(head, cyl(0.0, 0.03, 0.18, 6), mat("#f2ead2"), Vector3(s * 0.1, -0.06, 0.36), Vector3.ONE, Vector3(-1.0, 0, 0))
			blob(head, 0.07, m, Vector3(s * 0.15, 0.17, -0.03), Vector3(0.6, 1, 0.5))
		else:
			part(head, cyl(0.0, 0.07, 0.2, 8), m, Vector3(s * 0.1, 0.2, -0.04))
	if not boar:
		part(body, sphere(0.11), m, Vector3(0, ly + 0.26, -0.78), Vector3(1, 1, 3.2), Vector3(0.9, 0, 0))
		part(body, sphere(0.07), dk, Vector3(0, ly + 0.02, -0.96), Vector3(1, 1, 1.6), Vector3(0.9, 0, 0))
	var legs: Array = []
	for p in [Vector2(-1, 1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		legs.append(limb(body, 0.06, ly, dk, Vector3(p.x * (0.2 if boar else 0.15), ly, p.y * (0.36 if boar else 0.42))))
	root.scale = Vector3.ONE * float(_o(o, "scale", 1.0))
	return {"root": root, "body": body, "legs": legs, "head": head, "kind": "deer"}


## Short lunge or sword swing while attacking. k runs 1 -> 0 over the swing.
## Arms raised while casting a spell.
func _play(mdl: Dictionary, role: String, blend: float = 0.2, restart: bool = false) -> float:
	var ap: AnimationPlayer = mdl["anim"]
	var nm: String = art.anim_name(role, mdl)
	if nm == "" or not ap.has_animation(nm):
		return 0.0
	if mdl["cur"] != nm or restart:
		ap.play(nm, blend)
		if restart:
			ap.seek(0.0, true)
		mdl["cur"] = nm
	return ap.get_animation(nm).length


## Which attack clip to play: an ability's own (set as "next_attack" when it is used), else the
## set's attack, attack_2 and attack_3 in turn, so plain swings don't repeat one move.
func _attack_role(mdl: Dictionary) -> String:
	var want := str(mdl.get("next_attack", ""))
	mdl["next_attack"] = ""
	if want != "" and art.anim_name(want, mdl) != "":
		return want
	var opts: Array = ["attack"]
	for r in ["attack_2", "attack_3"]:
		if art.anim_name(r, mdl) != "":
			opts.append(r)
	var n := int(mdl.get("swing_n", 0))
	mdl["swing_n"] = n + 1
	return str(opts[n % opts.size()])


## Which walk or run a person's legs are in, how fast to play it and how long its strides are, from the
## ground really covered (mdl.ground: metres a second to the body's left and ahead, main.gd _place).
## False for bodies without human legs, which go by "amount" as before.
func _set_gait(mdl: Dictionary, moving: bool, dt: float) -> bool:
	var g = mdl.get("gait")
	if g == null or not is_instance_valid(g):
		return false
	var ap: AnimationPlayer = mdl["anim"]
	var root: Node3D = mdl["root"]
	var v: Vector2 = mdl.get("ground", Vector2.ZERO)
	var speed := v.length()
	var act := str(mdl["act"])
	var cam := root.get_viewport().get_camera_3d() if root.is_inside_tree() else null
	var near: bool = cam != null and cam.global_position.distance_squared_to(root.global_position) < g.FAR_M * g.FAR_M
	g.going = false
	if moving and speed > 0.2 and not bool(mdl.get("air", false)) and act != "dead":
		var back: bool = str(mdl.get("move", "fwd")) == "back" and art.anim_name("walk_back", mdl) != ""
		var walk: String = art.anim_name("walk_back" if back else "walk", mdl)
		var run: String = art.anim_name("run_back" if back else "run", mdl)
		var size: float = g.get_meta("size") * root.scale.x
		var wp: float = g.pace(walk) * size if ap.has_animation(walk) else 0.0
		var rp: float = g.pace(run) * size if ap.has_animation(run) else 0.0
		var fast: bool = rp > 0.0
		if wp > 0.0 and rp > 0.0:
			# Break into a run where the walk would need longer steps than the run needs shorter ones.
			fast = speed > sqrt(wp * rp) * (1.05 if g.clip == run else 1.2)
		var made := rp if fast else wp
		if made > 0.0:
			var how: Vector2 = g.stride_for(speed, made, near)
			var len0: float = ap.get_animation(run if fast else walk).length
			if mdl["cur"] == g.clip and ap.current_animation == g.clip and g.clip != "":
				g.phase = ap.current_animation_position / ap.get_animation(g.clip).length
			else:
				g.phase = fposmod(g.phase + dt * how.x / len0, 1.0)
			g.going = true
			g.clip = run if fast else walk
			g.back = back
			g.heading = atan2(v.x, v.y)
			g.stride = how.y
			mdl["gait_rate"] = how.x
	if not g.going and not moving:
		g.phase = 0.0
	var other: bool = float(mdl["act_t"]) > 0.0 and act in ["attack", "cast", "hit"]
	g.over = other
	g.tick(dt, root.rotation.y, not other and act in ["", "fidget"] and not bool(mdl.get("air", false)), near)
	var w = mdl.get("weight")
	if w != null and is_instance_valid(w):
		w.tick(dt, root.rotation.y, v if moving else Vector2.ZERO, not moving and act in ["", "fidget"], near and act != "dead")
		# on the run the legs go by their own clock, and a polearm's strokes have theirs (polearm_modifier.gd)
		# and so does a creature's swing that is made to meet its blow (wind_up)
		if act == "attack" and float(mdl["act_t"]) > 0.0 and not moving and mdl.get("polearm") == null and not mdl.has("lead") and ap.current_animation != "":
			# the swing's own timing: act_t follows where the clip has got to
			var at := ap.current_animation_position
			ap.speed_scale = w.swing_rate(ap.current_animation, at)
			mdl["act_t"] = maxf(0.0, ap.current_animation_length - at - 0.12) / 1.3
	return g.going


## The walk or run on its own, taken up at the step the legs had reached.
func _play_gait(mdl: Dictionary) -> void:
	var g = mdl["gait"]
	var ap: AnimationPlayer = mdl["anim"]
	if mdl["cur"] != g.clip:
		ap.play(g.clip, 0.15)
		ap.seek(g.phase * ap.get_animation(g.clip).length)
		mdl["cur"] = g.clip
	ap.speed_scale = mdl["gait_rate"]


## Puts a person's weapons away, or takes them out (scripts/sheathe.gd), with the moves to go with it. now is for
## a fight: they are in hand at once. A body only just made has them where they belong from the start.
func sheathe(mdl: Dictionary, want: bool, now: bool) -> void:
	var s = mdl.get("sheathe")
	if s == null or not is_instance_valid(s):
		return
	if not mdl.has("sheathe_seen"):
		mdl["sheathe_seen"] = true
		s.snap(want)
	else:
		s.put(want, now)
	if s.swapped:
		s.swapped = false
		mdl["roles"] = s.roles_away if s.away else s.roles_out
		mdl["still_t"] = 0.0
		if mdl["act"] == "fidget":
			mdl["act_t"] = 0.0


func _animate_rigged(mdl: Dictionary, moving: bool, amount: float, dt: float) -> void:
	var ap: AnimationPlayer = mdl["anim"]
	var on_foot := _set_gait(mdl, moving, dt)
	mdl["wary_t"] = READY_S if str(mdl["act"]) in ["attack", "cast", "hit"] else maxf(0.0, float(mdl.get("wary_t", 0.0)) - dt)
	if mdl.get("polearm") != null:
		mdl["polearm"].fighting = bool(mdl.get("fighting", false))
	# In the air (jumping or falling): the jump clip on the way up, then the falling loop.
	if bool(mdl.get("air", false)) and art.anim_name("fall", mdl) != "":
		mdl["air_t"] = float(mdl.get("air_t", 0.0)) + dt
		if mdl["act"] == "attack" and mdl["act_t"] > 0.0:
			mdl["act_t"] -= dt
			return
		mdl["act_t"] = 0.0
		mdl["act"] = "air"
		var rising := float(mdl.get("vy", 0.0)) > 0.8
		_play(mdl, "jump" if rising and art.anim_name("jump", mdl) != "" else "fall", 0.12)
		ap.speed_scale = 1.0
		return
	if float(mdl.get("air_t", 0.0)) > 0.0:
		var at := float(mdl["air_t"])
		mdl["air_t"] = 0.0
		# A long drop ends in a quick, deep landing; a normal hop lands straight into the walk or idle.
		if at > 1.1 and art.anim_name("land", mdl) != "":
			mdl["act"] = "land"
			ap.speed_scale = 1.8
			var ln := _play(mdl, "land", 0.06, true)
			mdl["act_t"] = minf(ln / 1.8, 0.8)
			return
	# Moving cuts short an idle fidget or a landing.
	if moving and (mdl["act"] == "fidget" or mdl["act"] == "land"):
		mdl["act_t"] = 0.0
	if mdl["act_t"] > 0.0:
		mdl["act_t"] -= dt
		return
	mdl["act"] = ""
	if on_foot:
		mdl["still_t"] = 0.0
		_play_gait(mdl)
		return
	var mv := str(mdl.get("move", "fwd"))
	var fast: bool = amount > 0.55
	if moving and mv == "back":
		# Backpedal: a real back-walk clip when there is one, else the walk played in reverse.
		if fast and art.anim_name("run_back", mdl) != "":
			_play(mdl, "run_back")
			ap.speed_scale = clampf(amount / 0.8, 0.7, 1.4)
		elif art.anim_name("walk_back", mdl) != "":
			_play(mdl, "walk_back")
			ap.speed_scale = clampf(amount / 0.4, 0.7, 1.4)
		else:
			_play(mdl, "walk")
			ap.speed_scale = -clampf(amount / 0.4, 0.7, 1.3)
	elif moving and (mv == "left" or mv == "right") and art.anim_name("strafe_" + mv, mdl) != "":
		if fast and art.anim_name("run_" + mv, mdl) != "":
			_play(mdl, "run_" + mv)
			ap.speed_scale = clampf(amount / 0.8, 0.7, 1.4)
		else:
			_play(mdl, "strafe_" + mv)
			ap.speed_scale = clampf(amount / (0.8 if fast else 0.4), 0.7, 1.6)
	elif moving:
		mdl["still_t"] = 0.0
		var run: bool = fast and art.anim_name("run", mdl) != ""
		if mdl.get("boss") != null and not (mdl["boss"].pace as Dictionary).is_empty():
			# A boss's feet keep up with the ground it really covers, whatever its size.
			var bm = mdl["boss"]
			run = bm.pace.has("run") and bm.speed > float(bm.pace["walk"]) * bm.size * 1.9
			_play(mdl, "run" if run else "walk", 0.3)
			ap.speed_scale = clampf(bm.speed / (float(bm.pace["run" if run else "walk"]) * bm.size), 0.5, 2.0)
			return
		_play(mdl, "run" if run else "walk")
		ap.speed_scale = clampf(amount / (0.8 if run else 0.4), 0.6, 1.5)
	else:
		# Standing still a while: now and then one of the set's other idles (idle_2, idle_3 ...)
		# plays once, then back to the plain idle.
		if (bool(mdl.get("fighting", false)) or (float(mdl["wary_t"]) > 0.0 and mdl.get("polearm") == null)) and art.anim_name("idle_ready", mdl) != "":
			mdl["still_t"] = 0.0
			_play(mdl, "idle_ready")
			ap.speed_scale = 1.0
			return
		mdl["still_t"] = float(mdl.get("still_t", 0.0)) + dt
		if float(mdl["still_t"]) > float(mdl.get("next_fidget", 9.0)):
			mdl["still_t"] = 0.0
			mdl["next_fidget"] = randf_range(8.0, 16.0)
			var alts: Array = []
			for r in ["idle_2", "idle_3", "idle_4", "idle_5"]:
				if art.anim_name(r, mdl) != "":
					alts.append(r)
			if not alts.is_empty():
				ap.speed_scale = 1.0
				var ln := _play(mdl, str(alts[randi() % alts.size()]), 0.3, true)
				mdl["act"] = "fidget"
				mdl["act_t"] = maxf(0.0, ln - 0.3)
				return
		# Someone at a job stands easy while they talk (main.gd _npc_attention).
		if bool(mdl.get("rest", false)) and art.anim_name("rest", mdl) != "":
			_play(mdl, "rest", 0.35)
		else:
			_play(mdl, "idle", 0.35 if mdl.has("rest") else 0.2)
		ap.speed_scale = 1.0


## Plays the death clip once and holds the last frame. False when the model has no death clip,
## so the caller tips it over instead.
func death_pose(mdl: Dictionary) -> bool:
	if mdl.get("kind", "") != "rigged":
		return false
	if art.anim_name("death", mdl) == "":
		# No death clip: stop on the current frame and let the caller roll it onto its side.
		var ap0: AnimationPlayer = mdl["anim"]
		if mdl["act"] != "dead":
			mdl["act"] = "dead"
			mdl["fall_t"] = 0.0
		# The legs keep moving for a moment and slow to a stop while the caller tips it over.
		var ft: float = float(mdl.get("fall_t", 1.0))
		ap0.speed_scale = maxf(0.0, 1.0 - ft / 0.4)
		if ft >= 0.4 and ap0.is_playing():
			ap0.pause()
		mdl["act_t"] = 1.0e9
		return false
	if mdl["act"] != "dead":
		mdl["act"] = "dead"
		var ap: AnimationPlayer = mdl["anim"]
		ap.speed_scale = 1.0
		_play(mdl, "death", 0.1, true)
	mdl["act_t"] = 1.0e9
	return true


## Back on its feet after a death clip, for example on respawn.
func revive(mdl: Dictionary) -> void:
	if mdl.get("kind", "") == "rigged" and mdl["act"] == "dead":
		mdl.erase("fall_t")
		(mdl["anim"] as AnimationPlayer).speed_scale = 1.0
		mdl["act"] = ""
		mdl["act_t"] = 0.0
		mdl["cur"] = ""


## True when the character set has its own sideways run clips (for example from Mixamo).
func has_strafe(mdl: Dictionary = {}) -> bool:
	return art != null and art.anim_name("strafe_left", mdl) != "" and art.anim_name("strafe_right", mdl) != ""


## What a fight script has a boss doing this frame: act = {"anim", "t", "hit", "len"} or {}, pose = a
## lasting stance or "". False when neither shows, so the caller goes on with the usual attack pose.
func act_pose(mdl: Dictionary, act, pose: String = "") -> bool:
	return art != null and BossModel.act_pose(self, mdl, act, pose)


## A short flinch when struck. Rigged models play a hit clip; others jolt back a little.
func hit_react(mdl: Dictionary) -> void:
	if mdl.is_empty():
		return
	if mdl.get("boss") != null:       # a boss rocks with the blow but goes on with what it's doing
		mdl["boss"].hit()
		return
	if mdl.get("kind", "") == "rigged":
		var w = mdl.get("weight")
		if w != null and is_instance_valid(w):
			w.strike(1.0, randf_range(-1.0, 1.0))
		if mdl["act"] != "" or art.anim_name("hit", mdl) == "":
			return
		mdl["act"] = "hit"
		(mdl["anim"] as AnimationPlayer).speed_scale = 1.4
		var ln := _play(mdl, "hit", 0.06, true)
		mdl["act_t"] = minf(ln / 1.4, 0.4) if ln > 0.0 else 0.0
		return
	var bd = mdl.get("body", null)
	if bd is Node3D:
		var t := (bd as Node3D).create_tween()
		t.tween_property(bd, "rotation:x", -0.18, 0.06)
		t.tween_property(bd, "rotation:x", 0.0, 0.18)


func cast_pose(mdl: Dictionary, k: float) -> void:
	if mdl["kind"] == "rigged":
		if mdl["act"] != "cast":
			mdl["act"] = "cast"
			(mdl["anim"] as AnimationPlayer).speed_scale = 1.0
			_play(mdl, "cast", 0.15, true)
		mdl["act_t"] = 0.12
		return
	if mdl["kind"] != "human":
		return
	var ar: Node3D = mdl["arm_r"]
	var al: Node3D = mdl["arm_l"]
	ar.rotation.x = -1.25 * k
	al.rotation.x = -1.0 * k


func attack_pose(mdl: Dictionary, k: float) -> void:
	if mdl["kind"] == "rigged":
		if k > 0.0 and mdl["act"] != "attack":
			mdl["act"] = "attack"
			(mdl["anim"] as AnimationPlayer).speed_scale = 1.3
			var ln := _play(mdl, _attack_role(mdl), 0.1, true)
			mdl["act_t"] = ln / 1.3 if ln > 0.0 else 0.0
			if mdl.has("lead") and ln > 0.0:      # the blow lands now, with no wind-up seen: straight to the strike
				var skip := maxf(0.0, float(mdl["lead"]) - 0.14)
				(mdl["anim"] as AnimationPlayer).seek(skip * 1.3, true)
				mdl["act_t"] -= skip
		return
	var a := sin(k * PI)
	if mdl["kind"] == "human":
		var ar: Node3D = mdl["arm_r"]
		ar.rotation.x = -1.9 * a
	else:
		var bd: Node3D = mdl["body"]
		bd.position.z = 0.3 * a


## Starts a creature's swing ahead of its blow, for models that say how long theirs takes to land (art.json
## "lead"). in_s: seconds until the blow. Only what is seen: the blow itself keeps its own time (combat.gd).
func wind_up(mdl: Dictionary, in_s: float) -> void:
	if not mdl.has("lead") or mdl["act"] == "dead" or in_s > float(mdl["lead"]) or in_s < 0.2:
		return
	# a quick fighter's last blow may still be easing out: that is cut short, but never the blow itself
	if mdl["act"] == "attack" and (mdl["anim"] as AnimationPlayer).current_animation_position / 1.3 < float(mdl["lead"]) + 0.25:
		return
	mdl["act"] = "attack"
	var ap: AnimationPlayer = mdl["anim"]
	ap.speed_scale = 1.3
	var skip := float(mdl["lead"]) - in_s
	var ln := _play(mdl, _attack_role(mdl), 0.25, true)
	ap.seek(skip * 1.3, true)
	mdl["act_t"] = maxf(0.0, ln / 1.3 - skip)


## A farm animal from art.json "animals" (cow, horse, dog, rooster, goat), or a plain box when the
## file is missing.
func make_farm_animal(kind: String, o: Dictionary) -> Dictionary:
	if art != null:
		var ra: Dictionary = art.make_animal(kind, o)
		if not ra.is_empty():
			art.style(ra.get("root"), "animal")
			LazySkin.watch(ra.get("root"))
			return ra
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	blob(body, 0.3, mat("#8a6a48"), Vector3(0, 0.5, 0), Vector3(1, 1, 1.6))
	return {"root": root, "body": body, "head": body, "kind": "prop"}


func make_bird() -> Dictionary:
	var root := Node3D.new()
	var m := mat("#3a3530")
	blob(root, 0.08, m, Vector3.ZERO, Vector3(1, 0.8, 2), false)
	var wl := part(root, box(0.5, 0.03, 0.16), m, Vector3(-0.25, 0, 0), Vector3.ONE, Vector3.ZERO, false)
	var wr := part(root, box(0.5, 0.03, 0.16), m, Vector3(0.25, 0, 0), Vector3.ONE, Vector3.ZERO, false)
	return {"root": root, "wl": wl, "wr": wr}


## Walk cycle and idle animation for a model built above.
func animate(mdl: Dictionary, phase: float, moving: bool, amount: float, dt: float) -> void:
	var k := minf(1.0, dt * 10.0)
	if mdl["kind"] == "rigged":
		_animate_rigged(mdl, moving, amount, dt)
		return
	if mdl["kind"] == "human":
		var sw := sin(phase) * 0.7 * amount if moving else 0.0
		var ll: Node3D = mdl["leg_l"]
		var lr: Node3D = mdl["leg_r"]
		var al: Node3D = mdl["arm_l"]
		var ar: Node3D = mdl["arm_r"]
		var bd: Node3D = mdl["body"]
		ll.rotation.x = lerpf(ll.rotation.x, sw, k)
		lr.rotation.x = lerpf(lr.rotation.x, -sw, k)
		al.rotation.x = lerpf(al.rotation.x, -sw * 0.8, k)
		ar.rotation.x = lerpf(ar.rotation.x, sw * 0.8, k)
		var bob := absf(sin(phase)) * 0.06 * amount if moving else sin(phase * 0.25) * 0.01
		bd.position.y = bob
	elif mdl["kind"] == "deer":
		var legs: Array = mdl["legs"]
		for i in legs.size():
			var leg: Node3D = legs[i]
			var off := 0.0 if (i == 0 or i == 3) else PI
			var target := sin(phase + off) * 0.6 * amount if moving else 0.0
			leg.rotation.x = lerpf(leg.rotation.x, target, k)


## A walking skeleton: bone limbs, rib cage, glowing eyes, rusted gear. Uses a real model from
## assets/monsters when one matches (see data/art.json "monsters").
func make_skeleton(o: Dictionary) -> Dictionary:
	var bl: Dictionary = BossModel.look(o)
	if not bl.is_empty() and art != null:
		o = o.duplicate()
		o["_boss"] = bl
		o.merge(bl.get("held", {}), true)   # the boss's own weapon
	var proc := _make_skeleton_proc(o)
	if art != null:
		var r: Dictionary = art.make_monster(str(_o(o, "art_kind", "skeleton")), o, proc)
		if not r.is_empty():
			LazySkin.watch(r.get("root"))
			if not bl.is_empty() and BossModel.dress(r, bl, not art.smooth_parts or bool(o.get("echo", false))):
				art.style(r.get("root"), "monster", art.monster_look(str(_o(o, "art_kind", "skeleton"))))
				return r
			if o.has("dead"):   # the crypt's dead: withered bodies and grave clothes on this rig
				DeadModel.dress(r["root"], o["dead"])
			art.style(r.get("root"), "monster", art.monster_look(str(_o(o, "art_kind", "skeleton"))))
			# The undead's blades have lain in the crypt for centuries: rust them.
			var rr: Node3D = r.get("root")
			if rr != null and rr.has_meta("weapon_node"):
				Rust.apply(rr.get_meta("weapon_node"))
			return r
	return proc


func _make_skeleton_proc(o: Dictionary) -> Dictionary:
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var bone := mat(_o(o, "color", "#d9d2bc"), 0.75)
	var dark := mat("#1c1814")
	var rust := mat("#6e5a44", 0.55)
	var iron := mat("#5c5a58", 0.4)
	var gold := mat("#d4ad52", 0.3)
	var em := StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.albedo_color = Color(_o(o, "eyes", "#8fe8ff"))
	var legs: Array = []
	for sx in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(sx * 0.12, 0.9, 0)
		body.add_child(leg)
		part(leg, capsule(0.045, 0.46), bone, Vector3(0, -0.22, 0))
		blob(leg, 0.06, bone, Vector3(0, -0.44, 0.01))
		part(leg, capsule(0.038, 0.42), bone, Vector3(0, -0.64, 0))
		blob(leg, 0.07, bone, Vector3(0, -0.86, 0.07), Vector3(0.8, 0.5, 1.7))
		legs.append(leg)
	blob(body, 0.15, bone, Vector3(0, 0.95, 0), Vector3(1.5, 0.6, 0.8))
	part(body, cyl(0.03, 0.035, 0.55, 8), bone, Vector3(0, 1.2, -0.06))
	for i in 5:
		var ry := 1.16 + i * 0.065
		var rw := 0.14 + 0.02 * sin(float(i) / 4.0 * PI) + 0.03
		part(body, torus(rw - 0.025, rw), bone, Vector3(0, ry, 0.0), Vector3(1.0, 1.0, 0.72))
	part(body, cyl(0.025, 0.025, 0.46, 6), bone, Vector3(0, 1.47, 0.02), Vector3.ONE, Vector3(0, 0, PI / 2.0))
	# a ragged loincloth and, for wardens, a tattered tabard
	part(body, cyl(0.17, 0.24, 0.32, 10), mat("#3a3226"), Vector3(0, 0.82, 0), Vector3(1, 1, 0.75))
	if _o(o, "helm", false) or _o(o, "crown", false):
		part(body, box(0.3, 0.55, 0.04), mat("#3a2e44" if _o(o, "crown", false) else "#4a3a26"), Vector3(0, 1.12, 0.17))
	if _o(o, "cloak", false):
		part(body, box(0.6, 1.15, 0.05), mat("#2e2438"), Vector3(0, 1.0, -0.2), Vector3.ONE, Vector3(0.12, 0, 0))
		blob(body, 0.13, iron, Vector3(-0.24, 1.5, 0), Vector3(1.2, 0.8, 1.1))
		blob(body, 0.13, iron, Vector3(0.24, 1.5, 0), Vector3(1.2, 0.8, 1.1))
	var head := Node3D.new()
	head.position = Vector3(0, 1.6, 0.02)
	body.add_child(head)
	part(head, cyl(0.025, 0.03, 0.12, 6), bone, Vector3(0, -0.06, 0))
	blob(head, 0.13, bone, Vector3(0, 0.1, 0), Vector3(0.92, 1.0, 1.08))
	blob(head, 0.08, bone, Vector3(0, -0.0, 0.06), Vector3(0.95, 0.6, 1.0))
	for sx in [-1.0, 1.0]:
		blob(head, 0.035, dark, Vector3(sx * 0.05, 0.1, 0.11), Vector3(1, 1, 0.6), false)
		blob(head, 0.016, em, Vector3(sx * 0.05, 0.1, 0.125), Vector3.ONE, false)
	blob(head, 0.018, dark, Vector3(0, 0.04, 0.13), Vector3(1, 1.3, 0.6), false)
	if _o(o, "helm", false):
		part(head, sphere(0.15), iron, Vector3(0, 0.15, -0.0), Vector3(1.0, 0.75, 1.1))
		part(head, box(0.04, 0.12, 0.05), iron, Vector3(0, 0.08, 0.15))
	if _o(o, "crown", false):
		part(head, torus(0.11, 0.135), gold, Vector3(0, 0.2, 0), Vector3(1, 1.6, 1.1))
		for i in 6:
			var a := float(i) / 6.0 * TAU
			part(head, cyl(0.0, 0.025, 0.1, 4), gold, Vector3(sin(a) * 0.12, 0.27, cos(a) * 0.13))
	var arms: Array = []
	for sx in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(sx * 0.24, 1.47, 0)
		body.add_child(arm)
		blob(arm, 0.05, bone, Vector3(0, 0, 0))
		part(arm, capsule(0.035, 0.36), bone, Vector3(0, -0.18, 0))
		part(arm, capsule(0.03, 0.34), bone, Vector3(0, -0.5, 0.02))
		blob(arm, 0.05, bone, Vector3(0, -0.7, 0.03), Vector3(0.8, 1.2, 0.6))
		arms.append(arm)
	var arm_l: Node3D = arms[0]
	var arm_r: Node3D = arms[1]
	var hand := Node3D.new()
	hand.position = Vector3(0, -0.72, 0.05)
	arm_r.add_child(hand)
	var wep := str(_o(o, "weapon", "sword"))
	if wep == "axe":
		part(hand, cyl(0.02, 0.02, 0.9, 6), mat("#3a2a1a"), Vector3(0, 0.3, 0))
		part(hand, box(0.04, 0.24, 0.26), rust, Vector3(0, 0.64, 0.11))
	elif wep == "greatsword":
		part(hand, cyl(0.025, 0.025, 0.25, 6), mat("#2a1e14"), Vector3(0, 0.0, 0))
		part(hand, box(0.36, 0.05, 0.06), gold, Vector3(0, 0.14, 0))
		part(hand, box(0.09, 1.25, 0.02), iron, Vector3(0, 0.78, 0))
	elif wep != "none":
		part(hand, cyl(0.02, 0.02, 0.2, 6), mat("#2a1e14"), Vector3(0, 0.0, 0))
		part(hand, box(0.2, 0.04, 0.05), rust, Vector3(0, 0.11, 0))
		part(hand, box(0.06, 0.75, 0.015), rust, Vector3(0, 0.5, 0))
	if _o(o, "shield", false):
		var sh := Node3D.new()
		sh.position = Vector3(-0.08, -0.45, 0.12)
		arm_l.add_child(sh)
		part(sh, cyl(0.3, 0.3, 0.05, 14), mat("#4a3a26"), Vector3.ZERO, Vector3.ONE, Vector3(PI / 2.0 - 0.2, 0, 0))
		blob(sh, 0.07, rust, Vector3(0, 0, 0.04), Vector3(1, 1, 0.5))
	root.scale = Vector3.ONE * float(_o(o, "scale", 1.0))
	return {"root": root, "body": body, "leg_l": legs[0], "leg_r": legs[1], "arm_l": arm_l, "arm_r": arm_r, "head": head, "hand": hand, "kind": "human"}
