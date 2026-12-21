extends Node3D
## Forgotten Sanctuary: standing stones, a ruined temple complex and the Barrow approach.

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
var iron_mat: StandardMaterial3D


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
	iron_mat = StandardMaterial3D.new()
	iron_mat.albedo_color = Color("#202724")
	iron_mat.metallic = 0.7
	iron_mat.roughness = 0.55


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
	var forward := Vector3(c.x - entrance.x, 0.0, c.z - entrance.z).normalized()
	var across := Vector3(forward.z, 0.0, -forward.x)
	var yaw := atan2(forward.x, forward.z)
	_make_crypt_ruin_floor(entrance, c)
	_make_main_temple(entrance, across, forward, yaw)
	_make_side_temple(entrance, across, forward, yaw, -1.0)
	_make_side_temple(entrance, across, forward, yaw, 1.0)
	_make_crypt_stairwell(entrance, across, forward, yaw)

	var glow := OmniLight3D.new()
	glow.name = "CryptTurquoiseGlow"
	glow.light_color = Color("#42cfc1")
	glow.light_energy = 1.1
	glow.omni_range = 11.0
	glow.position = _site_position(entrance, across, forward, 0.0, -6.0, -0.4)
	root.add_child(glow)

	# Keep the approach clear and connected to the existing crypt doorway tile.
	for i in 8:
		var t := float(i) / 7.0
		var p := c.lerp(entrance, t)
		p.y = world.ground_y(p.x, p.z)
		var width := lerpf(4.8, 3.8, t)
		_solid(_mesh(box(Vector3(width, 0.22, 1.1)), paving_mat,
			p + Vector3(0, 0.11 + i * 0.015, 0),
			Vector3(0, 0, 0)), 0)


func _make_main_temple(entrance: Vector3, across: Vector3, forward: Vector3, yaw: float) -> void:
	# The nave is open in the middle so the roofed crypt stair remains visible.
	for side in [-1.0, 1.0]:
		_site_box("Main temple flagstone aisle", Vector3(6.6, 0.32, 11.5),
			entrance, across, forward, side * 6.45, -5.2, 0.13, ruin_floor_mat, false, yaw)
		for i in 4:
			var wall_height: float = [5.8, 4.8, 5.5, 3.6][i]
			var distance := -1.1 - i * 2.8
			_site_box("Main temple side-wall remnant", Vector3(1.25, wall_height, 2.65),
				entrance, across, forward, side * 10.0, distance,
				wall_height * 0.5, stone_mat, true, yaw)
		for i in 4:
			var distance := -0.8 - i * 3.05
			var height: float = [5.7, 5.1, 4.6, 3.8][i]
			_site_column("Main temple colonnade pillar", entrance, across, forward,
				side * 8.15, distance, height, 0.48, yaw)
			_site_box("Main temple column capital", Vector3(1.2, 0.34, 1.2),
				entrance, across, forward, side * 8.15, distance, height - 0.08,
				stone_mat, true, yaw)
		_site_box("Main temple fractured roof", Vector3(6.4, 0.62, 3.8),
			entrance, across, forward, side * 6.15, -5.2, 5.65, moss_mat, false, yaw)
		_site_box("Main temple fallen roof slab", Vector3(3.5, 0.45, 2.8),
			entrance, across, forward, side * 7.0, -10.0, 5.2, stone_mat, false, yaw)

		# Broken front walls and piers frame, rather than block, the crypt portal.
		_site_box("Temple facade wing", Vector3(6.5, 5.4, 1.35),
			entrance, across, forward, side * 6.35, 0.15, 2.7, stone_mat, true, yaw)
		_site_box("Temple entrance pier", Vector3(1.25, 4.3, 1.45),
			entrance, across, forward, side * 2.55, 0.15, 2.15, stone_mat, true, yaw)
		_site_box("Broken temple lintel", Vector3(6.2, 0.9, 1.65),
			entrance, across, forward, side * 5.0, 0.15, 5.9, stone_mat, true, yaw)

	# Rear wall fragments, with deliberate gaps from the collapsed roof.
	for i in 5:
		if i == 2:
			continue
		var lateral := -8.5 + i * 4.25
		var height: float = [4.8, 3.5, 5.2, 4.1, 5.0][i]
		_site_box("Main temple rear-wall fragment", Vector3(3.8, height, 1.0),
			entrance, across, forward, lateral, -11.8, height * 0.5, stone_mat, true, yaw)

	# Heavy broken blocks on the nave floor give the sanctuary its age and scale.
	for item in [
		[-4.8, -3.1, 1.8, 0.65, 1.1],
		[4.9, -6.8, 2.2, 0.55, 1.3],
		[-4.6, -9.1, 1.4, 0.7, 1.6],
		[5.0, -2.8, 1.6, 0.6, 1.2]
	]:
		_site_box("Fallen nave masonry", Vector3(item[2], item[3], item[4]),
			entrance, across, forward, item[0], item[1], item[3] * 0.5,
			stone_mat, false, yaw)


func _make_side_temple(entrance: Vector3, across: Vector3, forward: Vector3,
		yaw: float, side: float) -> void:
	var center_lateral := side * 14.0
	var center_distance := 6.0
	var label := "West ruined temple" if side < 0.0 else "East ruined temple"
	_site_box(label + " worn stone floor", Vector3(9.0, 0.28, 8.5),
		entrance, across, forward, center_lateral, center_distance, 0.12,
		ruin_floor_mat, false, yaw)
	_site_box(label + " rear wall", Vector3(9.2, 3.9, 0.9),
		entrance, across, forward, center_lateral, center_distance - 4.0, 1.95,
		stone_mat, true, yaw)
	for wing in [-1.0, 1.0]:
		for segment in 2:
			var h: float = 3.6 if segment == 0 else 2.8
			_site_box(label + " broken side wall", Vector3(0.9, h, 3.4),
				entrance, across, forward, center_lateral + wing * 4.25,
				center_distance - 2.5 + segment * 3.8, h * 0.5,
				stone_mat, true, yaw)
	for i in 3:
		var pillar_height: float = [4.5, 3.8, 3.0][i]
		_site_column(label + " open-front pillar", entrance, across, forward,
			center_lateral + (float(i) - 1.0) * 3.0,
			center_distance + 4.05, pillar_height, 0.36, yaw)
	_site_box(label + " fractured lintel", Vector3(4.8, 0.55, 1.0),
		entrance, across, forward, center_lateral - side * 2.2,
		center_distance + 4.0, 4.15, stone_mat, true, yaw)
	_site_box(label + " collapsed roof", Vector3(3.2, 0.5, 3.4),
		entrance, across, forward, center_lateral + side * 2.2,
		center_distance - 1.0, 4.1, moss_mat, false, yaw)
	_site_box(label + " fallen roof slab", Vector3(2.2, 0.42, 2.6),
		entrance, across, forward, center_lateral - side * 1.0,
		center_distance + 1.4, 3.45, stone_mat, false, yaw)
	for i in 4:
		var lateral := center_lateral + side * (1.0 + float(i % 2) * 3.0)
		var distance := center_distance - 1.0 + float(i / 2) * 3.2
		_site_box(label + " scattered masonry", Vector3(1.1, 0.55, 0.9),
			entrance, across, forward, lateral, distance, 0.3,
			stone_mat, false, yaw + float(i % 2) * 0.15)


func _make_crypt_stairwell(entrance: Vector3, across: Vector3, forward: Vector3,
		yaw: float) -> void:
	# A broken stone arch and iron bars sit at the original door tile.
	for side in [-1.0, 1.0]:
		_site_box("Gate stone jamb", Vector3(0.28, 3.65, 0.42),
			entrance, across, forward, side * 2.05, 0.3, 1.82,
			stone_mat, true, yaw)
		_site_box("Wrought iron gate upright", Vector3(0.16, 3.15, 0.14),
			entrance, across, forward, side * 1.9, 0.48, 1.58,
			iron_mat, false, yaw)
	for i in 9:
		var angle := PI * float(i) / 8.0
		var lateral := 2.25 * cos(angle)
		var height := 3.15 + 2.25 * sin(angle)
		_site_box("Crypt portal arch stone", Vector3(0.82, 0.76, 0.82),
			entrance, across, forward, lateral, 0.3, height, stone_mat, true, yaw)
	for height in [0.16, 3.02]:
		_site_box("Wrought iron gate crossbar", Vector3(3.9, 0.16, 0.18),
			entrance, across, forward, 0.0, 0.48, height, iron_mat, false, yaw)
	for i in 13:
		var lateral := -1.72 + float(i) * 0.287
		_site_box("Wrought iron gate bar", Vector3(0.075, 2.8, 0.12),
			entrance, across, forward, lateral, 0.48, 1.58, iron_mat, false, yaw)
	_site_box("Crypt portal keystone", Vector3(0.9, 0.78, 0.9),
		entrance, across, forward, 0.0, 0.3, 5.5, moss_mat, false, yaw)
	for side in [-1.0, 1.0]:
		for distance in [-1.8, -7.7]:
			_site_column("Stairwell roof support", entrance, across, forward,
				side * 2.55, distance, 5.15, 0.32, yaw)

	# The stair descends behind the gate into a roofed, retaining-wall passage.
	for i in 9:
		var drop := float(i) * 0.32
		var distance := -0.9 - float(i) * 0.84
		_site_box("Recessed crypt stair", Vector3(3.85, 0.26, 0.94),
			entrance, across, forward, 0.0, distance, -drop - 0.13,
			paving_mat, true, yaw)
		if i < 8:
			var wall_height := 2.0 + drop
			var wall_center := 1.0 - drop * 0.5
			for side in [-1.0, 1.0]:
				_site_box("Stairwell retaining wall", Vector3(0.72, wall_height, 1.05),
					entrance, across, forward, side * 2.25, distance,
					wall_center, stone_mat, true, yaw)
				_site_box("Stairwell coping stone", Vector3(0.88, 0.2, 1.08),
					entrance, across, forward, side * 2.25, distance,
					2.0, moss_mat, false, yaw)

	# Crossbeams and roof slabs cover most of the sunken run, with a ruined gap near the mouth.
	for distance in [-1.7, -4.2, -6.7, -8.5]:
		_site_box("Covered stairwell crossbeam", Vector3(5.7, 0.58, 0.62),
			entrance, across, forward, 0.0, distance, 5.15, stone_mat, true, yaw)
	for distance in [-2.7, -5.0, -7.3]:
		_site_box("Covered stairwell roof slab", Vector3(5.35, 0.42, 2.15),
			entrance, across, forward, 0.0, distance, 5.48,
			moss_mat, false, yaw)
	_site_box("Crypt stairwell floor", Vector3(4.4, 0.2, 2.2),
		entrance, across, forward, 0.0, -9.0, -3.05,
		stone_mat, false, yaw)
	_site_box("Crypt inner darkness", Vector3(3.8, 4.2, 0.18),
		entrance, across, forward, 0.0, -10.0, -0.9, dark_mat, false, yaw)


func _site_position(origin: Vector3, across: Vector3, forward: Vector3,
		lateral: float, distance: float, height: float = 0.0) -> Vector3:
	var x := origin.x + across.x * lateral + forward.x * distance
	var z := origin.z + across.z * lateral + forward.z * distance
	return Vector3(x, world.ground_y(x, z) + height, z)


func _site_box(label: String, size: Vector3, origin: Vector3,
		across: Vector3, forward: Vector3, lateral: float, distance: float,
		height: float, material: Material, solid: bool, yaw: float) -> MeshInstance3D:
	var mi := _mesh(box(size), material,
		_site_position(origin, across, forward, lateral, distance, height),
		Vector3(0.0, yaw, 0.0))
	mi.name = label
	if solid:
		_solid(mi, 0)
	return mi


func _site_column(label: String, origin: Vector3, across: Vector3, forward: Vector3,
		lateral: float, distance: float, height: float, radius: float, yaw: float) -> void:
	var mi := _mesh(cylinder(radius * 0.88, radius, height),
		stone_mat, _site_position(origin, across, forward, lateral, distance, height * 0.5),
		Vector3(0.0, yaw, 0.0))
	mi.name = label
	_solid(mi, 0)


func _make_crypt_ruin_floor(entrance: Vector3, circle: Vector3) -> void:
	# One textured mesh makes the old flagstones read as a broad, ruined temple precinct.
	var rng := RandomNumberGenerator.new()
	rng.seed = 190710
	const CELL := 0.95
	var forward := Vector2(circle.x - entrance.x, circle.z - entrance.z).normalized()
	var across := Vector2(-forward.y, forward.x)
	var path_length := Vector2(circle.x - entrance.x, circle.z - entrance.z).length()
	var start_dist := -17.0
	var end_dist := path_length + 10.0
	var rows := int(ceil((end_dist - start_dist) / CELL))
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	for row in rows:
		var along := start_dist + (float(row) + 0.5) * CELL
		var half_width := 18.0 + sin(along * 0.17) * 1.2
		for column in range(-20, 20):
			var lateral := (float(column) + 0.5) * CELL
			var courtyard := along >= start_dist and along <= end_dist \
				and absf(lateral) < half_width
			var stairwell_opening := along <= 0.8 and along >= -10.5 \
				and absf(lateral) < 2.8
			if not courtyard or stairwell_opening:
				continue

			var edge := absf(lateral) > half_width - 1.4 \
				or along < start_dist + 1.2 or along > end_dist - 1.2
			if edge and rng.randf() < 0.32:
				continue
			if rng.randf() < 0.045:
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
