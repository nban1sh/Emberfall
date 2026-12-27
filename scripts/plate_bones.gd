extends SkeletonModifier3D
## Moves the hard plates that sit on a joint. Such a plate has a bone of its own (named by
## assets/characters/authoring/stiff_plates.py: PT_Plate, L or R, the joint, and how far it goes along in tenths),
## which turns part of the way with the limb below the joint. So a shoulder or knee plate keeps its shape, where
## weighting it to both bones squeezed it. It runs after everything else that moves the body.

const PREFIX := "PT_Plate"
const JOINTS := {"Shoulder": ["Shoulder", "Arm"], "Elbow": ["Arm", "ForeArm"], "Wrist": ["ForeArm", "Hand"],
	"Hip": ["", "UpLeg"], "Knee": ["UpLeg", "Leg"], "Ankle": ["Leg", "Foot"], "Toe": ["Foot", "Toe"]}

var _plates: Array = []   # [the plate's bone, the limb's bone below the joint, how far 0..1, that bone at rest]


## The plate bone of this name on a character's skeleton, made the first time it is asked for. -1 if it isn't one.
static func find(skel: Skeleton3D, bone: String) -> int:
	if not bone.begins_with(PREFIX):
		return -1
	var side := "Left" if bone[PREFIX.length()] == "L" else "Right"
	var joint: Array = JOINTS.get(bone.substr(PREFIX.length() + 1).left(-1), [])
	if joint.is_empty():
		return -1
	# Those on the arm have "Arm" in their name, by which sheathe.gd leaves them out of the body's outline.
	var known := bone.replace("PT_", "PT_Arm") if joint[1] in ["Arm", "ForeArm", "Hand"] else bone
	var had := skel.find_bone(known)
	if had != -1:
		return had
	var below := skel.find_bone("PT_" + side + str(joint[1]))
	var above := skel.find_bone("PT_Hips" if joint[0] == "" else "PT_" + side + str(joint[0]))
	if below == -1 or above == -1:
		return -1
	var b := skel.add_bone(known)
	skel.set_bone_parent(b, above)
	skel.set_bone_rest(b, skel.get_bone_rest(below))
	skel.reset_bone_pose(b)
	var mover: Node = skel.get_node_or_null("PlateBones")
	if mover == null:
		mover = load("res://scripts/plate_bones.gd").new()
		mover.name = "PlateBones"
		skel.add_child(mover)
	mover._plates.append([b, below, bone.right(1).to_int() / 10.0, skel.get_bone_rest(below).basis.get_rotation_quaternion()])
	return b


## Puts it behind the modifiers that were added since: they run in the order of the children.
static func last(skel: Skeleton3D) -> void:
	var mover := skel.get_node_or_null("PlateBones")
	if mover != null:
		skel.move_child(mover, -1)


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	for p in _plates:
		sk.set_bone_pose_position(p[0], sk.get_bone_pose_position(p[1]))
		sk.set_bone_pose_rotation(p[0], (p[3] as Quaternion).slerp(sk.get_bone_pose_rotation(p[1]), p[2]))
