extends RefCounted
## What Pell Ashby the woodcutter works at (data/thornwatch_woods.json farm "woodcutting"): a dead tree with a
## notch where the axe lands, chips round his boots, the stumps of earlier trees and a stack of cut logs.
##
## The tree stands where the TreeChopping_Loop clip brings the axe: with him at the origin facing +Z, the edge
## stops at about (-0.25, 1.35, 0.86). tests/work_check.gd measures that the blade really reaches the notch, so
## moving or resizing him without the tree fails there.

const TRUNK := Vector2(-0.17, 1.04)     # x, z of the trunk from where he stands
const CUT_AT := Vector2(-0.25, 0.86)    # where the edge stops
const CUT_Y := 1.37
const CUT_DEEP := 0.13
const CUT_TALL := 0.17                  # half the notch's height at the bark
const HEIGHT := 4.6

const LodgeLook = preload("res://scripts/hunters_lodge.gd")

var wb
var wd
var rng := RandomNumberGenerator.new()
var bark: ShaderMaterial
var bark_dark: ShaderMaterial
var sawn: ShaderMaterial
var fresh: Material


## at: where he stands on the ground; face: which way he looks, in radians.
func build(builder, at: Vector3, face: float) -> void:
	wb = builder
	wd = builder.wd
	rng.seed = 1907
	var sh := Shader.new()
	sh.code = LodgeLook.LOG_SHADER
	bark = _wood(sh, "#6f5a48")
	bark_dark = _wood(sh, "#5d4836")
	sawn = _wood(sh, "#c39c6c")
	sawn.set_shader_parameter("cut_end", true)
	fresh = wb.mat("#d9b27a", "", 0.9)
	var g := Node3D.new()
	g.position = at
	g.rotation.y = face
	wb.root.add_child(g)
	_tree(g)
	for s in [Vector3(1.75, 0.22, 0.75), Vector3(-1.95, 0.26, 1.5)]:
		_stump(g, s)
	_stack(g, Vector3(1.75, 0, -1.0))
	_chips(g)


func _wood(sh: Shader, col: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("tint", Color(col))
	return m


## Height of the ground at a spot in g's frame, measured from g.
func _gy(g: Node3D, x: float, z: float) -> float:
	var p := g.transform * Vector3(x, 0, z)
	return wd.ground_y(p.x, p.z) - g.position.y


func _tree(g: Node3D) -> void:
	var foot := _gy(g, TRUNK.x, TRUNK.y)
	var toward := (CUT_AT - TRUNK).normalized()      # from the trunk's middle to the axe
	var seg := 20
	var ys: Array = [-0.25, 0.0, 0.12, 0.3, 0.6, 1.0, CUT_Y - CUT_TALL, CUT_Y - 0.02, CUT_Y + 0.02, CUT_Y + CUT_TALL, 1.9, 2.5, 3.2, 3.9, HEIGHT]
	var rings: Array = []
	for j in ys.size():
		var y: float = ys[j]
		var r := lerpf(0.245, 0.15, clampf(y / HEIGHT, 0.0, 1.0))
		var ring := PackedVector3Array()
		for i in seg:
			var a := TAU * i / seg
			var flare := 0.0 if y > 0.6 else (0.6 - y) * (0.6 - y) * (0.38 + 0.3 * sin(a * 5.0 + 0.6))
			var rr := r * (1.0 + 0.05 * sin(a * 3.0 + y * 1.3)) + flare
			var p := Vector2(cos(a), sin(a)) * rr
			if absf(y - CUT_Y) < 0.05:
				# The notch: a wedge taken out of the side he stands on.
				var most := r - CUT_DEEP
				var d := p.dot(toward)
				if d > most:
					p -= toward * (d - most)
			var top := 0.0 if j < ys.size() - 1 else 0.28 * sin(a * 4.0 + 1.0) + 0.2 * sin(a * 7.0)
			# The tree leans a little away from the cut as it goes up.
			var lean := -toward * maxf(0.0, y - CUT_Y) * 0.045
			ring.append(Vector3(p.x + lean.x, foot + y + top, p.y + lean.y))
		rings.append(ring)
	var skin := SurfaceTool.new()
	skin.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cut := SurfaceTool.new()
	cut.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in rings.size() - 1:
		var notch: bool = ys[j] > CUT_Y - CUT_TALL - 0.01 and ys[j + 1] < CUT_Y + CUT_TALL + 0.01
		for i in seg:
			var i2 := (i + 1) % seg
			var mid := Vector2(cos(TAU * (i + 0.5) / seg), sin(TAU * (i + 0.5) / seg))
			var pale: bool = notch and mid.dot(toward) > 0.55
			var st := cut if pale else skin
			if not pale:
				st.set_smooth_group(0)
			else:
				st.set_smooth_group(-1)
			var u0 := float(i) / seg
			var u1 := float(i + 1) / seg
			var v0: float = ys[j] / HEIGHT
			var v1: float = ys[j + 1] / HEIGHT
			for c in [[rings[j][i], u0, v0], [rings[j][i2], u1, v0], [rings[j + 1][i], u0, v1], [rings[j + 1][i], u0, v1], [rings[j][i2], u1, v0], [rings[j + 1][i2], u1, v1]]:
				st.set_uv(Vector2(c[1], c[2]))
				st.add_vertex(c[0])
	# The broken top.
	var last: PackedVector3Array = rings[-1]
	var mid_top := Vector3.ZERO
	for p in last:
		mid_top += p / seg
	cut.set_smooth_group(-1)
	for i in seg:
		for p in [last[i], last[(i + 1) % seg], mid_top - Vector3(0, 0.2, 0)]:
			cut.set_uv(Vector2.ZERO)
			cut.add_vertex(p)
	var tree := Node3D.new()
	tree.position = Vector3(TRUNK.x, 0, TRUNK.y)
	g.add_child(tree)
	for pair in [[skin, bark], [cut, fresh]]:
		(pair[0] as SurfaceTool).generate_normals()
		var mi := MeshInstance3D.new()
		mi.mesh = (pair[0] as SurfaceTool).commit()
		mi.material_override = pair[1]
		tree.add_child(mi)
	# Dead branches, snapped short, all above his reach.
	for b in [[2.35, 0.4, 0.75, 0.55], [2.9, 2.6, 0.95, 0.5], [3.3, 4.4, 0.6, 0.35], [3.75, 1.5, 0.7, 0.6], [4.0, 3.5, 0.45, 0.4]]:
		var y: float = b[0]
		var out := Vector3(cos(b[1]), 0, sin(b[1]))
		var lean2 := -toward * (y - CUT_Y) * 0.045
		var a := Vector3(lean2.x, foot + y, lean2.y) + out * 0.1
		var e: Vector3 = a + out * float(b[2]) * 0.6 + Vector3(0, float(b[3]) * 0.4, 0)
		_rod(tree, a, e, 0.055, 0.035, bark)
		_rod(tree, e, e + out * float(b[2]) * 0.4 + Vector3(0, float(b[3]) * 0.6, 0), 0.035, 0.008, bark)
	wb._solid(tree, 0)


func _stump(g: Node3D, s: Vector3) -> void:
	var y := _gy(g, s.x, s.z)
	var r := s.y
	_rod(g, Vector3(s.x, y - 0.2, s.z), Vector3(s.x, y + 0.1, s.z), r * 1.35, r * 1.08, bark_dark, 14)
	_rod(g, Vector3(s.x, y + 0.09, s.z), Vector3(s.x, y + 0.36, s.z), r * 1.08, r, bark_dark, 14)
	_rod(g, Vector3(s.x, y + 0.355, s.z), Vector3(s.x, y + 0.368, s.z), r * 0.93, r * 0.93, sawn, 14)


## Cut lengths in a low stack between two stakes.
func _stack(g: Node3D, at: Vector3) -> void:
	var pile := Node3D.new()
	pile.position = Vector3(at.x, _gy(g, at.x, at.z), at.z)
	pile.rotation.y = 0.25
	g.add_child(pile)
	for row in 4:
		var n := 6 - row % 2
		for i in n:
			var r := rng.randf_range(0.092, 0.112)
			var z := (i - (n - 1) / 2.0) * 0.225
			var y := 0.1 + row * 0.185
			var x := rng.randf_range(-0.04, 0.04)
			_rod(pile, Vector3(x - 0.42, y, z), Vector3(x + 0.42, y, z), r, r * 0.95, bark if (row + i) % 3 else bark_dark, 10)
			_rod(pile, Vector3(x - 0.428, y, z), Vector3(x - 0.418, y, z), r * 0.88, r * 0.88, sawn, 10)
			_rod(pile, Vector3(x + 0.418, y, z), Vector3(x + 0.428, y, z), r * 0.84, r * 0.84, sawn, 10)
	for z: float in [-0.74, 0.74]:
		_rod(pile, Vector3(0, -0.2, z), Vector3(0, 0.95, z), 0.035, 0.03, bark_dark, 7)
	wb._solid(pile, 1)


func _chips(g: Node3D) -> void:
	for i in 26:
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.3, 1.0)
		var x := TRUNK.x + cos(a) * d
		var z := TRUNK.y - 0.15 + sin(a) * d
		wb.part(g, wb.box(0.09, 0.02, 0.05), fresh, Vector3(x, _gy(g, x, z) + 0.015, z), Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, 0), Vector3.ONE * rng.randf_range(0.6, 1.2), false)


func _rod(p: Node3D, a: Vector3, b: Vector3, ra: float, rb: float, m: Material, seg: int = 7) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = wb.cyl(snappedf(rb, 0.005), snappedf(ra, 0.005), snappedf(a.distance_to(b), 0.01), seg)
	mi.material_override = m
	var y := (b - a).normalized()
	var x := (Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).cross(y).normalized()
	mi.transform = Transform3D(Basis(x, y, x.cross(y)), (a + b) / 2.0)
	p.add_child(mi)
