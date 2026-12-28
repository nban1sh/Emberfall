extends SceneTree
## Low things can be jumped onto and over (tables, fences, crates, barrels, boulders, crypt coffins and
## the watchtower's railings), with the game's own movement and gravity (loads the game scene):
##   godot --headless --path . --script res://tests/obstacle_jump_check.gd
## Also: walking still stops at them, nothing traps the player, nobody gets through a wall or into a
## closed part of the crypt, other people still go round, and long falls hurt but never kill.
## Prints [jump] lines; exit code 1 if something fails.
const PR := 0.35
const RUN := 7.5
var DT := 1.0 / 30.0      # the hard case: few steps to clear a top in
var main
var wd
var P
var t
var f := 0
var fails := 0
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	rng.seed = 7
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	print("[jump] ", "ok    " if cond else "FAIL  ", msg)
	if not cond:
		fails += 1


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		wd = main.wd
		P = main.P
		t = wd.tower
		_shapes()
		_furniture()
		_tower()
		_fuzz()
		_crypt()
		_falls()
		print("[jump] ", "PASS" if fails == 0 else "%d FAILED" % fails)
		quit(1 if fails > 0 else 0)
	return false


func _put(p: Vector2, up := false) -> void:
	P.x = p.x
	P.z = p.y
	P.up = up
	P.air = false
	P.vy = 0.0
	P.y = t.top_y(p.x, p.y) if up else wd.floor_y(p.x, p.y)
	P.y = main.floor_of(P)
	main.on_block = up


func _jump() -> void:
	if not P.air:
		P.air = true
		P.vy = float(main.game["jump_speed"])


func _step(d: Vector2) -> void:
	main._move_by(P, d.x * RUN * DT, d.y * RUN * DT, PR)
	main._fall(DT)


func _at() -> Vector2:
	return Vector2(P.x, P.z)


## Runs from a toward b, jumping just before what stops them. Returns whether they got there, with the
## highest place they stood on the way in _stood.
var _stood := -INF
func _over(a: Vector2, b: Vector2, jump := true) -> bool:
	_put(a)
	_stood = -INF
	for n in int(3.0 / DT):
		var d := b - _at()
		if d.length() < 0.4:
			return true
		d = d.normalized()
		var probe := _at() + d * 0.9
		if jump and not P.air and not wd.can_step(P.x, P.z, probe.x, probe.y, PR, P.up, P.y):
			_jump()
		_step(d)
		if not P.air:
			_stood = maxf(_stood, P.y)
	return false


## Whether the player can walk or jump away from where they are.
func _free() -> bool:
	var from := _at()
	var y: float = P.y
	var up: bool = P.up
	for hop in [false, true]:
		for k in 12:
			_put(from, up)
			P.y = y
			P.air = false
			main.on_block = true
			for n in int(1.2 / DT):
				if hop:
					_jump()
				_step(Vector2.from_angle(TAU * k / 12.0))
			if _at().distance_to(from) > 1.0:
				return true
	return false


## Tries a piece from 8 sides. half: how far it reaches from its middle.
func _try(c: Vector2, half: float, top: float, nm: String) -> int:
	var tried := 0
	var got := 0
	var walked := 0
	for k in 8:
		var d := Vector2.from_angle(TAU * k / 8.0)
		var a := c - d * (half + 1.3)
		var b := c + d * (half + 1.0)
		if not wd.walkable(a.x, a.y, PR) or not wd.walkable(b.x, b.y, PR) or top - wd.floor_y(a.x, a.y) > wd.LOW_TOP + 0.02:
			continue
		# something taller on the way (a stack, a wall)
		if range(11).any(func(i): return not wd.walkable(lerpf(a.x, b.x, i / 10.0), lerpf(a.y, b.y, i / 10.0), PR, top)):
			continue
		tried += 1
		if _over(a, b):
			got += 1
	if tried > 0 and got == 0:
		_ok(false, "%s at %s, top %.2f m, could not be jumped from any of %d sides" % [nm, c, top - wd.floor_y(c.x, c.y), tried])
	return tried


func _shapes() -> void:
	var low := 0
	var tried := 0
	var high := 0.0
	for o in wd.obs:
		if o[7] == INF or t.near(o[1], o[2]):
			continue
		low += 1
		var c := Vector2(o[1], o[2])
		high = maxf(high, float(o[7]) - wd.floor_y(c.x, c.y))
		if _try(c, float(o[3]) if o[0] == 0 else minf(maxf(o[3], o[4]), 2.0), o[7], "outdoor piece") > 0:
			tried += 1
	_ok(low > 100 and tried > low / 2, "%d low things outdoors, %d of them tried, tallest %.2f m" % [low, tried, high])


func _furniture() -> void:
	var seen := {}
	for k in wd.tile_solids:
		for s in wd.tile_solids[k]:
			if s[2] != INF:
				seen[s[0]] = s[2]
	var stood := 0
	for r: Rect2 in seen:
		var c := r.get_center()
		var top: float = seen[r]
		# straight at it over its nearer sides, and stop on it
		var good := false
		var tried := false
		for side in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			for along in [0.0, -0.3, 0.3]:
				var edge: Vector2 = c + side * (r.size / 2.0) + Vector2(side.y, side.x).abs() * r.size * along
				var a: Vector2 = edge + side * 1.0
				if good or not wd.walkable(a.x, a.y, PR):
					continue
				tried = true
				_over(a, edge + side * -0.15)
				for n in 30:
					_step(Vector2.ZERO)
				good = absf(P.y - top) < 0.02 or (P.y > top and P.y < wd.floor_y(c.x, c.y) + 1.5)
				if good:
					good = _free()
		if tried:
			stood += 1
			_ok(good, "furniture %.1f x %.1f m, %.2f m high at %s: stood on it and got off" % [r.size.x, r.size.y, top - wd.floor_y(c.x, c.y), c])
	_ok(stood > 10, "%d pieces of furniture tried" % stood)
	# the commander's high table: up on the platform, then onto the table from there
	var hall: Dictionary = wd.interiors.filter(func(i): return i["kind"] == "keep")[0]
	var n0: Vector2 = Vector2(hall["rect"].get_center().x, hall["rect"].position.y)
	_put(n0 + Vector2(2.0, 5.0))
	var highest := 0.0
	for n in int(2.0 / DT):
		_jump()
		_step(Vector2(0, -1) if _at().y > n0.y + 1.9 else Vector2.ZERO)
	for n in 30:
		_step(Vector2.ZERO)
	highest = P.y - wd.floor_y(P.x, P.z)
	_ok(absf(highest - 1.13) < 0.08 and _free(), "standing on the high table, %.2f m up" % highest)
	# nobody walks onto them
	for r: Rect2 in seen:
		var c := r.get_center()
		_ok(not wd.walkable(c.x, c.y, PR), "people without a jump go round the one at %s" % c)
		if r.size.x > 5.0:
			break


func _tower() -> void:
	# the low end of the ramp and every railing, both ways
	var out := 0
	var tried := 0
	var stuck := 0
	var most := 0.0
	var inside := 0
	for k in t.rails.size():
		var a: Vector2 = t.rails[k][0]
		var b: Vector2 = t.rails[k][1]
		var across := (b - a).orthogonal().normalized()
		for w in [0.12, 0.35, 0.5, 0.65, 0.88]:
			for s in [-1.0, 1.0]:
				var p: Vector2 = a.lerp(b, w) - across * s * 0.6
				var i: int = t.piece(p)
				if i < 1 or t._h(i, p) < 0.8 or not t._clear(p, p, PR):
					continue
				tried += 1
				P.max_hp = 1000.0
				P.hp = 1000.0
				_put(t.mid + p, true)
				var h0: float = P.y
				# without a jump the railing holds
				for n in 20:
					_step(across * s)
				if P.y < h0 - 2.0 or not P.up:
					inside += 1
				_put(t.mid + p, true)
				_jump()
				for n in int(1.6 / DT):
					_step(across * s)
				for n in int(1.5 / DT):
					_step(Vector2.ZERO)
				var lost: float = 1000.0 - P.hp
				most = maxf(most, lost)
				var side: float = (_at() - t.mid - a).dot(across) * s
				if side > 0.0:
					out += 1
				if P.air or not _free():
					stuck += 1
					print("[jump]   stuck after railing %d at %.2f: %s height %.2f up %s" % [k, w, _at() - t.mid, P.y - t.base_y, P.up])
	_ok(inside == 0, "walking into a railing never takes you off the tower")
	_ok(tried > 50 and out > tried * 0.8, "%d jumps at the tower's railings, %d went over" % [tried, out])
	_ok(stuck == 0, "after every one of them you can move on (%d could not)" % stuck)
	_ok(most > 200.0 and most < 600.0, "the worst fall took %.0f%% of full health" % (most / 10.0))
	# from the middle of the deck, a running jump out over the south side reaches the ground or the ramp
	P.hp = 1000.0
	_put(t.mid, true)
	_ok(_at() == t.mid and P.up and absf(P.y - t.base_y - t.DECK_H) < 0.01, "standing on the deck")
	# under the deck and the ramp, a jump doesn't lift you through the floor above
	var through := 0
	for n in 60:
		var p := Vector2(rng.randf_range(-5.5, 5.5), rng.randf_range(-5.5, 5.5))
		var q: Vector2 = t.mid + p
		if not wd.walkable(q.x, q.y, PR) or t._h(maxi(t.piece(p), 0), p) < t.HEADROOM:
			continue
		_put(q)
		for m in 60:
			_jump()
			_step(Vector2.from_angle(n) * 0.3)
			if P.up and P.y - t.base_y > 3.0:
				through += 1
	_ok(through == 0, "nobody jumps up through the ramp or the deck")


## Runs about at random, jumping all the time, in the busy places. The player must never end up inside
## something that blocks at every height, nor anywhere they can't leave.
func _fuzz() -> void:
	var places: Array = []
	for it in wd.interiors:
		if not it["b"].get("open", []).is_empty():
			continue   # no wall on every side
		places.append([str(it["kind"]), (it["rect"] as Rect2).get_center(), it])
	var inn: Dictionary = wd.d["fort"]["houses"].filter(func(h): return bool(h.get("stables", false)))[0]
	places.append(["stable yard", Vector2(float(inn["x"]) - 4.4, float(inn["y"]) + 2.1) * wd.C, {}])
	places.append(["fort square", Vector2(wd.FX, wd.FY) * wd.C, {}])
	places.append(["watchtower", t.mid + Vector2(4.2, -10.0), {}])
	var fm: Dictionary = wd.d["farm"]
	places.append(["farm", Vector2(float(fm["well"][0]), float(fm["well"][1])) * wd.C + Vector2(3, 3), {}])
	for pl in places:
		var bad := 0
		var stuck := 0
		var skipped := 0
		for go in 12:
			var s: Vector2 = wd.free_spot(pl[1].x, pl[1].y, 0.5)
			_put(s)
			var d := Vector2.from_angle(rng.randf() * TAU)
			for n in 400:
				if n % 12 == 0:
					d = d.rotated(rng.randf_range(-1.2, 1.2))
				if n % 5 == 0:
					_jump()
				var was := _at()
				_step(d)
				if _at() == was:
					d = d.rotated(rng.randf_range(1.0, 3.0))
				# walls and anything too tall to jump
				if not P.up and not wd.walkable(P.x, P.z, PR - 0.01, INF):
					bad += 1
				# out of a building only by its door
				if not pl[2].is_empty() and n > 0:
					var r: Rect2 = pl[2]["rect"]
					if r.has_point(was) and not r.has_point(_at()):
						if _at().distance_to(Vector2(pl[2]["door"]["x"], pl[2]["door"]["z"])) > 2.0:
							skipped += 1
			for n in 60:
				_step(Vector2.ZERO)
			if not _free():
				stuck += 1
				print("[jump]   stuck in the %s at %s, %.2f m up" % [pl[0], _at(), P.y - wd.floor_y(P.x, P.z)])
		_ok(bad == 0 and stuck == 0 and skipped == 0, "running and jumping in the %s: %d times in a wall, %d stuck, %d out through a wall" % [pl[0], bad, stuck, skipped])


func _crypt() -> void:
	_ok(wd.low_pieces.size() > 40, "%d low pieces in the crypt" % wd.low_pieces.size())
	for k in wd.low_pieces:
		var o: Array = wd.low_pieces[k]
		_try(Vector2(o[1], o[2]), 1.0, o[7], "crypt piece")
	# getting over them opens no part of a floor that couldn't be walked to anyway
	var opened := 0
	for li in wd.cr["level_info"]:
		var start := Vector2i(roundi(float(li["start"][0])), roundi(float(li["start"][1])))
		var walk := _reach(start, false)
		for q in _reach(start, true):
			if not walk.has(q) and not wd.low_pieces.has(q.y * wd.CW + q.x):
				opened += 1
	_ok(opened == 0, "they open no closed part of any floor (%d tiles)" % opened)


func _reach(start: Vector2i, jump: bool) -> Dictionary:
	var seen := {start: true}
	var todo: Array = [start]
	while not todo.is_empty():
		var q: Vector2i = todo.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = q + d
			if seen.has(n) or n.x < 0 or n.y < 0 or n.x >= wd.CW or n.y >= wd.CH:
				continue
			var k: int = n.y * wd.CW + n.x
			if not wd.BLOCK[wd.cmap[k]] or (jump and wd.low_pieces.has(k)):
				seen[n] = true
				todo.append(n)
	return seen


func _falls() -> void:
	P.max_hp = 100.0
	P.hp = 100.0
	main._landed(3.0)
	_ok(P.hp == 100.0, "a 3 m drop is free")
	main._landed(12.0)
	_ok(P.hp < 100.0 and P.hp > 50.0, "a 12 m drop leaves %d of 100 health" % P.hp)
	P.hp = 5.0
	main._landed(60.0)
	_ok(P.hp >= 1.0 and not P.dead, "a fall never kills")
	P.hp = 100.0
	_put(t.mid, true)
	_jump()
	_step(Vector2.ZERO)
	main.teleport(wd.ct(float(wd.cr["entrance"]["inside_tile"][0]), float(wd.cr["entrance"]["inside_tile"][1])), 0.0)
	for n in 30:
		_step(Vector2.ZERO)
	_ok(P.hp == 100.0, "going into the crypt in mid-jump costs nothing")
