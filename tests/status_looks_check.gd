extends SceneTree
## (Needs --fixed-fps 30: it counts frames.) Burning, bleeding, poisoned and frozen bodies: the right look on the right creature, off its own bones,
## in three draws however many there are, and gone again afterwards. Prints [looks] lines; exit code 1 if
## something fails. With a display, "-- shots=<folder>" also saves pictures and counts the draws:
##   xvfb-run -a godot --path . --resolution 1280x720 --fixed-fps 30 --script res://tests/status_looks_check.gd -- shots=/tmp/shots
## Further options: "at=crypt", "Low", "High", "only=pack,player".
const STEP := 1.0 / 30.0
const TYPES := ["wolf", "boar", "goblin", "skeleton", "goblin_brute", "cave_lurker", "gorrak", "brood_queen", "vhalgrath"]
var main
var cb
var P
var L
var fails := 0
var shots := ""
var only: Array = []
var home := Vector3.ZERO
var face := 0.0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
		if a.begins_with("only="):
			only = Array(a.trim_prefix("only=").split(","))
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	print("[looks] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _dot(id: String, st: String, n := 1) -> Dictionary:
	return {"id": id, "status": st, "dur": 60.0, "dot": 0.0, "tick": 100.0, "acc": 0.0, "src": P, "thr": 0.0, "stacks": n}


func _put(e, what: String) -> void:
	match what:
		"burn", "poison", "bleed":
			cb.buff(e, _dot("t_" + what, what))
		"frozen":
			cb.buff(e, {"id": "frozen", "dur": 60.0, "frozen": true, "stun": true})
		"chill":
			cb.buff(e, {"id": "chill", "status": "slow", "dur": 60.0, "slow": 0.2, "stacks": 3})


func _mob(type: String, right: float, ahead: float):
	var f := Vector3(sin(face), 0, cos(face))
	var p := home + f * ahead + f.cross(Vector3.UP) * right
	var m = cb.spawn_mob(type, [0, 0])
	m.x = p.x
	m.z = p.z
	m.y = main.wd.floor_y(p.x, p.z)
	m.hx = m.x
	m.hz = m.z
	m.max_hp = 1e7
	m.hp = 1e7
	m.neutral = true
	m.face = face + PI
	m.wander_t = 1e9
	(m.m["root"] as Node3D).position = Vector3(m.x, m.y, m.z)
	(m.m["root"] as Node3D).visible = true
	return m


func _drop(ms: Array) -> void:
	for m in ms:
		m.buffs = []
		m.dead = true
		m.respawn_at = INF
		(m.m["root"] as Node3D).visible = false
		m.x += 300.0   # its body lies about for a while
	P.buffs = []


func _shot(nm: String, wait := 1.2) -> void:
	await _frames(int(wait / STEP))
	if shots == "":
		return
	root.disable_3d = false
	await _frames(2)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(shots.path_join(nm + ".jpg"), 0.92)
	var vp := root.get_viewport()
	main.process_mode = Node.PROCESS_MODE_DISABLED   # nobody may walk into view between the two counts
	var c := []
	for on in [true, false]:
		for p in L._pools.values():
			p["mi"].transparency = 0.0
			p["mi"].layers = 1 if on else 0
		await _frames(2)
		await RenderingServer.frame_post_draw
		c.append(vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
		c.append(vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
	for p in L._pools.values():
		p["mi"].layers = 1
	main.process_mode = Node.PROCESS_MODE_INHERIT
	root.disable_3d = true
	print("[looks] %s: +%d draws, +%d triangles" % [nm, c[0] - c[2], c[1] - c[3]])
	_ok(c[0] - c[2] <= 3, nm + " takes three draws at most")


func _want(nm: String) -> bool:
	return only.is_empty() or only.has(nm)


## Ice clusters standing now. Counted by the script: without a display a MultiMesh forgets what it was given.
func _ice() -> int:
	return L._pools["ice"]["made"] if L._pools["ice"]["mi"].visible else 0


func _run() -> void:
	await _frames(5)
	main.hud.sel_class = "warrior"
	main.start_new("Tester", "#d5a074", "#2a1d14")
	var args := Array(OS.get_cmdline_user_args())
	for g in ["Low", "Medium", "High"]:
		if args.has(g):
			main.gfx.current = g
			main.apply_gfx()
	await _frames(5)
	main.hud.close_panels()
	for c in root.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	cb = main.combat
	P = main.P
	L = cb.status_looks
	P.max_hp = 1e6
	P.hp = P.max_hp
	if args.has("at=crypt"):
		var en: Dictionary = main.wd.cr["entrance"]
		main.teleport(main.wd.ct(float(en["inside_tile"][0]), float(en["inside_tile"][1])), deg_to_rad(float(en.get("inside_face_deg", 180))))
		await _frames(30)
	else:
		var w: Vector3 = main.wd.tw(main.wd.W * 0.5, main.wd.H * 0.6)
		var fs := _clearing(w)
		P.x = fs.x
		P.z = fs.y
		P.y = main.wd.floor_y(fs.x, fs.y)
	main.time_of_day = 0.42
	home = Vector3(P.x, P.y, P.z)
	face = P.face
	main.yaw = face + PI
	main.pitch = 0.3
	for m in cb.mobs:
		m.dead = true
		m.respawn_at = INF
		if not m.m.is_empty():
			(m.m["root"] as Node3D).visible = false
	P.buffs = []
	await _frames(100)
	_ok(L.on.is_empty() and L._pools.values().all(func(p): return not p["mi"].visible), "nothing is drawn while nobody has an effect")

	# which look goes with which buff
	for r in [[_dot("a", "burn"), "burn"], [_dot("a", "poison"), "poison"], [_dot("a", "bleed"), "bleed"], [{"id": "garrote", "dur": 5.0, "dot": 1.0, "tick": 9.0, "acc": 0.0, "src": P}, "bleed"]]:
		P.buffs = []
		cb.buff(P, r[0])
		_ok(L.wanted(P).keys() == [r[1]], "%s shows as %s" % [r[0]["id"], r[1]])
	for r in [[{"id": "root", "from": "nova", "root": true}, 2], [{"id": "slow", "from": "lance", "slow": 0.5}, 1], [{"id": "elite_frost", "root": true}, 2],
			[{"id": "slow", "from": "thunder", "slow": 0.5}, 0], [{"id": "root", "from": "net", "root": true}, 0], [{"id": "stun", "stun": true}, 0]]:
		P.buffs = []
		cb.buff(P, r[0].merged({"dur": 5.0}))
		_ok(int(L.wanted(P).get("cold", 0)) == r[1], "%s %s: ice %d" % [r[0]["id"], r[0].get("from", ""), r[1]])
	P.buffs = []

	# every shape of body: flames off its own bones, ice at its feet
	main.dist = 5.0
	for t in TYPES:
		if not _want(t):
			continue
		var big: bool = cb.ed["types"][t].get("boss", false)
		var m = _mob(t, 1.2, 5.0 if big else 3.0)
		await _frames(3)
		var had := [L._pools["flames"]["made"], L._pools["drops"]["made"]]
		_put(m, "burn")
		_put(m, "frozen")
		_put(m, "bleed")
		await _frames(24)
		var bd: Dictionary = L._body(m)
		var hi := -INF
		var lo := INF
		var far := 0.0
		for i in 200:
			var s: Vector3 = L._spot(m, bd)
			hi = maxf(hi, s.y - m.y)
			lo = minf(lo, s.y - m.y)
			far = maxf(far, Vector2(s.x - m.x, s.z - m.z).length())
		print("[looks] %s: size %.2f, %d bones, %d feet, flames %.2f to %.2f m high, up to %.2f m out" % [t, bd["size"], bd["bones"].size(), bd["feet"].size(), lo, hi, far])
		_ok(bd["feet"].size() == (2 if t in ["goblin", "skeleton", "goblin_brute", "gorrak", "vhalgrath"] else (4 if t in ["wolf", "boar"] else 8)) and hi > 0.5 and hi < 7.0 and far < 6.0 and lo > -0.4, t + " burns on its own body")
		_ok(_ice() == bd["feet"].size() and L._pools["flames"]["made"] - had[0] > 8 and L._pools["drops"]["made"] - had[1] > 2, t + " shows ice, flames and blood")
		await _shot("body_" + t, 0.4)
		_drop([m])
		await _frames(20)
		_ok(_ice() == 0, t + " takes its ice with it")

	for e in [P] + main.party.advs.slice(0, 2):
		_ok(L._body(e)["feet"].size() == 2, "%s has two feet" % e.name)
	L._bodies.clear()   # looked up by this check, not by an effect
	# the player, one effect at a time
	if _want("player"):
		main.dist = 3.6
		main.cam_d = 3.6
		for w in ["burn", "bleed", "poison", "frozen", "chill"]:
			P.buffs = []
			await _frames(10)
			_put(P, w)
			main.yaw = face + PI + 0.7
			main.pitch = 0.25
			await _shot("player_" + w)
		# on the run: flames and drops stay behind where they fell
		P.buffs = []
		await _frames(60)
		_put(P, "burn")
		_put(P, "bleed")
		main.yaw = face + PI * 0.5
		main.dist = 6.0
		for i in 36:
			P.x += sin(face) * 0.13
			P.z += cos(face) * 0.13
			await _frames(1)
		await _shot("player_run", 0.0)
		P.buffs = []
		P.x = home.x
		P.z = home.z

	# four monsters side by side, one effect each
	if _want("four"):
		main.yaw = face + PI + 0.15
		main.dist = 4.0
		var ms := []
		for i in 4:
			var m = _mob("goblin" if i % 2 else "skeleton", -2.7 + 1.8 * i, 3.2)
			_put(m, ["burn", "bleed", "poison", "frozen"][i])
			ms.append(m)
		await _shot("four")
		_drop(ms)
		await _frames(20)

	# a crowd, all of them burning, bleeding, poisoned and frozen
	if _want("pack"):
		main.dist = 6.0
		main.yaw = face + PI
		var ms := []
		for i in 30:
			var m = _mob(["wolf", "goblin", "skeleton"][i % 3], (i % 6 - 2.5) * 1.7, 4.0 + 1.7 * (i / 6))
			for w in ["burn", "bleed", "poison", "frozen"]:
				_put(m, w)
			ms.append(m)
		await _frames(30)
		_ok(L.on.size() == L.MOST_BODIES, "the nearest %d of a crowd show it" % L.on.size())
		var t0 := Time.get_ticks_usec()
		for i in 60:
			L.tick(STEP)
		var each := (Time.get_ticks_usec() - t0) / 60000.0
		print("[looks] 24 bodies with everything on: %.2f ms a frame here" % each)
		_ok(each < 3.0, "and it is quick")
		await _shot("pack")
		_drop(ms)
	await _frames(100)
	_ok(L.on.is_empty() and L._bodies.is_empty() and L._pools.values().all(func(p): return not p["mi"].visible), "all of it is gone afterwards")
	print("[looks] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


## Open ground near w, so that no tree stands in the picture.
func _clearing(w: Vector3) -> Vector2:
	for n in 400:
		var a := n * 2.4
		var p := Vector2(w.x + sin(a) * sqrt(n) * 3.0, w.z + cos(a) * sqrt(n) * 3.0)
		var free := true
		for k in 48:
			var q := p + Vector2.from_angle(k * 2.4) * sqrt(k) * 1.4
			free = free and main.wd.walkable(q.x, q.y, 0.4)
		if free:
			return p
	return main.wd.free_spot(w.x, w.z, 0.4)
