extends SceneTree
## A tree between the camera and the player fades out, its shadow stays, and it comes back after.
##   godot --headless --path . --script res://tests/tree_fade_check.gd
## Prints "[treefade] PASS" or "[treefade] FAIL ..." lines.

const TreeFade := preload("res://scripts/tree_fade.gd")


func _initialize() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	mm.instance_count = 1
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	root.add_child(mmi)
	var fade := TreeFade.new()
	# A tree at the middle: trunk to 4 m, leaves 3 m wide from there to 9 m.
	fade.add(mmi, 0, Transform3D.IDENTITY, AABB(Vector3(-3, 0, -3), Vector3(6, 9, 6)), [4.0, 9.0])
	var fails: Array = []
	var player := Vector3(0, 1.2, 5)
	var behind := Vector3(0, 6, -6)    # the camera looks through the leaves
	var aside := Vector3(12, 6, 5)     # and here it looks past them
	if fade.in_the_way(behind, player).size() != 1:
		fails.append("a tree in front of the player is not noticed")
	if not fade.in_the_way(aside, player).is_empty():
		fails.append("a tree off to the side is faded")
	if not fade.in_the_way(Vector3(0, 3, 14), player).is_empty():
		fails.append("a tree beyond the player is faded")
	fade.update(behind, player, 1.0)
	if mmi.get_child_count() != 2 or float((mmi.get_child(0) as MeshInstance3D).transparency) < 0.99:
		fails.append("the tree in the way did not fade")
	elif (mmi.get_child(1) as MeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
		fails.append("the faded tree lost its shadow")
	fade.update(aside, player, 1.0)
	if not fade.faded.is_empty():
		fails.append("the tree did not come back")
	for f in fails:
		print("[treefade] FAIL ", f)
	if fails.is_empty():
		print("[treefade] PASS")
	quit(0 if fails.is_empty() else 1)
