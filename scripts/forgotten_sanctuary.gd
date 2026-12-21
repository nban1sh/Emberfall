extends Node3D
## Forgotten Sanctuary: five monumental standing stones, ritual paving,
## ruined forest architecture and the monumental approach to the Barrow.

const TAU := 2.0 * PI

var world
var wb
var root: Node3D

var stone_mat: Material
var paving_mat: Material
var ruin_floor_mat: Material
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


func _make_materials() -> void:
	var dungeon_floor_path := "res://assets/dungeon/modular/material/DungeonBrickFloor_mat.tres"
	if ResourceLoader.exists(dungeon_floor_path):
		paving_mat = load(dungeon_floor_path)
	elif wb.assets != null and wb.assets.has_tex("rock"):
		paving_mat = wb.assets.surface_mat("wall", Color("#77766e"))
	if wb.assets != null and wb.assets.has_tex("rock"):
		stone_mat = wb.assets.surface_mat("rock", Color("#7f8179"))
	else:
		stone_mat = wb.mat("#77766f", "", 0.92)
	if paving_mat == null:
		paving_mat = wb.mat("#696d67", "", 0.96)
	var paving_albedo_path := "res://assets/ruins/mossback/MR_Paving_Albedo.png"
	var paving_normal_path := "res://assets/ruins/mossback/MR_Paving_Normal.png"
	if ResourceLoader.exists(paving_albedo_path) and ResourceLoader.exists(paving_normal_path):
		var ruin_floor := StandardMaterial3D.new()
		ruin_floor.albedo_texture = load(paving_albedo_path)
		ruin_floor.normal_enabled = true
		ruin_floor.normal_texture = load(paving_normal_path)
		ruin_floor.roughness = 0.94
		ruin_floor_mat = ruin_floor
	else:
		ruin_floor_mat = paving_mat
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
			var p := Vector3(c.x + cos(a) * radius, 0.0, c.z + sin(a) * radius)
			p.y = world.ground_y(p.x, p.z)
			var slab := box(Vector3(1.55 - ring * 0.18, 0.16, 0.75))
			_solid(_mesh(slab, paving_mat if i % 4 else moss_mat,
				p + Vector3(0, 0.08 + ring * 0.015, 0),
				Vector3(0, a + PI * 0.5, 0.02 * ((i % 3) - 1))), 0)
	# broken inner disc
	for i in 12:
		var a := float(i) / 12.0 * TAU
		if i in [2, 8]:
			continue
		var p := Vector3(c.x + cos(a) * 2.25, 0.0, c.z + sin(a) * 2.25)
		p.y = world.ground_y(p.x, p.z) + 0.07
		_solid(_mesh(box(Vector3(1.2, 0.14, 0.72)), paving_mat, p,
			Vector3(0.03 * (i % 2), a + PI * 0.5, 0)), 0)


func _make_standing_stones() -> void:
	var sr: Dictionary = world.d["stone_ring"]
	var c: Vector3 = wb.tw(float(sr["x"]), float(sr["y"]))
	for i in 5:
		var a := float(i) / 5.0 * TAU - PI * 0.5
		var radius := 9.2
		var p := Vector3(c.x + cos(a) * radius, 0.0, c.z + sin(a) * radius)
		p.y = world.ground_y(p.x, p.z)
		var height: float = [6.8, 7.6, 5.9, 7.2, 6.4][i]
		var width: float = [1.55, 1.25, 1.7, 1.35, 1.45][i]
		var stone := _irregular_monolith(width, height, i)
		var lean: float = [0.05, -0.07, 0.09, -0.04, 0.03][i]
		var mi := _mesh(stone, stone_mat,
			p,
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
	_make_crypt_ruin_floor(entrance, c)
	# Keep the crypt face in line with the original accessible doorway.
	var face_y: float = entrance.y
	for sx in [-1.0, 1.0]:
		var leg_h := 10.8
		var leg_x: float = entrance.x + sx * 4.1
		var leg_y: float = world.ground_y(leg_x, entrance.z)
		var leg := box(Vector3(2.2, leg_h, 2.8))
		_solid(_mesh(leg, stone_mat,
			Vector3(leg_x, leg_y + leg_h * 0.5 - 0.2, entrance.z),
			Vector3(0.02 * sx, 0, sx * 0.025)), 0)
		_mesh_add(root, box(Vector3(2.8, 0.55, 3.2)), paving_mat,
			Vector3(leg_x, leg_y + leg_h + 0.15, entrance.z),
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
		var statue_x: float = entrance.x + side * 6.2
		var statue_z: float = entrance.z - 0.3
		var statue_y: float = world.ground_y(statue_x, statue_z)
		var sp := Vector3(statue_x, statue_y + 2.1, statue_z)
		_solid(_mesh(statue, paving_mat, sp, Vector3(0, 0.12 * side, 0.08 * side)), 0)
		_mesh_add(root, box(Vector3(2.0, 0.5, 2.0)), stone_mat,
			Vector3(sp.x, statue_y + 0.25, sp.z), Vector3.ZERO, false)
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
		p.y = world.ground_y(p.x, p.z)
		var width := lerpf(4.8, 3.8, t)
		_solid(_mesh(box(Vector3(width, 0.22, 1.1)), paving_mat,
			p + Vector3(0, 0.11 + i * 0.015, 0),
			Vector3(0, 0, 0)), 0)


func _make_crypt_ruin_floor(entrance: Vector3, circle: Vector3) -> void:
	# Mossback paving texture spans the full mesh so the stone joints flow across the approach.
	var rng := RandomNumberGenerator.new()
	rng.seed = 190710
	const CELL := 0.9
	var forward := Vector2(circle.x - entrance.x, circle.z - entrance.z).normalized()
	var across := Vector2(-forward.y, forward.x)
	var path_length := Vector2(circle.x - entrance.x, circle.z - entrance.z).length()
	var start_dist := -12.0
	var end_dist := path_length + 5.0
	var rows := int(ceil((end_dist - start_dist) / CELL))
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	for row in rows:
		var along := start_dist + (float(row) + 0.5) * CELL
		for column in range(-14, 14):
			var lateral := (float(column) + 0.5) * CELL
			var radial := Vector2(along, lateral).length()
			var boundary_wobble := sin(along * 0.63 + lateral * 0.47) * 0.9
			var courtyard := radial < 10.5 + boundary_wobble
			var path_width := lerpf(4.8, 3.5, clampf(along / maxf(path_length, 1.0), 0.0, 1.0))
			var approach := along >= 7.0 and along <= path_length + 2.0 and absf(lateral) < path_width
			if not courtyard and not approach:
				continue
			var edge := (courtyard and radial > 8.3 + boundary_wobble) \
				or (approach and absf(lateral) > path_width - 0.9)
			if edge and rng.randf() < 0.24:
				continue
			if rng.randf() < 0.035:
				continue

			var index := vertices.size()
			var local_corners: Array[Vector2] = [
				Vector2(along - CELL * 0.5, lateral - CELL * 0.5),
				Vector2(along - CELL * 0.5, lateral + CELL * 0.5),
				Vector2(along + CELL * 0.5, lateral + CELL * 0.5),
				Vector2(along + CELL * 0.5, lateral - CELL * 0.5)]
			for corner in local_corners:
				var world_x := entrance.x + forward.x * corner.x + across.x * corner.y
				var world_z := entrance.z + forward.y * corner.x + across.y * corner.y
				vertices.append(Vector3(world_x, world.ground_y(world_x, world_z) + 0.045, world_z))
				normals.append(Vector3.UP)
				uvs.append(Vector2(corner.y, corner.x) / 10.0)
			indices.append_array(PackedInt32Array([
				index, index + 1, index + 2,
				index, index + 2, index + 3]))

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var floor_mesh := ArrayMesh.new()
	floor_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var floor := _mesh(floor_mesh, ruin_floor_mat, Vector3.ZERO, Vector3.ZERO)
	floor.name = "MossbackCryptApproachFloor"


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
		var normal := Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5)).normalized()
		normals.append_array([normal, normal, normal, normal])
		indices.append_array(PackedInt32Array([start, start + 2, start + 1, start, start + 3, start + 2]))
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
