extends Node3D
## Forgotten Sanctuary: five monumental standing stones, ritual paving,
## ruined forest architecture and the monumental approach to the Barrow.

const TAU := 2.0 * PI

var world
var wb
var root: Node3D

var stone_mat: Material
var paving_mat: Material
var moss_mat: StandardMaterial3D
var rune_mat: StandardMaterial3D
var dark_mat: StandardMaterial3D


func build(world_data, world_builder, parent: Node3D) -> void:
	world = world_data
	wb = world_builder
	root = parent
	name = "ForgottenSanctuary"
	_make_materials()
	_make_marker()
	_make_ritual_circle()
	_make_standing_stones()
	_make_crypt_approach()
	_make_forest_furniture()
	_make_atmosphere()


func _make_materials() -> void:
	if wb.assets != null and wb.assets.has_tex("rock"):
		stone_mat = wb.assets.surface_mat("rock", Color("#7f8179"))
		paving_mat = wb.assets.surface_mat("wall", Color("#77766e"))
	else:
		stone_mat = wb.mat("#77766f", "", 0.92)
		paving_mat = wb.mat("#696d67", "", 0.96)
	moss_mat = wb.mat("#35452d", "", 0.96)
	rune_mat = wb.mat("#64bcb5", "#29a9a0", 0.35)
	dark_mat = wb.mat("#080909", "", 1.0)


func _make_marker() -> void:
	var sr: Dictionary = world.d["stone_ring"]
	var p: Vector3 = wb.tw(float(sr["x"]), float(sr["y"]) + 11.0)
	var marker := Marker3D.new()
	marker.name = "PlayerSpawn_ForgottenSanctuary"
	marker.position = p
	root.add_child(marker)


func _make_ritual_circle() -> void:
	var sr: Dictionary = world.d["stone_ring"]
	var c: Vector3 = wb.tw(float(sr["x"]), float(sr["y"]))
	for ring in range(3):
		var radius := 5.0 + ring * 2.0
		var count := 18 if ring == 0 else 24
		for i in count:
			var a := float(i) / float(count) * TAU
			var p := Vector3(c.x + cos(a) * radius, c.y, c.z + sin(a) * radius)
			var slab := box(Vector3(1.55 - ring * 0.18, 0.16, 0.75))
			_solid(_mesh(slab, paving_mat if i % 4 else moss_mat,
				p + Vector3(0, 0.08 + ring * 0.015, 0),
				Vector3(0, a + PI * 0.5, 0.02 * ((i % 3) - 1))), 0)
	# broken inner disc
	for i in 12:
		var a := float(i) / 12.0 * TAU
		if i in [2, 8]:
			continue
		var p := Vector3(c.x + cos(a) * 2.25, c.y + 0.12, c.z + sin(a) * 2.25)
		_solid(_mesh(box(Vector3(1.2, 0.14, 0.72)), paving_mat, p,
			Vector3(0.03 * (i % 2), a + PI * 0.5, 0)), 0)


func _make_standing_stones() -> void:
	var sr: Dictionary = world.d["stone_ring"]
	var c: Vector3 = wb.tw(float(sr["x"]), float(sr["y"]))
	for i in 5:
		var a := float(i) / 5.0 * TAU - PI * 0.5
		var radius := 9.2
		var p := Vector3(c.x + cos(a) * radius, c.y, c.z + sin(a) * radius)
		var height: float = [6.8, 7.6, 5.9, 7.2, 6.4][i]
		var width: float = [1.55, 1.25, 1.7, 1.35, 1.45][i]
		var stone := _irregular_monolith(width, height, i)
		var lean: float = [0.05, -0.07, 0.09, -0.04, 0.03][i]
		var mi := _mesh(stone, stone_mat,
			p + Vector3(0, height * 0.5 - 0.28, 0),
			Vector3(lean, a + PI * 0.5, [0.02, -0.04, 0.05, -0.02, 0.08][i]))
		mi.name = "AncientStandingStone_%d" % (i + 1)
		_solid(mi, 0)

		var glyph := Node3D.new()
		glyph.name = "TurquoiseRune_%d" % (i + 1)
		glyph.position = p + Vector3(0, height * 0.58, 0)
		glyph.rotation.y = a + PI
		root.add_child(glyph)
		var z: float = -width * 0.535
		_mesh_add(glyph, box(Vector3(0.055, 1.35, 0.035)), rune_mat,
			Vector3(0, 0, z), Vector3(0, 0, 0.18), false)
		_mesh_add(glyph, box(Vector3(0.38, 0.055, 0.035)), rune_mat,
			Vector3(0.08, 0.38, z), Vector3(0, 0, 0.55), false)
		_mesh_add(glyph, box(Vector3(0.28, 0.055, 0.035)), rune_mat,
			Vector3(-0.06, -0.35, z), Vector3(0, 0, -0.48), false)

		var light := OmniLight3D.new()
		light.light_color = Color("#48d4c8")
		light.light_energy = 0.32
		light.omni_range = 3.5
		light.position = p + Vector3(0, height * 0.58, 0)
		root.add_child(light)


func _make_crypt_approach() -> void:
	var sr: Dictionary = world.d["stone_ring"]
	var c: Vector3 = wb.tw(float(sr["x"]), float(sr["y"]))
	var crypt_y := 10.0
	var entrance: Vector3 = wb.tw(96.0, crypt_y)
	# Keep the crypt face in line with the original accessible doorway.
	var face_y: float = entrance.y
	for sx in [-1.0, 1.0]:
		var leg_h := 10.8
		var leg := box(Vector3(2.2, leg_h, 2.8))
		_solid(_mesh(leg, stone_mat,
			Vector3(entrance.x + sx * 4.1, face_y + leg_h * 0.5 - 0.2, entrance.z),
			Vector3(0.02 * sx, 0, sx * 0.025)), 0)
		_mesh_add(root, box(Vector3(2.8, 0.55, 3.2)), paving_mat,
			Vector3(entrance.x + sx * 4.1, face_y + leg_h + 0.15, entrance.z),
			Vector3.ZERO, false)
	var arch_h := 4.0
	var lintel := box(Vector3(10.2, arch_h, 2.8))
	_solid(_mesh(lintel, stone_mat,
		Vector3(entrance.x, face_y + 10.8 + arch_h * 0.5 - 0.2, entrance.z),
		Vector3(0.025, 0, 0)), 0)
	_mesh_add(root, box(Vector3(7.2, 0.25, 3.4)), moss_mat,
		Vector3(entrance.x, face_y + 13.2, entrance.z), Vector3.ZERO, false)
	# Deep opening reads through the arch while preserving the existing door transition.
	_mesh_add(root, box(Vector3(5.1, 7.6, 0.18)), dark_mat,
		Vector3(entrance.x, face_y + 4.5, entrance.z - 1.35),
		Vector3.ZERO, false)
	for side in [-1.0, 1.0]:
		var statue := box(Vector3(1.2, 4.2, 1.0))
		var sp := Vector3(entrance.x + side * 6.2, face_y + 2.1, entrance.z - 0.3)
		_solid(_mesh(statue, paving_mat, sp, Vector3(0, 0.12 * side, 0.08 * side)), 0)
		_mesh_add(root, box(Vector3(2.0, 0.5, 2.0)), stone_mat,
			Vector3(sp.x, face_y + 0.15, sp.z), Vector3.ZERO, false)
	var glow := OmniLight3D.new()
	glow.name = "CryptTurquoiseGlow"
	glow.light_color = Color("#42cfc1")
	glow.light_energy = 1.1
	glow.omni_range = 11.0
	glow.position = Vector3(entrance.x, face_y + 3.5, entrance.z - 2.0)
	root.add_child(glow)

	# Broken monumental stairs from the ring to the entrance.
	for i in 8:
		var t := float(i) / 7.0
		var p := c.lerp(entrance, t)
		p.y = lerpf(c.y, entrance.y, t)
		var width := lerpf(4.8, 3.8, t)
		_solid(_mesh(box(Vector3(width, 0.22, 1.1)), paving_mat,
			p + Vector3(0, 0.11 + i * 0.015, 0),
			Vector3(0, 0, 0)), 0)


func _make_forest_furniture() -> void:
	var sr: Dictionary = world.d["stone_ring"]
	var c: Vector3 = wb.tw(float(sr["x"]), float(sr["y"]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 1905
	var tree_scene_paths := [
		"res://assets/nature/TwistedTree_1.gltf",
		"res://assets/nature/TwistedTree_2.gltf",
		"res://assets/nature/TwistedTree_3.gltf",
		"res://assets/nature/DeadTree_1.gltf",
		"res://assets/nature/DeadTree_2.gltf"
	]
	for i in 34:
		var a := rng.randf() * TAU
		var r := rng.randf_range(13.0, 31.0)
		var p: Vector3 = Vector3(c.x + cos(a) * r, c.y, c.z + sin(a) * r)
		if p.distance_to(wb.tw(96.0, 10.0)) < 8.0:
			continue
		var path: String = tree_scene_paths[i % tree_scene_paths.size()]
		if ResourceLoader.exists(path):
			var packed := load(path) as PackedScene
			var tree := packed.instantiate() as Node3D
			tree.position = p
			tree.rotation.y = rng.randf() * TAU
			tree.scale = Vector3.ONE * rng.randf_range(1.2, 2.0)
			root.add_child(tree)
		else:
			var trunk := _mesh(cylinder(0.42, 0.7, 5.5), moss_mat,
				p + Vector3(0, 2.75, 0), Vector3.ZERO)
			root.add_child(trunk)

	for i in 28:
		var a := rng.randf() * TAU
		var r := rng.randf_range(10.0, 24.0)
		var p := Vector3(c.x + cos(a) * r, c.y, c.z + sin(a) * r)
		_mesh_add(root, box(Vector3(rng.randf_range(0.25, 0.8), rng.randf_range(0.18, 0.7), rng.randf_range(0.35, 1.0))),
			paving_mat, p + Vector3(0, 0.25, 0),
			Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.15, 0.15)), false)


func _make_atmosphere() -> void:
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#171d25")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#7c8999")
	environment.ambient_light_energy = 0.28
	environment.fog_enabled = true
	environment.fog_light_color = Color("#66717a")
	environment.fog_density = 0.006
	environment.fog_height = 8.0
	environment.fog_height_density = 0.02
	env.environment = environment
	env.name = "ForgottenSanctuaryEnvironment"
	root.add_child(env)

	var sun := DirectionalLight3D.new()
	sun.name = "SanctuaryTwilight"
	sun.light_color = Color("#9daac1")
	sun.light_energy = 0.7
	sun.rotation_degrees = Vector3(-35.0, -28.0, 0.0)
	sun.shadow_enabled = true
	root.add_child(sun)


func box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func cylinder(rt: float, rb: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = rt
	mesh.bottom_radius = rb
	mesh.height = height
	mesh.radial_segments = 10
	mesh.rings = 1
	return mesh


func _irregular_monolith(width: float, height: float, variant: int) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var segments := 7
	var depth := width * 0.58
	for side in segments:
		var a0 := float(side) / float(segments) * TAU
		var a1 := float(side + 1) / float(segments) * TAU
		var r0 := 1.0 + 0.12 * sin(float(side) * 2.1 + variant)
		var r1 := 1.0 + 0.12 * sin(float(side + 1) * 2.1 + variant)
		var base0 := Vector3(cos(a0) * depth * r0, 0.0, sin(a0) * width * r0)
		var base1 := Vector3(cos(a1) * depth * r1, 0.0, sin(a1) * width * r1)
		var top0 := Vector3(cos(a0) * depth * 0.72 * r0, height, sin(a0) * width * 0.72 * r0)
		var top1 := Vector3(cos(a1) * depth * 0.72 * r1, height, sin(a1) * width * 0.72 * r1)
		var start := verts.size()
		verts.append_array([base0, base1, top1, top0])
		uvs.append_array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		normals.append_array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
		indices.append_array(PackedInt32Array([start, start + 1, start + 2, start, start + 2, start + 3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _mesh(mesh: Mesh, material: Material, pos: Vector3, rot: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)
	return mi


func _mesh_add(parent: Node, mesh: Mesh, material: Material, pos: Vector3,
		rot: Vector3 = Vector3.ZERO, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _solid(mi: MeshInstance3D, kind: int) -> void:
	var body := StaticBody3D.new()
	if mi.name != "":
		body.name = mi.name + "_Collision"
	else:
		body.name = "SanctuaryCollision"
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	var aabb := mi.get_aabb()
	shape.size = Vector3(maxf(aabb.size.x, 0.5), maxf(aabb.size.y, 0.5), maxf(aabb.size.z, 0.5))
	collision.shape = shape
	body.position = mi.position
	body.rotation = mi.rotation
	body.scale = mi.scale
	root.add_child(body)
	body.add_child(collision)
