## Dresses a rigged body as one of the crypt's dead: hides the body that came with the rig and puts
## on parts from assets/undead/barrow_dead.glb (withered bodies, rags, wraps, robes, a crown ...),
## built by art-src/dead/build_dead.py on the same rig as the skeletons' bones.
## Which parts and colours a creature wears is its "dead" entry in data/enemies.json:
##   wear   part names: body_gaunt, body_bulk, rags, rags_bulk, wraps, shackles, gown, robe, hood, hair, mantle, crown, apron
##   bones  true: the sculpted skeleton underneath instead of a withered body ("armor" adds its iron)
##   skin, cloth, eyes, bone   colours; skin, cloth and bone multiply the painted ones
extends RefCounted

const PARTS_GLB := "res://assets/undead/barrow_dead.glb"
const SkeletonModel = preload("res://scripts/skeleton_model.gd")

static var _parts := {}      # part name -> surfaces in SkeletonModel's reference form
static var _joints := {}
static var _loaded := false
static var _cache := {}      # rig signature + parts -> {"mesh", "skin", "mats"}
static var _mats := {}


## Returns false, leaving the body as it was, when the file or a usable rig is missing.
static func dress(root: Node3D, spec: Dictionary) -> bool:
	if root.has_meta("dead_dressed"):
		return true
	_load()
	var sks := root.find_children("*", "Skeleton3D", true, false)
	if _parts.is_empty() or sks.is_empty():
		return false
	var sk: Skeleton3D = sks[0]
	var bones := SkeletonModel._bone_map(sk)
	var wear: Array = spec.get("wear", [])
	var key := SkeletonModel._rig_key(sk, bones) + "|" + ",".join(PackedStringArray(wear))
	if not _cache.has(key):
		var surfs: Array = []
		for part in wear:
			if _parts.has(str(part)):
				surfs.append_array(_parts[str(part)])
			else:
				push_warning("[dead] no part called " + str(part))
		var mats: Array = []
		for sf in surfs:
			mats.append(sf["kind"])
		var mesh = SkeletonModel._fit_surfaces(sk, bones, _joints, surfs)
		if mesh == null:
			return false
		_cache[key] = {"mesh": mesh, "skin": sk.create_skin_from_rest_transforms(), "mats": mats}
	var eye := Color(str(spec.get("eyes", "#ffb060")))
	if bool(spec.get("bones", false)):
		if not SkeletonModel.dress(root, eye, Color(str(spec.get("bone", "#ffffff"))), bool(spec.get("armor", false))):
			return false
	else:
		SkeletonModel._hide_body(root, sk)
	var c: Dictionary = _cache[key]
	var mi := MeshInstance3D.new()
	mi.name = "Dead"
	mi.mesh = c["mesh"]
	mi.skin = c["skin"]
	sk.add_child(mi)
	mi.skeleton = mi.get_path_to(sk)
	for i in c["mats"].size():
		mi.set_surface_override_material(i, _mat(str(c["mats"][i]), spec, eye))
	root.set_meta("dead_dressed", true)
	return true


static func _mat(kind: String, spec: Dictionary, eye: Color) -> Material:
	if kind == "eye":
		return SkeletonModel._eye_mat(eye)
	var tint := Color(str(spec.get(kind, "#ffffff")))
	var k := kind + tint.to_html()
	if not _mats.has(k):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.albedo_color = tint
		m.roughness = 0.85
		if kind == "cloth":
			m.cull_mode = BaseMaterial3D.CULL_DISABLED   # sheets are one layer thick
		elif kind == "iron" or kind == "gold":
			m.roughness = 0.5
			m.metallic = 0.35
		_mats[k] = m
	return _mats[k]


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if not ResourceLoader.exists(PARTS_GLB):
		return
	var sc := (load(PARTS_GLB) as PackedScene).instantiate()
	for mi in sc.find_children("*", "MeshInstance3D", true, false):
		var r := SkeletonModel._read_mesh(mi)
		if not r.is_empty():
			_parts[String(mi.name)] = r["surfs"]
			_joints = r["joints"]
	sc.free()
