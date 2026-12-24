## One shared look for characters, creatures and monsters from different art packs
## (source-art/STYLE-FIT.md): soft banded light, a soft rim, matte surfaces, a small colour lift.
## Settings live in data/art.json "char_style". Weapons and shields (anything held on a bone
## attachment) keep their own materials so metal still shines.
extends RefCounted

const SHADER := "res://assets/shaders/char_look.gdshader"
const SHADER_2S := "res://assets/shaders/char_look_2s.gdshader"
const LOOK_UNIFORMS := ["detail_blur", "band_count", "band_strength", "wrap", "rim_strength", "rim_power", "spec_strength"]

var cfg: Dictionary = {}
var _sh: Shader
var _sh2: Shader
var _cache := {}


func setup(art_cfg: Dictionary) -> void:
	cfg = art_cfg.get("char_style", {})
	if ResourceLoader.exists(SHADER):
		_sh = load(SHADER)
	if ResourceLoader.exists(SHADER_2S):
		_sh2 = load(SHADER_2S)


func enabled() -> bool:
	return bool(cfg.get("enabled", true)) and _sh != null


## Settings for one kind ("character", "animal" or "monster"): the shared ones, then the kind's own.
func _opts(kind: String) -> Dictionary:
	var o: Dictionary = cfg.duplicate()
	var pk: Dictionary = cfg.get("per_kind", {}).get(kind, {})
	for k in pk:
		o[k] = pk[k]
	return o


## look: extra settings for one creature, over the kind's.
func apply(root: Node, kind: String, look: Dictionary = {}) -> int:
	if root == null or not enabled():
		return 0
	var o := _opts(kind)
	if not look.is_empty():
		o.merge(look, true)
		kind += str(look.hash())   # its own copies of the materials
	if not bool(o.get("enabled", true)):
		return 0
	return _walk(root, o, kind)


func _walk(n: Node, o: Dictionary, kind: String) -> int:
	if n is BoneAttachment3D or n.has_meta("no_char_style"):
		return 0
	var done := 0
	if n is MeshInstance3D:
		done += _style_mesh(n, o, kind)
	for c in n.get_children():
		done += _walk(c, o, kind)
	return done


func _style_mesh(mi: MeshInstance3D, o: Dictionary, kind: String) -> int:
	if mi.mesh == null:
		return 0
	var done := 0
	for i in mi.mesh.get_surface_count():
		var m: Material = mi.get_surface_override_material(i)
		if m == null:
			m = mi.mesh.surface_get_material(i)
		if m == null:
			continue
		var has_tan: bool = (mi.mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_TANGENT) != 0 if mi.mesh is ArrayMesh else true
		var nm := _convert(m, o, kind, has_tan)
		if nm != null and nm != m:
			mi.set_surface_override_material(i, nm)
			done += 1
	return done


func _convert(m: Material, o: Dictionary, kind: String, has_tan: bool) -> Material:
	var key := [m.get_instance_id(), kind, has_tan]
	if _cache.has(key):
		return _cache[key]
	var out: Material = null
	if m is ShaderMaterial:
		# Shaders that already include the shared lighting (the modular armour) just get the settings.
		var sm: ShaderMaterial = m
		if sm.shader != null and sm.shader.code.contains("char_look.gdshaderinc"):
			out = sm.duplicate()
			_set_look(out, o)
	elif m is BaseMaterial3D:
		var b: BaseMaterial3D = m
		# Glass, glowing and see-through materials keep their own look.
		if b.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA or b.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS or b.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
			out = null
		else:
			var s := ShaderMaterial.new()
			s.shader = _sh2 if (b.cull_mode == BaseMaterial3D.CULL_DISABLED and _sh2 != null) else _sh
			s.set_shader_parameter("albedo_color", b.albedo_color)
			if b.albedo_texture != null:
				s.set_shader_parameter("albedo_tex", b.albedo_texture)
			s.set_shader_parameter("use_vertex_color", b.vertex_color_use_as_albedo)
			# A normal map on a mesh without tangents draws black, so only keep it with tangents.
			if b.normal_enabled and b.normal_texture != null and has_tan:
				s.set_shader_parameter("use_normal", true)
				s.set_shader_parameter("normal_tex", b.normal_texture)
				s.set_shader_parameter("normal_depth", b.normal_scale * float(o.get("normal_depth", 0.6)))
			if b.emission_enabled:
				s.set_shader_parameter("emission_color", Vector3(b.emission.r, b.emission.g, b.emission.b))
				s.set_shader_parameter("emission_energy", b.emission_energy_multiplier)
				if b.emission_texture != null:
					s.set_shader_parameter("emission_tex", b.emission_texture)
					s.set_shader_parameter("use_emission_tex", true)
			if b.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR or b.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_HASH:
				s.set_shader_parameter("use_alpha_cut", true)
				s.set_shader_parameter("alpha_cut", b.alpha_scissor_threshold)
			s.set_shader_parameter("uv1_scale", b.uv1_scale)
			s.set_shader_parameter("uv1_offset", b.uv1_offset)
			s.set_shader_parameter("base_rough", b.roughness)
			_set_look(s, o)
			out = s
	_cache[key] = out
	return out


## Gives one material the shared light settings, for shaders that include char_look.gdshaderinc.
func set_look(s: ShaderMaterial, kind: String) -> void:
	_set_look(s, _opts(kind))


func _set_look(s: ShaderMaterial, o: Dictionary) -> void:
	for k in LOOK_UNIFORMS:
		if o.has(k):
			s.set_shader_parameter(k, float(o[k]))
	if o.has("saturation"):
		s.set_shader_parameter("saturation", float(o["saturation"]))
	if o.has("lift"):
		s.set_shader_parameter("lift", float(o["lift"]))
	if o.has("rough_min"):
		s.set_shader_parameter("rough_min", float(o["rough_min"]))
	if o.has("tint"):
		var t: Array = o["tint"]
		s.set_shader_parameter("tint", Vector3(t[0], t[1], t[2]))
