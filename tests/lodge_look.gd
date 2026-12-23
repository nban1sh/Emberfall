extends SceneTree
## Pictures of the Hunter's Lodge without the interface. Run it with a window:
##   xvfb-run -a godot --path . --resolution 1280x720 --script res://tests/lodge_look.gd
## Options after "--": a preset (Low Medium High), "at=<spot>" for one or more spots (see SPOTS),
## "night", "tag=<word>" added to the file names. Saves user://lodge_<spot>_<preset><tag>.png

## name: [camera tile x, y, metres above the ground, tile x, y looked at, metres above the ground]
const SPOTS := {
	"front": [48.0, 67.6, 2.0, 47.6, 60.5, 2.0],
	"southeast": [56.0, 68.5, 3.2, 47.6, 60.0, 1.6],
	"southwest": [41.5, 66.0, 2.8, 47.4, 60.5, 1.6],
	"porch": [47.2, 64.6, 1.7, 47.8, 61.0, 1.6],
	"east": [55.0, 58.5, 2.4, 49.0, 59.5, 2.0],
	"above": [53.0, 72.0, 14.0, 47.5, 60.5, 0.0]}
var game: Node


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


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
	for c in root.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.far = game.cam.far
	root.add_child(cam)
	for s in SPOTS:
		if args.any(func(a): return String(a).begins_with("at=")) and not args.has("at=" + s):
			continue
		var v: Array = SPOTS[s]
		var from: Vector3 = game.wd.tw(v[0], v[1]) + Vector3(0, v[2], 0)
		var to: Vector3 = game.wd.tw(v[3], v[4]) + Vector3(0, v[5], 0)
		var back: Vector3 = from - (to - from).normalized() * 3.0
		var fs: Vector2 = game.wd.free_spot(back.x, back.z, 0.4)
		game.P.x = fs.x
		game.P.z = fs.y
		game.time_of_day = 0.85 if args.has("night") else 0.42
		cam.look_at_from_position(from, to)
		cam.make_current()
		await _frames(10)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://lodge_%s_%s%s.png" % [s, game.gfx.current, tag])
		print("[look] ", s)
	game.queue_free()
	await _frames(2)
	quit(0)
