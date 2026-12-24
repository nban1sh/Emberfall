extends SceneTree
## Every tree and bush model must have its far-away picture, taken of the model as it is now, and a
## patch's models and pictures must change places at the same distance.
##   godot --headless --path . --script res://tests/far_trees_check.gd

const FarTrees = preload("res://scripts/far_trees.gd")
var fails := 0


func _ok(good: bool, what: String) -> void:
	print("[far] ", "ok   " if good else "FAIL ", what)
	fails += 0 if good else 1


func _initialize() -> void:
	var game: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var pictures: Dictionary = FarTrees.new().models
	var img: Texture2D = load(FarTrees.DIR + "color.png")
	_ok(img.get_size() == Vector2(FarTrees.CELL * FarTrees.VIEWS, FarTrees.CELL * pictures.size()), "the pictures have the size the game expects")
	for kind in game.wb.veg_meshes:
		if not FarTrees.KINDS.has(str(kind).rstrip("0123456789")):
			continue
		if not pictures.has(kind):
			_ok(false, "%s has a picture" % kind)
			continue
		var high := -INF
		var mesh: Mesh = game.wb.veg_meshes[kind]
		for si in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(si)
			for i in arr[Mesh.ARRAY_INDEX]:
				high = maxf(high, arr[Mesh.ARRAY_VERTEX][i].y)
		_ok(absf(high - float(pictures[kind]["high"])) < 0.05, "%s still has the height in its picture (if not, run the bake again)" % kind)
	for preset in game.gfx.order:
		game.gfx.current = preset
		game.apply_gfx()
		var near := 0
		var far := 0
		var bad := 0
		for v in game.wb.veg_nodes:
			var n: GeometryInstance3D = v["node"]
			if v["kind"] == "fartree":
				far += 1
				bad += int(n.visible and not is_equal_approx(n.visibility_range_begin, FarTrees.FROM))
			elif n.has_meta("far"):
				near += 1
				bad += int(n.visibility_range_end > FarTrees.FROM + 0.01)
		_ok(near > 0 and far > 0 and bad == 0, "%s: %d groups of trees, %d patches of pictures, %d out of step" % [preset, near, far, bad])
	print("[far] ", "PASS" if fails == 0 else "FAIL")
	quit(1 if fails > 0 else 0)
