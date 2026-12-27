extends RefCounted
## The crypt's painted flame (crypt_builder.gd _add_flame) as one mesh, for the many fires above ground: torches,
## candles, hearths and the lodge's fire pit. The crypt's own is five nodes, too many for seventy fires in view of
## each other. Every fire of a size shares its mesh, and all share two materials.

static var _meshes := {}
static var _glow: StandardMaterial3D


## A flame of s times a torch's size. pos is the middle of its lower half; main.gd flickers it by its scale.
static func make(wb, parent: Node3D, pos: Vector3, s: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Flame"
	mi.mesh = _mesh(wb.crypt_build, snappedf(s, 0.01))
	mi.position = pos - Vector3(0, 0.17 * s, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	wb.flames.append(mi)
	return mi


static func _mesh(cb, s: float) -> ArrayMesh:
	if _meshes.has(s):
		return _meshes[s]
	var sz := 0.75 * s if s <= 1.0 else maxf(0.75, 0.5 * s)   # a hearth's fire is wide, not three times as tall
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var at: Vector3 = [Vector3.ZERO, Vector3(-0.055, 0.06, 0.025), Vector3(0.015, 0.02, -0.015)][i]
		var big: Vector3 = [Vector3.ONE, Vector3(0.62, 0.72, 0.62), Vector3(0.42, 0.72, 0.42)][i]
		st.append_from(cb._flame_shape(i == 2), 0, Transform3D(Basis(Vector3.UP, i * 2.1).scaled_local(big * sz), at * sz))
	var mesh := st.commit()
	mesh.surface_set_material(0, cb._flame_shape_material(false))
	var q := QuadMesh.new()
	q.size = Vector2(0.45, 0.83) * sz
	q.center_offset = Vector3(0, q.size.y * 0.38, 0)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, q.get_mesh_arrays())
	mesh.surface_set_material(1, _glow_mat())
	_meshes[s] = mesh
	return mesh


## The soft light round a flame: a wide orange glow and a small pale one, in one picture.
static func _glow_mat() -> StandardMaterial3D:
	if _glow != null:
		return _glow
	var img := Image.create(64, 96, false, Image.FORMAT_RGBA8)
	for y in 96:
		for x in 64:
			var p := Vector2((x + 0.5) / 64.0, (y + 0.5) / 96.0)
			var wide := clampf(p.distance_to(Vector2(0.5, 0.62)) / 0.5, 0.0, 1.0)
			var small := clampf(p.distance_to(Vector2(0.5, 0.68)) / 0.28, 0.0, 1.0)
			var c := Color(1.0, 0.58, 0.16).lerp(Color(1.0, 0.18, 0.02), wide) * (1.0 - wide) * 0.95
			c += Color(1.0, 0.96, 0.72).lerp(Color(1.0, 0.18, 0.02), small) * (1.0 - small)
			img.set_pixel(x, y, Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0), 1.0))
	_glow = StandardMaterial3D.new()
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glow.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	_glow.billboard_keep_scale = true
	_glow.albedo_texture = ImageTexture.create_from_image(img)
	_glow.disable_fog = true
	return _glow
