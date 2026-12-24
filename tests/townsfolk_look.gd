extends SceneTree
## Pictures of the people of the world where they stand and at what they do, without the interface. Run it with a window:
##   xvfb-run -a godot --path . --resolution 700x900 --script res://tests/townsfolk_look.gd -- shots=<folder>
## Options after "--": a preset (Low Medium High), "only=hilde,ansgar" (ids in data/npcs.json), "turn=40" degrees off
## the front, "far=3.2" metres away.

var game: Node


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var args := Array(OS.get_cmdline_user_args())
	var opt := {"shots": "user://townsfolk", "only": "", "turn": "25", "far": "3.2"}
	for a in args:
		if a.contains("="):
			opt[a.get_slice("=", 0)] = a.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(opt["shots"])
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await _frames(2)
	game.start_new("Test", game.p_skin, game.p_hair)
	for p in ["Low", "Medium", "High"]:
		if args.has(p):
			game.gfx.current = p
	game.apply_gfx()
	var cam := Camera3D.new()
	cam.fov = 42.0
	cam.far = game.cam.far
	root.add_child(cam)
	var only: PackedStringArray = str(opt["only"]).split(",", false)
	for e in game.ents:
		if e.kind != "npc" or e.npc_id == "" or (not only.is_empty() and not only.has(e.npc_id)):
			continue
		# The player stands behind the camera, which keeps the place around the person drawn.
		var dir := Vector3(sin(e.face + deg_to_rad(float(opt["turn"]))), 0.0, cos(e.face + deg_to_rad(float(opt["turn"]))))
		var fs: Vector2 = game.wd.free_spot(e.x + dir.x * 5.5, e.z + dir.z * 5.5, 0.4)
		game.P.x = fs.x
		game.P.z = fs.y
		game.time_of_day = 0.4
		await _frames(3)
		for l in root.find_children("*", "Label3D", true, false):
			l.layers = 0   # the game keeps switching them back on
		for c in root.find_children("*", "CanvasLayer", true, false):
			c.visible = false
		var feet: Vector3 = (e.m["root"] as Node3D).global_position
		cam.look_at_from_position(feet + dir * float(opt["far"]) + Vector3(0, 1.5, 0), feet + Vector3(0, 1.0, 0))
		cam.make_current()
		await _frames(1)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(str(opt["shots"]).path_join(e.npc_id + ".png"))
		print("[look] ", e.name)
	game.queue_free()
	await _frames(2)
	quit(0)
