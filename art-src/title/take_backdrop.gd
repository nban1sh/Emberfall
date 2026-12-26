extends SceneTree
## Takes the picture for the title screen: a hero before the crypt's door at dusk, chains across it and
## ember light behind them. Paint it with paint_backdrop.py afterwards. Copy this file into tests/ to run
## it (Godot doesn't look into art-src), with a window:
##   xvfb-run -a godot --path . --resolution 1920x1080 --script res://tests/take_backdrop.gd
## Saves user://title_shot.png.
const ChainFall = preload("res://scripts/chain_fall.gd")
const GEAR := {"head": "", "back": "thanesworn_cloak", "chest": "thanesworn_breastplate", "wrists": "thanesworn_bracers",
	"hands": "thanesworn_gauntlets", "legs": "thanesworn_greaves", "feet": "thanesworn_sabatons", "mainhand": "thanesworn_greatsword"}
## Each chain: from, how far it sags, to (metres from the door tile: east, up, south).
const CHAINS := [[Vector3(-3.5, 5.5, 2.9), 1.0, Vector3(1.9, 1.0, 3.0)], [Vector3(3.5, 5.5, 2.9), 1.0, Vector3(-1.9, 1.0, 3.2)],
	[Vector3(-3.0, 3.6, 3.1), 0.7, Vector3(3.0, 3.6, 3.1)]]
var game: Node


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await _frames(2)
	game.gfx.current = "High"
	game.start_new("Test", game.p_skin, game.p_hair)
	game.P.lv = 20
	for slot in GEAR:
		if GEAR[slot] != "":
			game.items.equip[slot] = GEAR[slot]
	game.items.equip.erase("offhand")
	game.refresh_gear_look()
	game.apply_gfx()
	for c in root.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	var tile: Array = game.wd.cr["entrance"]["door_tile"]
	var d: Vector3 = game.wd.tw(float(tile[0]), float(tile[1]))
	d.y = game.wd.ground_y(d.x, d.z)
	for e in game.ents:   # nobody else in the picture
		if e != game.P and e.m is Dictionary and e.m.has("root") and Vector2(e.x - d.x, e.z - d.z).length() < 45.0:
			e.m["root"].visible = false
			if e.label != null:
				e.label.visible = false
	for c in CHAINS:
		_chain(d, c[0], c[1], c[2])
	for l in [[Vector3(0, 1.4, -1.5), 9.0, 9.0], [Vector3(0, 1.2, 3.6), 3.0, 12.0]]:
		var o := OmniLight3D.new()
		o.light_color = Color("#ff6a1e")
		o.light_energy = l[1]
		o.omni_range = l[2]
		o.position = d + l[0]
		root.add_child(o)
	game.P.x = d.x
	game.P.z = d.z + 9.5
	game.P.face = PI
	var cam := Camera3D.new()
	cam.fov = 42.0
	cam.far = game.cam.far
	root.add_child(cam)
	cam.look_at_from_position(d + Vector3(0, 2.7, 19.0), d + Vector3(0, 4.0, 0))
	cam.make_current()
	for i in 40:
		game.time_of_day = 0.765
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://title_shot.png")
	print("[title] saved")
	quit(0)


func _chain(at: Vector3, a: Vector3, sag: float, b: Vector3) -> void:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_smooth_group(-1)
	ChainFall._link(s, Vector3.ZERO, 0.255, 0.125, 0.047, false, Color(0.3, 0.27, 0.26))
	s.generate_normals()
	var mesh := s.commit()
	var iron := StandardMaterial3D.new()
	iron.vertex_color_use_as_albedo = true
	iron.metallic = 0.35
	iron.roughness = 0.5
	mesh.surface_set_material(0, iron)
	var curve := Curve3D.new()
	for i in 25:
		var t := i / 24.0
		curve.add_point(a.lerp(b, t) + Vector3(0, -sag * 4.0 * t * (1.0 - t), 0))
	var step := 0.40
	for i in int(curve.get_baked_length() / step):
		var p := curve.sample_baked(i * step + 0.2)
		var y := (curve.sample_baked(i * step + 0.3) - curve.sample_baked(i * step + 0.1)).normalized()
		var x := y.cross(Vector3.BACK).normalized().rotated(y, PI / 4 + (PI / 2 if i % 2 == 1 else 0.0))
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.transform = Transform3D(Basis(x, y, x.cross(y)), at + p)
		root.add_child(mi)
