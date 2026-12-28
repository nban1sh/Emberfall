## Deep-crypt thread, Dec 20: the crypt as caverns. Nick found the square rooms and corridors dark,
## boxy and "Doom 3D", so each level's shell is now one organic cave around its walkable tiles:
## rough rock walls that follow a smoothed outline of the floor (no straight tile edges), a talus foot,
## a cove that curls into a domed ceiling which rises higher the further you are from rock, and
## natural rock columns where the map has a small island of rock (old pillars included).
## The walkable tiles (world_data cmap) are unchanged, so movement, monsters and the camera work as
## before; only what you see is reshaped.
##
## compute() reads only world_data's crypt map, so crypt_builder can run it on a worker thread.
extends RefCounted

const R := 0.5          # metres per cell of the fine grid
const SUB := 4          # fine cells per 2 m tile
const PAD := 3          # tiles of rock kept round the level
const ROW := 0.32       # metres between rows of a wall
const SHINE := 0.28      # how bright the stone is right beside a hidden wall's crack, against the crack itself

# Per look: blur (m), outline threshold, wall height above the floor (m), how high the dome rises,
# how far it takes to rise, wall roughness, outline wobble, how far the ground sweeps up into the rock (m).
const LOOKS := {
	"barrow": {"big": 0.14, "sigma": 1.05, "iso": 0.42, "wall_h": 5.8, "dome": 3.6, "dome_r": 8.0, "amp": 0.13, "wobble": 0.08, "freq": 0.32, "sweep": 0.5},
	"gaol": {"big": 0.08, "sigma": 0.62, "iso": 0.45, "wall_h": 5.7, "dome": 2.4, "dome_r": 6.0, "amp": 0.09, "wobble": 0.06, "freq": 0.5, "sweep": 0.28},
	"deep": {"big": 1.1, "sigma": 1.35, "iso": 0.40, "wall_h": 5.9, "dome": 6.5, "dome_r": 11.0, "amp": 0.7, "wobble": 0.22, "freq": 0.26, "sweep": 0.55},
	"vault": {"big": 0.25, "sigma": 1.0, "iso": 0.42, "wall_h": 6.0, "dome": 5.5, "dome_r": 10.0, "amp": 0.14, "wobble": 0.08, "freq": 0.2, "sweep": 0.4},
	"court": {"big": 0.25, "sigma": 1.15, "iso": 0.41, "wall_h": 6.4, "dome": 7.0, "dome_r": 11.0, "amp": 0.15, "wobble": 0.08, "freq": 0.22, "sweep": 0.65},
}

# Where people have built, a lone island is a pillar of cut stone (crypt_decor.gd stands it there), not a column of rock.
const BUILT := ["barrow", "gaol", "vault", "court"]

var bays: Array = []                   # vaulted rooms: {"rect": Rect2, "xs", "zs": [world lines], "rise"}
var pillars: Array = []                # Vector2 world xz
var wd
var look := {}
var th := "barrow"
var y0 := -40.0
var nx := 0
var ny := 0
var ox := 0.0           # world x, z of fine cell (0, 0)'s corner
var oz := 0.0
var tx0 := 0            # crypt tile at fine cell (0, 0)
var mask := PackedFloat32Array()     # 1 floor (or small rock island), 0 rock
var f := PackedFloat32Array()        # blurred mask - threshold: > 0 open, < 0 rock
var dist := PackedFloat32Array()     # metres to the nearest rock
var foot := PackedFloat32Array()     # metres to the nearest rock or column: what the ground is shaded by
var island := PackedByteArray()      # 1 where a small island of rock stands (drawn as a column)
# How far compute() has come, for the travel bar: 0 to 1 for the outline, the walls, and the ceiling and floor.
static var hurried := 0   # how many floors a player is waiting for: the ones made ahead of time stand aside
var in_hurry := false
var did_shape := 0.0
var did_walls := 0.0
var did_ceiling := 0.0
var whole := false                    # build walls as one mesh, not one for each 16 m
var homes: Array = []         # [middle, metres] of each safe camp here (barrow.json camps)
var calm: Array = []                  # [Vector2 world xz, radius]: keep walls plain here (stairs, portal)
var doors: Array = []                 # [Vector2 world xz of a doorway on the wall's face, Vector2 into the rock]: left open for its stair
var nz: FastNoiseLite                 # wall roughness
var nw: FastNoiseLite                 # outline wobble
var nc: FastNoiseLite                 # ceiling
var nb: FastNoiseLite                 # big bulges and hollows in the walls


func _idx(i: int, j: int) -> int:
	return j * nx + i


## Meshes for crypt tiles x_from..x_to-1 in look th: [{"kind": "wall"|"ceil"|"floor", "mesh": ArrayMesh}].
## calm_points: Vector3s (world) where something sits against a wall; the rock stays plain near them.
## hurry: someone is waiting for it, so the ceiling is worked out beside the walls on another thread.
func compute(wd_ref, x_from: int, x_to: int, look_name: String, floor_y: float, calm_points: Array, hurry := false) -> Array:
	in_hurry = hurry
	wd = wd_ref
	th = look_name if LOOKS.has(look_name) else "barrow"
	look = LOOKS[th]
	y0 = floor_y
	for p in calm_points:
		var v: Vector3 = p
		calm.append(Vector2(v.x, v.z))
	homes = wd.camp_grounds(x_from, x_to)
	_noise()
	_grid(x_from, x_to)
	_blur()
	did_shape = 0.6
	_distance()
	_foot_distance()
	if BUILT.has(th):
		_bays(x_from, x_to)
	did_shape = 1.0
	var out: Array = []
	if hurry:
		var top := []
		var task := WorkerThreadPool.add_task(func(): top.append_array(_ceiling_and_floor()), true)
		out += _walls()
		WorkerThreadPool.wait_for_task_completion(task)
		out += top
	else:
		out += _walls()
		out += _ceiling_and_floor()
	out += _columns()
	if BUILT.has(th):
		out += _ribs(x_from, x_to)
	for s in wd.secrets:
		if float(s["neck"][0]) >= x_from and float(s["neck"][0]) < x_to:
			out += _hidden_wall(s)
	out.append(_core())
	# the worked-out shape itself, so crypt_decor.gd can stand things against the rock
	out.append({"kind": "cave", "cave": self})
	return out


func _noise() -> void:
	nz = FastNoiseLite.new()
	nz.seed = 4111
	nz.frequency = float(look["freq"])
	nz.fractal_octaves = 4
	nz.fractal_type = FastNoiseLite.FRACTAL_RIDGED if th == "deep" else FastNoiseLite.FRACTAL_FBM
	nw = FastNoiseLite.new()
	nw.seed = 977
	nw.frequency = 0.11
	nw.fractal_octaves = 2
	nb = FastNoiseLite.new()
	nb.seed = 5531
	nb.frequency = 0.07
	nb.fractal_octaves = 2
	nc = FastNoiseLite.new()
	nc.seed = 3133
	nc.frequency = 0.16
	nc.fractal_octaves = 3
	nc.fractal_type = FastNoiseLite.FRACTAL_RIDGED


func _grid(x_from: int, x_to: int) -> void:
	tx0 = x_from - PAD
	var ty0 := -PAD
	nx = (x_to - x_from + PAD * 2) * SUB
	ny = (int(wd.CH) + PAD * 2) * SUB
	var c0: Vector3 = wd.ct(float(tx0), float(ty0))
	ox = c0.x - wd.C * 0.5
	oz = c0.z - wd.C * 0.5
	var tw := x_to - x_from + PAD * 2
	var th_ := int(wd.CH) + PAD * 2
	# tile map: 1 floor, 0 rock; rock pieces of 6 tiles or fewer with floor all round are islands
	var tiles := PackedByteArray()
	tiles.resize(tw * th_)
	for ty in th_:
		for tx in tw:
			var gx := tx0 + tx
			var gy := ty0 + ty
			var inside := gx >= x_from and gx < x_to
			tiles[ty * tw + tx] = 1 if inside and wd.crypt_floor(gx, gy) else 0
	var isl := PackedByteArray()
	isl.resize(tw * th_)
	var seen := PackedByteArray()
	seen.resize(tw * th_)
	for s in tw * th_:
		if tiles[s] == 1 or seen[s] == 1:
			continue
		var comp: Array = [s]
		seen[s] = 1
		var k := 0
		var edge := false
		while k < comp.size() and comp.size() <= 7:
			var c: int = comp[k]
			k += 1
			var cx := c % tw
			var cy := c / tw
			if cx == 0 or cy == 0 or cx == tw - 1 or cy == th_ - 1:
				edge = true
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var qx: int = cx + d.x
				var qy: int = cy + d.y
				if qx < 0 or qy < 0 or qx >= tw or qy >= th_:
					continue
				var q := qy * tw + qx
				if tiles[q] == 0 and seen[q] == 0:
					seen[q] = 1
					comp.append(q)
		if not edge and comp.size() <= 6:
			for c in comp:
				isl[c] = 1
		elif comp.size() > 6:
			# a big piece: mark the rest of it seen so it isn't walked again from each tile
			while k < comp.size():
				var c: int = comp[k]
				k += 1
				var cx := c % tw
				var cy := c / tw
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var qx: int = cx + d.x
					var qy: int = cy + d.y
					if qx < 0 or qy < 0 or qx >= tw or qy >= th_:
						continue
					var q := qy * tw + qx
					if tiles[q] == 0 and seen[q] == 0:
						seen[q] = 1
						comp.append(q)
	mask.resize(nx * ny)
	island.resize(nx * ny)
	for j in ny:
		for i in nx:
			var t := (j / SUB) * tw + (i / SUB)
			var open := tiles[t] == 1 or isl[t] == 1
			mask[_idx(i, j)] = 1.0 if open else 0.0
			island[_idx(i, j)] = isl[t]


func _blur() -> void:
	f.resize(nx * ny)
	_blur_part(mask, Rect2i(0, 0, nx, ny))


static var _hurry_lock := Mutex.new()


static func hurry_by(n: int) -> void:
	_hurry_lock.lock()
	hurried += n
	_hurry_lock.unlock()


func _stand_aside() -> void:
	while hurried > 0 and not in_hurry:
		OS.delay_msec(20)


## How much of compute() is done, 0 to 1. Safe to ask from another thread.
func progress() -> float:
	return did_shape * 0.25 + did_walls * 0.3 + did_ceiling * 0.45


## Works out f from a map of open cells m, inside the cells of box.
func _blur_part(m: PackedFloat32Array, box: Rect2i) -> void:
	var s := float(look["sigma"]) / R
	var rad := int(ceil(s * 2.5))
	var k := PackedFloat32Array()
	var tot := 0.0
	for o in range(-rad, rad + 1):
		var w := exp(-0.5 * float(o * o) / (s * s))
		k.append(w)
		tot += w
	for o in k.size():
		k[o] /= tot
	var wide := k.size()
	var tmp := PackedFloat32Array()
	tmp.resize(nx * ny)
	for j in range(maxi(box.position.y - rad, 0), mini(box.end.y + rad, ny)):
		_stand_aside()
		for i in range(box.position.x, box.end.x):
			var a := 0.0
			if i >= rad and i < nx - rad:   # written out in full: this runs millions of times
				var q := j * nx + i - rad
				for o in wide:
					a += m[q + o] * k[o]
			else:
				for o in range(-rad, rad + 1):
					var ii := clampi(i + o, 0, nx - 1)
					a += m[_idx(ii, j)] * k[o + rad]
			tmp[j * nx + i] = a
	var iso := float(look["iso"])
	var wob := float(look["wobble"])
	for j in range(box.position.y, box.end.y):
		for i in range(box.position.x, box.end.x):
			var a := 0.0
			if j >= rad and j < ny - rad:
				var q := (j - rad) * nx + i
				for o in wide:
					a += tmp[q + o * nx] * k[o]
			else:
				for o in range(-rad, rad + 1):
					var jj := clampi(j + o, 0, ny - 1)
					a += tmp[_idx(i, jj)] * k[o + rad]
			var p := _pt(i, j)
			f[_idx(i, j)] = a - iso + wob * nw.get_noise_2d(p.x, p.y) * _calm(p)
	# the level's own tiles never show rock where you walk: keep every walkable cell open
	for j in range(box.position.y, box.end.y):
		for i in range(box.position.x, box.end.x):
			var q := _idx(i, j)
			if m[q] > 0.5 and island[q] == 0:
				var inner := true
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var ii: int = i + d.x
					var jj: int = j + d.y
					if ii < 0 or jj < 0 or ii >= nx or jj >= ny or m[_idx(ii, jj)] < 0.5:
						inner = false
				if inner:
					f[q] = maxf(f[q], 0.08)
	# and rock stays rock: a wall one tile thick would otherwise blur away, leaving holes that can be
	# seen through but not walked through
	for j in range(box.position.y, box.end.y):
		for i in range(box.position.x, box.end.x):
			var q := _idx(i, j)
			if m[q] < 0.5 and _all_rock(m, i, j):
				f[q] = minf(f[q], -0.08)
	# where two rock tiles meet only at a corner, with floor in the other two, the rock joins up: nobody
	# can squeeze through there, so nobody should see through either
	for j in range(box.position.y + posmod(SUB - 1 - box.position.y, SUB), mini(box.end.y, ny - 1), SUB):
		for i in range(box.position.x + posmod(SUB - 1 - box.position.x, SUB), mini(box.end.x, nx - 1), SUB):
			var a := _idx(i, j)
			var b := _idx(i + 1, j)
			var c := _idx(i + 1, j + 1)
			var d := _idx(i, j + 1)
			var rock_ac := m[a] < 0.5 and m[c] < 0.5 and m[b] > 0.5 and m[d] > 0.5
			var rock_bd := m[b] < 0.5 and m[d] < 0.5 and m[a] > 0.5 and m[c] > 0.5
			if rock_ac:
				var low := minf(-0.04, -maxf(f[b], f[d]) - 0.04)
				f[a] = minf(f[a], low)
				f[c] = minf(f[c], low)
			elif rock_bd:
				var low := minf(-0.04, -maxf(f[a], f[c]) - 0.04)
				f[b] = minf(f[b], low)
				f[d] = minf(f[d], low)


## Whether the cell and the four beside it are all rock in m.
func _all_rock(m: PackedFloat32Array, i: int, j: int) -> bool:
	return (i == 0 or m[_idx(i - 1, j)] < 0.5) and (i == nx - 1 or m[_idx(i + 1, j)] < 0.5) \
			and (j == 0 or m[_idx(i, j - 1)] < 0.5) and (j == ny - 1 or m[_idx(i, j + 1)] < 0.5)


## Metres to the nearest rock (chamfer distance over the fine grid; islands count as open).
func _distance() -> void:
	dist.resize(nx * ny)
	var big := 1e6
	for q in nx * ny:
		dist[q] = big if f[q] > 0.0 else 0.0
	var d1 := R
	var d2 := R * 1.4142
	for j in ny:
		for i in nx:
			var q := _idx(i, j)
			var v := dist[q]
			if v == 0.0:
				continue
			if i > 0:
				v = minf(v, dist[q - 1] + d1)
			if j > 0:
				v = minf(v, dist[q - nx] + d1)
				if i > 0:
					v = minf(v, dist[q - nx - 1] + d2)
				if i < nx - 1:
					v = minf(v, dist[q - nx + 1] + d2)
			dist[q] = v
	for j in range(ny - 1, -1, -1):
		for i in range(nx - 1, -1, -1):
			var q := _idx(i, j)
			var v := dist[q]
			if v == 0.0:
				continue
			if i < nx - 1:
				v = minf(v, dist[q + 1] + d1)
			if j < ny - 1:
				v = minf(v, dist[q + nx] + d1)
				if i < nx - 1:
					v = minf(v, dist[q + nx + 1] + d2)
				if i > 0:
					v = minf(v, dist[q + nx - 1] + d2)
			dist[q] = v


## dist, but falling to nothing at the rock columns too, so dirt gathers round their feet as well.
func _foot_distance() -> void:
	foot = dist.duplicate()
	for t in _column_tiles():
		var c := _tile_mid(t)
		var ci := int((c.x - ox) / R)
		var cj := int((c.y - oz) / R)
		for j in range(maxi(cj - 9, 0), mini(cj + 10, ny)):
			for i in range(maxi(ci - 9, 0), mini(ci + 10, nx)):
				var q := _idx(i, j)
				foot[q] = minf(foot[q], maxf(_pt(i, j).distance_to(c) - 1.0, 0.0))


## The crypt tiles (in the fine grid's tiles) that hold a small island of rock.
func _column_tiles() -> Array:
	var out: Array = []
	for tj in ny / SUB:
		for ti in nx / SUB:
			if island[_idx(ti * SUB, tj * SUB)] != 0:
				out.append(Vector2i(ti, tj))
	return out


func _tile_mid(t: Vector2i) -> Vector2:
	return Vector2(ox + (t.x + 0.5) * SUB * R, oz + (t.y + 0.5) * SUB * R)


func _pt(i: int, j: int) -> Vector2:
	return Vector2(ox + (float(i) + 0.5) * R, oz + (float(j) + 0.5) * R)


## 1 away from anything against a wall, down to 0.15 right beside it.
func _calm(p: Vector2) -> float:
	var c := 1.0
	for q in calm:
		var d: float = (q as Vector2).distance_to(p)
		if d < 3.2:
			c = minf(c, lerpf(0.15, 1.0, clampf((d - 1.2) / 2.0, 0.0, 1.0)))
	return c


## Field value and its gradient at a world point (bilinear over the fine grid).
func _field(p: Vector2) -> Array:
	var gx := (p.x - ox) / R - 0.5
	var gz := (p.y - oz) / R - 0.5
	var i := clampi(int(floor(gx)), 0, nx - 2)
	var j := clampi(int(floor(gz)), 0, ny - 2)
	var u := clampf(gx - i, 0.0, 1.0)
	var v := clampf(gz - j, 0.0, 1.0)
	var a := f[_idx(i, j)]
	var b := f[_idx(i + 1, j)]
	var c := f[_idx(i, j + 1)]
	var d := f[_idx(i + 1, j + 1)]
	var val := lerpf(lerpf(a, b, u), lerpf(c, d, u), v)
	var dx := lerpf(b - a, d - c, v) / R
	var dz := lerpf(c - a, d - b, u) / R
	return [val, Vector2(dx, dz)]


func _dist_at(p: Vector2) -> float:
	return _sample(dist, p)


func _sample(arr: PackedFloat32Array, p: Vector2) -> float:
	var gx := (p.x - ox) / R - 0.5
	var gz := (p.y - oz) / R - 0.5
	var i := clampi(int(floor(gx)), 0, nx - 2)
	var j := clampi(int(floor(gz)), 0, ny - 2)
	var u := clampf(gx - i, 0.0, 1.0)
	var v := clampf(gz - j, 0.0, 1.0)
	return lerpf(lerpf(arr[_idx(i, j)], arr[_idx(i + 1, j)], u), lerpf(arr[_idx(i, j + 1)], arr[_idx(i + 1, j + 1)], u), v)


## Vertex colour of the ground at a point. rgb: darker against the rock. a: 0 at the foot of the rock,
## 1 out in the open (crypt_ground.gdshaderinc drifts dirt by it). The foot of a wall takes the same.
func _ground_col(p: Vector2, fv: float, away_m: float) -> Color:
	var sh := clampf(0.8 + nw.get_noise_2d(p.x * 3.0, p.y * 3.0) * 0.3, 0.5, 1.0) * lerpf(0.6, 1.0, clampf((fv + 0.1) / 0.25, 0.0, 1.0))
	var open := clampf((away_m - 0.3) / 2.4, 0.0, 1.0)
	for q in homes:       # a camp's floor is trodden earth from wall to wall
		open *= smoothstep(-3.0, 1.0, p.distance_to(q[0]) - float(q[1]))
	return Color(sh, sh * 0.97, sh * 0.94, open)


## Heights of the rows of a wall that ends at top: close together at the foot, where the ground
## sweeps up into it, and ROW apart above.
func _heights(top: float) -> Array:
	var hs: Array = [-0.08, 0.0, 0.04, 0.11, 0.22, 0.4, 0.65, 0.95]
	var near := minf(top, float(look["wall_h"]) + 2.0)
	var n := int(ceil((near - 0.95) / ROW))
	for r in range(1, n + 1):
		hs.append(0.95 + float(r) / n * (near - 0.95))
	var up := int(ceil((top - near) / 0.7))      # high up, larger steps will do
	for r in range(1, up + 1):
		hs.append(near + float(r) / up * (top - near))
	return hs


## Ceiling height above the floor at a world point.
func ceil_h(p: Vector2) -> float:
	var d := _dist_at(p)
	return _vault_h(p, d) if BUILT.has(th) else _rock_h(p, d)


## Where people have built, the roof is vaulted: rooms in bays with ribs, passages under a pointed barrel.
const SPRING := 6.45     # metres over the floor where a vault begins: clear of the camera
const BAY := 7.6         # metres, about, from one rib to the next

func _bays(x_from: int, x_to: int) -> void:
	for r in wd.cr.get("rooms", []):
		var x := float(r["x"])
		if x < x_from or x >= x_to or minf(float(r["w"]), float(r["h"])) < 3.0:
			continue
		var a: Vector3 = wd.ct(x, float(r["y"]))
		var rect := Rect2(a.x - wd.C * 0.5, a.z - wd.C * 0.5, float(r["w"]) * wd.C, float(r["h"]) * wd.C)
		var px: Array = []
		var pz: Array = []
		for q in wd.cr.get("pillars", []):
			var c: Vector3 = wd.ct(float(q[0]), float(q[1]))
			if rect.has_point(Vector2(c.x, c.z)):
				px.append(c.x)
				pz.append(c.z)
		var b := {"rect": rect, "xs": _lines(rect.position.x, rect.end.x, px), "zs": _lines(rect.position.y, rect.end.y, pz)}
		var small := 99.0
		for l in [b["xs"], b["zs"]]:
			for k in l.size() - 1:
				small = minf(small, l[k + 1] - l[k])
		b["rise"] = clampf(small * 0.45, 1.3, 3.3)
		bays.append(b)


## Bay lines from a to b, through every pillar between them.
func _lines(a: float, b: float, through: Array) -> Array:
	var stops: Array = [a, b]
	for t in through:
		if stops.all(func(s): return absf(s - t) > 3.0):
			stops.append(t)
	stops.sort()
	var out: Array = [a]
	for k in stops.size() - 1:
		var n := maxi(1, roundi((stops[k + 1] - stops[k]) / BAY))
		for i in range(1, n + 1):
			out.append(lerpf(stops[k], stops[k + 1], float(i) / n))
	return out


## The arch over a span: 1 at the crown, 0 where it springs.
static func _arch(v: float, lines: Array) -> float:
	for k in lines.size() - 1:
		if v <= lines[k + 1] or k == lines.size() - 2:
			var t := clampf(absf((v - lines[k]) / (lines[k + 1] - lines[k]) * 2.0 - 1.0), 0.0, 1.0)
			return (1.0 - t) * (1.0 + 0.55 * t)
	return 0.0


func _vault_h(p: Vector2, d: float) -> float:
	var hall := SPRING - 0.2 + 1.9 * pow(clampf(d / 3.2, 0.0, 1.0), 0.65) + float(look["dome"]) * 0.7 * smoothstep(3.0, 11.0, d)
	var h := hall
	for b in bays:
		var r: Rect2 = b["rect"]
		if not r.grow(1.0).has_point(p):
			continue
		var vault: float = SPRING + float(b["rise"]) * maxf(_arch(p.x, b["xs"]), _arch(p.y, b["zs"]))
		var out := maxf(maxf(r.position.x - p.x, p.x - r.end.x), maxf(r.position.y - p.y, p.y - r.end.y))
		h = lerpf(vault, hall, clampf(out, 0.0, 1.0))
		break
	return h + nc.get_noise_2d(p.x, p.y) * 0.08


## Caves: rock that sags in lobes between hollows, with ledges broken into it.
func _rock_h(p: Vector2, d: float) -> float:
	var open := smoothstep(0.0, float(look["dome_r"]), d)
	var rise := float(look["dome"]) * 0.6 * pow(open, 0.75)
	var low := 1.0
	for q in homes:
		low = minf(low, lerpf(0.45, 1.0, smoothstep(-3.0, 3.0, p.distance_to(q[0]) - float(q[1]))))
	var lobes := nb.get_noise_2d(p.x * 2.6, p.y * 2.6) * 2.6
	var crag := nc.get_noise_2d(p.x * 1.3, p.y * 1.3) * 1.3
	var h := float(look["wall_h"]) + 0.7 + rise * low + (lobes + crag) * smoothstep(0.4, 3.0, d)
	var step := 0.85
	var k := h / step
	h = lerpf(h, (floorf(k) + smoothstep(0.55, 1.0, k - floorf(k))) * step, 0.6)
	return maxf(h, 6.05)


func _roof_shade(p: Vector2, h: float, rough: float) -> float:
	if BUILT.has(th):     # smoke lies in the corners and thins toward the crown
		return clampf(lerpf(0.62, 0.92, clampf((h - SPRING) / 2.5, 0.0, 1.0)) + (rough - 0.78) * 0.3, 0.4, 1.0)
	return clampf(rough * 1.05 - clampf((h - 7.5) / 9.0, 0.0, 0.3), 0.4, 1.0)   # lobes catch the light, hollows keep the dark


# ---- ribs ----
func _ribs(x_from: int, x_to: int) -> Array:
	var chunks := {}
	for b in bays:
		var xs: Array = b["xs"]
		var zs: Array = b["zs"]
		for x in xs:
			for k in zs.size() - 1:
				_rib(chunks, Vector2(x, zs[k]), Vector2(x, zs[k + 1]), 0.2)
		for z in zs:
			for k in xs.size() - 1:
				_rib(chunks, Vector2(xs[k], z), Vector2(xs[k + 1], z), 0.2)
		for i in xs.size() - 1:
			for k in zs.size() - 1:
				_rib(chunks, Vector2(xs[i], zs[k]), Vector2(xs[i + 1], zs[k + 1]), 0.14)
				_rib(chunks, Vector2(xs[i + 1], zs[k]), Vector2(xs[i], zs[k + 1]), 0.14)
				_knob(chunks, Vector2(xs[i] + xs[i + 1], zs[k] + zs[k + 1]) * 0.5, [[0.45, 0.1], [0.45, -0.3], [0.3, -0.42], [0.12, -0.6], [0.0, -0.62]])
		for x in xs:
			for z in zs:
				_knob(chunks, Vector2(x, z), [[0.75, 0.5], [0.62, 0.1], [0.5, -0.1], [0.5, -0.22], [0.36, -0.3], [0.22, -0.55], [0.0, -0.66]])
	# passages: an arch across, every fourth tile, where crypt_decor.gd stands its half-pillars
	for way in [Vector2i(1, 0), Vector2i(0, 1)]:
		var side := Vector2i(way.y, way.x)
		for y in wd.CH:
			for x in range(x_from, x_to):
				var t := Vector2i(x, y)
				if posmod(x * way.x + y * way.y, 4) != 0 or not _tile(t) or _tile(t - side):
					continue
				var n := 0
				while n < 7 and _tile(t + side * n):
					n += 1
				if n > 6 or not range(n).all(func(k): return _tile(t + side * k + way) and _tile(t + side * k - way)):
					continue
				if [1, -1].any(func(o): return _tile(t - side + way * o) or _tile(t + side * n + way * o)):
					continue
				var a: Vector2 = _tile_mid(t) - Vector2(side) * float(wd.C) * 0.5
				var e: Vector2 = a + Vector2(side) * float(wd.C) * float(n)
				if bays.any(func(b): return (b["rect"] as Rect2).grow(1.2).has_point((a + e) * 0.5)):
					continue
				_rib(chunks, a, e, 0.24)
	return _commit(chunks, "rib", true)


func _tile(t: Vector2i) -> bool:
	return wd.crypt_floor(t.x, t.y)


## A stone rib along the roof from a to b.
func _rib(chunks: Dictionary, a: Vector2, b: Vector2, half: float) -> void:
	var n := maxi(4, int(a.distance_to(b) / 0.55))
	var go := (b - a).normalized()
	var s := Vector3(-go.y, 0, go.x)
	var pts: Array = []
	for k in n + 1:
		var p := a.lerp(b, float(k) / n)
		pts.append(Vector3(p.x, y0 + ceil_h(p), p.y) if _field(p)[0] > -0.3 else null)
	var deep := half * 1.7
	var shape := [[-half * 1.15, 0.22, 0.45], [-half * 1.15, -deep * 0.35, 0.75], [-half * 0.6, -deep, 1.0], [half * 0.6, -deep, 1.0], [half * 1.15, -deep * 0.35, 0.75], [half * 1.15, 0.22, 0.45]]
	var ck := Vector2i((((a + b) * 0.5) / 16.0).floor())
	var st := _chunk(chunks, ck)
	var last: Array = []
	for k in n + 1:
		if pts[k] == null:
			last = []
			continue
		var before = pts[k - 1] if k > 0 and pts[k - 1] != null else pts[k]
		var after = pts[k + 1] if k < n and pts[k + 1] != null else pts[k]
		var along: Vector3 = after - before
		var up := s.cross(along).normalized() if along.length() > 0.01 else Vector3.UP
		up *= signf(up.y) if up.y != 0.0 else 1.0
		var row: Array = []
		for q in shape:
			row.append([pts[k] + s * q[0] + up * q[1], Color(q[2], q[2] * 0.98, q[2] * 0.95)])
		if not last.is_empty():
			for m in shape.size() - 1:
				_quad(st, last[m], row[m], row[m + 1], last[m + 1], -up + s * (signf(m - 2.0) if m != 2 else 0.0) * 1.5)
		last = row


## Turned stone where ribs meet: rings of [radius, height against the roof].
func _knob(chunks: Dictionary, c: Vector2, rings: Array) -> void:
	if _field(c)[0] <= -0.8:
		return
	var st := _chunk(chunks, Vector2i((c / 16.0).floor()))
	var h := y0 + ceil_h(c)
	for r in rings.size() - 1:
		for s in 8:
			var v: Array = []
			for q in [[r, s], [r, s + 1], [r + 1, s + 1], [r + 1, s]]:
				var a := TAU * (float(q[1]) + 0.5) / 8.0
				var sh := 0.7 + 0.3 * float(q[0]) / rings.size()
				v.append([Vector3(c.x + cos(a) * rings[q[0]][0], h + rings[q[0]][1], c.y + sin(a) * rings[q[0]][0]), Color(sh, sh * 0.98, sh * 0.95)])
			var mid := TAU * (s + 1.0) / 8.0
			_quad(st, v[0], v[1], v[2], v[3], Vector3(cos(mid), -0.8, sin(mid)))


func _chunk(chunks: Dictionary, ck: Vector2i) -> SurfaceTool:
	if not chunks.has(ck):
		chunks[ck] = SurfaceTool.new()
		(chunks[ck] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
		(chunks[ck] as SurfaceTool).set_smooth_group(-1)
	return chunks[ck]


## Four [point, colour] corners, facing the side that `out` points to.
func _quad(st: SurfaceTool, a: Array, b: Array, c: Array, d: Array, out: Vector3) -> void:
	var clockwise := ((b[0] - a[0]) as Vector3).cross(c[0] - a[0]).dot(out) < 0.0
	if ((b[0] - a[0]) as Vector3).cross(c[0] - a[0]).is_zero_approx():
		clockwise = ((c[0] - a[0]) as Vector3).cross(d[0] - a[0]).dot(out) < 0.0
	for v in ([a, b, c, a, c, d] if clockwise else [a, c, b, a, d, c]):
		st.set_color(v[1])
		st.add_vertex(v[0])


# ---------------- what the rock hides ----------------
const CORE_TOP := 16.0      # metres over the floor, above every ceiling
# How many fine cells of rock lie between a wall's face and the core. The caves' walls have deep hollows.
const CORE_IN := {"deep": 3}

## The heart of the rock, as upright sheets that are never drawn: the engine leaves out whatever stands wholly
## behind them (crypt.gd turns that on). It keeps well inside the walls that are drawn, so that it never hides
## anything the walls don't. Columns, hidden rooms and doorways are left out of it.
## "map" has a 1 for each fine cell of it.
func _core() -> Dictionary:
	var rim := int(CORE_IN.get(th, 1))
	var side := PackedByteArray()     # rock for rim cells to the left and right as well
	side.resize(nx * ny)
	for j in ny:
		var run := rim                # beyond the map's edge all is rock
		for i in nx + rim:
			run = run + 1 if i >= nx or f[_idx(i, j)] < 0.0 else 0
			if i >= rim and run > 2 * rim:
				side[_idx(i - rim, j)] = 1
	var map := PackedByteArray()
	map.resize(nx * ny)
	for i in nx:
		var run := rim
		for j in ny + rim:
			run = run + 1 if j >= ny or side[_idx(i, j)] == 1 else 0
			if j >= rim and run > 2 * rim:
				map[_idx(i, j - rim)] = 1
	for d in doors:      # the stair behind a doorway is in the rock
		var c := Vector2i((((d[0] as Vector2) + (d[1] as Vector2) * 3.0 - Vector2(ox, oz)) / R).floor())
		for j in range(maxi(c.y - 11, 0), mini(c.y + 12, ny)):
			for i in range(maxi(c.x - 11, 0), mini(c.x + 12, nx)):
				map[_idx(i, j)] = 0
	var v := PackedVector3Array()
	var ix := PackedInt32Array()
	# one sheet for each straight run of its outline
	for j in range(1, ny):
		var from := -1
		for i in nx + 1:
			var edge := i < nx and map[_idx(i, j)] != map[_idx(i, j - 1)]
			if edge and from < 0:
				from = i
			elif not edge and from >= 0:
				_sheet(v, ix, Vector2(ox + from * R, oz + j * R), Vector2(ox + i * R, oz + j * R))
				from = -1
	for i in range(1, nx):
		var from := -1
		for j in ny + 1:
			var edge := j < ny and map[_idx(i, j)] != map[_idx(i - 1, j)]
			if edge and from < 0:
				from = j
			elif not edge and from >= 0:
				_sheet(v, ix, Vector2(ox + i * R, oz + from * R), Vector2(ox + i * R, oz + j * R))
				from = -1
	return {"kind": "core", "verts": v, "index": ix, "map": map, "at": Vector2(ox, oz), "wide": nx}


func _sheet(v: PackedVector3Array, ix: PackedInt32Array, a: Vector2, b: Vector2) -> void:
	var k := v.size()
	v.append_array([Vector3(a.x, y0 - 1.0, a.y), Vector3(b.x, y0 - 1.0, b.y), Vector3(b.x, y0 + CORE_TOP, b.y), Vector3(a.x, y0 + CORE_TOP, a.y)])
	ix.append_array([k, k + 1, k + 2, k, k + 2, k + 3])


## Whether p lies in the core or within a cell of it.
static func in_core(core: Dictionary, p: Vector3) -> bool:
	var map: PackedByteArray = core["map"]
	var wide: int = core["wide"]
	var at: Vector2 = (Vector2(p.x, p.z) - core["at"]) / R
	for j in range(int(at.y) - 1, int(at.y) + 2):
		for i in range(int(at.x) - 1, int(at.x) + 2):
			if i < 0 or j < 0 or i >= wide or j * wide + i >= map.size() or map[j * wide + i] == 1:
				return true
	return false


# ---------------- walls ----------------
## Marching squares over the field; each piece of outline becomes a strip of wall from below the
## floor up into the ceiling. Shared outline points get the same position, so the strips join.
func _walls() -> Array:
	return _commit(_outline(Rect2i(0, 0, nx - 1, ny - 1)), "wall")


## The walls inside the cells of box. Given another field, only where the outline differs from it.
func _outline(box: Rect2i, other := PackedFloat32Array()) -> Dictionary:
	var chunks := {}
	var wall_h := float(look["wall_h"])
	var top := wall_h + (4.8 if BUILT.has(th) else 3.4)     # past the highest the roof gets beside a wall
	var hs := _heights(top)
	for j in range(box.position.y, box.end.y):
		if not whole:
			_stand_aside()
			did_walls = float(j) / ny
		for i in range(box.position.x, box.end.x):
			var a := f[_idx(i, j)]
			var b := f[_idx(i + 1, j)]
			var c := f[_idx(i + 1, j + 1)]
			var d := f[_idx(i, j + 1)]
			var code := (1 if a > 0 else 0) | (2 if b > 0 else 0) | (4 if c > 0 else 0) | (8 if d > 0 else 0)
			if code == 0 or code == 15:
				continue
			if not other.is_empty() and a == other[_idx(i, j)] and b == other[_idx(i + 1, j)] \
					and c == other[_idx(i + 1, j + 1)] and d == other[_idx(i, j + 1)]:
				continue
			var pa := _pt(i, j)
			var pb := _pt(i + 1, j)
			var pc := _pt(i + 1, j + 1)
			var pd := _pt(i, j + 1)
			var e0 := pa.lerp(pb, a / (a - b)) if (a > 0) != (b > 0) else Vector2.ZERO
			var e1 := pb.lerp(pc, b / (b - c)) if (b > 0) != (c > 0) else Vector2.ZERO
			var e2 := pd.lerp(pc, d / (d - c)) if (d > 0) != (c > 0) else Vector2.ZERO
			var e3 := pa.lerp(pd, a / (a - d)) if (a > 0) != (d > 0) else Vector2.ZERO
			var segs: Array = []
			match code:
				1, 14: segs = [[e0, e3]]
				2, 13: segs = [[e0, e1]]
				3, 12: segs = [[e1, e3]]
				4, 11: segs = [[e1, e2]]
				6, 9: segs = [[e0, e2]]
				7, 8: segs = [[e2, e3]]
				5, 10:
					var mid := (a + b + c + d) * 0.25
					if (mid > 0) == (code == 5):
						segs = [[e0, e1], [e2, e3]]
					else:
						segs = [[e0, e3], [e1, e2]]
			for s in segs:
				_strip(chunks, s[0], s[1], hs)
	return chunks


## The stretch of wall that hides a room (data/secrets.json): the rock as it would stand if the room
## and its neck weren't there, so it joins the wall on either side without a seam. With it comes the
## crack that gives it away, laid along its face.
func _hidden_wall(s: Dictionary) -> Array:
	var shut := mask.duplicate()
	for t in wd.secret_tiles(s):
		for j in SUB:
			for i in SUB:
				shut[_idx((t.x - tx0) * SUB + i, (t.y + PAD) * SUB + j)] = 0.0
	var n: Array = s["neck"]
	var c: Vector3 = wd.ct(float(n[0]) + (float(n[2]) - 1.0) * 0.5, float(n[1]) + (float(n[3]) - 1.0) * 0.5)
	var into := Vector2(float(s["dir"][0]), float(s["dir"][1]))
	var mouth := Vector2(c.x, c.z) - into * float(wd.C)
	var lo := Vector2i(((mouth - Vector2(7.0, 7.0) - Vector2(ox, oz)) / R).floor()).clamp(Vector2i.ZERO, Vector2i(nx - 1, ny - 1))
	var hi := Vector2i(((mouth + Vector2(7.0, 7.0) - Vector2(ox, oz)) / R).ceil()).clamp(Vector2i.ZERO, Vector2i(nx - 1, ny - 1))
	var open_f := f.duplicate()
	_blur_part(shut, Rect2i(lo, hi - lo + Vector2i.ONE))
	# one mesh, so it can sink in one piece. (Joining finished meshes instead would ask the renderer
	# for them back, which freezes the game when this runs on a worker thread the main thread waits for.)
	whole = true
	var chunks := _outline(Rect2i(lo, hi - lo), open_f)
	whole = false
	var tris: PackedVector3Array = (chunks[Vector2i.ZERO] as SurfaceTool).commit_to_arrays()[Mesh.ARRAY_VERTEX]
	var wall: Dictionary = _commit(chunks, "hidden_wall")[0]
	wall["id"] = str(s["id"])
	var out: Array = [wall,
		{"kind": "crack", "id": str(s["id"]), "mesh": _crack(tris, mouth, -into, hash(str(s["id"])))}]
	f = open_f
	return out


## A jagged crack up the wall made of these triangles, near the point `at`, with a few branches:
## ribbons facing `out`, laid on the rock itself, which in the caves is far from flat. Vertex alpha is
## how bright it burns: full in the crack, and fading out over the stone on either side of it.
func _crack(tris: PackedVector3Array, at: Vector2, out: Vector2, seed_n: int) -> ArrayMesh:
	var out3 := Vector3(out.x, 0, out.y)
	var along := Vector2(-out.y, out.x)
	var near := PackedVector3Array()      # the triangles it can lie on
	for t in range(0, tris.size(), 3):
		var u := (Vector2(tris[t].x, tris[t].z) - at).dot(along)
		if absf(u) < 2.4 and tris[t].y < y0 + 4.2:
			near.append_array(tris.slice(t, t + 3))
	var r := RandomNumberGenerator.new()
	r.seed = seed_n
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lines: Array = []
	var x := r.randf_range(-0.5, 0.5)
	var h := 0.25
	var trunk: Array = []
	while h < 3.1:
		trunk.append([x, h])
		x += r.randf_range(-0.2, 0.2)
		h += r.randf_range(0.12, 0.3)
	lines.append([trunk, 0.05])
	for b in 5:
		var knot: Array = trunk[r.randi_range(1, trunk.size() - 2)]
		var bx: float = knot[0]
		var bh: float = knot[1]
		var side := 1.0 if b % 2 == 0 else -1.0
		var twig: Array = [[bx, bh]]
		for k in r.randi_range(3, 5):
			bx += side * r.randf_range(0.08, 0.24)
			bh += r.randf_range(-0.08, 0.2)
			twig.append([bx, bh])
		lines.append([twig, 0.022])
	for l in lines:
		var pts: Array = l[0]
		var last: Array = []
		for k in pts.size():
			var w: float = float(l[1]) * (1.0 - 0.85 * absf(2.0 * k / (pts.size() - 1.0) - 1.0)) if l == lines[0] else float(l[1]) * (1.0 - float(k) / pts.size())
			var a: Array = pts[maxi(k - 1, 0)]
			var b: Array = pts[mini(k + 1, pts.size() - 1)]
			var go := Vector2(float(b[0]) - float(a[0]), float(b[1]) - float(a[1])).normalized()
			var nrm := Vector2(-go.y, go.x)
			var row: Array = []       # the edge of the shine, the two lips of the crack, the other edge
			for off in [-w * 5.0 - 0.03, -w, w, w * 5.0 + 0.03]:
				var px: float = float(pts[k][0]) + nrm.x * off
				var ph: float = float(pts[k][1]) + nrm.y * off
				var flat := at + along * px
				var eye := Vector3(flat.x, y0 + ph, flat.y) + out3 * 6.0
				var best := 99.0
				for t in range(0, near.size(), 3):
					var hit = Geometry3D.ray_intersects_triangle(eye, -out3, near[t], near[t + 1], near[t + 2])
					if hit != null:
						best = minf(best, eye.distance_to(hit))
				row.append(eye - out3 * ((best if best < 99.0 else 6.0) - 0.06))
			if not last.is_empty():
				# [across from, across to, how bright at each]
				for q in [[0, 1, 0.0, SHINE], [1, 2, 1.0, 1.0], [2, 3, SHINE, 0.0]]:
					for v in [[last, 0], [last, 1], [row, 0], [last, 1], [row, 1], [row, 0]]:
						st.set_color(Color(1, 1, 1, q[2 + v[1]]))
						st.add_vertex(v[0][q[v[1]]])
			last = row
	return st.commit()


## Into the room, at height h: the talus at the foot and the cove curling over at the top.
func _lean(h: float, wall_h: float) -> float:
	var talus := 0.45 * (1.0 - smoothstep(0.0, 1.4, h)) + _sweep(h)
	var t := clampf((h - (wall_h - 0.8)) / 2.8, 0.0, 1.0)
	var cove := (0.25 if BUILT.has(th) else 1.7) * t * t     # a vault springs straight from the wall
	return talus + cove


## Where the rock's face stands at height h, straight back (against `out`) from a point in the room.
func wall_at(from: Vector2, out: Vector2, h: float) -> Vector2:
	var p := from + out * 1.0
	for k in 60:
		if _field(p)[0] <= 0.0:
			break
		p -= out * 0.05
	var cm := _calm(p)
	var w := Vector3(p.x, y0 + h, p.y)
	var bulge := (float(look["amp"]) * (nz.get_noise_3dv(w) * 0.5 + 0.5) + float(look["big"]) * nb.get_noise_3d(w.x, w.y * 0.6, w.z)) * cm
	return p + out * (_lean(h, float(look["wall_h"])) + bulge)


## The last of the ground's sweep up into the rock: nearly level where it leaves the floor.
func _sweep(h: float) -> float:
	return float(look["sweep"]) * pow(1.0 - clampf(h / 0.6, 0.0, 1.0), 2.4)


## Whether a bit of rock or floor whose middle is at p, h over the floor, lies in a doorway's opening or over the
## stair behind it. The cut follows the middle of the arch's stones (build_doors.py), which hide its rough edge.
func _in_door(p: Vector2, h: float) -> bool:
	for d in doors:
		var by: Vector2 = p - d[0]
		var deep := by.dot(d[1])
		var side := absf(by.x * d[1].y - by.y * d[1].x)
		if side < 1.62 and deep > -1.8 and deep < 5.0 and (h < 2.18 or Vector2(side, h - 2.18).length() < 1.62):
			return true
	return false


func _strip(chunks: Dictionary, p0: Vector2, p1: Vector2, hs: Array) -> void:
	var ck := Vector2i(int(floor(p0.x / 16.0)), int(floor(p0.y / 16.0))) if not whole else Vector2i.ZERO
	if not chunks.has(ck):
		var st0 := SurfaceTool.new()
		st0.begin(Mesh.PRIMITIVE_TRIANGLES)
		chunks[ck] = st0
	var st: SurfaceTool = chunks[ck]
	var wall_h := float(look["wall_h"])
	var amp := float(look["amp"])
	var cols: Array = []
	for p in [p0, p1]:
		var fg: Array = _field(p)
		var g: Vector2 = fg[1]
		var n2 := g.normalized() if g.length() > 1e-5 else Vector2(1, 0)
		var cm := _calm(p)
		var col: Array = []
		for h: float in hs:
			var w := Vector3(p.x, y0 + h, p.y)
			var into := _lean(h, wall_h)
			var rough := nz.get_noise_3dv(w)
			var big := nb.get_noise_3d(w.x, w.y * 0.6, w.z)
			var bulge := (amp * (rough * 0.5 + 0.5) + float(look["big"]) * big) * cm * smoothstep(-0.3, 0.4, h)
			var q := w + Vector3(n2.x, 0, n2.y) * (into + bulge)
			q.y += amp * 0.25 * nz.get_noise_3d(w.x + 31.0, w.y, w.z) * clampf(h, 0.0, 1.0)
			# crevices dark, faces light, grime toward the floor and smoke-dark toward the top
			var shade := clampf(0.8 + rough * 0.45, 0.45, 1.0)
			shade *= lerpf(0.65, 1.0, clampf(h / 1.5, 0.0, 1.0)) * lerpf(1.0, 0.7, clampf((h - wall_h + 1.0) / 3.0, 0.0, 1.0))
			var at := Vector2(q.x, q.z)
			var gc := _ground_col(at, _field(at)[0], _sample(foot, at)) if h < 1.0 else Color(1, 1, 1, 1)
			var wc := Color(shade, shade * 0.97, shade * 0.93, gc.a)
			col.append([q, gc.lerp(wc, smoothstep(0.1, 0.9, h))])
		cols.append([col, n2])
	var c0: Array = cols[0][0]
	var c1: Array = cols[1][0]
	var n_room: Vector2 = (cols[0][1] + cols[1][1]).normalized()
	var flip := Vector3(p1.x - p0.x, 0, p1.y - p0.y).cross(Vector3.UP).dot(Vector3(n_room.x, 0, n_room.y)) < 0.0
	for r in hs.size() - 1:
		var v00: Array = c0[r]
		var v01: Array = c0[r + 1]
		var v10: Array = c1[r]
		var v11: Array = c1[r + 1]
		if not doors.is_empty():
			var mid: Vector3 = (v00[0] + v01[0] + v10[0] + v11[0]) * 0.25
			if _in_door(Vector2(mid.x, mid.z), mid.y - y0):
				continue
		var tri := [v00, v10, v01, v10, v11, v01] if flip else [v00, v01, v10, v10, v01, v11]
		for vv in tri:
			st.set_color(vv[1])
			st.add_vertex(vv[0])


# ---------------- ceiling and floor ----------------
func _ceiling_and_floor() -> Array:
	var cch := {}
	var fch := {}
	var hc := PackedFloat32Array()      # the roof's height at each corner, worked out when first asked for
	hc.resize(nx * ny)
	for j in ny - 1:
		_stand_aside()
		did_ceiling = float(j) / ny
		for i in nx - 1:
			var qs := [_idx(i, j), _idx(i + 1, j), _idx(i + 1, j + 1), _idx(i, j + 1)]
			var ps := [_pt(i, j), _pt(i + 1, j), _pt(i + 1, j + 1), _pt(i, j + 1)]
			var ck := Vector2i(int(floor(ps[0].x / 16.0)), int(floor(ps[0].y / 16.0)))
			var any_c := false
			var any_f := false
			for q in qs:
				if f[q] > -0.25:
					any_c = true
				if f[q] > -0.9:
					any_f = true
			if any_c:
				if not cch.has(ck):
					cch[ck] = SurfaceTool.new()
					(cch[ck] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
				var st: SurfaceTool = cch[ck]
				var vs: Array = []
				for k in 4:
					var p: Vector2 = ps[k]
					if hc[qs[k]] == 0.0:
						hc[qs[k]] = ceil_h(p)
					var h: float = hc[qs[k]]
					var sh := clampf(0.78 + nc.get_noise_2d(p.x * 2.0, p.y * 2.0) * 0.4, 0.45, 1.0)
					sh = _roof_shade(p, h, sh)
					vs.append([Vector3(p.x, y0 + h, p.y), Color(sh, sh * 0.96, sh * 0.92)])
				for k in [0, 2, 1, 0, 3, 2]:   # seen from below (Godot: clockwise faces front)
					st.set_color(vs[k][1])
					st.add_vertex(vs[k][0])
			if any_f and f[qs[0]] < 0.1 and not doors.is_empty():
				# the floor goes on under the rock: leave it out where a stair sinks through it
				var mid: Vector2 = (ps[0] + ps[2]) * 0.5
				any_f = not doors.any(func(d): return (mid - d[0]).dot(d[1]) > -0.15 and _in_door(mid, 0.0))
			if any_f:
				if not fch.has(ck):
					fch[ck] = SurfaceTool.new()
					(fch[ck] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
				var st2: SurfaceTool = fch[ck]
				var vs2: Array = []
				for k in 4:
					var p: Vector2 = ps[k]
					var fv: float = f[qs[k]]
					var low: float = wd.sink(p.x, p.y)
					var col := _ground_col(p, fv, foot[qs[k]])
					if low > 0.0:   # a basin's sides are wet, and darker for facing away from the light
						var wet := lerpf(1.0, 0.72, smoothstep(0.0, 0.08, low))
						col = Color(col.r * wet, col.g * wet, col.b * wet, col.a)
					vs2.append([Vector3(p.x, y0 - low, p.y), col])
				for k in [0, 1, 2, 0, 2, 3]:   # seen from above
					st2.set_color(vs2[k][1])
					st2.add_vertex(vs2[k][0])
	return _commit(cch, "ceil") + _commit(fch, "floor")


# ---------------- rock columns ----------------
## Small islands of rock (old pillars, lone rocks in a cave) become columns from floor to ceiling,
## wide at the foot and the head like stone grown together. Two side by side get a third between them,
## so an island reads as one rock with no slits to see through where nobody can pass.
func _columns() -> Array:
	var chunks := {}
	var tiles := _column_tiles()
	var at: Array = []
	for t: Vector2i in tiles:
		if BUILT.has(th) and not [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)].any(func(d): return tiles.has(t + d)):
			pillars.append(_tile_mid(t))
			continue
		at.append(_tile_mid(t))
		for d in [Vector2i(1, 0), Vector2i(0, 1)]:
			if tiles.has(t + d):
				at.append((_tile_mid(t) + _tile_mid(t + d)) * 0.5)
	for c: Vector2 in at:
		var ck := Vector2i(int(floor(c.x / 16.0)), int(floor(c.y / 16.0)))
		if not chunks.has(ck):
			chunks[ck] = SurfaceTool.new()
			(chunks[ck] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
		_column(chunks[ck], c)
	return _commit(chunks, "wall")


func _column(st: SurfaceTool, c: Vector2) -> void:
	var seg := 14
	var hgt := ceil_h(c) + 0.6
	var hs := _heights(hgt)
	var amp := float(look["amp"])
	var ring: Array = []
	for h: float in hs:
		var flare := 0.55 * (1.0 - smoothstep(0.0, 1.6, h)) + _sweep(h) + 1.1 * smoothstep(hgt - 2.4, hgt, h)
		var row: Array = []
		for s in seg:
			var a := TAU * s / seg
			var dirv := Vector3(cos(a), 0, sin(a))
			var w := Vector3(c.x, y0 + h, c.y) + dirv * 0.95
			var rough := nz.get_noise_3dv(w)
			var rr := 0.95 + flare + amp * (rough * 0.5 + 0.5)
			var sh := clampf(0.8 + rough * 0.45, 0.45, 1.0) * lerpf(0.65, 1.0, clampf(h / 1.5, 0.0, 1.0))
			var q := Vector3(c.x, y0 + h, c.y) + dirv * rr
			var at := Vector2(q.x, q.z)
			var gc := _ground_col(at, _field(at)[0], _sample(foot, at)) if h < 1.0 else Color(1, 1, 1, 1)
			row.append([q, gc.lerp(Color(sh, sh * 0.97, sh * 0.93, gc.a), smoothstep(0.1, 0.9, h))])
		ring.append(row)
	for r in hs.size() - 1:
		for s in seg:
			var s1 := (s + 1) % seg
			var v00: Array = ring[r][s]
			var v01: Array = ring[r][s1]
			var v10: Array = ring[r + 1][s]
			var v11: Array = ring[r + 1][s1]
			for vv in [v00, v01, v10, v01, v11, v10]:
				st.set_color(vv[1])
				st.add_vertex(vv[0])


func _commit(chunks: Dictionary, kind: String, sharp := false) -> Array:
	var out: Array = []
	for ck in chunks:
		var st: SurfaceTool = chunks[ck]
		if not sharp:
			st.index()
		st.generate_normals()
		if sharp:
			st.index()
		var mesh := st.commit()
		if mesh.get_surface_count() > 0:
			out.append({"kind": kind, "mesh": mesh})
	return out
