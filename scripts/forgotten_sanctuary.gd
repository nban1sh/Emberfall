extends Node3D
## Forgotten Sanctuary: the ruined precinct round the way down to the crypt. An avenue of horned pillars
## runs from a great gateway to the door (crypt_entrance.gd), with chapels, walls and tombs to either side.
## The pieces come from one kit, art-src/ruins/build_ruins.py, in the door's own painted stone.

const CryptEntrance = preload("res://scripts/crypt_entrance.gd")
const KIT: PackedScene = preload("res://assets/ruins/sanctuary/sanctuary_ruins.glb")

## Every standing piece: [kind, metres east of the door, metres south of it, turned by (degrees)].
## Keep clear: the avenue (4 m to either side of the middle), the way in from the road, which comes between
## the two pillars on the west side at 22 m south, and the two people who stand 8 m to either side there.
const LAYOUT := [
	["gateway", 0.0, 44.0, 0],
	# the avenue
	["pillar_tall", -5.6, 38.0, 0], ["pillar_broken", 5.6, 38.0, 90],
	["pillar_whole", -5.6, 31.0, 180], ["pillar_tall", 5.6, 31.0, 90],
	["pillar_broken", -5.6, 16.5, 0], ["pillar_whole", 5.6, 16.5, 270],
	["fallen_shaft", 8.0, 37.0, 25], ["fallen_shaft", -8.0, 14.6, -20],
	# the west side
	["chapel", -14.0, 10.0, 35], ["wall_short", -7.4, 4.4, 8], ["pillar_tall", -18.0, 18.0, 90], ["pillar_tall", -18.0, 26.0, 180],
	["wall_window", -16.2, 31.6, 74], ["wall_short", -13.4, 37.4, 48], ["wall_long", -11.0, 41.6, 158],
	["pillar_broken", -11.6, 27.6, 90], ["fallen_blocks", -11.4, 34.6, 40], ["fallen_blocks", -9.6, 7.6, 200],
	["tomb", -11.6, 16.0, 80], ["tomb", -12.6, 31.4, 78],
	# the east side
	["wall_window", 13.6, 9.0, -28], ["wall_short", 7.6, 4.8, 172], ["wall_long", 18.0, 16.0, -93],
	["chapel", 13.8, 25.4, -72], ["wall_long", 17.4, 34.0, -76], ["wall_short", 11.4, 40.6, -28],
	["pillar_whole", 12.4, 18.6, 0], ["fallen_shaft", 11.2, 13.4, 65], ["fallen_blocks", 10.2, 31.6, 110],
	["tomb", 13.4, 34.4, 15], ["tomb", 15.0, 14.0, -80],
	# graves out in the grass
	["grave_a", -20.0, 11.6, 60], ["grave_b", -20.6, 14.6, 75], ["grave_a", -20.6, 30.4, 95], ["grave_b", -19.6, 33.0, 100],
	["grave_a", 20.8, 13.4, -60], ["grave_b", 20.8, 20.0, -70], ["grave_a", 20.6, 23.2, -85], ["grave_a", 20.4, 28.4, -100],
	["grave_b", -9.0, 47.4, 170], ["grave_a", 10.0, 46.6, 195]]
## A loose piece whose top is at most this high above the ground can be jumped onto and over. A jump
## lifts the feet about 1.36 m (data/game.json: jump_speed 7, gravity 18), so this leaves room to clear
## the top while running at it. Anything taller stays solid whatever the height.
const JUMPABLE_TOP := 1.2
const LOW := ["fallen_shaft", "fallen_blocks", "tomb", "grave_a", "grave_b"]
const SLABS := ["slab_0", "slab_1", "slab_2", "slab_3", "slab_4"]

var world
var wb
var root: Node3D


func build(world_data, world_builder, parent: Node3D) -> void:
	world = world_data
	wb = world_builder
	root = parent
	name = "ForgottenSanctuary"
	_make_marker()
	var door: Array = world.cr["entrance"]["door_tile"]
	var at: Vector3 = wb.tw(float(door[0]), float(door[1]))
	var kit := {}
	var scene := KIT.instantiate()
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		kit[String(mi.name)] = mi.mesh
	scene.free()
	var paint := CryptEntrance.paint()
	_make_ruins(at, kit, paint)
	_make_paving(at, kit, paint)
	_make_gate_lights(at)
	CryptEntrance.build(world, wb, root, at)


func _make_marker() -> void:
	var sr: Dictionary = world.d["stone_ring"]
	var marker := Marker3D.new()
	marker.name = "PlayerSpawn_ForgottenSanctuary"
	marker.position = wb.tw(float(sr["x"]), float(sr["y"]))
	root.add_child(marker)


func _make_ruins(at: Vector3, kit: Dictionary, paint: Material) -> void:
	var model := Node3D.new()
	model.name = "ForgottenSanctuary_RuinedTempleComplex"
	root.add_child(model)
	for i in LAYOUT.size():
		var p: Array = LAYOUT[i]
		var mi := MeshInstance3D.new()
		mi.name = "%s_%d" % [p[0], i]
		mi.mesh = kit[p[0]]
		mi.material_override = paint
		mi.rotation.y = deg_to_rad(p[3])
		mi.position = Vector3(at.x + p[1], 0.0, at.z + p[2])
		mi.position.y = _seat(mi)
		model.add_child(mi)
		_add_collision(mi, p[0] in LOW)


## The height at which no foot of a piece hangs over the ground, on the little slope there is.
func _seat(mi: MeshInstance3D) -> float:
	var box := mi.mesh.get_aabb()
	var low := INF
	for x in [box.position.x, 0.0, box.end.x]:
		for z in [box.position.z, 0.0, box.end.z]:
			var p: Vector3 = mi.position + mi.basis * Vector3(x, 0.0, z)
			low = minf(low, world.ground_y(p.x, p.z))
	return low - 0.02


func _add_collision(mi: MeshInstance3D, low: bool) -> void:
	var body := StaticBody3D.new()
	body.name = mi.name + "_Collision"
	mi.add_child(body)
	var collision := CollisionShape3D.new()
	collision.shape = mi.mesh.create_trimesh_shape()
	body.add_child(collision)
	# One box suits a pillar or a tomb; walls and arches have openings to keep clear.
	var first: int = world.obs.size()
	if low or String(mi.name).begins_with("pillar"):
		wb._solid(mi)
	else:
		wb._solid_cells(mi)
	var top := INF
	if low:
		# Low rubble blocks only up to its top, so a jump carries the player onto and over it.
		top = (mi.global_transform * mi.mesh.get_aabb()).end.y
		if top - world.floor_y(mi.position.x, mi.position.z) > JUMPABLE_TOP:
			top = INF
		else:
			mi.set_meta("jump_shapes", range(first, world.obs.size()))
	for i in range(first, world.obs.size()):
		world.obs[i][7] = top


## Worn slabs, close together down the avenue and ever fewer towards the grass (world.overgrown). One
## MultiMesh for each shape of slab.
func _make_paving(at: Vector3, kit: Dictionary, paint: Material) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 190710
	var places := {}
	for s in SLABS:
		places[s] = []
	var z := -14.0
	while z < 56.0:
		var x := -26.0 + rng.randf() * 0.8
		while x < 26.0:
			var p := Vector3(at.x + x + rng.randf_range(-0.12, 0.12), 0.0, at.z + z + rng.randf_range(-0.12, 0.12))
			x += 1.72
			var grown: float = world.overgrown(p.x / world.C, p.z / world.C)
			var worn := rng.randf()
			var kind: String = SLABS[rng.randi() % SLABS.size()]
			var turn := (rng.randi() % 4) * PI * 0.5 + rng.randf_range(-0.12, 0.12) * (1.0 + grown * 3.0)
			var shade := rng.randf_range(0.82, 1.12)
			if grown < 0.0 or worn < 0.1 + grown * 1.15 or CryptEntrance.paves(at, p):
				continue
			p.y = world.ground_y(p.x, p.z) + rng.randf_range(-0.03, 0.0)
			var up: Vector3 = Vector3(world.ground_y(p.x - 0.5, p.z) - world.ground_y(p.x + 0.5, p.z), 1.0,
				world.ground_y(p.x, p.z - 0.5) - world.ground_y(p.x, p.z + 0.5)).normalized()
			up = (up + Vector3(rng.randf_range(-0.03, 0.03), 0.0, rng.randf_range(-0.03, 0.03))).normalized()
			var lie := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, turn)
			places[kind].append([Transform3D(lie, p - at), Color(shade, shade * rng.randf_range(0.96, 1.0), shade * rng.randf_range(0.97, 1.06))])
		z += 1.42
	for s in SLABS:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = kit[s]
		mm.instance_count = places[s].size()
		for i in places[s].size():
			mm.set_instance_transform(i, places[s][i][0])
			mm.set_instance_color(i, places[s][i][1])
		var node := MultiMeshInstance3D.new()
		node.name = "Paving_" + s
		node.multimesh = mm
		node.material_override = paint
		node.position = at
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(node)


## Torches on the gateway's piers, on the side people come from.
func _make_gate_lights(at: Vector3) -> void:
	var gate: Array = LAYOUT[0]
	var g := Vector3(at.x + gate[1], 0.0, at.z + gate[2])
	g.y = world.ground_y(g.x, g.z)
	for side in [-1.0, 1.0]:
		wb.crypt_build._wall_sconce(g + Vector3(side * 2.74, 2.0, 0.84), 0.0, root)
	var torch := OmniLight3D.new()
	torch.name = "SanctuaryGateTorch"
	torch.light_color = Color("#ffad62")
	torch.omni_range = 8.0
	torch.position = g + Vector3(0.0, 3.0, 1.8)
	root.add_child(torch)
	wb.torch_lights.append(torch)
