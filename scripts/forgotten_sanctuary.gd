extends Node3D
## Forgotten Sanctuary: a ruined temple complex and the Barrow approach.

const CryptEntrance = preload("res://scripts/crypt_entrance.gd")
## Pieces of the model that crypt_entrance.gd takes the place of: its low gate and stair lay under the
## ground, behind their own threshold.
const OLD_ENTRANCE := ["Canopy ", "Covered stairwell", "Crypt ", "Forged gate", "Gate ", "Stairwell ", "Wrought iron"]
const SANCTUARY_ART: PackedScene = preload("res://assets/ruins/forgotten_sanctuary_expanded.glb")
const ART_SCALE := 0.75
const ART_HORIZONTAL_SCALE := 0.82
const CRYPT_THRESHOLD_Y := 19.82
const CRYPT_THRESHOLD_BOTTOM_Z := -0.01
## A loose piece of rubble whose stone top is at most this high above the ground can be jumped
## onto and over. A jump lifts the feet about 1.36 m (data/game.json: jump_speed 7, gravity 18),
## so this leaves room to clear the top while running at it. Walls, gates and anything taller
## stay solid whatever the height.
const JUMPABLE_TOP := 1.2
const NEVER_JUMPABLE := ["wall", "boundary", "gate", "jamb", "stair", "crypt", "chapel", "alcove",
	"arch", "pier", "altar", "canopy", "beam", "lintel"]

var world
var wb
var root: Node3D

var stone_mat: Material
var paving_mat: Material
var ruin_floor_mat: Material
var moss_mat: StandardMaterial3D
var dark_mat: StandardMaterial3D
var iron_mat: StandardMaterial3D


func build(world_data, world_builder, parent: Node3D) -> void:
	world = world_data
	wb = world_builder
	root = parent
	name = "ForgottenSanctuary"
	_make_marker()
	_make_authored_scene()


func _make_materials() -> void:
	if wb.assets != null and wb.assets.has_tex("wall"):
		stone_mat = wb.assets.surface_mat("wall", Color("#c5bdab"))
	else:
		stone_mat = wb.mat("#a49f91", "", 0.95)
	paving_mat = wb.mat("#a7a394", "", 0.97)
	var flagstone := StandardMaterial3D.new()
	flagstone.albedo_color = Color.WHITE
	flagstone.vertex_color_use_as_albedo = true
	flagstone.vertex_color_is_srgb = false
	flagstone.roughness = 0.97
	ruin_floor_mat = flagstone
	moss_mat = wb.mat("#777b6d", "", 0.97)
	dark_mat = wb.mat("#080909", "", 1.0)
	iron_mat = StandardMaterial3D.new()
	iron_mat.albedo_color = Color("#202724")
	iron_mat.metallic = 0.7
	iron_mat.roughness = 0.55


func _make_marker() -> void:
	var sr: Dictionary = world.d["stone_ring"]
	var p: Vector3 = wb.tw(float(sr["x"]), float(sr["y"]))
	var marker := Marker3D.new()
	marker.name = "PlayerSpawn_ForgottenSanctuary"
	marker.position = p
	root.add_child(marker)


func _make_authored_scene() -> void:
	var entrance_data: Dictionary = world.cr.get("entrance", {})
	var door_tile: Array = entrance_data.get("door_tile", [96, 10])
	var entrance: Vector3 = wb.tw(float(door_tile[0]), float(door_tile[1]))
	var instance: Node = SANCTUARY_ART.instantiate()
	if not instance is Node3D:
		push_error("Forgotten Sanctuary GLB root must be a Node3D.")
		instance.free()
		return

	var model := instance as Node3D
	model.name = "ForgottenSanctuary_RuinedTempleComplex"
	model.scale = Vector3(ART_HORIZONTAL_SCALE, ART_SCALE, ART_HORIZONTAL_SCALE)
	model.position = Vector3(
		entrance.x,
		entrance.y - CRYPT_THRESHOLD_BOTTOM_Z * ART_SCALE,
		entrance.z + CRYPT_THRESHOLD_Y * ART_HORIZONTAL_SCALE
	)
	root.add_child(model)
	_clear_entrance(model, entrance)
	_ground_flagstones(model)
	_seat_ruins(model)
	_add_model_collisions(model)

	CryptEntrance.build(world, wb, root, entrance)


func _clear_entrance(model: Node3D, entrance: Vector3) -> void:
	for candidate in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := candidate as MeshInstance3D
		var nm := String(mesh_instance.name)
		var center: Vector3 = (mesh_instance.global_transform * mesh_instance.get_aabb()).get_center()
		if OLD_ENTRANCE.any(func(old): return nm.begins_with(old)) \
				or ((nm.contains("flagstone") or nm.contains("paving")) and CryptEntrance.paves(entrance, center)):
			mesh_instance.free()


func _ground_flagstones(model: Node3D) -> void:
	for candidate in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := candidate as MeshInstance3D
		var object_name := mesh_instance.name.to_lower()
		if object_name == "buried courtyard foundation":
			mesh_instance.visible = false
			continue
		if not object_name.contains("flagstone") or mesh_instance.mesh == null:
			continue

		var bounds: AABB = mesh_instance.global_transform * mesh_instance.get_aabb()
		var center := bounds.get_center()
		var ground: float = world.ground_y(center.x, center.z)
		mesh_instance.global_position.y += ground - bounds.position.y - 0.035


## The mossy ruins were set down on the tips of their hanging moss, which left the stone 0.7 to 0.9 m
## up in the air. Lowers each one until its lowest stone sits just in the ground.
func _seat_ruins(model: Node3D) -> void:
	for candidate in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := candidate as MeshInstance3D
		var mesh := mesh_instance.mesh
		if mesh == null:
			continue
		var to_world := mesh_instance.global_transform
		var gap := INF
		for surface in mesh.get_surface_count():
			var material := mesh.surface_get_material(surface)
			if material == null or material.resource_name != "MR_Stone":
				continue
			var vertices: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for vertex in vertices:
				var p: Vector3 = to_world * vertex
				gap = minf(gap, p.y - world.ground_y(p.x, p.z))
		if gap != INF:
			mesh_instance.global_position.y -= gap + 0.05


func _add_model_collisions(model: Node3D) -> void:
	for candidate in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := candidate as MeshInstance3D
		if mesh_instance.mesh == null or not _needs_collision(mesh_instance.name):
			continue

		var shape := mesh_instance.mesh.create_trimesh_shape()
		if shape == null:
			push_warning("Could not create a static collision shape for " + mesh_instance.name)
			continue

		var body := StaticBody3D.new()
		body.name = mesh_instance.name + "_Collision"
		mesh_instance.add_child(body)
		var collision := CollisionShape3D.new()
		collision.shape = shape
		body.add_child(collision)
		# One box suits blocks and columns; the big ruins have openings and gaps to keep clear.
		var first: int = world.obs.size()
		var size: Vector3 = (mesh_instance.global_transform * mesh_instance.get_aabb()).size
		if size.x * size.z > 3.0:
			wb._solid_cells(mesh_instance)
		else:
			wb._solid(mesh_instance)
		# Low rubble blocks only up to its top, so a jump carries the player onto and over it.
		var top := _jump_top(mesh_instance)
		for i in range(first, world.obs.size()):
			world.obs[i][7] = top
		if top != INF:
			mesh_instance.set_meta("jump_shapes", range(first, world.obs.size()))


## The world height of a low loose piece's stone top, or INF when it should block whatever the
## height (too tall to jump, or a wall, gate or other standing structure).
func _jump_top(mesh_instance: MeshInstance3D) -> float:
	var lowered := mesh_instance.name.to_lower()
	for token in NEVER_JUMPABLE:
		if lowered.contains(token):
			return INF
	var mesh := mesh_instance.mesh
	var to_world := mesh_instance.global_transform
	var top := -INF
	for surface in mesh.get_surface_count():
		var material := mesh.surface_get_material(surface)
		if material != null and material.resource_name == "MR_HangingMoss":
			continue    # moss hangs off the sides; the top is the stone (and the moss grown on it)
		var vertices: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		for vertex in vertices:
			top = maxf(top, (to_world * vertex).y)
	if top == -INF:
		return INF
	var bounds: AABB = to_world * mesh_instance.get_aabb()
	var center := bounds.get_center()
	var ground: float = world.floor_y(center.x, center.z)
	return top if top - ground <= JUMPABLE_TOP else INF


func _needs_collision(object_name: String) -> bool:
	# "Mossy" columns are solid stone; only the loose moss pieces are walked through.
	var lowered := object_name.to_lower().replace("mossy", "")
	if lowered.contains("flagstone") or lowered.contains("foundation") \
			or lowered.contains("moss") or lowered.contains("lantern") \
			or lowered.contains("darkness"):
		return false
	if lowered.begins_with("mr_"):
		return true
	for token in ["temple", "wall", "column", "gate", "stair", "crypt", "arch",
			"canopy", "masonry", "pillar", "altar", "pier", "beam", "chapel", "boundary"]:
		if lowered.contains(token):
			return true
	return false


func _make_crypt_approach() -> void:
	var sr: Dictionary = world.d["stone_ring"]
	var c: Vector3 = wb.tw(float(sr["x"]), float(sr["y"]))
	var door_tile: Array = world.cr["entrance"]["door_tile"]
	var entrance: Vector3 = wb.tw(float(door_tile[0]), float(door_tile[1]))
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
	for side in [-1.0, 1.0]:
		var torch := OmniLight3D.new()
		torch.light_color = Color("#ffd39a")
		torch.light_energy = 1.0
		torch.omni_range = 9.0
		torch.position = _site_position(entrance, across, forward, side * 3.2, 0.5, 3.8)
		root.add_child(torch)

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
			entrance, across, forward, side * 6.15, -5.2, 5.65, stone_mat, false, yaw)
		_site_box("Main temple fallen roof slab", Vector3(3.5, 0.45, 2.8),
			entrance, across, forward, side * 7.0, -10.0, 5.2, stone_mat, false, yaw)

		# Uneven masonry courses leave gaps in the collapsed facade.
		for course in 3:
			for block in 3:
				if course == 2 and block == 1 and side < 0.0:
					continue
				var offset := 0.55 if course % 2 == 1 else 0.0
				var lateral: float = side * (4.0 + block * 1.8 + offset)
				var height := 1.25 if course < 2 else 1.0
				var y := 0.72 + course * 1.33
				_site_box("Temple facade broken masonry", Vector3(1.68, height, 1.3),
					entrance, across, forward, lateral, 0.15, y,
					stone_mat, true, yaw)
		_site_box("Temple entrance pier", Vector3(1.25, 4.3, 1.45),
			entrance, across, forward, side * 2.55, 0.15, 2.15, stone_mat, true, yaw)
		for fragment in 2:
			var lateral: float = side * (4.25 + fragment * 3.1)
			var y := 5.65 if fragment == 0 else 6.15
			_site_box("Broken temple lintel fragment", Vector3(2.7, 0.8, 1.65),
				entrance, across, forward, lateral, 0.15, y, stone_mat, true, yaw)

	# Rear wall fragments, with deliberate gaps from the collapsed roof.
	for i in 5:
		if i == 2:
			continue
		var lateral := -8.5 + i * 4.25
		var height: float = [4.8, 3.5, 5.2, 4.1, 5.0][i]
		_site_box("Main temple rear-wall fragment", Vector3(2.8, height, 1.0),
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
	for block in 3:
		var height: float = [3.8, 2.8, 3.4][block]
		_site_box(label + " broken rear-wall block", Vector3(2.85, height, 0.9),
			entrance, across, forward, center_lateral + (float(block) - 1.0) * 3.05,
			center_distance - 4.0, height * 0.5, stone_mat, true, yaw)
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
		center_distance - 1.0, 4.1, stone_mat, false, yaw)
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
	# One color-varied mesh makes the old flagstones read as a broad temple precinct.
	var rng := RandomNumberGenerator.new()
	rng.seed = 190710
	const CELL := 1.3
	var forward := Vector2(circle.x - entrance.x, circle.z - entrance.z).normalized()
	var across := Vector2(-forward.y, forward.x)
	var path_length := Vector2(circle.x - entrance.x, circle.z - entrance.z).length()
	var start_dist := -17.0
	var end_dist := path_length + 10.0
	var rows := int(ceil((end_dist - start_dist) / CELL))
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	for row in rows:
		var along := start_dist + (float(row) + 0.5) * CELL
		var half_width := 18.0 + sin(along * 0.17) * 1.2
		for column in range(-20, 20):
			var stagger := CELL * 0.38 if row % 2 == 1 else 0.0
			var lateral := (float(column) + 0.5) * CELL + stagger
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
			var half_tile := CELL * 0.46
			var local_corners: Array[Vector2] = [
				Vector2(along - half_tile, lateral - half_tile),
				Vector2(along - half_tile, lateral + half_tile),
				Vector2(along + half_tile, lateral + half_tile),
				Vector2(along + half_tile, lateral - half_tile)]
			var shade := rng.randf_range(0.52, 0.7)
			var tile_color := Color(shade, shade * 0.99, shade * 0.94, 1.0)
			if rng.randf() < 0.12:
				tile_color = Color(0.42, 0.46, 0.37, 1.0)
			for corner in local_corners:
				var world_x := entrance.x + forward.x * corner.x + across.x * corner.y
				var world_z := entrance.z + forward.y * corner.x + across.y * corner.y
				vertices.append(Vector3(world_x, world.ground_y(world_x, world_z) + 0.045, world_z))
				normals.append(Vector3.UP)
				uvs.append(Vector2(corner.y, corner.x) / 10.0)
				colors.append(tile_color)
			indices.append_array(PackedInt32Array([
				index, index + 1, index + 2,
				index, index + 2, index + 3]))

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var floor_mesh := ArrayMesh.new()
	floor_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var floor := _mesh(floor_mesh, ruin_floor_mat, Vector3.ZERO, Vector3.ZERO)
	floor.name = "AncientFlagstoneCourtyard"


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


func _mesh(mesh: Mesh, material: Material, pos: Vector3, rot: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)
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
