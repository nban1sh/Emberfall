extends SceneTree
## Compares what you can see outdoors with what blocks you (needs the imported art):
##   godot --headless --path . --script res://tests/collision_audit.gd
## Builds the real world, projects every solid object's body-height part (0.25 to 1.7 m above
## the ground) onto the ground every 0.25 m, then reports:
##   invisible walls: ground that blocks the player with nothing there to see,
##   walk-through:    something you can see at body height that the player walks through.
## Outside the keep walls only. Picture: user://collision_audit.png (magenta invisible wall,
## cyan walk-through). Exit code 0 when both lists are empty.

const PR := 0.35
const RES := 0.25
const NEAR := 2          # cells of slack (0.5 m) before a blocked spot counts as invisible
# walkable() is asked with a 1 cm radius: a bare point never counts as inside a box shape.

var frames := 0
var m
var wd
var gw := 0
var gh := 0
var vis := PackedInt32Array()      # 0 = nothing, else source index + 1
var sources: Array = []
var ignore_small := ["grass", "flower", "reed", "lily", "tallgrass", "fern", "mushroom", "pebble", "pathrock", "clover", "bush"]


func _initialize() -> void:
	m = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)


func _process(_dt: float) -> bool:
	frames += 1
	if frames == 3:
		_audit()
		return true
	return false


func _outdoor(x: float, z: float) -> bool:
	var tx: float = x / wd.C
	var tz: float = z / wd.C
	if tx >= wd.F0 - 0.5 and tx <= wd.F1 + 1.5 and tz >= wd.G0 - 0.5 and tz <= wd.G1 + 1.5:
		return false
	return x > 0.0 and z > 0.0 and x < wd.W * wd.C and z < wd.H * wd.C


func _audit() -> void:
	var t0 := Time.get_ticks_msec()
	wd = m.wd
	gw = int(wd.W * wd.C / RES)
	gh = int(wd.H * wd.C / RES)
	vis.resize(gw * gh)
	vis.fill(0)
	var kinds := {}
	var xfs := {}
	for v in m.wb.veg_nodes:
		kinds[v["node"]] = str(v["kind"])
		xfs[v["node"]] = v.get("xf", [])
	var stack: Array = [m.world_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MultiMeshInstance3D:
			var k: String = kinds.get(n, "")
			if not k.begins_with("rock"):
				continue
			var mm: MultiMesh = n.multimesh
			var faces := mm.mesh.get_faces()
			for t in xfs.get(n, []):
				_paint(faces, t, "boulder (%s)" % k)
		elif n is MeshInstance3D and n.mesh != null and n.visible:
			if n.get_parent() is Skeleton3D:
				continue    # creatures and villagers move; they aren't scenery
			var nm := String(n.name)
			if n.get_parent() != m.world_root and not String(n.get_parent().name).begins_with("@"):
				nm = String(n.get_parent().name) + "/" + nm
			var ab: AABB = n.global_transform * n.mesh.get_aabb()
			if ab.size.x > 60.0 or ab.size.z > 60.0:
				continue    # terrain, water, mountains
			# Judge by the edges, not the centre: the keep towers are centred on the wall line but
			# stand out past it.
			if not (_outdoor(ab.position.x, ab.position.z) or _outdoor(ab.end.x, ab.end.z) \
					or _outdoor(ab.position.x, ab.end.z) or _outdoor(ab.end.x, ab.position.z)):
				continue
			_paint(n.mesh.get_faces(), n.global_transform, nm)
	# tree trunks count as seen
	for y in wd.H:
		for x in wd.W:
			if wd.gt(x, y) == 3 and not wd.tree_wall(x, y):
				var tp: Vector2 = wd.tree_pos(x, y)
				for j in range(-7, 8):
					for i in range(-7, 8):
						var cx := int(tp.x / RES) + i
						var cz := int(tp.y / RES) + j
						if cx >= 0 and cz >= 0 and cx < gw and cz < gh and Vector2(i, j).length() * RES <= wd.trunk_r(x, y):
							vis[cz * gw + cx] = -1
	var inv := PackedByteArray()
	var thru := PackedByteArray()
	inv.resize(gw * gh)
	thru.resize(gw * gh)
	for j in gh:
		for i in gw:
			var x := (i + 0.5) * RES
			var z := (j + 0.5) * RES
			if not _outdoor(x, z) or wd.tree_wall(int(x / wd.C), int(z / wd.C)):
				continue
			var k := j * gw + i
			if wd.tile_at(x, z) == 7:
				continue    # the bridge deck is walked on, not into
			var free: bool = wd.walkable(x, z, 0.01)
			if not free and _edge(i, j):
				var seen := false
				for b in range(-NEAR, NEAR + 1):
					for a in range(-NEAR, NEAR + 1):
						var ii := i + a
						var jj := j + b
						if ii >= 0 and jj >= 0 and ii < gw and jj < gh and vis[jj * gw + ii] != 0:
							seen = true
				if not seen:
					inv[k] = 1
			elif vis[k] > 0 and wd.walkable(x, z, PR) and _deep(i, j):
				# The player's middle can stand inside what is drawn there.
				thru[k] = 1
	print("[audit] built in %d ms" % (Time.get_ticks_msec() - t0))
	var a := _report(inv, "invisible wall", false)
	var b2 := _report(thru, "walk-through", true)
	_picture(inv, thru)
	print("[audit] %d invisible-wall patches, %d walk-through patches" % [a, b2])
	quit(0 if a == 0 and b2 == 0 else 1)


## A drawn spot well inside the piece (not on its rim), so brushing an edge doesn't count.
func _deep(i: int, j: int) -> bool:
	for b in range(-1, 2):
		for a in range(-1, 2):
			var ii := i + a
			var jj := j + b
			if ii < 0 or jj < 0 or ii >= gw or jj >= gh or vis[jj * gw + ii] == 0:
				return false
	return true


## A blocked spot only matters where the player can stand right next to it.
func _edge(i: int, j: int) -> bool:
	for b in range(-3, 4):
		for a in range(-3, 4):
			var x := (i + a + 0.5) * RES
			var z := (j + b + 0.5) * RES
			if wd.walkable(x, z, 0.01):
				return true
	return false


## Rasterises the part of each triangle that sits at body height onto the ground grid.
func _paint(faces: PackedVector3Array, xf: Transform3D, label: String) -> void:
	var idx := sources.size()
	sources.append(label)
	var hit := false
	for t in range(0, faces.size(), 3):
		var a: Vector3 = xf * faces[t]
		var b: Vector3 = xf * faces[t + 1]
		var c: Vector3 = xf * faces[t + 2]
		if not (_outdoor(a.x, a.z) or _outdoor(b.x, b.z) or _outdoor(c.x, c.z)):
			continue
		var cen := (a + b + c) / 3.0
		var g: float = wd.floor_y(cen.x, cen.z)
		# Only the part of the triangle at body height (knee to head) counts.
		var poly := _clip([a, b, c], g + 0.45, true)
		poly = _clip(poly, g + 1.7, false)
		if poly.size() < 3:
			continue
		for q in range(1, poly.size() - 1):
			if _raster(poly[0], poly[q], poly[q + 1], idx):
				hit = true
	if not hit:
		sources[idx] = ""


## Keeps the part of a polygon above (keep_above) or below the height lvl.
func _clip(poly: Array, lvl: float, keep_above: bool) -> Array:
	var out: Array = []
	var n := poly.size()
	for i in n:
		var p: Vector3 = poly[i]
		var q: Vector3 = poly[(i + 1) % n]
		var pin := (p.y >= lvl) == keep_above
		var qin := (q.y >= lvl) == keep_above
		if pin:
			out.append(p)
		if pin != qin:
			var t := (lvl - p.y) / (q.y - p.y)
			out.append(p.lerp(q, t))
	return out


func _raster(a: Vector3, b: Vector3, c: Vector3, idx: int) -> bool:
	var hit := false
	var x0 := int(floor(minf(a.x, minf(b.x, c.x)) / RES))
	var x1 := int(floor(maxf(a.x, maxf(b.x, c.x)) / RES))
	var z0 := int(floor(minf(a.z, minf(b.z, c.z)) / RES))
	var z1 := int(floor(maxf(a.z, maxf(b.z, c.z)) / RES))
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	var c2 := Vector2(c.x, c.z)
	var area := (b2 - a2).cross(c2 - a2)
	# An upright face is only a sliver from above and can slip between grid points, so slivers are
	# drawn as a line about one cell wide.
	var longest := maxf(a2.distance_to(b2), maxf(b2.distance_to(c2), c2.distance_to(a2)))
	var sliver := absf(area) < longest * RES
	for j in range(maxi(z0, 0), mini(z1, gh - 1) + 1):
		for i in range(maxi(x0, 0), mini(x1, gw - 1) + 1):
			var p := Vector2((i + 0.5) * RES, (j + 0.5) * RES)
			var inside := false
			# (thinner than 1 cm, rounding decides what is inside, and a slanting wall would fill its whole box)
			if absf(area) > longest * 0.01:
				var w0 := (b2 - p).cross(c2 - p) / area
				var w1 := (c2 - p).cross(a2 - p) / area
				inside = w0 >= -0.15 and w1 >= -0.15 and (1.0 - w0 - w1) >= -0.15
			if sliver and not inside:
				for e in [[a2, b2], [b2, c2], [c2, a2]]:
					if p.distance_to(Geometry2D.get_closest_point_to_segment(p, e[0], e[1])) <= RES * 0.71:
						inside = true
			if inside or (x1 - x0 <= 1 and z1 - z0 <= 1):
				vis[j * gw + i] = idx + 1
				hit = true
	return hit


func _report(mask: PackedByteArray, what: String, named: bool) -> int:
	var seen := PackedByteArray()
	seen.resize(mask.size())
	var out: Array = []
	for k in mask.size():
		if mask[k] == 0 or seen[k] == 1:
			continue
		var q := PackedInt32Array([k])
		seen[k] = 1
		var h := 0
		var names := {}
		var tiles := {}
		var sx := 0.0
		var sz := 0.0
		while h < q.size():
			var c := q[h]
			h += 1
			var i := c % gw
			var j := c / gw
			sx += i
			sz += j
			tiles[wd.tile_at((i + 0.5) * RES, (j + 0.5) * RES)] = true
			if named and vis[c] > 0:
				names[sources[vis[c] - 1]] = true
			for o in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
				var ni: int = i + o[0]
				var nj: int = j + o[1]
				if ni < 0 or nj < 0 or ni >= gw or nj >= gh:
					continue
				var nk := nj * gw + ni
				if mask[nk] == 1 and seen[nk] == 0:
					seen[nk] = 1
					q.append(nk)
		var area := q.size() * RES * RES
		if area < 0.25:
			continue
		out.append([area, sx / q.size() * RES / wd.C, sz / q.size() * RES / wd.C, tiles.keys(), names.keys()])
	out.sort_custom(func(x, y): return x[0] > y[0])
	print("[audit] %s: %d patches" % [what, out.size()])
	for o in out.slice(0, 60):
		print("[%s] %.1f m2 at tile %.1f,%.1f tiles %s %s" % [what, o[0], o[1], o[2], str(o[3]), str(o[4]).left(160)])
	return out.size()


func _picture(inv: PackedByteArray, thru: PackedByteArray) -> void:
	var sc := 2
	var w := int(wd.W * wd.C * sc)
	var h := int(wd.H * wd.C * sc)
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var cols := {0: Color("#5d8a3a"), 1: Color("#b59a6a"), 2: Color("#3c6fa8"), 3: Color("#3d6a2c"), 4: Color("#444"), 6: Color("#7a5a3a"), 7: Color("#9a8a70"), 8: Color("#c9b98a"), 9: Color("#8a8a8a"), 10: Color("#a89a80")}
	for y in h:
		for x in w:
			var wx := (x + 0.5) / sc
			var wz := (y + 0.5) / sc
			var k := int(wz / RES) * gw + int(wx / RES)
			var c: Color = cols.get(wd.tile_at(wx, wz), Color.BLACK)
			if vis[k] != 0:
				c = Color("#f0f0e0")
			if inv[k] == 1:
				c = Color("#ff00ff")
			elif thru[k] == 1:
				c = Color("#00e0ff")
			img.set_pixel(x, y, c)
	img.save_png("user://collision_audit.png")
	print("[audit] picture: ", ProjectSettings.globalize_path("user://collision_audit.png"))
