extends SceneTree
## Stands the woods' beasts in the real meadow, under the game's own sun, shade and colour grading, and
## measures how much of each one is lost in black. The line-up's plain studio light hides that. Run it with a window:
##   xvfb-run -a godot --path . --resolution 960x540 --script res://tests/beasts_look.gd -- Low out=/tmp/shots
## Options after "--": one preset (Low Medium High), "lifts=own,1,0.7" to also try other "lift" values (art.json
## "look") on the beasts, "tods=0.42" for some times of day. Exit code 1 if a beast is too black.

const BEASTS := ["wolf", "boar", "alpha", "boar_dead", "goblin"]   # the goblin is there to compare with
const TIMES := "0.42,0.0"   # late morning, midnight
const BLACK := 10.0 / 255.0
const MOST_BLACK := 0.25        # share of a beast's pixels that may be near black, seen from the sunny side or the shady one

var game: Node
var cam: Camera3D
var bad := 0


func _initialize() -> void:
	_run()


func _arg(prefix: String, def: String) -> String:
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with(prefix):
			return str(a).substr(prefix.length())
	return def


func _frames(n: int) -> void:
	for i in n:
		cam.make_current()
		await process_frame


func _clearing(w: Vector3) -> Vector2:
	for n in 400:
		var p := Vector2(w.x, w.z) + Vector2.from_angle(n * 2.4) * sqrt(n) * 3.0
		var free := true
		for k in 90:
			var q := p + Vector2.from_angle(k * 2.4) * sqrt(k) * 1.05
			free = free and game.wd.walkable(q.x, q.y, 0.4)
		if free:
			return p
	return game.wd.free_spot(w.x, w.z, 0.4)


func _run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	cam = Camera3D.new()
	cam.fov = 40
	root.add_child(cam)
	await _frames(2)
	game.start_new("Test", game.p_skin, game.p_hair)
	for p in ["Low", "Medium", "High"]:
		if OS.get_cmdline_user_args().has(p):
			game.gfx.current = p
			game.apply_gfx()
	for c in root.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	var at := _clearing(game.wd.tw(game.wd.W * 0.5, game.wd.H * 0.6))
	game.P.x = at.x
	game.P.z = at.y + 5.0   # out of the picture, but near enough for the grass round the beasts
	game.P.y = game.wd.floor_y(game.P.x, game.P.z)
	var types: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/enemies.json"))["types"]
	var all: Array = []
	for i in BEASTS.size():
		var look: Dictionary = types[BEASTS[i].get_slice("_", 0)].duplicate()
		var m: Dictionary = game.models.make_beast(look)
		game.world_root.add_child(m["root"])
		var x := at.x + (i - 2) * 2.7
		m["root"].position = Vector3(x, game.wd.floor_y(x, at.y), at.y)
		m["root"].rotation.y = 1.1
		if BEASTS[i].ends_with("_dead"):
			m["anim"].play(m["roles"]["death"])
			m["anim"].advance(5.0)
		all.append(m["root"])
	var own := {}   # each beast's material and the lift art.json gives it
	for i in 4:
		for mi in all[i].find_children("*", "MeshInstance3D", true, false):
			var sm = mi.get_active_material(0)
			if sm is ShaderMaterial:
				own[sm] = sm.get_shader_parameter("lift") if sm.get_shader_parameter("lift") != null else 1.0
	var out := _arg("out=", "user://")
	for tod in _arg("tods=", TIMES).split(","):
		game.time_of_day = float(tod)
		await _frames(25)   # the light eases over to the new time
		var sun: Vector3 = game.world_root.get_parent().find_child("Sun", true, false).global_basis.z
		var flat := Vector3(sun.x, 0, sun.z).normalized()
		for side in ["sunny", "shady"]:
			var mid := Vector3(at.x, game.wd.floor_y(at.x, at.y) + 0.4, at.y)
			var from := Vector3(0, 0, 1.0 if flat.z > 0.0 else -1.0) * (1.0 if side == "sunny" else -1.0)
			cam.position = mid + from * 9.0 + Vector3(0, 6.0, 0)
			cam.look_at(mid)
			for lift in _arg("lifts=", "own").split(","):
				for sm in own:
					sm.set_shader_parameter("lift", own[sm] if lift == "own" else float(lift))
				await _measure(all, "%s_%s_%s" % [tod, side, lift], out, lift == "own")
	print("[beasts] ", "FAIL %d" % bad if bad > 0 else "all good")
	game.queue_free()
	await _frames(2)
	quit(1 if bad > 0 else 0)


func _shot() -> Image:
	await _frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


## Takes the picture, then one with the beasts painted flat colours to know which pixels are whose.
func _measure(all: Array, what: String, out: String, judge: bool) -> void:
	var img: Image = await _shot()
	img.save_png(out.path_join("beasts_%s_%s.png" % [game.gfx.current, what]))
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.disable_fog = true
	paint.albedo_color = Color(1, 0, 1)
	for r in all:
		for mi in r.find_children("*", "MeshInstance3D", true, false):
			mi.material_override = paint
	var mask: Image = await _shot()
	var line := ""
	var px := img.get_width() / root.get_visible_rect().size.x   # the window may be scaled
	for i in all.size():
		var c := px * cam.unproject_position(all[i].global_position)
		var next := px * cam.unproject_position(all[i].global_position + cam.global_basis.x * 1.35)
		var half := absf(next.x - c.x)
		var lum: Array[float] = []
		for x in range(maxi(0, int(c.x - half)), mini(img.get_width(), int(c.x + half))):
			for y in img.get_height():
				var q := mask.get_pixel(x, y)
				if q.r > 0.7 and q.b > 0.7 and q.g < 0.3:
					lum.append(img.get_pixel(x, y).get_luminance())
		lum.sort()
		var black := lum.bsearch(BLACK) / float(maxi(lum.size(), 1))
		line += " | %s px=%d mid=%d black=%d%%" % [BEASTS[i], lum.size(), 255 * (lum[lum.size() / 2] if not lum.is_empty() else 0.0), black * 100]
		if judge and i < 4 and (lum.size() < 200 or black > MOST_BLACK):
			bad += 1
			line += " FAIL"
	print("[beasts] ", what, line)
	for r in all:
		for mi in r.find_children("*", "MeshInstance3D", true, false):
			mi.material_override = null
