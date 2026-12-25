extends SceneTree
## A sheet of pictures of every enemy attack look (data/attack_looks.json) on a small dark stage, without
## the rest of the game, so it takes seconds. Needs a display:
##   xvfb-run -a godot --path . --resolution 640x400 --fixed-fps 30 --script res://tests/attacks_look.gd -- out=<folder> only=stone,fire
## Each row is one look at a few moments after it lands; the marks themselves are not drawn.
const SHAPES := {
	"cone": {"shape": "cone", "length": 6.0, "angle": 110.0}, "breath": {"shape": "cone", "length": 14.0, "angle": 75.0},
	"line": {"shape": "line", "length": 14.0, "width": 2.6}, "circle": {"shape": "circle", "radius": 5.0},
	"small": {"shape": "circle", "radius": 2.6}, "ring": {"shape": "ring", "inner": 4.5, "radius": 9.0}}
const SHOWN := {"stone": "circle", "cleft": "line", "bone": "small", "spirit": "ring", "fire": "line", "ember": "small", "slag": "ring",
	"breath": "breath", "venom": "breath", "water": "small", "wax": "small", "web": "small", "snare": "small", "roses": "ring",
	"sweep": "cone", "fire_sweep": "cone", "wind": "circle", "spear": "line", "cleaver": "line", "hunt": "line"}
const COLORS := {"spirit": "#6f9dff", "cleft": "#9fc8ff", "roses": "#d8587a", "hunt": "#d8c8a0"}
const MOMENTS := [0.1, 0.24, 0.5, 1.0]


class World:
	func in_crypt(_x, _z): return true
	func floor_y(_x, _z): return 0.0


class Main:
	var world_root: Node3D
	var gfx := {"current": "High"}
	var P = null
	func sfx(_e, _v = 1.0): pass
	func shake(_k): pass


class Fight:
	var main := Main.new()
	var wd := World.new()
	var spells = load("res://scripts/spell_fx.gd").new()
	var strikes = load("res://scripts/strike_fx.gd").new()
	var attacks = load("res://scripts/attack_fx.gd").new()
	var impact = null
	var _tex
	func _near_player(_e): return true
	func cfg_fx(_k, d): return d
	func _flash_tex():
		if _tex == null:
			_tex = GradientTexture2D.new()
			_tex.fill = GradientTexture2D.FILL_RADIAL
			_tex.fill_from = Vector2(0.5, 0.5)
			_tex.fill_to = Vector2(0.5, 0.0)
			_tex.gradient = Gradient.new()
			_tex.gradient.set_color(0, Color.WHITE)
			_tex.gradient.set_color(1, Color(1, 1, 1, 0))
		return _tex


func _initialize() -> void:
	_run()


func _run() -> void:
	var out := "user://"
	var only: Array = SHOWN.keys()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
		if a.begins_with("only="):
			only = Array(a.substr(5).split(","))
	var cb := Fight.new()
	var world := Node3D.new()
	root.add_child(world)
	cb.main.world_root = world
	for x in [cb.spells, cb.strikes, cb.attacks]:
		x.setup(cb)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#0c0d12")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#8b86a8")
	env.environment.ambient_light_energy = 0.45
	world.add_child(env)
	var floor_ := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("#6d6a70")
	pm.material = fm
	floor_.mesh = pm
	world.add_child(floor_)
	for who in [[Vector3.ZERO, 1.5, "#4a3b3b"], [Vector3(1.5, 0, 6.0), 1.0, "#5a6f9a"]]:
		var body := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = 0.35
		cm.height = 1.8
		cm.material = StandardMaterial3D.new()
		cm.material.albedo_color = Color(who[2])
		body.mesh = cm
		body.scale = Vector3.ONE * who[1]
		body.position = who[0] + Vector3.UP * 0.9 * who[1]
		world.add_child(body)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(3, 6, 5)
	lamp.omni_range = 22.0
	lamp.light_energy = 2.0
	lamp.light_color = Color("#ffcf9a")
	world.add_child(lamp)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.fov = 60.0
	for i in 30:
		await process_frame
	var size := root.size
	var sheet := Image.create(size.x * MOMENTS.size(), size.y * only.size(), false, Image.FORMAT_RGB8)
	for row in only.size():
		var look: String = only[row]
		var mk: Dictionary = SHAPES[SHOWN[look]]
		var far: float = clampf(float(mk.get("radius", mk.get("length", 5.0))), 3.5, 11.0)
		cam.look_at_from_position(Vector3(far * 0.35, far * 0.62 + 1.4, far * 1.35 + 2.5), Vector3(0, 0.6, far * 0.3))
		cb.attacks.land(look, mk, Vector3.ZERO, 0.0, Color(str(COLORS.get(look, "#ff6a3a"))))
		var t := 0.0
		for k in MOMENTS.size():
			while t < MOMENTS[k]:
				await process_frame
				t += 1.0 / 30.0
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, size), Vector2i(size.x * k, size.y * row))
		for i in 75:
			await process_frame
	sheet.save_jpg(out + "/attacks.jpg", 0.85)
	quit(0)
