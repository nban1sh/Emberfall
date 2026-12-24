extends SceneTree
## Crypt walls check: what you see matches where you can go. On every floor, solid rock stays rock when
## the cave's outline is smoothed, however thin the wall, so nobody can see into a boss's room or a
## hidden room except by its door. Works on the cave's shape alone, without drawing anything.
## Prints [walls] lines; exit code 1 if something fails. Options after "--": floors=1,2,3
const WorldData = preload("res://scripts/world_data.gd")
const Cave = preload("res://scripts/crypt_cave.gd")

var wd
var fails := 0


func _initialize() -> void:
	wd = WorldData.new()
	wd.load_crypt("res://data/barrow.json")
	var only: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("floors="):
			only = Array(a.get_slice("=", 1).split(",")).map(func(n): return int(n))
	for li in wd.cr["level_info"]:
		if only.is_empty() or only.has(int(li["n"])):
			_floor(li)
	print("[walls] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[walls] FAIL ", msg)


func _floor(li: Dictionary) -> void:
	var n := int(li["n"])
	var c = Cave.new()
	c.wd = wd
	c.th = str(li["theme"])
	c.look = Cave.LOOKS[c.th]
	c.y0 = wd.CRY_Y
	c._noise()
	c._grid(int(li["x"]), int(li["x"]) + int(li["w"]))
	c._blur()
	for a in wd.cr["arenas"]:
		if int(a["level"]) != n:
			continue
		var gate := {}
		for g in a["gate"]:
			gate[Vector2i(int(g[0]), int(g[1]))] = true
		var room := Rect2i(int(a["x"]), int(a["y"]), int(a["w"]), int(a["h"]))
		var leak = _leak(c, Vector2i(int(a["inside"][0]), int(a["inside"][1])), room, gate)
		_ok(leak == null, "floor %d: the boss's room can be seen into at tile %s" % [n, leak])
	var rooms := 0
	for s in wd.secrets:
		if int(s["level"]) != n:
			continue
		rooms += 1
		# shut in from outside: the room's own tiles, with the last of the neck as its door
		var r: Array = s["room"]
		var k: Array = s["neck"]
		var door := {}
		for y in range(int(k[1]), int(k[1]) + int(k[3])):
			for x in range(int(k[0]), int(k[0]) + int(k[2])):
				door[Vector2i(x, y)] = true
		var leak = _leak(c, Vector2i(int(r[0]) + 1, int(r[1]) + 1), Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3])), door)
		_ok(leak == null, "floor %d: %s can be seen into at tile %s" % [n, s["name"], leak])
	print("[walls] floor %d: boss room and %d hidden rooms looked at" % [n, rooms])


## Spreads over the open cells from a tile inside room, never through its door. Returns the first
## walkable tile it comes out on, or null when the walls hold.
func _leak(c, from: Vector2i, room: Rect2i, door: Dictionary):
	door = door.duplicate()
	for t: Vector2i in door.keys():     # the doorway's worn jambs reach a little into the rock beside it
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not wd.crypt_floor(t.x + d.x, t.y + d.y):
				door[t + d] = true
	var start: int = c._idx((from.x - c.tx0) * Cave.SUB + 2, (from.y + Cave.PAD) * Cave.SUB + 2)
	var seen := {start: true}
	var todo: Array = [start]
	while not todo.is_empty():
		var q: int = todo.pop_back()
		var i: int = q % c.nx
		var j: int = q / c.nx
		var t := Vector2i(i / Cave.SUB + c.tx0, j / Cave.SUB - Cave.PAD)
		if not room.has_point(t) and wd.crypt_floor(t.x, t.y):
			return t
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var ii: int = i + d.x
			var jj: int = j + d.y
			if ii < 0 or jj < 0 or ii >= c.nx or jj >= c.ny:
				continue
			var p: int = c._idx(ii, jj)
			if c.f[p] > 0.0 and not seen.has(p) and not door.has(Vector2i(ii / Cave.SUB + c.tx0, jj / Cave.SUB - Cave.PAD)):
				seen[p] = true
				todo.append(p)
	return null
