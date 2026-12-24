extends SceneTree
## The watchtower can be climbed, and Tess's quest is only done at its top. Walks the ramp up and
## down with the game's own movement, leans on every railing, sends a companion and a creature up
## after the player, and saves and loads on the deck.
## Prints [tower] lines; exit code 1 if something fails. Pictures: tests/watchtower_look.gd.
var main
var t
var P
var f := 0
var fails := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	print("[tower] ", "ok    " if cond else "FAIL  ", msg)
	if not cond:
		fails += 1


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		t = main.wd.tower
		P = main.P
		_run()
	return false


func _put(e, x: float, z: float, up: bool) -> void:
	e.x = t.mid.x + x
	e.z = t.mid.y + z
	e.up = up
	e.y = main.floor_of(e)


func _up(e) -> float:
	return e.y - t.base_y


## Walks e to a spot; returns the seconds it took, or -1. Notes the steepest jump in height.
var jump := 0.0
func _walk(e, x: float, z: float, up: bool, limit: float = 40.0) -> float:
	var s := 0.0
	e.stuck = 0.0
	while s < limit:
		var y: float = e.y
		main._move_toward(e, t.mid.x + x, t.mid.y + z, 6.0, 1.0 / 60.0, up)
		e.y = main.floor_of(e)
		jump = maxf(jump, absf(e.y - y))
		s += 1.0 / 60.0
		if e.up == up and Vector2(e.x - t.mid.x - x, e.z - t.mid.y - z).length() < 0.6:
			return s
	return -1.0


func _quest_done() -> bool:
	main.qs._check_visit()
	return main.qs.prog_of("tower", 0) >= 1


func _run() -> void:
	# neighbouring floors meet at the same height
	for i in t.floors.size() - 1:
		var a: Rect2 = t.floors[i][0]
		var b: Rect2 = t.floors[i + 1][0]
		var m: Vector2 = a.intersection(b.grow(0.001)).get_center()
		_ok(absf(t._h(i, m) - t._h(i + 1, m)) < 0.02, "floor %d meets floor %d" % [i, i + 1])

	main.qs.accept("tower")
	_put(P, 0, 0, false)
	_ok(not P.up and absf(_up(P)) < 0.3 and main.wd.walkable(P.x, P.z, 0.35), "you can stand on the ground under the deck")
	_ok(not _quest_done(), "under the tower the quest is not done")

	for from in [[1.0, 0.0], [9.0, 2.0], [-9.0, 6.0], [4.2, -13.0], [0.0, 9.0]]:
		_put(P, from[0], from[1], false)
		jump = 0.0
		var s := _walk(P, 0, 0, true)
		_ok(s > 0.0 and absf(_up(P) - t.DECK_H) < 0.01, "from %s to the deck in %.1f s" % [from, s])
		_ok(jump < 0.25, "no jumps in height on the way (%.2f m)" % jump)
	_ok(_quest_done(), "on the deck the quest is done")
	var down := _walk(P, 0, 0, false)
	_ok(down > 0.0 and not P.up, "and down again, under the deck, in %.1f s" % down)

	# from every spot on the tower, no push in any direction leads off it, except at the foot
	var tried := 0
	var off := 0
	for i in range(1, t.floors.size()):
		var r: Rect2 = (t.floors[i][0] as Rect2).grow(-0.45)
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			continue
		for k in 15:
			var p := r.position + r.size * Vector2(fmod(k * 0.37, 1.0), fmod(k * 0.61, 1.0))
			if t._h(i, p) < 0.8 or not t._clear(p, p, 0.35):
				continue
			for a in 16:
				_put(P, p.x, p.y, true)
				var d: Vector2 = Vector2.from_angle(TAU * a / 16.0) * float([0.125, 0.6, 1.6][k % 3])
				tried += 1
				for n in 50:
					main._move_by(P, d.x, d.y, 0.35)
					P.y = main.floor_of(P)
					if not P.up:
						break
				# only by way of the ramp's own foot
				if not P.up and not (P.x - t.mid.x > t.IN - 2.0 and P.z - t.mid.y < t.FOOT_Z + 2.0):
					off += 1
	_ok(tried > 500 and off == 0, "%d pushes against the railings, %d fell through" % [tried, off])
	# and nobody climbs in from the side
	var into := 0
	for a in 48:
		var v := Vector2.from_angle(TAU * a / 48.0) * 12.0
		if v.x > 1.0 and v.y < -8.0:
			continue   # in front of the ramp, where you may
		_put(P, v.x, v.y, false)
		for n in 200:
			main._move_by(P, -v.x / 96.0, -v.y / 96.0, 0.35)
			P.y = main.floor_of(P)
		into += 1 if P.up else 0
	_ok(into == 0, "nobody gets on by walking at its sides and back (%d did)" % into)

	# clicking the deck and the ramp from the ground's side of things
	var o := Vector3(t.mid.x, t.base_y + 30.0, t.mid.y)
	_ok(absf(t.ray(o, Vector3.DOWN) - (30.0 - t.DECK_H)) < 0.01, "a click from above lands on the deck")

	# the camera never looks through the roof from the deck, however it is turned
	P.dead = false
	var through := 0
	for x in [-2.0, 0.0, 2.0]:
		for z in [-2.0, 0.0, 2.0]:
			_put(P, x, z, true)
			for k in 48:
				main.yaw = TAU * (k % 12) / 12.0
				main.pitch = [0.05, 0.4, 0.9, 1.35][k / 12]
				main.dist = 14.0
				main.roof_k = 1.0
				main.cam_d = 14.0
				main._update_camera()
				through += 1 if t.roof_between(Vector3(P.x, P.y + 1.6, P.z), main.cam.position) else 0
	_ok(through == 0, "the roof is never between you and the camera on the deck (%d of 432)" % through)
	_ok(t.roof_between(o, Vector3(t.mid.x, t.base_y, t.mid.y)), "from high above it is")

	# heights count in a fight
	var cb = main.combat
	var mob = cb.mobs.filter(func(x): return cb.alive(x) and not x.neutral)[0]
	_put(P, 0, 0, true)
	_put(mob, 0, 0, false)
	_ok(cb.dist(P, mob) > 10.0, "a creature right below is %.1f m away" % cb.dist(P, mob))
	_put(mob, 8, 5, false)
	mob.hx = mob.x
	mob.hz = mob.z
	mob.threat = {P: 100.0}
	P.hp = 1.0e6
	P.max_hp = 1.0e6
	var hp: float = P.hp
	for n in 60 * 25:
		cb._mob_ai(mob, 1.0 / 60.0)
		mob.y = main.floor_of(mob)
		if P.hp < hp:
			break
	_ok(mob.up and P.hp < hp, "a creature you anger comes up the ramp and bites (%.1f m up)" % _up(mob))
	mob.threat.clear()
	mob.dead = true

	# companions
	var e = main.party.advs[0]
	e.in_party = true
	_put(e, 4.2, -12.0, false)
	for n in 60 * 20:
		main.party._ai_member(e, 1.0 / 60.0)
		e.y = main.floor_of(e)
	_ok(e.up and cb.dist(e, P) < 3.0, "a companion follows to the top")
	_put(P, 4.2, -13.0, false)
	for n in 60 * 20:
		main.party._ai_member(e, 1.0 / 60.0)
		e.y = main.floor_of(e)
	_ok(not e.up and cb.dist(e, P) < 5.0, "and back down")
	e.in_party = false

	# saves
	_put(P, 1.0, 1.0, true)
	P.hp = 10.0
	P.max_hp = 100.0
	main._save()
	var sv: Dictionary = main._read_save()
	_ok(bool(sv.get("up", false)), "the save knows you are up there")
	for old in [false, true]:
		if old:
			sv.erase("up")
			var w := FileAccess.open(main.SAVE_PATH, FileAccess.WRITE)
			w.store_string(JSON.stringify(sv))
			w.close()
		_put(main.P, 30, 30, false)
		main.continue_game()
		P = main.P
		P.y = main.floor_of(P)
		_ok(P.up != old and (old or absf(_up(P) - t.DECK_H) < 0.01), "loading %s puts you %s" % ["an older save" if old else "it", "on the ground" if old else "on the deck"])
	print("[tower] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
