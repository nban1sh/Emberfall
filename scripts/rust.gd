extends RefCounted
## Rust for the crypt undead's weapons: blotches of brown and orange rust over the metal, made from
## noise in code (no texture files), the steel darkened and dulled. models.gd make_skeleton calls it
## on the weapon of every skeleton-family body.

static var _albedo: NoiseTexture2D
static var _mask: NoiseTexture2D
static var _overlay: StandardMaterial3D


static func _noise(seed_v: int, freq: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_v
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = 4
	return n


static func _textures() -> void:
	if _albedo != null:
		return
	# Rust colour: dark crust, flaking orange, a little bare pitted iron.
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 0.6, 1.0])
	g.colors = PackedColorArray([Color(0.16, 0.08, 0.04), Color(0.36, 0.17, 0.07), Color(0.55, 0.28, 0.1), Color(0.3, 0.27, 0.25)])
	_albedo = NoiseTexture2D.new()
	_albedo.width = 128
	_albedo.height = 128
	_albedo.seamless = true
	_albedo.noise = _noise(7, 0.06)
	_albedo.color_ramp = g
	# Where the rust lies: big patches, with clean steel between them.
	var gm := Gradient.new()
	gm.offsets = PackedFloat32Array([0.0, 0.42, 0.62, 1.0])
	gm.colors = PackedColorArray([Color(0, 0, 0), Color(0, 0, 0), Color(1, 1, 1), Color(1, 1, 1)])
	_mask = NoiseTexture2D.new()
	_mask.width = 128
	_mask.height = 128
	_mask.seamless = true
	_mask.noise = _noise(31, 0.035)
	_mask.color_ramp = gm


## A rusted copy of one surface's material. Standard materials get a rust detail layer; any other
## kind keeps its own look and gets the rust laid over it instead (rusted.overlay true).
static func _rusted(m: Material) -> StandardMaterial3D:
	if not (m is StandardMaterial3D):
		return null
	var r := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
	r.albedo_color = r.albedo_color * Color(0.72, 0.64, 0.58)
	r.metallic = r.metallic * 0.55
	r.roughness = maxf(r.roughness, 0.78)
	r.detail_enabled = true
	r.detail_albedo = _albedo
	r.detail_mask = _mask
	r.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	r.detail_uv_layer = BaseMaterial3D.DETAIL_UV_1
	return r


static func apply(weapon: Node) -> void:
	if weapon == null or weapon.has_meta("rusted"):
		return
	_textures()
	weapon.set_meta("rusted", true)
	var mis: Array = weapon.find_children("*", "MeshInstance3D", true, false)
	if weapon is MeshInstance3D:
		mis.append(weapon)
	for mi0 in mis:
		var mi: MeshInstance3D = mi0
		if mi.mesh == null:
			continue
		if mi.material_override != null:
			var r := _rusted(mi.material_override)
			if r != null:
				mi.material_override = r
				continue
		else:
			var done := true
			for s in mi.mesh.get_surface_count():
				var base: Material = mi.get_surface_override_material(s)
				if base == null:
					base = mi.mesh.surface_get_material(s)
				var r := _rusted(base) if base != null else null
				if r == null:
					done = false
					continue
				mi.set_surface_override_material(s, r)
			if done:
				continue
		# Not a standard material: lay the rust over it.
		if _overlay == null:
			_overlay = StandardMaterial3D.new()
			_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_overlay.albedo_texture = _albedo
			_overlay.albedo_color = Color(1, 1, 1, 0.75)
			_overlay.roughness = 0.9
			_overlay.uv1_triplanar = true
			_overlay.uv1_scale = Vector3(6, 6, 6)
		mi.material_overlay = _overlay
