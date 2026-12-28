extends RefCounted
## Fort Aldmere's chapel: honey stone with buttresses, pointed windows of stained glass, a rose window over a gabled
## porch, a steep blue slate roof, and a belfry with a spire. Inside, a blue vault with gold stars on stone ribs, pews
## on both sides of an aisle, and the altar under the great window. world_builder.gd _kit_building() calls build().
## Written in the building's own frame: x across, z along, the door in the middle of +z (east or west in the world, by the map's door_side).
## The glass is drawn by art-src/chapel/glass.py.

const StoneBlocks = preload("res://scripts/stone_blocks.gd")
const PaintedFlame = preload("res://scripts/painted_flame.gd")
const ChapelGlass = preload("res://scripts/chapel_glass.gd")
const GLASS := preload("res://assets/buildings/chapel/glass.png")
const GLASS_SHADER := preload("res://assets/shaders/chapel_glass.gdshader")
const LIGHT_SHADER := preload("res://assets/shaders/chapel_light.gdshader")
## Where each window lies in the picture, in pixels. Windows must keep these shapes: a lancet is 4 times as high as
## it is wide, the great window 2.56 times.
const LANCET := Rect2(0, 0, 256, 1024)
const GREAT := Rect2(1024, 0, 400, 1024)
const ROSE := Rect2(1436, 0, 600, 600)
const SHEET := Vector2(2048, 1024)

const TOP := 6.24            # the walls' height (as "wall_h" in the map file, less its rim)
const RIDGE := 11.84         # the roof's planes meet here
const PITCH := 1.32          # metres down for each metre out
const BELFRY_Z := -2.5
const BELFRY_TOP := 14.6
const SPIRE := 6.6
const INNER := 0.355         # from a wall's middle to its dressed face in the room
const GOLD := "#d8a83e"

var wb
var kb
var wd
var hx := 0.0
var hz := 0.0
var turn := PI / 2.0         # the door faces east; -PI / 2 faces it west
var blocks                   # the masonry outside
var inner_mat: ShaderMaterial
var outer_mat: ShaderMaterial
var beam_mat: ShaderMaterial


func build(builder, b: Dictionary) -> void:
	wb = builder
	kb = builder.kb
	wd = builder.wd
	var C: float = wb.C
	var w := float(b["w"]) * C
	var dd := float(b["h"]) * C
	hx = dd / 2.0
	hz = w / 2.0
	var g := Node3D.new()
	g.name = "Chapel"
	g.position = Vector3(float(b["x"]) * C + w / 2.0, wb._bmin(b) + 0.02, float(b["y"]) * C + dd / 2.0)
	turn = -PI / 2.0 if wd.door_side(b) == "w" else PI / 2.0
	g.rotation.y = turn
	wb.root.add_child(g)
	inner_mat = _glass_mat(GLASS_SHADER)
	outer_mat = _glass_mat(GLASS_SHADER)
	beam_mat = _glass_mat(LIGHT_SHADER)
	var hours := ChapelGlass.new()
	hours.inner = inner_mat
	hours.outer = outer_mat
	hours.beams = beam_mat
	g.add_child(hours)
	blocks = StoneBlocks.new(23)
	_walls(g)
	_porch(g)
	_roof(g)
	_belfry(g)
	blocks.done(g)
	kb.top_y["chapel"] = TOP
	kb.floor_tiles(g, hx * 2.0, hz * 2.0, "Floor_UnevenBrick")
	var room: Node3D = wb.fort.inside(g, b, 15.0)
	_shell(room)
	_furnish(room)


# ---------------- windows ----------------
static func lancet(x: float, k: int) -> Dictionary:
	return {"x": x, "foot": 1.45, "spring": 4.46, "hw": 0.48, "ring": 0.22, "door": false, "point": true, "pane": Rect2(LANCET.position + Vector2(k * 256, 0), LANCET.size)}


static func great() -> Dictionary:
	return {"x": 0.0, "foot": 2.2, "spring": 4.91, "hw": 0.8, "ring": 0.26, "door": false, "point": true, "pane": GREAT}


static func rose() -> Dictionary:
	return {"x": 0.0, "foot": 6.75, "spring": 7.9, "hw": 1.15, "ring": 0.26, "door": false, "round": true, "pane": ROSE}


## The windows of one side, x along the wall seen from outside: 0 front, 1 back, 2 east (+x), 3 west.
static func windows(side: int) -> Array:
	match side:
		0: return [lancet(-2.65, 1), lancet(2.65, 1), rose()]
		1: return [lancet(-2.35, 0), great(), lancet(2.35, 0)]
	var out: Array = []
	for i in 4:
		out.append(lancet(-3.75 + 2.5 * i, [2, 0, 3, 1][i if side == 3 else 3 - i]))
	return out


func _glass_mat(sh: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("glass", GLASS)
	return m


## A window's outline on its wall, from the middle of its sill round to the left.
func _outline(o: Dictionary) -> PackedVector2Array:
	var p := PackedVector2Array()
	var x: float = o["x"]
	var y: float = o["spring"]
	var r: float = o["hw"]
	if o.get("round", false):
		for i in 32:
			p.append(Vector2(x, y) + Vector2.from_angle(TAU * i / 32.0) * r)
		return p
	p.append(Vector2(x + r, o["foot"]))
	for i in 9:
		p.append(Vector2(x - r, y) + Vector2.from_angle(PI / 3.0 * i / 8.0) * 2.0 * r)
	for i in range(7, -1, -1):
		p.append(Vector2(x + r, y) + Vector2.from_angle(PI - PI / 3.0 * i / 8.0) * 2.0 * r)
	p.append(Vector2(x - r, o["foot"]))
	return p


## The pane of a window, each point of its outline put in place by `to`. flip: seen from behind, the picture stays right.
func _pane(o: Dictionary, to: Callable, n: Vector3, col: Color = Color.WHITE) -> ArrayMesh:
	var box := Rect2(o["x"] - o["hw"], o["foot"], o["hw"] * 2.0, 0.0)
	box.size.y = o["hw"] * 2.0 * o["pane"].size.y / o["pane"].size.x
	var pts := _outline(o)
	var mid := Vector2(o["x"], box.get_center().y)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(n)
	st.set_color(col)
	for i in pts.size():
		var tri := [mid, pts[i], pts[(i + 1) % pts.size()]]
		var v: Array = tri.map(to)
		if (v[1] - v[0]).cross(v[2] - v[0]).dot(n) > 0.0:
			tri.reverse()
		for p: Vector2 in tri:
			var f := (p - box.position) / box.size
			st.set_uv((o["pane"].position + Vector2(f.x, 1.0 - f.y) * o["pane"].size) / SHEET)
			st.add_vertex(to.call(p))
	return st.commit()


func _put(g: Node3D, mesh: Mesh, m: Material, at: Transform3D = Transform3D.IDENTITY, shadow: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.transform = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(mi)
	return mi


# ---------------- outside ----------------
## Half the width of the end walls at a height: straight up to the eaves, then in along the roof.
static func gable(y: float) -> float:
	return INF if y < TOP else (RIDGE - y) / PITCH - 0.12


func _side(side: int) -> Transform3D:
	return StoneBlocks.side_of(hx * 2.0, hz * 2.0, side)


func _walls(g: Node3D) -> void:
	kb._part(g, wb.box(hx * 2.0 + 0.5, 1.0, hz * 2.0 + 0.5), wb.stone_d, Vector3(0, -0.45, 0))
	var door: Dictionary = StoneBlocks.hole("door", 0.0, 0.0)
	# The village kit's walls stand behind the masonry, as in the fort's other stone buildings.
	for side in 4:
		var xf := _side(side)
		for row in 2:
			for i in int((hx if side < 2 else hz)):
				var x := -(hx if side < 2 else hz) + 1.0 + 2.0 * i
				if side == 0:
					continue
				_kit(g, "Wall_UnevenBrick_Straight", xf, Vector3(x, row * 3.12, 0))
			if side == 0:
				_kit(g, "Wall_UnevenBrick_Door_Round" if row == 0 else "Wall_UnevenBrick_Straight", xf, Vector3(0, row * 3.12, 0))
				for sx in [-1.0, 1.0]:
					_kit(g, "Wall_UnevenBrick_Straight", xf, Vector3(sx * 2.0, row * 3.12, 0))
					_kit(g, "Wall_UnevenBrick_Straight", xf, Vector3(sx * 3.5, row * 3.12, 0), 0.5)
	# What throws the walls' shadows: boards deep inside them. The kit's walls lie right behind the room's plaster,
	# and their own shadows came through it as stripes.
	for side in range(1, 4):
		_put(g, wb.box((hx if side == 1 else hz) * 2.0, TOP, 0.12), wb.stone_d, _side(side) * Transform3D(Basis(), Vector3(0, TOP / 2.0, 0)), true)
	for q in [[-2.35, TOP / 2.0, 3.3, TOP], [2.35, TOP / 2.0, 3.3, TOP], [0.0, 4.55, 1.4, 3.38]]:
		_put(g, wb.box(q[2], q[3], 0.12), wb.stone_d, _side(0) * Transform3D(Basis(), Vector3(q[0], q[1], 0)), true)
	wb._kit_put(g, "Door_1_Round", Vector3(-0.56, 0, hz - 0.12), 1.4)
	for side in 4:
		var xf := _side(side)
		var half := (hx if side < 2 else hz) - 0.1
		var holes := windows(side)
		for o in holes:
			_put(g, _pane(o, func(p): return Vector3(p.x, p.y, 0.21), Vector3.BACK), outer_mat, xf)
			blocks.surround(xf, o, not o.get("round", false))
		if side == 0:
			holes.append(door)
			blocks.surround(xf, door, false)
		holes.sort_custom(func(p, q): return p["x"] < q["x"])
		if side < 2:
			# the last stone under the tip, and one over the rose
			blocks.slab(xf, [Vector2(-0.62, 10.86), Vector2(0.62, 10.86), Vector2(0.05, 11.66), Vector2(-0.05, 11.66)], 0.24, "trim")
			if side == 0:
				blocks.slab(xf, [Vector2(-0.12, 9.05), Vector2(0.12, 9.05), Vector2(0.2, 9.5), Vector2(-0.2, 9.5)], 0.4, "trim")
			blocks.face(xf, half, 0.5, RIDGE - 0.2, holes, 0.5, 0.95, gable)
			var prism := PrismMesh.new()
			prism.size = Vector3(hx * 2.0, hx * PITCH, 0.3)
			_put(g, prism, wb.stone_d, xf * Transform3D(Basis(), Vector3(0, RIDGE - hx * PITCH / 2.0 - 0.1, 0)), true)
		else:
			blocks.face(xf, half, 0.5, TOP, holes)
		blocks.ledge(xf, half, -0.1, 0.5, 0.34, holes, 0.95)
		blocks.ledge(xf, half, 0.98, 1.14, 0.3, holes, 1.3)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			blocks.corner(Transform3D(Basis(), Vector3(sx * hx, 0, sz * hz)), -0.1, TOP, Vector2(-sx, -sz))
		for z in [-2.5, 0.0, 2.5]:
			_buttress(g, _side(2 if sx > 0.0 else 3), z, 5.4)
	for sx in [-1.0, 1.0]:
		_buttress(g, _side(0), sx * (hx - 0.32), 5.0)


func _kit(g: Node3D, nm: String, xf: Transform3D, at: Vector3, sx: float = 1.0) -> void:
	wb._kit_put(g, nm, xf * at, xf.basis.get_euler().y, Vector3(sx, 1, 1), false)


## A buttress against a wall at x along it: a deep lower stage and a slimmer one above, each under a sloping stone.
func _buttress(g: Node3D, xf: Transform3D, x: float, top: float) -> void:
	for st in [[-0.1, 2.5, 0.92, 0.72], [2.5, top, 0.62, 0.58]]:
		var y0: float = st[0]
		var y1: float = st[1]
		var n := int(round((y1 - y0) / 0.52))
		for i in n:
			var h := (y1 - y0) / n
			var wide: float = st[3] + (0.05 if i % 2 == 0 else -0.03)
			blocks.cube(xf * Transform3D(Basis(), Vector3(x, y0 + (i + 0.5) * h, st[2] / 2.0)), Vector3(wide, h - 0.02, st[2]), "trim" if i % 2 == 0 else "wall", 0.055, [[2, -1.0]])
		var lean := Basis(Vector3.RIGHT, 0.75)
		blocks.cube(xf * Transform3D(lean, Vector3(x, y1 + 0.12, st[2] / 2.0 + 0.04)), Vector3(st[3] + 0.14, 0.16, st[2] * 1.15), "trim", 0.05)
	_put(g, wb.box(0.5, top, 0.6), wb.stone_d, xf * Transform3D(Basis(), Vector3(x, top / 2.0, 0.28)), true)
	_block(xf * Vector3(x, 0, 0.46), xf.basis * Vector3(0.38, 0, 0.5))


## Something the player walks round: its middle and half its size, in the building's frame.
func _block(at: Vector3, half: Vector3) -> void:
	var t := Transform3D(Basis(Vector3.UP, turn), _origin())
	var p := t * at
	var h := (t.basis * half).abs()
	wd.add_shape(1, p.x, p.z, h.x, h.z)


func _origin() -> Vector3:
	for b in wd.d["buildings"]:
		if str(b.get("kind", "")) == "chapel":
			return Vector3((float(b["x"]) + float(b["w"]) / 2.0) * wb.C, 0, (float(b["y"]) + float(b["h"]) / 2.0) * wb.C)
	return Vector3.ZERO


## The porch: a pointed arch between two piers, under a gable of its own with the flame in its ring.
func _porch(g: Node3D) -> void:
	var xf := Transform3D(Basis(), Vector3(0, 0, hz + 0.75))
	var o := {"x": 0.0, "foot": -0.1, "spring": 1.75, "hw": 0.86, "ring": 0.28, "door": true, "point": true}
	var lim := func(y: float) -> float: return 1.42 if y < 3.1 else (5.2 - y) / PITCH - 0.06
	blocks.surround(xf, o, false)
	blocks.face(xf, 1.42, 0.0, 4.95, [o], 0.45, 0.6, lim)
	# what the blocks stand on, seen from under the arch
	var back := SurfaceTool.new()
	back.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 24
	for i in steps:
		var y0 := 5.1 * i / steps
		var y1 := 5.1 * (i + 1) / steps
		for sx in [-1.0, 1.0]:
			var q: Array = []
			for y in [y0, y1]:
				var up: float = y - 1.75
				var hole := 0.86 if up <= 0.0 else maxf(sqrt(maxf(1.72 * 1.72 - up * up, 0.0)) - 0.86, 0.0)
				var out := maxf(lim.call(y), hole)
				q.append_array([Vector3(sx * hole, y, 0), Vector3(sx * out, y, 0)])
			for k in [0, 1, 3, 0, 3, 2]:
				back.set_normal(Vector3.FORWARD)
				back.add_vertex(q[k])
	_put(g, back.commit(), wb.art.paint_2s("#6d5f4c", 1, 1.0, 0.92), xf, true)
	for sx in [-1.0, 1.0]:
		_put(g, wb.box(0.5, 3.1, 0.62), wb.stone_d, Transform3D(Basis(), Vector3(sx * 1.14, 1.5, hz + 0.45)), true)
		blocks.face(Transform3D(Basis(Vector3.UP, sx * PI / 2.0), Vector3(sx * 1.4, 0, hz + 0.45)), 0.36, 0.0, 3.1, [], 0.45, 0.8)
		blocks.cube(Transform3D(Basis(), Vector3(sx * 1.2, 0.16, hz + 0.62)), Vector3(0.78, 0.5, 0.86), "trim")
		_block(Vector3(sx * 1.22, 0, hz + 0.6), Vector3(0.36, 0, 0.45))
		_slates(Transform3D(Basis(), Vector3(0, 5.2, hz + 0.45)), sx, 1.72, 0.95)
		_coping(xf * Transform3D(Basis(), Vector3(0, 5.32, 0.1)), sx, 1.85, 5)
	_emblem(g, xf * Vector3(0, 4.0, 0.34), 0.27)
	kb._part(g, wb.box(2.6, 0.12, 0.7), wb.stone, Vector3(0, 0.0, hz + 1.35))
	for sx in [-1.0, 1.0]:
		kb.sconce(g, Vector3(sx * 1.24, 2.2, hz + 1.04), 0.0)


## A gold flame in a ring, the fort's emblem.
func _emblem(g: Node3D, at: Vector3, r: float, ry: float = 0.0) -> void:
	var gold: Material = wb.mat(GOLD, "#4a3208", 0.35)
	var t := TorusMesh.new()
	t.inner_radius = r * 0.82
	t.outer_radius = r
	t.rings = 20
	t.ring_segments = 6
	var b := Basis(Vector3.UP, ry)
	_put(g, t, gold, Transform3D(b * Basis(Vector3.RIGHT, PI / 2.0), at))
	var prof := [Vector2(0, -0.62), Vector2(0.30, -0.42), Vector2(0.38, -0.12), Vector2(0.26, 0.2), Vector2(0.12, 0.42), Vector2(0.0, 0.74)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in prof.size() - 1:
		for k in 8:
			var ring := func(p: Vector2, j: int) -> Vector3: return Vector3(cos(TAU * j / 8.0) * p.x, p.y, sin(TAU * j / 8.0) * p.x * 0.5) * r
			var q := [ring.call(prof[i], k), ring.call(prof[i], k + 1), ring.call(prof[i + 1], k + 1), ring.call(prof[i + 1], k)]
			for j in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(q[j])
	st.generate_normals()
	_put(g, st.commit(), gold, Transform3D(b, at))


## One plane of a roof whose ridge runs along z through at, on the side sx: slates `down` metres out from the ridge.
func _slates(at: Transform3D, sx: float, down: float, along: float) -> void:
	var slope := Vector3(-sx, PITCH, 0).normalized()
	var n := Vector3(sx * PITCH, 1, 0).normalized()
	var long := down * sqrt(1.0 + PITCH * PITCH)
	var xf := at * Transform3D(Basis(slope.cross(n), slope, n), Vector3(sx * down, -PITCH * down, 0))
	var rows := int(round(long / 0.52))
	var cols := maxi(1, int(round(along / 0.62)))
	for i in rows:
		var h := long / rows
		var course := xf * Transform3D(Basis(Vector3.RIGHT, -0.09), Vector3(0, i * h, 0.02))
		var x := -along / 2.0
		for k in cols + 1:
			var w := along / cols * (0.5 if i % 2 == 1 and (k == 0 or k == cols) else 1.0)
			if x + w > along / 2.0 + 0.01:
				break
			blocks.rect(course, x, x + w, -0.05, h + 0.02, 0.16, "slate", 0.05)
			x += w


## Stones up one slope of a gable, from the eaves to the tip at `at`.
func _coping(at: Transform3D, sx: float, down: float, n: int) -> void:
	var slope := Vector3(-sx, PITCH, 0).normalized()
	var up := Vector3(sx * PITCH, 1, 0).normalized()
	var long := down * sqrt(1.0 + PITCH * PITCH)
	for i in n:
		var m := (i + 0.5) * long / n
		blocks.cube(at * Transform3D(Basis(slope, up, slope.cross(up)), Vector3(sx * down, -PITCH * down, 0) + slope * m), Vector3(long / n - 0.02, 0.24, 0.56), "trim", 0.05)


func _roof(g: Node3D) -> void:
	var out := hx + 0.72
	for sx in [-1.0, 1.0]:
		var a := atan(PITCH)
		var long := out * sqrt(1.0 + PITCH * PITCH)
		var under := Vector3(sx * out / 2.0, RIDGE - PITCH * out / 2.0, 0) - Vector3(sx * PITCH, 1, 0).normalized() * 0.08
		_put(g, wb.box(long, 0.14, hz * 2.0 - 0.1), wb.darkw, Transform3D(Basis(Vector3.BACK, -sx * a), under), true)
		_slates(Transform3D(Basis(), Vector3(0, RIDGE, 0)), sx, out, hz * 2.0 - 0.3)
		for sz in [-1.0, 1.0]:
			_coping(Transform3D(Basis(), Vector3(0, RIDGE + 0.2, sz * hz)), sx, hx + 0.62, 9)
	for i in 14:
		var z := -hz + 0.65 + i * 0.68
		if absf(z - BELFRY_Z) > 1.2:
			blocks.cube(Transform3D(Basis(Vector3.BACK, PI / 4.0), Vector3(0, RIDGE + 0.06, z)), Vector3(0.3, 0.3, 0.66), "slate", 0.05)
	# a stone knob and the emblem on the front gable's tip
	blocks.cube(Transform3D(Basis(), Vector3(0, RIDGE + 0.42, hz)), Vector3(0.42, 0.4, 0.5), "trim")
	_emblem(g, Vector3(0, RIDGE + 1.05, hz), 0.42)


## The belfry sits astride the ridge: a square lantern of stone, open on every side, and an eight-sided spire.
func _belfry(g: Node3D) -> void:
	var half := 1.15
	var at := Transform3D(Basis(), Vector3(0, 0, BELFRY_Z))
	var o := {"x": 0.0, "foot": 12.35, "spring": 13.2, "hw": 0.45, "ring": 0.2, "door": false, "point": true}
	for side in 4:
		var xf := at * StoneBlocks.side_of(half * 2.0, half * 2.0, side)
		blocks.face(xf, half - 0.1, 10.0, BELFRY_TOP, [o], 0.45, 0.7)
		blocks.surround(xf, o, true)
		blocks.ledge(xf, half + 0.2, BELFRY_TOP - 0.12, BELFRY_TOP + 0.14, 0.42, [], 0.9)
		blocks.ledge(xf, half + 0.1, 11.9, 12.08, 0.32, [], 0.9)
		# the wall behind the blocks: two jambs, and what lies under and over the opening
		for q in [[-0.8, 13.2, 0.7, 2.8], [0.8, 13.2, 0.7, 2.8], [0.0, 14.3, 1.0, 0.65]]:
			_put(g, wb.box(q[2], q[3], 0.16), wb.stone_d, xf * Transform3D(Basis(), Vector3(q[0], q[1], -0.08)), true)
	_put(g, wb.box(2.3, 1.45, 2.3), wb.stone_d, at * Transform3D(Basis(), Vector3(0, 11.6, 0)), true)
	_put(g, wb.box(2.6, 0.12, 2.6), wb.stone_d, at * Transform3D(Basis(), Vector3(0, BELFRY_TOP, 0)), true)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var c := Vector3(sx * half, 0, sz * half)
			blocks.corner(at * Transform3D(Basis(), c), 10.0, BELFRY_TOP, Vector2(-sx, -sz))
			# a pinnacle over each corner
			var pin := c * 1.12
			blocks.cube(at * Transform3D(Basis(), pin + Vector3(0, BELFRY_TOP + 0.45, 0)), Vector3(0.46, 0.7, 0.46), "trim")
			_put(g, wb.cyl(0.0, 0.33, 1.1, 4), wb.mat("#4a68a6"), at * Transform3D(Basis(Vector3.UP, PI / 4.0), pin + Vector3(0, BELFRY_TOP + 1.35, 0)), true)
	# the bell on its beam
	var bronze: Material = wb.mat("#b9862f", "", 0.35)
	_put(g, wb.box(2.2, 0.16, 0.18), wb.darkw, at * Transform3D(Basis(), Vector3(0, 14.05, 0)))
	for p in [[0.16, 0.26, 0.16, 13.86], [0.26, 0.32, 0.34, 13.62], [0.32, 0.46, 0.2, 13.36]]:
		_put(g, wb.cyl(p[0], p[1], p[2], 14), bronze, at * Transform3D(Basis(), Vector3(0, p[3], 0)))
	# the spire
	var r := 1.36
	var turn := TAU / 8.0
	var lean := Vector2(-r, SPIRE).normalized()       # up a face: inward, up
	var long := Vector2(r, SPIRE).length()
	_put(g, wb.cyl(0.02, r / cos(turn / 2.0) - 0.04, SPIRE, 8), wb.darkw, at * Transform3D(Basis(Vector3.UP, turn / 2.0), Vector3(0, BELFRY_TOP + 0.1 + SPIRE / 2.0, 0)), true)
	for k in 8:
		var rot := Basis(Vector3.UP, k * turn)
		var up := rot * Vector3(0, lean.y, lean.x)
		var n := rot * Vector3(0, -lean.x, lean.y)
		var xf := at * Transform3D(Basis(up.cross(n), up, n), Vector3(0, BELFRY_TOP + 0.1, 0) + rot * Vector3(0, 0, r))
		var rows := 12
		for i in rows:
			var y0 := i * long / rows
			var y1 := (i + 1) * long / rows
			var w0 := r * tan(turn / 2.0) * (1.0 - y0 / long)
			var w1 := r * tan(turn / 2.0) * (1.0 - y1 / long)
			var course := xf * Transform3D(Basis(Vector3.RIGHT, -0.09), Vector3(0, y0, 0.03))
			var cuts := [-1.0, 0.0, 1.0] if i < 5 and i % 2 == 0 else ([-1.0, -0.4, 0.4, 1.0] if i < 5 else [-1.0, 1.0])
			for c in cuts.size() - 1:
				blocks.slab(course, [Vector2(cuts[c] * w0 + 0.01, 0), Vector2(cuts[c + 1] * w0 - 0.01, 0), Vector2(cuts[c + 1] * w1 - 0.01, y1 - y0), Vector2(cuts[c] * w1 + 0.01, y1 - y0)], 0.15, "slate", 0.04)
	var tip := Vector3(0, BELFRY_TOP + 0.1 + SPIRE, BELFRY_Z)
	_put(g, wb.cyl(0.05, 0.07, 1.0, 8), wb.mat(GOLD, "#4a3208", 0.35), Transform3D(Basis(), tip + Vector3(0, 0.1, 0)))
	_put(g, wb.sph(0.17), wb.mat(GOLD, "#4a3208", 0.35), Transform3D(Basis(), tip + Vector3(0, 0.1, 0)))
	_emblem(g, tip + Vector3(0, 0.95, 0), 0.5)


# ---------------- inside ----------------
## The vault's curve on the side +x: t 0 at the wall, 1 at the crown. It stays under the roof's boards.
func _arc(t: float) -> Vector2:
	var a := Vector2(hx - INNER, 5.95)
	return a.bezier_interpolate(Vector2(3.3, 7.6), Vector2(1.6, 9.1), Vector2(0, 9.9), t)


## Walls, vault, ribs and glass, as seen from the room.
func _shell(g: Node3D) -> void:
	var st := StoneBlocks.new(31)
	var wall: Material = wb.art.paint("#dccaa6", 5, 1.0, 0.95)      # limewash
	var ix := hx - INNER
	var iz := hz - INNER
	for sx in [-1.0, 1.0]:
		kb._part(g, wb.box(0.04, 6.0, iz * 2.0), wall, Vector3(sx * (ix + 0.02), 3.0, 0), Vector3.ZERO, false)
	kb._part(g, wb.box(ix * 2.0, 6.0, 0.04), wall, Vector3(0, 3.0, -iz - 0.02), Vector3.ZERO, false)
	for q in [[-(ix + 0.62) / 2.0, 3.0, ix - 0.62, 6.0], [(ix + 0.62) / 2.0, 3.0, ix - 0.62, 6.0], [0.0, 4.25, 1.24, 3.5]]:
		kb._part(g, wb.box(q[2], q[3], 0.04), wall, Vector3(q[0], q[1], iz + 0.02), Vector3.ZERO, false)
	# the ends above the walls, and the vault itself
	var ends := SurfaceTool.new()
	var sky := SurfaceTool.new()
	ends.begin(Mesh.PRIMITIVE_TRIANGLES)
	sky.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 14
	for i in steps:
		var a := _arc(float(i) / steps)
		var b := _arc(float(i + 1) / steps)
		for sz in [-1.0, 1.0]:
			_quad(ends, [Vector3(-a.x, a.y, sz * iz), Vector3(a.x, a.y, sz * iz), Vector3(b.x, b.y, sz * iz), Vector3(-b.x, b.y, sz * iz)], Vector3(0, 0, -sz))
		for sx in [-1.0, 1.0]:
			_quad(sky, [Vector3(sx * a.x, a.y, -iz), Vector3(sx * a.x, a.y, iz), Vector3(sx * b.x, b.y, iz), Vector3(sx * b.x, b.y, -iz)], Vector3(-sx * (b.y - a.y), -(a.x - b.x), 0).normalized())
	_put(g, ends.commit(), wall)
	_put(g, sky.commit(), wb.mat("#2b4690", "#0a1230"))
	_stars(g, iz)
	for z in [-2.5, 0.0, 2.5]:
		for sx in [-1.0, 1.0]:
			# a slim pier up the wall, its capital, and the rib over the vault
			for i in 9:
				st.cube(Transform3D(Basis(), Vector3(sx * (ix - 0.1), 0.3 + i * 0.6, z)), Vector3(0.24, 0.58, 0.42 if i > 0 else 0.6), "trim" if i % 2 == 0 else "wall", 0.05, [[0, sx]])
			st.cube(Transform3D(Basis(), Vector3(sx * (ix - 0.16), 5.62, z)), Vector3(0.44, 0.4, 0.62), "trim", 0.06, [[0, sx]])
			for i in 8:
				var a := _arc(i / 8.0)
				var b := _arc((i + 1) / 8.0)
				var dir := Vector3(sx * (b.x - a.x), b.y - a.y, 0).normalized()
				var mid := Vector3(sx * (a.x + b.x) / 2.0, (a.y + b.y) / 2.0, z)
				st.cube(Transform3D(Basis(dir, Vector3(-dir.y, dir.x, 0), Vector3.BACK), mid), Vector3(a.distance_to(b) + 0.02, 0.3, 0.32), "trim", 0.05)
	for side in 4:
		var b := Basis(Vector3.UP, [PI, 0.0, -PI / 2.0, PI / 2.0][side])
		var half := ix if side < 2 else iz
		var xf := Transform3D(b, -(b * Vector3(0, 0, iz if side < 2 else ix)))
		st.ledge(xf, half, 5.82, 6.06, 0.24, [], 1.2)
		for o: Dictionary in windows(side):
			var seen := o.duplicate()
			seen["x"] = -o["x"]
			seen["ring"] = 0.15
			_put(g, _pane(seen, func(p): return Vector3(p.x, p.y, 0.03), Vector3.BACK), inner_mat, xf)
			# (half as deep as outside: the room is small)
			st.surround(xf * Transform3D(Basis.from_scale(Vector3(1, 1, 0.5)), Vector3.ZERO), seen, not o.get("round", false))
	st.done(g)
	for mi in g.get_children():
		if str(mi.name).begins_with("MasonryFar"):
			mi.free()             # nobody sees the room from that far
	_beams(g, ix)


func _quad(st: SurfaceTool, q: Array, n: Vector3) -> void:
	var order := [0, 1, 2, 0, 2, 3]
	if (q[1] - q[0]).cross(q[2] - q[0]).dot(n) > 0.0:
		order.reverse()
	for i in order:
		st.set_normal(n)
		st.set_uv(Vector2(q[i].x + q[i].z, q[i].y))
		st.add_vertex(q[i])


## Gold stars painted on the vault, in rows between the ribs.
func _stars(g: Node3D, iz: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx in [-1.0, 1.0]:
		for row in 9:
			var t := 0.07 + row * 0.105
			var p := _arc(t)
			var q := _arc(t + 0.02)
			var up := Vector3(sx * (q.x - p.x), q.y - p.y, 0).normalized()
			var n := Vector3(-sx * up.y, sx * up.x, 0)
			if n.y > 0.0:
				n = -n
			var k := 0
			var z := -iz + (0.35 if row % 2 == 0 else 0.7)
			while z < iz - 0.2:
				var r := 0.13 if (k + row) % 3 == 0 else 0.085
				var c := Vector3(sx * p.x, p.y, z) + n * 0.025
				for i in 10:
					var v := func(j: int) -> Vector3:
						var a := TAU * j / 10.0
						return c + (up * cos(a) + Vector3.BACK * sin(a)) * r * (1.0 if j % 2 == 0 else 0.42)
					var tri := [c, v.call(i), v.call(i + 1)]
					if (tri[1] - tri[0]).cross(tri[2] - tri[0]).dot(n) > 0.0:
						tri.reverse()
					for w in tri:
						st.set_normal(n)
						st.add_vertex(w)
				z += 0.7
				k += 1
	_put(g, st.commit(), wb.mat("#f0c65a", "#8a5f14", 0.4))


## The sun through the southern windows (-x): their pictures on the floor and the shafts they fall in.
func _beams(g: Node3D, ix: float) -> void:
	for o: Dictionary in windows(3):
		var z: float = o["x"]
		var down := func(p: Vector2) -> Vector3: return Vector3(-ix + p.y * 0.78, 0.115, p.x)
		_put(g, _pane(o, down, Vector3.UP, Color(0.5, 0.5, 0.5, 1.0)), beam_mat)
		if z > 3.0:
			continue              # its shaft would hang in the doorway
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_normal(Vector3.BACK)
		st.set_color(Color(1.0, 0.86, 0.66, 0.05))
		for off in [-0.3, 0.0, 0.3]:
			var hi := 5.2 - absf(off) * 1.4
			var q := [[Vector3(-ix, 1.45, z + off), Vector2(0, 0)], [Vector3(-ix, hi, z + off), Vector2(0, 1)],
				[Vector3(-ix + hi * 0.78, 0.1, z + off), Vector2(1, 1)], [Vector3(-ix + 1.13, 0.1, z + off), Vector2(1, 0)]]
			for i in [0, 1, 2, 0, 2, 3]:
				st.set_uv(q[i][1])
				st.add_vertex(q[i][0])
		_put(g, st.commit(), beam_mat)


func _furnish(g: Node3D) -> void:
	var gold: Material = wb.mat(GOLD, "#3a2a08", 0.35)
	var iz := hz - INNER
	var pale: Material = wb.art.paint("#cbb48c", 1, 1.0, 0.92)
	# The aisle's carpet, deep red with gold edges.
	kb._part(g, wb.box(1.3, 0.02, 7.0), wb.mat("#7a2330", "", 0.95), Vector3(0, 0.085, 1.0), Vector3.ZERO, false)
	for sx in [-1.0, 1.0]:
		kb._part(g, wb.box(0.08, 0.022, 7.0), wb.mat("#c8a040", "", 0.6), Vector3(sx * 0.55, 0.086, 1.0), Vector3.ZERO, false)
	# The altar on its step, under the great window: a white cloth, a red one across it, and a flame that never
	# goes out in a gold ring.
	var az := -iz + 0.75
	kb._part(g, wb.box(3.6, 0.2, 1.7), pale, Vector3(0, 0.1, az + 0.1))
	kb._part(g, wb.box(2.5, 0.92, 0.85), wb.stone, Vector3(0, 0.66, az))
	for sx in [-1.0, 0.0, 1.0]:
		kb._part(g, wb.box(0.2, 0.86, 0.92), pale, Vector3(sx * 1.12, 0.64, az))
	kb._part(g, wb.box(2.75, 0.12, 1.0), pale, Vector3(0, 1.16, az))
	kb._part(g, wb.box(2.3, 0.03, 1.04), wb.mat("#ece4d2", "", 0.95), Vector3(0, 1.235, az), Vector3.ZERO, false)
	kb._part(g, wb.box(2.3, 0.26, 0.02), wb.mat("#ece4d2", "", 0.95), Vector3(0, 1.1, az + 0.52), Vector3.ZERO, false)
	kb._part(g, wb.box(0.7, 0.72, 0.025), wb.mat("#7a2330", "", 0.95), Vector3(0, 0.88, az + 0.525), Vector3.ZERO, false)
	_emblem(g, Vector3(0, 0.9, az + 0.545), 0.2)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.27
	ring.outer_radius = 0.33
	ring.rings = 24
	ring.ring_segments = 8
	_put(g, ring, gold, Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, 1.75, az - 0.1)))
	kb._part(g, wb.cyl(0.05, 0.18, 0.2, 10), gold, Vector3(0, 1.34, az - 0.1), Vector3.ZERO, false)
	kb._part(g, wb.cyl(0.13, 0.05, 0.09, 10), gold, Vector3(0, 1.52, az - 0.1), Vector3.ZERO, false)
	kb.flame(g, Vector3(0, 1.66, az - 0.1), 0.85)
	for sx in [-1.0, 1.0]:
		for k in 2:
			kb._part(g, wb.cyl(0.05, 0.09, 0.1, 8), gold, Vector3(sx * (0.62 + k * 0.32), 1.3, az - 0.12), Vector3.ZERO, false)
			kb.candle(g, Vector3(sx * (0.62 + k * 0.32), 1.35, az - 0.12), 0.34 - 0.1 * k)
	kb.prop(g, "props/stylized-armory/Book.005.fbx", Vector3(0.62, 1.25, az + 0.22), 0.3, 0.07)
	kb.solid(g, Vector3(0, 0, az + 0.05), 3.6, 1.9, 1.4)
	# Tall candle stands on either side of it.
	for sx in [-1.0, 1.0]:
		var cp := Vector3(sx * 2.1, 0, az + 0.6)
		kb._part(g, wb.cyl(0.12, 0.24, 0.12, 10), gold, cp + Vector3(0, 0.1, 0), Vector3.ZERO, false)
		kb._part(g, wb.cyl(0.035, 0.05, 1.5, 8), gold, cp + Vector3(0, 0.8, 0), Vector3.ZERO, false)
		kb._part(g, wb.cyl(0.2, 0.08, 0.1, 10), gold, cp + Vector3(0, 1.55, 0), Vector3.ZERO, false)
		kb.candle(g, cp + Vector3(0, 1.6, 0), 0.32)
		kb.solid(g, cp, 0.45, 0.45, 1.6)
	# Sister Wren's candles, one for each of the people outside the walls: three steps of them on the left.
	var vx := -2.85
	for k in 3:
		kb._part(g, wb.box(1.2, 0.08, 0.24), wb.darkw, Vector3(vx, 0.72 + k * 0.2, -iz + 0.7 - k * 0.2), Vector3.ZERO, false)
		for i in 5:
			var out := (i * 7 + k * 3) % 5 == 0       # a few have not been lit yet
			var p := Vector3(vx - 0.46 + i * 0.23, 0.76 + k * 0.2, -iz + 0.7 - k * 0.2)
			if out:
				kb._part(g, wb.cyl(0.035, 0.04, 0.16, 8), wb.mat("#efe6cf"), p + Vector3(0, 0.08, 0), Vector3.ZERO, false)
			else:
				kb.candle(g, p, 0.1 + 0.03 * ((i + k) % 3))
	for sx in [-1.0, 1.0]:
		kb._part(g, wb.box(0.08, 1.12, 0.62), wb.darkw, Vector3(vx + sx * 0.6, 0.56, -iz + 0.5), Vector3.ZERO, false)
	kb.solid(g, Vector3(vx, 0, -iz + 0.45), 1.35, 0.9, 1.2)
	# The bell rope on the right, tied off on the wall, and a lectern.
	var rope: Material = wb.mat("#c9a86a", "", 0.95)
	kb._part(g, wb.cyl(0.025, 0.025, 7.6, 6), rope, Vector3(3.0, 5.0, -iz + 0.4), Vector3.ZERO, false)
	kb._part(g, wb.cyl(0.055, 0.06, 0.7, 8), wb.mat("#7a2330", "", 0.95), Vector3(3.0, 1.5, -iz + 0.4), Vector3.ZERO, false)
	kb._part(g, wb.sph(0.08), rope, Vector3(3.0, 1.12, -iz + 0.4), Vector3.ZERO, false)
	kb.solid(g, Vector3(3.0, 0, -iz + 0.4), 0.9, 0.9, 1.2)
	var lc := Vector3(2.3, 0, -2.35)
	kb._part(g, wb.cyl(0.2, 0.28, 0.1, 8), wb.darkw, lc + Vector3(0, 0.1, 0))
	kb._part(g, wb.box(0.14, 1.05, 0.14), wb.darkw, lc + Vector3(0, 0.6, 0))
	kb._part(g, wb.box(0.66, 0.06, 0.5), wb.wood, lc + Vector3(0, 1.15, 0), Vector3(-0.35, 0, 0))
	kb.prop(g, "props/stylized-armory/Book.001.fbx", lc + Vector3(0, 1.2, 0), 0.0, 0.06)
	kb.solid(g, lc, 0.6, 0.6, 1.3)
	# Pews on both sides of the aisle, and a font by the door.
	for pz in [-0.75, 0.85, 2.45]:
		for sx in [-1.0, 1.0]:
			kb.pew(g, Vector3(sx * 2.2, 0, pz), 2.5)
	var fp := Vector3(2.6, 0, 3.95)
	kb._part(g, wb.cyl(0.38, 0.46, 0.18, 8), wb.stone_d, fp + Vector3(0, 0.14, 0))
	kb._part(g, wb.cyl(0.18, 0.24, 0.6, 8), wb.stone, fp + Vector3(0, 0.5, 0))
	kb._part(g, wb.cyl(0.46, 0.24, 0.32, 8), wb.stone, fp + Vector3(0, 0.92, 0))
	kb._part(g, wb.cyl(0.38, 0.38, 0.02, 8), wb.mat("#4f86a8", "#10222c", 0.08), fp + Vector3(0, 1.08, 0), Vector3.ZERO, false)
	kb.solid(g, fp, 0.95, 0.95, 1.1, 1.08)
	kb.prop(g, "props/stylized-armory/Vase.012.fbx", Vector3(-3.0, 0, 4.0), 0.0, 0.8)
	kb.prop(g, "props/stylized-armory/Plant.002.fbx", Vector3(-3.0, 0.75, 4.0), 0.0, 0.6)
	kb.solid(g, Vector3(-3.0, 0, 4.0), 0.8, 0.8, 1.4)
	for sx in [-1.0, 1.0]:
		kb.sconce(g, Vector3(sx * (hx - INNER - 0.22), 2.7, 0.0), -sx * PI / 2.0)
	kb.chandelier(g, Vector3(0, 5.0, 1.2), _arc(1.0).y)
	kb.lamp(g, Vector3(0, 2.7, az + 1.5), "#ffc883", 9.0)
