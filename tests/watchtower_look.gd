extends SceneTree
## Pictures of the watchtower and its ramp, with only the woods built round it so that it runs quickly.
## Run it with a window:
##   xvfb-run -a godot --path . --resolution 1280x720 --script res://tests/watchtower_look.gd
## Options after "--": "at=deck" for one picture. Saves user://tower_<name>.png

const Climber = preload("res://scripts/models.gd")
# name: where someone stands (metres from the tower's middle), on it or not, camera turn, tilt, distance
const SHOTS := {
	"whole": [6.5, -12.0, false, 2.65, 0.05, 8.0], "foot": [4.2, -9.5, false, PI, 0.35, 8.0],
	"ramp": [0.0, 4.2, true, 1.2, 0.35, 8.0], "west": [-4.2, 0.0, true, -1.2, 0.3, 9.0],
	"deck": [0.5, -1.5, true, -2.4, 0.3, 8.0], "view": [1.5, -1.8, true, -2.6, 0.08, 4.0],
	"deck_far": [0.5, -1.5, true, 0.9, 0.45, 14.0], "top_ramp": [-1.0, -4.2, true, -3.0, 0.4, 11.0],
	"below": [0.0, 0.0, false, 0.5, 0.2, 8.0]}


func _initialize() -> void:
	_run()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var wd = load("res://scripts/world_data.gd").new()
	wd.load_zone("res://data/thornwatch_woods.json")
	var assets = load("res://scripts/art_assets.gd").new()
	assets.load_all()
	var wb = load("res://scripts/world_builder.gd").new()
	wb.assets = assets
	wb.build(wd, world)
	load("res://scripts/static_merge.gd").run(world, wd.W * wd.C, wb.flames + wb.mills + wb.flags)
	var sky = load("res://scripts/day_night.gd").new()
	sky.setup(world)
	sky.update(0.4, 0.1, true)
	var cam := Camera3D.new()
	cam.fov = 55.0
	world.add_child(cam)
	cam.current = true
	var models = Climber.new()
	models.art = assets
	var who: Dictionary = models.make_human({"role": "warrior"})
	world.add_child(who["root"])
	await process_frame
	var t = wd.tower
	for s in SHOTS:
		var args := Array(OS.get_cmdline_user_args())
		if args.any(func(a): return a.begins_with("at=")) and not args.has("at=" + s):
			continue
		var o: Array = SHOTS[s]
		var x: float = t.mid.x + o[0]
		var z: float = t.mid.y + o[1]
		var at := Vector3(x, t.top_y(x, z) if o[2] else wd.floor_y(x, z), z)
		who["root"].position = at
		who["root"].rotation.y = o[3] + PI
		models.animate(who, 1.0, false, 1.0, 0.1)
		at.y += 1.6
		cam.position = at + Vector3(sin(o[3]) * cos(o[4]), sin(o[4]), cos(o[3]) * cos(o[4])) * float(o[5])
		if t.roof_between(at, cam.position) or (o[2] and t.on_deck(x, z)):
			cam.position = t.under_eaves(cam.position, 1.0)
		cam.look_at(at if s != "whole" else Vector3(t.mid.x, t.base_y + 8.0, t.mid.y))
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://tower_%s.png" % s)
		print("[look] ", s)
	quit(0)
