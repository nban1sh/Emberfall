extends SceneTree
## Crypt monsters notice only what they can see: not through walls, by themselves or called by a
## packmate. Exit code 1 if something fails.
var main
var fails := 0


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	print("[wallnotice] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


## Two floor places close enough to be noticed, with wall between them and no camp near.
func _wall_pair() -> Array:
	var wd = main.wd
	for cy in range(2, wd.CH - 2):
		for cx in range(2, wd.CW - 4):
			if not wd.crypt_floor(cx, cy) or wd.crypt_floor(cx + 1, cy):
				continue
			for k in range(2, 6):
				if cx + k >= wd.CW or not wd.crypt_floor(cx + k, cy):
					continue
				var a: Vector3 = wd.ct(cx, cy)
				var b: Vector3 = wd.ct(cx + k, cy)
				if a.distance_to(b) < 5.5 and wd.walkable(a.x, a.z, 0.4) and wd.walkable(b.x, b.z, 0.4) \
						and not main.combat.near_fort(a.x, a.z) and not main.combat.near_fort(b.x, b.z):
					return [a, b]
				break
	return []


func _put(e, p: Vector3) -> void:
	e.x = p.x
	e.z = p.z
	e.y = main.floor_of(e)


func _rest(m) -> void:
	m.threat.clear()
	m.evading = false
	m.neutral = false
	m.scan = 0.0
	m.has_target = false
	m.wander_t = 100.0


func _run() -> void:
	for i in 10:
		await process_frame
	main.start_new("Tester", "#d5a074", "#2a1d14")
	for i in 10:
		await process_frame
	main.set_process(false)
	var cb = main.combat
	var pair := _wall_pair()
	_ok(not pair.is_empty(), "found a crypt wall with floor on both sides")
	if pair.is_empty():
		quit(1)
		return
	var mobs: Array = main.crypt.all_mobs().filter(func(m): return not m.dead and m.elite.is_empty() \
			and (main.fights == null or not main.fights.owns(m)))
	var near = mobs[0]
	var far = mobs[1]
	var P = main.P
	_put(P, pair[0])
	P.lv = far.lv
	near.lv = far.lv
	_put(far, pair[1])
	_rest(far)
	cb._mob_ai(far, 0.05)
	_ok(far.threat.is_empty(), "one behind a wall doesn't notice you (%.1f m)" % cb.dist(far, P))

	_put(near, pair[0])
	_rest(near)
	_rest(far)
	cb._mob_ai(near, 0.05)
	_ok(near.threat.has(P), "one that can see you does")
	_ok(far.threat.is_empty(), "and doesn't call one that can see neither of you")

	_put(far, pair[0])
	_rest(near)
	_rest(far)
	cb._mob_ai(near, 0.05)
	_ok(far.threat.has(P), "but still calls a packmate in the open")
	quit(1 if fails > 0 else 0)
