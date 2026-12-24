extends SceneTree
## Counts what the outdoor areas cost to draw: draw calls and triangles for the picture and for the
## shadow maps, on each graphics preset, looking four ways from each spot. Counts don't depend on the
## graphics card, so they can be compared before and after a change. Run it with a window:
##   xvfb-run -a godot --path . --resolution 1920x1080 --script res://tests/frame_cost.gd
## Options after "--": presets to measure (Low Medium High), "parts" to also list what each kind of
## object adds, "shots" to save user://shot_<spot>_<preset>_<n>.png at full size, "at=fort" for one spot
## (also crypt waystones: at=barrow, at=gaol, at=deep, at=vault), "tile=120,80" to stand anywhere on the map.

const SPOTS := ["ruins", "woods", "fort"]
const CRYPT_SPOTS := ["barrow", "gaol", "deep", "vault", "court"]   # measured only when asked for
var game: Node
var args: Array = []


func _initialize() -> void:
	args = Array(OS.get_cmdline_user_args())
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await _frames(2)
	game.start_new("Test", game.p_skin, game.p_hair)
	var vp := root.get_viewport()
	if not args.has("shots"):
		vp.scaling_3d_scale = 0.25
	var presets: Array = game.gfx.order.filter(func(p): return args.has(p))
	if presets.is_empty():
		presets = game.gfx.order
	var spots: Array = (SPOTS + CRYPT_SPOTS).filter(func(s): return args.has("at=" + s))
	spots.append_array(args.filter(func(a): return str(a).begins_with("tile=")))
	if spots.is_empty():
		spots = SPOTS
	for pname in presets:
		game.gfx.current = pname
		game.apply_gfx()
		if not args.has("shots"):
			vp.scaling_3d_scale = 0.25   # triangle detail follows the window size, not this
		for s in spots:
			_go(s)
			await _frames(20 if s in CRYPT_SPOTS else 3)   # a crypt floor is built and filled first
			var sum := {}
			for k in 4:
				game.yaw = k * PI * 0.5
				game.time_of_day = 0.4
				await _frames(3)
				var c := _counts(vp)
				for key in c:
					sum[key] = sum.get(key, 0) + c[key] / 4
				if args.has("shots"):
					await RenderingServer.frame_post_draw
					vp.get_texture().get_image().save_png("user://shot_%s_%s_%d.png" % [s, pname, k])
			print("[cost] %-6s %-6s %s" % [pname, s, _line(sum)])
			if args.has("parts"):
				await _parts(vp)
	quit(0)


func _go(spot: String) -> void:
	var p: Vector3
	if spot in CRYPT_SPOTS:
		game.crypt.travel(spot)
		game.pitch = 0.3
		return
	if spot.begins_with("tile="):
		var t: PackedStringArray = spot.trim_prefix("tile=").split(",")
		p = game.wd.tw(float(t[0]), float(t[1]))
	elif spot == "ruins":
		var o: Array = game.wd.cr["entrance"]["outside_tile"]
		p = game.wd.tw(float(o[0]), float(o[1]) + 14.0)
	elif spot == "fort":
		var sp: Array = game.wd.d["spawn"]
		p = game.wd.tw(float(sp[0]), float(sp[1]))
	else:
		p = game.wd.tw(game.wd.W * 0.5, game.wd.H * 0.42)
	var fs: Vector2 = game.wd.free_spot(p.x, p.z, 0.4)
	game.P.x = fs.x
	game.P.z = fs.y
	game.pitch = 0.3


func _counts(vp: Viewport) -> Dictionary:
	var r := {}
	for t in [["pic", Viewport.RENDER_INFO_TYPE_VISIBLE], ["shadow", Viewport.RENDER_INFO_TYPE_SHADOW]]:
		r[t[0] + "_draws"] = vp.get_render_info(t[1], Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		r[t[0] + "_tris"] = vp.get_render_info(t[1], Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
	return r


func _line(c: Dictionary) -> String:
	return "draws %5d + %5d shadow   triangles %6.2fM + %6.2fM shadow" % [c["pic_draws"], c["shadow_draws"], c["pic_tris"] / 1e6, c["shadow_tris"] / 1e6]


## Hides one kind of object at a time and prints how much the counts drop.
func _parts(vp: Viewport) -> void:
	var groups := {}
	for v in game.wb.veg_nodes:
		var k: String = str(v["kind"]).rstrip("0123456789")
		if not groups.has(k):
			groups[k] = []
		groups[k].append(v["node"])
	for e in game.ents:
		var k2 := "people:" + str(e.kind)
		if not groups.has(k2):
			groups[k2] = []
		groups[k2].append(e.m["root"])
	var veg := {}
	for v in game.wb.veg_nodes:
		veg[v["node"]] = true
	for n in game.world_root.get_children():
		if veg.has(n) or not (n is Node3D) or game.ents.any(func(e): return e.m["root"] == n):
			continue
		var k3 := "world:" + str(n.name).lstrip("@").get_slice("@", 0)
		if not groups.has(k3):
			groups[k3] = []
		groups[k3].append(n)
	var full := _counts(vp)
	var rows: Array = []
	for g in groups:
		for n in groups[g]:
			_layers(n, false)
		await _frames(3)
		var c := _counts(vp)
		for n in groups[g]:
			_layers(n, true)
		var d := {}
		for key in c:
			d[key] = full[key] - c[key]
		rows.append([d["pic_tris"] + d["shadow_tris"], g, d])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	for r in rows:
		if r[0] > 0 or r[2]["pic_draws"] > 0:
			print("[part]   %-24s %s" % [r[1], _line(r[2])])


func _layers(n, on: bool) -> void:
	if not is_instance_valid(n):   # something the game removed meanwhile
		return
	for v in ([n] if n is VisualInstance3D else []) + n.find_children("*", "VisualInstance3D", true, false):
		if not v.has_meta("was_layers"):
			v.set_meta("was_layers", v.layers)
		v.layers = v.get_meta("was_layers") if on else 0
