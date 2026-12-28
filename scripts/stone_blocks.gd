extends RefCounted
## Chunky painted masonry for the fort, in the manner of the crypt's entrance (art-src/crypt-entrance): bevelled
## blocks with worn, pale edges over dark joints, laid as a skin on the outside of a building's stone walls.
## The village kit's walls stay behind it, so rooms, doors and windows are as they were. It wears the crypt's
## own painted stone, in the fort's honey colours. The owner picked the colours from pictures on 2026-12-26.
##
## Make one per building, lay walls with face(), surround(), corner(), ledge() and round_wall(), then done().
## done() makes two meshes: every bevel up close, and flat blocks past FAR metres.

const CryptEntrance = preload("res://scripts/crypt_entrance.gd")
const WALL := ["#c4a47c", "#cfae84", "#b89873", "#c29c82", "#ad9880", "#cba67a"]
const TRIM := ["#e0c397", "#d6b88c", "#e4caa0"]
const SLATE := ["#3d5c9e", "#46669f", "#35508c", "#4a6cae", "#3f5a8e"]      # a roof's (chapel_builder.gd)
const EDGE := "#fff0cf"
const SLATE_EDGE := "#a9bfe6"
const DARK := "#40302a"
const FAR := 45.0
const OUT := 0.2          # how far a wall's blocks stand out from the kit's wall; a few reach 5 cm more
const JOINT := 0.1        # and the dark behind them
const WALL_H := 3.12      # one storey of the kit

static var _mat: ShaderMaterial
var _near := [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array()]
var _far := [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array()]
var _r := RandomNumberGenerator.new()
var _pale := Color(EDGE).srgb_to_linear()
var _dark := Color(DARK).srgb_to_linear()


func _init(seed_v: int = 5) -> void:
	_r.seed = seed_v


func _pick(kind: String) -> Color:
	var a: Array = {"trim": TRIM, "slate": SLATE}.get(kind, WALL)
	return Color(a[_r.randi() % a.size()]).srgb_to_linear() * (1.0 + _r.randf_range(-0.09, 0.09))


func _tri(to: Array, ps: Array, ns: Array, cs: Array, us: Array) -> void:
	var o := [0, 1, 2]
	if (ps[1] - ps[0]).cross(ps[2] - ps[0]).dot(ns[0] + ns[1] + ns[2]) > 0.0:
		o = [0, 2, 1]
	for i in o:
		var c: Color = cs[i]
		to[0].append(ps[i])
		to[1].append(ns[i])
		to[2].append(Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0), 0.9))   # a: how much brushwork shows
		to[3].append(us[i])


func _quad(to: Array, p: Array, n: Array, c: Array, u: Array) -> void:
	_tri(to, [p[0], p[1], p[2]], [n[0], n[1], n[2]], [c[0], c[1], c[2]], [u[0], u[1], u[2]])
	_tri(to, [p[0], p[2], p[3]], [n[0], n[2], n[3]], [c[0], c[2], c[3]], [u[0], u[2], u[3]])


## A block on a wall. q: its four corners on the wall, in order round the edge; out: how far it stands out.
## xf: x along the wall, y up, z out of it. Its back is left out: nobody sees it.
func slab(xf: Transform3D, q: Array, out: float, kind: String = "wall", bev: float = 0.05) -> void:
	var mid := Vector2.ZERO
	for p in q:
		mid += p / 4.0
	var base := _pick(kind)
	var pale := Color(SLATE_EDGE).srgb_to_linear() if kind == "slate" else _pale
	var small := INF
	for i in 4:
		small = minf(small, (q[i] as Vector2).distance_to(q[(i + 1) % 4]))
	bev = minf(bev, small * 0.28)
	var off := Vector2(_r.randf(), _r.randf())
	var rings: Array = []        # [positions, normals, colours, uvs]
	for k in 3:
		var ins: float = [0.0, 0.3 * bev, bev][k]
		var z: float = [0.0, out - 0.3 * bev, out][k]
		var ps: Array = []
		var ns: Array = []
		var cs: Array = []
		var us: Array = []
		for i in 4:
			var a: Vector2 = q[(i + 3) % 4]
			var p: Vector2 = q[i]
			var b: Vector2 = q[(i + 1) % 4]
			var e1 := (p - a).normalized()
			var e2 := (b - p).normalized()
			var in1 := Vector2(-e1.y, e1.x)
			var in2 := Vector2(-e2.y, e2.x)
			if in1.dot(mid - p) < 0.0: in1 = -in1
			if in2.dot(mid - p) < 0.0: in2 = -in2
			var m := (in1 + in2) / maxf(1.0 + in1.dot(in2), 0.3)
			var w := p + m * ins
			ps.append(xf * Vector3(w.x, w.y, z))
			var side := -(in1 + in2).normalized()
			var nn: Vector3 = [Vector3(side.x, side.y, 0.2), Vector3(side.x, side.y, 1.0), Vector3(side.x * 0.12, side.y * 0.12, 1.0)][k]
			ns.append((xf.basis * nn).normalized())
			var c := base * (1.0 + 0.10 * signf(w.y - mid.y))
			if k == 1:
				c = c.lerp(pale, (0.42 + 0.34 * side.y) * _r.randf_range(0.5, 1.25))
			elif k == 0:
				c = c * 0.55
			cs.append(c)
			us.append(Vector2(w.y, w.x) / 0.8 + off + Vector2(z, 0) / 0.8)
		rings.append([ps, ns, cs, us])
	for k in 2:
		var A: Array = rings[k]
		var B: Array = rings[k + 1]
		for i in 4:
			var j := (i + 1) % 4
			_quad(_near, [A[0][i], A[0][j], B[0][j], B[0][i]], [A[1][i], A[1][j], B[1][j], B[1][i]], [A[2][i], A[2][j], B[2][j], B[2][i]], [A[3][i], A[3][j], B[3][j], B[3][i]])
	_quad(_near, rings[2][0], rings[2][1], rings[2][2], rings[2][3])
	# the dark joint round it
	var f := xf.basis * Vector3.BACK
	var back: Array = []
	var flat: Array = []
	for p: Vector2 in q:
		var g := p + (p - mid).normalized() * 0.05
		back.append(xf * Vector3(g.x, g.y, JOINT))
		flat.append(xf * Vector3(p.x, p.y, out))
	_quad(_near, back, [f, f, f, f], [_dark, _dark, _dark, _dark], rings[2][3])
	_quad(_far, back, [f, f, f, f], [_dark, _dark, _dark, _dark], rings[2][3])
	_quad(_far, flat, [f, f, f, f], rings[2][2].map(func(c): return c.lerp(pale, 0.08)), rings[2][3])


func rect(xf: Transform3D, x0: float, x1: float, y0: float, y1: float, out: float, kind: String = "wall", bev: float = 0.05) -> void:
	var g := 0.013
	var j := func() -> float: return _r.randf_range(-0.01, 0.01)
	slab(xf, [Vector2(x0 + g + j.call(), y0 + g + j.call()), Vector2(x1 - g + j.call(), y0 + g + j.call()), Vector2(x1 - g + j.call(), y1 - g + j.call()), Vector2(x0 + g + j.call(), y1 - g + j.call())], out, kind, bev)


## A free-standing block with every edge rounded and worn: corner stones.
## hidden: the sides nobody can see, as [axis, -1 or 1].
func cube(xf: Transform3D, size: Vector3, kind: String = "trim", bev: float = 0.055, hidden: Array = []) -> void:
	var h := size / 2.0
	var base := _pick(kind)
	var off := Vector2(_r.randf(), _r.randf())
	for ax in 3:
		for sg in [-1.0, 1.0]:
			if hidden.has([ax, sg]):
				continue
			var u := (ax + 1) % 3
			var w := (ax + 2) % 3
			var grid: Array = []
			for i in 4:
				for j in 4:
					var p := Vector3.ZERO
					p[ax] = sg * h[ax]
					p[u] = [-h[u], -h[u] + bev, h[u] - bev, h[u]][i]
					p[w] = [-h[w], -h[w] + bev, h[w] - bev, h[w]][j]
					var core := p.clamp(-(h - Vector3.ONE * bev), h - Vector3.ONE * bev)
					var n := (p - core).normalized()
					var c := base * (1.0 + 0.10 * signf(p.y))
					if i in [0, 3] or j in [0, 3]:
						c = c.lerp(_pale, (0.42 + 0.34 * n.y) * _r.randf_range(0.6, 1.15))
					var lead := 1 if ax != 1 else 0
					var other := 3 - ax - lead
					grid.append([xf * (core + n * bev), (xf.basis * n).normalized(), c, Vector2(p[lead], p[other]) / 0.8 + off])
			var f: Vector3 = (xf.basis * Vector3(sg if ax == 0 else 0.0, sg if ax == 1 else 0.0, sg if ax == 2 else 0.0)).normalized()
			var c4: Color = grid[5][2].lerp(_pale, 0.08)
			var o4: Array = []
			for q in [[0, 0, 0], [3, 0, 12], [3, 3, 15], [0, 3, 3]]:
				var p := Vector3.ZERO
				p[ax] = sg * h[ax]
				p[u] = h[u] * (1.0 if q[0] == 3 else -1.0)
				p[w] = h[w] * (1.0 if q[1] == 3 else -1.0)
				o4.append([xf * p, grid[q[2]][3]])
			_quad(_far, o4.map(func(a): return a[0]), [f, f, f, f], [c4, c4, c4, c4], o4.map(func(a): return a[1]))
			for i in 3:
				for j in 3:
					var q := [grid[i * 4 + j], grid[i * 4 + 4 + j], grid[i * 4 + 5 + j], grid[i * 4 + 1 + j]]
					_quad(_near, q.map(func(a): return a[0]), q.map(func(a): return a[1]), q.map(func(a): return a[2]), q.map(func(a): return a[3]))


## Half the width a hole takes out of the wall at height y, its surround included, or -1 where it takes none.
func _gap(o: Dictionary, y: float) -> float:
	var r: float = o["hw"] + o["ring"]
	var up: float = y - o["spring"]
	if o.get("round", false):
		return sqrt(r * r - up * up) if absf(up) < r else -1.0
	if o.get("point", false):
		if y < o["foot"] or up > point_top(o["hw"], o["ring"]):
			return -1.0
		return r if up <= 0.0 else maxf(sqrt(maxf(pow(r + o["hw"], 2.0) - up * up, 0.0)) - o["hw"], 0.0)
	if y < o["foot"] or y > o["spring"] + r:
		return -1.0
	return r if y <= o["spring"] else sqrt(maxf(r * r - pow(y - o["spring"], 2.0), 0.0))


## How high a pointed arch of half width hw rises over its spring, its ring of stones included. Each side is
## drawn round the foot of the other.
static func point_top(hw: float, ring: float = 0.0) -> float:
	return sqrt(pow(2.0 * hw + ring, 2.0) - hw * hw)


## One face of a wall between heights y0 and y1, x from -half to half, round-headed holes left out:
## {"x", "foot", "spring", "hw" half width, "ring" width of the dressed stones round it}. With "point" its head is
## pointed, with "round" it is a circle round "spring". lim: how far the wall reaches to each side at a height, for a gable.
func face(xf: Transform3D, half: float, y0: float, y1: float, holes: Array, high: float = 0.5, long: float = 0.95, lim: Callable = Callable()) -> void:
	var n := maxi(1, int(round((y1 - y0) / high)))
	var hs: Array = []
	var sum := 0.0
	for i in n:
		hs.append(_r.randf_range(0.8, 1.2))
		sum += hs[i]
	var y := y0
	for i in n:
		var t: float = y + hs[i] * (y1 - y0) / sum
		# the free stretches of this course: [left foot, left head, right foot, right head]
		var runs: Array = []
		var ends := [half, half]
		if lim.is_valid():
			ends = [minf(half, lim.call(y)), minf(half, lim.call(t))]
			if ends[1] < 0.05:
				break
		var l := [-ends[0], -ends[1]]
		for o in holes:
			var a := _gap(o, y + 0.01)
			var b := _gap(o, t - 0.01)
			if a < 0.0 and b < 0.0:
				continue
			if a < 0.0:      # the hole's sill lies in this course: stone goes on below it
				a = b
				if o["foot"] - 0.19 - y > 0.1:
					rect(xf, o["x"] - b, o["x"] + b, y, o["foot"] - 0.17, OUT)
			if b < 0.0: b = a if o["spring"] > t else 0.0
			runs.append([l[0], l[1], o["x"] - a, o["x"] - b])
			l = [o["x"] + a, o["x"] + b]
		runs.append([l[0], l[1], ends[0], ends[1]])
		for s in runs:
			var w: float = maxf(s[2] - s[0], s[3] - s[1])
			if w < 0.1:
				continue
			var q := maxi(1, int(round(w / long + (0.3 if i % 2 == 0 else -0.2))))
			var cuts: Array = [0.0]
			var tot := 0.0
			for k in q:
				tot += _r.randf_range(0.7, 1.3)
				cuts.append(tot)
			for k in q:
				var f0: float = cuts[k] / tot
				var f1: float = cuts[k + 1] / tot
				var g := 0.013
				var c := [Vector2(lerpf(s[0], s[2], f0) + g, y + g), Vector2(lerpf(s[0], s[2], f1) - g, y + g), Vector2(lerpf(s[1], s[3], f1) - g, t - g), Vector2(lerpf(s[1], s[3], f0) + g, t - g)]
				if minf(c[1].x - c[0].x, c[2].x - c[3].x) > 0.04:
					slab(xf, c, OUT + _r.randf_range(0.0, 0.05))
		y = t


## The dressed stones round a hole: jambs, wedges, a keystone that stands proud, and a sill under a window.
func surround(xf: Transform3D, o: Dictionary, sill: bool) -> void:
	var x: float = o["x"]
	var r0: float = o["hw"]
	var r1: float = r0 + o["ring"]
	if o.get("round", false):
		_wedges(xf, Vector2(x, o["spring"]), r0, r1, 0.0, TAU, 16)
		return
	var n := maxi(1, int(round((o["spring"] - o["foot"]) / 0.42)))
	for i in n:
		for sx in [-1.0, 1.0]:
			var a: float = x + sx * r0
			var b: float = x + sx * (r1 + (0.1 if i % 2 == 0 else 0.0))
			rect(xf, minf(a, b), maxf(a, b), lerpf(o["foot"], o["spring"], float(i) / n), lerpf(o["foot"], o["spring"], float(i + 1) / n), 0.3, "trim")
	var m := 7 if r0 < 0.5 else 9
	if o.get("point", false):
		for sx in [-1.0, 1.0]:
			_wedges(xf, Vector2(x - sx * r0, o["spring"]), 2.0 * r0, r1 + r0, 0.0 if sx > 0.0 else PI, PI / 3.0 if sx > 0.0 else TAU / 3.0, 4 if r0 < 0.6 else 6, x, sx)
		var top: float = o["spring"] + point_top(r0)
		var tip: float = o["spring"] + point_top(r0, o["ring"]) + 0.14
		slab(xf, [Vector2(x, top - 0.02), Vector2(x + 0.15, top + 0.1), Vector2(x, tip), Vector2(x - 0.15, top + 0.1)], 0.4, "trim")
		m = 0
	for i in m:
		var a := PI * i / m + 0.012
		var b := PI * (i + 1) / m - 0.012
		var key := i == m / 2
		var ro := r1 + (0.14 if key else _r.randf_range(-0.015, 0.03))
		var at := Vector2(x, o["spring"])
		slab(xf, [at + Vector2(cos(a), sin(a)) * r0, at + Vector2(cos(a), sin(a)) * ro, at + Vector2(cos(b), sin(b)) * ro, at + Vector2(cos(b), sin(b)) * r0], 0.4 if key else 0.31, "trim")
	if sill:
		cube(xf * Transform3D(Basis(), Vector3(x, o["foot"] - 0.09, 0.18)), Vector3(r1 * 2.0 + 0.16, 0.2, 0.42), "trim", 0.055, [[2, -1.0]])


## n wedges of an arch round `at`, from angle a0 to a1. side: they stop at x = mid, on that side of it.
func _wedges(xf: Transform3D, at: Vector2, r0: float, r1: float, a0: float, a1: float, n: int, mid: float = 0.0, side: float = 0.0) -> void:
	for i in n:
		var q: Array = []
		var a := lerpf(a0, a1, (i + 0.03) / n)
		var b := lerpf(a0, a1, (i + 0.97) / n)
		var ro := r1 + _r.randf_range(-0.015, 0.03)
		for v in [[a, r0], [a, ro], [b, ro], [b, r0]]:
			var p: Vector2 = at + Vector2(cos(v[0]), sin(v[0])) * v[1]
			if side != 0.0 and (p.x - mid) * side < 0.0:
				p.x = mid
			q.append(p)
		slab(xf, q, 0.31, "trim")


## Stones up a corner, long and short in turn. at: the corner's foot; inward: from it into the building.
func corner(at: Transform3D, y0: float, y1: float, inward: Vector2) -> void:
	var n := maxi(1, int(round((y1 - y0) / 0.5)))
	var h := (y1 - y0) / n
	for i in n:
		var a := 0.98 if i % 2 == 0 else 0.62
		var b := 0.62 if i % 2 == 0 else 0.98
		var out := 0.32
		cube(at * Transform3D(Basis(), Vector3(inward.x * (a / 2.0 - out), y0 + (i + 0.5) * h, inward.y * (b / 2.0 - out))), Vector3(a, h - 0.026, b), "trim", 0.055, [[0, inward.x], [2, inward.y]])


## A round wall of radius r between two heights, round xf's own y axis.
func round_wall(xf: Transform3D, r: float, y0: float, y1: float, high: float = 0.55, long: float = 1.0) -> void:
	var rows := maxi(1, int(round((y1 - y0) / high)))
	var n := int(round(TAU * r / long))
	for i in rows:
		for k in n:
			var b := Basis(Vector3.UP, TAU * (k + 0.5 * (i % 2)) / n)
			# The blocks' faces lie flat, so they are set back by what the round bulges between two of them.
			var half := (r + OUT) * tan(PI / n)
			rect(xf * Transform3D(b, b * Vector3(0, 0, r)), -half, half, lerpf(y0, y1, float(i) / rows), lerpf(y0, y1, float(i + 1) / rows), OUT + _r.randf_range(0.0, 0.03))


static func _mesh(a: Array) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = a[0]
	arr[Mesh.ARRAY_NORMAL] = a[1]
	arr[Mesh.ARRAY_COLOR] = a[2]
	arr[Mesh.ARRAY_TEX_UV] = a[3]
	var uv2 := PackedVector2Array()      # which of the crypt's painted surfaces: 0, stone
	uv2.resize(a[0].size())
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	var st := SurfaceTool.new()
	st.create_from_arrays(arr)
	st.index()
	return st.commit()


## Hangs the finished masonry on g. It throws no shadow: the walls behind it do.
func done(g: Node3D) -> void:
	if _mat == null:
		_mat = CryptEntrance.paint()
	for far in [false, true]:
		var mi := MeshInstance3D.new()
		mi.name = "MasonryFar" if far else "Masonry"
		mi.mesh = _mesh(_far if far else _near)
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if far:
			mi.visibility_range_begin = FAR
			mi.visibility_range_end = 4000.0      # (also keeps static_merge.gd from joining it)
		else:
			mi.visibility_range_end = FAR
		g.add_child(mi)


## The place of one side of a building lw by ld: 0 front (+z), 1 back, 2 east, 3 west, x along the wall.
static func side_of(lw: float, ld: float, side: int) -> Transform3D:
	var b := Basis(Vector3.UP, [0.0, PI, PI / 2.0, -PI / 2.0][side])
	return Transform3D(b, b * Vector3(0, 0, (ld if side < 2 else lw) / 2.0))


## The hole a kit door or window leaves, x along its wall and y the foot of its storey.
static func hole(kind: String, x: float, y: float) -> Dictionary:
	match kind:
		"door":
			return {"x": x, "foot": y - 0.1, "spring": y + 1.76, "hw": 0.6, "ring": 0.3, "door": true}
		"wide":
			return {"x": x, "foot": y + 1.02, "spring": y + 2.06, "hw": 0.68, "ring": 0.26, "door": false}
	return {"x": x, "foot": y + 1.02, "spring": y + 2.17, "hw": 0.44, "ring": 0.24, "door": false}


## The stone storeys from `from` up to `to` (not counted) of a building lw by ld. holes: for each side the holes in
## it, from hole(). plinth: a heavier course at its foot. The blocks may be made bigger for a big building.
func storeys(at: Transform3D, lw: float, ld: float, from: int, to: int, holes: Array, plinth: bool = true, high: float = 0.5, long: float = 0.95) -> void:
	for side in 4:
		var xf := at * side_of(lw, ld, side)
		var half := (lw if side < 2 else ld) / 2.0 - 0.1
		for row in range(from, to):
			var y := row * WALL_H
			var hs: Array = holes[side].filter(func(h): return h["spring"] > y and h["spring"] < y + WALL_H)
			hs.sort_custom(func(p, q): return p["x"] < q["x"])
			var low := y + (0.5 if row == 0 and plinth else (0.06 if row > from else 0.0))
			face(xf, half, low, y + WALL_H - (0.2 if row < to - 1 else 0.0), hs, high, long)
			for h in hs:
				surround(xf, h, not h["door"])
			if row == 0 and plinth:
				ledge(xf, half, -0.1, 0.5, 0.34, hs, long)
			if row < to - 1:
				ledge(xf, half + 0.1, y + WALL_H - 0.2, y + WALL_H + 0.06, 0.36, [], long * 1.35)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			corner(at * Transform3D(Basis(), Vector3(sx * lw / 2.0, 0, sz * ld / 2.0)), from * WALL_H - (0.1 if from == 0 else 0.0), to * WALL_H, Vector2(-sx, -sz))


## The course of dressed stones that closes the top of the masonry where the building goes on in plaster: the
## upper storey stands on it, and not behind the stones' open top. It reaches back past the wall's line, since the
## kit's plaster lies 0.2 m inside it. lw by ld as in storeys(); leave out the sides something else covers.
func coping(lw: float, ld: float, y: float, leave_out: Array = []) -> void:
	for side in 4:
		if not leave_out.has(side):
			var back := Transform3D(Basis(), Vector3(0, 0, -0.24))
			ledge(side_of(lw, ld, side) * back, (lw if side < 2 else ld) / 2.0 + (0.36 if side < 2 else -0.22), y - 0.2, y + 0.06, 0.6, [], 1.3)


## A row of long dressed stones that stands proud of the wall, broken by the doors.
func ledge(xf: Transform3D, half: float, y0: float, y1: float, out: float, holes: Array, long: float) -> void:
	var l := -half
	var parts: Array = []
	for h in holes:
		if h["door"]:
			parts.append([l, h["x"] - h["hw"] - h["ring"]])
			l = h["x"] + h["hw"] + h["ring"]
	parts.append([l, half])
	for p in parts:
		var n := maxi(1, int(round((p[1] - p[0]) / long)))
		for i in n:
			rect(xf, lerpf(p[0], p[1], float(i) / n), lerpf(p[0], p[1], float(i + 1) / n), y0, y1, out, "trim", 0.06)
