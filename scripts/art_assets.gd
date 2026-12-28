extends RefCounted
## Real art loader. Looks in res://assets/ for the free packs listed in the README
## (Poly Haven textures, Quaternius nature, characters, outfits and animations).
## Anything that is missing or fails to load keeps the code-made art, so the game always runs.
## Settings live in data/art.json.

const ROOT := "res://assets/"
const BossModel = preload("res://scripts/boss_model.gd")
const ShieldFit = preload("res://scripts/shield_fit.gd")
const GoblinMoves = preload("res://scripts/goblin_moves.gd")
const PlateBones = preload("res://scripts/plate_bones.gd")

var cfg: Dictionary = {}
var report: Array = []
var textures: Dictionary = {}      # set name -> {albedo, normal, rough, arm}
var _scene_cache: Dictionary = {}
var _char_files: Array = []
var _outfit_files: Array = []
var _anims: Array = []             # Animation resources from the animation pack
var _anim_lib: AnimationLibrary = null
var _anim_names: Dictionary = {}   # role -> animation name in our library (the base set)
var _anim_by_name: Dictionary = {} # clip name -> Animation, from every pack
var _mod_mats := {}
var smooth_parts := true   # rounded body and armour pieces; off on the Low graphics preset
var _set_roles: Dictionary = {}    # set name -> {role: clip name}
var _anim_ready := false
var _lib_cache: Dictionary = {}
var _monster_files: Array = []
var _dungeon_files: Array = []
var char_style = null   # scripts/char_style.gd, the shared character look


## Gives a character, animal or monster the shared look (data/art.json "char_style").
## look: a creature's own settings on top (its "look" in art.json), so each pack can be toned to match.
func style(root: Node, kind: String, look: Dictionary = {}) -> void:
	if char_style != null and root != null:
		char_style.apply(root, kind, look)


## The "look" entry of an art.json animal.
func animal_look(kind: String) -> Dictionary:
	return cfg.get("animals", {}).get("kinds", {}).get(kind, {}).get("look", {})


## The "look" entry of an art.json monster.
func monster_look(kind: String) -> Dictionary:
	return cfg.get("monsters", {}).get("kinds", {}).get(kind, {}).get("look", {})


func load_all() -> void:
	var f := FileAccess.open("res://data/art.json", FileAccess.READ)
	if f:
		var parsed = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			cfg = parsed
	if ResourceLoader.exists("res://scripts/char_style.gd"):
		char_style = load("res://scripts/char_style.gd").new()
		char_style.setup(cfg)
	var tc: Dictionary = cfg.get("textures", {})
	for key in tc:
		var s := _texture_set(ROOT + str(tc[key]["folder"]))
		if not s.is_empty():
			textures[key] = s
	report.append("Textures: %d of %d (%s)" % [textures.size(), tc.size(), ", ".join(textures.keys())])
	var cc: Dictionary = cfg.get("characters", {})
	for p in _files(ROOT + str(cc.get("folder", "characters")), ["gltf", "glb", "fbx"]):
		var low: String = p.get_file().to_lower()
		# Mixamo and Polytope models are picked by name in art.json, never at random as a plain body
		# (a random pick once gave a quartermaster the Warrok monster).
		var skip: bool = p.contains("/mixamo/") or p.contains("/polytope/")
		for w in cc.get("skip_files", []):
			if low.contains(str(w)):
				skip = true
		if not skip:
			_char_files.append(p)
	_outfit_files = _files(ROOT + str(cc.get("outfit_folder", "outfits")), ["gltf", "glb"])
	_monster_files = _files(ROOT + str(cfg.get("monsters", {}).get("folder", "monsters")), ["gltf", "glb"])
	_dungeon_files = _files(ROOT + str(cfg.get("dungeon", {}).get("folder", "dungeon")), ["gltf", "glb", "obj", "tscn"])
	_load_anims()
	report.append("Characters: %d models, %d outfits, %d animations" % [_char_files.size(), _outfit_files.size(), _anims.size()])
	report.append("Crypt: %d monster models, %d dungeon props" % [_monster_files.size(), _dungeon_files.size()])


func has_tex(key: String) -> bool:
	return textures.has(key)


func tex_cfg(key: String) -> Dictionary:
	return cfg.get("textures", {}).get(key, {})


# ---------------- files ----------------
func _files(dir: String, exts: Array) -> Array:
	var out: Array = []
	var d := DirAccess.open(dir)
	if d == null:
		return out
	d.list_dir_begin()
	var n := d.get_next()
	while n != "":
		if not n.begins_with("."):
			var full := dir.path_join(n)
			if d.current_is_dir():
				out.append_array(_files(full, exts))
			else:
				var base := n.trim_suffix(".import").trim_suffix(".remap")
				var p := dir.path_join(base)
				if exts.has(base.get_extension().to_lower()) and not out.has(p):
					out.append(p)
		n = d.get_next()
	out.sort()
	return out


func _texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var t = load(path)
		if t is Texture2D:
			return t
	var img := Image.load_from_file(path)
	if img == null or img.is_empty():
		if path.get_extension().to_lower() == "exr":
			report.append("Can't read %s (Godot can't open this EXR's compression). Download that map as JPG or PNG instead." % path.get_file())
		return null
	# Float maps (EXR) would use about 64 MB of video memory each at 2K, so store them as 8-bit.
	if img.get_format() >= Image.FORMAT_RF and img.get_format() <= Image.FORMAT_RGBE9995:
		img.convert(Image.FORMAT_RGBA8)
	var cap := int(cfg.get("max_texture_size", 2048))
	if cap > 0 and max(img.get_width(), img.get_height()) > cap:
		var k := float(cap) / float(max(img.get_width(), img.get_height()))
		img.resize(int(img.get_width() * k), int(img.get_height() * k), Image.INTERPOLATE_LANCZOS)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _texture_set(dir: String) -> Dictionary:
	var files := _files(dir, ["jpg", "jpeg", "png", "webp", "exr"])
	if files.is_empty():
		return {}
	var out := {}
	for p in files:
		var low: String = p.get_file().to_lower()
		var slot := ""
		if low.contains("nor_gl") or low.contains("normal_gl") or low.contains("normalgl"):
			slot = "normal"
		elif (low.contains("nor_dx") or low.contains("normal_dx")):
			slot = "normal_dx"
		elif low.contains("normal") or low.contains("_nor"):
			slot = "normal"
		elif low.contains("rough"):
			slot = "rough"
		elif low.contains("_arm"):
			slot = "arm"
		elif low.contains("diff") or low.contains("albedo") or low.contains("color") or low.contains("_col") or low.contains("basecolor"):
			slot = "albedo"
		if slot != "" and not out.has(slot):
			out[slot] = p
	if not out.has("normal") and out.has("normal_dx"):
		out["normal"] = out["normal_dx"]
	if not out.has("albedo"):
		return {}
	var res := {}
	for k in ["albedo", "normal", "rough", "arm"]:
		if out.has(k):
			var t := _texture(out[k])
			if t != null:
				res[k] = t
	return res if res.has("albedo") else {}


## A tiling material for walls, rocks and the like. World-space triplanar, so any mesh works.
# World-space triplanar stone/rock/ground surface. A small custom shader instead of
# StandardMaterial3D's built-in world triplanar, which rendered solid black in
# Forward+ on newer Godot versions (fort walls, well, rocks, bridge).
const SURFACE_SHADER := """
shader_type spatial;
render_mode diffuse_burley;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform bool has_normal = false;
uniform float normal_depth = 1.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float tex_scale = 0.5;
uniform bool use_vc = false;
uniform bool has_rough = false;
uniform int rough_ch = 0;
uniform float rough_val = 0.9;
varying vec3 wpos;
varying vec3 wnrm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = mat3(MODEL_MATRIX) * NORMAL;
	wnrm = n / max(length(n), 1e-5);
}
vec4 tri(sampler2D t, vec3 w) {
	vec3 p = wpos * tex_scale;
	return texture(t, p.zy) * w.x + texture(t, p.xz) * w.y + texture(t, p.xy) * w.z;
}
void fragment() {
	vec3 w = abs(wnrm);
	w = w * w * w;
	w /= max(w.x + w.y + w.z, 1e-4);
	vec3 c = tri(albedo_tex, w).rgb * tint.rgb;
	if (use_vc) {
		c *= pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	}
	ALBEDO = clamp(c, vec3(0.0), vec3(1.0));
	float r = rough_val;
	if (has_rough) {
		vec4 rt = tri(rough_tex, w);
		r = rough_ch == 1 ? rt.g : rt.r;
	}
	ROUGHNESS = clamp(r, 0.05, 1.0);
	SPECULAR = 0.35;
	if (has_normal) {
		// Triplanar normal map, whiteout blend (OpenGL maps, Y up).
		vec3 p = wpos * tex_scale;
		vec3 n = wnrm;
		vec3 tx = texture(normal_tex, p.zy).xyz * 2.0 - 1.0;
		vec3 ty = texture(normal_tex, p.xz).xyz * 2.0 - 1.0;
		vec3 tz = texture(normal_tex, p.xy).xyz * 2.0 - 1.0;
		tx.xy *= normal_depth; ty.xy *= normal_depth; tz.xy *= normal_depth;
		vec3 wx = vec3(tx.xy + n.zy, abs(tx.z) * n.x).zyx;
		vec3 wy = vec3(ty.xy + n.xz, abs(ty.z) * n.y).xzy;
		vec3 wz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
		vec3 wn = wx * w.x + wy * w.y + wz * w.z;
		wn = dot(wn, wn) > 1e-10 ? normalize(wn) : n;   // a zero blend would normalize to NaN
		NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	}
}
"""
var _surface_shader: Shader = null


func surface_mat(key: String, tint: Color, use_vc: bool = false) -> Material:
	var s: Dictionary = textures.get(key, {})
	if s.is_empty():
		return null
	if _surface_shader == null:
		_surface_shader = Shader.new()
		_surface_shader.code = SURFACE_SHADER
	var m := ShaderMaterial.new()
	m.shader = _surface_shader
	m.set_shader_parameter("albedo_tex", s["albedo"])
	m.set_shader_parameter("tint", tint)
	if s.has("rough"):
		m.set_shader_parameter("rough_tex", s["rough"])
		m.set_shader_parameter("has_rough", true)
	elif s.has("arm"):
		m.set_shader_parameter("rough_tex", s["arm"])
		m.set_shader_parameter("has_rough", true)
		m.set_shader_parameter("rough_ch", 1)
	if s.has("normal"):
		m.set_shader_parameter("normal_tex", s["normal"])
		m.set_shader_parameter("has_normal", true)
		m.set_shader_parameter("normal_depth", float(tex_cfg(key).get("normal_depth", 1.0)))
	var size: float = maxf(float(tex_cfg(key).get("size_m", 2.0)), 0.1)
	m.set_shader_parameter("tex_scale", 1.0 / size)
	m.set_shader_parameter("use_vc", use_vc)
	return m


# ---------------- glTF scenes ----------------
func _scene(path: String) -> Node:
	var n := _scene_raw(path)
	if n != null:
		_fix_tangents(n)
	return n


var _no_nmap: Dictionary = {}   # material -> its copy without the normal map


## A normal map needs tangents. Meshes saved without them (the farm animals, some
## characters and monsters) shade with broken normals and can render solid black, or throw
## white glare under bloom, depending on the renderer and settings. Those surfaces keep
## their colour and roughness but drop the normal map.
func _fix_tangents(n: Node) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mi := n as MeshInstance3D
		var mesh := mi.mesh
		for i in mesh.get_surface_count():
			if mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_TANGENT:
				continue
			var mat: Material = mi.get_surface_override_material(i)
			if mat == null:
				mat = mesh.surface_get_material(i)
			if mat is BaseMaterial3D and (mat as BaseMaterial3D).normal_enabled:
				if not _no_nmap.has(mat):
					var copy := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					copy.normal_enabled = false
					copy.normal_texture = null
					_no_nmap[mat] = copy
				mi.set_surface_override_material(i, _no_nmap[mat])
	for c in n.get_children():
		_fix_tangents(c)


## The same material without its normal map when the mesh has a surface with no tangents, as
## _fix_tangents does for surface materials. A normal map there can light the model as NaN, which
## draws black on Low and as a white glowing blob where glow is on.
func _nmap_safe(mi: MeshInstance3D, mat: Material) -> Material:
	if not (mat is BaseMaterial3D and (mat as BaseMaterial3D).normal_enabled) or mi.mesh == null:
		return mat
	for i in mi.mesh.get_surface_count():
		if not (mi.mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_TANGENT):
			if not _no_nmap.has(mat):
				var copy := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
				copy.normal_enabled = false
				copy.normal_texture = null
				_no_nmap[mat] = copy
			return _no_nmap[mat]
	return mat


## Every model file used so far. Godot drops a file nothing holds, so without this each creature read its
## model again. The goblins also swap their material, which threw the model's own one away and made the
## graphics driver prepare it anew for each of the 104 goblins: most of the wait when the game started.
var _packed: Dictionary = {}


func _scene_raw(path: String) -> Node:
	if _packed.has(path):
		return (_packed[path] as PackedScene).instantiate()
	if ResourceLoader.exists(path):
		var ps = load(path)
		if ps is PackedScene:
			_packed[path] = ps
			return ps.instantiate()
	# Not imported by the editor yet: read the file directly.
	if path.get_extension().to_lower() == "fbx":
		if not ClassDB.class_exists("FBXDocument"):
			return null
		var fdoc = ClassDB.instantiate("FBXDocument")
		var fst = ClassDB.instantiate("FBXState")
		if fdoc.append_from_file(ProjectSettings.globalize_path(path), fst) != OK:
			return null
		return fdoc.generate_scene(fst)
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path(path), st) != OK:
		return null
	return doc.generate_scene(st)


func _xf_to(node: Node, top: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n := node
	while n != null and n != top:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


func _mesh_instances(n: Node, out: Array) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		out.append(n)
	for c in n.get_children():
		_mesh_instances(c, out)


## One static mesh from a glTF file, with its own materials. Returns {} on failure.
func static_mesh(path: String) -> Dictionary:
	if _scene_cache.has(path):
		return _scene_cache[path]
	var res := {}
	var sc: Node = null
	# "file.fbx#Name" takes the one mesh called Name from a pack that keeps many models in one file.
	if path.contains("#"):
		var whole := _scene(path.get_slice("#", 0))
		if whole != null:
			var want := path.get_slice("#", 1)
			var all: Array = []
			_mesh_instances(whole, all)
			for m0 in all:
				var mi1: MeshInstance3D = m0
				if String(mi1.name) == want:
					res = {"mesh": mi1.mesh}
			whole.free()
	elif path.get_extension().to_lower() == "obj":
		var om := _obj_mesh(path)
		if om != null:
			res = {"mesh": om}
	else:
		sc = _scene(path)
	if sc != null:
		var mis: Array = []
		_mesh_instances(sc, mis)
		if mis.size() == 1 and _xf_to(mis[0], sc).is_equal_approx(Transform3D.IDENTITY) and not _has_override(mis[0]):
			var mi0: MeshInstance3D = mis[0]
			res = {"mesh": mi0.mesh}
		elif mis.size() > 0:
			var am := ArrayMesh.new()
			for mi in mis:
				var m: MeshInstance3D = mi
				var xf := _xf_to(m, sc)
				for s in m.mesh.get_surface_count():
					var stl := SurfaceTool.new()
					stl.append_from(m.mesh, s, xf)
					stl.commit(am)
					am.surface_set_material(am.get_surface_count() - 1, m.get_active_material(s))
			res = {"mesh": am}
		sc.free()
	if not res.is_empty():
		if path.contains("/weapons/"):
			_unwash(res["mesh"])
		var mesh: Mesh = res["mesh"]
		var tris := 0
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
			var idx = arr[Mesh.ARRAY_INDEX]
			tris += (idx.size() if idx != null else arr[Mesh.ARRAY_VERTEX].size()) / 3
		res["tris"] = tris
		res["aabb"] = mesh.get_aabb()
	_scene_cache[path] = res
	return res


## A pack's painted model can come with one flat glow over all of it (the free RPG weapons shine pale mint),
## which washes its colours out to white, brightest in the dark. A glow with a map of its own is meant to be
## there, and so is one on a part with no painting (a crystal blade), but over a white part it needs its own
## colour under it to be seen as that colour.
static func _unwash(mesh: Mesh) -> void:
	for s in mesh.get_surface_count():
		var m := mesh.surface_get_material(s) as BaseMaterial3D
		if m == null or not m.emission_enabled or m.emission_texture != null or m.emission.get_luminance() < 0.02:
			continue
		if m.albedo_texture != null:
			m.emission_enabled = false
		elif not m.has_meta("unwashed"):
			m.set_meta("unwashed", true)
			m.albedo_color = Color.WHITE.lerp(m.emission, 0.8) * 0.75
			m.emission_energy_multiplier = minf(m.emission_energy_multiplier, 0.45)


## Copies a mesh with its materials changed: "swap_textures" maps a material name word to another
## colour map in the pack folder, and "tint" multiplies the colour ([r, g, b]).
func _restyle(mesh: Mesh, spec: Dictionary, dir: String) -> Mesh:
	var out: Mesh = mesh.duplicate()
	var swaps: Dictionary = spec.get("swap_textures", {})
	var tint: Array = spec.get("tint", [])
	for si in out.get_surface_count():
		var m = out.surface_get_material(si)
		if not (m is BaseMaterial3D):
			continue
		var nm: BaseMaterial3D = m.duplicate()
		var mname: String = str(nm.resource_name).to_lower()
		for w in swaps:
			if mname.contains(str(w).to_lower()):
				var hits := _files(dir, [str(swaps[w]).get_extension()])
				for h in hits:
					if h.get_file().to_lower() == str(swaps[w]).to_lower():
						var t := _texture(h)
						if t != null:
							nm.albedo_texture = t
		if tint.size() >= 3:
			nm.albedo_color = nm.albedo_color * Color(float(tint[0]), float(tint[1]), float(tint[2]))
		out.surface_set_material(si, nm)
	return out


## The nature kit marks its bark as cut-out like its leaves, though the bark picture has no holes.
## Cut-outs can't use the fast depth and shadow drawing, so bark becomes plain solid. It is also lightened
## here (nature > bark_light in art.json): the pictures are so dark that trunks in shade turned black.
func _solid_bark(mesh: Mesh) -> void:
	for si in mesh.get_surface_count():
		var m := mesh.surface_get_material(si)
		if m is BaseMaterial3D and str(m.resource_name).to_lower().begins_with("bark"):
			_keep_shader(m)
			(m as BaseMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			var k = cfg.get("nature", {}).get("bark_light", {}).get(str(m.resource_name))
			if k is Array:
				(m as BaseMaterial3D).albedo_color = Color(float(k[0]), float(k[1]), float(k[2]))


var _spares := {}   # material name -> a one-triangle mesh wearing an unchanged copy of it


## Godot throws a shader away when the last material using it changes, and builds it again for the next
## file that brings such a material. That held the start up for about half a second at every tree. An
## unchanged copy of the first one, never drawn, keeps the shader.
func _keep_shader(m: BaseMaterial3D) -> void:
	if _spares.has(m.resource_name):
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
	var spare := ArrayMesh.new()
	spare.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	spare.surface_set_material(0, m.duplicate())
	_spares[m.resource_name] = spare


## Lighter far versions for leaves: [metres from which it is used, share of the leaf cards kept].
## For a full-grown tree; bushes and flowers go over at down to half these distances.
const LEAF_FAR := [[25.0, 0.5], [50.0, 0.25], [90.0, 0.12], [150.0, 0.07]]   # past 100 m far_trees.gd takes over
## The importer's own far versions of trunks and flowers are used from this share of the distance it
## meant them for: it aims for no difference at all, even on a stem seen between other trees.
const SOONER := 0.35


## The importer can't thin out loose leaf cards, so every tree out to the horizon was drawn with all of
## its 1000 to 3000 leaf triangles, most of them smaller than a pixel. That was most of the graphics
## card's work outdoors. Far versions here keep some of the cards and make those bigger to match, so the
## crown covers as much as before.
func _leaf_lods(mesh: Mesh, tall: float) -> Mesh:
	var leafy := false
	for si in mesh.get_surface_count():
		leafy = leafy or _is_plant(mesh, si)
	if not leafy:
		return mesh
	var out := ArrayMesh.new()
	var reach := clampf(tall / 12.0, 0.5, 1.0)
	for si in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(si)
		var lods := {}
		if _is_leaves(mesh, si):
			lods = _thin_leaves(arr, reach)
		if lods.is_empty():
			var wide: int = 4 if (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() > 65536 else 2
			for l in RenderingServer.mesh_get_surface(mesh.get_rid(), si).get("lods", []):
				var raw: PackedByteArray = l["index_data"]
				var ix := PackedInt32Array()
				ix.resize(raw.size() / wide)
				for i in ix.size():
					ix[i] = raw.decode_u16(i * 2) if wide == 2 else raw.decode_u32(i * 4)
				lods[float(l["edge_length"]) * (1.0 if _name_of(mesh, si).begins_with("leaves") else SOONER)] = ix
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], lods, mesh.surface_get_format(si) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		out.surface_set_material(si, mesh.surface_get_material(si))
	out.resource_name = mesh.resource_name
	return out


func _name_of(mesh: Mesh, si: int) -> String:
	var m := mesh.surface_get_material(si)
	return str(m.resource_name).to_lower() if m is BaseMaterial3D else ""


func _is_plant(mesh: Mesh, si: int) -> bool:
	var nm := _name_of(mesh, si)
	return nm.begins_with("bark") or nm.begins_with("leaves") or nm.begins_with("flowers")


## Crowns made of many small cards. A pine's few big boughs are its whole shape, so they all stay.
func _is_leaves(mesh: Mesh, si: int) -> bool:
	return _is_plant(mesh, si) and not _name_of(mesh, si).begins_with("bark") and mesh.surface_get_array_index_len(si) >= 2100


## Adds bigger copies of some leaf cards to the arrays and returns {edge length: indices} using them.
func _thin_leaves(arr: Array, reach: float) -> Dictionary:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	# cards = triangles that share points
	var up := PackedInt32Array(range(v.size()))
	for t in range(0, idx.size(), 3):
		var a := _top(up, idx[t])
		up[_top(up, idx[t + 1])] = a
		up[_top(up, idx[t + 2])] = a
	var cards := {}
	for t in range(0, idx.size(), 3):
		var c := _top(up, idx[t])
		if not cards.has(c):
			cards[c] = PackedInt32Array()
		cards[c].append_array(PackedInt32Array([idx[t], idx[t + 1], idx[t + 2]]))
	var order: Array = cards.keys()
	if order.size() < 40:
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var k = order[i]
		order[i] = order[j]
		order[j] = k
	var lods := {}
	for far in LEAF_FAR:
		var grow := 1.0 / sqrt(float(far[1]))
		var ix := PackedInt32Array()
		var pick := PackedInt32Array()      # points copied, in order
		var base: int = v.size()
		var at := PackedVector3Array()
		for c in order.slice(0, int(order.size() * float(far[1]))):
			var new_of := {}
			var mid := Vector3.ZERO
			for q in cards[c]:
				if not new_of.has(q):
					new_of[q] = base + pick.size()
					pick.append(q)
					mid += v[q]
				ix.append(new_of[q])
			mid /= new_of.size()
			for q in new_of:
				at.append(mid + (v[q] - mid) * grow)
		v.append_array(at)
		for s in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
			if arr[s] == null:
				continue
			var per: int = arr[s].size() / base
			var data = arr[s]
			for q in pick:
				for n in per:
					data.append(data[q * per + n])
			arr[s] = data
		# Godot goes over to a version once its edge length would be under a pixel: about this at 1080p.
		lods[float(far[0]) * reach * 0.0008] = ix
	arr[Mesh.ARRAY_VERTEX] = v
	return lods


static func _top(up: PackedInt32Array, i: int) -> int:
	while up[i] != i:
		i = up[i]
	return i


func _has_override(mi: MeshInstance3D) -> bool:
	if mi.material_override != null:
		return true
	for s in mi.get_surface_override_material_count():
		if mi.get_surface_override_material(s) != null:
			return true
	return false


## Nature models grouped by our vegetation kinds: kind -> Array of static_mesh results.
func nature_sets() -> Dictionary:
	var nc: Dictionary = cfg.get("nature", {})
	var files := _files(ROOT + str(nc.get("folder", "nature")), ["gltf", "glb"])
	var out := {}
	if files.is_empty():
		report.append("Nature: none found")
		return out
	var kinds: Dictionary = nc.get("kinds", {})
	var maxn: int = int(nc.get("max_per_kind", 4))
	var small_cap: int = int(nc.get("max_triangles_small", 600))
	for kind in kinds:
		var spec: Dictionary = kinds[kind]
		var picked: Array = []
		for w in spec.get("words", []):
			for p in files:
				if picked.size() >= maxn:
					break
				var low: String = p.get_file().get_basename().to_lower()
				if not low.contains(str(w)) or picked.has(p):
					continue
				var bad := false
				for sk in spec.get("skip", []):
					if low.contains(str(sk)):
						bad = true
				if not bad:
					picked.append(p)
			if picked.size() >= maxn:
				break
		var meshes: Array = []
		for p in picked:
			var r := static_mesh(p)
			if r.is_empty():
				continue
			if kind in ["grass", "flower"] and int(r["tris"]) > small_cap:
				continue
			_solid_bark(r["mesh"])
			r = r.duplicate()
			r["mesh"] = _leaf_lods(r["mesh"], (r["aabb"] as AABB).size.y * float(spec.get("size", 1.0)))
			r["file"] = p.get_file()
			if spec.has("swap_textures") or spec.has("tint"):
				r["mesh"] = _restyle(r["mesh"], spec, ROOT + str(nc.get("folder", "nature")))
			meshes.append(r)
		if not meshes.is_empty():
			out[kind] = meshes
	var parts: Array = []
	for k in out:
		parts.append("%s %d" % [k, out[k].size()])
	report.append("Nature: " + (", ".join(parts) if not parts.is_empty() else "files found but none matched"))
	return out


# ---------------- characters ----------------
func has_characters() -> bool:
	return not _char_files.is_empty()


func _pick(files: Array, words: Array, seed_v: int) -> String:
	for w in words:
		var hits: Array = []
		for p in files:
			var low: String = p.get_file().to_lower()
			if low.contains(str(w)):
				# "female" contains "male": keep male picks off female files
				if str(w).contains("male") and not str(w).contains("female") and low.contains("female"):
					continue
				hits.append(p)
		if not hits.is_empty():
			return hits[seed_v % hits.size()]
	return files[seed_v % files.size()] if not files.is_empty() else ""


func _skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var s := _skeleton(c)
		if s != null:
			return s
	return null


func _players(n: Node, out: Array) -> void:
	if n is AnimationPlayer:
		out.append(n)
	for c in n.get_children():
		_players(c, out)


func _load_anims() -> void:
	var cc: Dictionary = cfg.get("characters", {})
	var files := _files(ROOT + str(cc.get("anim_folder", "animations")), ["gltf", "glb", "fbx"])
	# Prefer in-place animations when the pack ships both kinds.
	var inplace: Array = []
	# Skip root-motion copies (for example UAL1_Standard_RM.glb); the game moves the hero itself.
	var keep: Array = []
	for p in files:
		var base: String = p.get_file().get_basename().to_lower()
		if not (base.ends_with("_rm") or base.contains("rootmotion") or base.contains("root_motion")):
			keep.append(p)
	if not keep.is_empty():
		files = keep
	for p in files:
		var low: String = p.to_lower()
		if low.contains("inplace") or low.contains("in_place") or low.contains("in-place") or low.contains("noroot") or low.contains("no_root"):
			inplace.append(p)
	if not inplace.is_empty():
		files = inplace
	var seen := {}
	for p in files:
		var sc := _scene(p)
		if sc == null:
			continue
		var ps: Array = []
		_players(sc, ps)
		var rest := _rest_info(sc)
		for ap in ps:
			var player: AnimationPlayer = ap
			var lst := player.get_animation_list()
			for nm0 in lst:
				var nm := String(nm0)
				if nm == "RESET":
					continue
				# Mixamo (and many FBX exports) name every clip "mixamo.com" or "Take 001":
				# use the file name instead, for example "Strafe Left".
				var low := nm.to_lower()
				if low.contains("mixamo.com") or low.begins_with("take") or low == "default take" or low == "animation" or (lst.size() == 1 and p.get_extension().to_lower() == "fbx"):
					nm = p.get_file().get_basename()
				if seen.has(nm):
					continue
				seen[nm] = true
				var a: Animation = player.get_animation(nm0).duplicate(true)
				a.resource_name = nm
				if not rest.is_empty():
					a.set_meta("src_rest", rest)
				a.set_meta("mixamo", p.to_lower().contains("/mixamo/") or p.to_lower().contains("/extra/"))
				_anims.append(a)
				_anim_by_name[nm] = a
		sc.free()
	_make_held_clips()


## Clips that are one moment of another clip held still (data/art.json characters "held_clips": from, at and
## length in seconds): a time to fill for moves posed in code, such as the polearm strokes.
func _make_held_clips() -> void:
	var spec: Dictionary = cfg.get("characters", {}).get("held_clips", {})
	for nm in spec:
		if str(nm).begins_with("_") or not _anim_by_name.has(str(spec[nm].get("from", ""))):
			continue
		var src: Animation = _anim_by_name[str(spec[nm]["from"])]
		var at := clampf(float(spec[nm].get("at", 0.0)), 0.0, src.length)
		var a: Animation = src.duplicate(true)
		a.resource_name = str(nm)
		for t in a.get_track_count():
			var v = null
			match a.track_get_type(t):
				Animation.TYPE_ROTATION_3D: v = src.rotation_track_interpolate(t, at)
				Animation.TYPE_POSITION_3D: v = src.position_track_interpolate(t, at)
				Animation.TYPE_SCALE_3D: v = src.scale_track_interpolate(t, at)
			while v != null and a.track_get_key_count(t) > 0:
				a.track_remove_key(t, a.track_get_key_count(t) - 1)
			if v != null:
				a.track_insert_key(t, 0.0, v)
		a.length = float(spec[nm].get("length", 1.0))
		_anims.append(a)
		_anim_by_name[str(nm)] = a


## Rest pose of a Mixamo-style source skeleton, keyed by bone name, so its clips can be
## retargeted onto a character with a different skeleton. Empty for other skeletons.
func _rest_info(sc: Node) -> Dictionary:
	var sk := _skeleton(sc)
	if sk == null:
		return {}
	var out := {}
	for b in sk.get_bone_count():
		var g := sk.get_bone_global_rest(b)
		var par := sk.get_bone_parent(b)
		var pg := Quaternion.IDENTITY if par == -1 else sk.get_bone_global_rest(par).basis.get_rotation_quaternion()
		out[sk.get_bone_name(b)] = {"g": g.basis.get_rotation_quaternion(), "pg": pg, "y": g.origin.y}
	return out


func _strip_prefix(n: String) -> String:
	var re := RegEx.new()
	re.compile("^mixamorig[0-9]*[_:]")
	return re.sub(n, "")


const RIGIFY := {"Hips": "spine", "Spine": "spine.001", "Spine1": "spine.002", "Spine2": "spine.003", "Neck": "spine.004", "Head": "spine.006",
	"LeftShoulder": "shoulder.L", "LeftArm": "upper_arm.L", "LeftForeArm": "forearm.L", "LeftHand": "hand.L", "LeftUpLeg": "thigh.L", "LeftLeg": "shin.L", "LeftFoot": "foot.L", "LeftToeBase": "toe.L",
	"LeftHandIndex1": "finger.001.L", "LeftHandIndex2": "finger.002.L", "LeftHandThumb1": "thumb.L",
	"RightShoulder": "shoulder.R", "RightArm": "upper_arm.R", "RightForeArm": "forearm.R", "RightHand": "hand.R", "RightUpLeg": "thigh.R", "RightLeg": "shin.R", "RightFoot": "foot.R", "RightToeBase": "toe.R",
	"RightHandIndex1": "finger.001.R", "RightHandIndex2": "finger.002.R", "RightHandThumb1": "thumb.R"}
## The bone on this skeleton that a clip's bone drives, or "" when there is none.
## Handles Mixamo names (mixamorig:LeftArm) on Quaternius / UE-style rigs and back.
func _map_bone(bone: String, skel: Skeleton3D) -> String:
	if skel.find_bone(bone) != -1:
		return bone
	var bare := _strip_prefix(bone)
	if skel.find_bone(bare) != -1:
		return bare
	# Polytope's rig: Mixamo's names with PT_ in front and one more spine bone.
	if skel.find_bone("PT_Hips") != -1:
		var pt := {"Spine1": "Spine2", "Spine2": "Spine3", "LeftToeBase": "LeftToe", "RightToeBase": "RightToe"}
		var nm := "PT_" + str(pt.get(bare, bare))
		if skel.find_bone(nm) != -1:
			return nm
	# Rigs that put their own name in front of Mixamo's bone names (Zombie_Hips ...).
	var own := String(skel.get_bone_name(0)).get_slice("_", 0) + "_" if skel.get_bone_count() > 0 and String(skel.get_bone_name(0)).contains("_") else ""
	if own != "" and skel.find_bone(own + bare) != -1:
		return own + bare
	var bm: Dictionary = cfg.get("characters", {}).get("mixamo_bone_map", {})
	if skel.find_bone("upper_arm.L") != -1:
		var mk := bare
		if not RIGIFY.has(mk):
			for k2 in bm:
				if str(bm[k2]) == bone:
					mk = str(k2)
		if RIGIFY.has(mk) and skel.find_bone(str(RIGIFY[mk])) != -1:
			return str(RIGIFY[mk])
		return ""
	if bm.has(bare) and skel.find_bone(str(bm[bare])) != -1:
		return str(bm[bare])
	for k in bm:
		if str(bm[k]) == bone:
			for pre in ["mixamorig_", "mixamorig:", ""]:
				if skel.find_bone(pre + str(k)) != -1:
					return pre + str(k)
			# UE-style clip (pelvis, spine_01 ...) onto Polytope's PT_ rig.
			if skel.find_bone("PT_Hips") != -1:
				var nm2 := "PT_" + str({"Spine1": "Spine2", "Spine2": "Spine3", "LeftToeBase": "LeftToe", "RightToeBase": "RightToe"}.get(str(k), str(k)))
				if skel.find_bone(nm2) != -1:
					return nm2
	return ""


## Rewrites animation tracks onto this character's skeleton by bone name, flattens root motion,
## and picks which animation plays for idle, walk, run, attack, cast and death.
func _build_library(holder: Node3D, skel: Skeleton3D, clips: Array = [], boss := false) -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	var skel_path := String(holder.get_path_to(skel))
	var root_bones := {}
	for b in skel.get_bone_count():
		if skel.get_bone_parent(b) == -1:
			root_bones[skel.get_bone_name(b)] = true
			for c in skel.get_bone_children(b):
				root_bones[skel.get_bone_name(c)] = true
	# A Rigify rig (Blender metarig) is Z-up inside its skeleton: compare rests in model space.
	var sq := Quaternion.IDENTITY
	if skel.find_bone("upper_arm.L") != -1:
		sq = _xf_to(skel, holder).basis.get_rotation_quaternion()
	var srcs: Array = []
	if clips.is_empty():
		# The base set: every clip that isn't from the Mixamo packs.
		for a0 in _anims:
			if not bool((a0 as Animation).get_meta("mixamo", false)):
				srcs.append(a0)
	else:
		for nm in clips:
			if _anim_by_name.has(str(nm)) and not srcs.has(_anim_by_name[str(nm)]):
				srcs.append(_anim_by_name[str(nm)])
	for src in srcs:
		var a: Animation = (src as Animation).duplicate(true)
		var rest: Dictionary = a.get_meta("src_rest", {}) if a.has_meta("src_rest") else {}
		var t := a.get_track_count() - 1
		while t >= 0:
			var path := String(a.track_get_path(t))
			var sbone := path.get_slice(":", 1) if path.contains(":") else ""
			var bone := _map_bone(sbone, skel) if sbone != "" else ""
			if bone == "":
				a.remove_track(t)
				t -= 1
				continue
			var n_before := a.get_track_count()
			if not rest.is_empty() and rest.has(sbone):
				# Compares the two skeletons' rest poses, so clips made on one body fit another.
				_retarget_track(a, t, rest[sbone], skel, skel.find_bone(bone), rest, sq)
			if a.get_track_count() == n_before:
				a.track_set_path(t, NodePath(skel_path + ":" + bone))
				if a.track_get_type(t) == Animation.TYPE_POSITION_3D and root_bones.has(bone) and a.track_get_key_count(t) > 0:
					# Root motion off: the game moves the character itself.
					var first: Vector3 = a.track_get_key_value(t, 0)
					var up_l := (sq.inverse() * Vector3.UP).normalized()
					for k in a.track_get_key_count(t):
						var v: Vector3 = a.track_get_key_value(t, k)
						a.track_set_key_value(t, k, first + up_l * (v - first).dot(up_l))
			t -= 1
		var ease: Dictionary = cfg.get("characters", {}).get("spine_ease", {})
		if not boss and ease.has(src.resource_name):   # a boss's poses are set by hand on the clip as it is
			_ease_spine(a, skel, float(ease[src.resource_name]))
		if a.get_track_count() > 0:
			lib.add_animation(StringName(src.resource_name.replace("/", "_").replace(":", "_")), a)
	return lib


## For a clip that folds the top of the back so far that the neck juts out level (data/art.json
## characters.spine_ease): straightens the chest by this share of its bend. The neck, head and arms still
## point the way they did.
func _ease_spine(a: Animation, skel: Skeleton3D, share: float) -> void:
	var tracks := {}
	for t in a.get_track_count():
		if a.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			tracks[skel.find_bone(String(a.track_get_path(t)).get_slice(":", 1))] = t
	var chest := -1
	for b in skel.get_bone_count():
		if String(skel.get_bone_name(b)).to_lower().contains("neck"):
			chest = skel.get_bone_parent(b)
			break
	if chest == -1 or not tracks.has(chest):
		return
	var rest := skel.get_bone_rest(chest).basis.get_rotation_quaternion()
	var ct: int = tracks[chest]
	var turned := {}
	for c in skel.get_bone_children(chest):
		var neck := String(skel.get_bone_name(c)).to_lower().contains("neck")
		for b in ([c] if neck else Array(skel.get_bone_children(c))):
			if not tracks.has(b):
				continue
			var keys: Array = []
			for k in a.track_get_key_count(tracks[b]):
				var at := a.track_get_key_time(tracks[b], k)
				var was := a.rotation_track_interpolate(ct, at)
				var undo := was.slerp(rest, share).inverse() * was
				if not neck:   # an arm hangs from the shoulder, which follows the chest
					var sh := skel.get_bone_rest(c).basis.get_rotation_quaternion() if not tracks.has(c) else a.rotation_track_interpolate(tracks[c], at)
					undo = sh.inverse() * undo * sh
				keys.append((undo * (a.track_get_key_value(tracks[b], k) as Quaternion)).normalized())
			turned[tracks[b]] = keys
	for t in turned:
		for k in (turned[t] as Array).size():
			a.track_set_key_value(t, k, turned[t][k])
	for k in a.track_get_key_count(ct):
		a.track_set_key_value(ct, k, (a.track_get_key_value(ct, k) as Quaternion).slerp(rest, share))


## Moves one track of a clip from another skeleton onto this one by comparing the two
## rest poses in world space, so a Mixamo clip bends the same joints the same way.
func _retarget_track(a: Animation, t: int, sr: Dictionary, skel: Skeleton3D, tb: int, rest: Dictionary, sq: Quaternion = Quaternion.IDENTITY) -> void:
	var ty := a.track_get_type(t)
	if ty == Animation.TYPE_ROTATION_3D:
		var gs: Quaternion = sr["g"]
		var gsp: Quaternion = sr["pg"]
		var gt := sq * skel.get_bone_global_rest(tb).basis.get_rotation_quaternion()
		var tp := skel.get_bone_parent(tb)
		var gtp := sq if tp == -1 else sq * skel.get_bone_global_rest(tp).basis.get_rotation_quaternion()
		var pre := gtp.inverse() * gsp
		var post := gs.inverse() * gt
		if pre.is_equal_approx(Quaternion.IDENTITY) and post.is_equal_approx(Quaternion.IDENTITY):
			return
		for k in a.track_get_key_count(t):
			var q: Quaternion = a.track_get_key_value(t, k)
			a.track_set_key_value(t, k, (pre * q * post).normalized())
	elif ty == Animation.TYPE_POSITION_3D and (skel.get_bone_parent(tb) == -1 or skel.get_bone_parent(skel.get_bone_parent(tb)) == -1):
		# Hips: scale the travel to this character's hip height.
		var ty_t := (sq * skel.get_bone_global_rest(tb).origin).y
		var k0 := ty_t / maxf(absf(float(sr["y"])), 0.0001)
		if absf(float(sr["y"])) < 0.0001:
			k0 = 1.0
		# The hips' keys are in their parent's space; a rig whose root bone is turned (Quaternius
		# UAL: Z-up "root") would otherwise push the body into the floor (starting-zone thread).
		var tp2 := skel.get_bone_parent(tb)
		var gtp2 := sq if tp2 == -1 else sq * skel.get_bone_global_rest(tp2).basis.get_rotation_quaternion()
		var turn: Quaternion = gtp2.inverse() * (sr["pg"] as Quaternion)
		if is_equal_approx(k0, 1.0) and turn.is_equal_approx(Quaternion.IDENTITY):
			return
		for k in a.track_get_key_count(t):
			var v: Vector3 = a.track_get_key_value(t, k)
			a.track_set_key_value(t, k, (turn * v) * k0)
	else:
		a.remove_track(t)


func _choose_anims(lib: AnimationLibrary) -> void:
	var spec: Dictionary = cfg.get("characters", {}).get("anims", {})
	var names: Array = []
	for n in lib.get_animation_list():
		names.append(String(n))
	for role in spec:
		var words: Array = spec[role].get("words", [])
		var skips: Array = spec[role].get("skip", [])
		var found := ""
		for w in words:
			for n in names:
				var low: String = n.to_lower()
				if not low.contains(str(w)):
					continue
				var bad := false
				for s in skips:
					if low.contains(str(s)):
						bad = true
				if not bad:
					found = n
					break
			if found != "":
				break
		if found != "":
			_anim_names[role] = found
	_set_roles["base"] = _anim_names
	report.append("Animations used: " + str(_anim_names))


const LOOP_ROLES := ["idle", "walk", "run", "walk_back", "run_back", "strafe_left", "strafe_right", "run_left", "run_right", "fall"]


## Sets which clips loop in one character's library.
func _apply_loops(lib: AnimationLibrary, roles: Dictionary) -> void:
	for role in roles:
		var nm := StringName(str(roles[role]))
		if lib.has_animation(nm):
			lib.get_animation(nm).loop_mode = Animation.LOOP_LINEAR if role in LOOP_ROLES or str(role).begins_with("pose_") else Animation.LOOP_NONE


## The clip for each role in a named set from data/art.json "anim_sets", keeping only clips that exist.
func _roles_for(set_name: String) -> Dictionary:
	if _set_roles.has(set_name):
		return _set_roles[set_name]
	var spec: Dictionary = cfg.get("characters", {}).get("anim_sets", {}).get(set_name, {})
	var out := {}
	for role in spec:
		if role.begins_with("_"):
			continue
		var cn := str(spec[role])
		# Godot drops a trailing "_Loop" from glTF clip names on import, so accept either.
		if not _anim_by_name.has(cn) and cn.to_lower().ends_with("_loop"):
			cn = cn.substr(0, cn.length() - 5)
		if _anim_by_name.has(cn):
			out[role] = cn
	_set_roles[set_name] = out
	return out


var _warned_modular := false
const BALD := 13   # the hairstyle without even painted roots


## Which Mixamo model and animation set a character uses, from data/art.json "mixamo".
## Empty when none is set for this character.
func _mixamo_spec(o: Dictionary) -> Dictionary:
	# Classes on the modular armour body (data/art.json characters.modular): one rig, one mesh per
	# piece, so each worn item shows on its own, as in WoW or Diablo.
	var md: Dictionary = cfg.get("characters", {}).get("modular", {})
	if not md.is_empty() and str(o.get("role", "")) in md.get("roles", []) and not ResourceLoader.exists(ROOT + str(md.get("file", ""))) and not _warned_modular:
		_warned_modular = true
		push_warning("[art] The modular armour body " + str(md.get("file", "")) + " did not load, so classes and townsfolk fall back to the Mixamo models. Reimport that file in Godot's FileSystem panel.")
	if not md.is_empty() and str(o.get("role", "")) in md.get("roles", []) and ResourceLoader.exists(ROOT + str(md.get("file", ""))):
		var parts: Dictionary = (md.get("base", {}) as Dictionary).duplicate()
		var worn: Dictionary = {}
		var worn_value = o.get("parts", {})
		if worn_value is Dictionary:
			worn = worn_value
			parts.merge(worn, true)
		var ms := {"file": md["file"], "set": md.get("set", "sword"), "parts": parts, "prefix": md.get("prefix", ""), "texture": md.get("texture", ""), "height_m": md.get("height_m", 1.85)}
		# Women in the roles listed under female_roles use Polytope's female body and parts.
		var fem: Dictionary = md.get("female", {})
		if bool(o.get("female", false)) and str(o.get("role", "")) in fem.get("roles", []) and ResourceLoader.exists(ROOT + str(fem.get("file", ""))):
			ms["file"] = fem["file"]
			ms["prefix"] = fem.get("prefix", "")
			ms["height_m"] = fem.get("height_m", 1.72)
			var female_parts: Dictionary = (fem.get("base", {}) as Dictionary).duplicate()
			female_parts.merge(worn, true)
			parts = female_parts
		if o.has("variant"):
			var variants: Dictionary = md.get("variation", {})
			var variant: int = int(o["variant"])
			var heads: Array = variants.get("heads", [])
			if not worn.has("head") and not heads.is_empty():
				parts["head"] = heads[posmod(variant, heads.size())]
			var hair_options: Array = variants.get("female_hair" if bool(o.get("female", false)) else "male_hair", [])
			if not worn.has("hair") and not hair_options.is_empty():
				parts["hair"] = hair_options[posmod(variant + 1, hair_options.size())]
			var beard_options: Array = variants.get("male_beards", [])
			if not bool(o.get("female", false)) and not worn.has("beard") and not beard_options.is_empty():
				parts["beard"] = beard_options[posmod(variant + 2, beard_options.size())]
		var is_female := bool(o.get("female", false))
		var hatted: bool = str(parts.get("helmet", "")) != "" or o.get("models", {}).has("helmet")
		_people_parts(ms, o, parts, worn, is_female, hatted)
		# Extra skinned pieces worn over the body (look.models: slot -> file, %s = male or female).
		var extra: Array = []
		for k in o.get("models", {}):
			var ef := str(o["models"][k])
			if ef.contains("%s"):
				ef = ef % ("female" if is_female else "male")
			if ResourceLoader.exists(ROOT + ef):
				extra.append(ef)
				if str(k) == "cape":
					ms["cape_model"] = ef
		ms["extra_models"] = extra
		for k in ["legs", "feet"]:
			ms[k + "_model"] = str(o.get("models", {}).get(k, "")).replace("%s", "female" if is_female else "male")
		ms["parts"] = parts
		var mc0: Dictionary = cfg.get("characters", {}).get("mixamo", {})
		var r0 := str(mc0.get("by_role", {}).get(str(o.get("role", "")), ""))
		if r0 != "" and mc0.get("models", {}).has(r0) and mc0["models"][r0].has("set"):
			ms["set"] = mc0["models"][r0]["set"]
		return ms
	var mc: Dictionary = cfg.get("characters", {}).get("mixamo", {})
	var key := ""
	var by_name: Dictionary = mc.get("by_name", {})
	var by_role: Dictionary = mc.get("by_role", {})
	if o.has("name") and by_name.has(str(o["name"])):
		key = str(by_name[str(o["name"])])
	elif by_role.has(str(o.get("role", ""))):
		key = str(by_role[str(o.get("role", ""))])
	var models: Dictionary = mc.get("models", {})
	# Body armour that names a model (data/items.json look "armor_model") swaps the whole outfit,
	# since a Mixamo character is one fused mesh. The class's moves stay the same.
	var am := str(o.get("armor_model", ""))
	if am != "" and models.has(am):
		var worn: Dictionary = (models[am] as Dictionary).duplicate()
		if key != "" and models.has(key) and models[key].has("set"):
			worn["set"] = models[key]["set"]
		key = am
		models = models.duplicate()
		models[am] = worn
	if key == "":
		return {}
	var spec: Dictionary = models.get(key, {})
	if spec.has("file") and not ResourceLoader.exists(ROOT + str(spec["file"])) and not FileAccess.file_exists(ROOT + str(spec["file"])):
		var s2 := spec.duplicate()
		s2.erase("file")
		return s2
	return spec


## The base body's right hand, measured from its fingers: finger direction and the line from
## the little finger's knuckle to the index finger's knuckle, in the hand bone's own axes.
const BASE_HAND_FINGERS := Vector3(-0.04, 0.99, 0.13)
const BASE_HAND_GRIP := Vector3(0.0, -0.13, 0.99)


## Turns a grip set for the base body's hand into the same grip on this hand. Identity when the
## hand has no finger bones to measure.
func _hand_fix(skel: Skeleton3D, hb: int) -> Basis:
	var ib := -1
	var pb := -1
	var rb := -1
	var mb := -1
	for c in _all_children(skel, hb):
		var n := skel.get_bone_name(c).to_lower()
		if ib == -1 and n.contains("index"):
			ib = c
		if pb == -1 and n.contains("pinky"):
			pb = c
		if rb == -1 and n.contains("ring") and skel.get_bone_parent(c) == hb:
			rb = c
		if mb == -1 and n.contains("middle"):
			mb = c
	if pb == -1:
		pb = rb   # four-fingered rigs (the Mixamo ghoul) end at the ring finger
	if ib == -1 or pb == -1 or mb == -1:
		return Basis.IDENTITY
	var inv := skel.get_bone_global_rest(hb).affine_inverse()
	var f := (inv * skel.get_bone_global_rest(mb).origin).normalized()
	var g := inv * skel.get_bone_global_rest(ib).origin - inv * skel.get_bone_global_rest(pb).origin
	g = (g - f * g.dot(f)).normalized()
	if f.length() < 0.5 or g.length() < 0.5:
		return Basis.IDENTITY
	var here := Basis(f.cross(g), f, g)
	var bf := BASE_HAND_FINGERS.normalized()
	var bg := (BASE_HAND_GRIP - bf * BASE_HAND_GRIP.dot(bf)).normalized()
	var base := Basis(bf.cross(bg), bf, bg)
	if skel.get_bone_name(hb).to_lower().ends_with("hand_r"):
		return Basis.IDENTITY
	return (here * base.inverse()).orthonormalized()


## Half the thickness of a weapon's handle where the fist closes, in metres [across, out of the palm], for
## hands that are fitted to it (data/art.json weapons "fit_handle"). Zero for the bodies that aren't.
func _handle(skel: Skeleton3D, weapon: Node3D, kd: Dictionary, wc: Dictionary) -> Vector2:
	if not wc.has("fit_handle") or weapon == null or not bool(kd.get("grip_frame", true)) or skel.find_bone("PT_RightHand") == -1:
		return Vector2.ZERO
	var fh: Dictionary = wc["fit_handle"]
	for c in [weapon] + weapon.find_children("*", "MeshInstance3D", true, false):
		if not c is MeshInstance3D or (c as MeshInstance3D).mesh == null:
			continue
		var mi: MeshInstance3D = c
		var x: Transform3D = mi.transform if mi != weapon else Transform3D.IDENTITY
		var key := "%s|%s" % [mi.mesh.get_rid(), x]
		if not _handles.has(key):
			var tris := mi.mesh.get_faces()
			for i in tris.size():
				tris[i] = x * tris[i]
			var cuts: Array = []
			for y in [-0.03, -0.015, 0.0, 0.015, 0.03]:
				var cut := _handle_cut(tris, y)
				if cut.size.x > 0.0:
					cuts.append(cut)
			cuts.sort_custom(func(p: Rect2, q: Rect2) -> bool: return p.size.x + p.size.y < q.size.x + q.size.y)
			var mid: Rect2 = cuts[cuts.size() / 2] if not cuts.is_empty() else Rect2(-0.014, -0.014, 0.028, 0.028)
			var move := Transform3D(Basis.IDENTITY, -Vector3(mid.get_center().x, 0, mid.get_center().y))
			if kd.has("moves"):   # a long shaft that leans in its file is stood up, so it runs through both hands
				var high := _handle_cut(tris, 0.45)
				if high.size.x > 0.0 and high.size.length() < mid.size.length() * 1.6:
					var lean: Vector2 = high.get_center() - mid.get_center()
					move = Transform3D(Basis(Quaternion(Vector3(lean.x, 0.45, lean.y).normalized(), Vector3.UP)), Vector3.ZERO) * move
			_handles[key] = [mid.size * 0.5, move]
		if mi != weapon and not mi.has_meta("centred"):
			mi.set_meta("centred", true)
			mi.transform = (_handles[key][1] as Transform3D) * mi.transform
		return (_handles[key][0] as Vector2).clamp(Vector2.ONE * float(fh.get("min_m", 0.009)), Vector2.ONE * float(fh.get("max_m", 0.03)))
	return Vector2.ZERO


var _handles := {}


## The piece of a weapon nearest the fist's line, cut across at height y: its box in x and z (metres).
func _handle_cut(tris: PackedVector3Array, y: float) -> Rect2:
	var cuts: Array = []
	for i in range(0, tris.size(), 3):
		var ends: Array = []
		for e in 3:
			var p := tris[i + e]
			var q := tris[i + (e + 1) % 3]
			if (p.y > y) != (q.y > y):
				var at := p.lerp(q, (y - p.y) / (q.y - p.y))
				ends.append(Vector2(at.x, at.z))
		if ends.size() == 2:
			cuts.append(Rect2(ends[0], Vector2.ZERO).expand(ends[1]))
	cuts.sort_custom(func(p: Rect2, q: Rect2) -> bool: return p.position.x < q.position.x)
	var best := Rect2()
	var best_d := 1e9
	var cur := Rect2()
	for i in cuts.size() + 1:
		if i > 0 and (i == cuts.size() or (cuts[i] as Rect2).position.x > cur.end.x + 0.0005):
			var d := maxf(0.0, maxf(cur.position.x, -cur.end.x))
			if cur.size.x > 0.004 and d < best_d:
				best_d = d
				best = cur
			cur = cuts[i] if i < cuts.size() else cur
		elif i < cuts.size():
			cur = cuts[i] if i == 0 else cur.merge(cuts[i])
	return best


## Tells a fist how thick the handle, the fingers and the thumb are, when the hand is fitted to the handle.
func _fit_fist(fist, skel: Skeleton3D, handle: Vector2, wc: Dictionary, gk: float) -> void:
	if handle == Vector2.ZERO:
		return
	var fh: Dictionary = wc["fit_handle"]
	fist.handle = handle / gk
	fist.finger_r = float(fh.get("finger_m", 0.0125)) / gk
	fist.thumb_r = float(fh.get("thumb_m", 0.012)) / gk
	fist.skin = float(fh.get("skin_m", 0.021)) / gk


## Where a weapon sits in this rig's hand, in the hand bone's frame, read from the finger bones at rest:
## the handle crosses the palm from the heel of the hand to the index knuckle, so the blade or head
## comes out above the thumb, tilted a little toward the fingertips (grip_tilt_deg); the weapon's thin
## side faces the palm, so a blade's edge leads when the fist punches. Weapon +Y is the blade or head.
## grip_palm_m moves the handle into the palm, grip_along the fraction from wrist to knuckles,
## grip_roll_deg turns the weapon about its own length (90 for a bow's string to face the body),
## and grip_reverse holds it point-down (an icepick grip). Returns null when the rig has no fingers.
func _grip_frame(skel: Skeleton3D, hb: int, kd: Dictionary, wc: Dictionary, gk: float, handle := Vector2.ZERO):
	var ib := -1
	var pb := -1
	var rb := -1
	var mb := -1
	var tb := -1
	for c in _all_children(skel, hb):
		var n := skel.get_bone_name(c).to_lower()
		if skel.get_bone_parent(c) == hb:
			if ib == -1 and n.contains("index"):
				ib = c
			if pb == -1 and n.contains("pinky"):
				pb = c
			if rb == -1 and n.contains("ring"):
				rb = c
			if mb == -1 and n.contains("middle"):
				mb = c
		if tb == -1 and n.contains("thumb") and skel.get_bone_parent(c) != hb:
			tb = c
	if pb == -1:
		pb = rb   # four-fingered rigs end at the ring finger
	if ib == -1 or pb == -1 or mb == -1 or tb == -1:
		return null
	var inv := skel.get_bone_global_rest(hb).affine_inverse()
	var knuck := inv * skel.get_bone_global_rest(mb).origin
	var f := knuck.normalized()
	var g := inv * skel.get_bone_global_rest(ib).origin - inv * skel.get_bone_global_rest(pb).origin
	g = (g - f * g.dot(f)).normalized()
	var t := inv * skel.get_bone_global_rest(tb).origin
	var pn := t - f * t.dot(f) - g * t.dot(g)
	if f.length() < 0.5 or g.length() < 0.5 or pn.length() < 0.0001:
		return null
	pn = pn.normalized()
	var tilt := deg_to_rad(float(kd.get("grip_tilt_deg", wc.get("grip_tilt_deg", 15.0))))
	var up := (g * cos(tilt) + f * sin(tilt)).normalized()
	if bool(kd.get("grip_reverse", false)):
		up = -up
	var zz := (pn - up * pn.dot(up)).normalized()
	var xx := up.cross(zz)
	var b := Basis(xx, up, zz)
	var roll := deg_to_rad(float(kd.get("grip_roll_deg", 0.0)))
	if roll != 0.0:
		b = b * Basis(Vector3.UP, roll)
	var along := float(kd.get("grip_along", wc.get("grip_along", 1.05)))
	var palm := float(kd.get("grip_palm_m", wc.get("grip_palm_m", 0.035)))
	if handle != Vector2.ZERO:   # the handle lies on the palm's skin, however thick it is
		along = float(wc["fit_handle"].get("along", 0.92))
		palm = float(wc["fit_handle"].get("skin_m", 0.021)) + handle.y
		# the index finger stays clear of the guard above it
		knuck -= up * maxf(0.0, (inv * skel.get_bone_global_rest(ib).origin - knuck).dot(up) - float(wc["fit_handle"].get("index_m", 0.026)) / gk) * -1.0
	var pos := knuck * along + pn * palm / gk
	# grip_slide_m moves the weapon down through the fist, so the hand sits higher up the handle.
	pos -= up * float(kd.get("grip_slide_m", 0.0)) / gk
	return Transform3D(b.scaled(Vector3.ONE / gk), pos)


## Swaps the pack's head, hair and beard for the painted ones (characters.modular.people). A look picks them by
## number (face_style, hair_style, beard_style); the pack's old part names still work. An empty hair or beard
## part means that something covers it.
func _people_parts(ms: Dictionary, o: Dictionary, parts: Dictionary, worn: Dictionary, female: bool, hatted: bool) -> void:
	var pp: Dictionary = cfg.get("characters", {}).get("modular", {}).get("people", {})
	var sex := "female" if female else "male"
	var old_hair := {"": 0, "hair_01": 1, "hair_20": 2, "hair_30": 1 if female else 2}
	var old_beard := {"": 0, "beard_01": 1, "beard_20": 2}
	var hair := int(o.get("hair_style", old_hair.get(str(parts.get("hair", "")), 1)))
	var beard := int(o.get("beard_style", old_beard.get(str(parts.get("beard", "")), 1)))
	ms["hair_style"] = hair
	ms["beard_style"] = 0 if female else beard
	if hatted:
		parts["hair"] = ""
	if pp.is_empty():
		return
	var face := posmod(int(o.get("face_style", 1 if str(parts.get("head", "")) == "head_10" else 0)), int(pp.get("faces", 1)))
	if str(parts.get("head", "")) != "":
		var head := ROOT + str(pp["head"]) % [sex, face]
		if ResourceLoader.exists(head):
			parts["head"] = ""
			ms["people_skin"] = [head]
	var covered: bool = hatted or (worn.has("hair") and str(worn["hair"]) == "")
	var locks: Array = []
	var hair_file := ROOT + str(pp["hair"]) % [sex, hair]
	if not covered and ResourceLoader.exists(hair_file):
		locks.append(hair_file)
	var headgear := str(o.get("models", {}).get("helmet", ""))
	covered = female or (worn.has("beard") and str(worn["beard"]) == "") or (pp.get("hide_beard", []) as Array).any(func(w) -> bool: return headgear.contains(str(w)))
	var beard_file := ROOT + str(pp["beard"]) % [face, beard]   # shaped to the face, or a broad jaw would poke through
	if not covered and ResourceLoader.exists(beard_file):
		locks.append(beard_file)
	ms["face"] = face
	ms["masked"] = (pp.get("hide_beard", []) as Array).any(func(w) -> bool: return headgear.contains(str(w)))
	parts["hair"] = ""
	parts["beard"] = ""
	ms["people_hair"] = locks


## The painted skin's sheets and the person's tattoos, scars and stubble. o: tattoo and body_tattoo (1 to 8),
## ink (a colour), scar (1 to 4); 0 is none.
func _paint_skin(m: ShaderMaterial, mx: Dictionary, o: Dictionary) -> void:
	var pp: Dictionary = cfg.get("characters", {}).get("modular", {}).get("people", {})
	if pp.is_empty():
		return
	var sex := "female" if bool(o.get("female", false)) else "male"
	var sheets: Dictionary = (pp.get("sheets", {}) as Dictionary).duplicate()
	for k in ["face_ink", "body_ink"]:
		var n := int(o.get("tattoo" if k == "face_ink" else "body_tattoo", 0))
		var files: Array = pp.get(k, [])
		if n >= 1 and n <= files.size() * 4:
			sheets[k] = files[(n - 1) / 4]
			var pick := Vector4.ZERO
			pick[(n - 1) % 4] = 1.0
			m.set_shader_parameter(k + "_pick", pick)
	var scar := int(o.get("scar", 0))
	if scar >= 1 and scar <= 4:
		var cut := Vector4.ZERO
		cut[scar - 1] = 1.0
		m.set_shader_parameter("face_scar_pick", cut)
	for k in sheets:
		var f := ROOT + str(sheets[k]).replace("%s", sex)
		if str(k) in ["face_mask", "face_paint"]:   # each face has its own brows and lines
			var own := f.replace(".png", "_%d.png" % int(mx.get("face", 0)))
			if ResourceLoader.exists(own):
				f = own
		if ResourceLoader.exists(f):
			m.set_shader_parameter(str(k), load(f))
	var ink := Color(str(o.get("ink", "#1d2a33"))).srgb_to_linear()
	m.set_shader_parameter("ink", Vector3(ink.r, ink.g, ink.b))
	var beard := int(mx.get("beard_style", 0))
	m.set_shader_parameter("stubble", 0.0 if sex == "female" else (0.10 if beard == 0 else 0.85))
	m.set_shader_parameter("scalp", 0.0 if int(mx.get("hair_style", 1)) == BALD else 1.0)


## The modular armour's paint: Polytope's mask shader with this character's skin and hair and
## the worn items' colours (look.colors in items.json, e.g. {"cloth1": "#6a1f1f"}).
func _modular_material(mx: Dictionary, o: Dictionary) -> Material:
	var md: Dictionary = cfg.get("characters", {}).get("modular", {})
	var sp := ROOT + str(md.get("shader", ""))
	var tex := ROOT + str(mx.get("texture", ""))
	if not ResourceLoader.exists(sp) or not ResourceLoader.exists(tex):
		return null
	var key := "|".join([o.get("skin", ""), o.get("hair", ""), o.get("colors", {}), o.get("female", false), o.get("tattoo", 0), o.get("body_tattoo", 0), o.get("ink", ""), o.get("scar", 0), int(mx.get("face", 0)), int(mx.get("beard_style", 0)) == 0, int(mx.get("hair_style", 1)) == BALD, o.get("wood", false)].map(func(v): return str(v)))
	if _mod_mats.has(key):
		return _mod_mats[key]
	var m := ShaderMaterial.new()
	m.shader = load(sp)
	m.set_shader_parameter("base_tex", load(tex))
	var masks: Dictionary = md.get("masks", {})
	for k in masks:
		var mp := ROOT + str(masks[k])
		if ResourceLoader.exists(mp):
			m.set_shader_parameter(str(k), load(mp))
	var cols: Dictionary = (md.get("colors", {}) as Dictionary).duplicate()
	if o.has("skin"):
		cols["skin"] = str(o["skin"])
	if o.has("hair"):
		cols["hair"] = str(o["hair"])
	var worn = o.get("colors", {})
	if worn is Dictionary:
		cols.merge(worn, true)
	for k in cols:
		# A colour in data is how the part should look; the grey sheet under it is darker
		# (about 0.73 linear on faces and hair, 0.52 on armour), so lift it to land there.
		var c := Color(str(cols[k])).srgb_to_linear()
		if str(k) == "skin":   # fair skin turns chalk white in the sun, so it gets a little warmer and deeper
			c *= Color.WHITE.lerp(Color(0.84, 0.75, 0.67), smoothstep(0.25, 0.7, c.g))
		var under := 0.73 if str(k) in ["skin", "hair", "eyes", "lips", "sclera", "scars"] else 0.52
		m.set_shader_parameter(str(k), Vector3(c.r, c.g, c.b) / under)
	_paint_skin(m, mx, o)
	m.set_shader_parameter("wood", bool(o.get("wood", false)))
	_mod_mats[key] = m
	return m


## Whether a loose part is the cloak that is worn.
func _is_cape(part: Node, mx: Dictionary) -> bool:
	var cape := str(mx["parts"].get("cape", ""))
	return cape != "" and String(part.name).to_lower() == (str(mx.get("prefix", "")) + cape).to_lower()


## The frame a shield is worn in, in the forearm bone's own frame: X down the arm to the hand, Y out of the
## back of the forearm, away from the palm (the shield's face). Null when the hand has no thumb and middle
## finger to measure from.
func _shield_frame(skel: Skeleton3D, fb: int, hb: int):
	var tb := -1
	var mb := -1
	for c in skel.get_bone_children(hb):
		var n := skel.get_bone_name(c).to_lower()
		if tb == -1 and n.contains("thumb"):
			tb = c
		if mb == -1 and n.contains("middle"):
			mb = c
	if tb == -1 or mb == -1:
		return null
	var gf := skel.get_bone_global_rest(fb)
	var gh := skel.get_bone_global_rest(hb).origin
	var f := (skel.get_bone_global_rest(mb).origin - gh).normalized()
	var t := (skel.get_bone_global_rest(tb).origin - gh).normalized()
	var d := t.cross(f).normalized()  # back of the left hand, in skeleton space
	var inv := gf.basis.inverse()
	var ax := (inv * (gh - gf.origin)).normalized()
	var dl := (inv * d).normalized()
	dl = (dl - ax * dl.dot(ax)).normalized()
	if ax.length() < 0.5 or dl.length() < 0.5:
		return null
	return Basis(ax, dl, ax.cross(dl))


## Lays a shield against the left forearm, with the arm through a strap and the fist on a grip
## (scripts/shield_fit.gd). sr is the shield's holder under the forearm, plate a mesh in it to measure, or
## null for the code-made one. sg is the skeleton's size. False on a rig that has no hand to do it with.
func _wear_shield(root: Node3D, skel: Skeleton3D, fb: int, sr: Node3D, sh: Node3D, key: String, plate: MeshInstance3D, o: Dictionary, sg: float) -> bool:
	var hb := -1
	for c in skel.get_bone_children(fb):
		var n := skel.get_bone_name(c).to_lower()
		if n.contains("hand") and not n.contains("twist"):
			hb = c
			break
	if hb == -1:
		return false
	var wc: Dictionary = cfg.get("weapons", {}).duplicate()
	wc.merge(o.get("_grip", {}), true)
	var frame = _shield_frame(skel, fb, hb)
	var bar := Vector2.ZERO
	if wc.has("fit_handle") and not o.has("_grip") and skel.find_bone("PT_RightHand") != -1:
		bar = Vector2.ONE * float(cfg.get("characters", {}).get("shield_fit", {}).get("grip_radius_m", 0.011))
	if bar != Vector2.ZERO:   # the bar sits a little deeper in the palm, which keeps the shield close to the arm
		wc["fit_handle"] = (wc["fit_handle"] as Dictionary).merged({"skin_m": float(wc["fit_handle"].get("shield_skin_m", 0.012)), "along": float(wc.get("grip_along", 0.83)), "index_m": 1.0}, true)
	var gf = _grip_frame(skel, hb, {}, wc, sg, bar)
	if frame == null or gf == null:
		return false
	var cc: Dictionary = cfg.get("characters", {})
	var sf: Dictionary = cc.get("shield_fit", {})
	var rest := skel.get_bone_global_rest(fb)
	sr.transform = Transform3D((frame as Basis).scaled(Vector3.ONE / (sg * rest.basis.get_scale().x)), Vector3.ZERO)
	var to_arm := (rest * sr.transform).affine_inverse()
	var back := {}
	if plate != null:
		var r: Dictionary = ShieldFit.plate(key, plate.mesh, plate.transform)
		plate.mesh = r["mesh"]
		back = r["back"]
	else:
		back = ShieldFit.plate("code", _code_shield(), Transform3D.IDENTITY)["back"]
	var hand := to_arm * skel.get_bone_global_rest(hb)
	var fit: Dictionary = ShieldFit.seat(back, float(cc.get("shield_scale", 0.85)), ShieldFit.measure(root, skel, fb, hb, to_arm), hand.origin.x, hand * (gf as Transform3D), sf)
	sh.transform = fit["at"]
	var strap := _set_piece(fit["strap"], Basis.IDENTITY)
	var smi: MeshInstance3D = strap.get_child(0)
	smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smi.visibility_range_end = float(sf.get("strap_seen_m", 14.0))
	sr.add_child(strap)
	root.set_meta("shield_strap", smi)
	var wrist = ShieldFit.new()
	wrist.setup(skel, hb)
	skel.add_child(wrist)
	_left_fist(skel, hb, gf, wc, sg, bar)
	return true


## The code-made shield's outline (models.gd make_human), to measure it by.
func _code_shield() -> Mesh:
	var m := SphereMesh.new()
	m.radius = 0.38
	m.height = 0.12
	return m


## The first knuckle bones under a hand: its direct children first, then their children.
## Every bone below b (children, grandchildren and so on), nearest first.
func _all_children(skel: Skeleton3D, b: int) -> Array:
	var out: Array = []
	var todo: Array = Array(skel.get_bone_children(b))
	while not todo.is_empty():
		var c: int = todo.pop_front()
		out.append(c)
		todo.append_array(Array(skel.get_bone_children(c)))
	return out


func _forearm_bone(skel: Skeleton3D, right: bool) -> int:
	for b in skel.get_bone_count():
		var n := skel.get_bone_name(b).to_lower()
		if n.contains("twist") or n.contains("roll"):
			continue
		if not (n.contains("forearm") or n.contains("lowerarm") or n.contains("lower_arm")):
			continue
		var is_r := n.contains("right") or n.ends_with("_r") or n.ends_with(".r")
		var is_l := n.contains("left") or n.ends_with("_l") or n.ends_with(".l")
		if (right and is_r) or (not right and is_l):
			return b
	return -1


func _hand_bone(skel: Skeleton3D, right: bool) -> int:
	var best := -1
	for b in skel.get_bone_count():
		var n := skel.get_bone_name(b).to_lower()
		if not n.contains("hand"):
			continue
		var bad := false
		for f in ["thumb", "index", "middle", "ring", "pinky", "finger", "ik", "pole", "target"]:
			if n.contains(f):
				bad = true
		if bad:
			continue
		var is_r := n.contains("right") or n.ends_with("_r") or n.ends_with(".r") or n.begins_with("r_")
		var is_l := n.contains("left") or n.ends_with("_l") or n.ends_with(".l") or n.begins_with("l_")
		if (right and is_r) or (not right and is_l):
			return b
		if best == -1 and not is_l and not is_r:
			best = b
	return best


## For a skinned mesh, a copy with only the triangles whose vertices mostly follow head or neck bones.
## Returns null when the mesh has no such triangles (for example a body with a separate head).
func _head_only(mi: MeshInstance3D, skel: Skeleton3D, words: Array) -> Mesh:
	if mi.mesh == null or mi.skin == null:
		return null
	var sk: Skin = mi.skin
	var is_head: Array = []
	for i in sk.get_bind_count():
		var bname := String(sk.get_bind_name(i))
		if bname == "":
			var bi := sk.get_bind_bone(i)
			bname = skel.get_bone_name(bi) if bi >= 0 and bi < skel.get_bone_count() else ""
		var low := bname.to_lower()
		var hit := false
		for w in words:
			if low.contains(str(w)):
				hit = true
		is_head.append(hit)
	var out := ArrayMesh.new()
	var kept_total := 0
	for si in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(si)
		var bones = arr[Mesh.ARRAY_BONES]
		var weights = arr[Mesh.ARRAY_WEIGHTS]
		var idx = arr[Mesh.ARRAY_INDEX]
		if bones == null or weights == null or idx == null:
			continue
		var nv: int = arr[Mesh.ARRAY_VERTEX].size()
		var per: int = bones.size() / maxi(nv, 1)
		var vhead := PackedByteArray()
		vhead.resize(nv)
		for v in nv:
			var best := -1
			var bw := -1.0
			for k in per:
				if weights[v * per + k] > bw:
					bw = weights[v * per + k]
					best = bones[v * per + k]
			vhead[v] = 1 if best >= 0 and best < is_head.size() and is_head[best] else 0
		var nidx := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			if vhead[idx[t]] == 1 and vhead[idx[t + 1]] == 1 and vhead[idx[t + 2]] == 1:
				nidx.append(idx[t]); nidx.append(idx[t + 1]); nidx.append(idx[t + 2])
		if nidx.is_empty():
			continue
		kept_total += nidx.size()
		arr[Mesh.ARRAY_INDEX] = nidx
		var fmt: int = int(mi.mesh.surface_get_format(si)) & int(Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, fmt)
		out.surface_set_material(out.get_surface_count() - 1, mi.get_active_material(si))
	return out if kept_total > 0 else null


## Moves skinned meshes from an outfit file onto the character's skeleton, matching bones by name.
func _attach_outfit(path: String, skel: Skeleton3D, material_override: Material = null) -> int:
	var sc := _scene(path)
	if sc == null:
		return 0
	var osk := _skeleton(sc)
	var mis: Array = []
	_mesh_instances(sc, mis)
	var added := 0
	for mi0 in mis:
		var mi: MeshInstance3D = mi0
		var xf := _xf_to(mi, osk if osk != null else sc)
		var sk := mi.skin
		var new_skin: Skin = null
		if sk != null and osk != null:
			new_skin = sk.duplicate()
			var ok := true
			for i in new_skin.get_bind_count():
				var bname := String(new_skin.get_bind_name(i))
				if bname == "":
					var bi := new_skin.get_bind_bone(i)
					bname = osk.get_bone_name(bi) if bi >= 0 and bi < osk.get_bone_count() else ""
				var nb := skel.find_bone(bname)
				if nb == -1:
					nb = PlateBones.find(skel, bname)   # a stiff plate that sits on a joint
				if nb == -1:
					ok = false
					break
				new_skin.set_bind_bone(i, nb)
				new_skin.set_bind_name(i, StringName(""))
			if not ok:
				continue
		mi.owner = null
		mi.get_parent().remove_child(mi)
		skel.add_child(mi)
		mi.transform = xf
		mi.skeleton = NodePath("..")
		mi.set_meta("outfit", true)
		if material_override != null:
			mi.material_override = material_override
		if new_skin != null:
			mi.skin = new_skin
		added += 1
	sc.free()
	return added


var _shins := {}   # leg armour's file -> its shin cloth, or null when it reaches the ankle


## The plain trouser leg from the knee down, to show under leg armour that stops short of the ankle.
## Such armour is made for its own set's tall boots, so any other footwear would leave the shins open.
## Gives null when there is nothing to fill. The cloth takes the colour of the armour's lower edge.
func shin_cloth(legs: String, feet: String) -> Mesh:
	if legs == "" or legs.get_base_dir() == feet.get_base_dir():
		return null
	if not _shins.has(legs):
		_shins[legs] = _cut_shins(legs)
	return _shins[legs]


func _trousers(legs: String) -> String:
	var smooth := str(cfg.get("characters", {}).get("modular", {}).get("smooth", ""))
	return ROOT + smooth % ("pt_female_armor_cloth_00_legs" if legs.contains("female") else "pt_male_armor_cloth_00_legs")


func _first_mesh(path: String) -> Mesh:
	var sc := _scene(path)
	if sc == null:
		return null
	var mis: Array = []
	_mesh_instances(sc, mis)
	var mesh: Mesh = null if mis.is_empty() else (mis[0] as MeshInstance3D).mesh
	sc.free()
	return mesh


func _cut_shins(legs: String) -> Mesh:
	var armour := _first_mesh(ROOT + legs)
	var cloth := _first_mesh(_trousers(legs))
	if armour == null or cloth == null:
		return null
	var bottom := armour.get_aabb().position.y
	if bottom < cloth.get_aabb().position.y + 0.05:
		return null
	var worn := armour.surface_get_arrays(0)
	var worn_at: PackedVector3Array = worn[Mesh.ARRAY_VERTEX]
	var lowest := 0
	for i in worn_at.size():
		if worn_at[i].y < worn_at[lowest].y:
			lowest = i
	var arr := cloth.surface_get_arrays(0)
	var at: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var index: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	for t in range(0, index.size(), 3):
		if (at[index[t]].y + at[index[t + 1]].y + at[index[t + 2]].y) / 3.0 < bottom + 0.07:   # tucked under the edge
			kept.append_array([index[t], index[t + 1], index[t + 2]])
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var shade := PackedColorArray()
	uv.resize(at.size())
	uv2.resize(at.size())
	shade.resize(at.size())
	uv.fill((worn[Mesh.ARRAY_TEX_UV] as PackedVector2Array)[lowest])
	uv2.fill(Vector2(8.0, 0.0))   # marks our own armour for pt_armor.gdshader, which reads its shading from COLOR
	shade.fill(Color(0.4, 0.1, 0.5))
	for i in at.size():
		at[i] -= normals[i] * 0.0015   # just inside the armour, so the two never flicker
	arr[Mesh.ARRAY_VERTEX] = at
	arr[Mesh.ARRAY_INDEX] = kept
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_COLOR] = shade
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out


func _fill_shins(legs: String, feet: String, skel: Skeleton3D, material: Material) -> void:
	var cloth := shin_cloth(legs, feet)
	if cloth == null:
		return
	var had := skel.get_child_count()
	_attach_outfit(_trousers(legs), skel, material)   # brings the skin the cut piece needs
	for i in range(had, skel.get_child_count()):
		(skel.get_child(i) as MeshInstance3D).mesh = cloth
		skel.get_child(i).name = "Shins"


## Puts on one of the painted people's pieces. On the Low preset its plainer far versions take over sooner.
func _attach_person(path: String, skel: Skeleton3D, material: Material) -> int:
	var had := skel.get_child_count()
	var added := _attach_outfit(path, skel, material)
	if added == 0:
		push_warning("[art] Could not attach " + path)
	elif not smooth_parts:
		var low := float(cfg.get("characters", {}).get("modular", {}).get("people", {}).get("low_detail", 1.0))
		for i in range(had, skel.get_child_count()):
			(skel.get_child(i) as MeshInstance3D).lod_bias = low
	return added


func _custom_hair_material(o: Dictionary) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://assets/shaders/custom_hair.gdshader")
	var color := Color(str(o.get("hair", "#2a1d14"))).srgb_to_linear()
	material.set_shader_parameter("hair_color", Vector3(color.r, color.g, color.b))
	return material


## Dresses a look in the uniform it names (look.uniform; data/art.json characters.modular.uniforms): one mesh
## from the collar to the boots in place of the loose parts, and its headgear unless the look is "bareheaded".
func _put_on_uniform(o: Dictionary) -> Dictionary:
	var all: Dictionary = cfg.get("characters", {}).get("modular", {}).get("uniforms", {})
	if not o.has("uniform") or not all.has(str(o["uniform"])):
		return o
	var u: Dictionary = all[str(o["uniform"])]
	var sex := "female" if bool(o.get("female", false)) else "male"
	var suit := str(u["suit"]) % sex
	if not ResourceLoader.exists(ROOT + suit):
		push_warning("[art] Could not load the uniform " + suit)
		return o
	o = o.duplicate(true)
	var parts: Dictionary = o.get("parts", {})
	var models: Dictionary = o.get("models", {})
	for k in ["body", "legs", "feet", "hands"]:
		parts[k] = ""
	models["suit"] = suit
	parts["helmet"] = ""
	# Headgear: the uniform's own or another one's (look.uniform_hat). Some outfits have none, or none for this sex.
	var topped: Dictionary = all.get(str(o.get("uniform_hat", o["uniform"])), {})
	var hat := str(topped.get("hat", "")).replace("%s", sex)
	if hat != "" and not bool(o.get("bareheaded", false)) and ResourceLoader.exists(ROOT + hat):
		models["helmet"] = hat
		for k in topped.get("hat_hides", []):
			parts[k] = ""
	o["parts"] = parts
	o["models"] = models
	var colors: Dictionary = o.get("colors", {})
	colors.merge(u.get("colors", {}), true)
	colors.merge(o.get("uniform_colors", {}), true)
	o["colors"] = colors
	if u.has("set") and not o.has("_set"):
		o["_set"] = str(u["set"])
	# On watch a long weapon stands upright at the side, the way a staff is carried.
	if u.has("carry") and str(o.get("weapon", "")) == "spear":
		o["_grip"] = {"carry": cfg["weapons"]["kinds"][str(u["carry"])]["carry"]}
	return o


## A rigged, animated character. Returns {} if no character files are present or loading failed.
## o is the same look dictionary the code-made humans use, plus "role" (class id, guard, villager)
## and "female". proc is a code-made human with the same look, whose weapon is moved onto the hand.
func make_character(o: Dictionary, proc: Dictionary) -> Dictionary:
	if _char_files.is_empty() and not o.has("_path"):
		return {}
	o = _put_on_uniform(o)
	var cc: Dictionary = cfg.get("characters", {})
	var female: bool = bool(o.get("female", false))
	var seed_v: int = int(o.get("variant", 0))
	var mx := {} if o.has("_path") else _mixamo_spec(o)
	var aset := str(o.get("_set", mx.get("set", "base")))
	var path := str(o.get("_path", ""))
	if path == "" and mx.has("file"):
		path = ROOT + str(mx["file"])
		o = o.duplicate()
		o["_path"] = path
		if mx.has("height_m"):
			o["_height"] = float(mx["height_m"])
	if path == "":
		path = _pick(_char_files, cc.get("prefer_female" if female else "prefer_male", []), seed_v)
	var model := _scene(path)
	if model == null:
		return {}
	var skel := _skeleton(model)
	if skel == null:
		model.free()
		return {}
	if o.has("_hand_scale"):
		_shorten_hands(skel, float(o["_hand_scale"]))
	var root := Node3D.new()
	var holder := Node3D.new()
	holder.name = "Holder"
	root.add_child(holder)
	holder.add_child(model)
	# Meshes a model ships that this character shouldn't show, for example a bow or an axe.
	for mi0 in _own_meshes(model):
		# FBX exports can shuffle mesh names, so the material's name counts too (Bow_MAT, Arrow_MAT).
		var mi_h: MeshInstance3D = mi0
		var low := String(mi_h.name).to_lower()
		var m0 := mi_h.get_active_material(0)
		if m0 != null:
			low += " " + m0.resource_name.to_lower()
		for w in mx.get("hide", []):
			if low.contains(str(w).to_lower()):
				(mi0 as MeshInstance3D).visible = false
	# A single-model character can replace the procedural character with its own colour sheet.
	if str(o.get("_tex", "")) != "" and ResourceLoader.exists(str(o["_tex"])):
		var tm := StandardMaterial3D.new()
		tm.albedo_texture = load(str(o["_tex"]))
		tm.roughness = 0.85
		tm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		for mi0 in _own_meshes(model):
			(mi0 as MeshInstance3D).material_override = tm
	for w0 in o.get("_hide", []):
		for mi0 in _own_meshes(model):
			if String((mi0 as MeshInstance3D).name).to_lower().contains(str(w0).to_lower()):
				(mi0 as MeshInstance3D).visible = false
	# Modular armour body: show only the pieces worn, all painted from one colour sheet.
	if mx.has("parts"):
		var want := {}
		for k in mx["parts"]:
			if str(mx["parts"][k]) != "":
				want[(str(mx.get("prefix", "")) + str(mx["parts"][k])).to_lower()] = true
		var modular_material := _modular_material(mx, o)
		# A cloak keeps its own colours, whatever chest piece is worn with it (look.cape_colors).
		var cape_material := modular_material
		if o.has("cape_colors"):
			var in_cape := o.duplicate()
			in_cape["colors"] = o["cape_colors"]
			cape_material = _modular_material(mx, in_cape)
		var people: Dictionary = cfg.get("characters", {}).get("modular", {}).get("people", {})
		for mi0 in _own_meshes(model):
			var mi_p: MeshInstance3D = mi0
			mi_p.visible = want.has(String(mi_p.name).to_lower())
			if mi_p.visible and modular_material != null:
				mi_p.material_override = cape_material if _is_cape(mi_p, mx) else modular_material
			# The rounded version of the same piece (authoring/refine_parts.py) takes its place.
			var smooth := str(cfg.get("characters", {}).get("modular", {}).get("smooth", ""))
			if not mi_p.visible:
				continue
			# Bare skin comes from the painted people, on every preset, so tattoos always show.
			var bare := ROOT + str(people.get("bare", "")) % String(mi_p.name).to_lower() if people.has("bare") else ""
			if bare != "" and ResourceLoader.exists(bare):
				if _attach_person(bare, skel, modular_material) > 0:
					mi_p.visible = false
			elif smooth_parts and smooth != "":
				var sf := ROOT + smooth % String(mi_p.name).to_lower()
				if ResourceLoader.exists(sf) and _attach_outfit(sf, skel, cape_material if _is_cape(mi_p, mx) else modular_material) > 0:
					mi_p.visible = false
		if str(mx["parts"].get("cape", "")) != "" or mx.has("cape_model"):
			CapeSim.attach(skel)
		for f in mx.get("people_skin", []):
			var first := skel.get_child_count()
			_attach_person(str(f), skel, modular_material)
			if bool(mx.get("masked", false)):   # nose, lips and chin draw in under a closed or masked headgear
				for i in range(first, skel.get_child_count()):
					var face := skel.get_child(i) as MeshInstance3D
					if face != null and face.find_blend_shape_by_name("Masked") != -1:
						face.set_blend_shape_value(face.find_blend_shape_by_name("Masked"), 1.0)
		var md_uniforms: Dictionary = cfg.get("characters", {}).get("modular", {}).get("uniforms", {})
		for ef in mx.get("extra_models", []):
			var had := skel.get_child_count()
			if _attach_outfit(ROOT + str(ef), skel, cape_material if str(ef) == str(mx.get("cape_model", "")) else modular_material) == 0:
				push_warning("[art] Could not attach armour piece: " + str(ef))
			elif str(ef) == str(mx.get("legs_model", "")):
				_fill_shins(str(ef), str(mx.get("feet_model", "")), skel, modular_material)
			elif str(o.get("uniform", "")) != "":
				for i in range(had, skel.get_child_count()):
					skel.get_child(i).set_meta("uniform", true)
					if not smooth_parts:   # the Low preset: the plainer far versions take over sooner
						(skel.get_child(i) as MeshInstance3D).lod_bias = float(md_uniforms.get("low_detail", 1.0))
		if not (mx.get("people_hair", []) as Array).is_empty():
			var hair_material := _custom_hair_material(o)
			for f in mx["people_hair"]:
				_attach_person(str(f), skel, hair_material)
	# Outfit on top of the base body: hide the bare body parts it covers, keep head, eyes and hair.
	if bool(cc.get("use_outfits", true)) and not _outfit_files.is_empty() and not o.has("_path"):
		var base_meshes: Array = []
		_mesh_instances(model, base_meshes)
		var role := str(o.get("role", "villager"))
		var ow: Array = cc.get("outfit_words", {}).get(role, [])
		var op := _pick(_outfit_files, ow, seed_v)
		if op != "" and _attach_outfit(op, skel) > 0:
			var keep: Array = cc.get("keep_body_words", [])
			for mi0 in base_meshes:
				var mi: MeshInstance3D = mi0
				var low := String(mi.name).to_lower()
				var keep_it := false
				for w in keep:
					if low.contains(str(w)):
						keep_it = true
				if not keep_it:
					# A one-piece base body also holds the head: keep just the head and neck part.
					var head := _head_only(mi, skel, cc.get("head_bone_words", ["head", "neck"]))
					if head != null:
						mi.mesh = head
					else:
						mi.visible = false
	# Height
	var aabb := AABB()
	var first := true
	var all: Array = []
	_mesh_instances(model, all)
	for mi0 in all:
		var mi: MeshInstance3D = mi0
		if not mi.visible:
			continue
		var bb := _xf_to(mi, holder) * mi.mesh.get_aabb()
		if mi.has_meta("uniform"):
			bb.size.y = 0.0   # a tall helmet or a bow on the back must not shrink its wearer
		aabb = bb if first else aabb.merge(bb)
		first = false
	var h := aabb.size.y if not first else 1.8
	var s := float(o.get("_height", cc.get("height_m", 1.85))) * float(o.get("scale", 1.0)) / maxf(h, 0.1)
	holder.scale = Vector3.ONE * s
	holder.position.y = -aabb.position.y * s if not first else 0.0
	for mi0 in all:
		(mi0 as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# Animations
	var roles_out: Dictionary = {}
	var ap := AnimationPlayer.new()
	ap.name = "Anim"
	holder.add_child(ap)
	ap.root_node = NodePath("..")
	# Someone who puts their weapons away (scripts/sheathe.gd) has the moves of empty hands too.
	var unarmed: Dictionary = _roles_for("sheathed") if bool(o.get("sheathe", false)) else {}
	if not _anims.is_empty():
		var roles: Dictionary = {}
		var key := path + "|" + String(holder.get_path_to(skel)) + "|" + aset
		if aset != "base":
			roles = _roles_for(aset)
			if roles.is_empty():
				aset = "base"
				key = path + "|" + String(holder.get_path_to(skel)) + "|base"
		if aset == "base":
			unarmed = {}
		elif not unarmed.is_empty():
			key += "|sheathed"
		if not _lib_cache.has(key):
			var clips: Array = []
			if aset != "base":
				for r in roles:
					clips.append(roles[r])
				clips.append_array(unarmed.values())
			_lib_cache[key] = _build_library(holder, skel, clips, o.has("_boss"))
			if aset == "base" and not _anim_ready:
				_choose_anims(_lib_cache[key])
				_anim_ready = true
			_apply_loops(_lib_cache[key], _anim_names if aset == "base" else roles)
			_apply_loops(_lib_cache[key], unarmed)
		if aset == "base":
			roles = _anim_names
		roles_out = roles
		ap.add_animation_library("", _lib_cache[key])
	else:
		for pl0 in _own_players(model):
			var pl: AnimationPlayer = pl0
			pl.queue_free()
	# A weapon from assets/weapons when one matches, otherwise the code-made one, on the right hand bone
	var hb := _hand_bone(skel, true)
	var gsc: float = _xf_to(skel, holder).basis.get_scale().x * s
	var wmi: Node3D = null
	if bool(mx.get("own_weapon", false)):
		hb = -1
	else:
		wmi = weapon_node(str(mx.get("weapon", o.get("weapon", ""))), str(o.get("weapon_model", "")), float(o.get("weapon_length", 0.0)), str(o.get("weapon_texture", "")), int(o.get("weapon_axis", -1)), bool(o.get("weapon_flip", false)), bool(o.get("two_hand", false)))
		if wmi != null and str(o.get("weapon_tint", "")) != "":
			for tm in [wmi] + wmi.find_children("*", "MeshInstance3D", true, false):
				if tm is MeshInstance3D:
					_tint(tm, str(o["weapon_tint"]))
	if hb != -1 and wmi != null:
		var watt := BoneAttachment3D.new()
		watt.bone_name = skel.get_bone_name(hb)
		skel.add_child(watt)
		var wr := Node3D.new()
		watt.add_child(wr)
		wr.add_child(wmi)
		root.set_meta("weapon_node", wmi)   # for the swing trail (strike_fx.gd ribbons)
		var wc: Dictionary = cfg.get("weapons", {})
		var wkd: Dictionary = wc.get("kinds", {}).get(str(o.get("weapon", "")), {})
		if o.has("_grip"):   # a body's own grip fit (art.json monsters kinds "grip"), e.g. bony hands
			wkd = wkd.duplicate()
			wkd.merge(o["_grip"], true)
		var wrd: Array = wkd.get("rot_deg", wc.get("grip_rot_deg", [0, 0, 0]))
		var woff: Array = wc.get("grip_offset", [0, 0, 0])
		# Grip angles are set for the base body's hand. Other rigs (Mixamo) point their hand axes
		# elsewhere, so turn the grip by the difference between the two hands, read from the fingers.
		var fix := _hand_fix(skel, hb)
		# grip_offset is in metres from the hand bone (Y runs toward the fingers).
		var gk: float = maxf(gsc, 0.0001)
		wr.transform = Transform3D(fix * Basis.from_euler(Vector3(deg_to_rad(wrd[0]), deg_to_rad(wrd[1]), deg_to_rad(wrd[2]))).scaled(Vector3.ONE / gk), fix * Vector3(woff[0], woff[1], woff[2]) / gk)
		# Better: a grip measured from this rig's own hand, so the handle runs through the closed fist
		# whatever way the rig's bones point (see _grip_frame).
		var hs := _handle(skel, wmi, wkd, wc) if not o.has("_grip") else Vector2.ZERO
		var gf = _grip_frame(skel, hb, wkd, wc, gk, hs) if bool(wkd.get("grip_frame", true)) else null
		if gf != null:
			wr.transform = gf
			# Close the hand round the handle.
			var fist = load("res://scripts/fist_modifier.gd").new()
			var fc: Array = wkd.get("fist_curl_deg", wc.get("fist_curl_deg", [70, 85, 60]))
			var aim = null
			if wkd.has("fist_thumb_over_m") or wc.has("fist_thumb_over_m"):
				var gt: Transform3D = gf
				aim = gt.origin + gt.basis.z.normalized() * float(wkd.get("fist_thumb_over_m", wc.get("fist_thumb_over_m", 0.0))) + gt.basis.y.normalized() * float(wkd.get("fist_thumb_toward_index_m", wc.get("fist_thumb_toward_index_m", 0.0)))
			# Fit the fingers and thumb to the handle (data/art.json weapons fist_tip_gap_m, fist_thumb_tip_m).
			var tip_gap := float(wkd.get("fist_tip_gap_m", wc.get("fist_tip_gap_m", 0.0))) / gk
			var ttm: Array = wkd.get("fist_thumb_tip_m", wc.get("fist_thumb_tip_m", [0.0, 0.0]))
			var thumb_tip := Vector2(float(ttm[0]), float(ttm[1])) / gk
			_fit_fist(fist, skel, hs, wc, gk)
			if fist.setup(skel, hb, fc, float(wkd.get("fist_thumb_deg", wc.get("fist_thumb_deg", 35))), float(wc.get("fist_thumb_base_deg", 0)), bool(wc.get("fist_thumb_wrap", false)), aim, gf, tip_gap, thumb_tip):
				skel.add_child(fist)
			else:
				fist.free()
			# A staff is carried at the side whatever the clip does with an empty hand (scripts/staff_modifier.gd,
			# data/art.json weapons kinds "carry"). Only people: bosses and monsters have holds of their own.
			var carry: Dictionary = wkd.get("carry", {})
			var hold = null
			if not carry.is_empty() and mx.has("parts") and not roles_out.is_empty():
				if bool(o.get("two_hand", false)) and carry.has("two_hand"):
					carry = carry.duplicate()
					carry["poses"] = (carry["poses"] as Dictionary).merged(carry["two_hand"], true)
				var foot := 0.0
				for c in wmi.get_children():
					if c is MeshInstance3D:
						foot = maxf(foot, -((c as MeshInstance3D).transform * (c as MeshInstance3D).mesh.get_aabb()).position.y)
				hold = load("res://scripts/staff_modifier.gd").new()
				if hold.setup(skel, hb, gf, ap, roles_out, carry, foot):
					skel.add_child(hold)
				else:
					hold.free()
					hold = null
			# Two-handed weapons (items.json "two_hand"): scripts/two_hand_modifier.gd turns the weapon
			# so its handle runs through both palms when the clip brings the hands together (the great
			# sword moves), or reaches the left hand two_hand_m up the handle when it doesn't.
			var pole = _polearm_hold(skel, ap, o, wr, wmi, hb, gf, gk, roles_out)
			if pole != null:
				root.set_meta("polearm", pole)
			if bool(o.get("two_hand", false)) and (pole == null or pole.one_hand):
				var lh := _hand_bone(skel, false)
				var th = load("res://scripts/two_hand_modifier.gd").new()
				# Palm points of both hands, where each fist closes round a handle.
				var lgf = _grip_frame(skel, lh, wkd, wc, gk, hs) if lh != -1 else null
				var lgrip: Vector3 = (lgf as Transform3D).origin if lgf != null else Vector3.ZERO
				var rgrip: Vector3 = (gf as Transform3D).origin
				if lh != -1 and th.setup(skel, hb, lh, wr, wmi.transform, rgrip, lgrip, float(wkd.get("two_hand_m", wc.get("two_hand_m", 0.14)))):
					# Each hand turns so the handle runs through its fist the way its own grip frame says.
					if lgf != null:
						th.set_axes((gf as Transform3D).basis.y.normalized(), (lgf as Transform3D).basis.y.normalized())
					if hold != null:
						hold.reach = th
						th.max_gap_m = 0.0   # the right arm has its hold already: only bring the left hand to it
						th.close_palm = true
					skel.add_child(th)
					var lfist = load("res://scripts/fist_modifier.gd").new()
					_fit_fist(lfist, skel, hs, wc, gk)
					# The left thumb closes over its fingers the same way as the right.
					var laim = null
					if lgf != null and wc.has("fist_thumb_over_m"):
						var lt: Transform3D = lgf
						laim = lt.origin + lt.basis.z.normalized() * float(wc["fist_thumb_over_m"]) + lt.basis.y.normalized() * float(wc.get("fist_thumb_toward_index_m", 0.0))
					if lfist.setup(skel, lh, fc, float(wc.get("fist_thumb_deg", 35)), float(wc.get("fist_thumb_base_deg", 0)), bool(wc.get("fist_thumb_wrap", false)), laim, lgf, tip_gap, thumb_tip):
						skel.add_child(lfist)
						if hold != null:
							hold.left_fist = lfist
					else:
						lfist.free()
				else:
					th.free()
	elif hb != -1 and proc.has("hand") and not bool(mx.get("own_weapon", false)):
		var att := BoneAttachment3D.new()
		att.bone_name = skel.get_bone_name(hb)
		skel.add_child(att)
		var hand: Node3D = proc["hand"]
		hand.get_parent().remove_child(hand)
		att.add_child(hand)
		var rd: Array = cc.get("weapon_rot_deg", [0, 0, 180])
		var off: Array = cc.get("weapon_offset", [0, 0, 0])
		hand.transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(rd[0]), deg_to_rad(rd[1]), deg_to_rad(rd[2]))), Vector3(off[0], off[1], off[2]))
		var gs: float = _xf_to(skel, holder).basis.get_scale().x * s
		hand.scale = Vector3.ONE / maxf(gs, 0.0001)
	if str(o.get("off_weapon", "")) != "" and not bool(mx.get("own_weapon", false)):
		_off_hand_weapon(skel, o, maxf(gsc, 0.0001))
		if skel.has_meta("off_weapon_node"):
			root.set_meta("off_weapon_node", skel.get_meta("off_weapon_node"))
	# People's empty hands close into a real fist where the clip half closes them.
	if mx.has("parts"):
		for side_right in [true, false]:
			var bare_hb := _hand_bone(skel, side_right)
			if bare_hb != -1:
				var bare = load("res://scripts/bare_fist.gd").new()
				if bare.setup(skel, bare_hb):
					skel.add_child(bare)
				else:
					bare.free()
	# The shield on the left forearm, when the look carries one and the model has no shield of its own.
	var fb := _forearm_bone(skel, false)
	if fb != -1 and proc.has("shield") and not bool(mx.get("own_shield", false)):
		var satt := BoneAttachment3D.new()
		satt.bone_name = skel.get_bone_name(fb)
		skel.add_child(satt)
		var sh: Node3D = proc["shield"]
		sh.get_parent().remove_child(sh)
		# A shield model named by the item (data/items.json look "shield_model") replaces the code-made one.
		var smn := shield_model_node(str(o.get("shield_model", "")), float(o.get("shield_size", 0.0)), bool(o.get("shield_flip", false)), str(o.get("shield_texture", "")), str(o.get("shield_tint", "")))
		if smn != null:
			for c0 in sh.get_children():
				c0.free()
			sh.add_child(smn)
		var sr := Node3D.new()
		satt.add_child(sr)
		sr.add_child(sh)
		root.set_meta("shield_node", sh)   # for its glow (enchants.gd)
		var sg: float = maxf(_xf_to(skel, holder).basis.get_scale().x * s, 0.0001)
		var plate: MeshInstance3D = smn.get_child(0) if smn != null else null
		if not _wear_shield(root, skel, fb, sr, sh, "%s|%s|%s" % [o.get("shield_model", ""), o.get("shield_size", 0.0), o.get("shield_flip", false)], plate, o, sg):
			var srd: Array = cc.get("shield_rot_deg", [0, 0, 90])
			var soff: Array = cc.get("shield_offset", [0.07, 0.14, 0.0])
			sh.transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(srd[0]), deg_to_rad(srd[1]), deg_to_rad(srd[2]))).scaled(Vector3.ONE * float(cc.get("shield_scale", 0.85))), Vector3.ZERO)
			sr.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE / sg), Vector3(soff[0], soff[1], soff[2]) / sg)
	var proot: Node3D = proc["root"]
	proot.free()
	var head := Node3D.new()
	root.add_child(head)
	# Feet that keep up with the ground (scripts/gait_modifier.gd). It goes before the other modifiers, since
	# the hands, staff and cape hang from what it does to the body.
	var gait = null
	if not roles_out.is_empty() and not o.has("_boss"):
		gait = load("res://scripts/gait_modifier.gd").new()
		if gait.setup(skel, ap, String(holder.get_path_to(skel)), _xf_to(skel, holder).basis):
			skel.add_child(gait)
			skel.move_child(gait, 0)
			gait.set_meta("size", gsc)
			var weight = load("res://scripts/weight_modifier.gd").new()
			weight.gait = gait
			skel.add_child(weight)
			skel.move_child(weight, 1)
			root.set_meta("weight", weight)
			if root.has_meta("polearm"):
				root.get_meta("polearm").gait = gait
		else:
			gait.free()
			gait = null
	var sheathe = null
	if not unarmed.is_empty():
		sheathe = load("res://scripts/sheathe.gd").new()
		if sheathe.setup(self, root, skel, gsc, o, roles_out, unarmed):
			skel.add_child(sheathe)
		else:
			sheathe.free()
			sheathe = null
	PlateBones.last(skel)
	return {"sheathe": sheathe, "root": root, "body": holder, "head": head, "kind": "rigged", "anim": ap, "cur": "", "act": "", "act_t": 0.0, "file": path.get_file(), "roles": roles_out, "set": aset, "gait": gait, "weight": root.get_meta("weight") if root.has_meta("weight") else null, "polearm": root.get_meta("polearm") if root.has_meta("polearm") else null}


## The hold and strokes of a polearm (scripts/polearm_modifier.gd), when the look's moves are a polearm's:
## in both hands, or in the right hand alone for someone with a shield. Null for any other weapon.
func _polearm_hold(skel: Skeleton3D, ap: AnimationPlayer, o: Dictionary, hold: Node3D, wmi: Node3D, rh: int, rgf: Transform3D, gk: float, roles: Dictionary):
	var wc: Dictionary = cfg.get("weapons", {})
	var kd: Dictionary = wc.get("kinds", {}).get("polearm", {})
	var one: bool = bool(o.get("shield", false)) or not bool(o.get("two_hand", false))
	if not kd.has("moves") or not str(o.get("weapon", "")) in ["polearm", "spear"] or not roles.values().any(func(c): return str(c).begins_with("pole_")):
		return null
	var lh := -1 if one else _hand_bone(skel, false)
	var hs := _handle(skel, wmi, kd, wc) if not o.has("_grip") else Vector2.ZERO
	var lgf = _grip_frame(skel, lh, kd, wc, gk, hs) if lh != -1 else null
	var pole = load("res://scripts/polearm_modifier.gd").new()
	if not pole.setup(skel, ap, roles, kd["moves"], hold, wmi.transform, rh, rgf, lh, lgf, one):
		pole.free()
		return null
	for c in wmi.get_children():
		if c is MeshInstance3D:
			var bb: AABB = (c as MeshInstance3D).transform * (c as MeshInstance3D).mesh.get_aabb()
			pole.measure(bb.position.y, bb.end.y)
	skel.add_child(pole)
	if lgf != null:
		var aim: Vector3 = (lgf as Transform3D).origin + (lgf as Transform3D).basis.z.normalized() * float(wc.get("fist_thumb_over_m", 0.0)) + (lgf as Transform3D).basis.y.normalized() * float(wc.get("fist_thumb_toward_index_m", 0.0))
		var tip: Array = wc.get("fist_thumb_tip_m", [0.0, 0.0])
		var fist = load("res://scripts/fist_modifier.gd").new()
		_fit_fist(fist, skel, hs, wc, gk)
		if fist.setup(skel, lh, wc.get("fist_curl_deg", [70, 85, 60]), float(wc.get("fist_thumb_deg", 35)), float(wc.get("fist_thumb_base_deg", 0)), bool(wc.get("fist_thumb_wrap", false)), aim, lgf, float(wc.get("fist_tip_gap_m", 0.0)) / gk, Vector2(float(tip[0]), float(tip[1])) / gk):
			skel.add_child(fist)
			pole.left_fist = fist
		else:
			fist.free()
	return pole


## A second weapon in the left hand (look "off_weapon" and off_weapon_model, _length, _texture, _axis,
## _flip, _tint), held the way the right hand holds its own.
func _off_hand_weapon(skel: Skeleton3D, o: Dictionary, gk: float) -> void:
	var lh := _hand_bone(skel, false)
	var kind := str(o["off_weapon"])
	var node := weapon_node(kind, str(o.get("off_weapon_model", "")), float(o.get("off_weapon_length", 0.0)), str(o.get("off_weapon_texture", "")), int(o.get("off_weapon_axis", -1)), bool(o.get("off_weapon_flip", false)))
	if lh == -1 or node == null:
		return
	if str(o.get("off_weapon_tint", "")) != "":
		for tm in [node] + node.find_children("*", "MeshInstance3D", true, false):
			if tm is MeshInstance3D:
				_tint(tm, str(o["off_weapon_tint"]))
	var wc: Dictionary = cfg.get("weapons", {})
	var wkd: Dictionary = wc.get("kinds", {}).get(kind, {})
	var hs := _handle(skel, node, wkd, wc)
	var gf = _grip_frame(skel, lh, wkd, wc, gk, hs)
	if gf == null:   # a rig without fingers has nothing to hold it with
		node.free()
		return
	var att := BoneAttachment3D.new()
	att.bone_name = skel.get_bone_name(lh)
	skel.add_child(att)
	var holder := Node3D.new()
	att.add_child(holder)
	holder.add_child(node)
	skel.set_meta("off_weapon_node", node)
	var grip: Transform3D = gf
	holder.transform = grip
	# The left hand mirrors the right, so the weapon turns to lead with its edge there too.
	node.rotation.y = PI
	_left_fist(skel, lh, grip, wc, gk, hs)


## Closes the left hand round a handle (its grip frame), with the fist settings of data/art.json weapons.
func _left_fist(skel: Skeleton3D, lh: int, grip: Transform3D, wc: Dictionary, gk: float, handle := Vector2.ZERO) -> void:
	var aim = null
	if wc.has("fist_thumb_over_m"):
		aim = grip.origin + grip.basis.z.normalized() * float(wc["fist_thumb_over_m"]) + grip.basis.y.normalized() * float(wc.get("fist_thumb_toward_index_m", 0.0))
	var ttm: Array = wc.get("fist_thumb_tip_m", [0.0, 0.0])
	var fist = load("res://scripts/fist_modifier.gd").new()
	_fit_fist(fist, skel, handle, wc, gk)
	if fist.setup(skel, lh, wc.get("fist_curl_deg", [70, 85, 60]), float(wc.get("fist_thumb_deg", 35)), float(wc.get("fist_thumb_base_deg", 0)), bool(wc.get("fist_thumb_wrap", false)), aim, grip, float(wc.get("fist_tip_gap_m", 0.0)) / gk, Vector2(float(ttm[0]), float(ttm[1])) / gk):
		skel.add_child(fist)
	else:
		fist.free()


## A real weapon model for a weapon kind (sword, bow, staff ...), sized to its length in metres
## with its long side along the hand's Y axis and its grip (the end named in data) at the origin.
## Returns null when assets/weapons has nothing that matches.
## file (under assets/) picks one model, for items that name their own (look "weapon_model");
## length overrides the kind's length in metres. two_hand leaves room under the guard for the second fist.
func weapon_node(kind: String, file: String = "", length_over: float = 0.0, tex: String = "", axis: int = -1, flip_end: bool = false, two_hand: bool = false) -> Node3D:
	var wc: Dictionary = cfg.get("weapons", {})
	var spec: Dictionary = wc.get("kinds", {}).get(kind, {})
	if spec.is_empty():
		return null
	var path := ""
	if file != "" and (ResourceLoader.exists(ROOT + file.get_slice("#", 0)) or FileAccess.file_exists(ROOT + file.get_slice("#", 0))):
		path = ROOT + file
	var files: Array = []
	if path == "":
		# the crypt set weapons are only for the items that name them, the bosses' only for their bosses
		files = _files(ROOT + str(wc.get("folder", "weapons")), ["gltf", "glb"]).filter(func(f): return not f.contains("/" + SET_WEAPONS) and not f.contains("/" + BOSS_WEAPONS))
		if files.is_empty():
			return null
	for w in ([] if path != "" else spec.get("words", [kind])):
		for f in files:
			var low: String = f.get_file().get_basename().to_lower()
			var bad := false
			for sk in spec.get("skip", []):
				if low.contains(str(sk)):
					bad = true
			if low.contains(str(w)) and not bad:
				path = f
				break
		if path != "":
			break
	if path == "":
		return null
	var r := static_mesh(path)
	if r.is_empty():
		return null
	if path.begins_with(ROOT + SET_WEAPONS):
		var piece := _set_piece(r["mesh"], Basis.IDENTITY)
		if two_hand:
			_two_hand_size(piece.get_child(0), kind, path)
		return piece
	# Models built leaning (data/art.json weapons "align_long_axis") are first stood along their own length.
	for al in wc.get("align_long_axis", []):
		if path.ends_with(str(al)):
			r = _aligned_mesh(path, r)
	var handles: Dictionary = wc.get("align_axis", {})
	for ha in handles:
		if path.ends_with(str(ha)):
			r = _aligned_mesh(path, r, Vector3(handles[ha][0], handles[ha][1], handles[ha][2]))
	var bb: AABB = r["aabb"]
	var mi := MeshInstance3D.new()
	mi.mesh = r["mesh"]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# Turn the longest side to +Y (or the side named by look "weapon_axis", 0 x, 1 y, 2 z, as for a crossbow
	# whose limbs are wider than its stock is long).
	var ax := bb.get_longest_axis_index() if axis < 0 else axis
	var b := Basis.IDENTITY
	if ax == Vector3.AXIS_X:
		b = Basis(Vector3(0, 0, 1), PI / 2)
	elif ax == Vector3.AXIS_Z:
		b = Basis(Vector3(1, 0, 0), -PI / 2)
	var length := length_over if length_over > 0.0 else float(spec.get("length_m", 1.0))
	var k := length / maxf(bb.size[ax], 0.001)
	var rb: AABB = Transform3D(b, Vector3.ZERO) * bb
	# Thin side to Z, so a blade's flat faces the palm and its edge leads.
	if rb.size.x < rb.size.z:
		b = Basis(Vector3(0, 1, 0), PI / 2) * b
		rb = Transform3D(b, Vector3.ZERO) * bb
	# Which end is the handle? Find the widest slice along the length (crossguard for a
	# blade, head for an axe, mace, hammer or spear). Blades are held next to their widest
	# slice; everything else is held at the end away from it.
	var head_low := _widest_slice_low(r["mesh"], b, rb)
	var near_wide := bool(spec.get("grip_near_wide", kind in ["sword", "dagger"]))
	var handle_low: bool = head_low if near_wide else not head_low
	# look "weapon_flip" swaps the ends for a model the widest-slice guess gets wrong (a knife with no guard).
	if flip_end:
		handle_low = not handle_low
	if not handle_low:
		b = Basis(Vector3(1, 0, 0), PI) * b
		rb = Transform3D(b, Vector3.ZERO) * bb
	# The grip sits a set fraction from the handle end (0 = very end, 0.5 = middle, for a bow).
	var grip := float(spec.get("grip_at", 0.12))
	# Axes and the like: turn the head so it points the way the kind's "head_x" says (+1 or -1 along X,
	# the way the knuckles face), so the cutting edge leads instead of facing the wrist.
	# A one-edged model listed in data/art.json weapons "edge" says itself which way it cuts, in the file's
	# own directions; that beats the guess from where the head's weight lies.
	var cut := weapon_edge(path)
	if cut != Vector3.ZERO:
		if (b * cut).x > 0.0:
			b = Basis(Vector3(0, 1, 0), PI) * b
			rb = Transform3D(b, Vector3.ZERO) * bb
	elif spec.has("head_x"):
		var hc := _slice_center(r["mesh"], b, rb.position.y + rb.size.y * 0.7, rb.end.y)
		var gc := _slice_center(r["mesh"], b, rb.position.y, rb.position.y + rb.size.y * 0.4)
		if signf(hc.x - gc.x) != signf(float(spec["head_x"])) and absf(hc.x - gc.x) > rb.size.y * 0.02:
			b = Basis(Vector3(0, 1, 0), PI) * b
			rb = Transform3D(b, Vector3.ZERO) * bb
	# Hold the handle itself: the middle of the slice at the grip, not the middle of the whole model,
	# which an axe or mace head pulls off to one side (the hand then floats beside the handle).
	var gy := rb.position.y + grip * rb.size.y
	var sc := _slice_center(r["mesh"], b, gy - rb.size.y * 0.04, gy + rb.size.y * 0.04)
	var pivot := Vector3(sc.x, gy, sc.y)
	# Blades are held right under their guard. Handles differ too much in length for a set fraction: on a
	# long one it puts the fist on the pommel. The bosses' own weapons are fitted to their hands already.
	if spec.has("under_guard_m") and not path.begins_with(ROOT + BOSS_WEAPONS):
		var below := float(spec["under_guard_m"]) + (float(spec.get("two_hand_gap_m", 0.13)) if two_hand else 0.0)
		var hold = _under_guard(r["mesh"], b, rb, below / k, float(spec.get("end_min_m", 0.035)) / k)
		if hold != null:
			pivot = hold
	# Models made with the grip at their own origin (data/art.json weapons "grip_at_origin") are held there.
	for go in wc.get("grip_at_origin", []):
		if path.ends_with(str(go)):
			pivot = Vector3.ZERO
	mi.transform = Transform3D(b.scaled(Vector3(k, k, k)), -pivot * k)
	if two_hand:
		_two_hand_size(mi, kind, path)
	_tex_override(mi, tex)
	var holder := Node3D.new()
	holder.add_child(mi)
	holder.set_meta("file", path.trim_prefix(ROOT))
	return holder


var _big_cache := {}


## Makes a two-handed weapon wider, thicker and longer past the hands (data/art.json weapons "two_hand_size").
## The handle stays as it is, so the hands still close on it. The narrower the head, the more it widens.
func _two_hand_size(mi: MeshInstance3D, kind: String, path: String) -> void:
	var spec: Dictionary = cfg.get("weapons", {}).get("two_hand_size", {}).get("sword" if kind == "sword" else "pole", {})
	if spec.is_empty() or path.begins_with(ROOT + BOSS_WEAPONS):
		return
	for f in cfg["weapons"]["two_hand_size"].get("as_is", []):
		if path.ends_with(str(f)):
			return
	var key := "%s|%s|%s" % [path, kind == "sword", mi.transform]
	if not _big_cache.has(key):
		_big_cache[key] = _bigger_mesh(mi.mesh, mi.transform, spec, path.begins_with(ROOT + SET_WEAPONS))
	mi.mesh = _big_cache[key]


func _bigger_mesh(mesh: Mesh, xf: Transform3D, spec: Dictionary, own_size: bool) -> ArrayMesh:
	var back := xf.affine_inverse()
	var top := (xf * mesh.get_aabb()).end.y
	# Where the handle ends and the full width begins, metres above the fist.
	var from := top * float(spec.get("from", 0.0))
	var full := top * float(spec.get("full", 0.0))
	if spec.has("guard_m"):
		var g := float(spec["set_guard_m"] if own_size else spec["guard_m"])
		from = g - 0.06
		full = g + 0.1
	var lo := 0.0
	var hi := 0.0
	for v in mesh.get_faces():
		var p := xf * v
		if p.y > full:
			lo = minf(lo, p.x)
			hi = maxf(hi, p.x)
	var narrow: Array = spec["narrow"]   # [head width in metres, times wider]
	var broad: Array = spec["broad"]
	var wide := remap(clampf(hi - lo, narrow[0], broad[0]), narrow[0], broad[0], narrow[1], broad[1])
	var long := float(spec["longer"])
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL] if a[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		for i in vs.size():
			var p := xf * vs[i]
			var t := smoothstep(from, full, p.y)
			var by := Vector3(lerpf(1.0, wide, t), long if p.y > from else 1.0, lerpf(1.0, float(spec["thicker"]), t))
			if i < ns.size():
				ns[i] = (back.basis * ((xf.basis * ns[i]) / by)).normalized()
			vs[i] = back * Vector3(p.x * by.x, from + (p.y - from) * by.y, p.z * by.z)
		a[Mesh.ARRAY_VERTEX] = vs
		if not ns.is_empty():
			a[Mesh.ARRAY_NORMAL] = ns
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.surface_set_material(s, mesh.surface_get_material(s))
	return out


## Which way a one-edged weapon model cuts, in its file's own directions (data/art.json weapons "edge").
## Zero when it cuts both ways, or when its file isn't listed.
func weapon_edge(path: String) -> Vector3:
	var edges: Dictionary = cfg.get("weapons", {}).get("edge", {})
	for f in edges:
		if path.ends_with(str(f)):
			return Vector3(edges[f][0], edges[f][1], edges[f][2])
	return Vector3.ZERO


## The crypt set weapons and shields (assets/weapons/sets, made by its authoring/build_weapons.py) come at
## their real size, with the fist (or the forearm) at the origin, so nothing is measured or guessed. They
## share one material: the colours are in the mesh.
const SET_WEAPONS := "weapons/sets/"
const BOSS_WEAPONS := "weapons/bosses/"
var _set_mat: ShaderMaterial


func _set_piece(mesh: Mesh, b: Basis) -> Node3D:
	if _set_mat == null:
		_set_mat = ShaderMaterial.new()
		_set_mat.shader = load(ROOT + SET_WEAPONS + "set_weapon.gdshader")
		if char_style != null:
			char_style.set_look(_set_mat, "character")
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _set_mat
	mi.transform = Transform3D(b, Vector3.ZERO)
	var holder := Node3D.new()
	holder.add_child(mi)
	return holder


## A shield model for the forearm, in the code-made shield's frame: its face (thinnest side) toward +Y,
## its top toward -X (up the forearm, so a kite's point hangs toward the hand), and its longest side
## sized to size metres. flip turns it round when the model's front faces the other way.
func shield_model_node(file: String, size: float = 0.0, flip: bool = false, tex: String = "", tint: String = "") -> Node3D:
	if file == "" or not (ResourceLoader.exists(ROOT + file.get_slice("#", 0)) or FileAccess.file_exists(ROOT + file.get_slice("#", 0))):
		return null
	var r := static_mesh(ROOT + file)
	if r.is_empty():
		return null
	if file.begins_with(SET_WEAPONS):
		return _set_piece(r["mesh"], Basis(Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)))
	var bb: AABB = r["aabb"]
	var sz := size if size > 0.0 else float(cfg.get("characters", {}).get("shield_model_size", 0.8))
	var k := sz / maxf(bb.get_longest_axis_size(), 0.001)
	var sgn := -1.0 if flip else 1.0
	# Model axes: Y is the shield's height, Z its thickness, X its width.
	var b := Basis(Vector3(0, 0, -sgn), Vector3(-1, 0, 0), Vector3(0, sgn, 0))
	var mi := MeshInstance3D.new()
	mi.mesh = r["mesh"]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.transform = Transform3D(b.scaled(Vector3(k, k, k)), -(b * bb.get_center()) * k)
	_tex_override(mi, tex)
	_tint(mi, tint)
	var holder := Node3D.new()
	holder.add_child(mi)
	return holder


var _tex_mats := {}
var _aligned_cache := {}


## The mesh turned so the line between its two farthest points, or along when given, runs along +Y (for a
## staff modelled leaning).
func _aligned_mesh(key: String, r: Dictionary, along: Vector3 = Vector3.ZERO) -> Dictionary:
	if _aligned_cache.has(key):
		return _aligned_cache[key]
	var src: Mesh = r["mesh"]
	var pts := PackedVector3Array()
	for si in src.get_surface_count():
		pts.append_array(src.surface_get_arrays(si)[Mesh.ARRAY_VERTEX])
	if pts.size() < 2:
		return r
	var step := maxi(1, pts.size() / 400)
	var best := along if along != Vector3.ZERO else Vector3.UP
	var bl := 0.0
	for i in (range(0, pts.size(), step) if along == Vector3.ZERO else []):
		for j in range(i + step, pts.size(), step):
			var d := pts[i] - pts[j]
			if d.length_squared() > bl:
				bl = d.length_squared()
				best = d
	var dir := best.normalized()
	if dir.y < 0.0:
		dir = -dir
	var rot := Basis(Quaternion(dir, Vector3.UP))
	var out := ArrayMesh.new()
	var aabb := AABB()
	var first := true
	for si in src.get_surface_count():
		var arr: Array = src.surface_get_arrays(si)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in vs.size():
			vs[i] = rot * vs[i]
			if first:
				aabb = AABB(vs[i], Vector3.ZERO)
				first = false
			else:
				aabb = aabb.expand(vs[i])
		arr[Mesh.ARRAY_VERTEX] = vs
		if arr[Mesh.ARRAY_NORMAL] is PackedVector3Array:
			var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for i in ns.size():
				ns[i] = rot * ns[i]
			arr[Mesh.ARRAY_NORMAL] = ns
		# The normal map needs tangents, so they turn with the mesh.
		if arr[Mesh.ARRAY_TANGENT] is PackedFloat32Array:
			var ts: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
			for i in range(0, ts.size(), 4):
				var t := rot * Vector3(ts[i], ts[i + 1], ts[i + 2])
				ts[i] = t.x
				ts[i + 1] = t.y
				ts[i + 2] = t.z
			arr[Mesh.ARRAY_TANGENT] = ts
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(si, src.surface_get_material(si))
	var res := r.duplicate()
	res["mesh"] = out
	res["aabb"] = aabb
	_aligned_cache[key] = res
	return res


## Darkens or colours a model's own materials: tint is multiplied in, "" leaves them alone.
func _tint(mi: MeshInstance3D, tint: String) -> void:
	if tint == "":
		return
	for i in mi.mesh.get_surface_count():
		var m := mi.get_active_material(i) as BaseMaterial3D
		if m != null:
			m = m.duplicate()
			m.albedo_color *= Color(tint)
			mi.set_surface_override_material(i, m)


## Paints a model with one colour sheet (a pack that ships the same model in several colours).
func _tex_override(mi: MeshInstance3D, tex: String) -> void:
	if tex == "" or not ResourceLoader.exists(ROOT + tex):
		return
	if not _tex_mats.has(tex):
		var m := StandardMaterial3D.new()
		var t: Texture2D = load(ROOT + tex)
		m.albedo_texture = t
		m.roughness = 0.8
		# A tiny colour sheet (one flat colour per cell, as in the low-poly medieval weapons) paints its
		# blades near-white. Turn the pale grey cells into darker, shiny steel so blades read as metal.
		var img := t.get_image() if t != null else null
		if img != null and img.get_width() <= 16 and img.get_height() <= 16:
			img = img.duplicate()
			if img.is_compressed():
				img.decompress()
			img.convert(Image.FORMAT_RGBA8)
			var met := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8)
			var steel := false
			for y in img.get_height():
				for x in img.get_width():
					var c := img.get_pixel(x, y)
					if c.s < 0.12 and c.v > 0.7:
						img.set_pixel(x, y, Color(c.r * 0.74, c.g * 0.77, c.b * 0.82, c.a))
						met.set_pixel(x, y, Color(0.55, 0.42, 0.0))   # R metallic, G roughness
						steel = true
					else:
						met.set_pixel(x, y, Color(0.0, 0.8, 0.0))
			if steel:
				m.albedo_texture = ImageTexture.create_from_image(img)
				var mt := ImageTexture.create_from_image(met)
				m.metallic = 1.0
				m.metallic_texture = mt
				m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
				m.roughness = 1.0
				m.roughness_texture = mt
				m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
				m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		_tex_mats[tex] = m
	mi.material_override = _tex_mats[tex]


## True when the widest cross-section of the mesh (turned by b) is in its lower half.
## Middle (x, z) of the vertices whose height (after turning by b) lies between y0 and y1.
func _slice_center(mesh: Mesh, b: Basis, y0: float, y1: float) -> Vector2:
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for si in mesh.get_surface_count():
		var vs: PackedVector3Array = mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
		for v0 in vs:
			var v: Vector3 = b * v0
			if v.y >= y0 and v.y <= y1:
				lo = Vector2(minf(lo.x, v.x), minf(lo.y, v.z))
				hi = Vector2(maxf(hi.x, v.x), maxf(hi.y, v.z))
	if lo.x > hi.x:
		return Vector2.ZERO
	return (lo + hi) * 0.5


var _hold_cache := {}


## Where a fist closes on a blade's handle: below (model units) under the guard, but at least end_min from
## the handle's end, in the middle of the handle there. The blade points to +Y in b's frame. The guard is the
## widest cut in the lower part of the weapon, and its underside is where the cuts narrow to the handle.
## Null when no guard stands out.
func _under_guard(mesh: Mesh, b: Basis, rb: AABB, below: float, end_min: float):
	var key := "%d|%s|%.4f|%.4f" % [mesh.get_instance_id(), b, below, end_min]
	if _hold_cache.has(key):
		return _hold_cache[key]
	var tris := mesh.get_faces()
	for i in tris.size():
		tris[i] = b * tris[i]
	var cuts := 90
	var step := rb.size.y * 0.45 / cuts
	var pieces: Array = []   # per cut, [x from, x to] and z of every triangle it crosses
	for c in cuts:
		pieces.append([])
	for i in range(0, tris.size(), 3):
		var y0 := minf(tris[i].y, minf(tris[i + 1].y, tris[i + 2].y))
		var y1 := maxf(tris[i].y, maxf(tris[i + 1].y, tris[i + 2].y))
		for c in range(maxi(0, ceili((y0 - rb.position.y) / step - 0.5)), mini(cuts - 1, floori((y1 - rb.position.y) / step - 0.5)) + 1):
			var part := _cut_triangle(tris, i, rb.position.y + (c + 0.5) * step)
			if not part.is_empty():
				pieces[c].append(part)
	var width := PackedFloat32Array()
	for c in cuts:
		var w := _thickest_piece(pieces[c])
		width.append(0.0 if w.is_empty() else w[1] - w[0])
	# The end itself (a pommel's tip) tapers to nothing, so the handle's own width is read above it.
	var first := ceili(end_min / step)
	var peak := first
	for c in range(first, cuts):
		if width[c] > width[peak]:
			peak = c
	var thin := 1e9
	for c in range(first, peak):
		if width[c] > 0.0:
			thin = minf(thin, width[c])
	var wide := width[peak]
	var out = null
	if wide > thin * 1.3:
		var g := peak
		while g > first and width[g] > thin + (wide - thin) * 0.35:
			g -= 1
		# A guard that swells out of the handle starts lower: down to near the handle's usual width.
		var usual := width.slice(first, g + 1)
		usual.sort()
		while g > first and width[g] > usual[usual.size() / 2] * 1.6:
			g -= 1
		var y := maxf(rb.position.y + (g + 1) * step - below, rb.position.y + end_min)
		var mid := _handle_middle(tris, y)
		if mid != Vector2.INF:
			out = Vector3(mid.x, y, mid.y)
	_hold_cache[key] = out
	return out


## The middle (x, z) of the handle at height y.
func _handle_middle(tris: PackedVector3Array, y: float) -> Vector2:
	var parts: Array = []
	for i in range(0, tris.size(), 3):
		var part := _cut_triangle(tris, i, y)
		if not part.is_empty():
			parts.append(part)
	var best := _thickest_piece(parts)
	return Vector2.INF if best.is_empty() else Vector2((best[0] + best[1]) / 2.0, (best[2] + best[3]) / 2.0)


## Where the triangle starting at tris[i] crosses height y: [x from, x to, z from, z to], or empty.
func _cut_triangle(tris: PackedVector3Array, i: int, y: float) -> Array:
	var l := Vector2(1e9, 1e9)
	var h := Vector2(-1e9, -1e9)
	for e in 3:
		var p := tris[i + e]
		var q := tris[i + (e + 1) % 3]
		if (p.y > y) != (q.y > y):
			var v := p.lerp(q, (y - p.y) / (q.y - p.y))
			l = l.min(Vector2(v.x, v.z))
			h = h.max(Vector2(v.x, v.z))
	return [] if l.x > h.x else [l.x, h.x, l.y, h.y]


## A cut's triangles joined where they touch, and the widest piece of them: the handle, not the bow that
## guards the knuckles beside it.
func _thickest_piece(parts: Array) -> Array:
	parts.sort_custom(func(a, c): return a[0] < c[0])
	var best: Array = []
	var cur: Array = []
	for p in parts:
		if cur.is_empty() or p[0] > cur[1] + 1e-5:
			cur = p
		else:
			cur = [cur[0], maxf(cur[1], p[1]), minf(cur[2], p[2]), maxf(cur[3], p[3])]
		if best.is_empty() or cur[1] - cur[0] > best[1] - best[0]:
			best = cur
	return best


func _widest_slice_low(mesh: Mesh, b: Basis, rb: AABB) -> bool:
	if mesh == null or rb.size.y <= 0.0:
		return false
	var bins := 12
	var lo: Array = []
	var hi: Array = []
	for i in bins:
		lo.append(Vector2(1e9, 1e9))
		hi.append(Vector2(-1e9, -1e9))
	for si in mesh.get_surface_count():
		var arr: Array = mesh.surface_get_arrays(si)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for v0 in vs:
			var v: Vector3 = b * v0
			var t := clampi(int((v.y - rb.position.y) / rb.size.y * bins), 0, bins - 1)
			var a: Vector2 = lo[t]
			var c: Vector2 = hi[t]
			lo[t] = Vector2(minf(a.x, v.x), minf(a.y, v.z))
			hi[t] = Vector2(maxf(c.x, v.x), maxf(c.y, v.z))
	var best := 0
	var bw := -1.0
	for i in bins:
		var w: float = maxf((hi[i] as Vector2).x - (lo[i] as Vector2).x, (hi[i] as Vector2).y - (lo[i] as Vector2).y)
		if w > bw:
			bw = w
			best = i
	return best < bins / 2


## Reads a Wavefront .obj (with its usemtl names) into a mesh, since Godot can only open .obj files
## the editor has imported. Each material "MI_<Name>" looks for T_<Name>_BaseColor.png and
## T_<Name>_Normal.png beside the file (the Quaternius kits are laid out this way).
func _obj_mesh(path: String) -> ArrayMesh:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var vs := PackedVector3Array()
	var uvs := PackedVector2Array()
	var ns := PackedVector3Array()
	var tools: Dictionary = {}
	var order: Array = []
	var cur := "default"
	while not f.eof_reached():
		var l := f.get_line().strip_edges()
		if l.length() < 2:
			continue
		var p := l.split(" ", false)
		match p[0]:
			"v":
				vs.append(Vector3(p[1].to_float(), p[2].to_float(), p[3].to_float()))
			"vt":
				uvs.append(Vector2(p[1].to_float(), 1.0 - p[2].to_float()))
			"vn":
				ns.append(Vector3(p[1].to_float(), p[2].to_float(), p[3].to_float()))
			"usemtl":
				cur = p[1] if p.size() > 1 else "default"
			"f":
				if not tools.has(cur):
					var st0 := SurfaceTool.new()
					st0.begin(Mesh.PRIMITIVE_TRIANGLES)
					tools[cur] = st0
					order.append(cur)
				var st: SurfaceTool = tools[cur]
				var ids: Array = []
				for k in range(1, p.size()):
					ids.append(p[k].split("/"))
				# Fan out the polygon; Godot's front faces wind the other way from .obj.
				for k in range(1, ids.size() - 1):
					for c in [ids[0], ids[k + 1], ids[k]]:
						var cc: PackedStringArray = c
						if cc.size() > 2 and cc[2] != "":
							st.set_normal(ns[_obj_i(cc[2], ns.size())])
						if cc.size() > 1 and cc[1] != "":
							st.set_uv(uvs[_obj_i(cc[1], uvs.size())])
						st.add_vertex(vs[_obj_i(cc[0], vs.size())])
	if order.is_empty():
		return null
	var am := ArrayMesh.new()
	var dir := path.get_base_dir()
	for name in order:
		var st: SurfaceTool = tools[name]
		var m := _obj_material(str(name), dir)
		if m.normal_enabled:
			st.generate_tangents()
		st.commit(am)
		am.surface_set_material(am.get_surface_count() - 1, m)
	return am


func _obj_i(tok: String, n: int) -> int:
	var i := tok.to_int()
	return i - 1 if i > 0 else n + i


func _obj_material(name: String, dir: String) -> StandardMaterial3D:
	var key := "objmat:" + dir + ":" + name
	if _scene_cache.has(key):
		return _scene_cache[key]
	var base := name.trim_prefix("MI_").trim_suffix("_Vertex")
	var m := StandardMaterial3D.new()
	m.roughness = 0.75
	var ap := dir.path_join("T_" + base + "_BaseColor.png")
	var alb: Texture2D = _texture(ap) if FileAccess.file_exists(ap) else null
	if alb != null:
		m.albedo_texture = alb
	elif base.to_lower().contains("page"):
		m.albedo_color = Color("#d8c8a0")
	else:
		m.albedo_color = Color("#8a7a66")
	var np := dir.path_join("T_" + base + "_Normal.png")
	var nor: Texture2D = _texture(np) if FileAccess.file_exists(np) else null
	if nor != null:
		m.normal_enabled = true
		m.normal_texture = nor
	_scene_cache[key] = m
	return m


func _own_players(n: Node) -> Array:
	var out: Array = []
	_players(n, out)
	return out


func anim_name(role: String, mdl: Dictionary = {}) -> String:
	if mdl.has("roles"):
		return str((mdl["roles"] as Dictionary).get(role, ""))
	return str(_anim_names.get(role, ""))


func _own_meshes(n: Node) -> Array:
	var out: Array = []
	_mesh_instances(n, out)
	return out


## A four-legged animal with its own clips (art.json "animals": file, height_m, yaw_deg, clips),
## or {} when none is set up. Returns a "rigged" model, so the shared walk, attack, hit and death
## code drives it. Clip names match on the part after the last "|", ignoring case.
func make_animal(kind: String, o: Dictionary) -> Dictionary:
	var spec: Dictionary = cfg.get("animals", {}).get("kinds", {}).get(kind, {})
	if spec.is_empty() or not ResourceLoader.exists(ROOT + str(spec.get("file", ""))):
		return {}
	var model := _scene(ROOT + str(spec["file"]))
	if model == null:
		return {}
	var players: Array = []
	_players(model, players)
	# A model with no clips stands still (kind "prop"), for example an unrigged chicken.
	var ap: AnimationPlayer = players[0] if not players.is_empty() else null
	var roles := {}
	for role in (spec.get("clips", {}) if ap != null else {}):
		var cut = spec["clips"][role]      # a name, or part of a clip: {"clip", "from", "to"} in seconds
		var want := str(cut["clip"] if cut is Dictionary else cut).to_lower()
		for n in ap.get_animation_list():
			var low := String(n).to_lower()
			if low.get_slice("|", low.get_slice_count("|") - 1) == want:
				roles[role] = _part_of(ap, String(n), float(cut["from"]), float(cut["to"])) if cut is Dictionary else String(n)
				break
	if ap != null and o.has("_boss"):   # a boss's moves and poses from the same clips (scripts/boss_model.gd)
		var br := BossModel.roles({}, o["_boss"])
		for role in br:
			for n in ap.get_animation_list():
				if String(n).get_slice("|", String(n).get_slice_count("|") - 1).to_lower() == str(br[role]).to_lower():
					roles[role] = String(n)
					if String(role).begins_with("pose_"):
						ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
					break
	# A model with only a walk clip (the war boar) gets idle, run, attack, hit and death made here.
	if ap != null and spec.has("synth"):
		_synth_clips(ap, model, spec, kind, roles)
	if ap != null:
		_even_scale(ap, roles)
	for lr in ["idle", "walk", "run"]:
		if roles.has(lr):
			ap.get_animation(roles[lr]).loop_mode = Animation.LOOP_LINEAR
	for nr in ["attack", "death", "hit"]:
		if roles.has(nr):
			ap.get_animation(roles[nr]).loop_mode = Animation.LOOP_NONE
	var root := Node3D.new()
	var holder := Node3D.new()
	holder.name = "Holder"
	root.add_child(holder)
	holder.add_child(model)
	var aabb := AABB()
	var first := true
	var all: Array = []
	_mesh_instances(model, all)
	var moves := str(o.get("moves", ""))    # a goblin of Sourroot Camp: at peace, so without the dagger
	for sn in spec.get("show_nodes", []) if moves == "" else []:   # parts a model hides by default, e.g. the goblin's dagger
		var hn := model.find_child(str(sn), true, false)
		if hn is Node3D:
			(hn as Node3D).visible = true
	var shapes: Dictionary = spec.get("blend_shapes", {})
	var retex: Dictionary = spec.get("retexture", {})
	var remesh: Dictionary = spec.get("remesh", {})
	for mi0 in all:
		var mi: MeshInstance3D = mi0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var new_mesh := _new_body(mi, remesh)
		if new_mesh != null:   # the model's own mesh, resculpted
			var old_mat := mi.get_active_material(0)
			mi.mesh = new_mesh
			mi.set_surface_override_material(0, old_mat)
			# A rig stored at 1/100 size (the goblin's) would make Godot draw the far version up close.
			mi.lod_bias = clampf(1.0 / maxf(_xf_to(mi, holder).basis.get_scale().x, 0.001), 1.0, 100.0)
			_wear_gear(mi, spec, o)
		if spec.get("part_tint", {}).has(String(mi.name)):   # e.g. the goblin's dagger, dulled and stained
			var pm := _tint_mat(kind, mi, Color(str(spec["part_tint"][String(mi.name)])))
			if pm != null:
				mi.set_surface_override_material(0, pm)
		if retex.has(String(mi.name)):   # e.g. the goblin's colour map, re-graded to sit with the rest of the art
			var rm := _retex_mat(kind, mi, ROOT + str(retex[String(mi.name)]), spec)
			if rm != null:
				mi.set_surface_override_material(0, rm)
		for bs in shapes:   # e.g. the goblin's WeaponGrip, which closes its hand round the dagger
			var bi := mi.find_blend_shape_by_name(StringName(bs))
			if bi >= 0:
				mi.set_blend_shape_value(bi, float(shapes[bs]) if moves == "" or GoblinMoves.TOOLS.has(moves) else 0.0)
		var bb := _xf_to(mi, holder) * _skin_offset(mi) * mi.mesh.get_aabb()
		aabb = bb if first else aabb.merge(bb)
		first = false
	var h := aabb.size.y if not first else 1.0
	var s := float(spec.get("height_m", 1.0)) / maxf(h, 0.01)
	holder.scale = Vector3.ONE * s
	holder.position.y = -aabb.position.y * s
	holder.rotation.y = deg_to_rad(float(spec.get("yaw_deg", 0.0)))
	root.scale = Vector3.ONE * float(o.get("scale", 1.0))
	var set_name := kind
	if ap != null and moves != "":
		for sk: Skeleton3D in model.find_children("*", "Skeleton3D", true, false):
			var unit: float = _xf_to(sk, holder).basis.get_scale().x * s * root.scale.x
			var clip := GoblinMoves.give(ap, sk, roles["idle"], moves, float(o.get("seat", 0.0)), unit)
			if clip != "":
				roles["rest"] = roles["idle"]      # what they do while they talk (main.gd _npc_attention)
				roles["idle"] = clip
				set_name = "camp_" + moves
			if GoblinMoves.TOOLS.has(moves):
				GoblinMoves.new().hold(sk, root, moves)
	# Every other horse grazes whenever it is standing.
	var every := int(spec.get("graze_every", 0))
	if ap != null and every > 0 and roles.has("eat") and int(o.get("variant", 0)) % every == every - 1:
		ap.get_animation(roles["eat"]).loop_mode = Animation.LOOP_LINEAR
		roles["idle"] = roles["eat"]
	if ap != null and roles.has("idle"):
		ap.play(roles["idle"], -1, 1.0, false)
		# neighbours start at different moments, so they don't move as one
		var apart := 4.3 if spec.has("graze_every") else 0.37
		ap.seek(fmod(float(o.get("variant", 0)) * apart, maxf(ap.get_animation(roles["idle"]).length, 0.1)), true)
	# Callers that nod a "head" get a spare node, so the whole body doesn't tilt.
	var neck := Node3D.new()
	root.add_child(neck)
	if ap == null:
		return {"root": root, "body": holder, "head": neck, "kind": "prop"}
	var made := {"root": root, "body": holder, "head": neck, "kind": "rigged", "anim": ap, "cur": "", "act": "", "act_t": 0.0, "file": str(spec["file"]).get_file(), "roles": roles, "set": set_name}
	if spec.has("lead") and not o.has("_boss"):
		made["lead"] = float(spec["lead"])
	if bool(spec.get("gait", false)) and not o.has("_boss") and moves in ["", "idle"]:
		_give_gait(made, model, holder, ap, s)
	return made


## A piece of a clip as a clip of its own, made once. Returns its name.
func _part_of(ap: AnimationPlayer, from_clip: String, from: float, to: float) -> String:
	var lib_name := String(ap.get_animation_library_list()[0])
	var lib: AnimationLibrary = ap.get_animation_library(lib_name)
	var nm := "%s_part_%d" % [from_clip.get_file(), roundi(from * 100.0)]
	if not lib.has_animation(nm):
		var a: Animation = ap.get_animation(from_clip).duplicate(true)
		for t in a.get_track_count():
			var ends := []
			match a.track_get_type(t):
				Animation.TYPE_ROTATION_3D: ends = [a.rotation_track_interpolate(t, from), a.rotation_track_interpolate(t, to)]
				Animation.TYPE_POSITION_3D: ends = [a.position_track_interpolate(t, from), a.position_track_interpolate(t, to)]
				Animation.TYPE_SCALE_3D: ends = [a.scale_track_interpolate(t, from), a.scale_track_interpolate(t, to)]
				_: continue
			var kept := []
			for i in a.track_get_key_count(t):
				var at := a.track_get_key_time(t, i)
				if at > from + 0.001 and at < to - 0.001:
					kept.append([at - from, a.track_get_key_value(t, i)])
			while a.track_get_key_count(t) > 0:
				a.track_remove_key(t, a.track_get_key_count(t) - 1)
			for k in [[0.0, ends[0]]] + kept + [[to - from, ends[1]]]:
				a.track_insert_key(t, k[0], k[1])
		a.length = to - from
		lib.add_animation(nm, a)
	return nm if lib_name == "" else lib_name + "/" + nm


## A creature on two legs with a person's bones (the orc, the goblin) gets a person's feet and weight (gait_modifier.gd,
## weight_modifier.gd).
func _give_gait(mdl: Dictionary, model: Node, holder: Node3D, ap: AnimationPlayer, size: float) -> void:
	var skel := _skeleton(model)
	if skel == null:
		return
	var gait = load("res://scripts/gait_modifier.gd").new()
	if not gait.setup(skel, ap, String(ap.get_node(ap.root_node).get_path_to(skel)), _xf_to(skel, holder).basis):
		gait.free()
		return
	skel.add_child(gait)
	skel.move_child(gait, 0)
	gait.set_meta("size", size * _xf_to(skel, holder).basis.get_scale().x)      # the goblin's bones are in centimetres
	var weight = load("res://scripts/weight_modifier.gd").new()
	weight.gait = gait
	skel.add_child(weight)
	skel.move_child(weight, 1)
	mdl["gait"] = gait
	mdl["weight"] = weight
	(mdl["roles"] as Dictionary).erase("hit")      # the weight jolts it instead, without breaking off its step or its swing


var _moved := {}


## A "remesh" entry's body for this mesh: a whole new mesh, or for "..._moves.res" (models whose licence
## doesn't let a changed copy be passed on) the model's own mesh with every point moved. null keeps the old one.
func _new_body(mi: MeshInstance3D, remesh: Dictionary) -> Mesh:
	var file := str(remesh.get(String(mi.name), ""))
	if file == "" or not ResourceLoader.exists(ROOT + file):
		return null
	if not file.ends_with("_moves.res"):
		return load(ROOT + file)
	if _moved.has(file):
		return _moved[file]
	_moved[file] = null
	var moves: ArrayMesh = load(ROOT + file)
	var a := mi.mesh.surface_get_arrays(0)
	var pts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var m := moves.surface_get_arrays(0)
	var off: PackedVector3Array = m[Mesh.ARRAY_VERTEX]
	var sum := Vector3.ZERO
	for i in pts.size():
		sum += pts[i] * float(i % 97)
	if off.size() != pts.size() or sum.distance_to(moves.get_meta("check", Vector3.INF)) > 1.0:
		push_warning("%s was made for another import of its model; run art-src/beasts again" % file)
		return null
	for i in pts.size():
		pts[i] += off[i]
	a[Mesh.ARRAY_VERTEX] = pts
	a[Mesh.ARRAY_NORMAL] = m[Mesh.ARRAY_NORMAL]
	a[Mesh.ARRAY_TANGENT] = null
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], moves.get_meta("lods", {}))
	_moved[file] = out
	return out


var _gear_mat: StandardMaterial3D


## Gear made for a "remesh" body, moved by the same bones: every piece in the kind's "gear", plus the
## "extras" a creature asks for by name in data/enemies.json ("wear": ["crown"]).
func _wear_gear(body: MeshInstance3D, spec: Dictionary, o: Dictionary) -> void:
	var files: Array = spec.get("gear", []).duplicate()
	for w in o.get("wear", []):
		if spec.get("extras", {}).has(w):
			files.append(spec["extras"][w])
	if _gear_mat == null:
		_gear_mat = StandardMaterial3D.new()
		_gear_mat.vertex_color_use_as_albedo = true
		_gear_mat.roughness = 0.9
		_gear_mat.cull_mode = BaseMaterial3D.CULL_DISABLED   # torn cloth shows both sides
	for f in files:
		var m = load(ROOT + str(f)) if ResourceLoader.exists(ROOT + str(f)) else null
		if m == null:
			continue
		var g := MeshInstance3D.new()
		g.name = str(f).get_file().get_basename()
		g.mesh = m
		g.skin = body.skin
		g.lod_bias = body.lod_bias
		g.transform = body.transform
		g.set_surface_override_material(0, _gear_mat)
		body.get_parent().add_child(g)
		g.skeleton = body.skeleton


var _retex_cache := {}


## The part's own material multiplied by a colour and made rough, one shared copy per kind.
func _tint_mat(kind: String, mi: MeshInstance3D, c: Color) -> Material:
	var key := kind + ":tint:" + String(mi.name)
	if not _retex_cache.has(key):
		var nm: BaseMaterial3D = null
		if mi.get_active_material(0) is BaseMaterial3D:
			nm = mi.get_active_material(0).duplicate()
			nm.albedo_color *= c
			nm.metallic *= 0.4
			nm.roughness = maxf(nm.roughness, 0.8)
		_retex_cache[key] = nm
	return _retex_cache[key]


## One shared material per kind for a "retexture" entry: the model's own material with its colour
## map swapped (and "roughness" if the spec gives one), so every goblin uses the same copy.
func _retex_mat(kind: String, mi: MeshInstance3D, path: String, spec: Dictionary) -> Material:
	var key := kind + ":" + String(mi.name)
	if _retex_cache.has(key):
		return _retex_cache[key]
	var base = mi.get_active_material(0)
	var t := _texture(path)
	var out: Material = null
	if base is BaseMaterial3D and t != null:
		var nm: BaseMaterial3D = base.duplicate()
		nm.albedo_texture = t
		if spec.has("roughness"):
			nm.roughness = float(spec["roughness"])
		if spec.get("painted", false):   # the new colour map holds all the detail; the old bump and shine maps don't fit it
			nm.normal_enabled = false
			nm.roughness_texture = null
			nm.metallic_texture = null
			nm.metallic = 0.0
			nm.ao_enabled = false
		var glow: Dictionary = spec.get("glow", {}).get(String(mi.name), {})   # e.g. the goblin's eyes
		if not glow.is_empty():
			nm.emission_enabled = true
			nm.emission_texture = _texture(ROOT + str(glow["map"]))
			nm.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			nm.emission = Color(str(glow["color"]))
			nm.emission_energy_multiplier = float(glow.get("energy", 1.0))
		out = nm
	_retex_cache[key] = out
	return out


## Where a skinned mesh really draws, relative to its node: bone rest times bind pose. Most models
## have this as identity, but some (the war boar) bind with an offset, which sank them into the ground.
func _skin_offset(mi: MeshInstance3D) -> Transform3D:
	if mi.skin == null or mi.skin.get_bind_count() == 0:
		return Transform3D()
	var sk := mi.get_node_or_null(mi.skeleton) as Skeleton3D
	if sk == null:
		return Transform3D()
	var b := mi.skin.get_bind_bone(0)   # skins name their bones or number them (the goblin's are numbered)
	if String(mi.skin.get_bind_name(0)) != "":
		b = sk.find_bone(mi.skin.get_bind_name(0))
	if b < 0:
		return Transform3D()
	return sk.get_bone_global_rest(b) * mi.skin.get_bind_pose(0)


## Some clips resize the whole body through one bone (the goblin's idle grew it by 18%, so it swelled
## each time it stopped walking). Takes that size out of the clips a creature uses, once per clip.
func _even_scale(ap: AnimationPlayer, roles: Dictionary) -> void:
	for r in roles:
		var a := ap.get_animation(roles[r])
		for t in a.get_track_count():
			if a.track_get_type(t) != Animation.TYPE_SCALE_3D or a.track_get_key_count(t) == 0:
				continue
			var k: Vector3 = a.track_get_key_value(t, 0)
			if absf(k.x - 1.0) < 0.02 or absf(k.x - k.y) > 0.01 or absf(k.x - k.z) > 0.01:
				continue
			for i in a.track_get_key_count(t):
				a.track_set_key_value(t, i, (a.track_get_key_value(t, i) as Vector3) / k.x)
			var pt := a.find_track(a.track_get_path(t), Animation.TYPE_POSITION_3D)
			for i in (a.track_get_key_count(pt) if pt >= 0 else 0):
				a.track_set_key_value(pt, i, (a.track_get_key_value(pt, i) as Vector3) / k.x)


var _synth_cache := {}


## Makes the clips a four-legged model lacks from its skeleton (green-area thread). spec["synth"] names
## bones by part of their name: spine, head, tail, front (front-leg prefix), back (back-leg prefix), root.
## Moves: idle (breathing, sniffing, tail flick), run (the walk sped up), attack (head down, then a tusk
## toss and a lunge), hit (a flinch) and death (legs give way, it rolls onto its side).
func _synth_clips(ap: AnimationPlayer, model: Node, spec: Dictionary, kind: String, roles: Dictionary) -> void:
	var lib: AnimationLibrary = ap.get_animation_library("")
	if not _synth_cache.has(kind):
		var skel := _skeleton(model)
		if skel == null or not roles.has("walk"):
			return
		_synth_cache[kind] = _make_synth(ap.get_animation(roles["walk"]), skel, spec.get("synth", {}))
	var made: Dictionary = _synth_cache[kind]
	for role in made:
		if roles.has(role):
			continue
		var nm: String = "syn_" + role
		if not lib.has_animation(nm):
			lib.add_animation(nm, made[role])
		roles[role] = nm


func _make_synth(walk: Animation, skel: Skeleton3D, sy: Dictionary) -> Dictionary:
	var prefix := String(walk.track_get_path(0)).get_slice(":", 0)
	var parts := {}
	for b in skel.get_bone_count():
		var low := skel.get_bone_name(b).to_lower()
		for key in ["spine", "head", "tail", "front", "back", "root"]:
			var w := str(sy.get(key, key)).to_lower()
			if low.contains(w):
				if not parts.has(key):
					parts[key] = []
				parts[key].append(b)
	var bone := func(key: String, i: int) -> int:
		var l: Array = parts.get(key, [])
		return l[clampi(i, 0, l.size() - 1)] if not l.is_empty() else -1
	var root_b: int = bone.call("root", 0)
	var head_b: int = bone.call("head", 0)
	var spine_last: int = bone.call("spine", 2)
	var spine_mid: int = bone.call("spine", 1)
	var tail_b: int = bone.call("tail", 0)
	# Leg bones: the first two joints of each leg ("..._Limb_0", "..._Limb_1").
	# A spec may list the leg bones itself ("front_legs", "back_legs": upper joints of each leg).
	var legs := {"front": [], "back": []}
	for side in ["front", "back"]:
		if sy.has(side + "_legs"):
			for nm in sy[side + "_legs"]:
				var bi := skel.find_bone(str(nm))
				if bi >= 0:
					legs[side].append(bi)
			continue
		for b in parts.get(side, []):
			var nm := skel.get_bone_name(b).to_lower()
			if nm.ends_with("_0") or nm.ends_with("_1"):
				legs[side].append(b)
	var h: float = absf(skel.get_bone_global_rest(bone.call("spine", 0)).origin.y - skel.get_bone_global_rest(root_b).origin.y)
	var out := {}
	# idle: 3 s loop
	out["idle"] = _synth_anim(skel, prefix, 3.0, [
		[spine_mid, Vector3.RIGHT, [[0, 0], [0.75, 1.5], [1.5, 0], [2.25, -1.2], [3.0, 0]]],
		[head_b, Vector3.RIGHT, [[0, 0], [0.9, 9], [1.6, 7], [2.3, -3], [3.0, 0]]],
		[head_b, Vector3.UP, [[0, 0], [1.2, 9], [2.0, -5], [3.0, 0]]],
		[tail_b, Vector3.UP, [[0, 0], [0.4, 22], [0.8, -18], [1.2, 0], [3.0, 0]]],
	], [])
	# run: the walk played 2.2 times faster
	var run := walk.duplicate(true) as Animation
	var k := 1.0 / float(sy.get("run_speed", 2.2))
	for t in run.get_track_count():
		for i in range(run.track_get_key_count(t) - 1, -1, -1):
			var tm := run.track_get_key_time(t, i)
			var v = run.track_get_key_value(t, i)
			run.track_remove_key(t, i)
			run.track_insert_key(t, tm * k, v)
	run.length = walk.length * k
	out["run"] = run
	# attack: 0.9 s, head down, tusk toss up, lunge forward
	var att: Array = [
		[head_b, Vector3.RIGHT, [[0, 0], [0.3, 24], [0.5, -30], [0.9, 0]]],
		[spine_last, Vector3.RIGHT, [[0, 0], [0.3, 7], [0.5, -9], [0.9, 0]]],
	]
	for b in legs["front"]:
		att.append([b, Vector3.RIGHT, [[0, 0], [0.3, 8], [0.5, -18], [0.9, 0]]])
	out["attack"] = _synth_anim(skel, prefix, 0.9, att, [[root_b, [[0, Vector3.ZERO], [0.3, Vector3(0, -0.015, -0.03) * h], [0.5, Vector3(0, 0.01, 0.12) * h], [0.9, Vector3.ZERO]]]])
	# hit: 0.45 s flinch
	out["hit"] = _synth_anim(skel, prefix, 0.45, [
		[spine_mid, Vector3.BACK, [[0, 0], [0.1, 12], [0.45, 0]]],
		[head_b, Vector3.RIGHT, [[0, 0], [0.1, -22], [0.45, 0]]],
		[tail_b, Vector3.RIGHT, [[0, 0], [0.1, -25], [0.45, 0]]],
	], [[root_b, [[0, Vector3.ZERO], [0.1, Vector3(0.03, 0, -0.04) * h], [0.45, Vector3.ZERO]]]])
	# death: 1.1 s, legs give way, then it rolls onto its side and lies still. "death_lift" (in body
	# heights) raises the rolled body so a wide animal doesn't sink into the ground.
	var lift := float(sy.get("death_lift", 0.3))
	var dth: Array = [
		[root_b, Vector3.BACK, [[0, 0], [0.35, 6], [1.0, 84], [1.1, 82]]],
		[head_b, Vector3.RIGHT, [[0, 0], [0.4, 18], [1.1, 10]]],
		[tail_b, Vector3.RIGHT, [[0, 0], [1.1, 30]]],
	]
	for b in legs["front"]:
		dth.append([b, Vector3.RIGHT, [[0, 0], [0.35, 25], [1.1, -20]]])
	for b in legs["back"]:
		dth.append([b, Vector3.RIGHT, [[0, 0], [0.35, -25], [1.1, 20]]])
	out["death"] = _synth_anim(skel, prefix, 1.1, dth, [[root_b, [[0, Vector3.ZERO], [0.35, Vector3(0, -0.12, 0) * h], [1.0, Vector3(0.9, lift + 0.03, 0) * h], [1.1, Vector3(0.9, lift, 0) * h]]]])
	return out


## One clip: every bone held at rest, plus rotations (degrees about a skeleton-space axis, turning the
## bone about its own joint) and root offsets (skeleton-space).
func _synth_anim(skel: Skeleton3D, prefix: String, length: float, rots: Array, moves: Array) -> Animation:
	var a := Animation.new()
	a.length = length
	var by_bone := {}
	for r in rots:
		if int(r[0]) < 0:
			continue
		if not by_bone.has(r[0]):
			by_bone[r[0]] = []
		by_bone[r[0]].append(r)
	for b in skel.get_bone_count():
		var path := NodePath(prefix + ":" + skel.get_bone_name(b))
		var rest := skel.get_bone_rest(b)
		var t := a.add_track(Animation.TYPE_ROTATION_3D)
		a.track_set_path(t, path)
		var times := {0.0: true}
		for r in by_bone.get(b, []):
			for kf in r[2]:
				times[float(kf[0])] = true
		var keys := times.keys()
		keys.sort()
		var pb := Basis()
		if skel.get_bone_parent(b) >= 0:
			pb = skel.get_bone_global_rest(skel.get_bone_parent(b)).basis.orthonormalized()
		for tm in keys:
			var q := rest.basis.get_rotation_quaternion()
			for r in by_bone.get(b, []):
				var deg := _lerp_keys(r[2], tm)
				var g := Basis(Vector3(r[1]).normalized(), deg_to_rad(deg))
				q = (pb.inverse() * g * pb).get_rotation_quaternion() * q
			a.rotation_track_insert_key(t, tm, q.normalized())
		var pos := []
		for m in moves:
			if int(m[0]) == b:
				pos = m[1]
		var pt := a.add_track(Animation.TYPE_POSITION_3D)
		a.track_set_path(pt, path)
		if pos.is_empty():
			a.position_track_insert_key(pt, 0.0, rest.origin)
		else:
			var pbi := Basis()
			if skel.get_bone_parent(b) >= 0:
				pbi = skel.get_bone_global_rest(skel.get_bone_parent(b)).basis.inverse()
			for kf in pos:
				a.position_track_insert_key(pt, float(kf[0]), rest.origin + pbi * Vector3(kf[1]))
	return a


func _lerp_keys(kfs: Array, tm: float) -> float:
	if tm <= float(kfs[0][0]):
		return float(kfs[0][1])
	for i in range(1, kfs.size()):
		if tm <= float(kfs[i][0]):
			var t0 := float(kfs[i - 1][0])
			var t1 := float(kfs[i][0])
			var u := (tm - t0) / maxf(t1 - t0, 0.0001)
			u = u * u * (3.0 - 2.0 * u)
			return lerpf(float(kfs[i - 1][1]), float(kfs[i][1]), u)
	return float(kfs[-1][1])


## A monster from assets/monsters (skeleton, lycan ...) on the shared animations, or {} when none fits.
## Shortens both hands (palm and fingers) to k of their length, by moving the finger joints' rest
## toward the wrist. The Mixamo ghoul's hands are claws a third of a metre long, too long to close
## round a sword handle; the moves only turn the finger bones, so they still play.
func _shorten_hands(skel: Skeleton3D, k: float) -> void:
	for right in [true, false]:
		var hb := _hand_bone(skel, right)
		if hb == -1:
			continue
		for c in _all_children(skel, hb):
			var r := skel.get_bone_rest(c)
			r.origin *= k
			skel.set_bone_rest(c, r)
			skel.set_bone_pose_position(c, r.origin)


func make_monster(kind: String, o: Dictionary, proc: Dictionary) -> Dictionary:
	var spec: Dictionary = cfg.get("monsters", {}).get("kinds", {}).get(kind, {})
	if spec.is_empty():
		return {}
	if spec.has("file") and ResourceLoader.exists(ROOT + str(spec["file"])):
		var om := o.duplicate()
		om["_path"] = ROOT + str(spec["file"])
		om["_height"] = float(spec.get("height_m", 1.8))
		om["_set"] = str(spec.get("set", "base"))
		if spec.has("weapon"):
			om["weapon"] = str(spec["weapon"])
		if o.has("_boss"):   # a boss's own clips, moves and poses over the kind's (scripts/boss_model.gd)
			var bs := "boss:" + str(o.get("boss_look", ""))
			if not _set_roles.has(bs):
				_set_roles[bs] = BossModel.roles(_roles_for(om["_set"]), o["_boss"])
			om["_set"] = bs
			om["weapon"] = str(o["_boss"].get("held", {}).get("weapon", om.get("weapon", "")))
		if spec.has("hand_scale"):
			om["_hand_scale"] = float(spec["hand_scale"])
		if spec.has("grip"):
			om["_grip"] = spec["grip"]
		var mc := make_character(om, proc)
		if spec.has("body") and not mc.is_empty():   # a rig with no mesh: skeleton_model.gd puts the body on
			(mc["root"] as Node3D).set_meta("bone_body", ROOT + str(spec["body"]))
		# A monster whose textures sit beside it (art.json "material": albedo, normal, orm).
		var mt := _monster_material(spec.get("material", {}))
		if mt != null and not mc.is_empty():
			var all: Array = []
			_mesh_instances(mc["root"], all)
			for m0 in all:
				(m0 as MeshInstance3D).material_override = _nmap_safe(m0 as MeshInstance3D, mt)
		return mc
	if _monster_files.is_empty():
		return {}
	var hits: Array = []
	for p in _monster_files:
		var low: String = p.get_file().to_lower()
		for w in spec.get("words", [kind]):
			if low.contains(str(w)) and not hits.has(p):
				hits.append(p)
	if hits.is_empty():
		return {}
	var o2 := o.duplicate()
	o2["_path"] = hits[int(o.get("variant", 0)) % hits.size()]
	o2["_height"] = float(spec.get("height_m", 1.8))
	return make_character(o2, proc)


var _mon_mats := {}


func _monster_material(md: Dictionary) -> Material:
	if md.is_empty() or not ResourceLoader.exists(ROOT + str(md.get("albedo", ""))):
		return null
	var key := str(md)
	if _mon_mats.has(key):
		return _mon_mats[key]
	var m := ORMMaterial3D.new()
	m.albedo_texture = load(ROOT + str(md["albedo"]))
	if ResourceLoader.exists(ROOT + str(md.get("normal", ""))):
		m.normal_enabled = true
		m.normal_texture = load(ROOT + str(md["normal"]))
	if ResourceLoader.exists(ROOT + str(md.get("orm", ""))):
		m.orm_texture = load(ROOT + str(md["orm"]))
	else:
		m.roughness = 0.85
	_mon_mats[key] = m
	return m


## A dungeon prop mesh from assets/dungeon matched by the words in art.json, or {}.
func prop(kind: String) -> Dictionary:
	var words: Array = cfg.get("dungeon", {}).get("kinds", {}).get(kind, [])
	for w in words:
		for p in _dungeon_files:
			if p.get_file().to_lower().contains(str(w)):
				var r := static_mesh(p)
				if not r.is_empty():
					return r
	return {}
