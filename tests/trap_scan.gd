extends SceneTree
## Looks for places a player can get into and not out of again, by walking, jumping onto and over things and
## dropping down, in the woods, the fort and on every crypt floor. Takes some minutes:
##   godot --headless --path . --script res://tests/trap_scan.gd [-- floors=0,3,7]     (0 is outdoors)
## Prints [trap] lines; exit code 1 if there is such a place.
const PR := 0.35
const CELL := 0.5
const STEP := 0.05
var main
var wd
var bad := 0
var g0 := Vector2.ZERO
var gw := 0
var gh := 0
var walk := PackedByteArray()
var home := PackedByteArray()    # what can be walked to and from, no jumping
var spots: Dictionary = {}       # state -> [x, z, y]: up on things, or over them
var next: Dictionary = {}        # state -> states and "home"


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	_run()


func _run() -> void:
	for i in 4:
		await process_frame
	wd = main.wd
	var floors: Array = range(0, 16)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("floors="):
			floors = Array(a.trim_prefix("floors=").split(",")).map(func(s): return int(s))
	for s in wd.secrets:
		wd.open_secret(s)
	for n in floors:
		_scan(int(n))
	print("[trap] ", "nowhere to get stuck" if bad == 0 else "%d places to get stuck" % bad)
	quit(mini(bad, 1))


func _at(i: int) -> Vector2:
	return g0 + Vector2(i % gw + 0.5, i / gw + 0.5) * CELL


func _cell(x: float, z: float) -> int:
	var a := int((x - g0.x) / CELL)
	var b := int((z - g0.y) / CELL)
	return b * gw + a if x >= g0.x and z >= g0.y and a < gw and b < gh else -1


func _scan(n: int) -> void:
	var t := Time.get_ticks_msec()
	var seeds: Array = []
	if n == 0:
		g0 = Vector2(0, wd.TOP * wd.C)
		gw = int(wd.W * wd.C / CELL)
		gh = int((wd.H - wd.TOP) * wd.C / CELL)
		var sp: Array = wd.d["spawn"]
		seeds.append(wd.tw(float(sp[0]), float(sp[1])))
	else:
		main.wb.crypt_build.build_level(n)
		var li: Dictionary = wd.cr["level_info"][n - 1]
		g0 = Vector2((wd.CT0 + float(li["x"])) * wd.C, (wd.CZ0 + float(li["y"])) * wd.C)
		gw = int(float(li["w"]) * wd.C / CELL)
		gh = int(float(li["h"]) * wd.C / CELL)
		seeds.append(wd.ct(float(li["start"][0]), float(li["start"][1])))
		for a in wd.cr["arenas"]:
			if int(a["level"]) == n:
				seeds.append(wd.ct(float(a["inside"][0]), float(a["inside"][1])))
		for s in wd.cr["stairs"]:   # and where the stairs of other floors set one down
			if wd.crypt_level(float(s["to"][0])) == n:
				seeds.append(wd.ct(float(s["to"][0]), float(s["to"][1])))
	walk.resize(0)
	walk.resize(gw * gh)
	home.resize(0)
	home.resize(gw * gh)
	for i in gw * gh:
		var p := _at(i)
		if wd.walkable(p.x, p.y, PR, wd.floor_y(p.x, p.y)):
			walk[i] = 1
	var queue: PackedInt32Array = []
	for s in seeds:
		var c := _cell(s.x, s.z)
		for d in [0, 1, -1, gw, -gw]:
			if walk[c + d] == 1 and home[c + d] == 0:
				home[c + d] = 1
				queue.append(c + d)
	var k := 0
	while k < queue.size():
		var i := queue[k]
		k += 1
		for d in [1, -1, gw, -gw]:
			var j: int = i + d
			if j >= 0 and j < walk.size() and walk[j] == 1 and home[j] == 0:
				home[j] = 1
				queue.append(j)
	# jumps from wherever something low stands in the way
	spots = {}
	next = {}
	var todo: Array = []
	var off := 0
	for i in queue:
		var p := _at(i)
		if n == 0 and wd.tower.near(p.x, p.y):
			continue
		var y: float = wd.floor_y(p.x, p.y)
		for a in 8:
			var dir := Vector2.from_angle(a * TAU / 8)
			var q := p + dir * 0.75
			var c := _cell(q.x, q.y)
			if c < 0 or walk[c] == 1 or not wd.walkable(q.x, q.y, PR, y + 1.3):
				continue
			off += 1
			var s = _jump(p, y, dir)
			if s is String and s != "home" and not next.has(s):
				next[s] = []
				todo.append(s)
	k = 0
	while k < todo.size():
		var s: String = todo[k]
		k += 1
		var at: Array = spots[s]
		var out := {}
		for a in 8:
			var dir := Vector2.from_angle(a * TAU / 8)
			for q in [_walk(Vector2(at[0], at[1]), at[2], dir), _jump(Vector2(at[0], at[1]), at[2], dir)]:
				if q == "" or q == s:
					continue
				out[q] = true
				if q != "home" and not next.has(q):
					next[q] = []
					todo.append(q)
		next[s] = out.keys()
	# which of them lead home
	var back := {}
	for s in next:
		for q in next[s]:
			if not back.has(q):
				back[q] = []
			back[q].append(s)
	var fine := {"home": true}
	var line: Array = ["home"]
	while not line.is_empty():
		for s in back.get(line.pop_back(), []):
			if not fine.has(s):
				fine[s] = true
				line.append(s)
	var lost: Array = next.keys().filter(func(s): return not fine.has(s))
	var told: Array = []
	for s in lost:
		var at: Array = spots[s]
		if told.all(func(o): return Vector2(o[0], o[1]).distance_to(Vector2(at[0], at[1])) > 4.0):
			told.append(at)
			bad += 1
			var tile := Vector2(at[0] / wd.C - 0.5, at[1] / wd.C - 0.5) - (Vector2(wd.CT0, wd.CZ0) if n > 0 else Vector2.ZERO)
			print("[trap] FAIL %s: no way out from tile (%.1f, %.1f), feet %.2f m up" % ["outdoors" if n == 0 else "floor %d" % n, tile.x, tile.y, at[2] - wd.floor_y(at[0], at[1])])
	print("[trap] %s: %d of %d open cells walked, %d jumps, %d spots up or over, %d lost, %.0f s" % ["outdoors" if n == 0 else "floor %d" % n, queue.size(), walk.count(1), off, next.size(), lost.size(), (Time.get_ticks_msec() - t) / 1000.0])


func _state(x: float, z: float, y: float) -> String:
	var c := _cell(x, z)
	if c < 0:
		return ""
	if home[c] == 1 and y - wd.floor_y(x, z) < 0.05:
		return "home"
	if x < wd.CT0 * wd.C and wd.tower.near(x, z):
		return "home"
	var s := "%d %d" % [c, roundi(y * 4.0)]
	if not spots.has(s):
		spots[s] = [x, z, y]
	return s


## Half a metre on foot, with the drop at the end of it.
func _walk(p: Vector2, y: float, dir: Vector2) -> String:
	for i in 2:
		var q := p + dir * CELL * 0.5
		if not wd.walkable(q.x, q.y, PR, y):
			return "" if i == 0 else _state(p.x, p.y, y)
		p = q
		y = minf(y, wd.stand_y(p.x, p.y, PR, y))
	return _state(p.x, p.y, y)


## A running jump (main.gd _fall), sliding round things as the player does.
func _jump(p: Vector2, y: float, dir: Vector2) -> String:
	var v := float(main.game.get("jump_speed", 7.0))
	var g := float(main.game.get("gravity", 18.0))
	var side := 1.0
	for i in 80:
		var q: Vector3 = wd.slide(p.x, p.y, dir.x * 7.5 * STEP, dir.y * 7.5 * STEP, PR, side, false, y)
		p = Vector2(q.x, q.y)
		side = q.z
		var under: float = wd.stand_y(p.x, p.y, PR, y)   # by the height before the step, or a fast fall misses a top
		y += v * STEP - 0.5 * g * STEP * STEP
		v -= g * STEP
		if y <= under:
			return _state(p.x, p.y, under)
	return ""
