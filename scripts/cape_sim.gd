class_name CapeSim
extends SpringBoneSimulator3D
## Makes a worn cape hang, trail and sway. Polytope's armour rig has two chains of cape bones down
## the back (LeftCape..LeftCape5 and RightCape..RightCape5) that no animation moves; this swings
## them as springs, so running, turning, jumping and stopping all pull the cloth behind the body.
## Soft shapes on the back and legs keep it from sinking into the wearer.

const STIFFNESS := 0.3      # pull back to the rest shape; lower is looser
const DRAG := 0.4           # air resistance; higher settles sooner
const GRAVITY := 4.0
const WIND := 0.9           # how strongly the idle breeze stirs it
const FLUTTER := 0.22       # ripple added for each metre per second of movement
const PRESS_M := 0.06       # room for the cloth under what hangs on the back
const JUMP_M := 2.5         # moved further than this in a frame: a teleport, so settle at once
const CULL_M := 45.0        # further from the camera than this the cape holds still

var _back: Array = []       # the soft shapes behind the back: [shape, its place, its bone's rest]
var _last := Vector3.INF
var _t := 0.0
var _speed := 0.0


## Adds a cape simulation to a character. Does nothing on a rig without the cape bones.
static func attach(skel: Skeleton3D) -> void:
	var chains: Array = []
	for side in ["LeftCape", "RightCape"]:
		var a := _bone(skel, side + "2")   # the first bone runs sideways; if it swings too, the cloth sags off the shoulders
		var b := _bone(skel, side + "5")
		if a >= 0 and b >= 0:
			chains.append([a, b])
	if chains.is_empty():
		return
	var sim := CapeSim.new()
	sim.name = "CapeSim"
	skel.add_child(sim)
	sim._build(skel, chains)


static func _bone(skel: Skeleton3D, word: String) -> int:
	for i in skel.get_bone_count():
		if skel.get_bone_name(i).ends_with(word):
			return i
	return -1


func _build(skel: Skeleton3D, chains: Array) -> void:
	setting_count = chains.size()
	for i in chains.size():
		set_root_bone(i, chains[i][0])
		set_end_bone(i, chains[i][1])
		set_extend_end_bone(i, true)
		set_end_bone_direction(i, SkeletonModifier3D.BONE_DIRECTION_FROM_PARENT)
		set_end_bone_length(i, 0.15)
		set_stiffness(i, STIFFNESS)
		set_drag(i, DRAG)
		set_gravity(i, GRAVITY)
		# firm at the shoulders, loose at the hem, so it bends in a curve rather than as a board
		var loose := Curve.new()
		loose.add_point(Vector2(0.0, 1.0))
		loose.add_point(Vector2(1.0, 0.15))
		set_stiffness_damping_curve(i, loose)
		set_radius(i, 0.025)
		set_enable_all_child_collisions(i, true)
	# The back: one wide, shallow curve per spine section, so it leans with the body. They are much
	# wider than the body and set forward, because a tight round shape lets the cape slip off sideways.
	_capsule(skel, "Hips", "Spine2", 0.35, Vector3(0, 0, 0.085), true)
	_capsule(skel, "Spine2", "Spine3", 0.35, Vector3(0, 0, 0.055), true)
	_capsule(skel, "Spine3", "Neck", 0.35, Vector3(0, 0, 0.08), true)
	for side in ["Left", "Right"]:
		_capsule(skel, side + "UpLeg", side + "Leg", 0.09)
		_capsule(skel, side + "Leg", side + "Foot", 0.075)
	_t = randf() * 10.0


## A capsule along the body from one bone to another, carried by the first.
func _capsule(skel: Skeleton3D, from: String, to: String, r: float, shift := Vector3.ZERO, back := false) -> void:
	var a := _bone(skel, from)
	var b := _bone(skel, to)
	if a < 0 or b < 0:
		return
	var rest := skel.get_bone_global_rest(a)
	var pa := rest.origin
	var pb := skel.get_bone_global_rest(b).origin
	var up := (pb - pa).normalized()
	var c := SpringBoneCollisionCapsule3D.new()
	c.radius = r
	c.height = pa.distance_to(pb) + r
	add_child(c)
	c.bone = a
	c.position_offset = rest.affine_inverse() * ((pa + pb) * 0.5 + shift)
	if back:
		_back.append([c, c.position_offset, rest, (pa.z + pb.z) * 0.5 + shift.z - r])
	c.rotation_offset = rest.basis.orthonormalized().get_rotation_quaternion().inverse() * Quaternion(Vector3.UP, up)


## Something hangs on the back (scripts/sheathe.gd), its near side at z in the rest pose: the soft shapes make
## room for the cloth in front of it. INF lets it hang free again.
func press(z: float) -> void:
	for b in _back:
		var give := maxf(0.0, z + PRESS_M - float(b[3])) if is_finite(z) else 0.0
		(b[0] as SpringBoneCollision3D).position_offset = (b[1] as Vector3) + (b[2] as Transform3D).basis.inverse() * Vector3(0, 0, give)


func _process(delta: float) -> void:
	var skel := get_skeleton()
	if skel == null:
		return
	var at := skel.global_position
	var cam := get_viewport().get_camera_3d()
	active = cam == null or cam.global_position.distance_to(at) < CULL_M
	var moved := at.distance_to(_last) if _last.is_finite() else 0.0
	_last = at
	if moved > JUMP_M:
		reset()
		moved = 0.0
	_speed = lerpf(_speed, minf(moved / maxf(delta, 0.001), 12.0), minf(delta * 6.0, 1.0))
	_t += delta
	# a light breeze: two slow waves that never quite line up
	var g := sin(_t * 1.3) * 0.6 + sin(_t * 2.9 + 1.0) * 0.4
	var force := Vector3(0.6, 0.0, 0.8) * g * WIND
	# on the move the air ripples it up and down and from side to side
	var side := skel.global_transform.basis.x.normalized()
	force += (Vector3.UP * sin(_t * 11.0) + side * 0.35 * sin(_t * 7.3)) * _speed * FLUTTER
	external_force = force
