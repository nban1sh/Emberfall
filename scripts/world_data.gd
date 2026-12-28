extends RefCounted
## Zone layout: reads a zone JSON file, builds the tile grid and the height field,
## and answers questions about the ground (height, walkability, zone name).
## Engine-neutral logic: everything here is plain data and math.

const ThroneRoom := preload("res://scripts/throne_room.gd")
const BossDoors := preload("res://scripts/boss_doors.gd")
const G := 0      # grass
const PA := 1     # path
const WA := 2     # water
const TR := 3     # tree
const WL := 4     # wall / building
const ST := 5     # stone floor (unused for now)
const DI := 6     # dirt
const BR := 7     # bridge
const SA := 8     # sand / bank
const RO := 9     # rock
const CY := 10    # courtyard
const BLOCK := [false, false, false, true, true, false, false, false, false, true, false]
const WATER_Y := -0.35
const BRIDGE_Y := 1.15
const HOUSE_X := -300.0   # metres: past this, off the map, stands the room of the house the player is in

var house := {}           # that room: {"rect", "y", "ceil", "solids" [rect, height, top], "name"} (house.gd)
var deck := {}            # the balcony while the player is out on it: {"xf", "x", "z0", "z1", "y"}
const BARROW_SURFACE_SHIFT_Y := 8 # Move the generated entrance off the forest map edge.
const SANCTUARY_SITE_CENTER_Y_FROM_DOOR := 4.0

const Watchtower = preload("res://scripts/watchtower.gd")

var d: Dictionary = {}
var tower = null   # the watchtower you can climb, see watchtower.gd
var W := 150
var H := 150
var C := 2.0
var VW := 151
## The first row of tiles, 0 or less: the woods reach this far north of row 0 (grid "north" in
## thornwatch_woods.json). Rows were added above 0 so that every older place kept its numbers.
var TOP := 0
var map := PackedByteArray()
var cell_h := PackedFloat32Array()
var vh := PackedFloat32Array()
var rng := RandomNumberGenerator.new()
var landmarks: Array = []
var stream: Array = []
var stones: Array = []
var fort_y := 0.0
var FX := 75
var FY := 72
var F0 := 61
var F1 := 89
var G0 := 58
var G1 := 86
# Barrow of the Stones: a separate tile grid placed east of the woods and deep below them.
var cr: Dictionary = {}
# Outdoor tiles with no ground drawn on them, for the stair down behind the crypt's door (crypt_entrance.gd).
var stair_hole := Rect2i()
var CT0 := 100000
var CZ0 := 0
var CW := 0
var CH := 0
var CRY_Y := -40.0
var cmap := PackedByteArray()
var crypt_rooms: Array = []
# Walk-in buildings (starting-zone thread): thin wall and furniture boxes, kept per tile.
# tile index -> Array of [Rect2 (world x,z), height m, top]. top is where the feet of someone who
# has jumped onto it rest, as for add_shape. interiors: one Dictionary per building.
var tile_solids := {}
var interiors: Array = []


static func load_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Missing data file: " + path)
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		return parsed
	push_error("Could not read data file: " + path)
	return {}


func load_zone(path: String) -> void:
	d = load_json(path)
	generate()


# ---------------- noise ----------------
func hash2(x: int, y: int) -> float:
	var h: int = (x * 374761393 + y * 668265263) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFFFF) / 4294967296.0


func vn(x: float, y: float) -> float:
	var xi := int(floor(x))
	var yi := int(floor(y))
	var u0: float = x - xi
	var v0: float = y - yi
	var u: float = u0 * u0 * (3.0 - 2.0 * u0)
	var v: float = v0 * v0 * (3.0 - 2.0 * v0)
	var a := hash2(xi, yi)
	var b := hash2(xi + 1, yi)
	var c := hash2(xi, yi + 1)
	var dd := hash2(xi + 1, yi + 1)
	return a + (b - a) * u + (c - a) * v + (a - b - c + dd) * u * v


# ---------------- grid helpers ----------------
func in_b(x: int, y: int) -> bool:
	return x >= 0 and y >= TOP and x < W and y < H


## Where tile (x, y) sits in the surface arrays (map, cell_h, soft).
func ti(x: int, y: int) -> int:
	return (y - TOP) * W + x


## Where the grid corner (i, j) sits in the height arrays (vh).
func vi(i: int, j: int) -> int:
	return (j - TOP) * VW + i


## How many tiles (x, y) is from the nearest edge of the map.
func edge(x: int, y: int) -> int:
	return mini(mini(x, y - TOP), mini(W - 1 - x, H - 1 - y))


func st(x: float, y: float, t: int) -> void:
	var xi := int(round(x))
	var yi := int(round(y))
	if in_b(xi, yi):
		map[ti(xi, yi)] = t


func gt(x: int, y: int) -> int:
	if x >= CT0:
		var lx := x - CT0
		var ly := y - CZ0
		if lx < CW and ly >= 0 and ly < CH:
			return cmap[ly * CW + lx]
		return WL
	if in_b(x, y):
		return map[ti(x, y)]
	return TR


func ell(cx: float, cy: float, rx: float, ry: float, t: int, only: Array = []) -> void:
	for y in range(int(floor(cy - ry)), int(ceil(cy + ry)) + 1):
		for x in range(int(floor(cx - rx)), int(ceil(cx + rx)) + 1):
			var dx: float = (x - cx) / rx
			var dy: float = (y - cy) / ry
			if dx * dx + dy * dy <= 1.0 and (only.is_empty() or only.has(gt(x, y))):
				st(x, y, t)


func line(pts: Array, w: float, t: int, only: Array = []) -> void:
	for i in range(pts.size() - 1):
		var a: Array = pts[i]
		var b: Array = pts[i + 1]
		var ax: float = a[0]
		var ay: float = a[1]
		var bx: float = b[0]
		var by: float = b[1]
		var n := maxi(1, int(ceil(Vector2(bx - ax, by - ay).length() * 2.0)))
		for k in range(n + 1):
			var f: float = float(k) / float(n)
			ell(ax + (bx - ax) * f, ay + (by - ay) * f, w, w, t, only)


func fill_rect(x: int, y: int, w: int, h: int, t: int) -> void:
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			st(xx, yy, t)


func clear_at(x: int, y: int, r: int = 1) -> void:
	for j in range(-r, r + 1):
		for i in range(-r, r + 1):
			var t := gt(x + i, y + j)
			if t == TR or t == RO:
				st(x + i, y + j, G)


# ---------------- generation ----------------
func generate() -> void:
	var g: Dictionary = d["grid"]
	W = int(g["width"])
	H = int(g["height"])
	C = float(g["tile_size"])
	VW = W + 1
	rng.seed = int(g["seed"])
	TOP = -int(g.get("north", 0))
	map.resize(W * (H - TOP))
	var north_rng := RandomNumberGenerator.new()   # the added rows: the older woods keep their trees
	north_rng.seed = int(g["seed"]) + 1

	# base forest
	for y in H:
		for x in W:
			var e := mini(mini(x, y), mini(W - 1 - x, H - 1 - y))
			# Nick, Dec 18: the woods were too dense. About 60% of the old count now.
			var dens: float = 0.035 + pow(vn(x * 0.06, y * 0.06), 1.6) * 0.46
			var tree: bool = e < 3 or (e < 7 and rng.randf() < 0.6 - e * 0.07) or rng.randf() < dens
			if y < 7 and edge(x, y) >= 7:   # what was the edge of the map is now ordinary woods
				tree = north_rng.randf() < dens
			map[ti(x, y)] = TR if tree else G
	for y in range(TOP, 0):
		for x in W:
			var e := edge(x, y)
			var dens: float = 0.035 + pow(vn(x * 0.06, y * 0.06), 1.6) * 0.46
			var tree: bool = e < 3 or (e < 7 and north_rng.randf() < 0.6 - e * 0.07) or north_rng.randf() < dens
			map[ti(x, y)] = TR if tree else G
	# Thin the woods inside the border so no two trees stand on touching tiles: there is always
	# a tile-wide gap to walk through (Nick, Dec 17: he got stuck between trunks).
	for y in range(TOP, H):
		for x in W:
			if map[ti(x, y)] != TR or tree_wall(x, y):
				continue
			var near := false
			for j in [-1, 0]:
				for i in [-1, 0, 1]:
					if (j < 0 or i < 0) and gt(x + i, y + j) == TR and not tree_wall(x + i, y + j):
						near = true
			if near:
				map[ti(x, y)] = G

	var fo: Dictionary = d["fort"]
	FX = int(fo["center"][0])
	FY = int(fo["center"][1])
	F0 = int(fo["x0"])
	F1 = int(fo["x1"])
	G0 = int(fo["y0"])
	G1 = int(fo["y1"])
	ell(FX, FY + 2, 22, 22, G)
	fort_yard = _corners(fo["yard"])
	fort_ward = _corners(fo["keep_ward"])
	for y in range(G0 - 6, G1 + 9):      # no trees against the walls
		for x in range(F0 - 6, F1 + 7):
			if gt(x, y) == TR and poly_dist(Vector2(x, y), fort_yard) < 4.0:
				st(x, y, G)

	landmarks = d["landmarks"]
	# The meadows round landmarks never thin the forest wall at the map edge (tree_wall): note which
	# edge tiles are trees now, and put them back after the meadows are cleared.
	var edge_trees: Array = []
	for y in range(TOP, H):
		for x in W:
			if tree_wall(x, y) and gt(x, y) == TR:
				edge_trees.append(Vector2i(x, y))
	for l in landmarks:
		if l["id"] != "fort" and l["id"] != "way":
			var r: float = float(l.get("clear_r", l["r"]))   # clear_r: a wider meadow than the discover radius
			ell(l["x"], l["y"], r * 0.9, r * 0.9, G, [TR])
	if d.has("goblin_camp"):   # green-area thread: a clearing for the goblin camp
		var gc: Dictionary = d["goblin_camp"]
		ell(gc["x"], gc["y"], float(gc["r"]), float(gc["r"]), G, [TR])
	for t in edge_trees:
		st(t.x, t.y, TR)

	stream = d["stream"]
	line(stream, 1.5, WA)
	line(stream, 2.6, SA, [G, TR])
	for p in d["ponds"]:
		ell(p["x"], p["y"], p["rx"], p["ry"], SA, [G, TR])
		ell(p["x"], p["y"], p["wrx"], p["wry"], WA)
	for r in d["roads"]:
		line(r["pts"], r["w"], PA, [G, TR, SA, DI])

	# bridge where the east road crosses the stream
	var br: Dictionary = d["bridge"]
	var bx0 := int(br["x0"])
	var by_at: float = br["y_at_x0"]
	var slope: float = br["slope"]
	for y in range(int(br["y0"]), int(br["y1"]) + 1):
		for x in range(bx0, int(br["x1"]) + 1):
			if gt(x, y) == WA and absf(y - (by_at + (x - bx0) * slope)) < 1.6:
				st(x, y, BR)

	_fort_tiles()
	for b in d["buildings"]:
		if bool(b.get("interior", false)):
			_interior(b)
		else:
			fill_rect(int(b["x"]), int(b["y"]), int(b["w"]), int(b["h"]), WL)
	var ar: Dictionary = d["approach_road"]
	line(ar["pts"], ar["w"], PA)

	# Sanctuary site
	var sr: Dictionary = d["stone_ring"]
	var n := int(sr["count"])
	for i in n:
		var a := float(i) / n * TAU
		var sx := int(round(float(sr["x"]) + cos(a) * float(sr["r"])))
		var sy := int(round(float(sr["y"]) + sin(a) * float(sr["r"])))
		stones.append(Vector2i(sx, sy))
		st(sx, sy, RO)
	var wt: Dictionary = d["watchtower"]
	# Trodden earth under the tower and up to the foot of its ramp.
	fill_rect(int(wt["x"]) - 2, int(wt["y"]) - 2, 5, 5, PA)
	fill_rect(int(wt["x"]) + 1, int(wt["y"]) - 5, 3, 5, PA)
	for p in d["shrine"]["arches"]:
		st(p[0], p[1], RO)
	for p in d["camp"]["logs"]:
		st(p[0], p[1], RO)
	for k in int(d["boulders"]):
		var x := int(rng.randf() * W)
		var y := int(rng.randf() * H)
		if gt(x, y) == G and Vector2(x - FX, y - FY).length() > 24.0 and poly_dist(Vector2(x, y), fort_yard) > 3.0:
			st(x, y, RO)
	for k in int(d["boulders"]) * -TOP / H:   # and as thickly over the northern rows
		var x := int(north_rng.randf() * W)
		var y := TOP + int(north_rng.randf() * -TOP)
		if gt(x, y) == G:
			st(x, y, RO)
	var ws: Dictionary = d["waystone"]
	st(ws["at"][0], ws["at"][1], RO)
	for x in range(int(ws["fence_x0"]), int(ws["fence_x1"]) + 1):
		st(x, ws["fence_y"], WL)

	# courtyard props block movement
	var cy: Dictionary = d["courtyard"]
	# The visible well ring gets a fitted collision shape in WorldBuilder.
	for p in cy["crates"]:
		st(p[0], p[1], WL)
	for p in cy.get("extras", []):
		if p.size() > 5 and int(p[5]) == 1:
			st(int(round(float(p[1]))), int(round(float(p[2]))), WL)

	_farm()
	_barrow_surface()
	_sanctuary_courtyard()
	_open_woods()
	_build_heights()


# ---------------- glades and trails ----------------
## Trees taken out by _open_woods, by tile. The builder still draws their random numbers, so every
## tree that is left keeps its kind and tint.
var thinned := {}
var glades: Array = []          # Vector3(x, y, radius) in tiles
const THICK := 0.13             # trees per tile, over the 9 x 9 round it, past which woods count as thick


## Opens the thickest woods (Nick, Dec 24: "a bit too dense in parts"): small glades where the trees
## stand closest, trails from each to the nearest road or glade, a little room beside the roads, and
## fewer trees in what is still thick. Thinner woods and the wall of trees at the map's edge stay.
## Uses no random numbers of its own, so nothing placed by them moves.
func _open_woods() -> void:
	var roads: Array = []
	for y in range(TOP + 8, H - 8):
		for x in range(8, W - 8):
			if gt(x, y) == PA:
				roads.append(Vector2(x, y))
	# the thickest places first, well apart
	var sums := _tree_sums()
	var spots: Array = []
	for y in range(TOP + 12, H - 12):
		for x in range(12, W - 12):
			var n := _trees_near(sums, x, y, 4)
			if n > THICK * 81.0:
				spots.append([n + hash2(x, y), x, y])
	spots.sort_custom(func(a, b): return a[0] > b[0])
	for s in spots:
		var p := Vector2(s[1], s[2])
		if glades.all(func(g): return Vector2(g.x, g.y).distance_to(p) > 19.0):
			glades.append(Vector3(p.x, p.y, 3.6 + 2.0 * hash2(int(p.x) + 7, int(p.y))))
	for i in glades.size():
		var g: Vector3 = glades[i]
		var c := Vector2(g.x, g.y)
		for y in range(int(c.y) - 7, int(c.y) + 8):
			for x in range(int(c.x) - 7, int(c.x) + 8):
				if Vector2(x, y).distance_to(c) < g.z + (hash2(x, y) - 0.5) * 1.6:
					_take_out(x, y)
		# a winding trail to the nearest road, or to a glade that already has one
		var to := Vector2.INF
		for q in roads:
			if c.distance_squared_to(q) < c.distance_squared_to(to):
				to = q
		for j in i:
			var o := Vector2(glades[j].x, glades[j].y)
			if c.distance_squared_to(o) < c.distance_squared_to(to):
				to = o
		var side := (to - c).normalized().orthogonal() * (hash2(i, 91) - 0.5) * minf(c.distance_to(to) * 0.4, 9.0)
		var steps := int(c.distance_to(to) * 2.0) + 1
		for k in steps + 1:
			var f := float(k) / steps
			var at := c.lerp(to, f) + side * sin(f * PI)
			for y in range(int(at.y) - 2, int(at.y) + 3):
				for x in range(int(at.x) - 2, int(at.x) + 3):
					if Vector2(x, y).distance_to(at) < 1.5:
						_take_out(x, y)
	# room beside the roads
	for q in roads:
		for y in range(int(q.y) - 2, int(q.y) + 3):
			for x in range(int(q.x) - 2, int(q.x) + 3):
				if hash2(x * 3, y * 5) < 0.6:
					_take_out(x, y)
	# and what is still thick loses some trees
	sums = _tree_sums()
	for y in range(TOP + 8, H - 8):
		for x in range(8, W - 8):
			var over := _trees_near(sums, x, y, 4) / 81.0 - THICK
			if over > 0.0 and hash2(x * 11, y * 13) < over * 7.0:
				_take_out(x, y)


func _take_out(x: int, y: int) -> void:
	if gt(x, y) == TR and edge(x, y) >= 7:
		st(x, y, G)
		thinned[Vector2i(x, y)] = true


## Running totals of the trees, so the count in any square takes four look-ups.
func _tree_sums() -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize((W + 1) * (H - TOP + 1))
	for y in H - TOP:
		var row := 0
		for x in W:
			row += int(map[y * W + x] == TR)
			out[(y + 1) * (W + 1) + x + 1] = out[y * (W + 1) + x + 1] + row
	return out


func _trees_near(sums: PackedInt32Array, x: int, y: int, r: int) -> float:
	var w := W + 1
	y -= TOP
	return sums[(y + r + 1) * w + x + r + 1] - sums[(y - r) * w + x + r + 1] - sums[(y + r + 1) * w + x - r] + sums[(y - r) * w + x - r]


# ---------------- Fort Aldmere ----------------
# The outline of the fort and of its oldest part, in tiles (a whole number is a tile's middle).
var fort_yard := PackedVector2Array()
var fort_ward := PackedVector2Array()
const FORT_LEVEL := 3.0


static func _corners(pts: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(Vector2(float(p[0]), float(p[1])))
	return out


## Distance from p to the outline of a polygon, negative inside it.
static func poly_dist(p: Vector2, poly: PackedVector2Array) -> float:
	var best := 1e9
	for i in poly.size():
		var q := Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])
		best = minf(best, p.distance_to(q))
	return -best if Geometry2D.is_point_in_polygon(p, poly) else best


## How well trodden the fort's ground is at tile (x, y): above 0 it is paved, below 0 bare earth.
func fort_paving(x: float, y: float) -> float:
	var pv: Dictionary = d["fort"]["paving"]
	var p := Vector2(x, y)
	var best := -9.0
	for s in pv["squares"]:
		var q := (p - Vector2(float(s[0]), float(s[1]))) / Vector2(float(s[2]), float(s[3]))
		best = maxf(best, (1.0 - q.length()) * minf(float(s[2]), float(s[3])))
	for l in pv["lanes"]:
		var pts: Array = l["pts"]
		for i in pts.size() - 1:
			var c := Geometry2D.get_closest_point_to_segment(p, Vector2(float(pts[i][0]), float(pts[i][1])), Vector2(float(pts[i + 1][0]), float(pts[i + 1][1])))
			best = maxf(best, float(l["w"]) - p.distance_to(c))
	return best


## Tiles inside the fort: earth and paving, grass in the corners, and walls and towers. The wall
## tiles are for the map and the camera; scripts/fort_square.gd fits the real shapes to walk round.
func _fort_tiles() -> void:
	var fo: Dictionary = d["fort"]
	for y in range(G0 - 3, G1 + 5):
		for x in range(F0 - 3, F1 + 4):
			if poly_dist(Vector2(x, y), fort_yard) < 0.0:
				st(x, y, CY if fort_paving(x, y) > 0.3 else DI)
	for g in fo.get("grass", []):
		ell(float(g[0]), float(g[1]), float(g[2]), float(g[2]), G, [DI])
	for wall in fo["walls"]:
		var pts: Array = wall["pts"]
		for i in pts.size() - 1:
			var a := Vector2(float(pts[i][0]), float(pts[i][1]))
			var b := Vector2(float(pts[i + 1][0]), float(pts[i + 1][1]))
			var n := int(ceil(a.distance_to(b) * 4.0))
			for k in n + 1:
				var q := a.lerp(b, float(k) / n)
				st(q.x, q.y, WL)
	for t in fo["towers"]:
		var r := float(t["r"]) / C
		ell(float(t["x"]), float(t["y"]), r, r, WL)
	var gate: Array = fo["gate"]
	for x in range(int(gate[0]) - 3, int(gate[1]) + 4):
		st(x, G1, CY if x >= int(gate[0]) and x <= int(gate[1]) else WL)


## Levels the ground inside the walls and raises the old keep ward above it: a grassy mound outside
## the walls, a short bank under the inner wall, and a ramp up from the square.
func _fort_ground() -> void:
	var fo: Dictionary = d["fort"]
	var rise := float(fo["rise"])
	var ra := Vector2(float(fo["ramp"]["from"][0]), float(fo["ramp"]["from"][1]))
	var rb := Vector2(float(fo["ramp"]["to"][0]), float(fo["ramp"]["to"][1]))
	var rw := float(fo["ramp"]["half_w"])
	for j in range(G0 - 9, G1 + 11):
		for i in range(F0 - 9, F1 + 11):
			var p := Vector2(i - 0.5, j - 0.5)     # this corner of the grid, in tile places
			var out := poly_dist(p, fort_yard)
			var k := vi(i, j)
			var h: float = lerpf(FORT_LEVEL, vh[k], smoothstep(1.0, 6.0, out))
			# Inside the yard the mound ends right under its wall; outside it runs out as a hill.
			var foot := 1.4 if out < 0.0 else lerpf(1.4, 5.0, clampf(out / 1.5, 0.0, 1.0))
			var up := 1.0 - smoothstep(-0.2, foot, poly_dist(p, fort_ward))
			var along := (p - ra).dot(rb - ra) / (rb - ra).length_squared()
			var side := absf((p - ra).dot((rb - ra).orthogonal().normalized()))
			if along > -0.2 and along < 1.0 and side < rw + 1.0:
				var slope := 1.0 - clampf(along, 0.0, 1.0)
				up = lerpf(slope, up, smoothstep(rw, rw + 1.0, side))
			vh[k] = h + rise * up
	for b in d["buildings"]:      # the bank's floor is cut level into the mound's foot
		if b["kind"] == "bank":
			for j in range(int(b["y"]), int(b["y"]) + int(b["h"]) + 1):
				for i in range(int(b["x"]), int(b["x"]) + int(b["w"]) + 1):
					vh[vi(i, j)] = FORT_LEVEL
	for y in range(G0 - 9, G1 + 10):
		for x in range(F0 - 9, F1 + 10):
			cell_h[ti(x, y)] = (vh[vi(x, y)] + vh[vi(x + 1, y)] + vh[vi(x, y + 1)] + vh[vi(x + 1, y + 1)]) / 4.0
	fort_y = FORT_LEVEL


func _sanctuary_courtyard() -> void:
	var entrance: Dictionary = cr.get("entrance", {})
	var door: Array = entrance.get("door_tile", [96, 10 + BARROW_SURFACE_SHIFT_Y])
	var center := Vector2(float(door[0]), float(door[1]) + SANCTUARY_SITE_CENTER_Y_FROM_DOOR)
	const RADIUS_X := 15.0
	const RADIUS_Y := 17.0
	for y in range(maxi(TOP, floori(center.y - RADIUS_Y)), mini(H, ceili(center.y + RADIUS_Y) + 1)):
		for x in range(maxi(0, floori(center.x - RADIUS_X)), mini(W, ceili(center.x + RADIUS_X) + 1)):
			if tree_wall(x, y):
				continue
			var normalized_distance := Vector2(
				(float(x) - center.x) / RADIUS_X,
				(float(y) - center.y) / RADIUS_Y
			).length()
			var edge_variation := (vn(float(x) * 0.16, float(y) * 0.16) - 0.5) * 0.14
			if normalized_distance <= 1.0 + edge_variation:
				st(x, y, CY)


## How far the forest has taken back a spot of the sanctuary's court, in tiles: 0 down the avenue and before
## the door, where the paving still lies close, up to 1 in the grass at the court's edge. -1 is off the court.
func overgrown(x: float, y: float) -> float:
	if gt(int(x), int(y)) != CY or not _by_sanctuary(x, y, 1.2):
		return -1.0
	var door: Array = cr["entrance"]["door_tile"]
	var east := x - float(door[0]) - 0.5
	var side := absf(east)
	var south := y - float(door[1]) - 0.5
	# Close by the avenue, which the road comes up from the south, and round the door in a half circle.
	var away := minf(maxf(side - 2.6, 0.0), Vector2(side * 0.8, south - 3.0).length() - 4.5)
	if south > 23.0:
		away += (south - 23.0) * 0.8
	elif south < -1.0:
		away += (-1.0 - south) * 1.2
	return clampf(away / 7.5 + (vn(x * 0.45 + 5.0, y * 0.45) - 0.5) * 0.9 * smoothstep(0.0, 2.0, away), 0.0, 1.0)


## The shade that hangs about the sanctuary: 1 on the court, fading out among the trees round it.
func gloom(x: float, y: float) -> float:
	if cr.is_empty() or not _by_sanctuary(x, y, 1.9):
		return 0.0
	var door: Array = cr["entrance"]["door_tile"]
	var d := Vector2((x - float(door[0])) / 15.0, (y - float(door[1]) - SANCTUARY_SITE_CENTER_Y_FROM_DOOR) / 17.0).length()
	return 1.0 - smoothstep(1.05, 1.85, d)


## Whether a tile lies within k times the size of the sanctuary's court.
func _by_sanctuary(x: float, y: float, k: float) -> bool:
	var door: Array = cr.get("entrance", {}).get("door_tile", [])
	if door.is_empty():
		return false
	return Vector2((x - float(door[0])) / 15.0, (y - float(door[1]) - SANCTUARY_SITE_CENTER_Y_FROM_DOOR) / 17.0).length() < k


## The farm east of the Mossbrook: cleared ground, a ploughed field, and fenced pen and coop whose
## fences block movement except at their gates.
func _farm() -> void:
	var fm: Dictionary = d.get("farm", {})
	if fm.is_empty():
		return
	for y in range(int(fm["y0"]), int(fm["y1"]) + 1):
		for x in range(int(fm["x0"]), int(fm["x1"]) + 1):
			if gt(x, y) == TR or gt(x, y) == RO:
				st(x, y, G)
	var fd: Dictionary = fm["field"]
	for y in range(int(fd["y0"]), int(fd["y1"]) + 1):
		for x in range(int(fd["x0"]), int(fd["x1"]) + 1):
			if gt(x, y) == G:
				st(x, y, DI)
	for key in ["pen", "coop"]:
		var r: Dictionary = fm[key]
		for x in range(int(r["x0"]), int(r["x1"]) + 1):
			for y in [int(r["y0"]), int(r["y1"])]:
				if not (x == int(r["gate"][0]) and y == int(r["gate"][1])):
					st(x, y, WL)
		for y in range(int(r["y0"]), int(r["y1"]) + 1):
			for x in [int(r["x0"]), int(r["x1"])]:
				st(x, y, WL)
	for h in fm.get("hay", []):
		st(h[0], h[1], WL)
	if fm.has("windmill"):
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				st(int(fm["windmill"][0]) + dx, int(fm["windmill"][1]) + dy, WL)
	if fm.has("well"):
		st(int(fm["well"][0]), int(fm["well"][1]), WL)


func _build_heights() -> void:
	var hill: Dictionary = d["hill"]
	var hx: float = hill["x"]
	var hy: float = hill["y"]
	var hr: float = hill["r"]
	var hh: float = hill["h"]
	cell_h.resize(W * (H - TOP))
	for y in range(TOP, H):
		for x in W:
			var t := gt(x, y)
			var e := edge(x, y)
			var h: float = vn(x * 0.045, y * 0.045) * 6.0 + vn(x * 0.15, y * 0.15) * 1.1
			var ff: float = clampf(2.2 - Vector2((x - FX) / 20.0, (y - FY) / 20.0).length(), 0.0, 1.0)
			h = h * (1.0 - ff) + 3.0 * ff
			if d.has("farm"):
				var fmd: Dictionary = d["farm"]
				var fcx := (float(fmd["x0"]) + float(fmd["x1"])) / 2.0
				var fcy := (float(fmd["y0"]) + float(fmd["y1"])) / 2.0
				var fl: float = clampf(1.6 - Vector2((x - fcx) / 22.0, (y - fcy) / 18.0).length(), 0.0, 1.0)
				h = h * (1.0 - fl) + 2.6 * fl
			# The land settles to bank_h by the bridge, so the road meets the deck instead of burying its ends.
			var bdg: Dictionary = d["bridge"]
			if bdg.has("bank_h"):
				var bl: float = clampf(1.8 - Vector2(x - float(bdg["deck_center"][0]), y - float(bdg["deck_center"][1])).length() / 9.0, 0.0, 1.0)
				h = lerpf(h, float(bdg["bank_h"]), bl)
			var hs: float = clampf(1.0 - Vector2(x - hx, y - hy).length() / hr, 0.0, 1.0)
			h += hs * hs * hh
			if t == WA:
				h = -1.6
			elif t == SA:
				h = minf(h, 1.0) * 0.3 + 0.1
			elif t == BR:
				h = 0.2
			if t == PA:
				h *= 0.95
			if e < 6:
				h += (6 - e) * 1.8
			cell_h[ti(x, y)] = h

	# Blend a small, irregular terrace into the forest instead of flattening a broad rectangle.
	var entrance: Dictionary = cr.get("entrance", {})
	var door: Array = entrance.get("door_tile", [96, 10 + BARROW_SURFACE_SHIFT_Y])
	var site_center := Vector2(float(door[0]), float(door[1]) + SANCTUARY_SITE_CENTER_Y_FROM_DOOR)
	var terrace_height := 0.0
	var terrace_samples := 0
	for y in range(TOP, H):
		for x in W:
			var sample_distance := Vector2(
				(float(x) - site_center.x) / 15.0,
				(float(y) - site_center.y) / 17.0
			).length()
			if sample_distance < 0.58 or sample_distance > 0.82 \
					or gt(x, y) in [WA, SA, BR] or tree_wall(x, y):
				continue
			terrace_height += cell_h[ti(x, y)]
			terrace_samples += 1
	if terrace_samples > 0:
		terrace_height /= float(terrace_samples)
	else:
		var center_x := clampi(roundi(site_center.x), 0, W - 1)
		var center_y := clampi(roundi(site_center.y), TOP, H - 1)
		terrace_height = cell_h[ti(center_x, center_y)]
	var terrace_radius := 0.74
	var transition_radius := 1.12
	for y in range(TOP, H):
		for x in W:
			if gt(x, y) in [WA, SA, BR] or tree_wall(x, y):
				continue
			var distance := Vector2(
				(float(x) - site_center.x) / 15.0,
				(float(y) - site_center.y) / 17.0
			).length()
			if distance >= transition_radius:
				continue
			var fade := clampf((transition_radius - distance) / (transition_radius - terrace_radius), 0.0, 1.0)
			var weight := fade * fade * (3.0 - 2.0 * fade)
			var index := ti(x, y)
			cell_h[index] = lerpf(cell_h[index], terrace_height, weight)

	# A level yard round the Hunter's Lodge (hunters_lodge.gd), blended into the slope round it, so
	# the cabin and its porch sit on flat ground you can walk onto.
	for bld in d["buildings"]:
		if str(bld["kind"]) != "cabin":
			continue
		var yard := Vector2(float(bld["x"]) + float(bld["w"]) / 2.0, float(bld["y"]) + float(bld["h"]) / 2.0 + 1.0)
		var level := 0.0
		var level_n := 0
		for y in range(int(yard.y) - 5, int(yard.y) + 6):
			for x in range(int(yard.x) - 5, int(yard.x) + 6):
				if in_b(x, y):
					level += cell_h[ti(x, y)]
					level_n += 1
		level /= maxf(1.0, float(level_n))
		for y in range(maxi(TOP, int(yard.y) - 10), mini(H, int(yard.y) + 11)):
			for x in range(maxi(0, int(yard.x) - 10), mini(W, int(yard.x) + 11)):
				if gt(x, y) in [WA, SA, BR] or tree_wall(x, y):
					continue
				var dist := Vector2((float(x) + 0.5 - yard.x) / 7.5, (float(y) + 0.5 - yard.y) / 7.0).length()
				if dist >= 1.25:
					continue
				var fade := clampf((1.25 - dist) / (1.25 - 0.7), 0.0, 1.0)
				cell_h[ti(x, y)] = lerpf(cell_h[ti(x, y)], level, fade * fade * (3.0 - 2.0 * fade))

	# vertex heights = average of the four cells around each corner, then smoothed
	var rows := H - TOP
	vh.resize(VW * (rows + 1))
	for j in range(rows + 1):
		for i in range(W + 1):
			var s := 0.0
			for o in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]:
				var x := clampi(i + o.x, 0, W - 1)
				var y := clampi(j + o.y, 0, rows - 1)
				s += cell_h[y * W + x]
			vh[j * VW + i] = s / 4.0
	var tmp := PackedFloat32Array()
	tmp.resize(vh.size())
	for it in 2:
		for j in range(rows + 1):
			for i in range(W + 1):
				var s := 0.0
				var cnt := 0.0
				for dj in range(-1, 2):
					for di in range(-1, 2):
						var ii := clampi(i + di, 0, W)
						var jj := clampi(j + dj, 0, rows)
						var wgt := 1.0 if (di != 0 or dj != 0) else 2.0
						s += vh[jj * VW + ii] * wgt
						cnt += wgt
				tmp[j * VW + i] = s / cnt
		vh = tmp.duplicate()
	for j in range(1, rows):
		for i in range(1, W):
			if gt(i - 1, j + TOP - 1) == WA and gt(i, j + TOP - 1) == WA and gt(i - 1, j + TOP) == WA and gt(i, j + TOP) == WA:
				vh[j * VW + i] = minf(vh[j * VW + i], -1.1)

	_fort_ground()
	_tower_ground()


## Levels the ground the watchtower and its ramp stand on, running out into the land round it.
func _tower_ground() -> void:
	var wt: Dictionary = d["watchtower"]
	var at := tw(wt["x"], wt["y"])
	var c := Vector2(at.x, at.z - 1.5)
	const LEVEL := 9.0
	const EDGE := 16.0
	var x0 := int((c.x - EDGE) / C)
	var x1 := int((c.x + EDGE) / C) + 1
	var y0 := int((c.y - EDGE) / C)
	var y1 := int((c.y + EDGE) / C) + 1
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var k := vi(x, y)
			vh[k] = lerpf(at.y, vh[k], smoothstep(LEVEL, EDGE, Vector2(x * C, y * C).distance_to(c)))
	for y in range(y0, y1):
		for x in range(x0, x1):
			cell_h[ti(x, y)] = (vh[vi(x, y)] + vh[vi(x + 1, y)] + vh[vi(x, y + 1)] + vh[vi(x + 1, y + 1)]) / 4.0
	tower = Watchtower.new()
	tower.setup(self, at.x, at.z)


# ---------------- queries ----------------
func ground_y(x: float, z: float) -> float:
	if x >= CT0 * C:
		return CRY_Y - sink(x, z)
	if x < HOUSE_X:
		return float(house.get("y", 0.0))
	var fx := clampf(x / C, 0.0, W - 0.001)
	var fz := clampf(z / C - TOP, 0.0, H - TOP - 0.001)   # in rows of the array
	var i := int(fx)
	var j := int(fz)
	var u := fx - i
	var v := fz - j
	var a := vh[j * VW + i]
	var b := vh[j * VW + i + 1]
	var c := vh[(j + 1) * VW + i]
	var dd := vh[(j + 1) * VW + i + 1]
	return a + (b - a) * u + (c - a) * v + (a - b - c + dd) * u * v


func tile_at(x: float, z: float) -> int:
	if x < HOUSE_X:
		return CY
	return gt(int(floor(x / C)), int(floor(z / C)))


func floor_y(x: float, z: float) -> float:
	if tile_at(x, z) == BR:
		return maxf(ground_y(x, z), BRIDGE_Y)
	return ground_y(x, z)


## Tile coordinates (can be fractional) to a world position on the ground.
func tw(x: float, y: float) -> Vector3:
	var wx := x * C + C / 2.0
	var wz := y * C + C / 2.0
	return Vector3(wx, ground_y(wx, wz), wz)


## The thick band of trees round the map's edge, which stays a solid wall.
func tree_wall(x: int, y: int) -> bool:
	return edge(x, y) < 3


## Where the trunk of the tree on tile (x, y) stands: near the tile's centre, nudged a little.
func tree_pos(x: int, y: int) -> Vector2:
	var h := (x * 73856093) ^ (y * 19349663)
	var a := float(h & 1023) / 1023.0
	var b := float((h >> 10) & 1023) / 1023.0
	return Vector2((x + 0.5 + (a - 0.5) * 0.4) * C, (y + 0.5 + (b - 0.5) * 0.4) * C)


const TRUNK_R := 0.45
const GIANT_CHANCE := 0.25


## How big the tree on tile (x, y) is drawn: Vector3(width, height, giant 0/1). Fixed per tile, so the
## drawing and the trunk collision always agree. Most trees vary from small to large; a few with open
## ground round them are giant redwood-style pines (Nick, Dec 18).
func tree_size(x: int, y: int) -> Vector3:
	var h := absi((x * 83492791) ^ (y * 2971215073) ^ 0x5bd1e995)
	var a := float(h & 1023) / 1023.0
	var b := float((h >> 10) & 1023) / 1023.0
	var c := float((h >> 20) & 1023) / 1023.0
	if c < GIANT_CHANCE and giant_room(x, y):
		var gw := 2.2 + a * 0.6
		return Vector3(gw, gw * (1.6 + b * 0.4), 1.0)
	var s: float
	if a < 0.2:
		s = 0.6 + b * 0.2      # young trees
	elif a < 0.88:
		s = 0.85 + b * 0.45
	else:
		s = 1.3 + b * 0.35     # old, big trees
	return Vector3(s, s * (0.9 + c * 0.25), 0.0)


## A giant needs open ground round it: no other tree within two tiles, and only grass next to it,
## so its wide trunk never blocks a path, stream or doorway.
func giant_room(x: int, y: int) -> bool:
	if tree_wall(x, y) or edge(x, y) < 6:
		return false
	for j in range(-2, 3):
		for i in range(-2, 3):
			if i == 0 and j == 0:
				continue
			var t := gt(x + i, y + j)
			if t == TR or thinned.has(Vector2i(x + i, y + j)):   # a glade is no reason for its neighbours to grow
				return false
			if absi(i) <= 1 and absi(j) <= 1 and t != G:
				return false
	return true


## The trunk's radius for collision on tile (x, y): wider for bigger trees.
func trunk_r(x: int, y: int) -> float:
	var ts := tree_size(x, y)
	return TRUNK_R * clampf(ts.x * (0.9 if ts.z > 0.5 else 1.0), 0.75, 2.6)


## The nearest open ground to (x, z): the spot itself when it's clear, else the first clear spot
## on rings 0.5 m apart, out to 12 m. Used so nobody is placed inside a wall or a building.
func free_spot(x: float, z: float, r: float = 0.4) -> Vector2:
	if walkable(x, z, r):
		return Vector2(x, z)
	for ring in range(1, 25):
		var rad := ring * 0.5
		var n := 8 + ring * 2
		for i in n:
			var a := TAU * float(i) / n
			var px := x + cos(a) * rad
			var pz := z + sin(a) * rad
			if walkable(px, pz, r):
				return Vector2(px, pz)
	return Vector2(x, z)


## feet: how high the walker's feet are. Low pieces with a top (see add_shape) stop blocking once
## the feet are up at their top, so the player can jump onto and over them. Leave it out for
## anyone who can't jump: then every piece blocks, as before.
func walkable(x: float, z: float, r: float, feet: float = -INF) -> bool:
	if x < HOUSE_X:
		return _house_free(x, z, r, feet)
	if on_deck(x, z, feet):
		return _over_deck(x, z, 0.0)
	if not tile_solids.is_empty() and hits_solid(x, z, r, feet):
		return false
	var outdoor := x < CT0 * C
	for o in [Vector2(-r, -r), Vector2(r, -r), Vector2(-r, r), Vector2(r, r)]:
		var t := tile_at(x + o.x, z + o.y)
		if outdoor and BLOCK[t] and not soft.is_empty():
			if is_soft(int(floor((x + o.x) / C)), int(floor((z + o.y) / C))):
				# This tile's blocking comes from the shapes of what is drawn on it.
				continue
		if t == TR and x < CT0 * C:
			var tx := int(floor((x + o.x) / C))
			var tz := int(floor((z + o.y) / C))
			if not tree_wall(tx, tz):
				# Only the trunk blocks, not the whole tile.
				if Vector2(x, z).distance_to(tree_pos(tx, tz)) < r + trunk_r(tx, tz):
					return false
				continue
		if BLOCK[t]:
			if not outdoor and feet > -INF:
				# A low crypt piece: only what is drawn on the tile is in the player's way.
				var low: Array = low_piece(x + o.x, z + o.y)
				if not low.is_empty() and (feet >= float(low[7]) - TOP_CLEAR or not _overlaps(low, x, z, r)):
					continue
			return false
	if x >= CT0 * C:
		return true
	if not obs.is_empty() and hit_obstacle(x, z, r, feet):
		return false
	return x > 2.0 and z > TOP * C + 2.0 and x < W * C - 2.0 and z < H * C - 2.0


## Whether someone at (x, z) can move to (nx, nz). up: they are on the watchtower, not on the ground.
## feet: the walker's feet height, as for walkable.
func can_step(x: float, z: float, nx: float, nz: float, r: float, up: bool, feet: float = -INF) -> bool:
	if tower != null and tower.near(x, z):
		return tower.can_step(x, z, nx, nz, r, up, feet)
	return walkable(nx, nz, r, feet)


## One step of movement that slides round what is in the way instead of stopping dead: the whole
## step if it's clear, else the step turned a little to the side (round a trunk or a boulder, or
## along a fence), else along one axis. side (+1 or -1) is the way it turned last time, tried
## first so it doesn't wobble. Returns Vector3(new x, new z, side); new x/z equal x/z if stuck.
func slide(x: float, z: float, dx: float, dz: float, r: float, side: float = 1.0, up: bool = false,
		feet: float = -INF) -> Vector3:
	if dx == 0.0 and dz == 0.0:
		return Vector3(x, z, side)
	if can_step(x, z, x + dx, z + dz, r, up, feet):
		return Vector3(x + dx, z + dz, side)
	var sd := 1.0 if side >= 0.0 else -1.0
	for deg in [20.0, 40.0, 60.0, 75.0]:
		var a := deg_to_rad(deg)
		var k := maxf(cos(a), 0.45)
		for sg in [sd, -sd]:
			var ang: float = a * sg
			var c := cos(ang)
			var s := sin(ang)
			var nx := (dx * c - dz * s) * k
			var nz := (dx * s + dz * c) * k
			if can_step(x, z, x + nx, z + nz, r, up, feet):
				return Vector3(x + nx, z + nz, sg)
	var ox := x
	var oz := z
	if can_step(ox, oz, ox + dx, oz, r, up, feet):
		ox += dx
	if can_step(ox, oz, ox, oz + dz, r, up, feet):
		oz += dz
	return Vector3(ox, oz, side)


# ---------------- outdoor obstacles ----------------
# Rocks, fences, props and the like block exactly where they are drawn, not by whole 2 m tiles.
# The world builder fits a shape to each piece it draws (at body height) and adds it here; tiles
# it marks soft stop blocking on their own, so there are no invisible walls round them.
# Shape: [kind, cx, cz, a, b, cos, sin, top]; kind 0 circle (radius a), 1 box (half sizes a, b
# turned by yaw), 2 ellipse (radii a, b turned by yaw). top is the world height of a low piece's
# top, one the player can jump onto and over (a fallen column, a fence, a crate); INF for everything
# else, which blocks whatever the height. World builder sets it for anything low enough: see low_top().
var soft := PackedByteArray()
var obs: Array = []
var obs_grid := {}
const OB_PAD := 1.0
const TOP_CLEAR := 0.02     # feet this close below a low piece's top already clear it
const TOP_STEP := 0.06      # and land on it (a little more, so a clear never ends inside it)
# What stands at most this high above the ground can be jumped onto and over. A jump lifts the feet
# 1.36 m (data/game.json: jump_speed 7, gravity 18), which leaves about 11 cm to spare.
const LOW_TOP := 1.25


## The top to give a piece whose highest point is at world height top and whose middle is at (x, z):
## top itself when it can be jumped from the ground beside it, else INF.
func low_top(x: float, z: float, top: float) -> float:
	var g := floor_y(x, z)
	for o in [Vector2(-1.0, 0.0), Vector2(1.0, 0.0), Vector2(0.0, -1.0), Vector2(0.0, 1.0)]:
		g = maxf(g, floor_y(x + o.x, z + o.y))
	return top if top - g <= LOW_TOP else INF


func soften(x: int, y: int) -> void:
	if not in_b(x, y):
		return
	if soft.is_empty():
		soft.resize(W * (H - TOP))
	soft[ti(x, y)] = 1


func is_soft(x: int, y: int) -> bool:
	return in_b(x, y) and not soft.is_empty() and soft[ti(x, y)] == 1


func add_shape(kind: int, cx: float, cz: float, a: float, b: float, yaw: float = 0.0,
		top: float = INF) -> void:
	if a <= 0.02 or (kind != 0 and b <= 0.02):
		return
	var i := obs.size()
	obs.append([kind, cx, cz, a, b, cos(yaw), sin(yaw), top])
	var ext := (a if kind == 0 else maxf(a, b) * 1.42) + OB_PAD
	for ty in range(int(floor((cz - ext) / C)), int(floor((cz + ext) / C)) + 1):
		for tx in range(int(floor((cx - ext) / C)), int(floor((cx + ext) / C)) + 1):
			if not in_b(tx, ty):
				continue
			var k := ty * W + tx
			if not obs_grid.has(k):
				obs_grid[k] = PackedInt32Array()
			var arr: PackedInt32Array = obs_grid[k]
			arr.append(i)
			obs_grid[k] = arr


func hit_obstacle(x: float, z: float, r: float, feet: float = -INF) -> bool:
	var tx := int(floor(x / C))
	var tz := int(floor(z / C))
	var k := tz * W + tx
	if not obs_grid.has(k):
		return false
	for i in obs_grid[k]:
		var o: Array = obs[i]
		if feet >= float(o[7]) - TOP_CLEAR:
			continue    # up on or above this low piece
		if _overlaps(o, x, z, r):
			return true
	return false


## Whether a circle of radius r at (x, z) overlaps shape o.
func _overlaps(o: Array, x: float, z: float, r: float) -> bool:
	var dx: float = x - float(o[1])
	var dz: float = z - float(o[2])
	var kind: int = o[0]
	if kind == 0:
		var rr: float = float(o[3]) + r
		return dx * dx + dz * dz < rr * rr
	# into the shape's own frame (same turn convention as Node3D.rotation.y)
	var c: float = o[5]
	var s: float = o[6]
	var lx: float = dx * c - dz * s
	var lz: float = dx * s + dz * c
	if kind == 1:
		var qx := maxf(absf(lx) - float(o[3]), 0.0)
		var qz := maxf(absf(lz) - float(o[4]), 0.0)
		return qx * qx + qz * qz < r * r
	var ex: float = lx / (float(o[3]) + r)
	var ez: float = lz / (float(o[4]) + r)
	return ex * ex + ez * ez < 1.0


## The height the player's feet rest on at (x, z) with radius r: the ground, or the top of a low
## piece they overlap whose top is at or below their feet (so they land on it after a jump, and
## stand on it until they step off its edge). Uses the same overlap test as hit_obstacle, so a
## piece the player is allowed into is always one they stand on, never one they end up inside.
func stand_y(x: float, z: float, r: float, feet: float) -> float:
	if on_deck(x, z, feet):
		return float(deck["y"])
	if x < HOUSE_X:
		var y := ground_y(x, z)
		for s in house.get("solids", []):
			if float(s[2]) > y and float(s[2]) <= feet + TOP_STEP and (s[0] as Rect2).grow(r).has_point(Vector2(x, z)):
				y = float(s[2])
		return y
	var g := floor_y(x, z)
	if x >= CT0 * C:
		for o in [Vector2(-r, -r), Vector2(r, -r), Vector2(-r, r), Vector2(r, r)]:
			var low: Array = low_piece(x + o.x, z + o.y)
			if not low.is_empty() and float(low[7]) > g and float(low[7]) <= feet + TOP_STEP and _overlaps(low, x, z, r):
				g = float(low[7])
		return g
	for s in _solids_at(x, z, r):
		if float(s[2]) > g and float(s[2]) <= feet + TOP_STEP:
			g = float(s[2])
	if obs.is_empty():
		return g
	var k := int(floor(z / C)) * W + int(floor(x / C))
	if not obs_grid.has(k):
		return g
	for i in obs_grid[k]:
		var o: Array = obs[i]
		var top := float(o[7])
		if top == INF or top <= g or top > feet + TOP_STEP:
			continue
		if _overlaps(o, x, z, r):
			g = top
	return g


func zone_at(x: float, y: float) -> String:
	if x * C < HOUSE_X:
		return str(house.get("name", ""))
	if x >= CT0:
		var camp := camp_at(x * C, y * C)
		if not camp.is_empty():
			return str(camp["name"])
		for r in crypt_rooms:
			if x >= CT0 + float(r["x"]) and x < CT0 + float(r["x"]) + float(r["w"]) and y >= CZ0 + float(r["y"]) and y < CZ0 + float(r["y"]) + float(r["h"]):
				return str(r["name"])
		return str(cr.get("name", "Barrow"))
	if x >= F0 - 1 and x <= F1 + 1 and y >= G0 - 1 and y <= G1 + 1:
		return str(d["fort"]["name"])
	for l in landmarks:
		if l["id"] != "fort" and Vector2(x - float(l["x"]), y - float(l["y"])).length() <= float(l["r"]) + 2.0:
			return str(l["name"])
	var sd := 1e9
	for p in stream:
		sd = minf(sd, Vector2(x - float(p[0]), y - float(p[1])).length())
	if sd < 6.0:
		return str(d["stream_name"])
	return str(d["zone"])


# ---------------- Barrow of the Stones ----------------
## Reads data/barrow.json. Call before load_zone so the mound and door are cut into the woods.
func load_crypt(path: String) -> void:
	cr = load_json(path)
	if cr.is_empty():
		return
	_shift_barrow_surface_into_forest()
	var o: Array = cr["origin_tile"]
	CT0 = int(o[0])
	CZ0 = int(o[1])
	CW = int(cr["size"][0])
	CH = int(cr["size"][1])
	CRY_Y = float(cr.get("floor_y", -40.0))
	crypt_rooms = cr.get("rooms", [])
	basins.clear()
	for w in cr.get("water", []):
		if w.has("sink"):
			var r: Array = w["rect"]
			var half := Vector2(float(r[2]), float(r[3])) * C * 0.5
			basins.append([Vector2(CT0 + float(r[0]), CZ0 + float(r[1])) * C + half, half, float(w["sink"])])
	cmap.resize(CW * CH)
	cmap.fill(WL)
	for r in crypt_rooms:
		for y in range(int(r["y"]), int(r["y"]) + int(r["h"])):
			for x in range(int(r["x"]), int(r["x"]) + int(r["w"])):
				_cset(x, y, ST)
	# Halls [x1, y1, x2, y2, width]; an even width leans to the +x / +y side (crypt thread).
	for h in cr.get("halls", []):
		var w := int(h[4])
		var lo := -((w - 1) / 2)
		var hi := w / 2
		for y in range(mini(int(h[1]), int(h[3])) + (lo if h[1] == h[3] else 0), maxi(int(h[1]), int(h[3])) + 1 + (hi if h[1] == h[3] else 0)):
			for x in range(mini(int(h[0]), int(h[2])) + (lo if h[0] == h[2] else 0), maxi(int(h[0]), int(h[2])) + 1 + (hi if h[0] == h[2] else 0)):
				_cset(x, y, ST)
	for p in cr.get("pillars", []):
		_cset(int(p[0]), int(p[1]), WL)
	for p in cr.get("coffins", []):
		_cset(int(p[0]), int(p[1]), RO)
	if not cr.get("throne", []).is_empty():
		for q in ThroneRoom.blocked(cr["throne"]):
			_cset(q.x, q.y, RO)
	for q in BossDoors.blocked(cr.get("arenas", [])):
		_cset(q.x, q.y, RO)
	for p in cr.get("coffins", []):
		if p.size() <= 3:   # longer entries only block their tile
			_low_piece(p, "sarcophagus_open" if (int(p[0]) + int(p[1])) % 3 == 0 else "sarcophagus", float(p[2]) if p.size() > 2 else 0.0, 0.9)
	for p in cr.get("props", []):
		if str(p.get("kind", "")) == "model":
			_low_piece(p["at"], str(p["model"]), float(p.get("rot", 0.0)), float(p.get("scale", 1.0)))
		elif LOW_KINDS.has(str(p.get("kind", ""))):
			_low_piece(p["at"], str(LOW_KINDS[p["kind"]]), float(p.get("rot", 0.0)), 1.0)
	_hollow_secrets(load_json("res://data/secrets.json").get("secrets", []))


# Crypt pieces with a tile of their own that the player can jump onto and over, from the models in
# crypt_decor.glb: middle x, z, half sizes x, z and top, in metres at scale 1. The rest (statues,
# shelves, bars, lava) block their whole tile, and so do these for everyone but the player.
const LOW_MODELS := {
	"sarcophagus": [0.0, 0.0, 0.6, 1.17, 1.0], "sarcophagus_open": [0.0, 0.0, 0.6, 1.17, 1.02],
	"coffin_wood": [0.0, 0.0, 0.38, 1.0, 0.41], "coffin_open": [0.1, 0.05, 0.48, 1.0, 0.45],
	"table_mess": [0.0, 0.0, 0.75, 0.37, 0.85], "tool_table": [0.0, 0.0, 0.68, 0.33, 0.87],
	"desk": [0.0, 0.0, 0.68, 0.35, 0.85], "crates": [0.0, 0.0, 0.76, 0.42, 1.0],
	"sacks": [0.0, 0.0, 0.57, 0.33, 0.6], "barrel_broken": [0.1, -0.1, 0.5, 0.5, 0.78],
	"minecart": [0.0, 0.0, 0.65, 0.45, 0.9], "barricade": [0.0, 0.0, 0.8, 0.4, 1.0],
	"barrel": [0.0, 0.0, 0.4, 0.4, 0.94], "crate": [0.0, 0.0, 0.38, 0.38, 0.73], "campfire": [0.0, 0.0, 0.62, 0.62, 0.45],
	"boulder_b": [0.05, 0.05, 0.8, 0.75, 0.55], "fallen_pillar": [0.0, 0.0, 1.0, 0.8, 0.8],
	# Sourroot Camp (sourroot.glb)
	"gob_chair": [0.0, 0.0, 0.42, 0.36, 0.6], "gob_log": [0.0, 0.0, 0.78, 0.22, 0.34], "gob_pot": [0.0, 0.0, 0.6, 0.6, 0.85],
	"gob_table": [0.0, 0.0, 0.6, 0.6, 0.45], "gob_garden": [0.0, 0.0, 0.88, 0.4, 0.45], "gob_wood": [0.0, 0.0, 0.55, 0.42, 0.72],
	"gob_stall": [0.0, 0.0, 1.1, 0.33, 0.74],
}
# Props drawn by a kind of their own (crypt_props.gd), and the shape above that each one has.
const LOW_KINDS := {"barrel": "barrel", "crate": "crate", "sack_pile": "sacks", "campfire": "campfire"}
var low_pieces := {}      # crypt tile index -> its shape, as in obs


func _low_piece(at: Array, model: String, rot: float, sc: float) -> void:
	if not LOW_MODELS.has(model):
		return
	var m: Array = LOW_MODELS[model]
	var tx := roundi(float(at[0]))
	var ty := roundi(float(at[1]))
	if float(m[4]) * sc > LOW_TOP or tx < 0 or ty < 0 or tx >= CW or ty >= CH or cmap[ty * CW + tx] != RO:
		return
	var p := ct(float(at[0]), float(at[1]))
	var yaw := deg_to_rad(rot)
	var mid := p + Basis(Vector3.UP, yaw) * Vector3(float(m[0]), 0.0, float(m[1])) * sc
	low_pieces[ty * CW + tx] = [1, mid.x, mid.z, float(m[2]) * sc, float(m[3]) * sc, cos(yaw), sin(yaw), CRY_Y + float(m[4]) * sc]


## The low crypt piece on the tile at (x, z), or [] when there is none.
func low_piece(x: float, z: float) -> Array:
	var k := (int(floor(z / C)) - CZ0) * CW + int(floor(x / C)) - CT0
	return low_pieces.get(k, []) if low_pieces.has(k) and tile_at(x, z) == RO else []


# Hidden rooms (data/secrets.json, run by crypt_secrets.gd). They are hollow from the start, so each
# floor's cave is built with them in it, but stay rock to walk on, see and map until they are opened.
var secrets: Array = []
var hollow := {}          # crypt tile index -> id of the hidden room it belongs to


func _hollow_secrets(list: Array) -> void:
	secrets = list
	for s in secrets:
		for t in secret_tiles(s):
			hollow[t.y * CW + t.x] = str(s["id"])
		var d: Array = s["dir"]
		cr["chests"].append({"at": s["chest"], "table": str(s["table"]), "big": true, "secret": str(s["id"]),
			"rot": rad_to_deg(atan2(-float(d[0]), -float(d[1])))})


## The crypt tiles of a hidden room and the neck that leads to it.
func secret_tiles(s: Dictionary) -> Array:
	var out: Array = []
	for r in [s["neck"], s["room"]]:
		for y in range(int(r[1]), int(r[1]) + int(r[3])):
			for x in range(int(r[0]), int(r[0]) + int(r[2])):
				out.append(Vector2i(x, y))
	return out


## Copies of the two tile maps, for tiles_back().
func tiles_now() -> Array:
	return [map.duplicate(), cmap.duplicate()]


## Undoes what play did to the tiles: hidden rooms opened, boss doors shut. It writes tile by tile,
## because a crypt floor may still be being worked out on another thread that reads these maps.
func tiles_back(was: Array) -> void:
	for i in map.size():
		if map[i] != was[0][i]:
			map[i] = was[0][i]
	for i in cmap.size():
		if cmap[i] != was[1][i]:
			cmap[i] = was[1][i]


func open_secret(s: Dictionary, on := true) -> void:
	for t in secret_tiles(s):
		_cset(t.x, t.y, ST if on else WL)


func _shift_barrow_surface_into_forest() -> void:
	var entrance: Dictionary = cr.get("entrance", {})
	if entrance.is_empty():
		return
	var door: Array = entrance.get("door_tile", [])
	var outside: Array = entrance.get("outside_tile", [])
	var mound: Array = entrance.get("mound", [])
	if door.size() >= 2:
		door[1] = int(door[1]) + BARROW_SURFACE_SHIFT_Y
	if outside.size() >= 2:
		outside[1] = float(outside[1]) + BARROW_SURFACE_SHIFT_Y
	if mound.size() >= 2:
		mound[1] = int(mound[1]) + BARROW_SURFACE_SHIFT_Y
	var landmark: Dictionary = cr.get("landmark", {})
	if not landmark.is_empty():
		landmark["y"] = int(landmark.get("y", 0)) + BARROW_SURFACE_SHIFT_Y


func _cset(x: int, y: int, t: int) -> void:
	if x >= 0 and y >= 0 and x < CW and y < CH:
		cmap[y * CW + x] = t


func has_crypt() -> bool:
	return not cr.is_empty()


## Crypt tile (local) to world position on the crypt floor.
func ct(x: float, y: float) -> Vector3:
	var p := Vector3((CT0 + x) * C + C / 2.0, CRY_Y, (CZ0 + y) * C + C / 2.0)
	p.y -= sink(p.x, p.z)
	return p


# Hollows in the crypt floor that flood water lies in: the barrow.json "water" entries with a "sink", in metres.
const BASIN_SLOPE := 2.2       # metres from a basin's rim to its bottom
const BASIN_BRIM := 0.07       # how far below the floor round it the water stands
var basins: Array = []         # [middle Vector2, half size Vector2, how deep], in world metres


## How far the crypt floor lies below its usual height at a world point: 0 outside a basin.
func sink(x: float, z: float) -> float:
	for b in basins:
		var q := Vector2(absf(x - b[0].x), absf(z - b[0].y)) - (b[1] as Vector2)
		if q.x > 0.0 or q.y > 0.0:
			continue
		# metres in from the rim, which is rounded at the corners and wanders a little
		var c := q + Vector2(3.0, 3.0)
		var inside := 3.0 - c.max(Vector2.ZERO).length() - minf(maxf(c.x, c.y), 0.0)
		inside -= 0.45 + 0.28 * sin(x * 0.9 + z * 0.5) + 0.17 * sin(z * 1.7 - x * 1.3)
		return float(b[2]) * smoothstep(0.0, BASIN_SLOPE, inside)
	return 0.0


## The ground, or the top of the water where it stands over the ground: where to lay a mark so that it shows.
func wet_y(x: float, z: float) -> float:
	var y := floor_y(x, z)
	return y if y >= CRY_Y - BASIN_BRIM or not in_crypt(x, z) else CRY_Y - BASIN_BRIM


## Whether x is off the map to the west, where the rooms of the player's house stand (house.gd).
func in_house(x: float) -> bool:
	return x < HOUSE_X


## Whether a body can stand there in the room of the house that the player is in.
func _house_free(x: float, z: float, r: float, feet: float) -> bool:
	if house.is_empty() or not (house["rect"] as Rect2).grow(-r).has_point(Vector2(x, z)):
		return false
	return not house["solids"].any(func(s): return feet < float(s[2]) - TOP_CLEAR and (s[0] as Rect2).grow(r).has_point(Vector2(x, z)))


## Whether someone with their feet this high is out on the balcony of the house.
func on_deck(x: float, z: float, feet: float) -> bool:
	return not deck.is_empty() and feet > float(deck["y"]) - 0.6 and _over_deck(x, z, 0.6)


## Keeps the camera inside the room of the house the player is in, or off the wall behind the balcony.
func cam_indoors(p: Vector3, feet: Vector3) -> Vector3:
	if p.x < HOUSE_X and not house.is_empty():
		var r: Rect2 = (house["rect"] as Rect2).grow(-0.12)
		p.x = clampf(p.x, r.position.x, r.end.x)
		p.z = clampf(p.z, r.position.y, r.end.y)
	elif on_deck(feet.x, feet.z, feet.y):
		var xf: Transform3D = deck["xf"]
		var q := xf.affine_inverse() * p
		q.z = maxf(q.z, float(deck["z0"]) + 0.1)
		p = xf * q
	return p


func _over_deck(x: float, z: float, grow: float) -> bool:
	var p: Vector3 = (deck["xf"] as Transform3D).affine_inverse() * Vector3(x, 0, z)
	return absf(p.x) <= float(deck["x"]) + grow and p.z >= float(deck["z0"]) - grow and p.z <= float(deck["z1"]) + grow


func in_crypt(x: float, z: float) -> bool:
	return x >= CT0 * C


## The safe camp in the crypt (barrow.json camps) that the world point (x, z) stands in, or {}.
func camp_at(x: float, z: float) -> Dictionary:
	if not in_crypt(x, z):
		return {}
	for c in cr.get("camps", {}).get("list", []):
		var p := ct(float(c["at"][0]), float(c["at"][1]))
		if Vector2(x - p.x, z - p.z).length() <= float(c["r"]) * C:
			return c
	return {}


## [middle, metres] of each safe camp between two crypt tile columns.
func camp_grounds(x_from: int, x_to: int) -> Array:
	var out: Array = []
	for c in cr.get("camps", {}).get("list", []):
		if float(c["at"][0]) >= x_from and float(c["at"][0]) < x_to:
			var p := ct(float(c["at"][0]), float(c["at"][1]))
			out.append([Vector2(p.x, p.z), float(c["r"]) * C])
	return out


## How far into a safe camp (x, z) is: 0 outside, 1 from a few steps past its edge.
func camp_deep(x: float, z: float) -> float:
	var c := camp_at(x, z)
	if c.is_empty():
		return 0.0
	var p := ct(float(c["at"][0]), float(c["at"][1]))
	return smoothstep(0.0, 6.0, float(c["r"]) * C - Vector2(x - p.x, z - p.z).length())


## Whether a step from (x, z) to (nx, nz) goes into a safe camp. No creature takes it; one that is in there may leave.
func camp_bars(x: float, z: float, nx: float, nz: float) -> bool:
	return in_crypt(nx, nz) and not camp_at(nx, nz).is_empty() and camp_at(x, z).is_empty()


## The "was" of a camp that has moved, when (x, z) is where it used to be, or {}.
func camp_was(x: float, z: float) -> Dictionary:
	if in_crypt(x, z):
		for c in cr.get("camps", {}).get("list", []):
			var was: Dictionary = c.get("was", {})
			if not was.is_empty():
				var p := ct(float(was["at"][0]), float(was["at"][1]))
				if Vector2(x - p.x, z - p.z).length() <= float(was["r"]) * C:
					return was
	return {}


## Which crypt level (1, 2, 3...) a crypt-local tile column is on, from barrow.json "level_info"; 0 if none.
func crypt_level(lx: float) -> int:
	for li in cr.get("level_info", []):
		if lx >= float(li["x"]) and lx < float(li["x"]) + float(li["w"]):
			return int(li["n"])
	return 0


func crypt_floor(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < CW and y < CH and (cmap[y * CW + x] != WL or hollow.has(y * CW + x))


## False when a crypt wall stands between two places: nothing is seen or shot through stone. Outdoors, always true.
func crypt_sees(ax: float, az: float, bx: float, bz: float) -> bool:
	if not in_crypt(ax, az):
		return true
	var from := Vector2(ax, az)
	var to := Vector2(bx, bz)
	var steps := ceili(from.distance_to(to) / 0.5)
	for i in range(1, steps):
		var q := from.lerp(to, float(i) / steps)
		if not crypt_floor(int(floor(q.x / C - CT0)), int(floor(q.y / C - CZ0))):
			return false
	return true


func _barrow_surface() -> void:
	if cr.is_empty():
		return
	var e: Dictionary = cr["entrance"]
	var mnd: Array = e["mound"]
	ell(float(mnd[0]), float(mnd[1]), float(mnd[2]), float(mnd[3]), WL)
	var dt: Array = e["door_tile"]
	stair_hole = Rect2i(int(dt[0]) - 1, int(dt[1]) - 3, 3, 4)
	var ot: Array = e["outside_tile"]
	for y in range(int(dt[1]), int(ceil(float(ot[1]))) + 1):
		for x in range(int(dt[0]) - 2, int(dt[0]) + 3):
			if y == int(dt[1]) or gt(x, y) == TR or gt(x, y) == WL:
				if not stones.has(Vector2i(x, y)):
					st(x, y, PA if absi(x - int(dt[0])) <= 1 else G)
	var lm: Dictionary = cr.get("landmark", {})
	if not lm.is_empty():
		var found := false
		for l in landmarks:
			if str(l["id"]) == str(lm["id"]):
				found = true
		if not found:
			landmarks.append(lm)


# ---------------- walk-in buildings (starting-zone thread) ----------------
## Which way a building's door faces, as the village-kit builder places it: "s", "e" or "w".
static func door_side(b: Dictionary) -> String:
	if b.has("door_side"):
		return str(b["door_side"])
	var kind := str(b.get("kind", ""))
	if kind in ["barracks", "chapel"]:
		return "e"
	if kind == "smithy":
		return "w"
	return "s"


## The door's centre on the building's edge (world x, z) and its width in metres. The kit puts a
## door at wall piece int(n / 2) of the door side, so this follows the same count.
func door_of(b: Dictionary) -> Dictionary:
	var x0 := float(b["x"]) * C
	var z0 := float(b["y"]) * C
	var w := float(b["w"]) * C
	var dd := float(b["h"]) * C
	var side := door_side(b)
	var along := dd if side in ["e", "w"] else w
	var n := int(round(along / C))
	var t := -float(n) * C / 2.0 + C * (float(int(n / 2.0)) + 0.5)
	if b.has("door_at"):
		t = float(b["door_at"]) * C
	var dw := float(b.get("door_w", 1.4))
	var cx := x0 + w / 2.0
	var cz := z0 + dd / 2.0
	match side:
		"e":
			return {"x": x0 + w, "z": cz - t, "w": dw, "side": side}
		"w":
			return {"x": x0, "z": cz + t, "w": dw, "side": side}
		"n":
			return {"x": cx - t, "z": z0, "w": dw, "side": side}
	return {"x": cx + t, "z": z0 + dd, "w": dw, "side": side}


## A building you can walk into: open floor inside, thin walls on its outline with a gap at the door.
func _interior(b: Dictionary) -> void:
	var bx := int(b["x"])
	var by := int(b["y"])
	var bw := int(b["w"])
	var bh := int(b["h"])
	fill_rect(bx, by, bw, bh, CY)
	var x0 := bx * C
	var z0 := by * C
	var x1 := (bx + bw) * C
	var z1 := (by + bh) * C
	var th := 0.33
	var hgt := float(b.get("wall_h", 6.3))
	var dr := door_of(b)
	var half := float(dr["w"]) / 2.0
	var sides := {
		"n": [Vector2(x0, z0), Vector2(x1, z0)], "s": [Vector2(x0, z1), Vector2(x1, z1)],
		"w": [Vector2(x0, z0), Vector2(x0, z1)], "e": [Vector2(x1, z0), Vector2(x1, z1)]}
	var open_sides: Array = b.get("open", [])
	for sd in sides:
		if sd in open_sides:
			continue
		var a: Vector2 = sides[sd][0]
		var e: Vector2 = sides[sd][1]
		var horiz: bool = a.y == e.y
		var segs: Array = [[a, e]]
		if sd == dr["side"]:
			var dc := Vector2(float(dr["x"]), float(dr["z"]))
			# Each piece grows by th at both ends below, so stop th short of the opening.
			if horiz:
				segs = [[a, Vector2(dc.x - half - th, a.y)], [Vector2(dc.x + half + th, a.y), e]]
			else:
				segs = [[a, Vector2(a.x, dc.y - half - th)], [Vector2(a.x, dc.y + half + th), e]]
		for sg in segs:
			var p: Vector2 = sg[0]
			var q: Vector2 = sg[1]
			if horiz:
				add_solid(Rect2(minf(p.x, q.x) - th, p.y - th, absf(q.x - p.x) + 2.0 * th, 2.0 * th), hgt)
			else:
				add_solid(Rect2(p.x - th, minf(p.y, q.y) - th, 2.0 * th, absf(q.y - p.y) + 2.0 * th), hgt)
	for s in b.get("solids", []):
		# [x, y, w, h] in tiles, fractions allowed, for posts, a stair tower and the like.
		add_solid(Rect2(float(s[0]) * C, float(s[1]) * C, float(s[2]) * C, float(s[3]) * C), float(s[4]) if s.size() > 4 else 3.0)
	var it := {"kind": str(b.get("kind", "")), "rect": Rect2(x0, z0, x1 - x0, z1 - z0), "door": dr, "ceil": float(b.get("ceil", hgt)), "b": b}
	# "rooms": parts of the building with a lower ceiling, as [x, y, w, h, ceiling] in tiles (fractions allowed).
	it["rooms"] = b.get("rooms", []).map(func(q):
		var part := it.duplicate()
		part["rect"] = Rect2(float(q[0]) * C, float(q[1]) * C, float(q[2]) * C, float(q[3]) * C)
		part["ceil"] = float(q[4])
		return part)
	interiors.append(it)


## Blocks movement inside rect (world x, z) up to hgt metres; the camera stops at it too. top: the
## world height of its top when the player can jump onto and over it (see add_shape).
func add_solid(rect: Rect2, hgt: float = 3.0, top: float = INF) -> void:
	var tx0 := int(floor(rect.position.x / C))
	var tz0 := int(floor(rect.position.y / C))
	var tx1 := int(floor(rect.end.x / C))
	var tz1 := int(floor(rect.end.y / C))
	for tz in range(tz0, tz1 + 1):
		for tx in range(tx0, tx1 + 1):
			if not in_b(tx, tz):
				continue
			var k := tz * W + tx
			if not tile_solids.has(k):
				tile_solids[k] = []
			tile_solids[k].append([rect, hgt, top])


## True when a body of half-width r at (x, z), its feet at that height, overlaps a wall or furniture box.
func hits_solid(x: float, z: float, r: float, feet: float = -INF) -> bool:
	for s in _solids_at(x, z, r):
		if feet < float(s[2]) - TOP_CLEAR:
			return true
	return false


## The wall and furniture boxes that a body of half-width r at (x, z) overlaps.
func _solids_at(x: float, z: float, r: float) -> Array:
	var out: Array = []
	var me := Rect2(x - r, z - r, 2.0 * r, 2.0 * r)
	var seen := {}
	for o in [Vector2(-r, -r), Vector2(r, -r), Vector2(-r, r), Vector2(r, r)]:
		var k := int(floor((z + o.y) / C)) * W + int(floor((x + o.x) / C))
		if seen.has(k) or not tile_solids.has(k):
			continue
		seen[k] = true
		for s in tile_solids[k]:
			if (s[0] as Rect2).intersects(me):
				out.append(s)
	return out


## Height of the wall or furniture at (x, z) for the camera, or 0 when there is none.
func solid_h(x: float, z: float) -> float:
	if x < HOUSE_X:
		var hgt := 0.0
		for s in house.get("solids", []):
			if (s[0] as Rect2).has_point(Vector2(x, z)):
				hgt = maxf(hgt, float(s[1]))
		return hgt
	var k := int(floor(z / C)) * W + int(floor(x / C))
	if not tile_solids.has(k):
		return 0.0
	var p := Vector2(x, z)
	var best := 0.0
	for s in tile_solids[k]:
		if (s[0] as Rect2).grow(0.2).has_point(p):
			best = maxf(best, float(s[1]))
	return best


## The walk-in building that (x, z) is inside, or an empty Dictionary.
func interior_at(x: float, z: float) -> Dictionary:
	if x < HOUSE_X:
		return house
	for it in interiors:
		if (it["rect"] as Rect2).has_point(Vector2(x, z)):
			for part in it["rooms"]:
				if (part["rect"] as Rect2).has_point(Vector2(x, z)):
					return part
			return it
	return {}
