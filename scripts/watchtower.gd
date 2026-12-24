extends RefCounted
## The Ranger's Watchtower as something to climb: one turn of ramp round the outside of the tower, up
## to its deck. The rest of the outdoor world has a single height at every spot. Here there are two,
## the ground and the ramp or deck above it, so whoever is on the tower carries Ent.up = true.
## This file is the plan of the ramp (heights, railings, the way up); world_builder.gd draws it.
##
## Places are metres from the tower's middle: x east, z south. The ramp starts in the north-east, where
## the road arrives, and goes south, west, north and east, never passing over itself.

const DECK_H := 12.2          # the deck above the ground at the tower's foot
const IN := 3.2               # inner and outer edge of the ramp
const OUT := 5.2
const DECK := 2.9             # half the deck's width
const FOOT_Z := -8.2          # where the ramp starts to rise
const APRON := 0.5            # level bit in front of it, still on the ground
const TOP_X := 1.1            # where the last flight reaches the top
const GATE_X1 := 2.8          # the gap in the deck's railing runs from TOP_X to here
const RAIL_Z := FOOT_Z + 0.3  # the railings start a little up the ramp
const RAIL_H := 1.1           # top of a railing above its floor: low enough to jump
const BODY := 1.2             # someone whose feet are less than this under a floor bumps into its edge
const EAVES := DECK_H + 3.8    # the roof: its lower edge, half its width there and its height
const ROOF := 3.6
const ROOF_H := 2.6
const LOW := 0.45             # up to this height you step between ground and ramp
const HEADROOM := 2.4         # less than this under the ramp and nobody walks there
const SLOPE := DECK_H / ((IN - FOOT_Z) + 2.0 * (2.0 * IN) + (TOP_X + IN))
const H1 := SLOPE * (IN - FOOT_Z)       # height of each corner
const H2 := H1 + SLOPE * 2.0 * IN
const H3 := H2 + SLOPE * 2.0 * IN

## The floor pieces in climbing order: [area, height at (0, 0), rise per metre x, rise per metre z].
var floors: Array = [
	[Rect2(IN, FOOT_Z - APRON, OUT - IN, APRON), 0.0, 0.0, 0.0],
	[Rect2(IN, FOOT_Z, OUT - IN, IN - FOOT_Z), -SLOPE * FOOT_Z, 0.0, SLOPE],
	[Rect2(IN, IN, OUT - IN, OUT - IN), H1, 0.0, 0.0],
	[Rect2(-IN, IN, 2.0 * IN, OUT - IN), H1 + SLOPE * IN, -SLOPE, 0.0],
	[Rect2(-OUT, IN, OUT - IN, OUT - IN), H2, 0.0, 0.0],
	[Rect2(-OUT, -IN, OUT - IN, 2.0 * IN), H2 + SLOPE * IN, 0.0, -SLOPE],
	[Rect2(-OUT, -OUT, OUT - IN, OUT - IN), H3, 0.0, 0.0],
	[Rect2(-IN, -OUT, TOP_X + IN, OUT - IN), H3 + SLOPE * IN, SLOPE, 0.0],
	[Rect2(TOP_X, -OUT, IN - TOP_X, OUT - IN), DECK_H, 0.0, 0.0],
	[Rect2(TOP_X, -IN, GATE_X1 - TOP_X, IN - DECK), DECK_H, 0.0, 0.0],
	[Rect2(-DECK, -DECK, 2.0 * DECK, 2.0 * DECK), DECK_H, 0.0, 0.0],
]
const FLIGHTS := [1, 3, 5, 7]
const DECK_I := 10

## Railings as [from, to]. Nobody walks past one, but the player can jump onto and over it.
var rails: Array = [
	# outside of the ramp
	[Vector2(OUT, RAIL_Z), Vector2(OUT, IN)], [Vector2(OUT, IN), Vector2(OUT, OUT)],
	[Vector2(OUT, OUT), Vector2(IN, OUT)], [Vector2(IN, OUT), Vector2(-IN, OUT)], [Vector2(-IN, OUT), Vector2(-OUT, OUT)],
	[Vector2(-OUT, OUT), Vector2(-OUT, IN)], [Vector2(-OUT, IN), Vector2(-OUT, -IN)], [Vector2(-OUT, -IN), Vector2(-OUT, -OUT)],
	[Vector2(-OUT, -OUT), Vector2(-IN, -OUT)], [Vector2(-IN, -OUT), Vector2(TOP_X, -OUT)], [Vector2(TOP_X, -OUT), Vector2(IN, -OUT)],
	[Vector2(IN, -OUT), Vector2(IN, -IN)],
	# inside of the ramp
	[Vector2(IN, RAIL_Z), Vector2(IN, IN)], [Vector2(IN, IN), Vector2(-IN, IN)],
	[Vector2(-IN, IN), Vector2(-IN, -IN)], [Vector2(-IN, -IN), Vector2(TOP_X, -IN)], [Vector2(GATE_X1, -IN), Vector2(IN, -IN)],
	# the gate and the deck
	[Vector2(TOP_X, -IN), Vector2(TOP_X, -DECK)], [Vector2(GATE_X1, -IN), Vector2(GATE_X1, -DECK)],
	[Vector2(-DECK, -DECK), Vector2(TOP_X, -DECK)], [Vector2(GATE_X1, -DECK), Vector2(DECK, -DECK)],
	[Vector2(DECK, -DECK), Vector2(DECK, DECK)], [Vector2(DECK, DECK), Vector2(-DECK, DECK)], [Vector2(-DECK, DECK), Vector2(-DECK, -DECK)],
]

var rail_tops: Array = []     # for each railing, the height of its top at both ends
var wd
var mid := Vector2.ZERO       # the tower's middle in the world, and the ground there
var base_y := 0.0


func setup(world, x: float, z: float) -> void:
	wd = world
	mid = Vector2(x, z)
	base_y = wd.ground_y(x, z)
	for s in rails:
		rail_tops.append(Vector2(rail_foot(s[0], s[1]), rail_foot(s[1], s[0])) + Vector2.ONE * RAIL_H)
	# Under the low end of the ramp there is no room to walk. In short steps, each as high as the ramp
	# over it, so that jumping off the ramp's side there clears it.
	var z1 := FOOT_Z + HEADROOM / SLOPE
	const STEPS := 16
	for i in STEPS:
		var a := lerpf(RAIL_Z, z1, float(i) / STEPS)
		var b := lerpf(RAIL_Z, z1, float(i + 1) / STEPS)
		wd.add_shape(1, x + (IN + OUT) / 2.0, z + (a + b) / 2.0, (OUT - IN) / 2.0, (b - a) / 2.0, 0.0,
			base_y + SLOPE * (b - FOOT_Z))


func near(x: float, z: float) -> bool:
	return absf(x - mid.x) < 14.0 and absf(z - mid.y) < 14.0


## Which floor piece is at p (metres from the middle), or -1.
func piece(p: Vector2) -> int:
	for i in floors.size():
		var r: Rect2 = floors[i][0]
		if p.x >= r.position.x and p.y >= r.position.y and p.x <= r.end.x and p.y <= r.end.y:
			return i
	return -1


func _h(i: int, p: Vector2) -> float:
	var f: Array = floors[i]
	return float(f[1]) + float(f[2]) * p.x + float(f[3]) * p.y


## Height of the floor a railing stands on at its end p; to is its other end.
func rail_foot(p: Vector2, to: Vector2) -> float:
	var q := p.lerp(to, 0.02)
	var n := (to - p).orthogonal().normalized() * 0.05
	# Where two floors meet at a railing (the top landing beside the first flight) it is the higher one's.
	return maxf(_h(piece(q + n), q) if piece(q + n) >= 0 else 0.0, _h(piece(q - n), q) if piece(q - n) >= 0 else 0.0)


## Whether the ramp or the deck is at (x, z) in the world.
func covers(x: float, z: float) -> bool:
	return piece(Vector2(x, z) - mid) >= 0


func on_deck(x: float, z: float) -> bool:
	return piece(Vector2(x, z) - mid) == DECK_I


## Height of the ramp or deck at (x, z), or the ground's where there is neither.
func top_y(x: float, z: float) -> float:
	var p := Vector2(x, z) - mid
	var i := piece(p)
	return base_y + _h(i, p) if i >= 0 else wd.floor_y(x, z)


## Whether someone at (x, z) is on the tower now, given whether they were a moment ago.
func still_up(up: bool, x: float, z: float) -> bool:
	var p := Vector2(x, z) - mid
	var i := piece(p)
	return i >= 0 and (up or _h(i, p) < LOW)


## Whether the floor h above the ground is under someone's feet at height f, rather than over their
## head. up: they were on the tower a moment ago, so a rising ramp still carries them.
func _under(h: float, f: float, up: bool) -> bool:
	return h < LOW or f >= h - (0.6 if up else 0.06)


## Where the player, who can jump, stands at (x, z) with their feet at that height:
## [height of the floor or railing under them, whether that is on the tower].
func stand(x: float, z: float, r: float, up: bool, feet: float) -> Array:
	var p := Vector2(x, z) - mid
	var f := feet - base_y
	var i := piece(p)
	var on := i >= 0 and _under(_h(i, p), f, up)
	var y: float = base_y + _h(i, p) if on else wd.stand_y(x, z, r, feet)
	for k in rails.size():
		var q := _on_rail(k, p)
		if q.x < r and q.y > y - base_y and f >= q.y - 0.06:
			y = base_y + q.y
			on = true
	return [y, on]


## How far p is from railing k, and how high its top is at the nearest point.
func _on_rail(k: int, p: Vector2) -> Vector2:
	var a: Vector2 = rails[k][0]
	var b: Vector2 = rails[k][1]
	var c := Geometry2D.get_closest_point_to_segment(p, a, b)
	return Vector2(c.distance_to(p), lerpf(rail_tops[k].x, rail_tops[k].y, c.distance_to(a) / a.distance_to(b)))


## Whether someone of radius r can go from (x, z) to (nx, nz), on the tower or on the ground round it.
## feet: the player's feet height, as for world_data.walkable; nobody else jumps.
func can_step(x: float, z: float, nx: float, nz: float, r: float, up: bool, feet: float = -INF) -> bool:
	var a := Vector2(x, z) - mid
	var b := Vector2(nx, nz) - mid
	if feet > -INF:
		return _can_jump(a, b, r, up, feet)
	var i := piece(b)
	var from := piece(a) if up else -1
	if i >= 0 and (from >= 0 or _h(i, b) < LOW) and _clear(a, b, r):
		return true
	if from >= 0 and _h(from, a) >= LOW:
		return false
	return wd.walkable(nx, nz, r)


func _can_jump(a: Vector2, b: Vector2, r: float, up: bool, feet: float) -> bool:
	var f := feet - base_y
	for k in rails.size():
		var q := _on_rail(k, b)
		if f >= q.y - 0.02 or f + BODY < q.y - RAIL_H:
			continue   # over it, or well below it
		# Whoever comes down beside a railing may always move away from it.
		if q.x < r and q.x < _on_rail(k, a).x - 0.0001:
			return false
		if Geometry2D.segment_intersects_segment(a, b, rails[k][0], rails[k][1]) != null:
			return false
	var i := piece(b)
	if i >= 0:
		var h := _h(i, b)
		if _under(h, f, up):
			return true
		if f > h - BODY:
			return false
	return wd.walkable(b.x + mid.x, b.y + mid.y, r, feet)


func _clear(a: Vector2, b: Vector2, r: float) -> bool:
	for s in rails:
		if Geometry2D.get_closest_point_to_segment(b, s[0], s[1]).distance_to(b) < r:
			return false
		if Geometry2D.segment_intersects_segment(a, b, s[0], s[1]) != null:
			return false
	return true


## The floor piece at p, or for someone standing on a railing the one it belongs to.
func _nearest(p: Vector2) -> int:
	var i := piece(p)
	if i >= 0:
		return i
	var best := INF
	for k in floors.size():
		var r: Rect2 = floors[k][0]
		var d := p.distance_to(p.clamp(r.position, r.end))
		if d < best:
			best = d
			i = k
	return i


## The next spot to walk to on the way from (x, z) to (tx, tz), when either is on the tower.
func waypoint(x: float, z: float, up: bool, tx: float, tz: float, t_up: bool) -> Vector2:
	var goal := Vector2(tx, tz)
	var a := Vector2(x, z) - mid
	var b := goal - mid
	var i := _nearest(a) if up else -1
	var j := _nearest(b) if t_up else -1
	if i < 0 and j < 0:
		return goal
	var cx := (IN + OUT) / 2.0
	if i < 0:
		# Round to the front of the ramp first, keeping to the side we are on.
		var off := a.x - cx
		if a.y > FOOT_Z - APRON and absf(off) > 0.5:
			return mid + Vector2(cx + signf(off) * maxf(absf(off), 1.8), FOOT_Z - APRON - 1.2)
		if absf(off) > 0.5 and a.y > FOOT_Z - APRON - 1.0:
			return mid + Vector2(cx, FOOT_Z - APRON - 1.2)
		return mid + _door(1, 0)
	if i == j:
		return goal
	if j < 0 and i == 0:
		return goal if b.y < FOOT_Z - APRON else mid + Vector2(cx + (1.8 if b.x > cx else -1.8), FOOT_Z - APRON - 1.2)
	var to := i + (1 if j > i else -1)
	if to == j and not to in FLIGHTS:
		return goal
	return mid + _door(to, i)


## Where to aim when going onto piece i from its neighbour: just inside a flight, else the middle.
func _door(i: int, from: int) -> Vector2:
	var r: Rect2 = floors[i][0]
	var c := r.get_center()
	if not i in FLIGHTS:
		return c
	var along := Vector2(float(floors[i][2]), float(floors[i][3])).normalized()
	var half := absf(along.dot(r.size)) / 2.0 - 0.8
	return c + along * half * (-1.0 if from < i else 1.0)


## Whether the straight line between two places in the world passes through the roof.
func roof_between(from: Vector3, to: Vector3) -> bool:
	var o := from - Vector3(mid.x, base_y + EAVES, mid.y)
	var d := to - from
	var lo := 0.0
	var hi := 1.0
	# inside is below 0 for each side: the underside and the four slopes
	var k := ROOF / ROOF_H
	for n in [Vector3(0, -1, 0), Vector3(1, k, 0), Vector3(-1, k, 0), Vector3(0, k, 1), Vector3(0, k, -1)]:
		var at: float = n.dot(o) - (ROOF if n.y > 0.0 else 0.0)
		var step: float = n.dot(d)
		if absf(step) < 0.00001:
			if at > 0.0:
				return false
		elif step > 0.0:
			hi = minf(hi, -at / step)
		else:
			lo = maxf(lo, -at / step)
	return lo < hi


## A camera place brought down below the eaves, by how much k says (0 not at all, 1 fully).
func under_eaves(p: Vector3, k: float) -> Vector3:
	return Vector3(p.x, lerpf(p.y, minf(p.y, base_y + EAVES - 0.35), k), p.z)


## How far along a ray the ramp or deck is hit from above, or INF.
func ray(o: Vector3, n: Vector3) -> float:
	var q := o - Vector3(mid.x, base_y, mid.y)
	var best := INF
	for f in floors:
		var down: float = n.y - float(f[2]) * n.x - float(f[3]) * n.z
		if down > -0.0001:
			continue
		var t: float = (float(f[1]) + float(f[2]) * q.x + float(f[3]) * q.z - q.y) / down
		var p := q + n * t
		if t > 0.0 and t < best and (f[0] as Rect2).has_point(Vector2(p.x, p.z)):
			best = t
	return best
