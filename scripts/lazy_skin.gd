extends RefCounted
## A skinned mesh tied to its skeleton keeps its own copy of the whole mesh in graphics memory, hidden or not.
## People and creatures carry many pieces that are hidden (armour they don't wear, the body under a sculpted one),
## and those out of sight are hidden whole. This unties a piece while it is hidden and ties it back the moment it
## shows, so its copy only exists while there is something to draw.
##
## Code that asks which skeleton a piece belongs to should use skeleton_of(), not get_node(mi.skeleton).

const KEPT := "lazy_skeleton"


## Looks after every skinned mesh under root, from the end of this frame: by then whoever builds the model
## has finished dressing it. Safe to call again after adding meshes.
static func watch(root) -> void:
	_watch.call_deferred(root)


static func skeleton_of(mi: MeshInstance3D) -> Node:
	return mi.get_node_or_null(mi.get_meta(KEPT, mi.skeleton))


static func _watch(root) -> void:
	if not is_instance_valid(root):
		return
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		if mi.skin == null:
			continue
		var changed := _update.bind(mi)
		if not mi.visibility_changed.is_connected(changed):
			mi.visibility_changed.connect(changed)
			mi.tree_entered.connect(changed)   # a change made while out of the tree sends no signal
		_update(mi)


static func _update(mi: MeshInstance3D) -> void:
	var n: Node = mi
	while n is Node3D and (n as Node3D).visible:
		n = n.get_parent()
	var hidden := n is Node3D
	if hidden and not mi.has_meta(KEPT):
		mi.set_meta(KEPT, mi.skeleton)
		mi.skeleton = NodePath("")
	elif not hidden and mi.has_meta(KEPT):
		mi.skeleton = mi.get_meta(KEPT)
		mi.remove_meta(KEPT)
