extends RefCounted
## Fort Aldmere's walls, towers, square and town houses, drawn as a fort that grew in three steps:
## the old keep ward on its mound (rough, mossy, half ruined on the inside), the stone bailey round
## the square, and the timber quarter that was fenced in last. The layout is data: "fort" and
## "courtyard" in data/thornwatch_woods.json. The ground under it is shaped by world_data.gd.
##
## To stay cheap to draw, everything still is gathered into one mesh per material per 24 m cell
## (_box, _tri and the rest only collect triangles; _flush makes the meshes). The insides of the
## walk-in buildings are only shown while someone could see them (tick).

const StoneBlocks = preload("res://scripts/stone_blocks.gd")
const StaticMerge = preload("res://scripts/static_merge.gd")
const CELL := 24.0
const KIT := "res://assets/buildings/village/"

const Stables = preload("res://scripts/stables.gd")

var wb        # world_builder.gd
var wd        # world_data.gd
var C := 2.0
var stone: Material      # vertex colour carries the tint, so all three ages share one material
var timber: Material
var roof: Material
var cobbles: Material
var paint_vc: Material   # cloth, iron, leaves
var _bins := {}          # [material, cell, casts shadow] -> [vertices, normals, colours]
var _rng := RandomNumberGenerator.new()

const STONE_LIFT := Color(1.66, 1.58, 1.45)
const OLD := Color("#c6aa86")
const OLD_DARK := Color("#a08463")
const MOSS := Color("#8d8a50")
const MID := Color("#e8d0a8")
const MID_TRIM := Color("#cdb088")
const LOG := Color("#8a6a48")
const LOG_NEW := Color("#b08c5e")
const DARK_WOOD := Color("#5a4230")


func setup(builder) -> void:
	wb = builder
	wd = builder.wd
	C = wd.C
	_rng.seed = 1187
	if wb.assets != null and wb.assets.has_tex("keep_wall"):
		stone = wb.assets.surface_mat("keep_wall", STONE_LIFT, true)   # painted round mid grey; the vertex colours only darken
	else:
		stone = wb.art.paint("#ffffff", 1, 1.0, 0.92, true)
	timber = wb.art.paint("#ffffff", 3, 2.0, 0.9, true)
	roof = wb.art.paint("#ffffff", 2, 1.0, 0.8, true)
	cobbles = wb.art.paint("#ffffff", 4, 1.35, 0.95, true)
	paint_vc = wb.plain_vc


## Walls, towers and the gate. Called before the buildings.
func build_walls() -> void:
	var fo: Dictionary = wd.d["fort"]
	for w in fo["walls"]:
		if str(w["style"]) == "timber":
			_palisade(w)
		else:
			_stone_wall(w)
	for t in fo["towers"]:
		_tower(t)
	_old_gate(fo)
	var gate: Array = fo["gate"]
	var gz: float = float(wd.G1) * C + C / 2.0
	# The gatehouse is made of the wall material without vertex colours, so it gets the bailey's colour.
	var keep: Array = [wb.stone, wb.stone_d]
	if wb.assets != null and wb.assets.has_tex("keep_wall"):
		wb.stone = wb.assets.surface_mat("keep_wall", STONE_LIFT * MID)
		wb.stone_d = wb.assets.surface_mat("keep_wall", STONE_LIFT * MID_TRIM)
	wb._gatehouse(wd.FX * C + C / 2.0, gz, wd.fort_y - 1.5, 6.0,
		(float(gate[0]) - 2.0) * C + C / 2.0, (float(gate[1]) + 2.0) * C + C / 2.0)
	wb.stone = keep[0]
	wb.stone_d = keep[1]


## The paving, the square and the town houses. Called after the buildings.
func build_square() -> void:
	_paving()
	var cy: Dictionary = wd.d["courtyard"]
	_well(cy["well"])
	for s in cy["stalls"]:
		_stall(s)
	_oak(wd.d["fort"]["oak"])
	for h in wd.d["fort"]["houses"]:
		_house(h)
	_mason_scaffold()
	_notice_board(cy["notice_board"])
	for t in cy["torches"]:
		var p := _w(t)
		_drum(timber, Transform3D(Basis(), Vector3(p.x, _gy(p) - 0.2, p.y)), 0.09, 0.07, 1.6, 6, DARK_WOOD, LOG, false)
		wd.add_shape(0, p.x, p.y, 0.12, 0.0)
	_flush()
	var hide := OccluderInstance3D.new()
	hide.name = "FortCore"
	var sheets := ArrayOccluder3D.new()
	sheets.set_arrays(_core_v, _core_ix)
	hide.occluder = sheets
	wb.root.add_child(hide)


# ---------------- gathering triangles ----------------
func _bin(m: Material, at: Vector3, shadow: bool) -> Array:
	var k := [m, Vector2i(int(floor(at.x / CELL)), int(floor(at.z / CELL))), shadow]
	if not _bins.has(k):
		_bins[k] = [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
	return _bins[k]


## One triangle, turned so it faces along n.
func _tri(b: Array, p: Vector3, q: Vector3, r: Vector3, n: Vector3, cp: Color, cq: Color, cr: Color) -> void:
	if (q - p).cross(r - p).dot(n) > 0.0:
		var t := q
		q = r
		r = t
		var tc := cq
		cq = cr
		cr = tc
	b[0].append_array([p, q, r])
	b[1].append_array([n, n, n])
	b[2].append_array([cp, cq, cr])


## Four corners in order round the edge.
func _quad(b: Array, p: Vector3, q: Vector3, r: Vector3, s: Vector3, n: Vector3, cp: Color, cq: Color, cr: Color, cs: Color) -> void:
	_tri(b, p, q, r, n, cp, cq, cr)
	_tri(b, p, r, s, n, cp, cr, cs)


## A box round xf's origin. low darkens the foot of its sides (soft contact shade).
func _box(m: Material, xf: Transform3D, size: Vector3, col: Color, shadow: bool = true, low: float = 1.0) -> void:
	var b := _bin(m, xf.origin, shadow)
	var h := size / 2.0
	var dk := Color(col.r * low, col.g * low, col.b * low)
	for ax in 3:
		for sg in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = sg
			var u := Vector3.ZERO
			u[(ax + 1) % 3] = 1.0
			var v := Vector3.ZERO
			v[(ax + 2) % 3] = 1.0
			var ps: Array = []
			var cs: Array = []
			for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var p: Vector3 = (n + u * c.x + v * c.y) * h
				ps.append(xf * p)
				cs.append(dk if p.y < 0.0 else col)
			_quad(b, ps[0], ps[1], ps[2], ps[3], (xf.basis * n).normalized(), cs[0], cs[1], cs[2], cs[3])


func _boxat(m: Material, pos: Vector3, size: Vector3, col: Color, yaw: float = 0.0, shadow: bool = true, low: float = 1.0) -> void:
	_box(m, Transform3D(Basis(Vector3.UP, yaw), pos), size, col, shadow, low)


## A round post, drum or cone standing on pos (its foot), smooth sided.
func _drum(m: Material, xf: Transform3D, r0: float, r1: float, h: float, seg: int, c0: Color, c1: Color, shadow: bool = true, cap: bool = true) -> void:
	var b := _bin(m, xf.origin, shadow)
	var slope := (r0 - r1) / maxf(h, 0.01)
	for i in seg:
		var a := TAU * i / seg
		var a2 := TAU * (i + 1) / seg
		var d := Vector3(cos(a), 0, sin(a))
		var d2 := Vector3(cos(a2), 0, sin(a2))
		var ps := [xf * (d * r0), xf * (d2 * r0), xf * (d2 * r1 + Vector3(0, h, 0)), xf * (d * r1 + Vector3(0, h, 0))]
		var n1: Vector3 = (xf.basis * (d + Vector3(0, slope, 0))).normalized()
		var n2: Vector3 = (xf.basis * (d2 + Vector3(0, slope, 0))).normalized()
		_smooth(b, ps[0], ps[1], ps[2], n1, n2, n2, c0, c0, c1)
		if r1 > 0.001:
			_smooth(b, ps[0], ps[2], ps[3], n1, n2, n1, c0, c1, c1)
			if cap:
				_tri(b, ps[3], ps[2], xf * Vector3(0, h, 0), (xf.basis * Vector3.UP).normalized(), c1, c1, c1)


func _smooth(b: Array, p: Vector3, q: Vector3, r: Vector3, np: Vector3, nq: Vector3, nr: Vector3, cp: Color, cq: Color, cr: Color) -> void:
	if (q - p).cross(r - p).dot(np + nq + nr) > 0.0:
		b[0].append_array([p, r, q])
		b[1].append_array([np, nr, nq])
		b[2].append_array([cp, cr, cq])
	else:
		b[0].append_array([p, q, r])
		b[1].append_array([np, nq, nr])
		b[2].append_array([cp, cq, cr])


func _flush() -> void:
	var shade := {}
	for k in _bins:
		var b: Array = _bins[k]
		if b[0].is_empty():
			continue
		if k[2]:
			if not shade.has(k[1]):
				shade[k[1]] = PackedVector3Array()
			shade[k[1]].append_array(b[0])
		if k[0] == null:
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = b[0]
		arr[Mesh.ARRAY_NORMAL] = b[1]
		arr[Mesh.ARRAY_COLOR] = b[2]
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.name = "Fort"
		mi.mesh = am
		mi.material_override = k[0]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wb.root.add_child(mi)
	# One mesh per cell throws the shadow of everything in it, whatever it is made of.
	for c in shade:
		wb.root.add_child(StaticMerge.shadow_mesh(shade[c], PackedInt32Array()))
	_bins.clear()


## A kit roof's shadow: a plain gable just inside the drawn tiles, a few triangles for thousands.
## xf stands at the roof's middle on top of the walls with the ridge along local z; half is half the
## roof's width and length, up its ridge.
func roof_shade(xf: Transform3D, half: Vector2, up: float) -> void:
	var b: Array = _shade_bin(xf.origin)
	var x := half.x - 0.12
	var z := half.y - 0.1
	var lo := -0.6
	for sx in [-1.0, 1.0]:
		var n := (xf.basis * Vector3(sx * (up - lo), x, 0)).normalized()
		_quad(b, xf * Vector3(sx * x, lo, -z), xf * Vector3(sx * x, lo, z), xf * Vector3(0, up, z), xf * Vector3(0, up, -z), n, OLD, OLD, OLD, OLD)
	for sz in [-1.0, 1.0]:
		_tri(b, xf * Vector3(-x, lo, sz * z), xf * Vector3(x, lo, sz * z), xf * Vector3(0, up, sz * z), xf.basis * Vector3(0, 0, sz), OLD, OLD, OLD)
	_quad(b, xf * Vector3(-x, lo, -z), xf * Vector3(x, lo, -z), xf * Vector3(x, lo, z), xf * Vector3(-x, lo, z), Vector3.DOWN, OLD, OLD, OLD, OLD)


## Triangles that only throw a shadow.
func _shade_bin(at: Vector3) -> Array:
	return _bin(null, at, true)


# ---------------- small helpers ----------------
## A tile place (as in npcs.json) as world x, z.
func _w(p) -> Vector2:
	return Vector2(float(p[0]) * C + C / 2.0, float(p[1]) * C + C / 2.0)


func _gy(p: Vector2) -> float:
	return wd.ground_y(p.x, p.y)


## A fixed random number 0..1 for a place, so the fort looks the same every time.
func _h(x: float, z: float, k: int = 0) -> float:
	return wd.hash2(int(round(x * 7.0)) + k * 131, int(round(z * 7.0)) - k * 57)


func _yaw(d: Vector2) -> float:
	return atan2(-d.y, d.x)


func _shade(c: Color, f: float) -> Color:
	return Color(minf(c.r * f, 1.0), minf(c.g * f, 1.0), minf(c.b * f, 1.0))


## The walk-round shape of a straight stretch from a to b, thick metres deep.
func _block(a: Vector2, b: Vector2, thick: float) -> void:
	var d := b - a
	wd.add_shape(1, (a.x + b.x) / 2.0, (a.y + b.y) / 2.0, d.length() / 2.0, thick / 2.0, _yaw(d))


## The wall's tiles stop blocking as whole squares: _block does it where the wall is drawn.
func _soften_line(a: Vector2, b: Vector2) -> void:
	var n := int(ceil(a.distance_to(b) * 2.0))
	for k in n + 1:
		var q := (a.lerp(b, float(k) / n) - Vector2(C, C) / 2.0) / C
		wd.soften(int(round(q.x)), int(round(q.y)))


# ---------------- what the walls hide ----------------
# Where nothing stands in the way, the engine takes the camera's furthest sight for a wall, and at the edge of the
# screen that is nearer than what can still be seen. So only what lies within HIDE_REACH metres of the square is ever
# hidden, and only while all of that is well within sight.
const HIDE_REACH := 90.0
const HIDE_NEAR := 110.0       # metres from the square; further off the walls hide too little to look
var _marked := false
var _core_v := PackedVector3Array()
var _core_ix := PackedInt32Array()
var _solid: Array = []         # [world to house, half its size] of each closed house


## An upright sheet inside a wall, from a to b. It is never drawn: the engine leaves out what stands wholly behind
## it. It must stay well inside what is drawn, and have no window or door in it.
func _core(a: Vector2, b: Vector2, low: float, top: float) -> void:
	var k := _core_v.size()
	_core_v.append_array([Vector3(a.x, low, a.y), Vector3(b.x, low, b.y), Vector3(b.x, top, b.y), Vector3(a.x, top, a.y)])
	_core_ix.append_array([k, k + 1, k + 2, k, k + 2, k + 3])


## Whether the walls and houses may hide things from a camera at p that sees `far` metres: near the fort, and not
## from inside a house's wall.
func hides(p: Vector3, far: float) -> bool:
	var square := _w(wd.d["spawn"])
	if Vector2(p.x, p.z).distance_to(square) > minf(HIDE_NEAR, far - HIDE_REACH - 10.0):
		return false
	if not _marked:
		_marked = true
		_keep_far(square)
	return not _solid.any(func(s):
		var q: Vector3 = s[0] * p
		return absf(q.x) < s[1].x + 0.4 and absf(q.z) < s[1].y + 0.4 and q.y < 7.0)


## Whatever reaches further than HIDE_REACH from the square is always drawn.
func _keep_far(square: Vector2) -> void:
	for n: GeometryInstance3D in wb.root.find_children("*", "GeometryInstance3D", true, false):
		var own := n.custom_aabb if n.custom_aabb.has_volume() else n.get_aabb()
		var box: AABB = n.global_transform * own
		var away := Vector2(maxf(absf(box.position.x - square.x), absf(box.end.x - square.x)), maxf(absf(box.position.z - square.y), absf(box.end.z - square.y)))
		if away.length() > HIDE_REACH and box.end.y > wd.CRY_Y + 25.0:   # not the crypt, which hides its own
			n.ignore_occlusion_culling = true


# ---------------- stone walls ----------------
## A stone wall along its corners. Old ones have an uneven top with bites out of it, bulges, moss at
## the foot and on the crest, and only some of their crenels; "ruin" 0..1 says how far it has come
## down. Newer ones run straight on a plinth, with a string course and a full row of capped crenels.
func _stone_wall(w: Dictionary) -> void:
	var old: bool = str(w["style"]) == "old"
	var ruin := float(w.get("ruin", 0.0))
	var h := float(w["h"])
	var pts: Array = w["pts"]
	var step := 1.5 if old else 3.0
	for s in pts.size() - 1:
		var a := _w(pts[s])
		var b := _w(pts[s + 1])
		var d := (b - a).normalized()
		var side := Vector2(-d.y, d.x)       # one face of the wall
		var ln := a.distance_to(b)
		var n := maxi(1, int(round(ln / step)))
		_soften_line(a, b)
		_block(a, b, 2.2 if old else 2.1)
		var prof: Array = []                 # per station: [centre, top, bulge]
		for i in n + 1:
			var c := a.lerp(b, float(i) / n)
			var top: float = _level(c) + h
			var bulge := 0.0
			if old:
				var big: float = wd.vn(c.x * 0.16 + 31.0, c.y * 0.16)
				top += (_h(c.x, c.y) - 0.5) * 0.5
				top -= ruin * h * 0.75 * smoothstep(0.35, 0.8, big)
				bulge = (_h(c.x, c.y, 3) - 0.5) * 0.14
			prof.append([c, top, bulge])
		for i in n:
			for sg in [-1.0, 1.0]:
				_wall_face(prof[i], prof[i + 1], side * sg, old, d * sg)
			_wall_top(prof[i], prof[i + 1], side, old)
			_core(prof[i][0], prof[i + 1][0], wd.FORT_LEVEL - 1.0, minf(prof[i][1], prof[i + 1][1]) - 0.3)
		for e in [[prof[0], -1.0], [prof[n], 1.0]]:
			_wall_end(e[0], side, d * e[1], old)
		_crenels(a, b, d, prof, old, ruin)
		if old:
			_rubble(a, b, side, 0.12 + ruin * 0.3)
		else:
			_string_course(a, b, side, h)


## The height the wall is measured from: the raised ward or the level bailey, whichever it stands on.
func _level(c: Vector2) -> float:
	var t := (c - Vector2(C, C) / 2.0) / C
	return wd.FORT_LEVEL + (float(wd.d["fort"]["rise"]) if wd.poly_dist(t, wd.fort_ward) < 0.8 else 0.0)


## Rows of a wall's cross-section: [height above the ground or share of the way up, half thickness].
func _rows(old: bool, foot: float, top: float) -> Array:
	if old:
		return [[foot - 0.7, 1.12], [foot + 0.5, 1.02], [lerpf(foot + 0.5, top, 0.55), 0.9], [top, 0.78]]
	return [[foot - 0.7, 1.05], [foot + 0.9, 1.05], [foot + 1.0, 0.88], [top, 0.85]]


func _wall_col(old: bool, row: int, p: Vector2, f: Vector2) -> Color:
	var r := _h(p.x + f.x * 5.0, p.y + f.y * 5.0, row + 5)
	if not old:
		return _shade(MID, [0.62, 0.86, 0.96, 1.0][row] * (0.95 + r * 0.08))
	var c := OLD.lerp(OLD_DARK, r * 0.8)
	var moss: float = [0.6, 0.25, 0.05, 0.3][row]
	c = c.lerp(MOSS, clampf(moss * (0.35 + 1.1 * wd.vn(p.x * 0.3 + row * 9.0, p.y * 0.3)), 0.0, 0.85))
	return _shade(c, [0.6, 0.85, 1.0, 1.0][row])


func _wall_face(p: Array, q: Array, f: Vector2, old: bool, _d: Vector2) -> void:
	var pc: Vector2 = p[0]
	var qc: Vector2 = q[0]
	var pr := _rows(old, _gy(pc + f), p[1])
	var qr := _rows(old, _gy(qc + f), q[1])
	var b := _bin(stone, Vector3(pc.x, 0, pc.y), true)
	for r in pr.size() - 1:
		var ps: Array = []
		var cs: Array = []
		for e in [[pc, pr, r, p[2]], [qc, qr, r, q[2]], [qc, qr, r + 1, q[2]], [pc, pr, r + 1, p[2]]]:
			var row: Array = e[1][e[2]]
			var o: Vector2 = e[0] + f * (float(row[1]) + float(e[3]))
			ps.append(Vector3(o.x, maxf(float(row[0]), float(e[1][0][0])), o.y))
			cs.append(_wall_col(old, e[2], e[0], f))
		var lean := (float(pr[r][1]) - float(pr[r + 1][1])) / maxf(float(pr[r + 1][0]) - float(pr[r][0]), 0.1)
		_quad(b, ps[0], ps[1], ps[2], ps[3], Vector3(f.x, lean, f.y).normalized(), cs[0], cs[1], cs[2], cs[3])


func _wall_top(p: Array, q: Array, side: Vector2, old: bool) -> void:
	var hw := 0.78 if old else 0.85
	var pc: Vector2 = p[0]
	var qc: Vector2 = q[0]
	var c1 := _wall_col(old, 3, pc, side)
	var c2 := _wall_col(old, 3, qc, side)
	var pa := pc + side * (hw + float(p[2]))
	var pb := pc - side * (hw + float(p[2]))
	var qa := qc + side * (hw + float(q[2]))
	var qb := qc - side * (hw + float(q[2]))
	_quad(_bin(stone, Vector3(pc.x, 0, pc.y), true), Vector3(pa.x, p[1], pa.y), Vector3(qa.x, q[1], qa.y),
		Vector3(qb.x, q[1], qb.y), Vector3(pb.x, p[1], pb.y), Vector3.UP, c1, c2, c2, c1)


func _wall_end(p: Array, side: Vector2, out: Vector2, old: bool) -> void:
	var c: Vector2 = p[0]
	var rows := _rows(old, _gy(c), p[1])
	var b := _bin(stone, Vector3(c.x, 0, c.y), true)
	for r in rows.size() - 1:
		var lo := side * float(rows[r][1])
		var hi := side * float(rows[r + 1][1])
		var c0 := _wall_col(old, r, c, out)
		var c1 := _wall_col(old, r + 1, c, out)
		_quad(b, Vector3(c.x + lo.x, rows[r][0], c.y + lo.y), Vector3(c.x - lo.x, rows[r][0], c.y - lo.y),
			Vector3(c.x - hi.x, rows[r + 1][0], c.y - hi.y), Vector3(c.x + hi.x, rows[r + 1][0], c.y + hi.y),
			Vector3(out.x, 0, out.y), c0, c0, c1, c1)


func _crenels(a: Vector2, b: Vector2, d: Vector2, prof: Array, old: bool, ruin: float) -> void:
	var ln := a.distance_to(b)
	var gap := 1.75
	var n := int((ln - 1.0) / gap)
	var side := Vector2(-d.y, d.x)
	for i in n:
		var t := (i + 0.5) / float(n)
		var c := a.lerp(b, t)
		var f := t * (prof.size() - 1)
		var k := mini(int(f), prof.size() - 2)
		var top := lerpf(float(prof[k][1]), float(prof[k + 1][1]), f - k)
		for sg in [-1.0, 1.0]:
			var p: Vector2 = c + side * sg * (0.5 if old else 0.62)
			var r := _h(p.x, p.y, 11)
			if old:
				if r < 0.4 + ruin * 0.5:
					continue
				var hh := 0.35 + 0.5 * _h(p.x, p.y, 12)
				_box(stone, Transform3D(Basis.from_euler(Vector3(0, _yaw(d) + (r - 0.7) * 0.25, (r - 0.7) * 0.15)), Vector3(p.x, top + hh / 2.0 - 0.1, p.y)),
					Vector3(0.95, hh + 0.2, 0.55), OLD.lerp(MOSS, 0.4 * _h(p.x, p.y, 13)))
			else:
				_boxat(stone, Vector3(p.x, top + 0.4, p.y), Vector3(1.0, 0.8, 0.42), MID, _yaw(d), true, 0.85)
				_boxat(stone, Vector3(p.x, top + 0.84, p.y), Vector3(1.1, 0.1, 0.52), MID_TRIM, _yaw(d), false)


func _string_course(a: Vector2, b: Vector2, side: Vector2, h: float) -> void:
	var c := (a + b) / 2.0
	var y: float = wd.FORT_LEVEL + h - 0.35
	for sg in [-1.0, 1.0]:
		var p: Vector2 = c + side * sg * 0.9
		_boxat(stone, Vector3(p.x, y, p.y), Vector3(a.distance_to(b), 0.22, 0.16), MID_TRIM, _yaw(b - a), false)


## Fallen stones along the foot of an old wall, low enough to walk over.
func _rubble(a: Vector2, b: Vector2, side: Vector2, amount: float) -> void:
	var n := int(a.distance_to(b) / 0.8)
	for i in n:
		var c := a.lerp(b, (i + 0.5) / n)
		var r := _h(c.x, c.y, 21)
		if r > amount:
			continue
		var sg := 1.0 if _h(c.x, c.y, 22) > 0.5 else -1.0
		var p := c + side * sg * (1.15 + 0.7 * _h(c.x, c.y, 23))
		var s := 0.28 + 0.3 * _h(c.x, c.y, 24)
		_box(stone, Transform3D(Basis.from_euler(Vector3(r * 3.0, r * 40.0, 0.2)), Vector3(p.x, _gy(p) + s * 0.12, p.y)),
			Vector3(s * 1.3, s * 0.7, s), OLD.lerp(MOSS, 0.5 * _h(c.x, c.y, 25)), false)


# ---------------- timber wall ----------------
## A palisade: split logs side by side, sharpened, no two quite the same, held by two rails inside.
func _palisade(w: Dictionary) -> void:
	var pts: Array = w["pts"]
	var h := float(w["h"])
	for s in pts.size() - 1:
		var a := _w(pts[s])
		var b := _w(pts[s + 1])
		var d := (b - a).normalized()
		var ln := a.distance_to(b)
		_soften_line(a, b)
		_block(a, b, 0.7)
		var n := int(ln / 0.4)
		for i in n:
			var c := a.lerp(b, (i + 0.5) / n)
			var r := _h(c.x, c.y, 31)
			var r2 := _h(c.x, c.y, 32)
			var y := _gy(c) - 0.5
			var hh := h + 0.5 + (r - 0.5) * 0.6
			var col := LOG.lerp(LOG_NEW, r2)
			var xf := Transform3D(Basis.from_euler(Vector3((r - 0.5) * 0.05, r2 * TAU, (r2 - 0.5) * 0.05)), Vector3(c.x, y, c.y))
			_drum(timber, xf, 0.24, 0.21, hh, 6, _shade(col, 0.55), col, true, false)
			_drum(timber, xf * Transform3D(Basis(), Vector3(0, hh, 0)), 0.21, 0.0, 0.5, 6, _shade(LOG_NEW, 1.15), _shade(LOG_NEW, 1.25))
		# rails and stays on the inside face
		var mid := (a + b) / 2.0
		var inward := Vector2(-d.y, d.x)
		if wd.poly_dist((mid + inward - Vector2(C, C) / 2.0) / C, wd.fort_yard) > 0.0:
			inward = -inward
		for y2 in [1.2, 3.0]:
			var stays := int(ln / 6.0) + 1
			for i in stays:
				var p0 := a.lerp(b, float(i) / stays) + inward * 0.3
				var p1 := a.lerp(b, float(i + 1) / stays) + inward * 0.3
				var pm := (p0 + p1) / 2.0
				_boxat(timber, Vector3(pm.x, _gy(pm) + y2, pm.y), Vector3(p0.distance_to(p1) + 0.1, 0.2, 0.12), DARK_WOOD, _yaw(d), false)


# ---------------- towers ----------------
func _tower(t: Dictionary) -> void:
	var p := _w([t["x"], t["y"]])
	var r := float(t["r"])
	var h := float(t["h"])
	var style := str(t["style"])
	var rt := int(ceil(r / C)) + 1
	for j in range(-rt, rt + 1):
		for i in range(-rt, rt + 1):
			if Vector2(i, j).length() <= r / C + 0.8:
				var tx := int(round(float(t["x"]))) + i
				var ty := int(round(float(t["y"]))) + j
				wd.soften(tx, ty)
	if style == "timber":
		_timber_tower(p, r, h, float(t["y"]))
		return
	wd.add_shape(0, p.x, p.y, r * 1.1, 0.0)
	var old := style == "old"
	var y0 := _gy(p) - 1.8
	var top := _level(p) + h
	var col := OLD if old else MID
	var foot := OLD_DARK.lerp(MOSS, 0.6) if old else _shade(MID, 0.62)
	var rows := [[y0, r * 1.12, foot], [_level(p) + 1.4, r * 1.04, _shade(col.lerp(MOSS, 0.3 if old else 0.0), 0.88)],
		[lerpf(_level(p), top, 0.6), r, col], [top, r * 0.99, _shade(col, 0.96)]]
	for i in 3:
		_drum(stone, Transform3D(Basis(), Vector3(p.x, rows[i][0], p.y)), rows[i][1], rows[i + 1][1], float(rows[i + 1][0]) - float(rows[i][0]), 20,
			rows[i][2], rows[i + 1][2], true, i == 2)
	var kind := str(t["top"])
	# Narrow windows, a dark slit in a stone frame.
	for i in 4:
		var a := i * PI / 2.0 + PI / 4.0 + p.x
		var d := Vector3(cos(a), 0, sin(a))
		var yaw := PI / 2.0 - a
		var at := Vector3(p.x, lerpf(_level(p), top, 0.62), p.y) + d * r
		_boxat(stone, at, Vector3(0.7, 1.35, 0.16), OLD_DARK if old else MID_TRIM, yaw, false)
		_boxat(paint_vc, at + d * 0.06, Vector3(0.28, 0.95, 0.12), Color("#17130f"), yaw, false)
	if kind == "broken":
		# The top has come down on one side: stepped broken courses round the rim.
		for i in 14:
			var a := TAU * i / 14.0
			var hh := maxf(0.0, 1.3 + 1.5 * sin(a + 0.6) + (_h(a, 3.0) - 0.5) * 0.8)
			if hh < 0.25:
				continue
			_boxat(stone, Vector3(p.x + cos(a) * (r - 0.35), top + hh / 2.0 - 0.05, p.y + sin(a) * (r - 0.35)),
				Vector3(TAU * r / 14.0 + 0.1, hh + 0.1, 0.7), OLD.lerp(MOSS, 0.35 * _h(a, 9.0)), PI / 2.0 - a)
		return
	_drum(stone, Transform3D(Basis(), Vector3(p.x, top - 0.1, p.y)), r + 0.1, r + 0.38, 0.4, 20, _shade(col, 0.7), _shade(col, 0.9), true, false)
	_drum(stone, Transform3D(Basis(), Vector3(p.x, top + 0.3, p.y)), r + 0.38, r + 0.38, 0.35, 20, col, col)
	if kind == "crenel":
		for i in 10:
			var a := TAU * i / 10.0
			if old and _h(a, p.x) < 0.25:
				continue
			_boxat(stone, Vector3(p.x + cos(a) * r, top + 1.0, p.y + sin(a) * r), Vector3(1.0, 0.75, 0.5), col, PI / 2.0 - a, true, 0.85)
		return
	var slate := Color("#4a5f86") if not old else Color("#59627a").lerp(MOSS, 0.25)
	_drum(roof, Transform3D(Basis(), Vector3(p.x, top + 0.6, p.y)), r + 0.75, r * 0.45, 2.6, 16, _shade(slate, 0.85), slate, true, false)
	var under := _bin(roof, Vector3(p.x, 0, p.y), true)
	for i in 16:                      # the underside of the eaves
		var d := Vector3(cos(TAU * i / 16.0), 0, sin(TAU * i / 16.0)) * (r + 0.75)
		var d2 := Vector3(cos(TAU * (i + 1) / 16.0), 0, sin(TAU * (i + 1) / 16.0)) * (r + 0.75)
		var mid := Vector3(p.x, top + 0.6, p.y)
		_tri(under, mid, mid + d, mid + d2, Vector3.DOWN, DARK_WOOD, DARK_WOOD, DARK_WOOD)
	_drum(roof, Transform3D(Basis(), Vector3(p.x, top + 3.2, p.y)), r * 0.45, 0.0, 2.2, 16, slate, _shade(slate, 1.15))
	_drum(timber, Transform3D(Basis(), Vector3(p.x, top + 5.0, p.y)), 0.06, 0.05, 2.8, 5, DARK_WOOD, DARK_WOOD, false)
	wb.flags.append(wb.banner(p.x + 0.6, top + 6.7, p.y, 0.0, 0.6))


## A lookout on four legs behind the palisade, with a plank deck, a rail and a shingle roof.
func _timber_tower(p: Vector2, r: float, h: float, tag: float) -> void:
	var y := _gy(p)
	var c := (Vector2(wd.FX, wd.FY + 10) * C - p).normalized()
	p += c * (r + 0.6)                      # stands just inside the fence
	var yaw := _yaw(c)
	var g := Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, y, p.y))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var q := g * Vector3(sx * r, 0, sz * r)
			_drum(timber, Transform3D(Basis(), q - Vector3(0, 0.4, 0)), 0.2, 0.16, h + 1.9, 6, _shade(LOG, 0.6), LOG)
			wd.add_shape(0, q.x, q.z, 0.22, 0.0)
	_box(timber, g * Transform3D(Basis(), Vector3(0, h - 1.0, 0)), Vector3(r * 2.7, 0.18, r * 2.7), LOG_NEW, true)
	for k in 4:
		var side := g * Transform3D(Basis(Vector3.UP, k * PI / 2.0), Vector3.ZERO)
		_box(timber, side * Transform3D(Basis(), Vector3(0, h - 0.2, r * 1.3)), Vector3(r * 2.6, 0.12, 0.1), LOG)
		_box(timber, side * Transform3D(Basis(), Vector3(0, h - 0.6, r * 1.3)), Vector3(r * 2.6, 0.5, 0.06), LOG_NEW.lerp(LOG, _h(k, tag)))
		_box(timber, side * Transform3D(Basis(Vector3.BACK, 0.75), Vector3(0, (h - 1.0) * 0.5, r)), Vector3((h - 1.0) * 1.1, 0.13, 0.1), DARK_WOOD)
	var b := _bin(roof, g.origin, true)
	var e := r * 1.65
	for k in 4:
		var side := g * Transform3D(Basis(Vector3.UP, k * PI / 2.0), Vector3(0, h + 1.4, 0))
		_tri(b, side * Vector3(-e, 0, e), side * Vector3(e, 0, e), side * Vector3(0, 1.8, 0), (side.basis * Vector3(0, e, 1.8)).normalized(), Color("#6e5440"), Color("#6e5440"), Color("#8a6c50"))
		_tri(b, side * Vector3(-e, 0, e), side * Vector3(e, 0, e), side * Vector3(0, 0, 0), Vector3.DOWN, DARK_WOOD, DARK_WOOD, DARK_WOOD)


## The old ward's gate at the head of the ramp: two worn piers and what is left of the arch.
func _old_gate(fo: Dictionary) -> void:
	var y: float = wd.FORT_LEVEL + float(fo["rise"])
	var z := 116.0 * C + C / 2.0
	var x0 := 117.3 * C + C / 2.0
	var x1 := 121.7 * C + C / 2.0
	for e in [[x0, 3.5], [x1, 2.9]]:
		var h: float = e[1]
		_boxat(stone, Vector3(e[0], y - 0.6 + h / 2.0, z), Vector3(1.7, h + 1.2, 2.3), OLD.lerp(MOSS, 0.15), 0.03, true, 0.7)
		_boxat(stone, Vector3(e[0], y + h + 0.12, z), Vector3(1.95, 0.3, 2.5), OLD_DARK.lerp(MOSS, 0.3), -0.02)
		wd.add_shape(1, e[0], z, 0.9, 1.2)
	# The arch sprang from both piers. Most of the west side still stands; the crown has fallen in.
	var cx := (x0 + x1) / 2.0
	var r := (x1 - x0) / 2.0 - 0.45
	for i in 15:
		var a := PI * (i + 0.5) / 15.0
		if i > 2 and i < 7:
			continue
		var p := Vector3(cx + cos(a) * r, y + 2.9 + sin(a) * r * 0.85, z)
		_box(stone, Transform3D(Basis(Vector3.BACK, a - PI / 2.0 + (_h(i, 4.0) - 0.5) * 0.1), p),
			Vector3(PI * r / 15.0 + 0.12, 0.75, 1.5 + 0.3 * _h(i, 7.0)), OLD.lerp(MOSS, 0.6 * _h(i, 5.0)))
	# Kerbs hold the sides of the ramp.
	var ra := _w(fo["ramp"]["from"]) + Vector2(0, 2.4)
	var rb := _w(fo["ramp"]["to"]) - Vector2(0, 2.0)
	for sg in [-1.0, 1.0]:
		var o := Vector2(sg * (float(fo["ramp"]["half_w"]) * C + 0.35), 0)
		var n := 6
		for i in n:
			var p := ra.lerp(rb, (i + 0.5) / n) + o
			var hh := 0.75 - 0.05 * i + 0.12 * _h(p.x, p.y, 2)
			_boxat(stone, Vector3(p.x, _gy(p - o * 0.1) + hh / 2.0 - 0.45, p.y), Vector3(0.6, hh + 0.9, ra.distance_to(rb) / n + 0.03),
				OLD.lerp(MOSS, 0.5 * _h(p.x, p.y, 1)), 0.0, true, 0.7)
		_block(ra + o, rb + o, 0.5)


# ---------------- paving ----------------
## Cobbles over the trodden parts of the yard. They lie on the same triangles as the ground, so they
## follow the ramp, and thin out into bare earth at the edges stone by stone.
func _paving() -> void:
	const S := 4          # pieces per 2 m tile, each way
	var lift := 0.035
	for ty in range(wd.G0, wd.G1 + 2):
		for tx in range(wd.F0, wd.F1 + 1):
			var tp := Vector2(tx, ty)
			if wd.poly_dist(tp, wd.fort_yard) > 0.9 and ty < wd.G1:
				continue
			if wd.fort_paving(tx, ty) < -1.2 or not wd.interior_at(tx * C + 1.0, ty * C + 1.0).is_empty():
				continue
			var b := _bin(cobbles, Vector3(tx * C, 0, ty * C), false)
			for j in S:
				for i in S:
					var fx := tx - 0.5 + (i + 0.5) / S
					var fy := ty - 0.5 + (j + 0.5) / S
					var pv: float = wd.fort_paving(fx, fy) + (wd.vn(fx * 0.9, fy * 0.9) - 0.5) * 0.7
					if pv < (_h(fx * 3.0, fy * 3.0, 41) - 0.5) * 0.5:
						continue
					var q: Array = []
					var cs: Array = []
					for o in [Vector2(i, j), Vector2(i + 1, j), Vector2(i + 1, j + 1), Vector2(i, j + 1)]:
						var u: float = o.x / S
						var v: float = o.y / S
						q.append(Vector3((tx + u) * C, _tri_y(tx, ty, u, v) + lift, (ty + v) * C))
						cs.append(_pave_col(tx - 0.5 + u, ty - 0.5 + v))
					var n: Vector3 = ((q[3] as Vector3) - q[0]).cross((q[1] as Vector3) - q[0]).normalized()
					# split along the same diagonal as the ground
					_tri(b, q[0], q[1], q[3], n, cs[0], cs[1], cs[3])
					_tri(b, q[1], q[2], q[3], n, cs[1], cs[2], cs[3])


## The drawn ground's height inside a tile (its two triangles), which differs a little from ground_y.
func _tri_y(tx: int, ty: int, u: float, v: float) -> float:
	var k: int = ty * wd.VW + tx
	var a: float = wd.vh[k]
	var b: float = wd.vh[k + 1]
	var c: float = wd.vh[k + wd.VW]
	var dd: float = wd.vh[k + wd.VW + 1]
	if u + v <= 1.0:
		return a + (b - a) * u + (c - a) * v
	return dd + (c - dd) * (1.0 - u) + (b - dd) * (1.0 - v)


func _pave_col(x: float, y: float) -> Color:
	var wear := clampf(wd.fort_paving(x, y) * 0.5, 0.0, 1.0)
	var n: float = wd.vn(x * 0.7 + 50.0, y * 0.7)
	var old := 1.0 - smoothstep(-0.5, 1.5, wd.poly_dist(Vector2(x, y), wd.fort_ward))
	var c := Color("#6a6152").lerp(Color("#8a8070"), wear * 0.7 + n * 0.3)
	c = c.lerp(Color("#6c6a60"), old * 0.7)
	c = c.lerp(MOSS, clampf((0.7 - wear) * (n - 0.4) * 1.3, 0.0, 0.3) + old * 0.06 * n)
	# Earth trodden over the outermost stones hides where the paving stops.
	return c.lerp(Color("#8f7350"), 0.85 * (1.0 - smoothstep(-0.3, 0.45, wd.fort_paving(x, y))))


# ---------------- the square ----------------
## The well: older than the bailey, on two worn steps, with a shingled roof and a bucket.
func _well(t: Array) -> void:
	var p := _w(t)
	var y := _gy(p)
	var at := func(h: float) -> Transform3D: return Transform3D(Basis(), Vector3(p.x, y + h, p.y))
	_drum(stone, at.call(-0.2), 1.95, 1.9, 0.38, 20, _shade(MID_TRIM, 0.7), MID_TRIM, false)
	_drum(stone, at.call(0.15), 1.2, 1.12, 0.85, 20, OLD_DARK.lerp(MOSS, 0.4), OLD, true, false)
	_drum(stone, at.call(1.0), 1.25, 1.22, 0.16, 20, OLD_DARK, _shade(OLD, 1.1))
	_drum(paint_vc, at.call(1.165), 0.86, 0.86, 0.01, 20, Color("#1c2a2e"), Color("#1c2a2e"), false)
	for sx in [-1.0, 1.0]:
		_boxat(timber, Vector3(p.x + sx * 1.02, y + 1.7, p.y), Vector3(0.18, 2.6, 0.18), DARK_WOOD)
	_drum(timber, Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(p.x + 1.05, y + 2.1, p.y)), 0.1, 0.1, 2.1, 8, LOG, LOG)
	_boxat(timber, Vector3(p.x, y + 1.75, p.y), Vector3(0.03, 0.6, 0.03), LOG_NEW, 0.0, false)
	_drum(timber, at.call(1.2), 0.15, 0.2, 0.32, 8, LOG, LOG_NEW, false)
	for sz in [-1.0, 1.0]:
		_box(roof, Transform3D(Basis(Vector3.RIGHT, sz * 0.7), Vector3(p.x, y + 3.2, p.y + sz * 0.62)), Vector3(2.9, 0.1, 1.7), Color("#8a4a34"))
	_boxat(timber, Vector3(p.x, y + 3.72, p.y), Vector3(3.0, 0.14, 0.16), DARK_WOOD)
	wd.add_shape(0, p.x, p.y, 1.25, 0.0)


const GOODS := [
	[["props/stores/crate.glb", 0.4], ["props/stores/chest_small.glb", 0.3], ["props/stylized-armory/Bucket.001.fbx", 0.35], ["props/stylized-armory/Book.002.fbx", 0.12]],
	[["props/stylized-armory/Pumpkin_001.fbx", 0.35], ["props/farm/mdvl_props_basket_01.glb", 0.4], ["props/stylized-armory/Vase.003.fbx", 0.38], ["props/stylized-armory/Bottle.002.fbx", 0.3]],
	[["props/farm/mdvl_props_pot_01.glb", 0.35], ["props/stylized-armory/Vase.008.fbx", 0.4], ["props/stylized-armory/Plant.002.fbx", 0.4], ["props/farm/mdvl_props_basket_01.glb", 0.35]]]


## A market stall: a sagging striped awning on poles, a plank counter with goods, stock behind it.
## Its front is local +z.
func _stall(s: Dictionary) -> void:
	var p := _w([s["x"], s["y"]])
	var yaw := deg_to_rad(float(s["yaw"]))
	var g := Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, _gy(p), p.y))
	var cloth := Color(str(s["color"]))
	for sx in [-1.0, 1.0]:
		_box(timber, g * Transform3D(Basis(), Vector3(sx * 1.45, 1.05, 0.95)), Vector3(0.11, 2.1, 0.11), LOG)
		_box(timber, g * Transform3D(Basis(), Vector3(sx * 1.45, 1.35, -0.85)), Vector3(0.11, 2.7, 0.11), LOG)
	# The awning in three slopes, striped, with a scalloped edge.
	var b := _bin(paint_vc, g.origin, true)
	var line := [Vector2(-0.95, 2.72), Vector2(-0.2, 2.36), Vector2(0.65, 2.12), Vector2(1.3, 2.02)]
	for k in 8:
		var xa := -1.6 + k * 0.4
		var col: Color = cloth if k % 2 == 0 else Color("#e6dabd")
		for i in 3:
			var l0: Vector2 = line[i]
			var l1: Vector2 = line[i + 1]
			var n := (g.basis * Vector3(0, l1.x - l0.x, l0.y - l1.y)).normalized()
			for up in [1.0, -1.0]:
				var o := Vector3(0, 0.02 * up, 0)
				var cc := col if up > 0.0 else _shade(col, 0.6)
				_quad(b, g * (Vector3(xa, l0.y, l0.x) + o), g * (Vector3(xa + 0.4, l0.y, l0.x) + o), g * (Vector3(xa + 0.4, l1.y, l1.x) + o), g * (Vector3(xa, l1.y, l1.x) + o), n * up, cc, cc, cc, cc)
		for f in [1.0, -1.0]:
			_tri(b, g * Vector3(xa, 2.03, 1.3), g * Vector3(xa + 0.4, 2.03, 1.3), g * Vector3(xa + 0.2, 1.78, 1.3), (g.basis * Vector3(0, 0, f)).normalized(), col, col, col)
	_box(timber, g * Transform3D(Basis(), Vector3(0, 0.92, 0.55)), Vector3(3.0, 0.09, 0.85), LOG_NEW)
	_box(timber, g * Transform3D(Basis(), Vector3(0, 0.45, 0.88)), Vector3(2.9, 0.86, 0.08), LOG)
	var gset: Array = GOODS[int(s["goods"]) % GOODS.size()]
	for i in gset.size():
		var at := g * Vector3(-1.05 + i * 0.7, 0.97, 0.55)
		wb._sprop(str(gset[i][0]), at, yaw + i * 0.7, float(gset[i][1]))
	wb._sprop("props/farm/mdvl_props_sack_01.glb", g * Vector3(-1.1, 0, -0.75), yaw + 0.8, 0.7)
	wb._sprop("props/stores/crate_open.glb", g * Vector3(1.0, 0, -0.7), yaw + 0.2, 0.6)
	var q := g * Vector3(0, 0, 0.55)
	wd.add_shape(1, q.x, q.z, 1.55, 0.5, yaw, g.origin.y + 0.97)
	q = g * Vector3(0, 0, -0.75)
	wd.add_shape(1, q.x, q.z, 1.5, 0.35, yaw, g.origin.y + 0.65)


## What makes the bank a bank, on top of the plain brick house of world_builder._kit_building: the gold
## coin over the door, bars on its window, and inside a counter, an iron grille with an open gate, and
## behind it the big chest and shelves of lockboxes. y is the floor's height; the door is at local +z.
func bank(b: Dictionary, y: float) -> void:
	var lw := float(b["w"]) * C
	var ld := float(b["h"]) * C
	var hx := lw / 2.0
	var hz := ld / 2.0
	var g := Transform3D(Basis(), Vector3(float(b["x"]) * C + hx, y, float(b["y"]) * C + hz))
	var door_x: float = float(wd.door_of(b)["x"]) - g.origin.x
	var put := func(m: Material, at: Vector3, size: Vector3, col: Color, shadow := false) -> void:
		_box(m, g * Transform3D(Basis(), at), size, col, shadow)
	var block := func(x0: float, x1: float, z0: float, z1: float, top := INF) -> void:
		wd.add_shape(1, g.origin.x + (x0 + x1) / 2.0, g.origin.z + (z0 + z1) / 2.0, (x1 - x0) / 2.0, (z1 - z0) / 2.0, 0.0, top)
	var iron := Color("#544e48")
	var gold := Color("#d9a83a")
	# ---- outside: a step, the coin on its hanger, bars before the front window
	put.call(stone, Vector3(door_x, -0.05, hz + 0.55), Vector3(1.9, 0.2, 0.9), MID_TRIM)
	put.call(timber, Vector3(door_x, 3.3, hz + 0.65), Vector3(0.12, 0.12, 1.2), DARK_WOOD, true)
	put.call(paint_vc, Vector3(door_x, 3.12, hz + 0.95), Vector3(0.04, 0.3, 0.04), iron)
	for f in [[0.42, 0.08, 0.8], [0.3, 0.12, 0.62]]:   # the coin, with a face on both sides
		_drum(paint_vc, g * Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(door_x, 2.62, hz + 0.95 - f[1] / 2.0)), f[0], f[0], f[1], 20, _shade(gold, f[2]), _shade(gold, f[2] + 0.2))
		_drum(paint_vc, g * Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(door_x, 2.62, hz + 0.95 + f[1] / 2.0)), f[0], f[0], f[1], 20, _shade(gold, f[2]), _shade(gold, f[2] + 0.2), false)
	var nw := int(b["w"])
	for i in nw:      # the same pieces world_builder.gd _kit_building gives a window
		if (i % 2 == 1) == (nw % 2 == 0) or i == nw / 2:
			continue
		var win_x := -hx + C * (i + 0.5)
		for k in 5:
			put.call(paint_vc, Vector3(win_x - 0.44 + k * 0.22, 1.7, hz + 0.24), Vector3(0.04, 1.7, 0.04), iron)
		for h in [1.0, 2.35]:
			put.call(paint_vc, Vector3(win_x, h, hz + 0.24), Vector3(1.1, 0.06, 0.05), iron)
	# ---- the counter
	var ct := bank_counter(hx, hz)
	put.call(timber, Vector3(ct.x, 0.5, ct.y), Vector3(2.5, 0.92, 0.5), LOG)
	put.call(timber, Vector3(ct.x, 1.0, ct.y), Vector3(2.7, 0.08, 0.7), LOG_NEW)
	for k in 4:
		put.call(timber, Vector3(ct.x - 1.05 + k * 0.7, 0.5, ct.y + 0.26), Vector3(0.52, 0.66, 0.04), DARK_WOOD)
	block.call(ct.x - 1.35, ct.x + 1.35, ct.y - 0.35, ct.y + 0.35, y + 1.04)
	# ---- the grille across the room, its gate standing open
	var gz := hz * -0.15
	for part in [[-hx + 0.2, door_x - 0.95], [door_x + 0.95, hx - 0.2]]:
		var x0: float = part[0]
		var x1: float = part[1]
		var n := int((x1 - x0) / 0.24)
		for k in n + 1:
			put.call(paint_vc, Vector3(lerpf(x0, x1, float(k) / n), 1.4, gz), Vector3(0.04, 2.7, 0.04), iron)
		for h in [0.14, 1.25, 2.7]:
			put.call(paint_vc, Vector3((x0 + x1) / 2.0, h, gz), Vector3(x1 - x0, 0.09, 0.07), iron)
		block.call(x0, x1, gz - 0.08, gz + 0.08)
	for sx in [-1.0, 1.0]:
		put.call(paint_vc, Vector3(door_x + sx * 0.95, 1.45, gz), Vector3(0.12, 2.9, 0.12), iron)
	put.call(paint_vc, Vector3(door_x, 2.85, gz), Vector3(2.0, 0.12, 0.1), iron)
	# (folded back flat against the grille on the right)
	for k in 5:
		put.call(paint_vc, Vector3(door_x + 1.05 + k * 0.2, 1.4, gz - 0.13), Vector3(0.05, 2.5, 0.05), _shade(iron, 1.25))
	for h in [0.2, 1.4, 2.6]:
		put.call(paint_vc, Vector3(door_x + 1.45, h, gz - 0.13), Vector3(0.88, 0.08, 0.06), _shade(iron, 1.25))
	put.call(paint_vc, Vector3(door_x + 1.8, 1.4, gz - 0.13), Vector3(0.14, 0.24, 0.1), gold)
	# ---- shelves of lockboxes along the back wall
	for row in 4:
		var sy := 0.3 + row * 0.6
		put.call(timber, Vector3(0, sy, -hz + 0.5), Vector3(lw - 0.8, 0.07, 0.5), LOG)
		var boxes := int((lw - 1.5) / 0.65) + 1
		for k in boxes:
			if _h(k, row, 8) > 0.86:
				continue
			var x := (k - (boxes - 1) / 2.0) * 0.65
			var h := 0.24 + 0.14 * _h(k, row, 9)
			put.call(timber, Vector3(x, sy + 0.035 + h / 2.0, -hz + 0.5), Vector3(0.46, h, 0.34), LOG.lerp(DARK_WOOD, _h(k, row, 7)))
			for sx in [-0.14, 0.14]:
				put.call(paint_vc, Vector3(x + sx, sy + 0.04 + h / 2.0, -hz + 0.5), Vector3(0.05, h + 0.02, 0.365), iron)
			put.call(paint_vc, Vector3(x, sy + 0.035 + h * 0.6, -hz + 0.68), Vector3(0.07, 0.09, 0.03), gold)
	for x in [-hx + 0.4, -1.2, 1.2, hx - 0.4]:
		put.call(timber, Vector3(x, 1.25, -hz + 0.5), Vector3(0.09, 2.5, 0.54), DARK_WOOD)
	block.call(-hx + 0.2, hx - 0.2, -hz, -hz + 0.78)
	_big_chest(g * Transform3D(Basis(), Vector3(door_x, 0.06, gz - 1.05)))
	block.call(door_x - 0.8, door_x + 0.8, gz - 1.48, gz - 0.62, y + 1.15)
	# The chest fills the gateway, so the vault behind is closed as a whole: a save made on this spot
	# before there was a bank must not wake up behind the bars.
	block.call(-hx + 0.2, door_x - 0.95, -hz, gz)
	block.call(door_x + 0.95, hx - 0.2, -hz, gz)
	block.call(-hx + 0.2, hx - 0.2, -hz, gz - 1.4)


## Where the middle of the bank's counter stands, from the middle of its floor: x, z. (Also for keep_builder.gd.)
static func bank_counter(hx: float, hz: float) -> Vector2:
	return Vector2(-hx + 2.05, hz - 2.05)


## The strongroom's chest, 1.5 m wide, its lock on local +z.
func _big_chest(g: Transform3D) -> void:
	wb._sprop("props/stores/chest_fine.glb", g.origin, g.basis.get_euler().y, 0.85)


## The notice board: two posts, a little roof and pinned-up papers. t is [tile x, tile y, yaw deg].
func _notice_board(t: Array) -> void:
	var p := _w(t)
	var g := Transform3D(Basis(Vector3.UP, deg_to_rad(float(t[2]))), Vector3(p.x, _gy(p), p.y))
	for sx in [-1.0, 1.0]:
		_box(timber, g * Transform3D(Basis(), Vector3(sx * 0.95, 1.1, 0)), Vector3(0.14, 2.4, 0.14), DARK_WOOD)
	_box(timber, g * Transform3D(Basis(), Vector3(0, 1.45, 0)), Vector3(1.8, 1.1, 0.07), LOG)
	for sz in [-1.0, 1.0]:
		_box(roof, g * Transform3D(Basis(Vector3.RIGHT, sz * 0.6), Vector3(0, 2.4, sz * 0.2)), Vector3(2.4, 0.06, 0.55), Color("#8a4a34"))
	for i in 6:
		var at := Vector3(-0.62 + (i % 3) * 0.6 + 0.1 * _h(i, 3.0), 1.68 - (i / 3) * 0.48, 0.045)
		_box(paint_vc, g * Transform3D(Basis(Vector3.BACK, (_h(i, 5.0) - 0.5) * 0.3), at), Vector3(0.34, 0.38, 0.015), Color("#e2d6b4").lerp(Color("#c8b488"), _h(i, 4.0)), false)
	wd.add_shape(1, p.x, p.y, 1.02, 0.12, deg_to_rad(float(t[2])))


## A stone quoin for the corners of a brick building: long and short blocks in turn on both faces,
## reaching far enough in to cover the end of the wall behind. inward points from the corner into the
## building, along its own x and z. The kit's own corner has 3,102 triangles, and the keep and chapel
## used three dozen of them.
func quoin(at: Vector3, yaw: float, h: float, old: bool, inward: Vector2) -> void:
	var n := 8
	var turn := Basis(Vector3.UP, yaw)
	for i in n:
		var y := (i + 0.5) * h / n
		var col := _shade(OLD if old else MID_TRIM, 0.85 + 0.2 * _h(at.x + i, at.z + at.y))
		for f in 2:
			var along := 0.9 if (i + f) % 2 == 0 else 0.68
			var out := 0.23 if (i + f) % 2 == 0 else 0.2
			var c := Vector2(along / 2.0 - out, 0.15 - out)
			var size := Vector3(along, h / n - 0.03, 0.3)
			if f == 1:
				c = Vector2(c.y, c.x)
				size = Vector3(size.z, size.y, size.x)
			_boxat(stone, at + turn * Vector3(c.x * inward.x, y, c.y * inward.y), size, col, yaw)


## The square's old oak, older than the walls round it.
func _oak(t: Array) -> void:
	var p := _w(t)
	var bk := {}
	wb._add(bk, "oak0", Vector3(p.x, _gy(p) - 0.1, p.y), wb._bs(1.15, 1.0, 1.15, 0.7), Color.WHITE)
	wb._flush(bk)
	wd.add_shape(0, p.x, p.y, 0.6, 0.0)
	for i in 11:
		var a := TAU * i / 11.0
		var q := p + Vector2(cos(a), sin(a)) * (1.75 + 0.1 * _h(i, 1.0))
		_boxat(stone, Vector3(q.x, _gy(q) + 0.08, q.y), Vector3(0.8, 0.34, 0.4), OLD.lerp(MOSS, _h(i, 2.0) * 0.6), PI / 2.0 - a, false)


# ---------------- town houses ----------------
## A closed house from the village kit, turned any way. nw by nd wall pieces of 2 m, its door in the
## middle of local +z. "lower" is the ground floor's walls (brick or plaster).
func _house(h: Dictionary) -> void:
	var p := _w([h["x"], h["y"]])
	var yaw := deg_to_rad(float(h["yaw"]))
	var g := Node3D.new()
	g.position = Vector3(p.x, wd.FORT_LEVEL + 0.12, p.y)
	g.rotation.y = yaw
	wb.root.add_child(g)
	var xf := Transform3D(Basis(Vector3.UP, yaw), g.position)
	var nw := int(h["nw"])
	var nd := int(h["nd"])
	var lw := nw * C
	var ld := nd * C
	var rows := int(h["rows"])
	var wall_h := 3.12
	var brick := str(h["lower"]) == "brick"
	var brim := 0.25 if brick else 0.12       # the chunky stones stand out further than plaster
	wd.add_shape(1, p.x, p.y, lw / 2.0 + brim, ld / 2.0 + brim, yaw)
	_box(stone, xf * Transform3D(Basis(), Vector3(0, -0.3, 0)), Vector3(lw + 0.45, 0.9, ld + 0.45), OLD_DARK, true, 0.8)
	# Closed and dark behind the windows.
	_box(paint_vc, xf * Transform3D(Basis(), Vector3(0, rows * wall_h / 2.0, 0)), Vector3(lw - 0.6, rows * wall_h, ld - 0.6), Color("#1d1610"), false)
	var hw := lw / 2.0 - 0.45
	var hd := ld / 2.0 - 0.45
	_solid.append([xf.affine_inverse(), Vector2(hw, hd)])
	var at4: Array = [Vector3(-hw, 0, -hd), Vector3(hw, 0, -hd), Vector3(hw, 0, hd), Vector3(-hw, 0, hd)].map(func(q): return Vector2((xf * q).x, (xf * q).z))
	for i in 4:
		_core(at4[i], at4[(i + 1) % 4], xf.origin.y - 0.5, xf.origin.y + rows * wall_h - 0.2)
	var door_i := nw / 2
	var holes: Array = [[], [], [], []]
	var stands := 0.2 if brick else 0.0       # shutters and flower boxes hang on the face of the stones
	for row in rows:
		for side in 4:
			var n := nw if side < 2 else nd
			for i in n:
				var t := -n * C / 2.0 + C * (i + 0.5)
				var ry: float = [0.0, PI, PI / 2.0, -PI / 2.0][side]
				var pos := Basis(Vector3.UP, ry) * Vector3(t, 0, (ld if side < 2 else lw) / 2.0) + Vector3(0, row * wall_h, 0)
				var plain := ("Wall_UnevenBrick_Straight" if brick else "Wall_Plaster_Straight") if row == 0 else "Wall_Plaster_WoodGrid"
				var win := ("Wall_UnevenBrick_Window_Wide_Round" if brick else "Wall_Plaster_Window_Wide_Round") if row == 0 else "Wall_Plaster_Window_Thin_Round"
				if side == 0 and row == 0 and i == door_i:
					wb._kit_put(g, "Wall_UnevenBrick_Door_Round" if brick else "Wall_Plaster_Door_Round", pos, ry)
					wb._kit_put(g, "Door_1_Round", pos + Vector3(-0.56, 0, -0.12), 0.0)
					holes[side].append(StoneBlocks.hole("door", t, 0.0))
				elif side != 1 and (i + side) % 2 == 0:
					wb._kit_put(g, win, pos, ry)
					wb._kit_put(g, "Window_Wide_Round1" if row == 0 else "Window_Thin_Round1", pos, ry)
					if row == 0:
						holes[side].append(StoneBlocks.hole("wide", t, 0.0))
						var face := pos + Basis(Vector3.UP, ry) * Vector3(0, 0, stands)
						wb._kit_put(g, "WindowShutters_Wide_Round_Open", face, ry)
						_flower_box(xf * Transform3D(Basis(Vector3.UP, ry), face))
				else:
					wb._kit_put(g, plain, pos, ry)
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				if row == 0 and brick:
					continue
				wb._kit_put(g, "Corner_Exterior_Wood", Vector3(sx * lw / 2.0, row * wall_h, sz * ld / 2.0))
	if brick:
		var blocks := StoneBlocks.new(int(p.x + p.y))
		blocks.storeys(Transform3D.IDENTITY, lw, ld, 0, 1, holes)
		if rows > 1:
			blocks.coping(lw, ld, wall_h, [0] if bool(h.get("jetty", false)) else [])
		blocks.done(g)
	var top := rows * wall_h
	var across := minf(lw, ld)
	var along := maxf(lw, ld)
	var rry := 0.0 if ld >= lw else PI / 2.0
	var gabled := bool(h.get("gable_front", false))   # the ridge runs back from the door
	if gabled:
		rry = 0.0
		across = lw
		along = ld
	wb._kit_put(g, "Roof_RoundTiles_6x8", Vector3(0, top, 0), rry, Vector3(across / 6.0, across / 6.0 * 0.9, along / 8.0))
	for sg in [] if gabled else [0.0, PI]:
		wb._kit_put(g, "Roof_Front_Brick6", Vector3(0, top, 0) + Basis(Vector3.UP, rry + sg) * Vector3(0, 0, along / 2.0), rry + sg, Vector3(across / 6.0, across / 6.0 * 0.9, 1.0))
	wb._kit_put(g, "Prop_Chimney2", Vector3(lw / 2.0 - 1.3, top + (2.9 if gabled else 0.8), -ld / 2.0 + 1.6))
	# The house throws the shadow of a plain box and gable, not of every tile and beam.
	for c in g.get_children():
		(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	roof_shade(xf * Transform3D(Basis(Vector3.UP, rry), Vector3(0, top, 0)), Vector2(4.12 * across / 6.0, 4.85 * along / 8.0), 4.7 * across / 6.0 * 0.9)
	_box(null, xf * Transform3D(Basis(), Vector3(0, top / 2.0, 0)), Vector3(lw, top, ld), OLD)
	_box(stone, xf * Transform3D(Basis(), Vector3(-lw / 2.0 + C * (door_i + 0.5), -0.05, ld / 2.0 + 0.5)), Vector3(1.6, 0.2, 0.9), MID_TRIM, false)
	if bool(h.get("stables", false)):
		var st := Stables.new()
		st.build(self, g, xf, lw)
		for sz in [-1.0, 1.0]:
			st.gable(Vector3(0, top, sz * (ld / 2.0 - 0.05)), lw, 5.2, 0.0 if sz > 0.0 else PI)
		_loft_stair(g, xf, lw, ld, wall_h)
	if bool(h.get("jetty", false)):
		for i in nw:
			wb._kit_put(g, "Prop_Support", Vector3(-lw / 2.0 + C * i + 0.1, 0.0, ld / 2.0 + 0.02))
			wb._kit_put(g, "Balcony_Cross_Straight", Vector3(-lw / 2.0 + C * (i + 0.5), wall_h, ld / 2.0 + 0.75))
		_box(timber, xf * Transform3D(Basis(), Vector3(0, wall_h - 0.06, ld / 2.0 + 0.9)), Vector3(lw, 0.12, 1.8), LOG)
		for sx in [-1.0, 1.0]:      # and a rail at each end, from the wall to the front one
			wb._kit_put(g, "Balcony_Cross_Straight", Vector3(sx * (lw / 2.0 - 1.06), wall_h, ld / 2.0 + 0.9), sx * PI / 2.0, Vector3(0.9, 1.0, 1.0))
	if bool(h.get("sign", false)):
		var door_x := -lw / 2.0 + C * (door_i + 0.5)
		_box(timber, xf * Transform3D(Basis(), Vector3(door_x - 1.2, 3.0, ld / 2.0 + 0.7)), Vector3(0.09, 0.09, 1.3), DARK_WOOD)
		_box(timber, xf * Transform3D(Basis(), Vector3(door_x - 1.2, 2.45, ld / 2.0 + 0.85)), Vector3(0.07, 0.8, 0.95), Color("#6e2f22"))
		# a small fire painted on both faces
		for sx in [-1.0, 1.0]:
			for f in [[0.0, 0.36, "#e07a2a"], [0.0, 0.2, "#f4c65a"]]:
				_box(paint_vc, xf * Transform3D(Basis(Vector3.RIGHT, PI / 4.0), Vector3(door_x - 1.2 + sx * (0.045 if f[1] > 0.3 else 0.055), 2.42, ld / 2.0 + 0.85)), Vector3(0.02, f[1], f[1]), Color(f[2]), false)
	if int(h.get("vines", 0)) > 0:
		for i in 3:
			wb._kit_put(g, ["Prop_Vine1", "Prop_Vine2", "Prop_Vine4"][i], Vector3(-lw / 2.0 - 0.12, 2.6 + i * 1.1, -1.6 + i * 1.5), -PI / 2.0)
	if bool(h.get("logs", false)):
		# firewood stacked against the end wall
		for r in 3:
			for i in 6 - r:
				_drum(timber, xf * Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(lw / 2.0 + 1.15, 0.05 + r * 0.24, -1.0 + (i + r * 0.5) * 0.29)), 0.14, 0.14, 0.9, 6, LOG, LOG_NEW)
		var q := xf * Vector3(lw / 2.0 + 0.7, 0, -0.3)
		wd.add_shape(1, q.x, q.z, 0.5, 0.95, yaw, g.position.y + 0.67)
	if bool(h.get("garden", false)):
		# a wattle-edged vegetable bed beside the house
		var gx := -lw / 2.0 - 1.5
		_box(timber, xf * Transform3D(Basis(), Vector3(gx, 0.05, 0.2)), Vector3(1.9, 0.3, 3.2), DARK_WOOD, false)
		_box(paint_vc, xf * Transform3D(Basis(), Vector3(gx, 0.12, 0.2)), Vector3(1.7, 0.22, 3.0), Color("#4a3424"), false)
		var bed := xf * Vector3(gx, 0.25, 0.2)
		wd.add_shape(1, bed.x, bed.z, 0.95, 1.6, yaw, bed.y)
		for i in 15:
			var at := xf * Vector3(gx - 0.55 + (i % 3) * 0.55, 0.22, -1.0 + (i / 3) * 0.6)
			_drum(paint_vc, Transform3D(Basis(Vector3.UP, i), at), 0.12, 0.24, 0.16, 6, Color("#3f6a2c"), Color("#7fa34a"), false)


## An outside stair up the end wall to a loft door.
func _loft_stair(g: Node3D, xf: Transform3D, lw: float, ld: float, high: float) -> void:
	var x := lw / 2.0 + 0.62
	const STEPS := 13
	for i in STEPS:
		var z := ld / 2.0 - 0.2 - i * 0.3
		_box(timber, xf * Transform3D(Basis(), Vector3(x, high * (i + 1) / STEPS - 0.14, z)), Vector3(1.0, 0.09, 0.34), LOG, false)
	var run := Vector2(STEPS * 0.3, high).length()
	var tilt := Basis(Vector3.RIGHT, atan2(high, STEPS * 0.3))
	for sx in [-0.52, 0.52]:
		_box(timber, xf * Transform3D(tilt, Vector3(x + sx, high / 2.0 - 0.15, ld / 2.0 - 0.1 - STEPS * 0.15)), Vector3(0.09, 0.22, run), DARK_WOOD, false)
	_box(timber, xf * Transform3D(tilt, Vector3(x + 0.52, high / 2.0 + 0.85, ld / 2.0 - 0.1 - STEPS * 0.15)), Vector3(0.09, 0.09, run), DARK_WOOD, false)
	var landing := ld / 2.0 - 0.35 - STEPS * 0.3 - 0.35
	_box(timber, xf * Transform3D(Basis(), Vector3(x, high - 0.06, landing)), Vector3(1.1, 0.12, 1.1), LOG, false)
	_box(timber, xf * Transform3D(Basis(), Vector3(x + 0.45, high / 2.0, landing - 0.45)), Vector3(0.14, high, 0.14), DARK_WOOD, false)
	wb._kit_put(g, "Door_1_Flat", Vector3(lw / 2.0 + 0.08, high, landing + 0.55), PI / 2.0)
	var mid := xf * Vector3(x, 0, ld / 2.0 - 0.2 - STEPS * 0.17)
	wd.add_shape(1, mid.x, mid.z, 0.58, STEPS * 0.17 + 0.35, xf.basis.get_euler().y)


func _flower_box(at: Transform3D) -> void:
	_box(timber, at * Transform3D(Basis(), Vector3(0, 0.98, 0.26)), Vector3(1.2, 0.2, 0.26), DARK_WOOD, false)
	for i in 5:
		var p := at * Vector3(-0.46 + i * 0.23, 1.06, 0.27)
		var r := _h(p.x * 3.0, p.z * 3.0, i)
		_drum(paint_vc, Transform3D(Basis(Vector3.UP, r * 6.0), p), 0.09, 0.13, 0.12 + 0.06 * r, 5, Color("#4c7434"),
			[Color("#c8443a"), Color("#e8c24a"), Color("#6f8f3e"), Color("#d8d0e8")][int(r * 3.99)], false)


## Where the stone wall meets the palisade the masons are still at work: a scaffold, a stack of cut
## blocks and a trestle. The fort isn't finished growing.
func _mason_scaffold() -> void:
	var fence: Array = wd.d["fort"]["walls"].filter(func(w): return str(w["style"]) == "timber")[0]["pts"]
	var a := _w(fence[0])
	var b := _w(fence[1])
	var d := (b - a).normalized()
	var inward := Vector2(d.y, -d.x)
	var c := a + d * 5.4 + inward * 1.5
	var yaw := _yaw(d)
	var g := Transform3D(Basis(Vector3.UP, yaw), Vector3(c.x, _gy(c), c.y))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_drum(timber, g * Transform3D(Basis(), Vector3(sx * 1.6, -0.2, sz * 0.55)), 0.08, 0.07, 3.9, 6, LOG, LOG_NEW)
		_box(timber, g * Transform3D(Basis(Vector3.RIGHT, 0.45), Vector3(sx * 1.6, 1.2, 0)), Vector3(0.07, 2.4, 0.07), LOG, false)
	for y in [1.7, 3.2]:
		_box(timber, g * Transform3D(Basis(), Vector3(0, y, 0)), Vector3(3.7, 0.08, 1.3), LOG_NEW)
	wd.add_shape(1, c.x, c.y, 1.75, 0.7, yaw)
	# Courses of the new wall, begun in front of the logs, beside the scaffold: carts pass on the way to the stable.
	var w := c + d * 3.2 - inward * 0.3
	for i in 9:
		var q := w + d * (float(i % 3) * 0.72 - 0.72)
		_boxat(stone, Vector3(q.x, _gy(q) + 0.18 + (i / 3) * 0.36, q.y), Vector3(0.68, 0.34, 0.5), _shade(MID, 0.95 + 0.1 * _h(i, 6.0)), yaw + (_h(i, 8.0) - 0.5) * 0.12)
	wd.add_shape(1, w.x, w.y, 1.1, 0.3, yaw, _gy(w) + 1.07)


# ---------------- insides of the walk-in buildings ----------------
var insides: Array = []     # {"node", "rect", "door", "far"}


## A node for a building's furniture and lamps, in the same place as the building g.
func inside(g: Node3D, b: Dictionary, far: float) -> Node3D:
	var n := Node3D.new()
	n.name = "Inside_" + str(b["kind"])
	n.transform = g.transform
	wb.root.add_child(n)
	var dr: Dictionary = wd.door_of(b)
	insides.append({"node": n, "door": Vector2(float(dr["x"]), float(dr["z"])), "far": far, "side": str(dr["side"]),
		"rect": Rect2(float(b["x"]) * C, float(b["y"]) * C, float(b["w"]) * C, float(b["h"]) * C)})
	return n


## Joins each inside into a few meshes. Returns the nodes, for the outdoor join to leave alone.
func join_insides(merge, moving: Array) -> Array:
	var nodes: Array = []
	for it in insides:
		merge.run(it["node"], 1e9, moving)
		it["node"].visible = false
		nodes.append(it["node"])
	return nodes


const LAMP_FADE := 0.6      # seconds
const LAMP_JUMP := 10.0     # metres in one frame: the player was carried there, so nothing fades
var _tick_at := Vector2.INF

## Shows the inside of a building while the player is in it or in front of its door, near enough to
## see through it. Its lamps reach out into the street, so they come up and die down rather than snap.
func tick(x: float, z: float, dt: float) -> void:
	var p := Vector2(x, z)
	var jumped := not _tick_at.is_finite() or p.distance_to(_tick_at) > LAMP_JUMP
	_tick_at = p
	for it in insides:
		var node: Node3D = it["node"]
		var share: float = it.get("share", 0.0) if node.visible else 0.0
		var on: bool = (it["rect"] as Rect2).grow(1.0).has_point(p)
		if not on:
			var far: float = float(it["far"]) + (2.0 if it.get("on", false) else 0.0)
			var d: Vector2 = p - it["door"]
			var out: float = {"e": d.x, "w": -d.x, "n": -d.y}.get(it["side"], d.y)
			on = d.length() < far and out > -2.0
		it["on"] = on
		var next := move_toward(share, 1.0 if on else 0.0, 1.0 if jumped else dt / LAMP_FADE)
		if next != share or not it.has("share"):
			it["share"] = next
			if not it.has("lamps"):
				it["lamps"] = node.find_children("*", "OmniLight3D", true, false)
			for l in it["lamps"]:
				if is_instance_valid(l):
					l.set_meta("share", next)
		if (on or next > 0.0) != node.visible:
			node.visible = on or next > 0.0
