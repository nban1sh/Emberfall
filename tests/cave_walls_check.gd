extends SceneTree
## Crypt walls check: on every floor the rock between two halls stays solid, so no wall shows a gap
## that can be seen through but not walked through, and every floor tile is still open ground.
## Works out each floor's cave outline the way crypt_cave.gd does (no meshes) and looks at the middle
## of every rock tile. Prints [walls] lines; exit code 1 if something fails.
const CryptCave := preload("res://scripts/crypt_cave.gd")
var main
var f := 0
var fails := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[walls] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		for li in main.wd.cr["level_info"]:
			_floor(li)
		print("[walls] ", "PASS" if fails == 0 else "%d FAILED" % fails)
		quit(1 if fails > 0 else 0)
	return false


func _floor(li: Dictionary) -> void:
	var wd = main.wd
	var c = CryptCave.new()
	c.wd = wd
	c.th = str(li.get("theme", "barrow"))
	c.look = CryptCave.LOOKS[c.th if CryptCave.LOOKS.has(c.th) else "barrow"]
	c._noise()
	var x0 := int(li["x"])
	var x1 := x0 + int(li["w"])
	c._grid(x0, x1)
	c._blur()
	var sub: int = CryptCave.SUB
	var gaps := 0
	var thin := 0
	var shut := 0
	var first := ""
	for ty in range(0, int(wd.CH)):
		for tx in range(x0, x1):
			var open: bool = wd.crypt_floor(tx, ty)
			var i0: int = (tx - c.tx0) * sub
			var j0: int = (ty + CryptCave.PAD) * sub
			if open:
				# floor tiles: their middle is open ground
				if c.f[c._idx(i0 + sub / 2, j0 + sub / 2)] <= 0.0:
					shut += 1
				continue
			if c.island[c._idx(i0, j0)] == 1:
				continue   # a lone rock, drawn as a column
			# a wall one tile thick, with floor on both sides
			var between: bool = (wd.crypt_floor(tx - 1, ty) and wd.crypt_floor(tx + 1, ty)) \
					or (wd.crypt_floor(tx, ty - 1) and wd.crypt_floor(tx, ty + 1))
			if between:
				thin += 1
			var hole := false
			for dj in range(1, sub - 1):
				for di in range(1, sub - 1):
					if c.f[c._idx(i0 + di, j0 + dj)] > 0.0:
						hole = true
			if hole:
				gaps += 1
				if first == "":
					first = "%d,%d" % [tx, ty]
	print("[walls] floor %d (%s): %d thin walls, %d rock tiles open in the middle%s, %d floor tiles shut" %
			[int(li["n"]), c.th, thin, gaps, (" (first at " + first + ")") if gaps > 0 else "", shut])
	_ok(gaps == 0, "floor %d: %d rock tiles have a see-through gap, first at %s" % [int(li["n"]), gaps, first])
	_ok(shut == 0, "floor %d: %d floor tiles drawn as rock" % [int(li["n"]), shut])
