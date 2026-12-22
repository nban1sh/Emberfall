extends RefCounted
## Joins the many small, still pieces of the outdoor world (ruin blocks, flagstones, house walls,
## fences) into one mesh per material per map cell, so the graphics card gets a few hundred fewer
## things to draw each frame and again for every shadow map. The picture stays the same: every piece
## keeps its place, material and shadow setting. The original nodes stay too, without their mesh, so
## names, collision bodies and children still work.
##
## Pieces that move, animate, blend or are big enough to have lighter versions for distance are left
## alone. Call run() once, after the world is built and its collision shapes are fitted.

const CELL := 24.0            # metres; small enough that what is behind the camera is still skipped
const MAX_TRIS := 1500        # bigger pieces keep their own mesh, for its lighter far versions
const MAX_SIZE := 30.0        # and pieces longer than this (mountains, water, long fort walls)


## Joins pieces under root that lie at x < max_x (the crypt sits past it and opens floor by floor).
## moving: nodes the game turns, scales or hides later; they and everything under them are skipped.
## Returns [pieces joined, meshes made].
static func run(root: Node3D, max_x: float, moving: Array) -> Array:
	var skip := {}
	for n in moving:
		if n != null and is_instance_valid(n):
			skip[n] = true
	var found: Array = []
	_collect(root, Transform3D.IDENTITY, skip, max_x, found)
	var groups := {}
	for it in found:
		var mi: MeshInstance3D = it[0]
		var xf: Transform3D = it[1]
		var at: Vector3 = xf * mi.get_aabb().get_center()
		var cell := Vector2i(int(floor(at.x / CELL)), int(floor(at.z / CELL)))
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var m := mi.get_active_material(s)
			# Pieces with and without vertex colours can't share a mesh.
			var key := [m, mi.cast_shadow, cell, arr[Mesh.ARRAY_COLOR] != null, arr[Mesh.ARRAY_TANGENT] != null, arr[Mesh.ARRAY_TEX_UV] != null]
			if not groups.has(key):
				groups[key] = []
			groups[key].append([arr, xf, mi])
	# A group of one gains nothing, so a piece is only joined if every surface of it finds company.
	var alone := {}
	for key in groups:
		if groups[key].size() == 1:
			alone[groups[key][0][2]] = true
	var made := 0
	var joined := {}
	var shade := {}               # [cell, both sides] -> [vertices, indices] of all that casts a shadow there
	for key in groups:
		var parts: Array = groups[key].filter(func(p): return not alone.has(p[2]))
		if parts.is_empty():
			continue
		var out := MeshInstance3D.new()
		out.name = "Joined%d" % made
		out.mesh = _join(parts, key[3], key[4], key[5])
		out.material_override = key[0]
		if key[1] == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			# The sun and the torches don't care what a thing is made of, so all the materials in a
			# cell share one shadow mesh. Without it each material is drawn again for every shadow map.
			out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var sk := [key[2], _two_sided(key[0])]
			if not shade.has(sk):
				shade[sk] = [PackedVector3Array(), PackedInt32Array()]
			var arr := out.mesh.surface_get_arrays(0)
			var base: int = shade[sk][0].size()
			shade[sk][0].append_array(arr[Mesh.ARRAY_VERTEX])
			var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			for i in ix.size():
				ix[i] += base
			shade[sk][1].append_array(ix)
		else:
			out.cast_shadow = key[1]
		root.add_child(out)
		made += 1
		for p in parts:
			joined[p[2]] = true
	for sk in shade:
		root.add_child(shadow_mesh(shade[sk][0], shade[sk][1], sk[1]))
	for mi in joined:
		mi.mesh = null
	return [joined.size(), made]


static func _two_sided(m: Material) -> bool:
	if m is BaseMaterial3D:
		return (m as BaseMaterial3D).cull_mode != BaseMaterial3D.CULL_BACK
	return m is ShaderMaterial and (m as ShaderMaterial).shader.code.contains("cull_disabled")


## A mesh that is only drawn into shadow maps. indices may be empty (every three vertices a triangle).
static func shadow_mesh(v: PackedVector3Array, indices: PackedInt32Array, two_sided: bool = false) -> MeshInstance3D:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	if not indices.is_empty():
		arr[Mesh.ARRAY_INDEX] = indices
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.name = "Shade"
	mi.mesh = am
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var m := StandardMaterial3D.new()
	if two_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	return mi


static func _collect(n: Node, xf: Transform3D, skip: Dictionary, max_x: float, out: Array) -> void:
	for c in n.get_children():
		if skip.has(c) or c is Skeleton3D or c is AnimationPlayer:
			continue
		var cx := xf
		if c is Node3D:
			if not (c as Node3D).visible:
				continue
			cx = xf * (c as Node3D).transform
			# Anything with its own animation is left whole.
			if c.get_children().any(func(k): return k is AnimationPlayer):
				continue
		if c is MeshInstance3D and _still(c, cx, max_x):
			out.append([c, cx])
		_collect(c, cx, skip, max_x, out)


static func _still(mi: MeshInstance3D, xf: Transform3D, max_x: float) -> bool:
	if mi.mesh == null or mi.skin != null or mi.get_script() != null or mi.visibility_range_end > 0.0:
		return false
	if mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).get_blend_shape_count() > 0:
		return false
	if xf.basis.determinant() <= 0.0 or not mi.transparency == 0.0 or mi.material_overlay != null:
		return false
	var box: AABB = xf * mi.get_aabb()
	if box.end.x >= max_x or maxf(box.size.x, box.size.z) > MAX_SIZE:
		return false
	var tris := 0
	for s in mi.mesh.get_surface_count():
		if mi.mesh is ArrayMesh:
			var am := mi.mesh as ArrayMesh
			if am.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				return false
			tris += maxi(am.surface_get_array_index_len(s), 0 if am.surface_get_array_index_len(s) > 0 else am.surface_get_array_len(s)) / 3
		var m := mi.get_active_material(s)
		if m is BaseMaterial3D:
			var bm := m as BaseMaterial3D
			if bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA or bm.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
				return false
			if (bm.uv1_triplanar and not bm.uv1_world_triplanar) or bm.next_pass != null:
				return false
		elif m is ShaderMaterial:
			# Only shaders that work from world positions look the same on a joined mesh.
			var code: String = (m as ShaderMaterial).shader.code
			if not code.contains("wpos") or code.contains("ALPHA") or code.contains("TIME"):
				return false
		else:
			return false
	return tris <= MAX_TRIS


static func _join(parts: Array, with_color: bool, with_tangent: bool, with_uv: bool) -> ArrayMesh:
	var v := PackedVector3Array()
	var nr := PackedVector3Array()
	var tg := PackedFloat32Array()
	var co := PackedColorArray()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	for p in parts:
		var a: Array = p[0]
		var xf: Transform3D = p[1]
		var base := v.size()
		var pv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		v.append_array(xf * pv)
		# Normals turn with the inverse transpose, so unevenly scaled pieces keep their shading.
		var nb := xf.basis.inverse().transposed()
		var pn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for i in pn.size():
			pn[i] = (nb * pn[i]).normalized()
		nr.append_array(pn)
		if with_tangent:
			var pt := PackedFloat32Array(a[Mesh.ARRAY_TANGENT])
			for i in range(0, pt.size(), 4):
				var t := (xf.basis * Vector3(pt[i], pt[i + 1], pt[i + 2])).normalized()
				pt[i] = t.x
				pt[i + 1] = t.y
				pt[i + 2] = t.z
			tg.append_array(pt)
		if with_color:
			co.append_array(a[Mesh.ARRAY_COLOR])
		if with_uv:
			uv.append_array(a[Mesh.ARRAY_TEX_UV])
		if a[Mesh.ARRAY_INDEX] != null:
			var pi: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			for i in pi.size():
				pi[i] += base
			ix.append_array(pi)
		else:
			for i in pv.size():
				ix.append(base + i)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nr
	if with_tangent:
		arr[Mesh.ARRAY_TANGENT] = tg
	if with_color:
		arr[Mesh.ARRAY_COLOR] = co
	if with_uv:
		arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = ix
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am
