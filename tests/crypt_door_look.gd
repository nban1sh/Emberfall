extends SceneTree
## Pictures of the crypt's entrance in the Forgotten Sanctuary, without the interface. Run it with a window:
##   xvfb-run -a godot --path . --resolution 1280x720 --script res://tests/crypt_door_look.gd
## Options after "--": a preset (Low Medium High), "at=<spot>" for one or more spots (see SPOTS), "night".
## Saves user://door_<spot>_<preset>[_night].png

## name: [camera metres east and south of the door tile, metres above the ground there,
## then the same three for the point looked at, and for some where the player stands (east, south)]
const SPOTS := {
	"play": [0.0, 13.0, 4.2, 0.0, 0.0, 2.0, 0.0, 7.5],
	"far": [3.0, 27.0, 4.0, 0.0, 0.0, 3.0, 1.0, 20.0],
	"door": [0.6, 5.5, 1.9, 0.0, -2.0, 1.6],
	"left": [-8.5, 8.5, 2.6, 0.5, -1.0, 2.6, -2.0, 4.6],
	"right": [8.0, 6.0, 1.8, -1.0, -1.0, 2.8],
	"behind": [7.0, -17.0, 5.0, 0.0, -4.0, 1.5],
	"above": [9.0, 14.0, 15.0, 0.0, -2.0, 0.0],
	# the ruins round it
	"arrive": [0.6, 41.5, 3.6, 0.0, 20.0, 1.9, 0.3, 36.0],
	"road": [-33.0, 24.5, 3.4, -10.0, 19.0, 1.8, -27.5, 22.8],
	"gate": [9.0, 30.0, 3.0, -1.0, 44.0, 2.8, 4.0, 33.6],
	"west": [-3.0, 22.0, 3.2, -16.0, 8.0, 1.6, -5.5, 18.5],
	"east": [3.0, 22.0, 3.2, 16.0, 8.0, 1.6, 5.5, 18.5],
	"back": [-4.0, 9.5, 3.4, -4.0, 40.0, 1.0, -3.2, 13.0],
	"edge": [-7.0, 30.0, 2.6, -22.0, 22.0, 1.4, -9.5, 28.6],
	"court": [22.0, 40.0, 20.0, 0.0, 12.0, 0.0]}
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
	var door: Array = game.wd.cr["entrance"]["door_tile"]
	var d: Vector3 = game.wd.tw(float(door[0]), float(door[1]))
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.far = game.cam.far
	root.add_child(cam)
	for s in SPOTS:
		if args.any(func(a): return a.begins_with("at=")) and not args.has("at=" + s):
			continue
		var v: Array = SPOTS[s]
		var from := Vector3(d.x + v[0], game.wd.ground_y(d.x + v[0], d.z + v[1]) + v[2], d.z + v[1])
		var to := Vector3(d.x + v[3], game.wd.ground_y(d.x + v[3], d.z + v[4]) + v[5], d.z + v[4])
		var stand := Vector2(d.x + v[6], d.z + v[7]) if v.size() > 6 else Vector2(d.x + 1.0, d.z + 32.0)
		game.P.x = stand.x
		game.P.z = stand.y
		game.time_of_day = 0.9 if args.has("night") else 0.4
		cam.look_at_from_position(from, to)
		cam.make_current()
		await _frames(4)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://door_%s_%s%s.png" % [s, game.gfx.current, "_night" if args.has("night") else ""])
		print("[look] ", s)
	game.queue_free()
	await _frames(2)
	quit(0)
