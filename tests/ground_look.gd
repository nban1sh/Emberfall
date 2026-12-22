extends SceneTree
## Pictures of the outdoor ground and grass, without the interface: a path through the woods, the
## most open meadow, the farm, the water's edge and the woods. Run it with a window:
##   xvfb-run -a godot --path . --resolution 1280x720 --script res://tests/ground_look.gd
## Options after "--": a preset (Low Medium High), "at=path" (path meadow farm water woods) for one spot.
## Saves user://ground_<spot>_<preset>.png

const WD = preload("res://scripts/world_data.gd")
var game: Node


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var args := Array(OS.get_cmdline_user_args())
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await _frames(2)
	game.start_new("Test", game.p_skin, game.p_hair)
	for p in ["Low", "Medium", "High"]:
		if args.has(p):
			game.gfx.current = p
	game.apply_gfx()
	for c in root.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	var spots := {"path": _best(WD.PA, WD.G, 5), "meadow": _best(WD.G, WD.G, 7), "water": _best(WD.G, WD.WA, 5),
		"farm": Vector2(game.wd.d["farm"]["field"]["x0"], game.wd.d["farm"]["field"]["y1"] + 3),
		"woods": Vector2(game.wd.W * 0.5, game.wd.H * 0.42)}
	for s in spots:
		if args.any(func(a): return a.begins_with("at=")) and not args.has("at=" + s):
			continue
		var w: Vector3 = game.wd.tw(spots[s].x, spots[s].y)
		var fs: Vector2 = game.wd.free_spot(w.x, w.z, 0.4)
		game.P.x = fs.x
		game.P.z = fs.y
		game.pitch = 0.3
		game.yaw = 0.7
		game.time_of_day = 0.4
		await _frames(4)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://ground_%s_%s.png" % [s, game.gfx.current])
		print("[look] ", s, " tile ", spots[s])
	game.queue_free()
	await _frames(2)
	quit(0)


## The tile of kind "on" with the most tiles of kind "round" within r of it, away from the map's edge.
func _best(on: int, round_kind: int, r: int) -> Vector2:
	var best := Vector2.ZERO
	var most := -1
	for y in range(20, game.wd.H - 20, 2):
		for x in range(20, game.wd.W - 20, 2):
			if game.wd.gt(x, y) != on:
				continue
			var n := 0
			for j in range(-r, r + 1):
				for i in range(-r, r + 1):
					if game.wd.gt(x + i, y + j) == round_kind:
						n += 1
			if n > most:
				most = n
				best = Vector2(x, y)
	return best
