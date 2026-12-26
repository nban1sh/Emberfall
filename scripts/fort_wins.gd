extends RefCounted
## What Fort Aldmere makes of the player's wins in the crypt (data/fort_wins.json): a banner over the
## square for each part of the crypt whose last boss is dead, and something new to say for the people who
## live there. It all follows from the bosses beaten (house.gd slain), so there is nothing of its own to save.

const TOP := 6.0           # metres from the ground to the rope's ends
const SAG := 0.55          # how far the rope hangs in the middle
const HALF := 0.72         # half a banner's width
const DROP := 1.95         # its height, to the tips
const SEEN := 110.0        # metres at which it all stops being drawn
const POLE_R := 0.42       # the pole's foot, which blocks the way

var main
var cfg: Dictionary = {}
var root: Node3D
var _shown := {"for": null}   # the bosses the banners were last hung for
var _posts: Array = []        # the poles' places in world_data.gd's shapes, and where they stand


func setup(main_ref) -> void:
	main = main_ref
	cfg = JSON.parse_string(FileAccess.get_file_as_string("res://data/fort_wins.json"))


## The parts of the crypt whose last boss this character has beaten.
func won() -> Array:
	return cfg["parts"].filter(func(p): return main.house.slain(str(p["boss"])))


func tick() -> void:
	var parts := won()
	if _shown["for"] != parts:
		_shown["for"] = parts
		_hang(parts)
	_teach(parts)


# ---------------- what people say ----------------
## Gives everyone the newest line they have. They say it the next time they are talked to, and then in
## turn with their own.
func _teach(parts: Array) -> void:
	var newest := {}
	for p in parts:
		newest.merge(p["lines"], true)
	for e in main.ents:
		if e.npc_id == "":
			continue
		var line := str(newest.get(e.npc_id, ""))
		if line == str(e.get_meta("win_line", "")):
			continue
		if not e.has_meta("own_lines"):
			e.set_meta("own_lines", e.lines)
		e.set_meta("win_line", line)
		var own: Array = e.get_meta("own_lines")
		e.lines = own if line == "" else own + [line]
		e.li = 0 if line == "" else own.size()


# ---------------- the banners ----------------
func _hang(parts: Array) -> void:
	# The world outlives the game that built it (main.gd _reuse_world), so look for the last one's too.
	var old: Node = main.world_root.get_node_or_null("FortWins")
	if old != null:
		main.world_root.remove_child(old)
		old.queue_free()
	root = null
	var fort = main.wb.fort
	var ends: Array = cfg["poles"].map(func(t): return fort._w(t))
	_block(ends if not parts.is_empty() else [])
	if parts.is_empty():
		return
	root = Node3D.new()
	root.name = "FortWins"
	main.world_root.add_child(root)
	var from: Node3D = main.wb.root
	main.wb.root = root       # the fort's own tools put what they make there
	_poles(fort, ends)
	fort._flush()
	main.wb.root = from
	_cloths(fort, ends, parts)
	for n in root.get_children():
		(n as GeometryInstance3D).visibility_range_end = SEEN


## The poles block the way only while they stand.
func _block(ends: Array) -> void:
	var wd = main.wd
	if not wd.has_meta("win_poles"):
		if ends.is_empty():
			return
		wd.set_meta("win_poles", wd.obs.size())
		for p in ends:
			wd.add_shape(0, p.x, p.y, POLE_R, 0.0)
	var first: int = wd.get_meta("win_poles")
	for i in cfg["poles"].size():
		var o: Array = wd.obs[first + i]
		o[7] = INF if not ends.is_empty() else -INF    # with its top far below everyone's feet, nobody meets it


func _on_rope(ends: Array, t: float) -> Vector3:
	var p: Vector2 = ends[0].lerp(ends[1], t)
	var a: float = main.wd.ground_y(ends[0].x, ends[0].y)
	var b: float = main.wd.ground_y(ends[1].x, ends[1].y)
	return Vector3(p.x, lerpf(a, b, t) + TOP - SAG * 4.0 * t * (1.0 - t), p.y)


func _poles(fort, ends: Array) -> void:
	for p in ends:
		var at := Vector3(p.x, main.wd.ground_y(p.x, p.y), p.y)
		fort._drum(fort.timber, Transform3D(Basis(), at - Vector3(0, 0.2, 0)), 0.13, 0.09, TOP + 0.6, 8, fort.DARK_WOOD, fort.LOG)
		fort._drum(fort.stone, Transform3D(Basis(), at - Vector3(0, 0.1, 0)), 0.42, 0.34, 0.45, 8, fort.OLD_DARK, fort.OLD)
	for i in 16:
		var p := _on_rope(ends, i / 16.0)
		var q := _on_rope(ends, (i + 1) / 16.0)
		var x := (q - p).normalized()
		var z := x.cross(Vector3.UP).normalized()
		fort._box(fort.timber, Transform3D(Basis(x, z.cross(x), z), (p + q) / 2.0), Vector3(p.distance_to(q) + 0.02, 0.05, 0.05), fort.LOG, false)


## All the cloths in one mesh. Each keeps its own place on the rope, the first part's on the left.
func _cloths(fort, ends: Array, parts: Array) -> void:
	var b: Array = [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
	var all: Array = cfg["parts"]
	var yaw: float = -(ends[1] - ends[0]).angle()
	for p in parts:
		var at := _on_rope(ends, (all.find(p) + 0.5) / all.size())
		var xf := Transform3D(Basis(Vector3.UP, yaw), at)
		var cloth := Color(str(p["cloth"]))
		var trim := Color(str(p["trim"]))
		_piece(fort, b, xf, 0.010, _swallowtail(HALF, 0.0, DROP), trim)
		_piece(fort, b, xf, 0.022, _swallowtail(HALF - 0.07, 0.07, DROP - 0.15), cloth)
		for shape in _sign(str(p["sign"])):
			_piece(fort, b, xf * Transform3D(Basis(), Vector3(0, -0.78, 0)), 0.034, [shape], trim, 0.78)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = b[0]
	arr[Mesh.ARRAY_NORMAL] = b[1]
	arr[Mesh.ARRAY_COLOR] = b[2]
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var m := ShaderMaterial.new()
	m.shader = preload("res://assets/shaders/fort_banner.gdshader")
	var mi := MeshInstance3D.new()
	mi.name = "Banners"
	mi.mesh = am
	mi.material_override = m
	mi.extra_cull_margin = 0.3   # the wind
	root.add_child(mi)


## A cloth with a notch cut from its foot, in strips so that it can bend.
func _swallowtail(w: float, top: float, foot: float) -> Array:
	var out: Array = []
	var notch := foot - 0.38
	for i in 4:
		var y0 := -lerpf(top, notch, i / 4.0)
		var y1 := -lerpf(top, notch, (i + 1) / 4.0)
		out.append([Vector2(-w, y0), Vector2(w, y0), Vector2(w, y1), Vector2(-w, y1)])
	out.append([Vector2(-w, -notch), Vector2(0, -notch), Vector2(-w, -foot)])
	out.append([Vector2(w, -notch), Vector2(0, -notch), Vector2(w, -foot)])
	return out


## Flat shapes on both faces of a cloth, `out` metres from its middle. below: how far under the rope
## their own middle is.
func _piece(fort, b: Array, xf: Transform3D, out: float, shapes: Array, col: Color, below: float = 0.0) -> void:
	for side in [1.0, -1.0]:
		var n: Vector3 = xf.basis * Vector3(0, 0, side)
		for pts in shapes:
			var at: Array = pts.map(func(p): return xf * Vector3(p.x, p.y, out * side))
			var cs: Array = pts.map(func(p): return Color(col, clampf((below - p.y) / DROP, 0.0, 1.0)))
			for i in range(1, pts.size() - 1):
				fort._tri(b, at[0], at[i], at[i + 1], n, cs[0], cs[i], cs[i + 1])


## What is sewn on a banner, as convex shapes round its middle.
func _sign(what: String) -> Array:
	var bar := func(x0: float, y0: float, x1: float, y1: float) -> Array:
		return [Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]
	match what:
		"sword":    # Morcant's, point down
			return [[Vector2(-0.075, 0.2), Vector2(0.075, 0.2), Vector2(0.06, -0.42), Vector2(0, -0.56), Vector2(-0.06, -0.42)],
				bar.call(-0.25, 0.2, 0.25, 0.29), bar.call(-0.04, 0.29, 0.04, 0.46), bar.call(-0.075, 0.46, 0.075, 0.56)]
		"chain":    # three links, the last one broken
			var out: Array = []
			for i in 3:
				var mid := Vector2(0, 0.36 - i * 0.36)
				for k in 12:
					if i == 2 and k in [7, 8, 9]:
						continue
					var p := Vector2.from_angle(k * TAU / 12.0) * Vector2(0.17, 0.24)
					var q := Vector2.from_angle((k + 1) * TAU / 12.0) * Vector2(0.17, 0.24)
					out.append([mid + p, mid + q, mid + q * 0.6, mid + p * 0.6])
			return out
		"crown":    # Skrag's, no two points alike
			return [bar.call(-0.36, -0.28, 0.36, -0.1),
				[Vector2(-0.36, -0.1), Vector2(-0.12, -0.1), Vector2(-0.3, 0.24)],
				[Vector2(-0.12, -0.1), Vector2(0.12, -0.1), Vector2(0.02, 0.42)],
				[Vector2(0.12, -0.1), Vector2(0.36, -0.1), Vector2(0.31, 0.3)]]
		"candle":
			return [bar.call(-0.1, -0.42, 0.1, 0.12), bar.call(-0.26, -0.5, 0.26, -0.42),
				[Vector2(0, 0.17), Vector2(0.1, 0.31), Vector2(0, 0.56), Vector2(-0.1, 0.31)]]
		"flame":
			return [[Vector2(0, -0.5), Vector2(0.2, -0.4), Vector2(0.28, -0.18), Vector2(0.22, 0.06), Vector2(-0.02, 0.56), Vector2(-0.2, 0.12), Vector2(-0.28, -0.16), Vector2(-0.19, -0.4)],
				[Vector2(0.06, 0.02), Vector2(0.28, -0.18), Vector2(0.27, 0.32)]]
	return []
