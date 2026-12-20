extends SceneTree
## Traversal check for the outdoor zone (loads the game scene, about a minute):
##   godot --headless --path . --script res://tests/traversal_scan.gd
## 1. Samples walkability every 0.25 m at the player's radius and floods out from the spawn.
##    Reports open pockets the player can't reach (trapped spots) and any key place that is cut off.
## 2. Walks a simulated player, with the game's own sliding movement, along a shortest path from the
##    keep gate to every landmark, the farm, the barrow door and every creature spawn, and reports
##    where it snags (stops making progress) on the way.
## Writes a picture of the map to user://traversal_map.png (red = open but unreachable,
## orange dots = snags). Exit code 0 when nothing is cut off and no walk snags.

const RES := 0.25
const PR := 0.35            # main.gd PLAYER_R
const RUN := 7.5
const DT := 1.0 / 60.0

var wd
var gw := 0
var gh := 0
var walk := PackedByteArray()
var reach := PackedByteArray()
var fails: Array = []


var main_node
var frames := 0


## Loads the real game scene so the rocks, fences and props register the shapes they block with.
func _initialize() -> void:
	main_node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main_node)


func _process(_d: float) -> bool:
	frames += 1
	if frames == 3:
		_scan()
	return false


func _scan() -> void:
	var t0 := Time.get_ticks_msec()
	wd = main_node.wd
	if wd == null or main_node.wb == null or wd.obs.is_empty():
		print("[scan] FAILED: the game scene did not build (see errors above)")
		quit(2)
		return
	gw = int(wd.W * wd.C / RES)
	gh = int(wd.H * wd.C / RES)
	walk.resize(gw * gh)
	for j in gh:
		for i in gw:
			walk[j * gw + i] = 1 if wd.walkable((i + 0.5) * RES, (j + 0.5) * RES, PR) else 0
	var sp: Array = wd.d["spawn"]
	var s0: Vector3 = wd.tw(float(sp[0]), float(sp[1]))
	var start := _cell(s0.x, s0.z)
	if walk[start] == 0:
		var fs: Vector2 = wd.free_spot(s0.x, s0.z, PR)
		start = _cell(fs.x, fs.y)
	_flood(start)
	var open := 0
	var got := 0
	for k in walk.size():
		if walk[k] == 1:
			open += 1
			if reach[k] == 1:
				got += 1
	print("[scan] open cells %d, reachable from spawn %d (%.1f%%)" % [open, got, 100.0 * got / maxf(1, open)])
	_pockets()

	# Places a player should be able to walk to from the keep gate.
	var gate: Array = wd.d["fort"]["gate"]
	var from: Vector3 = wd.tw((float(gate[0]) + float(gate[1])) / 2.0, float(wd.G1) + 2.0)
	var goals: Array = []
	for l in wd.landmarks:
		goals.append([str(l["name"]), float(l["x"]), float(l["y"])])
	var fm: Dictionary = wd.d.get("farm", {})
	if not fm.is_empty():
		goals.append(["Farm pen gate", float(fm["pen"]["gate"][0]), float(fm["pen"]["gate"][1]) + 1.0])
		goals.append(["Farm field", (float(fm["field"]["x0"]) + float(fm["field"]["x1"])) / 2.0, float(fm["field"]["y0"]) - 1.0])
	if wd.has_crypt():
		var ot: Array = wd.cr["entrance"]["outside_tile"]
		goals.append(["Barrow door", float(ot[0]), float(ot[1])])
	var ed: Dictionary = wd.load_json("res://data/enemies.json")
	for t in ed.get("spawns", {}):
		var i := 0
		for p in ed["spawns"][t]:
			goals.append(["%s spawn %d" % [t, i], float(p[0]), float(p[1])])
			i += 1
	var snags := 0
	var cut := 0
	for g in goals:
		var q: Vector3 = wd.tw(g[1], g[2])
		var fs2: Vector2 = wd.free_spot(q.x, q.z, PR)
		var c := _cell(fs2.x, fs2.y)
		if walk[c] == 0 or reach[c] == 0:
			print("[cut] %s at tile %.0f,%.0f can't be reached" % [g[0], g[1], g[2]])
			cut += 1
			fails.append(Vector2(fs2.x, fs2.y))
			continue
		var path := _astar(_cell(from.x, from.z), c)
		if path.is_empty():
			print("[cut] no path to %s" % g[0])
			cut += 1
			continue
		var res := _walk(from, path)
		if res != Vector2.INF:
			snags += 1
			fails.append(res)
			print("[snag] walking to %s: stuck at tile %.1f,%.1f" % [g[0], res.x / wd.C, res.y / wd.C])
	print("[scan] %d destinations, %d cut off, %d snags (%d ms)" % [goals.size(), cut, snags, Time.get_ticks_msec() - t0])
	_picture()
	quit(0 if cut == 0 and snags == 0 else 1)


func _cell(x: float, z: float) -> int:
	return clampi(int(z / RES), 0, gh - 1) * gw + clampi(int(x / RES), 0, gw - 1)


func _flood(start: int) -> void:
	reach.resize(gw * gh)
	reach.fill(0)
	var q := PackedInt32Array([start])
	reach[start] = 1
	var h := 0
	while h < q.size():
		var k := q[h]
		h += 1
		var i := k % gw
		var j := k / gw
		for o in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
			var ni: int = i + o[0]
			var nj: int = j + o[1]
			if ni < 0 or nj < 0 or ni >= gw or nj >= gh:
				continue
			var nk := nj * gw + ni
			if walk[nk] == 1 and reach[nk] == 0:
				reach[nk] = 1
				q.append(nk)


## Open areas the player can't get into, biggest first. Small specks (under 1 square metre)
## are gaps between trunks nobody notices; bigger ones are real trapped pockets.
func _pockets() -> void:
	var seen := reach.duplicate()
	var found: Array = []
	for k in walk.size():
		if walk[k] == 0 or seen[k] == 1:
			continue
		var q := PackedInt32Array([k])
		seen[k] = 1
		var h := 0
		var sx := 0.0
		var sz := 0.0
		while h < q.size():
			var c := q[h]
			h += 1
			var i := c % gw
			var j := c / gw
			sx += i
			sz += j
			for o in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
				var ni: int = i + o[0]
				var nj: int = j + o[1]
				if ni < 0 or nj < 0 or ni >= gw or nj >= gh:
					continue
				var nk := nj * gw + ni
				if walk[nk] == 1 and seen[nk] == 0:
					seen[nk] = 1
					q.append(nk)
		var area := q.size() * RES * RES
		if area >= 1.0:
			found.append([area, sx / q.size() * RES / wd.C, sz / q.size() * RES / wd.C])
	found.sort_custom(func(a, b): return a[0] > b[0])
	print("[scan] %d unreachable open pockets of 1 m2 or more" % found.size())
	for f in found.slice(0, 25):
		print("[pocket] %.1f m2 around tile %.0f,%.0f" % f)


func _astar(a: int, b: int) -> PackedInt32Array:
	var came := {}
	var g := {a: 0.0}
	var hk := PackedFloat32Array([0.0])
	var hv := PackedInt32Array([a])
	var closed := {}
	var bi := b % gw
	var bj := b / gw
	while hv.size() > 0:
		var cur: int = hv[0]
		# pop the heap
		var lk := hk[hk.size() - 1]
		var lv := hv[hv.size() - 1]
		hk.resize(hk.size() - 1)
		hv.resize(hv.size() - 1)
		if hv.size() > 0:
			var i := 0
			while true:
				var l := i * 2 + 1
				if l >= hv.size():
					break
				var m := l
				if l + 1 < hv.size() and hk[l + 1] < hk[l]:
					m = l + 1
				if hk[m] >= lk:
					break
				hk[i] = hk[m]
				hv[i] = hv[m]
				i = m
			hk[i] = lk
			hv[i] = lv
		if closed.has(cur):
			continue
		closed[cur] = true
		if cur == b:
			var p := PackedInt32Array([b])
			while came.has(cur):
				cur = came[cur]
				p.append(cur)
			p.reverse()
			return p
		var ci := cur % gw
		var cj := cur / gw
		for o in [[1, 0, 1.0], [-1, 0, 1.0], [0, 1, 1.0], [0, -1, 1.0], [1, 1, 1.414], [1, -1, 1.414], [-1, 1, 1.414], [-1, -1, 1.414]]:
			var ni: int = ci + o[0]
			var nj: int = cj + o[1]
			if ni < 0 or nj < 0 or ni >= gw or nj >= gh:
				continue
			var nk := nj * gw + ni
			if walk[nk] == 0 or walk[cj * gw + ni] == 0 or walk[nj * gw + ci] == 0:
				continue
			var ng: float = g[cur] + float(o[2])
			if ng < g.get(nk, INF):
				g[nk] = ng
				came[nk] = cur
				# push onto the heap
				var f := ng + Vector2(ni - bi, nj - bj).length()
				hk.append(f)
				hv.append(nk)
				var i2 := hv.size() - 1
				while i2 > 0:
					var pi := (i2 - 1) / 2
					if hk[pi] <= f:
						break
					hk[i2] = hk[pi]
					hv[i2] = hv[pi]
					i2 = pi
				hk[i2] = f
				hv[i2] = nk
	return PackedInt32Array()


## Follows the path the way a player holding a direction key would: aim at a point a few metres
## ahead on the path, move with the game's sliding rule (x then z). Returns where it stalled,
## or Vector2.INF when it got there.
func _walk(from: Vector3, path: PackedInt32Array) -> Vector2:
	var pts: Array = []
	for k in path:
		pts.append(Vector2((k % gw + 0.5) * RES, (k / gw + 0.5) * RES))
	var p := Vector2(from.x, from.z)
	var idx := 0
	var best := INF
	var still := 0.0
	var last := p
	var side := 1.0
	for step in 60 * 600:
		while idx < pts.size() - 1 and p.distance_to(pts[idx]) < 2.0:
			idx += 1
		var tgt: Vector2 = pts[idx]
		if idx == pts.size() - 1 and p.distance_to(tgt) < 0.5:
			return Vector2.INF
		var dir := (tgt - p).normalized() * RUN * DT
		var q: Vector3 = wd.slide(p.x, p.y, dir.x, dir.y, PR, side)
		p = Vector2(q.x, q.y)
		side = q.z
		var left := float(pts.size() - idx) + p.distance_to(tgt)
		if left < best - 0.01:
			best = left
			still = 0.0
		else:
			still += DT
		if still > 1.5:
			return p
	return p


func _picture() -> void:
	var sc := 2   # pixels per metre
	var w := int(wd.W * wd.C * sc)
	var h := int(wd.H * wd.C * sc)
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var cols := {0: Color("#5d8a3a"), 1: Color("#b59a6a"), 2: Color("#3c6fa8"), 3: Color("#244a1c"), 4: Color("#444"), 5: Color("#777"), 6: Color("#7a5a3a"), 7: Color("#9a8a70"), 8: Color("#c9b98a"), 9: Color("#8a8a8a"), 10: Color("#a89a80")}
	for y in h:
		for x in w:
			var wx := (x + 0.5) / sc
			var wz := (y + 0.5) / sc
			var c: Color = cols.get(wd.tile_at(wx, wz), Color.BLACK)
			var k := _cell(wx, wz)
			if walk[k] == 0:
				c = c.darkened(0.55)
			elif reach[k] == 0:
				c = Color("#e0301e")
			img.set_pixel(x, y, c)
	for f in fails:
		for dy in range(-4, 5):
			for dx in range(-4, 5):
				var px := int(f.x * sc) + dx
				var py := int(f.y * sc) + dy
				if px >= 0 and py >= 0 and px < w and py < h and dx * dx + dy * dy <= 16:
					img.set_pixel(px, py, Color("#ff9a00"))
	img.save_png("user://traversal_map.png")
	print("[scan] map picture: ", ProjectSettings.globalize_path("user://traversal_map.png"))
