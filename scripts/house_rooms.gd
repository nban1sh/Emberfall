extends RefCounted
## The inside of the player's house, made from the village kit, the keep's furniture (keep_builder.gd)
## and a few pieces of its own. house.gd asks for one room at a time; it stands far off the map, and is
## taken down again when the player leaves it. Everything is in the room's own frame: x across, z depth,
## the way out at +z (the balcony's side upstairs).
##
## make() returns {"solids", "spots", "bits", "stands", "racks", "top", "w", "d"}. A spot is a place the player can
## use or look at: {"id", "p" (Vector2), "y", "r"}. bits are nodes house.gd hides or changes later.

const KB = preload("res://scripts/keep_builder.gd")
const StaticMerge = preload("res://scripts/static_merge.gd")
const FLOOR := 0.07
const SIZE := {"main": Vector2(18, 12), "cellar": Vector2(14, 10), "upstairs": Vector2(14, 10)}   # an odd number of 2 m wall pieces across, for a door in the middle
const TOP := {"main": 4.3, "cellar": 3.4, "upstairs": 3.8}
const WOOD_SKIN := "#a87848"
const FORK := 0.36          # how far the kit's walls reach into the room

## Which stands are in which room, with the stage of the repairs they come with: [x, z, facing].
const STANDS := {
	"main": [[1, 1, -1.8, -4.7, 0.0], [2, 2, 1.8, -4.7, 0.0], [5, 5, -7.7, -3.1, 1.2]],
	"cellar": [[3, 3, 0.0, -3.8, 0.0]],
	"upstairs": [[4, 4, 1.3, -3.8, 0.0]]}

## Trophies: where they hang or stand in the main room. [boss, model or shape, position, rotation, length]
const TROPHIES := [
	["hollow_king", "morcant_sword", Vector3(-7.72, 3.2, 0.0), Vector3(1.45, 0, 0), 2.6],
	["bonecaller", "vurn_staff", Vector3(-8.5, 1.5, 2.05), Vector3(0.12, 0, 0), 2.1],
	["gutmaw", "gutmaw_cleaver", Vector3(-8.5, 2.4, -2.1), Vector3(0.5, 0, 0), 1.0],
	["keeper_hollis", "hollis_sword", Vector3(-7.2, 2.25, 5.5), Vector3(0, 0, 0.95), 1.4],
	["gaoler", "brannoc_hook", Vector3(-5.2, 2.25, 5.5), Vector3(0, 0, 0.8), 1.3],
	["gorrak", "gorrak_cleaver", Vector3(-3.2, 2.25, 5.5), Vector3(0, 0, 0.8), 1.3],
	["court_captain", "halvard_axe", Vector3(3.2, 2.25, 5.5), Vector3(0, 0, 0.8), 1.4],
	["pale_huntsman", "huntsman_spear", Vector3(5.2, 2.25, 5.5), Vector3(0, 0, 0.9), 1.75],
	["ashen_abbot", "abbot_crozier", Vector3(7.2, 2.25, 5.5), Vector3(0, 0, -0.9), 1.6],
	["mother_wrack", "shackles", Vector3(-7.2, 1.02, 5.38), Vector3(0, 0.3, 0), 1.0],
	["brood_queen", "fang", Vector3(-5.2, 1.02, 5.38), Vector3(0, 0.3, 0), 1.0],
	["skrag", "ember_crown", Vector3(-3.2, 1.02, 5.38), Vector3(0, 0.2, 0), 1.0],
	["queen_ysmere", "pale_crown", Vector3(3.2, 1.02, 5.38), Vector3(0, 0.2, 0), 1.0],
	["cinderhulk", "cold_heart", Vector3(5.2, 1.02, 5.38), Vector3(0, 0.3, 0), 1.0],
	["vhalgrath", "horn", Vector3(7.2, 1.02, 5.38), Vector3(0, 0.2, 0), 1.0]]


## Stands in for world_data.gd while furniture is put down, and keeps what blocks the way.
class Walls:
	var C := 2.0
	var solids: Array = []
	func add_solid(rect: Rect2, hgt: float = 3.0, top: float = INF) -> void:
		solids.append([rect, hgt, top])


var main
var wb
var kb := KB.new()
var walls := Walls.new()
var _rng := RandomNumberGenerator.new()
var _plaster: StandardMaterial3D
var _brick: StandardMaterial3D
var _web_mat: StandardMaterial3D
var _shapes := {}      # trophy shapes, made once
var whole: Node3D      # everything of the room, to be taken away with it
var g: Node3D          # the room being made, in its place
var room := ""
var w := 0.0
var d := 0.0
var top := 0.0
var spots: Array = []
var bits := {}
var racks := {}        # number -> where its weapons hang


func setup(main_ref) -> void:
	main = main_ref
	wb = main.wb
	kb.wb = wb
	kb.wd = walls
	kb.lining = wb.kb.lining


# ---------------- small helpers ----------------
func _paint(tex: String, col: String, scl: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/buildings/village/%s.png" % tex)
	m.albedo_color = Color(col)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * scl
	m.roughness = 0.95
	return m


func _b(sx: float, sy: float, sz: float, m: Material, x: float, y: float, z: float, rot := Vector3.ZERO, shadow := true, at: Node3D = g) -> MeshInstance3D:
	return kb._part(at, wb.box(sx, sy, sz), m, Vector3(x, y, z), rot, shadow)


func _bit(nm: String) -> Node3D:
	var n := Node3D.new()
	n.name = nm
	g.add_child(n)
	bits[nm] = n
	return n


func _spot(id: String, x: float, z: float, y: float, r: float = 1.7) -> void:
	spots.append({"id": id, "p": Vector2(x, z), "y": y, "r": r})


func _flame(at: Vector3, s: float) -> void:
	wb.crypt_build._add_flame(g, at, s)


# ---------------- a room ----------------
## stage 0 is the house as it was found; see house.gd stage().
func make(nm: String, at: Vector3, stage: int) -> Dictionary:
	room = nm
	w = SIZE[nm].x
	d = SIZE[nm].y
	top = TOP[nm]
	g = Node3D.new()
	g.name = "HouseRoom"
	g.position = at
	whole = Node3D.new()
	wb.root.add_child(whole)
	whole.add_child(g)
	var world: Node3D = wb.root
	wb.root = whole   # the floor (wb._mm) goes there
	walls.solids = []
	spots = []
	bits = {}
	racks = {}
	_rng.seed = 7
	if _plaster == null:
		_plaster = _paint("T_Plaster_BaseColor", "#ffffff", 0.5)
		_brick = _paint("T_UnevenBrick_BaseColor", "#b8aca0", 0.4)
	var flames: int = wb.flames.size()
	var lamps: int = wb.crypt_lights.size()
	_b(w + 1.0, 0.2, d + 1.0, wb.darkw, 0, top + 0.3, 0)      # keeps the sun out but for the windows
	kb.ceiling(g, w, d, top)
	match nm:
		"main":
			_main(stage)
		"cellar":
			_cellar(stage)
		"upstairs":
			_upstairs()
	wb.root = world
	for l in wb.crypt_lights.slice(lamps):
		l.set_meta("base_energy", l.light_energy)
	var out := {"solids": walls.solids, "spots": spots, "bits": bits, "stands": _stands(stage), "racks": racks, "top": top, "w": w, "d": d}
	var moving: Array = bits.values() + wb.flames.slice(flames)
	for s in out["stands"].values() + racks.values():
		moving.append(s)
	StaticMerge.run(g, INF, moving)
	return out


## The four walls. doors and wins: [side, module]; sides are 0 the front (+z), 1 the back, 2 east, 3 west.
func _walls(kind: String, doors: Array, wins: Array) -> void:
	for side in 4:
		var n := int((w if side < 2 else d) / 2.0)
		var ry: float = [0.0, PI, PI / 2.0, -PI / 2.0][side]
		var bas := Basis(Vector3.UP, ry)
		for i in n:
			var pos := bas * Vector3(-n + 2.0 * (i + 0.5), 0, (d if side < 2 else w) / 2.0)
			if [side, i] in doors:
				kb.kit(g, "Wall_%s_Door_Round" % kind, pos, ry)
				kb.kit(g, "Door_1_Round", pos + bas * Vector3(-0.597, 0, -0.12), ry, Vector3(1.17, 1.05, 1.0))   # fills the arch
				kb._part(g, wb.box(1.6, 2.6, 0.05), kb._m("#0c0a08"), pos + bas * Vector3(0, 1.3, 0.12), Vector3(0, ry, 0), false)
				if kind == "UnevenBrick":
					_door_lining(pos, ry)
			elif [side, i] in wins:
				kb.kit(g, "Wall_%s_Window_Wide_Round" % kind, pos, ry)
				kb.kit(g, "Window_Wide_Round1", pos, ry)
			else:
				kb.kit(g, "Wall_%s_Straight" % kind, pos, ry)
				if kind == "UnevenBrick":
					kb.line_piece(g, pos, ry, top, false)   # the kit's brick is plastered on the inside
	# plaster (or brick) and a timber rail above the kit's walls, which are 3 m high
	var m: Material = _plaster if kind == "Plaster" else _brick
	for s in [-1.0, 1.0]:
		_b(w, top - 3.0, 0.3, m, 0, (top + 3.0) / 2.0, s * (d / 2.0 - 0.17), Vector3.ZERO, false)
		_b(w, 0.2, 0.1, wb.darkw, 0, 3.05, s * (d / 2.0 - FORK), Vector3.ZERO, false)
		_b(0.3, top - 3.0, d, m, s * (w / 2.0 - 0.17), (top + 3.0) / 2.0, 0, Vector3.ZERO, false)
		_b(0.1, 0.2, d, wb.darkw, s * (w / 2.0 - FORK), 3.05, 0, Vector3.ZERO, false)


## Stone round an arched door, over the plaster on the inside of the kit's brick, and a timber frame on it.
func _door_lining(pos: Vector3, ry: float) -> void:
	var bas := Basis(Vector3.UP, ry)
	const FACE := -0.355
	const KIT := -0.2      # how far in the kit's own wall is
	var arch: Array = [Vector2(-0.655, 0), Vector2(-0.655, 2.16), Vector2(-0.51, 2.3), Vector2(-0.34, 2.4), Vector2(-0.17, 2.46), Vector2(0, 2.47),
		Vector2(0.17, 2.46), Vector2(0.34, 2.4), Vector2(0.51, 2.3), Vector2(0.655, 2.16), Vector2(0.655, 0)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(a: Vector3, b: Vector3, c: Vector3, e: Vector3, face: Vector3) -> void:
		st.set_normal(face)
		var turn: bool = (b - a).cross(c - a).dot(face) > 0.0   # seen from the front, corners go clockwise
		for v in [a, c, b, a, e, c] if turn else [a, b, c, a, c, e]:
			st.add_vertex(v)
	for s in [-1.0, 1.0]:
		quad.call(Vector3(s, 0, FACE), Vector3(s, top, FACE), Vector3(s * 0.655, top, FACE), Vector3(s * 0.655, 0, FACE), Vector3.FORWARD)
	for k in arch.size() - 1:
		var a: Vector2 = arch[k]
		var b: Vector2 = arch[k + 1]
		if k > 0 and k < arch.size() - 2:
			quad.call(Vector3(a.x, a.y, FACE), Vector3(a.x, top, FACE), Vector3(b.x, top, FACE), Vector3(b.x, b.y, FACE), Vector3.FORWARD)
		var inward := Vector3(b.y - a.y, a.x - b.x, 0).normalized()
		quad.call(Vector3(a.x, a.y, FACE), Vector3(a.x, a.y, KIT), Vector3(b.x, b.y, KIT), Vector3(b.x, b.y, FACE), inward)
		var mid := (a + b) / 2.0
		var out := Vector2(a.y - b.y, b.x - a.x).normalized() * 0.05
		kb._part(g, wb.box(0.12, a.distance_to(b) + 0.05, 0.08), wb.darkw, pos + bas * Vector3(mid.x + out.x, mid.y + out.y, FACE - 0.02), Vector3(0, ry, (b - a).angle() - PI / 2.0))
	kb._part(g, st.commit(), kb.lining, pos, Vector3(0, ry, 0), false)


## Curtains beside a window and the rod they hang from.
func _curtains(side: int, i: int) -> void:
	var n := int((w if side < 2 else d) / 2.0)
	var ry: float = [0.0, PI, PI / 2.0, -PI / 2.0][side]
	var bas := Basis(Vector3.UP, ry)
	var pos := bas * Vector3(-n + 2.0 * (i + 0.5), 0, (d if side < 2 else w) / 2.0)
	for s in [-1.0, 1.0]:
		for k in 4:   # folds
			kb._part(g, wb.cyl(0.05, 0.06, 1.95, 8), kb._m("#7c2a26", "", 0.95), pos + bas * Vector3(s * (0.8 + k * 0.08), 1.6, -0.42 - 0.02 * (k % 2)))
	kb._part(g, wb.cyl(0.03, 0.03, 2.4, 8), wb.darkw, pos + bas * Vector3(0, 2.58, -0.42), Vector3(0, ry, PI / 2.0))


func _rug(x: float, z: float, sx: float, sz: float, col: String) -> void:
	_b(sx + 0.2, 0.02, sz + 0.2, kb._m("#b08a3a", "", 0.6), x, FLOOR + 0.005, z, Vector3.ZERO, false)
	_b(sx, 0.025, sz, kb._m(col, "", 0.95), x, FLOOR + 0.01, z, Vector3.ZERO, false)


## Light on the figures, without shadows.
func _glow(x: float, y: float, z: float, energy: float = 1.6, rng: float = 5.0, col := "#ffcf90") -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(col)
	l.omni_range = rng
	l.light_energy = energy
	l.position = Vector3(x, y, z)
	g.add_child(l)


## A chest of assets/props/stores, its lock facing local +z of ry, h high.
func _chest(kind: String, x: float, z: float, ry: float, h: float) -> void:
	kb.prop(g, "props/stores/%s.glb" % kind, Vector3(x, FLOOR - 0.02, z), ry, h)


func _table(x: float, z: float, stage: int) -> void:
	kb.long_table(g, Vector3(x, 0, z), 2.0, PI / 2.0, false)
	kb.chair(g, Vector3(x - 0.3, 0, z - 0.85), 0.0)
	if stage >= 2:
		kb.table_food(g, Vector3(x, 0, z), 2.0, PI / 2.0, 5)


# ---------------- the front room ----------------
func _main(stage: int) -> void:
	kb.floor_tiles(g, w, d, "Floor_WoodDark")
	var wins := [[3, 0], [3, 5], [1, 0], [1, 8]]
	_walls("Plaster", [[0, 4], [2, 1], [2, 5]], wins)
	for x in [-3.6, 0.0, 3.6]:   # posts between the figures
		_b(0.2, top, 0.16, wb.darkw, x, top / 2.0, -d / 2.0 + 0.4)
	_spot("out", 0.0, d / 2.0 - 0.7, 1.9, 1.5)
	_spot("cellar_door", w / 2.0 - 0.7, -4.9, 1.9, 1.5)
	_spot("up_door", w / 2.0 - 0.7, 3.0, 1.9, 1.5)
	kb.hearth(g, Vector3(-w / 2.0 + 0.75, 0, 0.0), PI / 2.0, top)
	# the notebook, on a slanted stand by the east wall: its low edge, with a lip for the book, is to the room
	_b(0.09, 1.0, 0.09, wb.darkw, 7.6, 0.5, -1.7)
	_b(0.5, 0.06, 0.5, wb.darkw, 7.6, 0.09, -1.7)
	_b(0.5, 0.05, 0.62, wb.wood, 7.6, 1.05, -1.7, Vector3(0, 0, 0.4))
	_b(0.04, 0.09, 0.62, wb.darkw, 7.365, 0.985, -1.7, Vector3(0, 0, 0.4))
	_b(0.34, 0.03, 0.5, kb._m("#5c3520"), 7.59, 1.087, -1.7, Vector3(0, 0, 0.4), false)
	_b(0.31, 0.03, 0.47, kb._m("#e6dcc0"), 7.585, 1.102, -1.7, Vector3(0, 0, 0.4), false)
	kb.solid(g, Vector3(7.6, 0, -1.7), 0.5, 0.5, 1.1)
	_spot("notebook", 7.6, -1.7, 1.55)
	if stage == 0:
		_main_ruin(wins)
		return
	_table(-2.8, 1.0, stage)
	kb.chair(g, Vector3(-5.5, 0, 1.7), -PI * 0.65, 1.25)
	# the board the trophies stand on, either side of the door
	for x in [-5.2, 5.2]:
		_b(5.6, 0.07, 0.5, wb.planks, x, 0.98, 5.38)
		_b(5.6, 0.12, 0.05, wb.darkw, x, 0.9, 5.15)
		for k in [-2.5, 0.0, 2.5]:
			_b(0.1, 0.95, 0.36, wb.darkw, x + k, 0.475, 5.42)
		kb.solid(g, Vector3(x, 0, 5.38), 5.6, 0.55, 1.0, 1.02)
	_trophies()
	_rack(3, -5.3, -d / 2.0 + FORK + 0.04, 0.0)
	_glow(-3.0, 3.1, -2.4, 1.7, 6.0)
	_glow(0.0, 3.1, 3.2, 1.7, 8.5)
	if stage == 1:
		# still bare: a few holes in the plaster, a crate for a cupboard, and one lamp
		for c in [[0.7, 1.9, 0.6], [3.4, 1.2, 0.5], [5.0, 2.3, 0.45]]:
			kb._part(g, _patch(c[2]), _brick, Vector3(c[0], c[1], -d / 2.0 + FORK), Vector3.ZERO, false)
		kb.prop(g, "props/stylized-armory/Box.001.fbx", Vector3(4.6, 0, -4.6), 0.3, 0.6)
		kb.solid(g, Vector3(4.6, 0, -4.6), 0.8, 0.8, 0.6)
		kb.prop(g, "props/stylized-armory/Broom_001.fbx", Vector3(3.9, 0, -5.4), 0.0, 1.4)
		return
	_panelling([[0, 4], [2, 1], [2, 5]])
	_rug(0.0, -4.35, 6.4, 1.9, "#6e2626")
	_rack(4, 5.3, -d / 2.0 + FORK + 0.04, 0.0)
	_rug(-2.8, 1.0, 4.6, 3.1, "#2f4668")
	for x in [-1.8, 1.8]:
		kb.wall_banner(g, Vector3(x, 2.1, -d / 2.0 + 0.4), 0.0, 0.74)
	for x in [-3.6, 3.6]:
		kb.sconce(g, Vector3(x, 1.7, -d / 2.0 + 0.48), 0.0)
	_glow(3.6, 3.1, -2.4, 1.7, 6.0)
	for q in wins:
		_curtains(q[0], q[1])
	kb.chandelier(g, Vector3(0.0, top - 1.0, 0.9), top)
	kb.chair(g, Vector3(-5.5, 0, -1.1), -PI * 0.35, 1.25)
	_bookcase(8.42, 0.6, -PI / 2.0)
	# somewhere to sit and read, on the other side of the room
	_rug(4.6, 1.0, 3.6, 3.1, "#3d5a45")
	_b(0.9, 0.06, 0.9, wb.planks, 4.6, 0.62, 1.0)
	_b(0.12, 0.6, 0.12, wb.darkw, 4.6, 0.3, 1.0)
	_b(0.6, 0.06, 0.6, wb.darkw, 4.6, 0.1, 1.0)
	_b(0.3, 0.06, 0.22, kb._m("#33476a"), 4.45, 0.68, 1.15, Vector3(0, 0.4, 0), false)
	kb.candle(g, Vector3(4.8, 0.65, 0.8), 0.2)
	kb.solid(g, Vector3(4.6, 0, 1.0), 0.9, 0.9, 0.8, 0.65)
	kb.chair(g, Vector3(3.5, 0, 1.4), PI * 0.55, 1.1)
	kb.chair(g, Vector3(5.6, 0, 0.4), -PI * 0.4, 1.1)


## Boarded windows, a fallen beam, rubble, webs, and the old figures on the floor.
func _main_ruin(wins: Array) -> void:
	for l in g.find_children("*", "OmniLight3D", true, false):   # the hearth is cold
		wb.crypt_lights.erase(l)
		l.free()
	for i in range(wb.flames.size() - 1, -1, -1):
		if g.is_ancestor_of(wb.flames[i]):
			var f: Node = wb.flames[i]
			wb.flames.remove_at(i)
			f.free()
	for mi in g.find_children("*", "MeshInstance3D", true, false):
		var mt = mi.material_override
		if mt is StandardMaterial3D and mt.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and mt.albedo_color.is_equal_approx(Color("#ff8a3a")):
			mi.material_override = kb._m("#4a4643")
	_spot("hearth", -w / 2.0 + 1.7, 0.0, 1.6, 1.8)
	for i in wins.size():
		var side: int = wins[i][0]
		var n := int((w if side < 2 else d) / 2.0)
		var ry: float = [0.0, PI, PI / 2.0, -PI / 2.0][side]
		var bas := Basis(Vector3.UP, ry)
		var pos := bas * Vector3(-n + 2.0 * (int(wins[i][1]) + 0.5), 0, (d if side < 2 else w) / 2.0)
		var b := _bit("boards%d" % i)
		for k in 5:
			var q := pos + bas * Vector3(0.05 * (k % 2), 1.0 + k * 0.33, -0.36 - 0.02 * (k % 2))
			_b(1.75, 0.27, 0.04, wb.wood, q.x, q.y, q.z, Vector3(0, ry, [0.05, -0.06, 0.08, -0.03, 0.04][k]), true, b)
		var by := pos + bas * Vector3(0, 0, -0.8)
		_spot("boards%d" % i, by.x, by.z, 1.9)
	var rub := _bit("beam")
	_b(0.24, 0.24, 4.6, wb.darkw, 1.2, 1.45, 0.3, Vector3(0.63, 0.75, 0.1), true, rub)
	kb.solid(g, Vector3(0.4, 0, -0.6), 1.6, 1.6, 1.0)
	walls.solids[-1].append("beam")
	_spot("beam", 1.0, 0.4, 1.7, 2.1)
	for i in 18:   # ceiling boards
		_b(_rng.randf_range(0.5, 1.5), 0.04, 0.18, wb.wood if i % 2 else wb.planks, _rng.randf_range(-3.4, 5.0), FLOOR + 0.04 + 0.03 * (i % 3),
			_rng.randf_range(-2.8, 3.2), Vector3(_rng.randf_range(-0.05, 0.05), _rng.randf() * PI, 0), true, rub)
	for i in 30:   # and plaster
		var s := _rng.randf_range(0.05, 0.2)
		_b(s * 1.6, s * 0.5, s, kb._m("#b5aa94"), _rng.randf_range(-5.4, 6.5), FLOOR + 0.03, _rng.randf_range(-3.6, 3.8), Vector3(0.1, _rng.randf() * TAU, 0.1), true, rub)
	for c in [[-3.0, 1.9, 0.75], [-2.4, 1.5, 0.5], [0.8, 0.8, 0.62], [3.4, 2.2, 0.7], [2.9, 1.75, 0.5]]:
		kb._part(g, _patch(c[2]), _brick, Vector3(c[0], c[1], -d / 2.0 + FORK), Vector3.ZERO, false)
	for q in [["stores/crate_broken.glb", 4.6, 3.9, 0.4, 0.8], ["stores/barrel_broken.glb", -6.4, 4.6, 1.0, 0.9], ["stylized-armory/Shelve.001.fbx", 8.3, 0.4, -1.4, 1.9], ["stylized-armory/Bucket.002.fbx", -1.2, 4.0, 0.3, 0.4], ["stores/crate_broken.glb", 6.0, -5.0, 2.2, 0.7]]:
		kb.prop(g, "props/" + q[0], Vector3(q[1], 0.05, q[2]), q[3], q[4])
		kb.solid(g, Vector3(q[1], 0, q[2]), 0.9, 0.9, 0.8, 0.8 if q[4] < 1.0 else 0.0)
	_webs([[-8.3, 2.45, -5.3, 0.75], [-3.6, 2.5, -5.4, 0.2], [3.6, 2.5, -5.4, -0.2], [8.3, 2.4, -5.3, -0.75], [-8.3, 2.2, 5.2, 2.3]])
	_glow(0.0, 2.6, 4.2, 1.5, 15.0, "#cfe0f2")    # daylight that comes in round the player


# ---------------- the cellar ----------------
func _cellar(stage: int) -> void:
	kb.floor_tiles(g, w, d, "Floor_UnevenBrick")
	_walls("UnevenBrick", [[0, 3]], [])
	_spot("out", 0.0, d / 2.0 - 0.7, 1.9, 1.5)
	for x in [-3.6, 3.6]:   # posts that carry the floor above
		var z := -0.4 if stage < 3 else -2.1   # out of the way of the racks
		_b(0.28, top, 0.28, wb.darkw, x, top / 2.0, z)
		kb.solid(g, Vector3(x, 0, z), 0.3, 0.3, top)
	if stage < 3:
		for q in [["stores/barrel.glb", -6.1, -4.0, 0.4, 1.0], ["stores/barrel_broken.glb", -5.2, -4.2, 1.0, 0.9], ["stores/crate_broken.glb", 5.8, 3.4, 0.4, 0.8], ["stores/crate.glb", 6.0, -4.0, 0.2, 0.8]]:
			kb.prop(g, "props/" + q[0], Vector3(q[1], 0.05, q[2]), q[3], q[4])
			kb.solid(g, Vector3(q[1], 0, q[2]), 0.9, 0.9, 0.9, 0.9)
		if stage == 0:
			_webs([[-6.4, 2.3, -4.3, 0.75], [6.4, 2.3, -4.3, -0.75], [0.0, 2.3, -4.5, 0.1], [-3.6, 2.4, -0.2, 0.4], [3.6, 2.4, -0.2, -0.3], [6.4, 2.2, 4.3, -2.3]])
		_glow(0.0, 2.7, 2.4, 1.8, 13.0, "#b9c8dc")
		return
	_rug(0.0, -3.45, 3.8, 2.0, "#3a3f4c")
	for x in [-6.35, 6.35]:
		_rack(1 if x < 0 else 2, signf(x) * (w / 2.0 - FORK), 0.3, PI / 2.0 * -signf(x))
		kb.sconce(g, Vector3(x * 1.036, 1.7, -2.6), PI / 2.0 * -signf(x))
		_glow(x * 0.62, 2.6, -0.7, 2.2, 6.5, "#ffb878")
	kb.prop(g, "props/stylized-armory/Armory.fbx", Vector3(-6.0, 0, -4.0), 0.4, 1.9)
	kb.solid(g, Vector3(-6.0, 0, -4.0), 1.1, 1.0, 1.9)
	_chest("chest_fine", 5.7, -3.8, -0.5, 1.0)
	kb.solid(g, Vector3(5.7, 0, -3.8), 1.2, 0.9, 0.8, 0.85)
	_spot("chest", 5.6, -3.5, 1.45, 1.9)
	kb.prop(g, "props/stylized-armory/Stylized_Anvil_001.fbx", Vector3(-5.2, 0, 3.4), 0.6, 0.8)
	kb.solid(g, Vector3(-5.2, 0, 3.4), 0.9, 0.7, 0.8, 0.8)
	for q in [["stores/barrel.glb", 6.0, 3.9, 0.4, 1.0], ["stores/barrel.glb", 5.0, 4.2, 1.9, 1.0], ["stores/crate.glb", 6.1, 3.05, 0.2, 0.7]]:
		kb.prop(g, "props/" + q[0], Vector3(q[1], 0.05, q[2]), q[3], q[4])
		kb.solid(g, Vector3(q[1], 0, q[2]), 0.9, 0.9, 0.9, 0.9)
	kb.lamp(g, Vector3(0, 2.7, 0.8), "#ffb878", 12.0)
	kb.prop(g, "props/stylized-armory/Ceiling_Lamp_001.fbx", Vector3(0, 2.6, 0.8), 0.0, 0.6)


# ---------------- upstairs ----------------
func _upstairs() -> void:
	kb.floor_tiles(g, w, d, "Floor_WoodDark")
	var wins := [[3, 1], [2, 2], [1, 0]]
	_walls("Plaster", [[0, 3], [2, 0]], wins)
	for q in wins:
		_curtains(q[0], q[1])
	_panelling([[0, 3], [2, 0]])
	_spot("down", w / 2.0 - 0.7, 4.0, 1.9, 1.5)
	_spot("balcony", 0.0, d / 2.0 - 0.7, 1.9, 1.5)
	_rug(1.3, -3.45, 3.6, 1.9, "#6e2626")
	_rug(-3.6, 1.2, 3.0, 2.6, "#3d5a45")
	kb.wall_banner(g, Vector3(1.3, 2.0, -d / 2.0 + 0.4), 0.0, 0.7)
	for x in [-0.4, 3.0]:
		kb.sconce(g, Vector3(x, 1.7, -d / 2.0 + 0.4), 0.0)
	_bed(-5.5, 1.2)
	_chest("chest", -6.2, 3.6, PI / 2.0, 0.78)
	kb.solid(g, Vector3(-6.2, 0, 3.6), 0.8, 1.1, 0.7, 0.7)
	kb.prop(g, "props/stylized-armory/SFCS_Mirror.fbx", Vector3(-6.2, 0, -3.9), 0.7, 1.9)
	kb.solid(g, Vector3(-6.2, 0, -3.9), 0.8, 0.8, 1.9)
	_bookcase(-2.8, 4.42, PI)
	kb.chandelier(g, Vector3(0.4, top - 0.8, 0.4), top)
	_glow(1.3, 2.7, -1.8, 1.7, 6.0)
	# a writing table under the east window
	kb.long_table(g, Vector3(5.9, 0, 0.0), 1.8, 0.0, false)
	kb.chair(g, Vector3(5.0, 0, 0.0), PI / 2.0)
	_b(0.4, 0.02, 0.3, kb._m("#e6dcc0"), 5.8, 0.84, 0.1, Vector3(0, 0.2, 0), false)
	kb.candle(g, Vector3(6.1, 0.83, -0.5), 0.22)


## Panelling round the lower walls, but for the doors, and a rail along the top of it.
func _panelling(doors: Array) -> void:
	for side in 4:
		var n := int((w if side < 2 else d) / 2.0)
		var ry: float = [0.0, PI, PI / 2.0, -PI / 2.0][side]
		var bas := Basis(Vector3.UP, ry)
		for i in n:
			if [side, i] in doors:
				continue
			var pos := bas * Vector3(-n + 2.0 * (i + 0.5), 0.0, (d if side < 2 else w) / 2.0 - 0.34)
			_b(2.0, 0.95, 0.04, wb.planks, pos.x, 0.475, pos.z, Vector3(0, ry, 0), false)
			_b(2.0, 0.07, 0.09, wb.darkw, pos.x, 0.95, pos.z, Vector3(0, ry, 0), false)


## A bookcase against a wall, its shelves facing local +z of ry.
func _bookcase(x: float, z: float, ry: float) -> void:
	var n := Node3D.new()
	n.position = Vector3(x, FLOOR, z)
	n.rotation.y = ry
	g.add_child(n)
	_b(1.4, 1.95, 0.04, wb.wood, 0, 0.98, -0.18, Vector3.ZERO, true, n)
	for s in [-0.7, 0.7]:
		_b(0.06, 2.0, 0.42, wb.darkw, s, 1.0, 0, Vector3.ZERO, true, n)
	for k in 5:
		_b(1.4, 0.05, 0.4, wb.planks, 0, 0.1 + k * 0.47, 0, Vector3.ZERO, true, n)
	_b(1.56, 0.08, 0.48, wb.darkw, 0, 2.03, 0, Vector3.ZERO, true, n)
	var cols := ["#6e2b26", "#33476a", "#4d5b38", "#7a5a2c", "#4a3550"]
	_rng.seed = 5
	for k in 4:
		var at := -0.62
		while at < 0.5:
			var thick := _rng.randf_range(0.04, 0.085)
			var tall := _rng.randf_range(0.24, 0.36)
			if _rng.randf() < 0.78:
				_b(thick, tall, 0.24, kb._m(cols[_rng.randi() % 5]), at + thick / 2.0, 0.125 + k * 0.47 + tall / 2.0, 0.02, Vector3.ZERO, false, n)
				at += thick + 0.004
			else:
				at += 0.12
	kb.solid(g, Vector3(x, 0, z), absf(cos(ry)) * 1.5 + absf(sin(ry)) * 0.5, absf(sin(ry)) * 1.5 + absf(cos(ry)) * 0.5, 2.0)


## A proper bed, its head against the west wall.
func _bed(x: float, z: float) -> void:
	_b(2.2, 0.35, 1.7, wb.darkw, x, 0.3, z)
	_b(2.1, 0.22, 1.6, kb._m("#e6dcc8", "", 0.95), x, 0.56, z)
	_b(1.5, 0.12, 1.72, kb._m("#7c2a26", "", 0.95), x + 0.33, 0.66, z)
	_b(1.52, 0.04, 0.2, kb._m("#b08a3a", "", 0.6), x + 0.33, 0.72, z, Vector3.ZERO, false)
	for s in [-0.4, 0.4]:
		var p: MeshInstance3D = kb._part(g, wb.sph(0.3, 14, 10), kb._m("#f2ebdc", "", 0.95), Vector3(x - 0.78, 0.74, z + s))
		p.scale = Vector3(0.7, 0.35, 1.05)
	_b(0.12, 1.5, 1.8, wb.darkw, x - 1.12, 0.75, z)
	_b(0.12, 0.8, 1.8, wb.darkw, x + 1.12, 0.4, z)
	for s in [-0.9, 0.9]:
		kb._part(g, wb.sph(0.09, 10, 8), kb._m("#b08a3a", "", 0.5), Vector3(x - 1.12, 1.55, z + s))
	kb.solid(g, Vector3(x, 0, z), 2.4, 1.8, 0.8, 0.72)


# ---------------- the figures ----------------
func _stands(stage: int) -> Dictionary:
	var out := {}
	for s in STANDS[room]:
		if int(s[1]) > maxi(stage, 1):
			continue
		var n := Node3D.new()
		n.name = "Stand%d" % s[0]
		n.position = Vector3(s[2], FLOOR, s[3])
		n.rotation.y = s[4]
		g.add_child(n)
		out[int(s[0])] = n
		walls.solids.append([Rect2(g.position.x + float(s[2]) - 0.5, g.position.z + float(s[3]) - 0.5, 1.0, 1.0), 1.9, INF])
		var front := Vector2(s[2], s[3]) + Vector2(sin(s[4]), cos(s[4])) * 0.9
		_spot("figure%d" % s[0], front.x, front.y, 2.35, 1.35)
	return out


## The round step a figure stands on.
func stand_base(n: Node3D) -> void:
	kb._part(n, wb.cyl(0.62, 0.68, 0.16, 28), wb.darkw, Vector3(0, 0.08, 0))
	kb._part(n, wb.cyl(0.655, 0.655, 0.03, 28), kb._m("#c09a4a", "", 0.4), Vector3(0, 0.14, 0), Vector3.ZERO, false)
	kb._part(n, wb.cyl(0.54, 0.54, 0.08, 28), wb.planks, Vector3(0, 0.19, 0))


## The bare wooden figure on its turned post.
func figure(n: Node3D) -> Node3D:
	var f := Node3D.new()
	n.add_child(f)
	var lt: Material = wb.planks
	var dk: Material = wb.wood
	kb._part(f, wb.cyl(0.3, 0.36, 0.1, 16), dk, Vector3(0, 0.05, 0))
	kb._part(f, wb.cyl(0.035, 0.045, 0.95, 10), dk, Vector3(0, 0.55, 0))
	for q in [[0.15, 0.2, 0.2, 0.98], [0.25, 0.15, 0.36, 1.26], [0.09, 0.25, 0.08, 1.48]]:
		kb._part(f, wb.cyl(q[0], q[1], q[2], 20), lt, Vector3(0, q[3], 0)).scale = Vector3(1, 1, 0.68)
	kb._part(f, wb.cyl(0.05, 0.06, 0.12, 10), dk, Vector3(0, 1.56, 0))
	kb._part(f, wb.sph(0.115, 20, 14), lt, Vector3(0, 1.73, 0)).scale = Vector3(0.85, 1.2, 0.95)
	for s in [-1.0, 1.0]:
		kb._part(f, wb.sph(0.07, 12, 8), dk, Vector3(s * 0.27, 1.42, 0))
		kb._part(f, wb.cyl(0.05, 0.04, 0.3, 12), lt, Vector3(s * 0.31, 1.25, 0), Vector3(0, 0, s * 0.16))
		kb._part(f, wb.sph(0.045, 10, 8), dk, Vector3(s * 0.34, 1.08, 0.0))
		kb._part(f, wb.cyl(0.042, 0.03, 0.27, 12), lt, Vector3(s * 0.355, 0.94, 0.05), Vector3(-0.35, 0, s * 0.1))
	return f


## A figure in gear (slot -> item id): carved wood, standing still, its arms at its sides and its weapons hung
## at the hip and on the back (sheathe.gd).
func dressed(n: Node3D, equip: Dictionary) -> Node3D:
	var look: Dictionary = main.look_in(equip, main.p_class)
	look["sheathe"] = true
	look["wood"] = true
	look["_set"] = "unarmed"
	for k in ["skin", "hair"]:
		look[k] = WOOD_SKIN
	for k in ["face_style", "hair_style", "beard_style", "tattoo", "body_tattoo", "ink", "scar"]:
		look.erase(k)
	look["parts"] = look.get("parts", {}).merged({"hair": "", "beard": "", "eyebrows": ""}, true)
	look["colors"] = look.get("colors", {}).merged({"eyes": WOOD_SKIN, "lips": WOOD_SKIN, "sclera": WOOD_SKIN}, true)
	var m: Dictionary = main.models.make_human(look)
	var r: Node3D = m["root"]
	r.position.y = 0.23
	n.add_child(r)
	main.models.sheathe(m, true, true)
	for mi in r.find_children("*", "GeometryInstance3D", true, false):   # six in one room would be drawn twice over
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for ap in r.find_children("*", "AnimationPlayer", true, false):
		for a in (ap as AnimationPlayer).get_animation_list():
			if String(a).ends_with("bow_unarmed_idle_01"):
				ap.play(a)
				ap.seek(0.2, true)
				ap.speed_scale = 0.0
	return r


# ---------------- the weapon racks ----------------
const RACK_GAP := 0.58      # between two weapons
const RACK_FOOT := 0.2      # what stands on it stands this high
const RACK_BAR := 1.45      # and the bar with the pegs is this high
const RACK_LEAN := 0.1


## Where the places of rack n are along the wall: its weapons, then a shield on either side (weapon_racks.gd).
func _rack_places(n: int) -> Array:
	var many: int = main.house.racks.WEAPONS[n]
	var side := RACK_GAP * many / 2.0 + 0.39
	return range(many).map(func(k): return (k - (many - 1) / 2.0) * RACK_GAP) + [-side, side]


## Weapon rack n, its back to the wall at x, z and its face along local +z of ry. What hangs on it goes in racks[n].
func _rack(n: int, x: float, z: float, ry: float) -> void:
	var at := Transform3D(Basis(Vector3.UP, ry), Vector3(x, FLOOR, z))
	var f := Node3D.new()
	f.transform = at
	g.add_child(f)
	var gold: Material = kb._m("#c09a4a", "", 0.4)
	var xs := _rack_places(n)
	var many := xs.size() - 2
	var wide := RACK_GAP * many
	_b(wide + 0.1, 0.14, 0.5, wb.darkw, 0, 0.07, 0.27, Vector3.ZERO, true, f)       # the foot, with a lip that keeps things in
	_b(wide, 0.06, 0.4, wb.planks, 0, 0.17, 0.27, Vector3.ZERO, false, f)
	_b(wide + 0.1, 0.12, 0.05, wb.darkw, 0, 0.2, 0.5, Vector3.ZERO, true, f)
	for k in many:
		_b(RACK_GAP, 1.5, 0.03, wb.planks, xs[k], 0.95, 0.03, Vector3.ZERO, false, f)
	for s in [-wide / 2.0 - 0.03, wide / 2.0 + 0.03]:
		_b(0.12, 1.86, 0.14, wb.darkw, s, 0.93, 0.08, Vector3.ZERO, true, f)
		kb._part(f, wb.sph(0.07, 12, 8), gold, Vector3(s, 1.92, 0.08), Vector3.ZERO, false)
	for y in [0.72, RACK_BAR, 1.74]:
		_b(wide, 0.1, 0.07, wb.darkw, 0, y, 0.07, Vector3.ZERO, true, f)
	for k in many:
		for s in [-0.055, 0.055]:
			kb._part(f, wb.cyl(0.013, 0.016, 0.2, 8), gold, Vector3(xs[k] + s, RACK_BAR, 0.19), Vector3(PI / 2.0 - 0.15, 0, 0), false)
	for s in xs.slice(many):   # a board on the wall for each shield
		_b(0.34, 1.0, 0.05, wb.planks, s, 1.3, 0.03, Vector3.ZERO, true, f)
		for y in [0.84, 1.76]:
			_b(0.4, 0.07, 0.07, wb.darkw, s, y, 0.04, Vector3.ZERO, true, f)
		kb._part(f, wb.cyl(0.02, 0.02, 0.12, 8), gold, Vector3(s, 1.4, 0.1), Vector3(PI / 2.0, 0, 0), false)
	var things := Node3D.new()
	things.name = "Rack%d" % n
	things.transform = at
	things.set_meta("places", xs)
	g.add_child(things)
	racks[n] = things
	var mid := at * Vector3(0, 0, 0.27)
	var long := wide + 1.4
	var side := absf(sin(ry)) > 0.5
	kb.solid(g, Vector3(mid.x, 0, mid.z), 0.54 if side else long, long if side else 0.54, 1.9)
	var front := at * Vector3(0, 0, 1.0)
	_spot("rack%d" % n, front.x, front.z, 2.35, 1.6)


## Hangs things (an item id or "" for each place) on a rack: long weapons stand on its foot and lean on the bar,
## swords and daggers hang by the guard with the point down, and axes, maces and hammers by the head.
func hang(n: Node3D, things: Array) -> void:
	for k in things.size():
		if things[k] == "":
			continue
		var d: Dictionary = main.items.item(things[k])
		var look: Dictionary = d.get("look", {})
		var a: Node3D
		if d.has("dmg"):
			a = wb.assets.weapon_node(str(d["icon"][0]), str(look.get("weapon_model", "")), float(look.get("weapon_length", 0.0)), str(look.get("weapon_texture", "")),
				int(look.get("weapon_axis", -1)), bool(look.get("weapon_flip", false)), bool(d.get("two_hand", false)))
		else:
			a = wb.assets.shield_model_node(str(look.get("shield_model", "")), float(look.get("shield_size", 0.0)), bool(look.get("shield_flip", false)), str(look.get("shield_texture", "")), str(look.get("shield_tint", "")))
		if a == null:
			continue
		if d.has("dmg") and str(look.get("weapon_tint", "")) != "":
			for mi in a.find_children("*", "MeshInstance3D", true, false):
				wb.assets._tint(mi, str(look["weapon_tint"]))
		n.add_child(a)
		var x: float = n.get_meta("places")[k]
		if not d.has("dmg"):   # its face is +Y and its top -X
			a.basis = Basis(Vector3.DOWN, Vector3.BACK, Vector3.LEFT) * float(wb.assets.cfg.get("characters", {}).get("shield_scale", 0.85))
			var sb := _bounds(a)
			a.position = Vector3(x - sb.get_center().x, 1.32 - sb.get_center().y, 0.09 - sb.position.z)
		elif str(d["icon"][0]) == "bow" and _bounds(a).size.y < 1.0:   # a crossbow, too short to stand
			a.position = Vector3(x, 1.3 - _bounds(a).get_center().y, 0.2)
		elif bool(d.get("two_hand", false)) or str(d["icon"][0]) in ["staff", "bow", "spear"]:
			var wide := _bounds(a).size.x
			a.basis = Basis(Vector3.RIGHT, -RACK_LEAN) * Basis(Vector3.UP, acos(clampf(0.56 / wide, 0.6, 1.0)))   # a broad head turns a little aside
			a.position = Vector3(x, RACK_FOOT - _bounds(a).position.y, 0.37)
		elif str(d["icon"][0]) in ["sword", "dagger"]:
			a.basis = Basis(Vector3.BACK, PI)
			a.position = Vector3(x, RACK_BAR + 0.09, 0.2)
		else:
			a.position = Vector3(x, RACK_BAR + 0.24 - _bounds(a).end.y, 0.2)
		main.enchants.glow(a, things[k])


## The box round a weapon in its parent's frame.
func _bounds(a: Node3D) -> AABB:
	var out := AABB()
	for mi in a.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = a.transform * mi.transform * mi.mesh.get_aabb()
		out = b if out.size == Vector3.ZERO else out.merge(b)
	return out


# ---------------- trophies ----------------
func _trophies() -> void:
	for t in TROPHIES:
		if not main.house.slain(t[0]):
			continue
		var at: Vector3 = t[2]
		var file := "res://assets/weapons/bosses/%s.glb" % t[1]
		if ResourceLoader.exists(file):
			_hang(file, at, t[3], t[4])
		else:
			var n := Node3D.new()
			n.position = at
			n.rotation = t[3]
			g.add_child(n)
			_shape(n, t[1])
		# what hangs above and stands below share their words
		var by := Vector2(clampf(at.x, -7.4, 7.6), clampf(at.z, -2.2, 4.6))
		var same: Array = spots.filter(func(s): return s["p"].is_equal_approx(by))
		if same.is_empty():
			_spot("trophy_" + str(t[0]), by.x, by.y, minf(at.y, 2.6) - 0.35, 0.95)
		else:
			same[0]["id"] += "+" + str(t[0])


func _hang(file: String, at: Vector3, rot: Vector3, length: float) -> void:
	var r: Dictionary = wb.assets.static_mesh(file)
	if r.is_empty():
		return
	var bb: AABB = r["aabb"]
	var hold := Node3D.new()
	hold.position = at
	hold.rotation = rot
	g.add_child(hold)
	var mi := MeshInstance3D.new()
	mi.mesh = r["mesh"]
	var k := length / maxf(bb.size.x, maxf(bb.size.y, bb.size.z))
	mi.scale = Vector3.ONE * k
	mi.position = -bb.get_center() * k
	hold.add_child(mi)


## The trophies that no weapon model exists for.
func _shape(n: Node3D, nm: String) -> void:
	var iron: Material = kb._m("#3a3734", "", 0.45)
	var gold: Material = kb._m("#b8903c", "", 0.35)
	var ember: Material = kb._m("#a02c10", "#ff5a1a", 0.5)
	kb._part(n, wb.cyl(0.24, 0.27, 0.05, 24), wb.darkw, Vector3(0, 0.025, 0))
	match nm:
		"shackles":
			for s in [-1.0, 1.0]:
				var ring := TorusMesh.new()
				ring.inner_radius = 0.085
				ring.outer_radius = 0.12
				kb._part(n, ring, iron, Vector3(s * 0.17, 0.1, 0.02), Vector3(0.35, 0, s * 0.2)).scale = Vector3(1, 1.8, 1)
			for k in 5:
				var link := TorusMesh.new()
				link.inner_radius = 0.018
				link.outer_radius = 0.034
				kb._part(n, link, iron, Vector3((k - 2) * 0.045, 0.085, 0.09 - 0.012 * absf(k - 2)), Vector3(PI / 2.0 * (k % 2), 0, 0))
		"fang":
			kb._part(n, _tooth("fang", 0.5, 0.075, 0.9, 0.0), kb._m("#d8cfae", "", 0.3), Vector3(0.0, 0.05, 0))
			kb._part(n, wb.cyl(0.085, 0.1, 0.07, 16), gold, Vector3(0, 0.08, 0))
		"horn":
			kb._part(n, _tooth("horn", 0.85, 0.12, 1.5, 0.12), kb._m("#241c1c", "", 0.4), Vector3(-0.12, 0.05, 0))
			kb._part(n, wb.cyl(0.13, 0.15, 0.08, 18), gold, Vector3(-0.12, 0.09, 0))
		"ember_crown", "pale_crown":
			var pale := nm == "pale_crown"
			var metal: Material = kb._m("#c8ccd4", "", 0.3) if pale else kb._m("#6b4a2a", "", 0.5)
			var cushion: MeshInstance3D = kb._part(n, wb.sph(0.2, 18, 12), kb._m("#4a2036", "", 0.95), Vector3(0, 0.09, 0))
			cushion.scale = Vector3(1.05, 0.4, 1.05)
			kb._part(n, _band(), metal, Vector3(0, 0.15, 0))
			for k in 8:
				var a := k * TAU / 8.0
				var tall: float = (0.2 if k % 2 == 0 else 0.12) if pale else [0.16, 0.1, 0.19, 0.08, 0.14, 0.11, 0.2, 0.09][k]
				kb._part(n, wb.cyl(0.004, 0.026, tall, 6), metal, Vector3(cos(a) * 0.145, 0.2 + tall / 2.0, sin(a) * 0.145), Vector3(sin(a) * 0.12, 0, -cos(a) * 0.12))
				if k % 2 == 0:
					kb._part(n, wb.sph(0.022, 10, 8), kb._m("#8fb7e0", "#4a80c0", 0.2) if pale else ember, Vector3(cos(a) * 0.158, 0.18, sin(a) * 0.158))
		"cold_heart":
			var rock: Material = kb._m("#2b2725", "", 0.8)
			_rng.seed = 11
			for k in 9:
				var v := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.7, 1), _rng.randf_range(-1, 1)).normalized() * 0.085
				_b(0.17, 0.16, 0.15, rock, v.x, 0.21 + v.y, v.z, Vector3(_rng.randf() * 3, _rng.randf() * 3, _rng.randf() * 3), true, n)
			kb._part(n, wb.sph(0.128, 14, 10), kb._m("#5a1c10", "#6a1c08", 0.6), Vector3(0, 0.21, 0), Vector3.ZERO, false)


## A crown's band: a short open ring.
func _band() -> Mesh:
	if not _shapes.has("band"):
		var t := TorusMesh.new()
		t.inner_radius = 0.135
		t.outer_radius = 0.16
		_shapes["band"] = t
	return _shapes["band"]


## A curved, tapering tooth or horn that starts upright and bends by bend radians. ridges: how deep the
## rings round it are.
func _tooth(nm: String, length: float, r0: float, bend: float, ridges: float) -> Mesh:
	if _shapes.has(nm):
		return _shapes[nm]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 30
	var seg := 16
	var rings: Array = []
	var c := Vector3.ZERO
	for i in rows + 1:
		var k := float(i) / rows
		var dir := Vector3(sin(bend * k), cos(bend * k), 0)
		if i > 0:
			c += dir * length / rows
		var side := dir.cross(Vector3.BACK)
		var r := r0 * pow(1.0 - k, 0.8) * (1.0 + ridges * absf(sin(k * 26.0))) + 0.002
		var ring: Array = []
		for s in seg:
			var a := s * TAU / seg
			ring.append(c + (side * cos(a) + Vector3.BACK * sin(a)) * r)
		rings.append(ring)
	for i in rows:
		for s in seg:
			var q := (s + 1) % seg
			for v in [rings[i][s], rings[i + 1][s], rings[i][q], rings[i][q], rings[i + 1][s], rings[i + 1][q]]:
				st.add_vertex(v)
	st.index()
	st.generate_normals()
	var m := st.commit()
	_shapes[nm] = m
	return m


# ---------------- wear and tear ----------------
## A ragged-edged hole in the plaster, facing +z.
func _patch(r: float) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.BACK)
	var pts: Array = []
	for i in 34:
		var a := -i * TAU / 34.0
		pts.append(Vector3(cos(a) * 1.25, sin(a) * 0.8, 0) * r * (1.0 + 0.18 * sin(a * 3.0 + r * 9.0) + _rng.randf_range(-0.1, 0.1)))
	for i in 34:
		for v in [Vector3.ZERO, pts[i], pts[(i + 1) % 34]]:
			st.add_vertex(v)
	return st.commit()


func _webs(list: Array) -> void:
	if _web_mat == null:
		_web_mat = StandardMaterial3D.new()
		_web_mat.albedo_texture = wb.crypt_build.props._web_texture()
		_web_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_web_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_web_mat.albedo_color = Color(0.85, 0.87, 0.9, 0.7)
	var q := QuadMesh.new()
	q.size = Vector2(1.5, 1.5)
	for c in list:
		kb._part(g, q, _web_mat, Vector3(c[0], c[1], c[2]), Vector3(0, c[3], 0), false)
