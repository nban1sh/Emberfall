extends SceneTree
## Prison cells check: on the gaol's floors the bars, the stone round them and the cave's walls leave no
## gap. Builds each floor and looks straight through the wall line beside and above every cell's front.
## Every line that passes a rock tile or goes over the bars must meet stone. And the bars themselves are never cut away.
## Prints [cells] lines; exit code 1 if something fails.
##   godot --headless --path . --script res://tests/cell_gaps_check.gd
const CryptProps := preload("res://scripts/crypt_props.gd")
var main
var f := 0
var fails := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		for li in main.wd.cr["level_info"]:
			if main.wd.cr["props"].any(func(p): return str(p["kind"]).begins_with("bars") and int(p["level"]) == int(li["n"])):
				_floor(int(li["n"]))
		_never_cut()
		print("[cells] ", "PASS" if fails == 0 else "%d FAILED" % fails)
		quit(1 if fails > 0 else 0)
	return false


## Bars and grates are thin enough to see past, so the cut that hides stonework near the player leaves them whole.
## The stone round them is cut, or it hides a player standing in the cell.
func _never_cut() -> void:
	var stone := main.crypt.cb.props._mat("brick") as ShaderMaterial
	var hides: bool = stone == null or not stone.shader.code.contains("in_the_way(VERTEX")
	print("[cells] the stone round the bars ", "FAIL hides the player" if hides else "gives way to the player")
	if hides:
		fails += 1
	for name in ["cell_bars", "cell_bars_broken", "cell_side", "door_gate_up", "door_gate_down"]:
		var m: Mesh = main.crypt.cb.decor.mesh(name, "gaol")
		var cut := 0
		for s in m.get_surface_count():
			var mat := m.surface_get_material(s) as ShaderMaterial
			if mat != null and mat.shader.resource_path.ends_with("crypt_props.gdshader") and mat.get_shader_parameter("see_past") != true:
				cut += 1
		print("[cells] %s: %d surfaces that vanish near the player" % [name, cut])
		if cut > 0:
			fails += 1


func _floor(n: int) -> void:
	var wd = main.wd
	var node: Node3D = main.crypt.cb.build_level(n)
	var brick: Material = main.crypt.cb.props._mat("brick")
	# everything made of stone: the cave's own walls and ceiling, and the cells' frames
	var solid: Array = []
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh != null and (mi.has_meta("shell") or mi.material_override == brick or mi.get_surface_override_material(0) == brick or mi.mesh.surface_get_material(0) == brick):
			solid.append([mi.global_transform, mi.global_transform.affine_inverse(), mi.mesh.generate_triangle_mesh(), (mi.global_transform * mi.get_aabb()).grow(0.1)])
	var lines := 0
	var open := 0
	var first := ""
	var cells := 0
	for p in wd.cr["props"]:
		if int(p.get("level", 0)) != n or not str(p["kind"]).begins_with("bars"):
			continue
		cells += 1
		var at: Array = p["at"]
		var w := int(p["w"])
		var back := CryptProps.bars_back(wd, at)
		var row := int(floor(float(at[1]))) if back < 0 else int(ceil(float(at[1])))
		var c: Vector3 = wd.ct(float(at[0]), float(at[1]))
		var half: float = w * wd.C * 0.5
		var near: Array = solid.filter(func(q): return (q[3] as AABB).intersects(AABB(c + Vector3(-half - 3, 0, -3), Vector3(half * 2 + 6, 12, 6))))
		var x := -half - 1.0
		while x <= half + 1.0:
			var beside := absf(x) > half
			var tile := int(round(float(at[0]) + signf(x) * (w + 1) * 0.5))
			for h in [0.4, 1.2, 2.2, 3.0, 3.6, 4.6, 5.6, 6.4, 7.0]:
				if h < 3.2 and (not beside or wd.crypt_floor(tile, row)):
					continue
				if beside and wd.crypt_floor(tile, row) and str(p["kind"]) == "bars":
					continue      # its bars turn the corner here: nothing to close beyond it
				# from the hall's side to a little way into the cell
				var a := c + Vector3(x, h, -back * 1.2)
				if h > main.crypt.cb.ch and _above_roof(near, a):
					continue
				lines += 1
				if not _meets(near, a, c + Vector3(x, h, back * 1.3)):
					open += 1
					if first == "":
						first = "%s, %.2f m from the middle, %.1f m up" % [at, x, h]
			x += 0.1
	print("[cells] floor %d: %d cells, %d lines, %d open%s" % [n, cells, lines, open, (" (first at " + first + ")") if open > 0 else ""])
	if open > 0 or lines == 0:
		fails += 1


## Whether a spot is already behind the ceiling, where nobody can look from.
func _above_roof(near: Array, a: Vector3) -> bool:
	return _meets(near, a, Vector3(a.x, main.crypt.cb.y0 + 4.0, a.z))


func _meets(near: Array, a: Vector3, b: Vector3) -> bool:
	for q in near:
		var la: Vector3 = q[1] * a
		var lb: Vector3 = q[1] * b
		if not (q[2] as TriangleMesh).intersect_segment(la, lb).is_empty():
			return true
	return false
