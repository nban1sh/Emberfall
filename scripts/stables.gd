extends RefCounted
## The inn's stables: a timber and plaster range built against the west end of The Banked Fire, three
## arched bays with half doors under little gables, a horse in each, and a railed yard of straw in front
## with two more. fort_square.gd _house() calls build(). Written in the inn's own frame: x across
## (west is -x), z along, the inn's front toward +z.

const Hay = preload("res://scripts/hay.gd")

const LONG := 10.0           # metres along the inn's end wall outwards
const BACK := -3.0           # flush with the inn's back
const FRONT := 1.4           # the arches
const RAILS := 4.7           # the yard's front fence
const GATE := Vector2(3.6, 5.8)   # the gap in it, from the range's far end
const WALL := 3.12
const FOOT := -0.1           # the ground, under the inn's own origin
const SPRING := 1.65
const ARCH := 1.3            # an arch's half width, and its rise
const PLASTER := Color("#e6ddc8")

var f        # fort_square.gd
var wb
var wd
var g: Node3D
var xf: Transform3D
var x0 := 0.0
var plaster: Material


func build(fort, house: Node3D, at: Transform3D, lw: float) -> void:
	f = fort
	wb = f.wb
	wd = f.wd
	g = house
	xf = at
	x0 = -lw / 2.0 - LONG
	plaster = wb.art.paint("#e6ddc8", 1, 1.0, 0.92)
	_walls()
	_front()
	_roof()
	_yard()
	_straw()
	_horses()
	var mid := Vector3(x0 + LONG / 2.0, 0, (BACK + RAILS) / 2.0)
	f._solid.append([(xf * Transform3D(Basis(), mid)).affine_inverse(), Vector2(LONG / 2.0, (RAILS - BACK) / 2.0)])


func _beam(at: Vector3, size: Vector3, turn: Vector3 = Vector3.ZERO, col: Color = Color("#4a3426")) -> void:
	f._box(f.timber, xf * Transform3D(Basis.from_euler(turn), at), size, col, false)


## Stops walkers: middle (x, z) and half sizes in the inn's frame; top is how high it stands when it can be jumped.
func _block(x: float, z: float, hx: float, hz: float, top: float = INF) -> void:
	var p := xf * Vector3(x, 0, z)
	wd.add_shape(1, p.x, p.z, hx, hz, xf.basis.get_euler().y, top if top == INF else xf.origin.y + top)


func _walls() -> void:
	# The back and the far end, in the village kit's timbered plaster.
	for i in 5:
		wb._kit_put(g, "Wall_Plaster_WoodGrid", Vector3(x0 + 1.0 + i * 2.0, FOOT, BACK), PI)
	for i in 2:
		wb._kit_put(g, "Wall_Plaster_WoodGrid", Vector3(x0, FOOT, BACK + (FRONT - BACK) * (i + 0.5) / 2.0), -PI / 2.0,
			Vector3((FRONT - BACK) / 4.0, 1, 1))
	# boards on the inner faces, and between the stalls
	_beam(Vector3(x0 + LONG / 2.0, 1.2, BACK + 0.14), Vector3(LONG, 2.6, 0.06), Vector3.ZERO, Color("#3a2a1e"))
	for i in [1, 2]:
		var x: float = x0 + LONG * i / 3.0
		_beam(Vector3(x, 0.65, (BACK + FRONT) / 2.0), Vector3(0.12, 1.5, FRONT - BACK - 0.3))
		_block(x, (BACK + FRONT) / 2.0, 0.08, (FRONT - BACK) / 2.0)
	_block(x0 + LONG / 2.0, BACK, LONG / 2.0, 0.2)
	_block(x0, (BACK + FRONT) / 2.0, 0.2, (FRONT - BACK) / 2.0)


func _front() -> void:
	var bay := LONG / 3.0
	for i in 4:
		var x := x0 + bay * i
		_beam(Vector3(x, WALL / 2.0 + FOOT, FRONT), Vector3(0.22, WALL, 0.3))
		_block(x, FRONT, 0.14, 0.18)
	_beam(Vector3(x0 + LONG / 2.0, WALL + FOOT, FRONT), Vector3(LONG, 0.22, 0.34))
	for i in 3:
		var mid := x0 + bay * (i + 0.5)
		# plaster round a round arch, in narrow slices
		const N := 14
		for k in N:
			var u := -bay / 2.0 + bay * (k + 0.5) / N
			var low := FOOT if absf(u) >= ARCH else SPRING + sqrt(ARCH * ARCH - u * u)
			f._box(f.paint_vc, xf * Transform3D(Basis(), Vector3(mid + u, (low + WALL + FOOT) / 2.0, FRONT)),
				Vector3(bay / N, WALL + FOOT - low, 0.18), PLASTER, true)
		for k in 8:   # the arch's timber
			var a := PI * (k + 0.5) / 8.0
			_beam(Vector3(mid + cos(a) * ARCH, SPRING + sin(a) * ARCH, FRONT + 0.05), Vector3(ARCH * PI / 8.0 + 0.05, 0.14, 0.16), Vector3(0, 0, a + PI / 2.0))
		for sx in [-1.0, 1.0]:
			_beam(Vector3(mid + sx * ARCH, SPRING / 2.0 + FOOT, FRONT + 0.05), Vector3(0.12, SPRING - FOOT, 0.16))
			_beam(Vector3(mid + sx * 1.3, 2.75, FRONT + 0.1), Vector3(0.12, 0.75, 0.08), Vector3(0, 0, sx * 0.75))
			# a half door: boards, two ledges and a brace
			var w := ARCH - 0.03
			var dx: float = mid + sx * w / 2.0
			for b in 5:
				_beam(Vector3(dx - w / 2.0 + w * (b + 0.5) / 5.0, 0.53, FRONT), Vector3(w / 5.0 - 0.02, 1.2, 0.07), Vector3.ZERO, Color("#7a5a3a"))
			for y in [0.18, 0.93]:
				_beam(Vector3(dx, y, FRONT + 0.06), Vector3(w - 0.06, 0.11, 0.05))
			_beam(Vector3(dx, 0.55, FRONT + 0.06), Vector3(1.38, 0.09, 0.05), Vector3(0, 0, sx * 0.54))
		_block(mid, FRONT, ARCH, 0.08, 1.15)   # a half door can be jumped, so nobody is shut in


func _roof() -> void:
	var cz := (BACK + FRONT) / 2.0
	var cx := x0 + LONG / 2.0
	var before := g.get_child_count()
	wb._kit_put(g, "Roof_RoundTiles_6x8", Vector3(cx, WALL, cz), PI / 2.0, Vector3((FRONT - BACK) / 6.0, 0.62, 1.15))
	var bay := LONG / 3.0
	for i in 3:
		var mid := x0 + bay * (i + 0.5)
		wb._kit_put(g, "Roof_RoundTiles_4x4", Vector3(mid, WALL - 0.05, 0.65), 0.0, Vector3(0.6, 0.5, 0.45))
		gable(Vector3(mid, WALL + FOOT + 0.06, FRONT + 0.1), 2.8, 1.65, 0.0)
	gable(Vector3(x0, WALL + FOOT, cz), FRONT - BACK, 2.7, -PI / 2.0)
	for i in range(before, g.get_child_count()):
		if g.get_child(i) is GeometryInstance3D:
			(g.get_child(i) as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.roof_shade(xf * Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(cx, WALL, cz)), Vector2((FRONT - BACK) * 0.69, LONG / 2.0), 3.0)


## A timbered plaster gable end, its foot's middle at `at`, facing `turn` round from the inn's front.
func gable(at: Vector3, wide: float, high: float, turn: float) -> void:
	var p := PrismMesh.new()
	p.size = Vector3(wide, high, 0.16)
	wb.part(g, p, plaster, at + Vector3(0, high / 2.0, 0), Vector3(0, turn, 0), Vector3.ONE, false)
	var b := Basis(Vector3.UP, turn)
	var out := b * Vector3(0, 0, 0.1)
	var rise := atan2(high, wide / 2.0)
	var slope := Vector2(wide / 2.0, high).length()
	for sx in [-1.0, 1.0]:
		f._box(f.timber, xf * Transform3D(b * Basis(Vector3.BACK, -sx * rise), at + out + b * Vector3(sx * wide / 4.0, high / 2.0, 0)),
			Vector3(slope, 0.16, 0.1), Color("#4a3426"), false)
		f._box(f.timber, xf * Transform3D(b, at + out + b * Vector3(sx * wide * 0.2, high * 0.29, 0)), Vector3(0.11, high * 0.58, 0.08), Color("#4a3426"), false)
	f._box(f.timber, xf * Transform3D(b, at + out + Vector3(0, 0.06, 0)), Vector3(wide, 0.16, 0.1), Color("#4a3426"), false)
	f._box(f.timber, xf * Transform3D(b, at + out + Vector3(0, high / 2.0, 0)), Vector3(0.12, high, 0.09), Color("#4a3426"), false)
	f._box(f.timber, xf * Transform3D(b, at + out + Vector3(0, high * 0.45, 0)), Vector3(wide * 0.54, 0.11, 0.09), Color("#4a3426"), false)


## Stone posts and two rails round the front, low enough to jump, with a gateway left open.
func _yard() -> void:
	var runs: Array = [[Vector2(x0, FRONT), Vector2(x0, RAILS)], [Vector2(x0, RAILS), Vector2(x0 + GATE.x, RAILS)],
		[Vector2(x0 + GATE.y, RAILS), Vector2(x0 + LONG, RAILS)]]
	for r in runs:
		var a: Vector2 = r[0]
		var e: Vector2 = r[1]
		var mid := (a + e) / 2.0
		var along := e - a
		var flat := absf(along.x) > absf(along.y)
		var size := Vector3(along.length(), 0.11, 0.09) if flat else Vector3(0.09, 0.11, along.length())
		for y in [0.45, 0.82]:
			_beam(Vector3(mid.x, y, mid.y), size, Vector3.ZERO, Color("#7a5a3a"))
		for p in [a, e]:
			f._box(f.stone, xf * Transform3D(Basis(), Vector3(p.x, 0.45, p.y)), Vector3(0.36, 1.1, 0.36), Color("#9a948a"))
			f._box(f.stone, xf * Transform3D(Basis(), Vector3(p.x, 1.05, p.y)), Vector3(0.46, 0.12, 0.46), Color("#b4ada0"))
		_block(mid.x, mid.y, maxf(along.length() / 2.0 if flat else 0.0, 0.1), maxf(0.1 if flat else along.length() / 2.0, 0.1), 0.95)


func _straw() -> void:
	var at := Vector3(x0 + LONG / 2.0, FOOT + 0.06, (BACK + RAILS) / 2.0)
	wb.part(g, Hay.bedding(Vector2(LONG - 0.3, RAILS - BACK - 0.3), 5), Hay.material(), at, Vector3.ZERO, Vector3.ONE, false)
	for q in [[0.7, 0.0], [LONG - 0.7, 1.0]]:   # bales in the yard's corners
		var p := Vector3(x0 + float(q[0]), 0.27, FRONT + 0.6 + float(q[1]) * 0.2)
		wb.part(g, Hay.square_bale(Vector3(1.0, 0.65, 0.7), 3 + int(q[1])), Hay.material(), p)
		_block(p.x, p.z, 0.5, 0.35, 0.65)


func _horses() -> void:
	if wb.assets == null:
		return
	# where each stands and which way it looks: three over their half doors, two out in the yard
	var bay := LONG / 3.0
	var places: Array = [[bay * 0.5, 0.0, 0.0], [bay * 1.5, -0.1, 0.1], [bay * 2.5, 0.05, -0.08],
		[2.3, 3.1, PI / 2.0 + 0.2], [LONG - 1.6, 3.3, -PI / 2.0]]
	for i in places.size():
		var horse: Dictionary = wb.assets.make_animal("horse", {"variant": i, "scale": 0.88})
		if horse.is_empty():
			return
		var root: Node3D = horse["root"]
		root.name = "StableHorse_%d" % (i + 1)
		root.position = Vector3(x0 + float(places[i][0]), FOOT + 0.08, float(places[i][1]))
		root.rotation.y += float(places[i][2])
		g.add_child(root)
		wb.stalled.append(root)
		var p := xf * root.position
		wd.add_shape(1, p.x, p.z, 0.45, 1.0)
