extends SceneTree
## Pictures of the crypt's surprises (scripts/crypt_surprises.gd) on one floor: its shrine, the oil before
## and after it is lit, a prisoner, and the hunter glimpsed and striking. Run it with a window:
##   xvfb-run -a godot --path . --resolution 1280x720 --script res://tests/surprises_look.gd -- floor=5 shots=<folder>
## Options: a preset (Low Medium High), "only=shrine,oil,fire,prisoner,glimpse,strike,window" (window: with "hud"), "hud" to keep the interface,
## "turn=40" degrees to look from the side.
var game


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var args := Array(OS.get_cmdline_user_args())
	var opt := {"floor": "1", "shots": "user://surprises", "turn": "0", "only": "shrine,oil,fire,prisoner,glimpse,strike"}
	for a in args:
		if a.contains("="):
			opt[a.get_slice("=", 0)] = a.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(opt["shots"])
	root.disable_3d = true
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await _frames(2)
	game.start_new("Test", game.p_skin, game.p_hair)
	for p in ["Low", "Medium", "High"]:
		if args.has(p):
			game.gfx.current = p
	game.apply_gfx()
	game.god_mode = true
	var n := int(opt["floor"])
	var s: Array = game.wd.cr["level_info"][n - 1]["start"]
	game.teleport(game.wd.ct(float(s[0]), float(s[1])), PI)
	await _frames(12)
	var su = game.crypt.surprises
	for m in game.combat.mobs.duplicate():     # nobody else in the picture
		if game.wd.in_crypt(m.x, m.z):
			game.combat.mobs.erase(m)
			game.ents.erase(m)
			m.m["root"].visible = false
	for what in opt["only"].split(","):
		var at: Vector3
		var off := 4.2
		match what:
			"shrine", "window":
				at = su.plan[n]["shrine"]["pos"]
				off = 2.8
			"oil", "fire":
				at = su.plan[n]["oils"][0]["pos"]
				off = 6.0
			"prisoner":
				su.force("prisoner")
				at = su._pos(su.escort["e"])
				off = 2.8
			_:
				if su.hunt.is_empty():
					su.force("hunter")
				at = su.plan[n]["oils"][1]["pos"]
				if su.hunt["e"] == null:
					su._make_hunter(at)
				off = 11.0 if what == "glimpse" else 4.0
		var from = su._around(at, off * 0.85, off * 1.1)
		if from == null:
			from = at + Vector3(0, 0, 3)
		game.teleport(from, atan2(at.x - from.x, at.z - from.z))
		game.pitch = 0.32
		game.yaw += deg_to_rad(float(opt["turn"]))
		game.dist = 6.0
		if what == "fire":
			await _frames(6)
			for k in 3:      # some of the floor's dead caught in it
				var q: Vector3 = at + Vector3(sin(k * 2.1), 0, cos(k * 2.1)) * 1.1
				var types: Array = game.wd.cr["spawns"].keys().filter(func(t): return game.wd.crypt_level(float(game.wd.cr["spawns"][t][0][0])) == n and not game.combat.ed["types"][t].get("rare", false))
				var m = game.combat.spawn_mob(types[k % types.size()], [q.x / game.wd.C - 0.5, q.z / game.wd.C - 0.5, 5, 5])
				m.face = atan2(from.x - q.x, from.z - q.z)
			su.light_oil(su.plan[n]["oils"][0])
			Engine.time_scale = 0.5
		elif what == "window":
			su._open_shrine(su.plan[n]["shrine"])
		elif what in ["glimpse", "strike"]:
			su._hide_hunter()
			su._show_hunter(at)
			su.hunt["state"] = "glimpse"
			su.hunt["t"] = 1e6
			su.hunt["e"].label.layers = 0
			su.hunt["e"].threat.clear()
			if what == "strike":
				su._attack()
		root.disable_3d = false
		await _frames(7)
		if not args.has("hud"):
			for c in root.find_children("*", "CanvasLayer", true, false):
				c.visible = false
		await _frames(1)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s_%d.png" % [opt["shots"], what, n])
		Engine.time_scale = 1.0
		root.disable_3d = true
		print("[look] ", what, " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	quit(0)
