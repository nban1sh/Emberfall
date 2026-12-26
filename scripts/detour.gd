extends RefCounted
## A way round something wide. Creatures steer straight at whom they chase and slide off what is in the
## way (main.gd _move_toward), which gets them round a tree but not round a broad boulder. One that comes
## no nearer for a moment looks for a way here and walks it (combat.gd _mob_ai).
const CELL := 0.7        # metres between the places looked at
const MOST := 250        # places looked at before giving up
const PATIENCE := 0.7    # seconds without getting nearer before looking for a way
const AHEAD := 6.0       # metres of open ground towards the target that end a detour
const ROOM := 0.35       # a little more than a creature's 0.3, so it doesn't catch on corners
const SIDES := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]


## Where m should walk to get at the place to: the next corner of its detour, or to itself.
static func toward(wd, m, to: Vector2, dt: float) -> Vector2:
	var at := Vector2(m.x, m.z)
	var s: Dictionary = m.ex.get("detour", {})
	if s.is_empty():
		s = {"best": INF, "t": 0.0, "way": [], "to": to, "left": 0.0}
		m.ex["detour"] = s
	var way: Array = s["way"]
	if not way.is_empty():
		s["left"] = float(s["left"]) - dt
		if at.distance_to(way[0]) < 0.45:
			way.pop_front()
		if float(s["left"]) <= 0.0 or to.distance_to(s["to"]) > 3.0:
			way.clear()
		if not way.is_empty():
			return way[0]
		s["best"] = INF
	var d := at.distance_to(to)
	if d < float(s["best"]) - 0.2:
		s["best"] = d
		s["t"] = 0.0
		return to
	s["t"] = float(s["t"]) + dt
	if float(s["t"]) < PATIENCE:
		return to
	s["best"] = d
	s["t"] = 0.0
	if open(wd, at, to):
		return to   # nothing in the way: the target is running
	s["way"] = find(wd, at, to)
	if s["way"].is_empty():
		s["t"] = -3.0   # no way round: not again for a while
		return to
	s["to"] = to
	s["left"] = 10.0
	return s["way"][0]


## Whether the next few metres from a towards b are free to walk.
static func open(wd, a: Vector2, b: Vector2, most: float = AHEAD) -> bool:
	var far := minf(a.distance_to(b), most)
	var dir := (b - a).normalized()
	var was := a
	var n := ceili(far / 0.35)
	for i in range(1, n + 1):
		var p := a + dir * far * i / n
		if not _free(wd, was, p):
			return false
		was = p
	return true


static func _free(wd, a: Vector2, b: Vector2) -> bool:
	return wd.can_step(a.x, a.y, b.x, b.y, ROOM, false) and not wd.camp_bars(a.x, a.y, b.x, b.y)


## The corners of a way from a to where b can be walked at straight, or [] if there is none nearby.
static func find(wd, a: Vector2, b: Vector2) -> Array:
	var from := {Vector2i.ZERO: Vector2i.ZERO}
	var cost := {Vector2i.ZERO: 0.0}
	var free := {}
	var edge := {Vector2i.ZERO: a.distance_to(b)}   # places still to look at, and how good they seem
	var looked := 0
	while not edge.is_empty() and looked < MOST:
		looked += 1
		var c := Vector2i.ZERO
		var least := INF
		for e in edge:
			if edge[e] < least:
				least = edge[e]
				c = e
		edge.erase(c)
		var p := a + Vector2(c) * CELL
		if c != Vector2i.ZERO and open(wd, p, b):
			var cells: Array = [p]
			while c != Vector2i.ZERO:
				c = from[c]
				cells.push_front(a + Vector2(c) * CELL)
			return _corners(wd, cells)
		for s in SIDES:
			var q: Vector2i = c + s
			if not free.has(q):
				free[q] = _free(wd, p, a + Vector2(q) * CELL)
			if not free[q] or (s.x != 0 and s.y != 0 and not (free.get(c + Vector2i(s.x, 0), false) and free.get(c + Vector2i(0, s.y), false))):
				continue
			var g: float = cost[c] + Vector2(s).length() * CELL
			if g < float(cost.get(q, INF)):
				cost[q] = g
				from[q] = c
				edge[q] = g + (a + Vector2(q) * CELL).distance_to(b)
	return []


## Leaves out the places between two that see each other. The first is where the walker stands.
static func _corners(wd, cells: Array) -> Array:
	var out: Array = []
	var i := 0
	while i < cells.size() - 1:
		var j := i + 1
		while j + 1 < cells.size() and open(wd, cells[i], cells[j + 1], INF):
			j += 1
		out.append(cells[j])
		i = j
	return out
