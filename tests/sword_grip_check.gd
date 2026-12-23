extends SceneTree
## Sword grips: checks that everyone who can hold a sword or dagger (shop and dropped items, townspeople,
## companions, monsters) closes the fist on its handle: under the guard, not on the pommel or the blade.
## No world is built, so it takes seconds. With a window (xvfb-run) it also saves people holding them to
## user://sword_grips_<n>.png, a close-up of the hand above each. Exit code 1 if a check fails.

const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
const FIST := 0.04   # half a fist's width along the handle, metres

var art
var models
var bad := 0
var seen := {}


func _initialize() -> void:
	_run()


func _json(file: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/" + file))


func _run() -> void:
	art = ArtAssets.new()
	art.load_all()
	models = Models.new()
	models.art = art
	var items: Dictionary = _json("items.json")["items"]
	for id in items:
		var d: Dictionary = items[id]
		if str(d.get("wkind", "")) in ["sword", "dagger"]:
			_check(id, (d["look"] as Dictionary).merged({"weapon": d["wkind"], "two_hand": d.get("two_hand", false)}))
	for n in _json("npcs.json")["npcs"]:
		_check(str(n["name"]), n["look"])
	for a in _json("adventurers.json")["roster"]:
		_check(str(a["name"]), a["look"])
	_check("monsters", {"weapon": "sword"})
	print("[grip] ", seen.size(), " swords and daggers, ", bad, " problems")
	if DisplayServer.get_name() != "headless":
		await _pictures(items)
	quit(1 if bad > 0 else 0)


func _check(who: String, look: Dictionary) -> void:
	var kind := str(look.get("weapon", ""))
	if not kind in ["sword", "dagger"]:
		return
	var file := str(look.get("weapon_model", ""))
	var two := bool(look.get("two_hand", false))
	var key := "%s|%s|%s|%s" % [kind, file, look.get("weapon_length", 0.0), two]
	if seen.has(key):
		return
	seen[key] = true
	var node: Node3D = art.weapon_node(kind, file, float(look.get("weapon_length", 0.0)), "", int(look.get("weapon_axis", -1)), bool(look.get("weapon_flip", false)), two)
	if node == null:
		_fail(who, "no model")
		return
	var mi: MeshInstance3D = node.get_child(0)
	var tris := mi.mesh.get_faces()
	var lo := 9.0
	var hi := -9.0
	for i in tris.size():
		tris[i] = mi.transform * tris[i]
		lo = minf(lo, tris[i].y)
		hi = maxf(hi, tris[i].y)
	# How wide the weapon is around the fist's middle, a little above and below it.
	var inside := false
	var fist := 0.0
	for y in [-0.02, 0.0, 0.02]:
		var x := _span(tris, y)
		inside = inside or (x.x < 0.0 and x.y > 0.0)
		fist = maxf(fist, x.y - x.x)
	var guard := 0.0   # how far above the fist's middle the weapon first widens into a guard
	for s in 40:
		var y: float = FIST + s * 0.01
		if y > lo + (hi - lo) * 0.5:
			break
		var x := _span(tris, y)
		if x.y - x.x > fist * 1.8:
			guard = y
			break
	print("[grip] %s: %.2f m, fist %.0f mm from the end, handle %.0f mm wide, guard %.0f mm above" % [who, hi - lo, -lo * 1000.0, fist * 1000.0, guard * 1000.0])
	if -lo < 0.034:
		_fail(who, "the fist is on the very end")
	if not inside:
		_fail(who, "the handle is beside the fist")
	if hi < -lo:
		_fail(who, "held by the blade")
	# A long handle leaves the pommel well clear of a hand that sits under the guard.
	if not two and guard > 0.115 and not file.begins_with("weapons/sets/"):
		_fail(who, "the guard is %.0f mm above the fist" % (guard * 1000.0))
	node.free()


## The piece of the weapon at height y nearest the fist's middle, as [x from, x to].
func _span(tris: PackedVector3Array, y: float) -> Vector2:
	var parts: Array = []
	for i in range(0, tris.size(), 3):
		var l := 9.0
		var h := -9.0
		for e in 3:
			var p := tris[i + e]
			var q := tris[i + (e + 1) % 3]
			if (p.y > y) != (q.y > y):
				var x := lerpf(p.x, q.x, (y - p.y) / (q.y - p.y))
				l = minf(l, x)
				h = maxf(h, x)
		if l <= h:
			parts.append(Vector2(l, h))
	parts.sort()
	var best := Vector2(9, 9)
	var cur := Vector2(9, 9)
	for p in parts:
		cur = p if cur.x == 9.0 or p.x > cur.y + 0.0005 else Vector2(cur.x, maxf(cur.y, p.y))
		if best.x == 9.0 or _off(cur) <= _off(best):
			best = cur
	return Vector2.ZERO if best.x == 9.0 else best


func _off(v: Vector2) -> float:
	return maxf(0.0, maxf(v.x, -v.y))


func _fail(who: String, why: String) -> void:
	bad += 1
	print("[grip] FAIL ", who, ": ", why)


func _pictures(items: Dictionary) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#8997a4")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.78, 0.9)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 30, 0)
	sun.light_energy = 1.5
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	root.add_child(cam)
	cam.make_current()
	root.msaa_3d = Viewport.MSAA_4X
	var line: Array = []   # [name, look, moves]
	for n in _json("npcs.json")["npcs"]:
		if str(n["look"].get("weapon", "")) == "sword" and line.size() < 1:
			line.append([str(n["name"]), (n["look"] as Dictionary).merged({"_set": "sword", "shield": false}, true)])
	for a in _json("adventurers.json")["roster"]:
		if str(a["look"].get("weapon", "")) in ["sword", "dagger"] and line.size() < 4:
			line.append([str(a["name"]), (a["look"] as Dictionary).merged({"role": str(a["class"]), "_set": "dual" if a["look"].has("off_weapon") else "sword", "shield": false}, true)])
	for id in ["worn_sword", "nicked_sword", "hook_guard_sabre", "nightsteel_longsword", "rusty_dirks", "leaf_dagger", "plain_greatsword", "bastard_sword"]:
		var d: Dictionary = items[id]
		var look: Dictionary = (d["look"] as Dictionary).merged({"weapon": d["wkind"], "two_hand": d.get("two_hand", false), "skin": "#d5a074",
			"role": "warrior" if d.get("two_hand", false) else "stalker", "shield": false})
		if d.get("two_hand", false):
			look["_set"] = "great"
		else:
			look["_set"] = "dual"
			look["off_weapon"] = d["wkind"]
			for k in ["model", "length", "texture", "axis", "flip"]:
				if d["look"].has("weapon_" + k):
					look["off_weapon_" + k] = d["look"]["weapon_" + k]
		line.append([id, look])
	await process_frame   # a pose only takes once the tree is running
	for i in range(0, line.size(), 4):
		var stage := Node3D.new()
		root.add_child(stage)
		var hands: Array = []
		for j in mini(4, line.size() - i):
			var m: Dictionary = models.make_human((line[i + j][1] as Dictionary).merged({"name": line[i + j][0]}))
			var r: Node3D = m["root"]
			stage.add_child(r)
			r.position.x = j * 1.7
			r.rotation.y = -0.5
			if m.has("anim"):
				(m["anim"] as AnimationPlayer).play(str(m["roles"].get("idle", "idle")))
				(m["anim"] as AnimationPlayer).seek(0.0, true)
				(m["anim"] as AnimationPlayer).pause()
			hands.append(r.get_meta("weapon_node"))
		cam.size = 3.7
		cam.look_at_from_position(Vector3(2.55, 1.1, 8), Vector3(2.55, 1.1, 0))
		var sheet: Image
		var w := 0   # a close-up's side
		for k in 1 + hands.size():
			if k > 0:
				var c: Vector3 = (hands[k - 1] as Node3D).global_position
				cam.size = 0.42
				cam.look_at_from_position(c + Vector3(-0.7, 0.35, 1.0), c)
			for f in 6:
				await process_frame
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			if k == 0:
				w = img.get_width() / 4
				sheet = Image.create(img.get_width(), img.get_height() + w, false, Image.FORMAT_RGB8)
				sheet.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(0, w))
			else:
				var q := mini(img.get_width(), img.get_height())
				var cut := img.get_region(Rect2i((img.get_width() - q) / 2, (img.get_height() - q) / 2, q, q))
				cut.resize(w, w)
				sheet.blit_rect(cut, Rect2i(Vector2i.ZERO, cut.get_size()), Vector2i((k - 1) * w, 0))
		sheet.save_png("user://sword_grips_%d.png" % (i / 4))
		stage.queue_free()
		await process_frame
