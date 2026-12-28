extends SceneTree
## Pictures of every caster spell and every fighter's move, a few moments of each, in the woods or in the crypt, and what it adds
## to draw. Run it with a window and a fixed clock:
##   xvfb-run -a godot --path . --resolution 960x540 --fixed-fps 30 --script res://tests/spells_look.gd -- out=/tmp/shots
## Options after "--": "only=bolt,nova", "at=crypt", one preset (Low Medium High), "still" for no pictures.
## Prints [spell] lines; exit code 1 if a spell has no look, draws too much or leaves something behind.

## id: [class, specialization, moments to look at in seconds after letting go]
const SPELLS := {
	"bolt": ["arcanist", "", [-0.3, 0.1, 0.24, 0.5]], "lance": ["arcanist", "", [-0.3, 0.07, 0.24, 0.36]],
	"nova": ["arcanist", "", [0.14, 0.3, 0.6, 1.4]], "blink": ["arcanist", "", [0.1, 0.3]],
	"ward": ["arcanist", "", [0.2, 0.6, 1.5]], "blast": ["arcanist", "", [0.07, 0.2, 0.36]],
	"flamestrike": ["arcanist", "", [0.14, 0.4, 0.9, 1.4]],
	"scorch": ["arcanist", "pyre", [0.07, 0.34]], "flashover": ["arcanist", "pyre", [0.1, 0.3]],
	"cinderfall": ["arcanist", "pyre", [0.2, 0.44, 0.8, 1.4]],
	"rimebolt": ["arcanist", "rime", [0.07, 0.36]], "splinter": ["arcanist", "rime", [0.07, 0.3]],
	"hailstorm": ["arcanist", "rime", [0.2, 0.5, 0.9]], "shatter": ["arcanist", "rime", [0.1, 0.3]],
	"deep_winter": ["arcanist", "rime", [0.2, 0.5, 1.0]],
	"smite": ["cleric", "", [-0.3, 0.14, 0.34]], "sear": ["cleric", "", [0.14, 0.34]],
	"mend": ["cleric", "", [0.14, 0.4]], "renew": ["cleric", "", [0.14, 0.4]], "bulwark": ["cleric", "", [0.2, 1.2]],
	"holynova": ["cleric", "", [0.14, 0.34, 0.6]], "sanctuary": ["cleric", "", [0.2, 0.5]],
	"daybreak": ["cleric", "vigil", [0.14, 0.4]], "guardian_light": ["cleric", "vigil", [0.2, 1.2]],
	"wings_of_dawn": ["cleric", "reckoning", [0.2, 0.5]],
	"hallowed_strike": ["cleric", "reckoning", [0.14, 0.2]], "hammerfall": ["cleric", "reckoning", [0.14, 0.27, 0.5]],
	"strike": ["warrior", "", [0.14, 0.2, 0.3]], "charge": ["warrior", "", [0.14, 0.34, 0.5]], "bash": ["warrior", "", [0.17, 0.27]],
	"sweep": ["warrior", "", [0.14, 0.24, 0.34]], "wind": ["warrior", "", [0.2, 0.5]],
	"thunder": ["warrior", "", [0.17, 0.27, 0.6]], "wall": ["warrior", "", [0.2, 1.0]],
	"retribution": ["warrior", "bulwark", [0.14, 0.2, 0.34]], "hold_line": ["warrior", "bulwark", [0.2, 1.0]],
	"reave": ["warrior", "reaver", [-0.1, 0.14, 0.24, 0.34]], "sever": ["warrior", "reaver", [0.14, 0.2, 0.34]],
	"pommel": ["warrior", "reaver", [0.17, 0.27]], "red_haze": ["warrior", "reaver", [0.2, 1.0]],
	"cut": ["stalker", "", [0.14, 0.2]], "garrote": ["stalker", "", [0.14, 0.27]], "jab": ["stalker", "", [0.1, 0.2]],
	"fan": ["stalker", "", [0.14, 0.24]], "evasion": ["stalker", "", [0.2, 1.0]],
	"evis": ["stalker", "", [0.14, 0.24, 0.34]], "gouge": ["stalker", "", [0.1, 0.24]],
	"twinstrike": ["stalker", "gladiator", [0.14, 0.24, 0.34]], "thumbs_down": ["stalker", "gladiator", [0.14, 0.24]],
	"crossguard": ["stalker", "gladiator", [0.2, 1.0]], "rouse": ["stalker", "assassin", [0.17, 0.27, 0.5]]}
const STEP := 1.0 / 30.0
const MOST_DRAWS := 30      # what one spell may add at its busiest moment
const MOST_TRIS := 20000

var game: Node
var fails := 0
var most := [0, 0]


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _arg(prefix: String, def: String) -> String:
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with(prefix):
			return str(a).substr(prefix.length())
	return def


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[spell] FAIL ", msg)


func _count() -> Array:
	var vp := root.get_viewport()
	return [vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)]


func _run() -> void:
	var args := Array(OS.get_cmdline_user_args())
	var out := _arg("out=", "user://")
	var crypt := _arg("at=", "") == "crypt"
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await _frames(2)
	game.hud.sel_class = "arcanist"
	game.start_new("Test", game.p_skin, game.p_hair)
	for p in ["Low", "Medium", "High"]:
		if args.has(p):
			game.gfx.current = p
			game.apply_gfx()
	for c in root.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	var cb = game.combat
	var P = game.P
	if crypt:
		var e: Dictionary = game.wd.cr["entrance"]
		game.teleport(game.wd.ct(float(e["inside_tile"][0]), float(e["inside_tile"][1])), deg_to_rad(float(e.get("inside_face_deg", 180))))
	else:
		var w: Vector3 = game.wd.tw(game.wd.W * 0.5, game.wd.H * 0.6)
		var fs := _clearing(w)
		P.x = fs.x
		P.z = fs.y
		P.y = game.wd.floor_y(fs.x, fs.y)
	game.time_of_day = float(_arg("tod=", "0.42"))
	var face: float = float(_arg("face=", str(P.face)))
	var home := Vector3(P.x, P.y, P.z)
	var before := _leftovers()   # the crypt's own fires use the same shaders
	var only := _arg("only=", "").split(",", false)
	var spec := "-"
	root.disable_3d = true
	var m = null
	for id in SPELLS:
		if not only.is_empty() and not only.has(id):
			continue
		var s: Array = SPELLS[id]
		if str(s[0]) + str(s[1]) != spec:
			spec = str(s[0]) + str(s[1])
			game.p_class = s[0]
			P.lv = game.combat.level_for_power(30)
			game.talents.reset()
			cb.set_class(s[0])
			if s[1] != "":
				cb.now += 100.0   # not possible in a fight
				P.buffs = []
				game.talents.choose_spec(s[1])
			_wear(s[0], s[1])
			for x in cb.mobs.duplicate():
				x.dead = true
				x.respawn_at = INF
				(x.m["root"] as Node3D).visible = false
			m = cb.mobs.filter(func(x): return x.mob_type == "barrow_skeleton" or x.mob_type == "wolf")[0]
		if not cb.abil.has(id):
			_ok(false, id + " is not on the bar")
			continue
		var a: Dictionary = cb.abil[id]
		_ok(a.has("spell") or a.has("strike"), id + " has no look")
		P.x = home.x
		P.z = home.z
		P.y = home.y
		P.face = face
		P.hp = 5000.0
		P.max_hp = 5000.0
		P.buffs = []
		P.cds = {}
		P.auto = null
		game.talents.resolve = 3
		P.rage = 1000.0
		m.dead = false
		m.evading = false
		m.max_hp = 1.0e7
		m.hp = m.max_hp
		m.buffs = []
		m.threat = {}
		m.neutral = true
		var far := 6.0 if a.has("spell") else (12.0 if id == "charge" else 2.2)   # blows are struck up close
		m.x = P.x + sin(face) * far
		m.z = P.z + cos(face) * far
		m.y = game.wd.floor_y(m.x, m.z)
		m.hx = m.x
		m.hz = m.z
		m.ex["kindling"] = 0
		(m.m["root"] as Node3D).visible = true
		(m.m["root"] as Node3D).position = Vector3(m.x, m.y, m.z)
		cb.buff(m, {"id": "held", "dur": 60.0, "stun": true})
		if id == "shatter":
			game.talents.casters.freeze(m, 8.0)
		P.target = m
		game.yaw = face + PI + 0.45
		game.pitch = 0.32
		await _frames(24)
		root.disable_3d = false
		await _frames(2)
		var base := _count()
		root.disable_3d = true
		most = [0, 0]
		var cast := float(a.get("cast", 0.0))
		var ms := 0.0
		if cast > 0.0:
			P.cast = {"id": id, "t": cast - 0.5, "total": cast, "target": m if str(a.get("target", "")) != "ally" else P}
			await _wait_shots(id, s[2], out, base)
		else:
			var t0 := Time.get_ticks_usec()
			cb._resolve(id, m if str(a.get("range", "")) != "self" and str(a.get("target", "")) != "ally" else P)
			ms = (Time.get_ticks_usec() - t0) / 1000.0
		P.auto = null   # no staff bolts in between
		var i := 0
		var t := 0.0
		while t < 2.9:
			await _frames(1)
			t += STEP
			while i < s[2].size() and float(s[2][i]) <= t:
				if float(s[2][i]) > 0.0:
					await _shoot(out, id, i, base)
				i += 1
		var left := _leftovers() - before
		print("[spell] %-14s +%d draws, +%d triangles, %d left behind%s" % [id, most[0], most[1], left, ", %.1f ms to let go" % ms if ms > 0.0 else ""])
		_ok(most[0] <= MOST_DRAWS and most[1] <= MOST_TRIS, id + " draws too much")
		_ok(left <= 0, id + " leaves nodes in the world")
	print("[spell] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	game.queue_free()
	await _frames(2)
	quit(1 if fails > 0 else 0)


## The first crypt set of a class, with the weapons that a specialization's moves ask for.
func _wear(cls: String, spec_id: String) -> void:
	var it = game.items
	it.equip = {}
	for id in it.defs:
		var d: Dictionary = it.defs[id]
		if int(d.get("section", 0)) != 1 or not cls in d.get("classes", []) or (d.has("specs") and not spec_id in d["specs"]):
			continue
		if cls == "warrior" and str(d["piece"]) in (["weapon", "shield"] if spec_id == "reaver" else ["great"]):
			continue
		for i in 2 if d.get("pair", false) else 1:
			it.equip[it.slot_for(id)] = id
	it._refresh_stats()
	game.refresh_gear_look()


## Open ground near w, so that no tree stands in the picture.
func _clearing(w: Vector3) -> Vector2:
	for n in 400:
		var a := n * 2.4
		var p := Vector2(w.x + sin(a) * sqrt(n) * 3.0, w.z + cos(a) * sqrt(n) * 3.0)
		var free := true
		for k in 48:
			var q := p + Vector2.from_angle(k * 2.4) * sqrt(k) * 1.4
			free = free and game.wd.walkable(q.x, q.y, 0.4)
		if free:
			return p
	return game.wd.free_spot(w.x, w.z, 0.4)


## Pieces of a spell still in the world, apart from the hidden set that warms up the shaders.
func _leftovers() -> int:
	var n := 0
	for c in game.world_root.get_children():
		if c is GeometryInstance3D and c.material_override is ShaderMaterial and c.material_override.shader.resource_path.get_file().get_slice("_", 0) in ["spell", "strike", "war", "light", "ward", "arcane", "fire"]:
			n += 1
	return n


## Until the cast is done, with a picture just before.
func _wait_shots(id: String, at: Array, out: String, base: Array) -> void:
	var t := -0.5
	while game.P.cast != null:
		await _frames(1)
		t += STEP
		if float(at[0]) < 0.0 and absf(t - float(at[0])) < STEP * 0.5:
			await _shoot(out, id, 0, base)


## The world is only drawn for the pictures: a software renderer takes a second or more for each.
func _shoot(out: String, id: String, i: int, base: Array) -> void:
	root.disable_3d = false
	await _frames(1)
	await RenderingServer.frame_post_draw
	var c := _count()
	most = [maxi(most[0], c[0] - base[0]), maxi(most[1], c[1] - base[1])]
	root.disable_3d = true
	if Array(OS.get_cmdline_user_args()).has("still"):
		return
	root.get_texture().get_image().save_jpg(out.path_join("%s_%d.jpg" % [id, i]), 0.9)
