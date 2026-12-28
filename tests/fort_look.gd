extends SceneTree
## Pictures of Fort Aldmere without the interface, from above and at eye height. Run it with a window:
##   xvfb-run -a godot --path . --resolution 1280x720 --script res://tests/fort_look.gd
## Options after "--": a preset (Low Medium High), "at=<spot>" for one or more spots (see SPOTS), "night".
## Saves user://fort_<spot>_<preset>.png

## name: [camera tile x, y, metres above the ground, tile x, y looked at, metres above the ground,
## and for some the tile the player stands on, in the picture for scale]
const SPOTS := {
	"above": [126.0, 154.0, 38.0, 122.5, 118.0, 0.0],
	"above_east": [160.0, 130.0, 25.0, 132.0, 118.0, 0.0],
	"gate": [118.5, 143.0, 3.0, 120.0, 128.0, 4.0],
	"watch": [120.0, 138.2, 1.9, 120.0, 134.0, 1.6],
	"square": [121.6, 131.4, 2.6, 118.6, 118.0, 2.6],
	"ramp": [119.5, 124.5, 2.4, 120.0, 112.0, 4.0],
	"stalls": [118.6, 131.0, 2.6, 112.6, 127.2, 1.6],
	"tavern": [114.2, 127.0, 2.6, 109.8, 119.8, 2.6],
	"town": [135.6, 121.8, 2.6, 143.6, 121.6, 1.6],
	"ward": [128.6, 112.2, 2.8, 131.4, 105.4, 1.2],
	"hall": [120.0, 110.0, 2.8, 120.0, 102.0, 2.2],
	"yard": [112.0, 114.2, 3.0, 108.6, 102.0, 2.4],
	"smithy": [121.6, 129.8, 2.6, 128.0, 126.0, 1.6],
	"smithy_out": [129.8, 127.0, 1.9, 126.0, 126.4, 0.9],
	"stable": [131.0, 133.4, 2.4, 137.6, 130.0, 1.8],
	"dummies": [107.6, 124.4, 2.2, 108.8, 130.4, 1.0, 107.8, 128.6],
	"bank": [125.0, 124.0, 2.4, 130.2, 119.4, 2.6],
	"bank_in": [131.2, 120.9, 2.2, 128.6, 118.6, 1.2],
	"chapel": [107.8, 122.6, 2.4, 102.0, 119.4, 3.0],
	"kitchen": [115.4, 109.7, 2.5, 113.6, 104.6, 1.0],
	"pantry": [115.6, 103.4, 2.4, 113.2, 101.0, 0.8],
	"war_room": [124.3, 110.0, 2.6, 126.8, 105.6, 1.0],
	"study": [124.4, 104.0, 2.4, 126.0, 101.4, 1.0],
	"keep_front": [115.4, 121.6, 6.5, 121.6, 108.0, 4.5],
	"gate_in": [120.0, 134.4, 2.6, 120.4, 118.0, 3.0],
	"west": [112.0, 133.0, 3.0, 103.6, 126.4, 2.6]}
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
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.far = game.cam.far
	root.add_child(cam)
	for s in SPOTS:
		if args.any(func(a): return a.begins_with("at=")) and not args.has("at=" + s):
			continue
		var v: Array = SPOTS[s]
		var from: Vector3 = game.wd.tw(v[0], v[1]) + Vector3(0, v[2], 0)
		var to: Vector3 = game.wd.tw(v[3], v[4]) + Vector3(0, v[5], 0)
		# The player stands behind the camera, so the insides of buildings show as they would in play.
		var back: Vector3 = from - (to - from).normalized() * 3.0
		var fs: Vector2 = game.wd.free_spot(back.x, back.z, 0.4)
		game.P.x = fs.x
		game.P.z = fs.y
		if v.size() > 6:
			game.P.x = game.wd.tw(v[6], v[7]).x
			game.P.z = game.wd.tw(v[6], v[7]).z
		game.time_of_day = 0.9 if args.has("night") else 0.4
		cam.look_at_from_position(from, to)
		cam.make_current()
		await _frames(4)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://fort_%s_%s.png" % [s, game.gfx.current])
		print("[look] ", s)
	game.queue_free()
	await _frames(2)
	quit(0)
