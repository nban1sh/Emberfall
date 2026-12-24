extends SceneTree
## Pictures of mendroot, the boulders, the hay and the farm's signpost, without the interface.
##   xvfb-run -a godot --path . --resolution 1280x720 --script res://tests/outdoor_props_look.gd
## Options after "--": a preset (Low Medium High), "at=<spot>" for one or more spots, "night",
## "tag=<word>" added to the file names. Saves user://props_<spot><tag>.png

## name: [camera tile x, y, metres above the ground, tile x, y looked at, metres above the ground]
const SPOTS := {
	"hay": [242.6, 105.0, 2.2, 245.8, 101.4, 0.6],
	"barn": [254.5, 107.5, 2.2, 251.8, 103.0, 0.8],
	"stable": [131.0, 124.0, 2.2, 131.0, 118.0, 0.9],
	"lane": [240.0, 110.5, 3.0, 244.5, 105.5, 0.6],
	"signpost": [244.5, 129.5, 2.4, 241.2, 125.4, 1.0]}
var game: Node


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## A camera [from, to] for each place: the fixed spots, one mendroot, and the boulder of each kind
## that is nearest to a clear stretch of path.
func _views() -> Dictionary:
	var out := {}
	for s in SPOTS:
		var v: Array = SPOTS[s]
		out[s] = [game.wd.tw(v[0], v[1]) + Vector3(0, v[2], 0), game.wd.tw(v[3], v[4]) + Vector3(0, v[5], 0)]
	var root_at: Vector3 = game.qs.nodes[0]["mesh"].global_position
	out["mendroot"] = [root_at + Vector3(0.9, 0.95, 1.25), root_at + Vector3(0, 0.38, 0)]
	out["mendroot_far"] = [root_at + Vector3(-2.2, 3.2, 7.5), root_at + Vector3(0, 0.38, 0)]
	var best := {}
	for v in game.wb.veg_nodes:
		if not str(v["kind"]).begins_with("rock"):
			continue
		for xf in v["xf"]:
			for k in 8:
				var d := Vector3(cos(k * PI / 4.0), 0, sin(k * PI / 4.0))
				var clear := 0
				for m in range(2, 9):
					var p: Vector3 = xf.origin + d * float(m)
					clear += 1 if game.wd.tile_at(p.x, p.z) in [0, 1] and game.wd.walkable(p.x, p.z, 0.6) else 0
				var score: float = clear * 100.0 - xf.origin.distance_to(root_at) * 0.2
				if score > float(best.get(v["kind"], [-INF])[0]):
					best[v["kind"]] = [score, xf.origin, d]
	for kind in best:
		var at: Vector3 = best[kind][1]
		var from: Vector3 = at + best[kind][2] * 5.0
		from.y = game.wd.ground_y(from.x, from.z) + 1.9
		out[kind] = [from, at + Vector3(0, 0.6, 0)]
	return out


func _run() -> void:
	var args := Array(OS.get_cmdline_user_args())
	var tag := ""
	for a in args:
		if String(a).begins_with("tag="):
			tag = "_" + String(a).substr(4)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await _frames(2)
	game.start_new("Test", game.p_skin, game.p_hair)
	for p in ["Low", "Medium", "High"]:
		if args.has(p):
			game.gfx.current = p
	game.apply_gfx()
	game.quests["mendroot"] = {"s": "a", "p": [0]}
	for c in root.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	game.time_of_day = 0.9 if args.has("night") else 0.42
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.far = game.cam.far
	root.add_child(cam)
	var views := _views()
	for s in views:
		if args.any(func(a): return String(a).begins_with("at=")) and not args.has("at=" + s):
			continue
		var from: Vector3 = views[s][0]
		var to: Vector3 = views[s][1]
		var back: Vector3 = from - (to - from).normalized() * 3.0
		var fs: Vector2 = game.wd.free_spot(back.x, back.z, 0.4)
		game.P.x = fs.x
		game.P.z = fs.y
		cam.look_at_from_position(from, to)
		cam.make_current()
		await _frames(6)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://props_%s%s.png" % [s, tag])
		print("[look] ", s)
	game.queue_free()
	await _frames(2)
	quit(0)
