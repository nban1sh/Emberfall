extends RefCounted
## The way down to the crypt, in the Forgotten Sanctuary: a round arch between two flaring pillars, an
## open iron gate, and a stair under a stone vault that goes down into the dark. The model is made by
## art-src/crypt-entrance/build_entrance.py; its numbers and the ones here must agree. The stair lies
## below the ground, so world_data.gd leaves the ground out over it (stair_hole).

const SCENE := preload("res://assets/ruins/crypt_entrance/crypt_entrance.glb")
const PAINT := preload("res://assets/shaders/crypt_props.gdshader")
const SURFACES := preload("res://assets/crypt/decor/crypt_decor_paint.png")

## What stops the player and the camera: [west, east, north, south, height] in metres from the door
## tile's middle (north is minus). Those marked both are there on the east side and on the west.
const SOLID := [
	[-2.4, 2.4, -7.1, -0.45, 3.4],      # the vault over the stair; the door takes the player before it
	[-1.9, -1.4, -0.45, 0.8, 3.4], [1.4, 1.9, -0.45, 0.8, 3.4]]
const SOLID_BOTH := [
	[1.32, 2.7, 0.6, 2.62, 4.6],        # the arch's piers
	[2.7, 5.0, 0.8, 2.3, 4.3], [5.0, 6.7, 0.8, 2.4, 3.4], [6.7, 7.75, 0.8, 2.3, 2.3], [7.75, 8.7, 0.8, 2.3, 1.6],
	[3.45, 5.65, 1.25, 3.35, 7.0],      # the great pillars
	[3.7, 5.3, 6.6, 8.2, 3.4]]          # the columns in the court
## Loose stones, low enough to jump: [east, south, radius, top].
const LOOSE := [[8.9, 2.5, 0.4, 0.45], [9.3, 1.5, 0.3, 0.35], [-8.9, 2.5, 0.4, 0.45], [-9.3, 1.5, 0.3, 0.35], [6.05, 7.9, 0.6, 0.85]]
## The avenue's slabs (forgotten_sanctuary.gd) stop short of the paving laid here: half its width, north, south.
const PAVED := [5.4, -8.0, 9.0]


## at: the middle of the door tile, on the ground.
static func build(wd, wb, parent: Node3D, at: Vector3) -> void:
	var model: Node3D = SCENE.instantiate()
	model.name = "CryptEntrance"
	model.position = at
	parent.add_child(model)
	var stone := paint()
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = stone
		if mi.name == "court":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for s in SOLID:
		_block(wd, at, s[0], s)
	for s in SOLID_BOTH:
		_block(wd, at, s[0], s)
		_block(wd, at, -float(s[1]), s)
	for s in LOOSE:
		wd.add_shape(0, at.x + s[0], at.z + s[1], s[2], 0.0, 0.0, wd.low_top(at.x + s[0], at.z + s[1], at.y + s[3]))
	for side in [-1.0, 1.0]:
		wb.crypt_build._wall_sconce(at + Vector3(side * 3.1, 2.35, 2.42), 0.0, parent)
		var torch := OmniLight3D.new()
		torch.name = "CryptEntranceTorch"
		torch.light_color = Color("#ffad62")
		torch.omni_range = 8.0
		torch.position = at + Vector3(side * 3.0, 3.1, 3.1)
		parent.add_child(torch)
		wb.torch_lights.append(torch)
	# A little firelight from below, so the first steps can be made out.
	var below := OmniLight3D.new()
	below.name = "CryptStairLight"
	below.light_color = Color("#ff9a55")
	below.light_energy = 1.6
	below.omni_range = 5.5
	below.position = at + Vector3(0, 0.6, -2.4)
	parent.add_child(below)


## The painted stone that the door and the ruins round it share.
static func paint() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = PAINT
	m.set_shader_parameter("paint", SURFACES)
	return m


## Whether a slab of the avenue whose middle lies at p would come through the paving laid here.
static func paves(at: Vector3, p: Vector3) -> bool:
	return absf(p.x - at.x) < PAVED[0] and p.z - at.z > PAVED[1] and p.z - at.z < PAVED[2]


static func _block(wd, at: Vector3, west: float, s: Array) -> void:
	wd.add_solid(Rect2(at.x + west, at.z + s[2], s[1] - s[0], s[3] - s[2]), s[4])
