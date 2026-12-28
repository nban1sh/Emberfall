extends RefCounted
## Trees between the camera and the player fade out of sight, so the camera can stay where the player put
## it instead of rushing in (main.gd _update_camera). A forest is drawn as MultiMeshes, which can't fade one
## tree, so a tree in the way is taken out of its MultiMesh and drawn by itself while it fades: once to be
## seen and once more for its shadow only, which stays. It goes back when the view is clear again.

const CELL := 4.0
const MIN_TALL := 3.0      # metres: anything lower never hides the player
const TRUNK := 0.9         # metres round the middle of a tree, under its leaves
const MARGIN := 0.5        # metres clear of the line of sight
const NEAR_CAM := 1.5      # extra metres right at the camera, where a bough fills the screen
const BEFORE := 0.8        # metres before the player where the looking stops: trees behind them stay
const SPEED := 4.0         # a whole fade takes a quarter second

var grid := {}             # cell -> trees whose leaves reach into it
var faded := {}            # tree -> {"amount", "seen", "shade"}


## Files every tree under root.
func build(root: Node) -> void:
	reset()
	grid.clear()
	var known := {}   # mesh -> its leaf heights, looked up once however many patches of forest use it
	for n in root.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi: MultiMeshInstance3D = n
		var mm := mmi.multimesh
		if mm == null or mm.mesh == null or mmi.visibility_range_begin > 0.0:
			continue   # the far stand-ins (far_trees.gd) are never near the camera
		if not known.has(mm.mesh):
			known[mm.mesh] = _leaf_heights(mm.mesh, mmi.material_override)
		var leaves: Array = known[mm.mesh]
		if leaves.is_empty():
			continue
		for i in mm.instance_count:
			add(mmi, i, mm.get_instance_transform(i), mm.mesh.get_aabb(), leaves)


## [lowest, highest] point of a tree's leaves or bare boughs, or [] if the mesh is not a tree.
func _leaf_heights(mesh: Mesh, over: Material) -> Array:
	var box := mesh.get_aabb()
	if box.end.y < MIN_TALL:
		return []
	var lo := 1e9
	var bark := false
	for si in mesh.get_surface_count():
		var mat: Material = over if over != null else mesh.surface_get_material(si)
		var nm := "" if mat == null else mat.resource_name.to_lower()
		if nm.begins_with("bark"):
			bark = true
		if nm.contains("leaves"):
			for v in mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
				lo = minf(lo, v.y)
	if lo < 1e9:
		return [lo, box.end.y]
	# A bare tree, or one built in code (no kit): its boughs are in its upper half.
	var coded := over is ShaderMaterial and (over as ShaderMaterial).shader.code.contains("INSTANCE_CUSTOM.rgb;")
	return [box.end.y * 0.4, box.end.y] if bark or coded else []


## One tree: instance i of mmi at xf (in mmi's own space), box = its mesh's bounds.
func add(mmi: MultiMeshInstance3D, i: int, xf: Transform3D, box: AABB, leaves: Array) -> void:
	var at := (mmi.global_transform if mmi.is_inside_tree() else mmi.transform) * xf
	var sc := at.basis.get_scale()
	var wide := maxf(maxf(-box.position.x, box.end.x), maxf(-box.position.z, box.end.z))
	var tree := {"mmi": mmi, "i": i, "xf": xf, "x": at.origin.x, "z": at.origin.z,
		"r": wide * maxf(sc.x, sc.z) * 0.8, "ground": at.origin.y,
		"low": at.origin.y + float(leaves[0]) * sc.y, "top": at.origin.y + float(leaves[1]) * sc.y}
	var reach: float = tree["r"] + MARGIN + NEAR_CAM
	for cx in range(int(floor((tree["x"] - reach) / CELL)), int(floor((tree["x"] + reach) / CELL)) + 1):
		for cz in range(int(floor((tree["z"] - reach) / CELL)), int(floor((tree["z"] + reach) / CELL)) + 1):
			var k := Vector2i(cx, cz)
			if not grid.has(k):
				grid[k] = []
			grid[k].append(tree)


## The trees that hide `to` from a camera at `from`.
func in_the_way(from: Vector3, to: Vector3) -> Array:
	var found: Array = []
	var far := from.distance_to(to)
	var t := 0.0
	while t < far - BEFORE:
		var q := from.lerp(to, t / far)
		var extra := MARGIN + (NEAR_CAM if t < 1.0 else 0.0)
		for tree in grid.get(Vector2i(int(floor(q.x / CELL)), int(floor(q.z / CELL))), []):
			if q.y < tree["ground"] or q.y > tree["top"] + 0.5 or found.has(tree):
				continue
			var r: float = (tree["r"] if q.y > tree["low"] - 0.5 else TRUNK) + extra
			var dx: float = q.x - tree["x"]
			var dz: float = q.z - tree["z"]
			if dx * dx + dz * dz < r * r:
				found.append(tree)
		t += 0.5
	return found


## Every frame: from = the camera, to = the middle of the player.
func update(from: Vector3, to: Vector3, dt: float) -> void:
	var want := in_the_way(from, to)
	for tree in want:
		if not faded.has(tree):
			faded[tree] = _lift_out(tree)
	for tree in faded.keys():
		var f: Dictionary = faded[tree]
		f["amount"] = move_toward(float(f["amount"]), 1.0 if want.has(tree) else 0.0, dt * SPEED)
		(f["seen"] as MeshInstance3D).transparency = f["amount"]
		if f["amount"] <= 0.0:
			_put_back(tree)


## Puts every tree back, for when the world is kept for the title screen.
func reset() -> void:
	for tree in faded.keys():
		_put_back(tree)


func _lift_out(tree: Dictionary) -> Dictionary:
	var mmi: MultiMeshInstance3D = tree["mmi"]
	var xf: Transform3D = tree["xf"]
	var out := {"amount": 0.0}
	for part in ["seen", "shade"]:
		var one := MeshInstance3D.new()
		one.mesh = mmi.multimesh.mesh
		one.material_override = mmi.material_override
		one.layers = mmi.layers
		one.transform = xf
		one.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if part == "shade" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.add_child(one)
		out[part] = one
	mmi.multimesh.set_instance_transform(tree["i"], Transform3D(Basis().scaled(Vector3.ZERO), xf.origin))
	return out


func _put_back(tree: Dictionary) -> void:
	var f: Dictionary = faded[tree]
	faded.erase(tree)
	if is_instance_valid(tree["mmi"]):
		(tree["mmi"] as MultiMeshInstance3D).multimesh.set_instance_transform(tree["i"], tree["xf"])
		(f["seen"] as Node).queue_free()
		(f["shade"] as Node).queue_free()
