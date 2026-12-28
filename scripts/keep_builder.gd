extends RefCounted
## Fort Aldmere's walk-in buildings: the keep's great hall built from the village kit's stone
## pieces, and the floors, ceilings, lamps and furniture inside the barracks, chapel and smithy.
## world_builder.gd calls keep_hall() for the keep and furnish() at the end of _kit_building().
## Furniture also blocks movement: every piece registers a box with world_data.add_solid().
## Layouts are written in each building's own frame: x across, z depth, the door at +z.

const StoneBlocks = preload("res://scripts/stone_blocks.gd")
const PaintedFlame = preload("res://scripts/painted_flame.gd")
const KIT := "res://assets/buildings/village/"

var wb       # world_builder.gd
var wd       # world_data.gd
var C := 2.0
var top_y := {}    # building kind -> ceiling height above its floor (for the camera)
var lining: Material = null   # dressed stone for the inside of the keep's walls


func setup(builder) -> void:
	wb = builder
	wd = builder.wd
	C = wd.C
	if wb.assets != null:
		lining = wb.assets.surface_mat("keep_wall", Color("#a08b6e"))
	if lining == null:
		lining = wb.stone_d


# ---------------- small helpers ----------------
func _m(col: String, em: String = "", rough: float = 0.9) -> Material:
	return wb.mat(col, em, rough)


func _part(g: Node3D, mesh: Mesh, m: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO, shadow: bool = true) -> MeshInstance3D:
	return wb.part(g, mesh, m, pos, rot, Vector3.ONE, shadow)


## A prop model from assets/, its base at pos (local to g) and sized to h metres tall.
func prop(g: Node3D, file: String, pos: Vector3, ry: float = 0.0, h: float = 0.0) -> Node3D:
	if wb.assets == null:
		return null
	var path := "res://assets/" + file
	if not ResourceLoader.exists(path) and not FileAccess.file_exists(path):
		return null
	var r: Dictionary = wb.assets.static_mesh(path)
	if r.is_empty() or r.get("mesh", null) == null:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = r["mesh"]
	var bb: AABB = r.get("aabb", mi.mesh.get_aabb())
	var k := 1.0 if h <= 0.0 else h / maxf(bb.size.y, 0.001)
	if h > 0.0:
		k = minf(k, 2.5 * h / maxf(maxf(bb.size.x, bb.size.z), 0.001))
	mi.scale = Vector3(k, k, k)
	mi.rotation.y = ry
	var c := Vector3(bb.get_center().x, 0, bb.get_center().z) * k
	mi.position = pos - Vector3(0, bb.position.y * k, 0) - Basis(Vector3.UP, ry) * c
	g.add_child(mi)
	return mi


func kit(g: Node3D, nm: String, pos: Vector3, ry: float = 0.0, scl: Vector3 = Vector3.ONE) -> void:
	wb._kit_put(g, nm, pos, ry, scl)


## A box (local centre c, size sx by sz) that the player and NPCs walk round; hgt stops the camera.
## stand: how high above c the feet rest for the player who jumps onto it (a table top, a barrel),
## or 0 for a piece nobody gets over.
func solid(g: Node3D, c: Vector3, sx: float, sz: float, hgt: float = 1.2, stand: float = 0.0) -> void:
	var bas := Basis(Vector3.UP, g.rotation.y)
	var wc := g.position + bas * c
	var ext := (bas * Vector3(sx, 0, sz)).abs()
	wd.add_solid(Rect2(wc.x - ext.x / 2.0, wc.z - ext.z / 2.0, ext.x, ext.z), hgt,
		wc.y + stand if stand > 0.0 else INF)


## A warm lamp light that burns day and night (main.gd flickers it with the crypt lights).
func lamp(g: Node3D, pos: Vector3, col: String = "#ffb466", rng: float = 9.0) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(col)
	l.omni_range = rng
	l.omni_attenuation = 1.1
	l.light_energy = 2.0
	l.position = pos
	g.add_child(l)
	wb.crypt_lights.append(l)


func flame(g: Node3D, pos: Vector3, s: float = 1.0) -> void:
	PaintedFlame.make(wb, g, pos, s)


func candle(g: Node3D, pos: Vector3, h: float = 0.25) -> void:
	_part(g, wb.cyl(0.035, 0.04, h, 8), _m("#efe6cf"), pos + Vector3(0, h / 2.0, 0), Vector3.ZERO, false)
	flame(g, pos + Vector3(0, h + 0.06, 0), 0.35)


## Plank floor (or stone) in 2 m kit tiles across the whole inside.
func floor_tiles(g: Node3D, lw: float, ld: float, piece: String, y: float = 0.06) -> void:
	var m = wb._kit_mesh(piece)
	var nx := int(round(lw / C))
	var nz := int(round(ld / C))
	if m == null:
		_part(g, wb.box(lw - 0.3, 0.06, ld - 0.3), wb.planks, Vector3(0, y - 0.03, 0), Vector3.ZERO, false)
		return
	var xfs: Array = []
	for iz in nz:
		for ix in nx:
			var lp := Vector3(-lw / 2.0 + C * (ix + 0.5), y, -ld / 2.0 + C * (iz + 0.5))
			xfs.append(g.transform * Transform3D(Basis(), lp))
	wb._mm(m, null, xfs, false)


## A plank ceiling with dark cross beams, just under the top of the walls.
func ceiling(g: Node3D, lw: float, ld: float, y: float) -> void:
	var cm := _m("#5a4230")
	_part(g, wb.box(lw - 0.4, 0.12, ld - 0.4), cm, Vector3(0, y + 0.06, 0), Vector3.ZERO, false)
	var n := int(ld / 2.4)
	for i in n:
		var z := -ld / 2.0 + (i + 0.5) * ld / float(n)
		_part(g, wb.box(lw - 0.5, 0.3, 0.28), wb.darkw, Vector3(0, y - 0.15, z), Vector3.ZERO, false)


## Dressed stone over the inside face of one 2 m wall piece (pos and ry as the kit piece), with
## an opening left for a thin window.
func line_piece(g: Node3D, pos: Vector3, ry: float, h: float, win: bool) -> void:
	var b := Basis(Vector3.UP, ry)
	var d := -0.335
	if not win:
		_part(g, wb.box(2.0, h, 0.04), lining, pos + b * Vector3(0, h / 2.0, d), Vector3(0, ry, 0), false)
		return
	for sx in [-1.0, 1.0]:
		_part(g, wb.box(0.7, h, 0.04), lining, pos + b * Vector3(sx * 0.65, h / 2.0, d), Vector3(0, ry, 0), false)
	_part(g, wb.box(0.6, 0.95, 0.04), lining, pos + b * Vector3(0, 0.475, d), Vector3(0, ry, 0), false)
	_part(g, wb.box(0.6, h - 2.55, 0.04), lining, pos + b * Vector3(0, 2.55 + (h - 2.55) / 2.0, d), Vector3(0, ry, 0), false)


## Plank panelling round the lower walls of a room, with a gap at the door.
func wainscot(g: Node3D, lw: float, ld: float, door_x: float, h: float = 0.95) -> void:
	var m: Material = wb.planks
	var d := 0.34
	var hx := lw / 2.0 - d
	var hz := ld / 2.0 - d
	_part(g, wb.box(lw - 2.0 * d, h, 0.04), m, Vector3(0, h / 2.0, -hz), Vector3.ZERO, false)
	for sx in [-1.0, 1.0]:
		_part(g, wb.box(0.04, h, ld - 2.0 * d), m, Vector3(sx * hx, h / 2.0, 0), Vector3.ZERO, false)
	var l0 := door_x - 0.7 - (-hx)
	var l1 := hx - (door_x + 0.7)
	_part(g, wb.box(l0, h, 0.04), m, Vector3(-hx + l0 / 2.0, h / 2.0, hz), Vector3.ZERO, false)
	_part(g, wb.box(l1, h, 0.04), m, Vector3(hx - l1 / 2.0, h / 2.0, hz), Vector3.ZERO, false)
	_part(g, wb.box(lw - 2.0 * d, 0.07, 0.07), wb.darkw, Vector3(0, h, -hz + 0.03), Vector3.ZERO, false)


# ---------------- furniture made here ----------------
func long_table(g: Node3D, c: Vector3, length: float, ry: float = 0.0, benches: bool = true) -> void:
	var n := Node3D.new()
	n.position = c
	n.rotation.y = ry
	g.add_child(n)
	_part(n, wb.box(1.0, 0.09, length), wb.planks, Vector3(0, 0.78, 0))
	for sz in [-1.0, 1.0]:
		for sx in [-1.0, 1.0]:
			_part(n, wb.box(0.1, 0.74, 0.1), wb.darkw, Vector3(sx * 0.38, 0.37, sz * (length / 2.0 - 0.25)))
	_part(n, wb.box(0.08, 0.08, length - 0.6), wb.darkw, Vector3(0, 0.2, 0))
	if benches:
		for sx in [-1.0, 1.0]:
			_part(n, wb.box(0.36, 0.07, length - 0.3), wb.planks, Vector3(sx * 0.85, 0.45, 0))
			for sz in [-1.0, 1.0]:
				_part(n, wb.box(0.3, 0.42, 0.08), wb.darkw, Vector3(sx * 0.85, 0.21, sz * (length / 2.0 - 0.4)))
	var turn := Basis(Vector3.UP, ry)
	var size := (turn * Vector3(1.1, 0, length)).abs()
	solid(g, c, size.x, size.z, 1.0, 0.83)
	if benches:
		size = (turn * Vector3(0.36, 0, length - 0.3)).abs()
		for sx in [-1.0, 1.0]:
			solid(g, c + turn * Vector3(sx * 0.85, 0, 0), size.x, size.z, 1.0, 0.49)


## Plates, cups, bread and bottles spread along a table top at height y.
func table_food(g: Node3D, c: Vector3, length: float, ry: float, seed: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed
	var bas := Basis(Vector3.UP, ry)
	var plate := _m("#cfc6b4", "", 0.5)
	var bread := _m("#b5803e")
	var cup := _m("#8a8f95", "", 0.4)
	var apple := _m("#a8322a", "", 0.6)
	var i := -length / 2.0 + 0.5
	while i < length / 2.0 - 0.3:
		for sx in [-1.0, 1.0]:
			var p: Vector3 = c + bas * Vector3(sx * 0.3, 0.83, i + r.randf_range(-0.1, 0.1))
			_part(g, wb.cyl(0.15, 0.15, 0.02, 12), plate, p, Vector3.ZERO, false)
			if r.randf() < 0.5:
				_part(g, wb.sph(0.08, 8, 6), bread, p + Vector3(0, 0.05, 0), Vector3.ZERO, false)
			_part(g, wb.cyl(0.04, 0.035, 0.11, 8), cup, p + bas * Vector3(sx * -0.18, 0.05, 0.12), Vector3.ZERO, false)
		var pk := r.randi() % 4
		var mid: Vector3 = c + bas * Vector3(0, 0.83, i + 0.35)
		if pk == 0:
			prop(g, "props/stylized-armory/Bottle.00%d.fbx" % [1 + r.randi() % 2], mid, r.randf() * TAU, 0.3)
		elif pk == 1:
			prop(g, "props/stylized-armory/Vase.005.fbx", mid, r.randf() * TAU, 0.26)
		elif pk == 2:
			# a bowl of apples (the pumpkin prop is a carved lantern, wrong for a feast table)
			_part(g, wb.cyl(0.13, 0.08, 0.07, 12), bread, mid + Vector3(0, 0.035, 0), Vector3.ZERO, false)
			for ai in 4:
				var ang := ai * TAU / 4.0 + r.randf()
				_part(g, wb.sph(0.045, 8, 6), apple, mid + Vector3(cos(ang) * 0.06, 0.09 + (0.04 if ai == 3 else 0.0), sin(ang) * 0.06) * (Vector3(0, 1, 0) if ai == 3 else Vector3.ONE), Vector3.ZERO, false)
		else:
			candle(g, mid, 0.22)
		i += 1.1


func bunk(g: Node3D, c: Vector3, ry: float, blanket: String) -> void:
	var n := Node3D.new()
	n.position = c
	n.rotation.y = ry
	g.add_child(n)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_part(n, wb.box(0.09, 1.95, 0.09), wb.darkw, Vector3(sx * 0.45, 0.975, sz * 0.98))
	var bl := _m(blanket)
	for y in [0.35, 1.38]:
		_part(n, wb.box(0.95, 0.07, 2.0), wb.wood, Vector3(0, y, 0))
		_part(n, wb.box(0.82, 0.13, 1.86), _m("#b9a985"), Vector3(0, y + 0.1, 0))
		_part(n, wb.box(0.86, 0.05, 1.15), bl, Vector3(0, y + 0.19, 0.35), Vector3(0.0, 0.0, 0.02))
		_part(n, wb.box(0.5, 0.1, 0.3), _m("#ddd5c2"), Vector3(0, y + 0.2, -0.72))
	_part(n, wb.box(0.06, 1.0, 0.06), wb.darkw, Vector3(0.45, 1.0, 0.0), Vector3(0.9, 0, 0))
	solid(g, c, absf(cos(ry)) * 1.0 + absf(sin(ry)) * 2.1, absf(sin(ry)) * 1.0 + absf(cos(ry)) * 2.1, 2.0)


## A high-backed wooden chair facing local +z of ry (s > 1 for the commander's seat).
func chair(g: Node3D, p: Vector3, ry: float, s: float = 1.0) -> void:
	var n := Node3D.new()
	n.position = p
	n.rotation.y = ry
	g.add_child(n)
	_part(n, wb.box(0.5 * s, 0.07, 0.48), wb.wood, Vector3(0, 0.47, 0))
	_part(n, wb.box(0.5 * s, 0.75 * s, 0.06), wb.wood, Vector3(0, 0.5 + 0.375 * s, -0.22))
	for sx in [-1.0, 1.0]:
		_part(n, wb.box(0.06, 0.5 + 0.8 * s, 0.06), wb.darkw, Vector3(sx * 0.23 * s, (0.5 + 0.8 * s) / 2.0, -0.22))
		_part(n, wb.box(0.06, 0.47, 0.06), wb.darkw, Vector3(sx * 0.23 * s, 0.235, 0.2))
	if s > 1.1:
		_part(n, wb.box(0.36 * s, 0.4 * s, 0.03), _m("#7c2222", "", 0.95), Vector3(0, 0.5 + 0.5 * s, -0.18))


func stool(g: Node3D, p: Vector3) -> void:
	_part(g, wb.cyl(0.2, 0.2, 0.06, 10), wb.planks, p + Vector3(0, 0.46, 0))
	for k in 3:
		var a := k * TAU / 3.0
		_part(g, wb.box(0.05, 0.44, 0.05), wb.darkw, p + Vector3(cos(a) * 0.13, 0.22, sin(a) * 0.13))


## A pew: a bench with a back, facing -z (toward the altar).
func pew(g: Node3D, c: Vector3, length: float) -> void:
	_part(g, wb.box(length, 0.07, 0.42), wb.wood, c + Vector3(0, 0.46, 0))
	_part(g, wb.box(length, 0.55, 0.06), wb.wood, c + Vector3(0, 0.78, 0.2))
	for sx in [-1.0, 1.0]:
		_part(g, wb.box(0.07, 0.95, 0.45), wb.darkw, c + Vector3(sx * (length / 2.0 - 0.05), 0.47, 0.02))
	solid(g, c, length, 0.6, 1.0, 1.06)


func hearth(g: Node3D, c: Vector3, ry: float, top: float) -> void:
	# A stone fireplace set against a wall, its opening facing local +z of ry.
	var n := Node3D.new()
	n.position = c
	n.rotation.y = ry
	g.add_child(n)
	var st: Material = wb.stone_d
	_part(n, wb.box(3.2, 0.25, 1.3), st, Vector3(0, 0.12, 0.1))
	for sx in [-1.0, 1.0]:
		_part(n, wb.box(0.55, 2.2, 1.0), st, Vector3(sx * 1.25, 1.1, 0))
	_part(n, wb.box(3.4, 0.45, 1.15), st, Vector3(0, 2.4, 0.02))
	_part(n, wb.box(3.6, 0.12, 1.3), wb.darkw, Vector3(0, 2.68, 0.05))
	_part(n, wb.box(2.4, top - 2.6, 0.9), st, Vector3(0, 2.6 + (top - 2.6) / 2.0, -0.1))
	_part(n, wb.box(2.0, 1.9, 0.2), _m("#1a1410"), Vector3(0, 1.15, -0.38), Vector3.ZERO, false)
	for k in 3:
		_part(n, wb.cyl(0.11, 0.11, 1.3, 8), wb.wood, Vector3(-0.05 + k * 0.05, 0.36 + k * 0.06, -0.05 + (k - 1) * 0.18), Vector3(0, 0.2 * k, PI / 2.0))
	flame(n, Vector3(-0.3, 0.55, 0.0), 2.2)
	flame(n, Vector3(0.25, 0.5, 0.05), 1.8)
	flame(n, Vector3(0.0, 0.62, -0.1), 2.6)
	var em := StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.albedo_color = Color("#ff8a3a")
	_part(n, wb.box(1.4, 0.08, 0.7), em, Vector3(0, 0.3, 0), Vector3.ZERO, false)
	lamp(n, Vector3(0, 1.0, 1.3), "#ff9a4a", 11.0)
	prop(n, "props/stylized-armory/WoodenLog.001.fbx", Vector3(1.95, 0.0, 0.6), 0.2, 0.35)
	prop(n, "props/stylized-armory/Bucket.001.fbx", Vector3(-1.95, 0.0, 0.6), 0.0, 0.4)
	solid(g, c + Basis(Vector3.UP, ry) * Vector3(0, 0, 0.1), absf(cos(ry)) * 3.4 + absf(sin(ry)) * 1.4, absf(sin(ry)) * 3.4 + absf(cos(ry)) * 1.4, top)


func chandelier(g: Node3D, p: Vector3, top: float) -> void:
	_part(g, wb.cyl(0.02, 0.02, top - p.y, 4), _m("#3a3530", "", 0.5), Vector3(p.x, (top + p.y) / 2.0, p.z), Vector3.ZERO, false)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.75
	ring.outer_radius = 0.85
	_part(g, ring, wb.darkw, p, Vector3.ZERO, false)
	for k in 6:
		var a := k * TAU / 6.0
		candle(g, p + Vector3(cos(a) * 0.8, 0.04, sin(a) * 0.8), 0.18)
	lamp(g, p + Vector3(0, -0.4, 0), "#ffc27a", 12.0)


func wall_banner(g: Node3D, p: Vector3, ry: float, s: float = 1.0) -> void:
	var q := QuadMesh.new()
	q.size = Vector2(1.2 * s, 2.4 * s)
	_part(g, q, wb.banner_mat, p, Vector3(0, ry, 0), false)
	_part(g, wb.box(1.5 * s, 0.07, 0.07), wb.darkw, p + Basis(Vector3.UP, ry) * Vector3(0, 1.2 * s + 0.03, 0.04), Vector3(0, ry, 0), false)


func sconce(g: Node3D, p: Vector3, ry: float) -> void:
	# An iron bracket with a burning torch on a wall; no light of its own (lamps carry the light).
	var b := Basis(Vector3.UP, ry)
	_part(g, wb.box(0.12, 0.12, 0.3), _m("#2e2a26", "", 0.5), p + b * Vector3(0, 0, 0.15), Vector3(0, ry, 0), false)
	_part(g, wb.box(0.09, 0.5, 0.09), wb.darkw, p + b * Vector3(0, 0.2, 0.3), Vector3(0, ry, 0), false)
	flame(g, p + b * Vector3(0, 0.55, 0.3), 0.8)


# ---------------- the keep ----------------
## The keep: three storeys of rough stone with an arched entrance, a flat roof behind crenels and a
## round stair tower outside its north-east corner. Inside, the great hall rises to the roof between
## two rows of lower rooms: kitchen and pantry to the west, war room and captain's study to the east.
const SIDE_W := 7.0          # how wide the side rooms are
const SIDE_CEIL := 6.0       # and how high; the "rooms" of the keep in thornwatch_woods.json say the same
const PANTRY_Z := -3.0       # the wall between kitchen and pantry
const STUDY_Z := -2.0        # the wall between war room and study
const HALL_DOOR_Z := 6.0     # the doors from the hall to the kitchen and the war room


func keep_hall(b: Dictionary) -> void:
	var lw := float(b["w"]) * C
	var ld := float(b["h"]) * C
	var cx := float(b["x"]) * C + lw / 2.0
	var cz := float(b["y"]) * C + ld / 2.0
	var gy: float = wb._bmin(b) + 0.02
	var g := Node3D.new()
	g.position = Vector3(cx, gy, cz)
	wb.root.add_child(g)
	var wall_h := 3.12
	var rows := 3
	var top := rows * wall_h
	top_y["keep"] = top
	_part(g, wb.box(lw + 0.6, 1.0, ld + 0.6), wb.stone_d, Vector3(0, -0.45, 0))
	var nw := int(round(lw / C))
	var nh := int(round(ld / C))
	var door_i := int(nw / 2.0)
	var blocks := StoneBlocks.new(17)
	var holes: Array = [[], [], [], []]
	var have_kit: bool = wb._kit_mesh("Wall_UnevenBrick_Straight") != null
	if not have_kit:
		_part(g, wb.box(lw - 0.2, top, 0.4), wb.stone, Vector3(0, top / 2.0, -ld / 2.0))
	for row in rows:
		var y := row * wall_h
		for side in 4:
			var n := nw if side < 2 else nh
			for i in n:
				var t := -float(n) * C / 2.0 + C * (float(i) + 0.5)
				var pos: Vector3
				var ry := 0.0
				if side == 0:
					pos = Vector3(t, y, ld / 2.0)
				elif side == 1:
					pos = Vector3(-t, y, -ld / 2.0)
					ry = PI
				elif side == 2:
					pos = Vector3(lw / 2.0, y, -t)
					ry = PI / 2.0
				else:
					pos = Vector3(-lw / 2.0, y, t)
					ry = -PI / 2.0
				if side == 0 and row == 0 and i == door_i:
					continue
				var nm := "Wall_UnevenBrick_Straight"
				var win := row > 0 and i % 3 == 1
				if row == 1 and side < 2 and i == door_i:
					win = false      # the porch roof is before the front one, a banner before the back one
				elif side == 1 and i == 1:
					win = false      # the stair tower stands there
				if win:
					nm = "Wall_UnevenBrick_Window_Thin_Round"
				kit(g, nm, pos, ry)
				line_piece(g, pos, ry, wall_h if row < rows - 1 else wall_h - 0.2, win)
				if win:
					kit(g, "Window_Thin_Round1", pos, ry)
					holes[side].append(StoneBlocks.hole("thin", t, y))
	holes[0].append({"x": 0.0, "foot": -0.1, "spring": 1.95, "hw": 0.85, "ring": 0.36, "door": true})
	blocks.storeys(Transform3D.IDENTITY, lw, ld, 0, rows, holes, true, 0.62, 1.25)
	for side in 4:      # the parapet the crenels stand on
		blocks.ledge(StoneBlocks.side_of(lw, ld, side), (lw if side < 2 else ld) / 2.0 + 0.36, top, top + 0.46, 0.36, [], 1.6)
	# The entrance: a 2 m gap with stone jambs, a lintel, an arch and two open oak doors.
	var dz := ld / 2.0
	for sx in [-1.0, 1.0]:
		_part(g, wb.box(0.5, wall_h + 0.1, 0.5), wb.stone_d, Vector3(sx * 1.1, wall_h / 2.0, dz - 0.2))
	_part(g, wb.box(2.8, 0.55, 0.5), wb.stone_d, Vector3(0, wall_h - 0.05, dz - 0.2))
	kit(g, "Wall_Arch", Vector3(0, 0, dz), 0.0, Vector3(0.9, 0.95, 1.0))
	kit(g, "Door_2_Round", Vector3(-0.92, 0, dz - 0.25), 1.35)
	kit(g, "Door_2_Round", Vector3(0.92, 0, dz - 0.25), PI - 1.35)
	_part(g, wb.box(2.0, 0.08, 1.2), wb.stone_d, Vector3(0, 0.04, dz + 0.4))
	# A stone porch over the entrance: two piers, a lintel and a little tiled roof.
	for sx in [-1.0, 1.0]:
		_part(g, wb.box(0.5, 3.7, 0.5), wb.stone_d, Vector3(sx * 1.9, 1.9, dz + 2.0))
		blocks.cube(Transform3D(Basis(), Vector3(sx * 1.9, 0.15, dz + 2.0)), Vector3(0.84, 0.42, 0.84))
		for i in 6:
			var wide := 0.64 if i % 2 == 0 else 0.58
			blocks.cube(Transform3D(Basis(), Vector3(sx * 1.9, 0.62 + i * 0.52, dz + 2.0)), Vector3(wide, 0.5, wide), "wall")
		blocks.cube(Transform3D(Basis(), Vector3(sx * 1.9, 3.63, dz + 2.0)), Vector3(0.8, 0.3, 0.8))
	_part(g, wb.box(4.6, 0.4, 2.6), wb.stone_d, Vector3(0, 4.0, dz + 1.1))
	var beam := Transform3D(Basis(), Vector3(0, 0, dz + 1.1))
	blocks.ledge(beam * StoneBlocks.side_of(4.6, 2.6, 0), 2.45, 3.78, 4.22, 0.16, [], 0.95)
	for side in [2, 3]:
		blocks.ledge(beam * StoneBlocks.side_of(4.6, 2.6, side), 1.3, 3.78, 4.22, 0.16, [], 0.9)
	# Its back slope ends inside the wall: any deeper and the tiles come through into the great hall.
	kit(g, "Roof_RoundTiles_4x4", Vector3(0, 4.2, dz + 1.59), PI / 2.0, Vector3(0.575, 0.55, 1.2))
	_part(g, wb.box(4.0, 0.12, 2.6), wb.stone_d, Vector3(0, 0.06, dz + 1.3))
	for sx in [-1.0, 1.0]:
		solid(g, Vector3(sx * 1.9, 0, dz + 2.0), 0.6, 0.6, 4.0)
	# Flat lead roof behind crenels.
	_part(g, wb.box(lw + 0.5, 0.45, ld + 0.5), wb.stone_d, Vector3(0, top + 0.22, 0))
	var ncx := int(lw / 1.6)
	for i in ncx:
		for sz in [-1.0, 1.0]:
			blocks.cube(Transform3D(Basis(), Vector3(-lw / 2.0 + 0.8 + i * (lw - 1.6) / float(ncx - 1), top + 0.8, sz * (ld / 2.0 - 0.02))), Vector3(0.85, 0.8, 0.7), "trim", 0.07, [[1, -1.0]])
	var ncz := int(ld / 1.6)
	for i in range(1, ncz - 1):
		for sx in [-1.0, 1.0]:
			blocks.cube(Transform3D(Basis(), Vector3(sx * (lw / 2.0 - 0.02), top + 0.8, -ld / 2.0 + 0.8 + i * (ld - 1.6) / float(ncz - 1))), Vector3(0.7, 0.8, 0.85), "trim", 0.07, [[1, -1.0]])
	# The stair tower outside the north-east corner, rising above the roof.
	var tp := Vector3(lw / 2.0 + 0.6, 0, -ld / 2.0 - 0.6)
	_part(g, wb.cyl(2.4, 2.6, 15.0, 28), wb.stone, tp + Vector3(0, 7.5, 0))
	blocks.round_wall(Transform3D(Basis(), tp), 2.52, -0.3, 15.0)
	# The kitchen's and the hall's fires share one chimney.
	var ch := Vector3(-lw / 2.0 + SIDE_W, top, 0.2)
	_part(g, wb.box(1.5, 2.6, 2.2), wb.stone_d, ch + Vector3(0, 1.3, 0))
	blocks.cube(Transform3D(Basis(), ch + Vector3(0, 2.6, 0)), Vector3(1.9, 0.36, 2.6))
	blocks.done(g)
	_part(g, wb.cyl(0.0, 3.0, 4.5, 28), wb.roof_b, tp + Vector3(0, 17.2, 0))
	_part(g, wb.cyl(0.07, 0.07, 4.0, 5), wb.wood, tp + Vector3(0, 21.0, 0))
	wb.flags.append(wb.banner(g.position.x + tp.x + 0.9, gy + 21.4, g.position.z + tp.z, 0.0, 0.9))
	solid(g, tp, 4.8, 4.8, top)
	for k in 3:
		var a := -PI * 0.75 + (k - 1) * 0.9
		_part(g, wb.box(0.25, 0.7, 0.1), _m("#ffd98a", "#5a3a10"), tp + Basis(Vector3.UP, a) * Vector3(0, 0, 2.7) + Vector3(0, 11.0 + k * 0.6, 0), Vector3(0, a, 0), false)
	# Outside the entrance: banners and torches (as before).
	for sx in [-1.0, 1.0]:
		wb.banner(cx + sx * 3.4, gy + 5.5, cz + ld / 2.0 + 0.42, 0.0, 1.2)
	wb.torch(cx - 2.2, gy + 3.0, cz + ld / 2.0 + 0.55, true)
	wb.torch(cx + 2.2, gy + 3.0, cz + ld / 2.0 + 0.55, false)
	var room: Node3D = wb.fort.inside(g, b, 22.0)
	_keep_walls(room, lw, ld, top)
	_great_hall(room, lw, ld, top)
	_kitchen(room, lw, ld)
	_pantry(room, lw, ld)
	_war_room(room, lw, ld)
	_study(room, lw, ld)


## A wall inside the keep from a to b (both on one line along x or z), `high` metres tall, with a door
## 1.8 m wide in a timber frame at door metres from a.
func inner_wall(g: Node3D, a: Vector3, b: Vector3, high: float, door: float) -> void:
	const THICK := 0.5
	const HALF := 0.9
	const HEAD := 2.5
	var along := (b - a).normalized()
	var turn := Vector3(0, atan2(-along.z, along.x), 0)
	var long := a.distance_to(b)
	for q in [[0.0, door - HALF], [door + HALF, long]]:
		var l: float = q[1] - q[0]
		var c: Vector3 = a + along * (float(q[0]) + l / 2.0)
		_part(g, wb.box(l, high, THICK), lining, c + Vector3(0, high / 2.0, 0), turn)
		var size := (Basis(Vector3.UP, turn.y) * Vector3(l, 0, THICK)).abs()
		solid(g, c, size.x, size.z, high)
	var at := a + along * door
	_part(g, wb.box(HALF * 2.0, high - HEAD, THICK), lining, at + Vector3(0, (high + HEAD) / 2.0, 0), turn)
	for sx in [-1.0, 1.0]:
		_part(g, wb.box(0.16, HEAD, THICK + 0.14), wb.darkw, at + along * float(sx) * (HALF - 0.02) + Vector3(0, HEAD / 2.0, 0), turn)
	_part(g, wb.box(HALF * 2.0 + 0.5, 0.24, THICK + 0.18), wb.darkw, at + Vector3(0, HEAD, 0), turn)


func _keep_walls(g: Node3D, lw: float, ld: float, top: float) -> void:
	var hx := lw / 2.0
	var hz := ld / 2.0
	var wx := hx - SIDE_W
	floor_tiles(g, lw, ld, "Floor_UnevenBrick")
	ceiling(g, lw, ld, top - 0.15)
	for sx in [-1.0, 1.0]:
		inner_wall(g, Vector3(sx * wx, 0, -hz), Vector3(sx * wx, 0, hz), top - 0.1, hz + HALL_DOOR_Z)
		var n := Node3D.new()      # the lower ceiling of the side rooms
		n.position = Vector3(sx * (wx + SIDE_W / 2.0), 0, 0)
		g.add_child(n)
		ceiling(n, SIDE_W, ld, SIDE_CEIL)
	inner_wall(g, Vector3(-hx, 0, PANTRY_Z), Vector3(-wx, 0, PANTRY_Z), SIDE_CEIL, SIDE_W / 2.0)
	inner_wall(g, Vector3(wx, 0, STUDY_Z), Vector3(hx, 0, STUDY_Z), SIDE_CEIL, SIDE_W / 2.0)


func _great_hall(g: Node3D, lw: float, ld: float, top: float) -> void:
	var hx := lw / 2.0 - SIDE_W
	var hz := ld / 2.0
	# A red runner from the door to the dais.
	var red := _m("#7c2222", "", 0.95)
	var trim := _m("#b08a3a", "", 0.6)
	_part(g, wb.box(2.2, 0.03, ld - 4.0), red, Vector3(0, 0.08, 1.0), Vector3.ZERO, false)
	for sx in [-1.0, 1.0]:
		_part(g, wb.box(0.1, 0.035, ld - 4.0), trim, Vector3(sx * 1.05, 0.085, 1.0), Vector3.ZERO, false)
	# The dais and high table along the north wall.
	_part(g, wb.box(10.0, 0.3, 3.0), wb.stone_d, Vector3(0, 0.15, -hz + 1.6))
	_part(g, wb.box(10.0, 0.04, 3.0), red, Vector3(0, 0.32, -hz + 1.6), Vector3.ZERO, false)
	_part(g, wb.box(3.0, 0.15, 0.4), wb.stone_d, Vector3(0, 0.075, -hz + 3.3))
	long_table(g, Vector3(0, 0.3, -hz + 1.9), 6.0, PI / 2.0, false)
	prop(g, "props/stylized-armory/Tablecloth.fbx", Vector3(0, 1.13, -hz + 1.9), PI / 2.0, 0.05)
	table_food(g, Vector3(0, 0.3, -hz + 1.9), 5.0, PI / 2.0, 11)
	for k in 5:
		chair(g, Vector3(-2.4 + k * 1.2, 0.3, -hz + 1.05), 0.0, 1.5 if k == 2 else 1.0)
	solid(g, Vector3(0, 0, -hz + 1.6), 10.0, 3.0, 1.2, 0.34)
	solid(g, Vector3(0, 0.3, -hz + 1.05), 5.4, 0.5, 1.2, 0.51)   # the seats behind the high table
	for k in 3:
		wall_banner(g, Vector3(-3.0 + k * 3.0, 4.6, -hz + 0.36), 0.0, 1.1)
	# Piers against the side walls carry the beams, with a torch on each and banners between them.
	for sx in [-1.0, 1.0]:
		var turn: float = -sx * PI / 2.0
		for pz in [-5.4, -2.4, 3.2, 8.4]:
			var pp := Vector3(sx * (hx - 0.5), 0, pz)
			_part(g, wb.box(0.8, 0.4, 1.0), wb.stone_d, pp + Vector3(0, 0.2, 0))
			_part(g, wb.box(0.6, top - 0.9, 0.7), wb.stone, pp + Vector3(0, (top - 0.9) / 2.0 + 0.3, 0))
			_part(g, wb.box(0.8, 0.35, 0.95), wb.stone_d, pp + Vector3(0, top - 0.65, 0))
			sconce(g, pp + Vector3(-sx * 0.3, 2.4, 0), turn)
			solid(g, pp, 0.8, 1.0, top)
		for pz in [-3.9, 5.8]:
			wall_banner(g, Vector3(sx * (hx - 0.29), 5.4, pz), turn, 1.1)
	# Two long feasting tables with benches.
	for sx in [-1.0, 1.0]:
		var tc := Vector3(sx * 4.0, 0, -1.2)
		long_table(g, tc, 7.6)
		table_food(g, tc, 7.6, 0.0, 3 + int(sx))
	hearth(g, Vector3(-hx + 0.8, 0, 0.2), PI / 2.0, top)
	for sx in [-1.0, 1.0]:
		sconce(g, Vector3(sx * 3.0, 2.4, hz - 0.35), PI)
	chandelier(g, Vector3(0, top - 2.6, -3.4), top - 0.15)
	chandelier(g, Vector3(0, top - 2.6, 4.2), top - 0.15)


## A shelf against a wall, its back to the wall when it faces ry.
func _shelf(g: Node3D, p: Vector3, ry: float, two: bool = false) -> void:
	prop(g, "props/stylized-armory/Shelve.00%d.fbx" % (2 if two else 1), p, ry, 2.0)
	var size := (Basis(Vector3.UP, ry) * Vector3(1.9, 0, 0.8)).abs()
	solid(g, p, size.x, size.z, 2.0)


func _kitchen(g: Node3D, lw: float, ld: float) -> void:
	var hx := lw / 2.0
	var hz := ld / 2.0
	var wx := -hx + SIDE_W
	# The cooking fire is back to back with the hall's, a cauldron in it.
	var fire := Vector3(wx - 0.8, 0, 0.2)
	hearth(g, fire, -PI / 2.0, SIDE_CEIL)
	prop(g, "props/stylized-armory/Cauldron.001.fbx", fire + Vector3(-0.35, 0.45, 0), 0.0, 0.7)
	# The table where the food is made ready, within reach of the fire and the door.
	var tc := Vector3(-hx + 3.0, 0, 3.4)
	long_table(g, tc, 3.2, 0.0, false)
	prop(g, "props/farm/mdvl_props_basket_01.glb", tc + Vector3(0, 0.83, -1.1), 0.3, 0.35)
	prop(g, "props/stylized-armory/Vase.008.fbx", tc + Vector3(0.1, 0.83, -0.3), 0.0, 0.35)
	prop(g, "props/farm/mdvl_props_pot_01.glb", tc + Vector3(-0.1, 0.83, 0.5), 0.0, 0.3)
	for k in 3:
		_part(g, wb.sph(0.1, 8, 6), _m("#b5803e"), tc + Vector3(-0.2 + k * 0.2, 0.9, 1.15 + (k % 2) * 0.15), Vector3.ZERO, false)
	_shelf(g, Vector3(-hx + 0.6, 0, 2.2), PI / 2.0)
	_shelf(g, Vector3(-hx + 0.6, 0, 4.6), PI / 2.0, true)
	for k in 3:
		prop(g, "props/stores/barrel.glb", Vector3(-hx + 0.95 + k * 0.85, 0, hz - 0.85), k * 0.9, 1.0)
	solid(g, Vector3(-hx + 1.7, 0, hz - 0.85), 2.8, 0.95, 1.0, 1.0)
	for k in 2:
		prop(g, "props/farm/mdvl_props_sack_01.glb", Vector3(wx - 0.8 - k * 0.75, 0, hz - 0.8), k * 1.3, 0.7)
	solid(g, Vector3(wx - 1.15, 0, hz - 0.8), 1.7, 0.9, 0.8, 0.65)
	prop(g, "props/stylized-armory/Broom_001.fbx", Vector3(-hx + 0.55, 0, PANTRY_Z + 0.6), 0.0, 1.5)
	chandelier(g, Vector3(-hx + SIDE_W / 2.0, SIDE_CEIL - 1.9, 4.2), SIDE_CEIL)


func _pantry(g: Node3D, lw: float, ld: float) -> void:
	var hx := lw / 2.0
	var hz := ld / 2.0
	var wx := -hx + SIDE_W
	for k in 4:
		prop(g, "props/stores/barrel_ale.glb", Vector3(-hx + 1.0 + k * 0.95, 0, -hz + 0.9), k * 0.7, 1.05)
	solid(g, Vector3(-hx + 2.4, 0, -hz + 0.9), 3.8, 1.0, 1.05, 1.05)
	prop(g, "props/stores/crate.glb", Vector3(wx - 0.95, 0, -hz + 0.95), 0.1, 0.9)
	prop(g, "props/stores/crate.glb", Vector3(wx - 0.95, 0.9, -hz + 0.95), 0.5, 0.7)
	solid(g, Vector3(wx - 0.95, 0, -hz + 0.95), 1.1, 1.1, 1.6)
	_shelf(g, Vector3(-hx + 0.6, 0, -6.9), PI / 2.0)
	_shelf(g, Vector3(-hx + 0.6, 0, -4.5), PI / 2.0, true)
	for k in 4:
		prop(g, "props/farm/mdvl_props_sack_01.glb", Vector3(wx - 0.8, 0, -7.2 + k * 0.75), k * 1.3, 0.7)
	solid(g, Vector3(wx - 0.8, 0, -6.1), 0.95, 3.0, 0.8, 0.65)
	prop(g, "props/farm/mdvl_props_basket_01.glb", Vector3(wx - 0.75, 0, -4.0), 0.4, 0.4)
	lamp(g, Vector3(-hx + SIDE_W / 2.0, 2.9, -6.4), "#ffb466", 7.0)
	sconce(g, Vector3(-hx + 1.4, 2.4, PANTRY_Z - 0.25), PI)


func _war_room(g: Node3D, lw: float, ld: float) -> void:
	var hx := lw / 2.0
	var hz := ld / 2.0
	var mid := hx - SIDE_W / 2.0
	# The war table: a map, scrolls, ink and a candle.
	var wt := Vector3(mid + 0.2, 0, 3.0)
	long_table(g, wt, 3.0, PI / 2.0, false)
	_part(g, wb.box(2.2, 0.01, 0.85), _m("#d8c49a", "", 0.95), wt + Vector3(0, 0.835, 0), Vector3(0, 0.03, 0), false)
	for k in 4:
		_part(g, wb.cyl(0.05, 0.05, 0.08, 6), _m(["#8a2a2a", "#2a4a8a", "#2a6a3a", "#c8a030"][k]), wt + Vector3(-0.7 + k * 0.45, 0.88, -0.15 + (k % 2) * 0.3), Vector3.ZERO, false)
	prop(g, "props/stylized-armory/Scroll.001.fbx", wt + Vector3(0.9, 0.83, 0.25), 0.4, 0.1)
	prop(g, "props/stylized-armory/Inkwell.001.fbx", wt + Vector3(-1.0, 0.83, 0.3), 0.0, 0.1)
	prop(g, "props/stylized-armory/Book.003.fbx", wt + Vector3(1.0, 0.83, -0.3), 0.7, 0.08)
	candle(g, wt + Vector3(-1.05, 0.83, -0.3), 0.2)
	chair(g, wt + Vector3(0.0, 0, -1.0), 0.0, 1.2)
	for sx in [-1.0, 1.0]:
		stool(g, wt + Vector3(sx * 1.95, 0, 0))
	# Weapons along the outer walls.
	for k in 3:
		prop(g, "props/stylized-armory/WeaponRack.%03d.fbx" % [4, 5, 2][k], Vector3(hx - 0.65, 0, 1.0 + k * 2.6), -PI / 2.0, 1.7)
		solid(g, Vector3(hx - 0.65, 0, 1.0 + k * 2.6), 0.9, 1.8, 1.7)
	prop(g, "props/stylized-armory/WeaponRack.004.fbx", Vector3(mid, 0, hz - 0.7), PI, 1.7)
	solid(g, Vector3(mid, 0, hz - 0.7), 1.8, 0.9, 1.7)
	for z in [-0.2, 4.0]:
		wall_banner(g, Vector3(hx - SIDE_W + 0.29, 3.9, z), PI / 2.0, 0.9)
	chandelier(g, Vector3(mid, SIDE_CEIL - 1.9, 3.6), SIDE_CEIL)


func _study(g: Node3D, lw: float, ld: float) -> void:
	var hx := lw / 2.0
	var hz := ld / 2.0
	var mid := hx - SIDE_W / 2.0
	_part(g, wb.box(3.6, 0.03, 3.4), _m("#2f4668", "", 0.95), Vector3(mid - 0.3, 0.08, -5.9), Vector3.ZERO, false)
	_part(g, wb.box(3.2, 0.035, 3.0), _m("#3d5c86", "", 0.95), Vector3(mid - 0.3, 0.085, -5.9), Vector3.ZERO, false)
	# The captain's desk faces the door.
	var dc := Vector3(mid - 0.3, 0, -6.2)
	long_table(g, dc, 2.4, PI / 2.0, false)
	chair(g, dc + Vector3(0, 0, -1.0), 0.0, 1.3)
	prop(g, "props/stylized-armory/Book.001.fbx", dc + Vector3(-0.8, 0.83, 0.05), 0.4, 0.08)
	prop(g, "props/stylized-armory/Book.005.fbx", dc + Vector3(-0.78, 0.91, 0.05), 0.9, 0.07)
	prop(g, "props/stylized-armory/Scroll.001.fbx", dc + Vector3(0.1, 0.83, 0.1), 0.2, 0.1)
	prop(g, "props/stylized-armory/Inkwell.001.fbx", dc + Vector3(0.55, 0.83, -0.2), 0.0, 0.1)
	candle(g, dc + Vector3(0.95, 0.83, 0.2), 0.22)
	_shelf(g, Vector3(hx - SIDE_W + 0.75, 0, -7.2), PI / 2.0)
	_shelf(g, Vector3(hx - 0.65, 0, -4.2), -PI / 2.0, true)
	prop(g, "props/stores/chest_fine.glb", Vector3(hx - SIDE_W + 0.85, 0, -4.4), PI / 2.0, 0.66)
	solid(g, Vector3(hx - SIDE_W + 0.85, 0, -4.4), 0.9, 1.2, 0.7, 0.66)
	wall_banner(g, Vector3(mid - 0.3, 3.9, -hz + 0.36), 0.0, 1.1)
	chandelier(g, Vector3(mid - 0.3, SIDE_CEIL - 1.9, -5.4), SIDE_CEIL)


# ---------------- kit buildings ----------------
## Called by world_builder._kit_building() for a walk-in building, after its walls are up.
## g is the building's own frame (door at +z), lw x ld its size, top the height of the walls.
func furnish(b: Dictionary, kind: String, g: Node3D, lw: float, ld: float, top: float, door_x: float) -> void:
	top_y[kind] = top
	floor_tiles(g, lw, ld, "Floor_UnevenBrick" if kind in ["chapel", "bank"] else "Floor_WoodDark")
	ceiling(g, lw, ld, top - 0.15)
	if b.get("interior", false):
		g = wb.fort.inside(g, b, 15.0)
	wainscot(g, lw, ld, door_x)
	match kind:
		"barracks":
			_barracks(g, lw, ld, top, door_x)
		"chapel":
			_chapel(g, lw, ld, top, door_x)
		"smithy":
			_smithy(g, lw, ld, top, door_x)
		"bank":
			_bank(g, lw, ld, top, door_x)


func _barracks(g: Node3D, lw: float, ld: float, top: float, door_x: float) -> void:
	var hx := lw / 2.0
	var hz := ld / 2.0
	var cols := ["#6a2e2e", "#2e3e6a", "#5a4a2a", "#3e5a3a"]
	var k := 0
	for xb in [-7.6, -5.1, -2.6, 2.6, 5.1, 7.6]:
		bunk(g, Vector3(xb, 0, -hz + 1.45), 0.0, cols[k % cols.size()])
		prop(g, "props/stores/chest_small.glb", Vector3(xb, 0, -hz + 2.9), 0.0, 0.5)
		k += 1
	solid(g, Vector3(0, 0, -hz + 2.9), lw - 1.0, 0.6, 0.6, 0.5)
	# A stove on the west end with a kettle; weapon racks by the door.
	hearth(g, Vector3(-hx + 0.75, 0, 0.6), PI / 2.0, top)
	prop(g, "props/stylized-armory/WeaponRack.001.fbx", Vector3(-4.6, 0, hz - 0.55), PI, 1.7)
	prop(g, "props/stylized-armory/WeaponRack.003.fbx", Vector3(-2.6, 0, hz - 0.55), PI, 1.7)
	solid(g, Vector3(-3.6, 0, hz - 0.55), 3.6, 0.8, 1.7)
	prop(g, "props/stylized-armory/WeaponRack.005.fbx", Vector3(-7.2, 0, hz - 0.55), PI, 1.7)
	solid(g, Vector3(-7.2, 0, hz - 0.55), 1.6, 0.8, 1.7)
	prop(g, "props/stylized-armory/ArrowBag.001.fbx", Vector3(-6.3, 0, hz - 0.5), 0.0, 0.8)
	# A card table on the east side.
	var ct := Vector3(5.2, 0, 1.2)
	long_table(g, ct, 1.6, PI / 2.0, false)
	for o in [Vector3(-0.0, 0, -0.95), Vector3(0.0, 0, 0.95), Vector3(-1.2, 0, 0), Vector3(1.2, 0, 0)]:
		stool(g, ct + o)
		solid(g, ct + o, 0.4, 0.4, 1.0, 0.49)
	prop(g, "props/stylized-armory/Coin.fbx", ct + Vector3(0.2, 0.83, 0.1), 0.0, 0.03)
	prop(g, "props/stylized-armory/MoneyBag.fbx", ct + Vector3(-0.4, 0.83, -0.1), 0.6, 0.18)
	prop(g, "props/stylized-armory/Bottle.004.fbx", ct + Vector3(0.5, 0.83, -0.15), 0.0, 0.28)
	for k2 in 5:
		_part(g, wb.box(0.07, 0.005, 0.1), _m("#e8e0cc"), ct + Vector3(-0.4 + k2 * 0.18, 0.835, 0.2), Vector3(0, k2 * 0.4, 0), false)
	for k3 in 2:
		prop(g, "props/stores/barrel.glb", Vector3(hx - 0.7, 0, hz - 0.7 - k3 * 0.9), k3, 1.0)
	prop(g, "props/stores/crate.glb", Vector3(hx - 0.7, 0, hz - 2.6), 0.3, 0.8)
	solid(g, Vector3(hx - 0.7, 0, hz - 1.2), 1.0, 1.8, 1.0, 1.0)
	solid(g, Vector3(hx - 0.7, 0, hz - 2.5), 1.0, 0.8, 1.0, 0.8)
	prop(g, "props/stylized-armory/Shelve.002.fbx", Vector3(hx - 0.5, 0, -0.6), -PI / 2.0, 2.0)
	solid(g, Vector3(hx - 0.5, 0, -0.6), 0.8, 1.8, 2.0)
	prop(g, "props/stylized-armory/Broom_001.fbx", Vector3(door_x + 1.2, 0, hz - 0.4), 0.0, 1.3)
	wall_banner(g, Vector3(0, 3.6, -hz + 0.36), 0.0, 0.9)
	sconce(g, Vector3(-1.6, 2.2, -hz + 0.33), 0.0)
	sconce(g, Vector3(1.6, 2.2, -hz + 0.33), 0.0)
	chandelier(g, Vector3(-4.0, top - 1.7, -0.5), top - 0.15)
	chandelier(g, Vector3(4.0, top - 1.7, -0.5), top - 0.15)


func _chapel(g: Node3D, lw: float, ld: float, top: float, door_x: float) -> void:
	var hx := lw / 2.0
	var hz := ld / 2.0
	# The bell tower stands in the back-left corner.
	solid(g, Vector3(-hx + 1.0, 0, -hz + 1.0), 2.4, 2.4, top)
	var ax := 0.8
	var az := -hz + 1.1
	_part(g, wb.box(3.4, 0.2, 2.0), wb.stone_d, Vector3(ax, 0.1, az + 0.2))
	_part(g, wb.box(2.4, 1.0, 0.95), wb.stone, Vector3(ax, 0.7, az))
	_part(g, wb.box(2.5, 0.04, 1.0), _m("#ece4d2", "", 0.95), Vector3(ax, 1.22, az), Vector3.ZERO, false)
	_part(g, wb.box(0.5, 0.9, 0.02), _m("#7c2222", "", 0.95), Vector3(ax, 0.8, az + 0.5), Vector3.ZERO, false)
	_part(g, wb.box(0.2, 0.92, 0.025), _m("#c8a040", "", 0.4), Vector3(ax, 0.8, az + 0.51), Vector3.ZERO, false)
	for k in 5:
		candle(g, Vector3(ax - 1.0 + k * 0.5, 1.24, az - 0.25), 0.18 + 0.08 * float(k % 2))
	var gm := _m("#c8a040", "#3a2a08", 0.35)
	_part(g, wb.box(0.08, 1.1, 0.08), gm, Vector3(ax, 1.8, az - 0.3), Vector3.ZERO, false)
	_part(g, wb.box(0.6, 0.08, 0.08), gm, Vector3(ax, 2.05, az - 0.3), Vector3.ZERO, false)
	prop(g, "props/stylized-armory/Book.005.fbx", Vector3(ax + 0.6, 1.24, az + 0.1), 0.3, 0.07)
	solid(g, Vector3(ax, 0, az + 0.1), 3.4, 2.0, 1.4)
	# Candle stands either side of the altar.
	for sx in [-1.0, 1.0]:
		var cp := Vector3(ax + sx * 2.0, 0, az + 0.3)
		_part(g, wb.cyl(0.03, 0.05, 1.3, 8), gm, cp + Vector3(0, 0.65, 0), Vector3.ZERO, false)
		_part(g, wb.cyl(0.18, 0.12, 0.05, 10), gm, cp + Vector3(0, 1.3, 0), Vector3.ZERO, false)
		candle(g, cp + Vector3(0, 1.32, 0), 0.22)
		solid(g, cp, 0.4, 0.4, 1.4)
	# A lectern, pews on both sides of the aisle, and banners.
	var lc := Vector3(door_x + 1.6, 0, az + 2.0)
	_part(g, wb.box(0.12, 1.1, 0.12), wb.darkw, lc + Vector3(0, 0.55, 0))
	_part(g, wb.box(0.6, 0.05, 0.45), wb.wood, lc + Vector3(0, 1.15, 0), Vector3(-0.35, 0, 0))
	prop(g, "props/stylized-armory/Book.001.fbx", lc + Vector3(0, 1.2, 0), 0.0, 0.06)
	solid(g, lc, 0.6, 0.6, 1.3)
	for pz in [-0.4, 1.3, 3.0]:
		pew(g, Vector3(-1.75, 0, pz), 2.6)
		pew(g, Vector3(door_x + 1.9, 0, pz), 1.6)
	wall_banner(g, Vector3(ax, 3.4, -hz + 0.36), 0.0, 1.0)
	for sx in [-1.0, 1.0]:
		sconce(g, Vector3(sx * (hx - 0.33), 2.2, 0.8), -sx * PI / 2.0)
	prop(g, "props/stylized-armory/Vase.012.fbx", Vector3(hx - 0.6, 0, -hz + 0.7), 0.0, 0.8)
	prop(g, "props/stylized-armory/Plant.002.fbx", Vector3(hx - 0.6, 0.75, -hz + 0.7), 0.0, 0.6)
	# (the corner with the vase, behind the candle stand and the lectern, is closed: nobody could walk out of it)
	solid(g, Vector3(hx - 0.7, 0, -hz + 1.8), 1.4, 3.6, 1.4)
	lamp(g, Vector3(ax, 2.4, az + 1.6), "#ffc883", 9.0)
	lamp(g, Vector3(0, top - 1.0, 2.2), "#ffc27a", 8.0)


## The bank's front room. The counter, the bars and the vault behind them are drawn by fort_square.gd bank().
func _bank(g: Node3D, lw: float, ld: float, top: float, door_x: float) -> void:
	var hx := lw / 2.0
	var hz := ld / 2.0
	var at: Vector2 = wb.fort.bank_counter(hx, hz)
	var ct := Vector3(at.x, 1.04, at.y)     # on the counter: the ledger, ink, a candle and some money
	prop(g, "props/stylized-armory/Book.001.fbx", ct + Vector3(0.1, 0, -0.05), 0.0, 0.07)
	prop(g, "props/stylized-armory/Inkwell.001.fbx", ct + Vector3(0.55, 0, -0.1), 0.0, 0.1)
	prop(g, "props/stylized-armory/MoneyBag.fbx", ct + Vector3(-0.75, 0, 0.0), 0.6, 0.24)
	prop(g, "props/stylized-armory/Coin.fbx", ct + Vector3(-0.45, 0, 0.12), 0.0, 0.03)
	candle(g, ct + Vector3(0.95, 0, -0.05), 0.2)
	# somewhere to wait, and a rug from the door to the vault
	pew(g, Vector3(hx - 0.8, 0, hz - 2.7), 0.9)
	_part(g, wb.box(1.5, 0.02, 2.6), _m("#6e2f3a", "", 0.95), Vector3(door_x, 0.075, hz - 1.8), Vector3.ZERO, false)
	for sz in [-1.0, 1.0]:
		_part(g, wb.box(1.5, 0.022, 0.09), _m("#c8a040", "", 0.6), Vector3(door_x, 0.076, hz - 1.8 + sz * 1.15), Vector3.ZERO, false)
	sconce(g, Vector3(-hx + 0.33, 2.3, hz - 1.6), PI / 2.0)
	sconce(g, Vector3(hx - 0.33, 2.3, -1.4), -PI / 2.0)
	wall_banner(g, Vector3(0.0, 5.0, -hz + 0.36), 0.0, 0.9)
	chandelier(g, Vector3(-0.6, top - 2.2, hz - 2.1), top - 0.15)
	lamp(g, Vector3(door_x, 2.6, -0.7), "#ffc883", 6.0)


func _smithy(g: Node3D, lw: float, ld: float, top: float, door_x: float) -> void:
	var hx := lw / 2.0
	var hz := ld / 2.0
	# The forge under the chimney (back-left), glowing, with bellows; anvil in front of it.
	var fp := Vector3(-hx + 1.4, 0, -hz + 1.3)
	_part(g, wb.box(2.2, 0.9, 1.8), wb.stone_d, fp + Vector3(0, 0.45, 0))
	_part(g, wb.box(1.8, top - 1.4, 1.2), wb.stone_d, fp + Vector3(0, 0.9 + (top - 1.4) / 2.0 + 0.5, -0.25))
	var em := StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.albedo_color = Color("#ff7a2a")
	_part(g, wb.box(1.4, 0.1, 1.0), em, fp + Vector3(0, 0.92, 0.2), Vector3.ZERO, false)
	flame(g, fp + Vector3(-0.2, 0.95, 0.2), 1.3)
	flame(g, fp + Vector3(0.3, 0.95, 0.3), 1.0)
	lamp(g, fp + Vector3(0.6, 1.4, 1.3), "#ff8a3a", 9.0)
	_part(g, wb.box(0.7, 0.35, 0.9), _m("#5a3a28"), fp + Vector3(1.45, 0.9, 0.2), Vector3(0, 0, 0.25))
	solid(g, fp, 3.0, 2.0, top)
	var av := Vector3(-hx + 4.4, 0, -hz + 2.8)
	prop(g, "props/stylized-armory/Stylized_Anvil_001.fbx", av, 0.4, 0.8)
	solid(g, av, 1.0, 0.8, 0.9, 0.8)
	prop(g, "props/stores/barrel.glb", Vector3(-hx + 0.7, 0, -hz + 4.6), 0.0, 1.0)
	_part(g, wb.cyl(0.36, 0.36, 0.02, 14), _m("#1c2a2e", "", 0.1), Vector3(-hx + 0.7, 0.97, -hz + 4.6), Vector3.ZERO, false)
	solid(g, Vector3(-hx + 0.7, 0, -hz + 4.6), 0.9, 0.9, 1.0, 1.0)
	# The workbench, racks of finished blades and a chest of stock.
	prop(g, "props/stylized-armory/SFWC2_Crafting_Table.fbx", Vector3(hx - 1.6, 0, -hz + 0.9), 0.0, 1.3)
	solid(g, Vector3(hx - 1.6, 0, -hz + 0.9), 2.6, 1.3, 1.3)
	prop(g, "props/stylized-armory/WeaponRack.004.fbx", Vector3(hx - 0.55, 0, 0.6), -PI / 2.0, 1.7)
	prop(g, "props/stylized-armory/WeaponRack.005.fbx", Vector3(hx - 0.55, 0, 2.6), -PI / 2.0, 1.7)
	solid(g, Vector3(hx - 0.55, 0, 1.6), 0.9, 3.6, 1.7)
	prop(g, "props/stores/chest.glb", Vector3(-hx + 0.8, 0, hz - 1.4), PI / 2.0, 0.7)
	prop(g, "props/stores/crate_open.glb", Vector3(-hx + 0.8, 0, hz - 2.6), 0.2, 0.6)
	solid(g, Vector3(-hx + 0.8, 0, hz - 2.0), 1.0, 2.0, 0.8, 0.65)
	prop(g, "props/farm/mdvl_props_hammer_01.glb", av + Vector3(0.3, 0.8, 0), 1.0, 0.1)
	prop(g, "props/stylized-armory/Chain.001.fbx", Vector3(-hx + 0.35, 1.2, -hz + 2.8), PI / 2.0, 1.0)
	# A work table in the middle of the floor, with the day's orders on it.
	var wt := Vector3(1.5, 0, 1.0)
	long_table(g, wt, 2.2, 0.0, false)
	solid(g, wt, 1.1, 2.3, 0.85, 0.83)
	prop(g, "props/stylized-armory/Book.004.fbx", wt + Vector3(0.0, 0.83, 0.1), 0.4, 0.07)
	prop(g, "props/farm/mdvl_props_hammer_01.glb", wt + Vector3(-0.1, 0.83, 0.7), 1.2, 0.1)
	stool(g, wt + Vector3(-1.0, 0, 0.2))
	solid(g, wt + Vector3(-1.0, 0, 0.2), 0.4, 0.4, 1.0, 0.49)
	lamp(g, Vector3(1.0, top - 1.0, 1.0), "#ffc27a", 7.0)
