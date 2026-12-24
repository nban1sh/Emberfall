extends Node3D
## Something a townsperson holds for their work that isn't a weapon (npcs.json look "tool"). It stays upright
## in the fist whatever the hand does.
## watering_can: hangs from the right fist, tips as the arm reaches out over the crops, and pours while tipped.
## candle: a lit taper in the left fist, for the Idle_Torch_Loop clip.

const REACH_FROM := 0.12       # metres the fist is ahead of the body when the can starts to tip
const REACH_FULL := 0.24
const TIP := 0.62              # radians
const PALM_M := 0.09           # from the wrist to the middle of the fist

static var _mesh: ArrayMesh = null
static var _tin: StandardMaterial3D = null

var kind := ""
var skel: Skeleton3D
var hand := -1
var knuckle := -1
var body: Node3D
var model: Dictionary
var tip := 0.0
var drops: CPUParticles3D


## The hand each tool goes in: true for the right.
static func right_handed(tool_kind: String) -> bool:
	return tool_kind != "candle"


func setup(mdl: Dictionary, in_hand: int, tool_kind: String) -> bool:
	kind = tool_kind
	model = mdl
	body = mdl["root"]
	hand = in_hand
	skel = get_parent() as Skeleton3D
	if hand == -1 or skel == null:
		return false
	for b in skel.get_bone_count():
		if skel.get_bone_parent(b) == hand and skel.get_bone_name(b).to_lower().contains("middle"):
			knuckle = b
	match kind:
		"watering_can":
			_make_can()
		"candle":
			_make_candle()
		_:
			return false
	top_level = true
	skel.skeleton_updated.connect(_follow)
	return true


func _make_candle() -> void:
	for p in [[_tube(0.012, 0.014, 0.24, 8), Color("#efe4c6"), 0.06, false], [_tube(0.034, 0.022, 0.012, 10), Color("#b08a3c"), 0.055, false], [_tube(0.001, 0.011, 0.045, 7), Color("#ffd27a"), 0.205, true]]:
		var mi := MeshInstance3D.new()
		mi.mesh = p[0]
		var m := StandardMaterial3D.new()
		m.albedo_color = p[1]
		m.roughness = 0.6
		if p[3]:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mi.material_override = m
		mi.position.y = p[2]
		mi.visibility_range_end = 40.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


func _make_can() -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _can()
	mi.material_override = _tin
	mi.visibility_range_end = 60.0
	add_child(mi)
	drops = CPUParticles3D.new()
	drops.amount = 18
	drops.lifetime = 0.5
	drops.local_coords = false
	drops.emitting = false
	drops.position = Vector3(0, -0.13, 0.35)
	drops.direction = Vector3(0, -0.1, 1)
	drops.spread = 9.0
	drops.initial_velocity_min = 0.5
	drops.initial_velocity_max = 0.9
	drops.gravity = Vector3(0, -7.0, 0)
	drops.visibility_range_end = 30.0
	drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bead := BoxMesh.new()
	bead.size = Vector3(0.012, 0.04, 0.012)
	var wet := StandardMaterial3D.new()
	wet.albedo_color = Color("#a9d3e6")
	wet.roughness = 0.15
	bead.material = wet
	drops.mesh = bead
	add_child(drops)


func _follow() -> void:
	if not is_inside_tree() or not is_instance_valid(body):
		return
	var pose := skel.get_bone_global_pose(hand)
	var from: Vector3 = skel.global_transform * pose.origin
	var fist := from
	if knuckle != -1:
		var on: Vector3 = skel.global_transform * skel.get_bone_global_pose(knuckle).origin
		fist = from + (on - from).normalized() * PALM_M
	if kind != "watering_can":
		global_transform = Transform3D(body.global_transform.basis.orthonormalized(), fist)
		return
	var ahead: float = body.to_local(from).z
	var busy := not bool(model.get("rest", false))
	tip = lerpf(tip, smoothstep(REACH_FROM, REACH_FULL, ahead) if busy else 0.0, 0.15)
	global_transform = Transform3D(body.global_transform.basis.orthonormalized() * Basis(Vector3.RIGHT, tip * TIP), fist)
	drops.emitting = busy and tip > 0.75


static func _can() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	_tin = StandardMaterial3D.new()
	_tin.albedo_color = Color("#7d8a8c")
	_tin.metallic = 0.55
	_tin.roughness = 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pot := _tube(0.1, 0.115, 0.2, 14)
	st.append_from(pot, 0, Transform3D(Basis(), Vector3(0, -0.2, 0)))
	for y: float in [-0.29, -0.11]:
		st.append_from(_tube(0.112, 0.118, 0.014, 14), 0, Transform3D(Basis(), Vector3(0, y, 0)))
	# Spout from low on the pot, out and up to a rose.
	_rod(st, Vector3(0, -0.26, 0.09), Vector3(0, -0.12, 0.31), 0.022, 0.013)
	_rod(st, Vector3(0, -0.125, 0.3), Vector3(0, -0.1, 0.34), 0.014, 0.036)
	# The handle is a hoop over the top, and the fist closes round its middle.
	var last := Vector3(0, -0.1, -0.1)
	for i in range(1, 9):
		var a := PI * i / 8.0
		var p := Vector3(0, -0.1 + sin(a) * 0.1, -cos(a) * 0.1)
		_rod(st, last, p, 0.011, 0.011)
		last = p
	_mesh = st.commit()
	return _mesh


static func _tube(top: float, bottom: float, h: float, seg: int) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c


static func _rod(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float) -> void:
	var y := (b - a).normalized()
	var x := Vector3.RIGHT
	st.append_from(_tube(rb, ra, a.distance_to(b) + 0.004, 8), 0, Transform3D(Basis(x, y, x.cross(y)), (a + b) / 2.0))
