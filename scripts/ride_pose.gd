extends SkeletonModifier3D
## Seats a person on a horse: a leg down either side, hands together on the reins. For the opening (opening.gd).

const AIM := [      # a bone, the bone it should point at, and which way (the model faces +Z, its left is +X)
	["PT_LeftUpLeg", "PT_LeftLeg", Vector3(1.0, -0.42, 0.5)], ["PT_LeftLeg", "PT_LeftFoot", Vector3(0.1, -1, -0.22)], ["PT_LeftFoot", "PT_LeftToe", Vector3(0.2, -0.25, 1)],
	["PT_RightUpLeg", "PT_RightLeg", Vector3(-1.0, -0.42, 0.5)], ["PT_RightLeg", "PT_RightFoot", Vector3(-0.1, -1, -0.22)], ["PT_RightFoot", "PT_RightToe", Vector3(-0.2, -0.25, 1)],
	["PT_LeftArm", "PT_LeftForeArm", Vector3(0.28, -1, 0.3)], ["PT_LeftForeArm", "PT_LeftHand", Vector3(-0.14, -0.1, 0.9)],
	["PT_RightArm", "PT_RightForeArm", Vector3(-0.28, -1, 0.3)], ["PT_RightForeArm", "PT_RightHand", Vector3(0.14, -0.1, 0.9)]]


var hands := [Vector3.ZERO, Vector3.ZERO]      # where the left and right hand ended up, in the skeleton's space


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	for a in AIM:
		var i := sk.find_bone(a[0])
		var to := sk.find_bone(a[1])
		if i < 0 or to < 0:
			continue
		var g := sk.get_bone_global_pose(i)
		var now := (sk.get_bone_global_pose(to).origin - g.origin).normalized()
		g.basis = Basis(Quaternion(now, (a[2] as Vector3).normalized())) * g.basis
		sk.set_bone_global_pose(i, g)
	for k in 2:
		var h := sk.find_bone(["PT_LeftHand", "PT_RightHand"][k])
		if h >= 0:
			hands[k] = sk.get_bone_global_pose(h).origin
