## Builds the Barrow of the Stones beneath the Forgotten Sanctuary, from data/barrow.json.
## Owned by the crypt thread. world_builder.gd calls build() once; the helpers it uses (part, box,
## cyl, mat, _prop, _mm, flames, crypt_lights) stay in world_builder.gd.
##
## The look aims at an old dungeon crawl: dark stone, little light, blood on the floor, bones in
## heaps, cramped rooms and stairs going deeper. Only some rooms are lit; elsewhere the player's
## own light (crypt.gd) is all there is.
extends RefCounted

var wb             # world_builder.gd
var wd             # world_data.gd
var root: Node3D
var C := 2.0
var y0 := -40.0
var ch := 6.0

# Filled in for crypt.gd, the crypt's runtime.
var chests: Array = []      # {"node", "pos", "table", "big", "rot"}
var traps: Array = []       # {"node", "pos", "tile": Vector2i, "damage", "period", "phase"}
var urns: Array = []        # {"node", "pos"}
var stairs: Array = []      # {"id", "dir", "pos" (trigger point), "to", "face", "label", "tag": Label3D}
var corpses: Array = []     # {"node", "pose"}

# Deep-crypt thread, Dec 19: the crypt is twelve levels now (fifteen since the Buried Court). Each level is built into its own node
# (CryptLevel<n>) the first time it is needed, so startup stays as quick as with three levels.
const WallWriting := preload("res://scripts/wall_writing.gd")
const CryptProps = preload("res://scripts/crypt_props.gd")
const CryptCave = preload("res://scripts/crypt_cave.gd")
const CryptDecor = preload("res://scripts/crypt_decor.gd")
const CryptSecrets = preload("res://scripts/crypt_secrets.gd")
const ThroneRoom = preload("res://scripts/throne_room.gd")
const BossDoors = preload("res://scripts/boss_doors.gd")
const FLOOR_SHADER := preload("res://assets/shaders/crypt_floor.gdshader")
const WALL_SHADER := preload("res://assets/shaders/crypt_wall.gdshader")
const ROOF_SHADER := preload("res://assets/shaders/crypt_roof.gdshader")
var base_root: Node3D      # world_builder's root, where the level nodes hang
var levels := {}           # n -> Node3D, the levels built so far
var lv := 0                # level being built
var lx0 := 0               # its first and last+1 crypt-grid column
var lx1 := 0
var theme := "barrow"      # barrow, gaol, deep, vault or court (barrow.json level_info "theme")
var props                  # crypt_props.gd helper
var decor                  # crypt_decor.gd: the models lying about
var cave                   # crypt_cave.gd as worked out for the level being built
var waystones: Array = []  # {"id", "name", "level", "pos", "to", "node"}
var lore: Array = []       # {"id", "title", "text", "kind", "level", "pos", "node"}
var _theme_mats := {}
var hidden := {}           # hidden room id -> {"wall", "crack", "room"}: its nodes (crypt_secrets.gd)
var beacons: Array = []     # {"id", "level", "pos", "flame", "light", "ember", "lit"}: braziers the player lights (crypt.gd)
var cores := {}             # n -> the heart of level n's rock (crypt_cave.gd _core): what stands behind it isn't drawn
var lamps: Array = []       # {"level", "pos", "flame", "light"}: fire bowls hung in boss rooms, always lit


## Learns where everything in the crypt is and starts on the first floor's walls on a worker thread, so
## they are ready by the time the outdoor world is built. build() does the rest.
## Starts working out floor 1's walls as soon as the crypt's data is there, while the rest of the game is
## still being read. World data keeps the builder until world_builder.gd takes it over.
static func head_start(world) -> void:
	if not world.has_crypt():
		return
	var cb = new()
	cb._take_world(world)
	cb.prebuild(1, true)
	world.set_meta("crypt_builder", cb)


func _take_world(world) -> void:
	wd = world
	C = wd.C
	y0 = wd.CRY_Y
	ch = float(wd.cr.get("ceiling_h", 6.0))


func prepare(builder) -> void:
	wb = builder
	if wd == null:
		_take_world(builder.wd)
	root = builder.root
	base_root = builder.root
	props = CryptProps.new()
	props.cb = self
	decor = CryptDecor.new()
	decor.cb = self
	# Stairs, chests, waystones and story pieces are known for every level from the start (crypt.gd
	# needs them); their models come with their level.
	_stairs_data()
	_chests_data()
	_marks_data()
	if first_shell.is_empty():
		prebuild(1, true)   # the title screen waits for this floor


func build(builder) -> void:
	if wb == null:
		prepare(builder)
	# Only the first floor is built now. The floor below is worked out on a worker thread while the
	# player is on the one above (prebuild), so loading the game waits for one floor.
	build_level(1)


## Builds level n into its own node, once. Returns that node.
func build_level(n: int) -> Node3D:
	if levels.has(n):
		return levels[n]
	var infos: Array = wd.cr.get("level_info", [])
	if n < 1 or n > infos.size():
		return null
	var li: Dictionary = infos[n - 1]
	_tidy_jobs(n)
	lv = n
	lx0 = int(li["x"])
	lx1 = int(li["x"]) + int(li["w"])
	theme = str(li.get("theme", "barrow"))
	var node := Node3D.new()
	node.name = "CryptLevel%d" % n
	base_root.add_child(node)
	var keep_root: Node3D = wb.root
	wb.root = node
	root = node
	var tm := Time.get_ticks_msec()
	var times := {}
	_shell()
	times["shell"] = Time.get_ticks_msec() - tm
	_furniture()
	_corpses()
	_gore()
	_stairs()
	_exit_gate()
	_traps()
	_chests()
	times["furn"] = Time.get_ticks_msec() - tm
	_dressing()
	times["dress"] = Time.get_ticks_msec() - tm
	props.build_level(n)
	decor.scatter(cave)
	for s in wd.secrets:
		if int(s["level"]) == n:
			CryptSecrets.furnish(self, s)
	decor.trim(node)
	cave = null
	times["props"] = Time.get_ticks_msec() - tm
	if OS.has_environment("EF_PROFILE"):
		print("build ", n, " ", times)
	wb.root = keep_root
	root = base_root
	levels[n] = node
	return node


## Is crypt-grid column x on the level being built?
func _in(x: float) -> bool:
	return x >= float(lx0) - 0.6 and x < float(lx1) + 0.6


## Whether the rock of level n may hide things from a camera at p. Not while the camera is in the rock itself,
## as it can be for a moment when it swings round behind the player: then all would be hidden.
func hides(n: int, p: Vector3) -> bool:
	return cores.has(n) and not CryptCave.in_core(cores[n], p)


## Level n's node shown, every other level hidden (n = 0 hides them all).
func show_level(n: int) -> void:
	for k in levels:
		(levels[k] as Node3D).visible = (k == n)


## A surface material from one of the deep-crypt textures (world triplanar, like the other stone).
func theme_mat(tex: String, tint: Color, size_m: float, use_vc := false) -> Material:
	var key := tex + str(tint) + str(size_m) + str(use_vc)
	if _theme_mats.has(key):
		return _theme_mats[key]
	var path := "res://assets/crypt/textures/" + tex + ".jpg"
	var m: Material = null
	if wb.assets != null and wb.assets.has_tex("rock") and ResourceLoader.exists(path):
		var sm: ShaderMaterial = wb.assets.surface_mat("rock", tint, use_vc)
		sm.set_shader_parameter("albedo_tex", load(path))
		var bumps := "res://assets/crypt/textures/" + tex + "_n.jpg"
		sm.set_shader_parameter("has_normal", ResourceLoader.exists(bumps))
		if ResourceLoader.exists(bumps):
			sm.set_shader_parameter("normal_tex", load(bumps))
			sm.set_shader_parameter("normal_depth", 1.0)
		sm.set_shader_parameter("has_rough", false)
		sm.set_shader_parameter("rough_val", 0.92)
		sm.set_shader_parameter("tex_scale", 1.0 / size_m)
		m = sm
	else:
		m = wb.tex_mat(tint.to_html(false), 2.5, 0.45)
	_theme_mats[key] = m
	return m


# ---------------- materials ----------------
func _crypt_mat(key: String, tint: Color, col: String) -> Material:
	if wb.assets != null and wb.assets.has_tex(key):
		return wb.assets.surface_mat(key, tint)
	return wb.tex_mat(col, 2.5, 0.45)


## A prop from assets/dungeon whose file name holds one of the words, sized to h metres, or null.
func _named_prop(words: Array, h: float, pos: Vector3, ry: float) -> Node3D:
	if wb.assets == null:
		return null
	for w in words:
		for p in wb.assets._dungeon_files:
			if str(p).get_file().to_lower().contains(str(w)):
				var r: Dictionary = wb.assets.static_mesh(p)
				if r.is_empty():
					continue
				var bb: AABB = r["aabb"]
				var sc := h / maxf(bb.size.y, 0.01)
				var mi := MeshInstance3D.new()
				mi.mesh = r["mesh"]
				mi.scale = Vector3.ONE * sc
				mi.position = pos + Vector3(0, -bb.position.y * sc, 0)
				mi.rotation.y = ry
				root.add_child(mi)
				return mi
	return null


# ---------------- floor, ceiling and walls ----------------
func _shell() -> void:
	# Dark, cold stone: the floor a shade lighter than the walls so the eye can read the room.
	var floor_m := _crypt_mat("crypt_floor", Color(0.62, 0.57, 0.52), "#4a443c")
	var wall_m := _crypt_mat("crypt_wall", Color(0.6, 0.56, 0.52), "#4e4842")
	if not (wb.assets != null and wb.assets.has_tex("crypt_floor")) and wb.assets != null and wb.assets.has_tex("wall"):
		floor_m = wb.assets.surface_mat("wall", Color(0.5, 0.46, 0.42))
	if not (wb.assets != null and wb.assets.has_tex("crypt_wall")) and wb.assets != null and wb.assets.has_tex("rock"):
		wall_m = wb.assets.surface_mat("rock", Color(0.5, 0.5, 0.52))
	var ceil_m := _crypt_mat("crypt_wall", Color(0.22, 0.21, 0.2), "#24211e")
	var rough_m: Material = null
	match theme:
		"gaol":
			# Older, tighter masonry, damp and greener: the gaol was cut before the barrow.
			floor_m = theme_mat("bricks4", Color(0.42, 0.44, 0.4), 3.0)
			wall_m = theme_mat("bricks2", Color(0.42, 0.45, 0.42), 2.2)
			rough_m = theme_mat("bricks2", Color(0.5, 0.53, 0.5), 2.2, true)
			ceil_m = theme_mat("bricks2", Color(0.17, 0.18, 0.17), 2.2)
		"deep":
			# Raw rock and packed earth.
			floor_m = theme_mat("dirt1", Color(0.34, 0.32, 0.3), 3.5)
			wall_m = theme_mat("stone2", Color(0.46, 0.45, 0.44), 3.0)
			rough_m = theme_mat("stone2", Color(0.72, 0.68, 0.63), 3.0, true)
			ceil_m = theme_mat("stone2", Color(0.2, 0.19, 0.18), 4.0)
		"vault":
			# Black stone, older than anything above it.
			floor_m = theme_mat("bricks4", Color(0.16, 0.13, 0.12), 4.0)
			wall_m = theme_mat("stone4", Color(0.15, 0.13, 0.13), 3.0)
			rough_m = theme_mat("stone4", Color(0.42, 0.36, 0.33), 3.0, true)
			ceil_m = theme_mat("stone4", Color(0.07, 0.06, 0.06), 3.0)
		"court":
			# A buried palace: ivory and dark marble under candle soot.
			floor_m = theme_mat("courtmarble", Color(0.4, 0.38, 0.4), 5.0)
			wall_m = theme_mat("courtwall", Color(0.4, 0.37, 0.39), 4.6)
			rough_m = theme_mat("courtwall", Color(0.55, 0.5, 0.52), 4.6, true)
			ceil_m = theme_mat("stone4", Color(0.13, 0.115, 0.12), 4.0)
	# Deep-crypt thread, Dec 20: one organic cavern per level (crypt_cave.gd) in place of tile boxes,
	# so no wall runs straight along the 2 m grid. barrow.json "caverns": false brings the boxes back.
	if bool(wd.cr.get("caverns", true)):
		var wmat: Material = rough_m if rough_m != null else _vc_mat("crypt_wall", Color(1.0, 0.94, 0.87))
		var rock_wall := _wall_mat()
		if rock_wall != null:
			wmat = rock_wall
			# overhead the masonry has given way to the rock it was cut from
			ceil_m = theme_mat("stone2", LOOKS.get(lv, {}).get("wall", WALLS[theme])["ceil"], 4.0)
		var cmat: Material = _vc_variant(ceil_m, Color(0.42, 0.4, 0.38))
		if rock_wall != null:
			cmat = _roof_mat(rock_wall)
		var fmat: Material = _floor_mat()
		if fmat == null:
			fmat = _vc_variant(floor_m, Color(1, 1, 1))
		_cave_shell(wmat, cmat, fmat)
		return
	var floors: Array = []
	var walls: Array = []
	var ceils: Array = []
	for y in range(-1, wd.CH + 1):
		for x in range(lx0 - 1, lx1 + 1):
			var p: Vector3 = wd.ct(x, y)
			if wd.crypt_floor(x, y):
				floors.append(Transform3D(Basis(), Vector3(p.x, y0 - 0.25, p.z)))
				ceils.append(Transform3D(Basis(), Vector3(p.x, y0 + ch + 0.25, p.z)))
			else:
				var near := false
				for dy in [-1, 0, 1]:
					for dx in [-1, 0, 1]:
						if wd.crypt_floor(x + dx, y + dy):
							near = true
				if near:
					walls.append(Transform3D(Basis(), Vector3(p.x, y0 + ch * 0.5 - 0.25, p.z)))
	wb._mm(wb.box(C, 0.5, C), floor_m, floors, false)
	wb._mm(wb.box(C, 0.5, C), ceil_m, ceils, false)
	if bool(wd.cr.get("rough_walls", true)):
		var rmat: Material = wall_m
		if rough_m != null:
			rmat = rough_m
		elif wb.assets != null and wb.assets.has_tex("rock"):
			rmat = wb.assets.surface_mat("rock", Color(0.6, 0.58, 0.56), true)
		_rough_walls(rmat)
	wb._mm(wb.box(C, ch + 0.5, C), wall_m, walls, true)


# What each part of the crypt is floored with: the paving, what has drifted over it, damp and embers.
const FLOORS := {
	"barrow": {"pave": "", "pave_tint": Color(0.82, 0.82, 0.88), "pave_size": 6.0,
		"drift": "dirt1", "drift_tint": Color(0.44, 0.38, 0.42), "drift_size": 3.0, "dirt": 0.12, "wet": 0.1},
	"gaol": {"pave": "bricks4", "pave_tint": Color(0.68, 0.82, 0.80), "pave_size": 4.2,
		"drift": "dirt1", "drift_tint": Color(0.33, 0.37, 0.33), "drift_size": 2.8, "dirt": 0.08, "wet": 0.4},
	"deep": {"pave": "rocks2", "pave_tint": Color(0.80, 0.84, 0.95), "pave_size": 3.4,
		"drift": "dirt1", "drift_tint": Color(0.52, 0.50, 0.54), "drift_size": 3.6, "dirt": 0.45, "wet": 0.3},
	"vault": {"pave": "bricks4", "pave_tint": Color(0.62, 0.50, 0.56), "pave_size": 5.0,
		"drift": "ash", "drift_tint": Color(0.72, 0.62, 0.66), "drift_size": 2.6, "dirt": 0.05, "ember": 1.2},
	"court": {"pave": "courtmarble", "pave_tint": Color(0.82, 0.80, 0.76), "pave_size": 6.0,
		"drift": "courtwax", "drift_tint": Color(0.70, 0.66, 0.56), "drift_size": 3.4, "dirt": 0.06, "wet": 0.3},
}
# Floors with a look of their own, over FLOORS and WALLS. Elisabeth, Dec 27: the embers in the cracks begin on floor 9 and
# grow floor by floor until 15. "ember" is how brightly they burn, "ember_spread" how much more of the ground they take,
# "sparks" how many drift in the air round the player (crypt_sparks.gd).
const LOOKS := {
	8: {"floor": {"pave_tint": Color(0.66, 0.60, 0.52), "drift_tint": Color(0.56, 0.49, 0.41), "dirt": 0.85, "wet": 0.12},
		"wall": {"tint": Color(0.74, 0.67, 0.60), "stain": Color(0.34, 0.30, 0.26), "moss": Color(0.12, 0.16, 0.07, 0.4), "bank": 0.9, "ceil": Color(0.18, 0.16, 0.14)}},
	9: {"sparks": 40, "floor": {"pave_tint": Color(0.66, 0.64, 0.68), "drift": "ash", "drift_tint": Color(0.52, 0.50, 0.52), "drift_size": 2.6, "dirt": 0.55, "wet": 0.0, "ember": 0.4, "ember_spread": 0.03},
		"wall": {"tint": Color(0.60, 0.57, 0.62), "stain": Color(0.17, 0.15, 0.17), "moss": Color(0, 0, 0, 0), "bank": 0.6, "ceil": Color(0.13, 0.12, 0.13)}},
	10: {"sparks": 60, "floor": {"ember": 0.22, "ember_spread": 0.0}},
	11: {"sparks": 90, "floor": {"ember": 0.36, "ember_spread": 0.02}},
	12: {"sparks": 130, "floor": {"ember": 0.55, "ember_spread": 0.04}},
	13: {"sparks": 190, "floor": {"ember": 0.8, "ember_spread": 0.0}},
	14: {"sparks": 270, "floor": {"ember": 1.1, "ember_spread": 0.05}},
	15: {"sparks": 380, "floor": {"ember": 1.45, "ember_spread": 0.12}},
}
var _floor_noise: NoiseTexture2D
# And what it is walled with: the masonry, how much has fallen to show the rock, damp and moss.
const WALLS := {
	"barrow": {"face": "", "tint": Color(0.98, 0.96, 1.0), "size": 4.4, "broken": 0.04,
		"rock": Color(0.62, 0.58, 0.72), "stain": Color(0.40, 0.37, 0.44), "bank": 0.25, "ceil": Color(0.20, 0.19, 0.25)},
	"gaol": {"face": "bricks2", "tint": Color(0.72, 0.88, 0.88), "size": 3.6, "broken": 0.05,
		"rock": Color(0.46, 0.54, 0.56), "stain": Color(0.30, 0.38, 0.37), "moss": Color(0.10, 0.19, 0.10, 0.45), "bank": 0.25,
		"ceil": Color(0.16, 0.19, 0.20)},
	"deep": {"face": "stone2", "tint": Color(0.66, 0.68, 0.84), "size": 4.2, "broken": 0.0,
		"rock": Color(1, 1, 1), "stain": Color(0.28, 0.32, 0.36), "moss": Color(0.08, 0.20, 0.17, 0.35), "bank": 0.5,
		"ceil": Color(0.17, 0.18, 0.23)},
	"vault": {"face": "bricks4", "tint": Color(0.66, 0.52, 0.58), "size": 5.0, "broken": 0.14,
		"rock": Color(0.46, 0.37, 0.43), "stain": Color(0.30, 0.25, 0.28), "bank": 0.25, "ceil": Color(0.10, 0.08, 0.10)},
	"court": {"face": "courtwall", "tint": Color(0.82, 0.80, 0.76), "size": 4.6, "broken": 0.05,
		"rock": Color(0.56, 0.52, 0.44), "stain": Color(0.34, 0.30, 0.24), "bank": 0.3, "ceil": Color(0.13, 0.11, 0.15)},
}


func sparks(n: int) -> int:
	return int(LOOKS.get(n, {}).get("sparks", 0))


## The ground of the part being built (assets/shaders/crypt_floor.gdshader), or null without its textures.
func _floor_mat() -> Material:
	var key := "floor/%s%d" % [theme, lv if LOOKS.has(lv) else 0]
	if _theme_mats.has(key):
		return _theme_mats[key]
	var f: Dictionary = (FLOORS.get(theme, FLOORS["barrow"]) as Dictionary).merged(LOOKS.get(lv, {}).get("floor", {}), true)
	var dir := "res://assets/crypt/textures/"
	var pave := str(f["pave"])
	if wb.assets == null or not ResourceLoader.exists(dir + str(f["drift"]) + "_n.jpg"):
		return null
	var m := ShaderMaterial.new()
	m.shader = FLOOR_SHADER
	if pave == "":
		var t: Dictionary = wb.assets.textures.get("crypt_floor", {})
		if not t.has("albedo") or not t.has("normal"):
			return null
		m.set_shader_parameter("pave_tex", t["albedo"])
		m.set_shader_parameter("pave_n", t["normal"])
		m.set_shader_parameter("pave_n_flip", -1.0)
	else:
		m.set_shader_parameter("pave_tex", load(dir + pave + ".jpg"))
		m.set_shader_parameter("pave_n", load(dir + pave + "_n.jpg"))
	m.set_shader_parameter("dirt_tex", load(dir + str(f["drift"]) + ".jpg"))
	m.set_shader_parameter("dirt_n", load(dir + str(f["drift"]) + "_n.jpg"))
	if _floor_noise == null:
		var n := FastNoiseLite.new()
		n.seed = 611
		n.frequency = 0.02
		n.fractal_octaves = 4
		_floor_noise = NoiseTexture2D.new()
		_floor_noise.width = 256
		_floor_noise.height = 256
		_floor_noise.seamless = true
		_floor_noise.generate_mipmaps = true
		_floor_noise.noise = n
	m.set_shader_parameter("noise_tex", _floor_noise)
	m.set_shader_parameter("pave_tint", f["pave_tint"])
	m.set_shader_parameter("dirt_tint", f["drift_tint"])
	m.set_shader_parameter("pave_size", f["pave_size"])
	m.set_shader_parameter("dirt_size", f["drift_size"])
	m.set_shader_parameter("light_joints", f.get("light_joints", false))
	m.set_shader_parameter("dirt", f["dirt"])
	m.set_shader_parameter("wet", f.get("wet", 0.0))
	m.set_shader_parameter("ember", f.get("ember", 0.0))
	m.set_shader_parameter("ember_spread", f.get("ember_spread", 0.0))
	_theme_mats[key] = m
	return m


## The walls of the part being built (assets/shaders/crypt_wall.gdshader), or null without its textures.
## It carries the floor's own settings, so the ground can run up the foot of the rock.
func _wall_mat() -> Material:
	var key := "walls/%s%d" % [theme, lv if LOOKS.has(lv) else 0]
	if _theme_mats.has(key):
		return _theme_mats[key]
	var fm := _floor_mat() as ShaderMaterial
	var dir := "res://assets/crypt/textures/"
	if fm == null or not WALLS.has(theme):
		return null
	var w: Dictionary = (WALLS[theme] as Dictionary).merged(LOOKS.get(lv, {}).get("wall", {}), true)
	var m := ShaderMaterial.new()
	m.shader = WALL_SHADER
	for u in FLOOR_SHADER.get_shader_uniform_list():
		var un := str(u["name"])
		m.set_shader_parameter(un, fm.get_shader_parameter(un))
	var face := str(w["face"])
	if face == "":
		var t: Dictionary = wb.assets.textures.get("crypt_wall", {})
		if not t.has("albedo") or not t.has("normal"):
			return null
		m.set_shader_parameter("wall_tex", t["albedo"])
		m.set_shader_parameter("wall_n", t["normal"])
		m.set_shader_parameter("wall_n_flip", -1.0)
	else:
		m.set_shader_parameter("wall_tex", load(dir + face + ".jpg"))
		m.set_shader_parameter("wall_n", load(dir + face + "_n.jpg"))
	m.set_shader_parameter("rock_tex", load(dir + "stone2.jpg"))
	m.set_shader_parameter("rock_n", load(dir + "stone2_n.jpg"))
	m.set_shader_parameter("wall_tint", w["tint"])
	m.set_shader_parameter("rock_tint", w["rock"])
	m.set_shader_parameter("stain", w["stain"])
	m.set_shader_parameter("moss", w.get("moss", Color(0, 0, 0, 0)))
	m.set_shader_parameter("wall_size", w["size"])
	m.set_shader_parameter("grey", w.get("grey", 0.0))
	m.set_shader_parameter("broken", w["broken"])
	m.set_shader_parameter("wall_light_joints", w.get("light_joints", false))
	m.set_shader_parameter("floor_y", y0)
	m.set_shader_parameter("bank", w["bank"])
	_theme_mats[key] = m
	return m


# The roof is the wall's own stone, darker for the soot. The caves' is lighter: it hangs high, far from any lamp,
# but on floor 7 the goblins' own lamps hang under it.
const ROOF := {"barrow": 0.62, "gaol": 0.62, "deep": 1.5, "vault": 0.6, "court": 0.55}
const ROOF_AT := {7: 0.95}


## The ceiling of the part being built (assets/shaders/crypt_roof.gdshader), in the colours of its walls.
func _roof_mat(wall: ShaderMaterial) -> Material:
	var key := "roof/%s%d" % [theme, lv if LOOKS.has(lv) or ROOF_AT.has(lv) else 0]
	if _theme_mats.has(key):
		return _theme_mats[key]
	var m := ShaderMaterial.new()
	m.shader = ROOF_SHADER
	for u in ROOF_SHADER.get_shader_uniform_list():
		m.set_shader_parameter(str(u["name"]), wall.get_shader_parameter(str(u["name"])))
	m.set_shader_parameter("dark", pow(float(ROOF_AT.get(lv, ROOF[theme])), 2.2))
	_theme_mats[key] = m
	return m


## The vaults' ribs: plain cut stone, the colour of the pillars.
func _rib_mat() -> Material:
	var key := "rib/" + theme
	if _theme_mats.has(key):
		return _theme_mats[key]
	var m := ShaderMaterial.new()
	m.shader = ROOF_SHADER
	m.set_shader_parameter("wall_tex", load("res://assets/crypt/textures/stone2.jpg"))
	m.set_shader_parameter("wall_n", load("res://assets/crypt/textures/stone2_n.jpg"))
	m.set_shader_parameter("noise_tex", _floor_noise)
	m.set_shader_parameter("wall_tint", CryptDecor.STONEWORK[theme])
	m.set_shader_parameter("wall_size", 2.4)
	m.set_shader_parameter("dark", 1.6)
	_theme_mats[key] = m
	return m


## The barrow's own stone, painted by the cave's vertex shading.
func _vc_mat(key: String, tint: Color) -> Material:
	if wb.assets != null and wb.assets.has_tex(key):
		return wb.assets.surface_mat(key, tint, true)
	if wb.assets != null and wb.assets.has_tex("rock"):
		return wb.assets.surface_mat("rock", tint, true)
	return wb.tex_mat(tint.to_html(false), 2.5, 0.45)


## A copy of a surface material that also takes the cave's vertex shading (same texture and tint).
func _vc_variant(m: Material, tint_mul: Color) -> Material:
	if m is ShaderMaterial:
		var key := str(m.get_instance_id()) + str(tint_mul)
		if _theme_mats.has(key):
			return _theme_mats[key]
		var c := (m as ShaderMaterial).duplicate() as ShaderMaterial
		c.set_shader_parameter("use_vc", true)
		var t = c.get_shader_parameter("tint")
		if t is Color:
			c.set_shader_parameter("tint", (t as Color) * tint_mul)
		_theme_mats[key] = c
		return c
	return m


## Things that sit against a wall (stairs, the way out, wall lights, chains, carvings): the rock
## stays plain beside them so they don't float or sink.
func calm_points(x_from: int, x_to: int) -> Array:
	var out: Array = []
	var cr: Dictionary = wd.cr
	var inside := func(x: float) -> bool: return x >= float(x_from) - 0.6 and x < float(x_to) + 0.6
	for s in cr.get("stairs", []):
		var at: Array = s["at"]
		if inside.call(float(at[0])):
			var wl: Array = s.get("wall", [0, -1])
			out.append(wd.ct(float(at[0]) + float(wl[0]) * 0.5, float(at[1]) + float(wl[1]) * 0.5))
	var e: Dictionary = cr.get("entrance", {})
	if e.has("exit_tile") and inside.call(float(e["exit_tile"][0])):
		var wl2: Array = e.get("exit_wall", [0, 1])
		out.append(wd.ct(float(e["exit_tile"][0]) + float(wl2[0]) * 0.5, float(e["exit_tile"][1]) + float(wl2[1]) * 0.5))
	for wlg in cr.get("wall_lights", []):
		if wlg is Array and inside.call(float(wlg[0])):
			out.append(wd.ct(float(wlg[0]), float(wlg[1])))
		elif wlg is Dictionary and wlg.has("at") and inside.call(float(wlg["at"][0])):
			out.append(wd.ct(float(wlg["at"][0]), float(wlg["at"][1])))
	for d in cr.get("decor", []):
		if d is Dictionary and d.has("at") and inside.call(float(d["at"][0])):
			out.append(wd.ct(float(d["at"][0]), float(d["at"][1])))
	for l in cr.get("lore", []):
		if str(l.get("kind", "")) == "carving" and inside.call(float(l["at"][0])):
			out.append(wd.ct(float(l["at"][0]), float(l["at"][1])))
	for s in wd.secrets:
		var k: Array = s["neck"]
		if inside.call(float(k[0])):
			out.append(wd.ct(float(k[0]) + (float(k[2]) - 1.0) * 0.5, float(k[1]) + (float(k[3]) - 1.0) * 0.5))
	return out


var first_shell: Array = []   # floor 1's walls, slow to work out and always the same: kept for the next build


func _cave_shell(wmat: Material, cmat: Material, fmat: Material) -> void:
	var pieces: Array = []
	if _pre_done.has(lv):
		pieces = _pre_done[lv]
		_pre_done.erase(lv)
	elif lv == 1 and not first_shell.is_empty():
		pieces = first_shell
	else:
		pieces = _rough_compute(lx0, lx1, theme)
	if lv == 1:
		first_shell = pieces
	for pc in pieces:
		if str(pc["kind"]) == "cave":
			cave = pc["cave"]
			continue
		if str(pc["kind"]) == "core":
			cores[lv] = pc
			var hide := OccluderInstance3D.new()
			hide.name = "Core"
			var sheets := ArrayOccluder3D.new()
			sheets.set_arrays(pc["verts"], pc["index"])
			hide.occluder = sheets
			root.add_child(hide)
			continue
		var mi := MeshInstance3D.new()
		mi.set_meta("shell", true)
		mi.mesh = pc["mesh"]
		if theme == "court":   # its halls stand in one line, so without this the first view would draw the whole floor
			mi.visibility_range_end = 84.0
		if pc.has("id"):
			if not hidden.has(pc["id"]):
				hidden[pc["id"]] = {}
			hidden[pc["id"]]["crack" if str(pc["kind"]) == "crack" else "wall"] = mi
		match str(pc["kind"]):
			"wall", "hidden_wall":
				mi.material_override = wmat
				mi.layers |= WallWriting.LAYER
			"crack":
				mi.material_override = CryptSecrets.crack_mat()
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.visible = false
			"ceil":
				mi.material_override = cmat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			"rib":
				mi.material_override = _rib_mat()
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_:
				mi.material_override = fmat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)


# Rough stone: only the wall faces that look into a room are built, as uneven blocks of stone with
# mortar gaps, bulging faces and broken corners. Plain boxes stay behind them, so nothing shows through.
const STONE_RES := 0.14
const COURSE_H := 0.62
var _last_dome := 1.0


func _h2(a: int, b: int, c: int) -> float:
	var h := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h ^ (h >> 16)) & 0xffff) / 65535.0


## How far the stone at world point p stands out from a wall plane facing n (metres, 0 to about 0.16).
func _stone_d(n: Vector3, p: Vector3) -> float:
	var u := p.z * signf(n.x) if absf(n.x) > 0.5 else -p.x * signf(n.z)
	var side := (0 if absf(n.x) > 0.5 else 2) + (0 if (n.x + n.z) > 0.0 else 1)
	var k := int(floor(p.y / COURSE_H))
	var chh := COURSE_H * (0.85 + 0.3 * _h2(k, 7, 0))
	var fv := fposmod(p.y, COURSE_H) / COURSE_H
	var shift := _h2(k, 3, side) * 1.3
	var L := 0.75 + 0.45 * _h2(k, 11, side)
	var j := int(floor((u + shift) / L))
	var fu := fposmod(u + shift, L) / L
	var r := _h2(j, k, side + 17)
	var e := minf(minf(fu, 1.0 - fu) * L, minf(fv, 1.0 - fv) * chh)
	var dome := smoothstep(0.0, 0.18 + 0.1 * r, e)
	var tilt := (fu - 0.5) * (r - 0.5) * 0.08 + (fv - 0.5) * (_h2(j, k, 5) - 0.5) * 0.06
	var grain := 0.012 * sin(p.y * 9.1 + u * 7.3) * sin(u * 5.7 - p.y * 3.1)
	_last_dome = dome * (0.8 + 0.2 * r)
	return 0.015 + (0.06 + 0.1 * r) * dome + tilt * dome + grain


## How far the wall stands out at p, by the level's look: barrow masonry, the gaol's smaller
## blocks, the caves' lumpy rock, the vault's huge smooth blocks.
var _rock_noise: FastNoiseLite


func _wall_d(n: Vector3, p: Vector3) -> float:
	match _wtheme:
		"deep":
			if _rock_noise == null:
				_rock_noise = FastNoiseLite.new()
				_rock_noise.seed = 77
				_rock_noise.frequency = 0.45
				_rock_noise.fractal_octaves = 4
				_rock_noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
			# ridged rock with rough bands, deep cracks dark, bulges lit
			var v := _rock_noise.get_noise_3dv(p) * 0.5 + 0.5
			var v2 := _rock_noise.get_noise_3dv(p * 2.3 + Vector3(13, 5, 9)) * 0.5 + 0.5
			var band := sin(p.y * 2.6 + v * 3.0) * 0.5 + 0.5
			var d := 0.04 + 0.5 * v * v + 0.14 * v2 + 0.06 * band
			_last_dome = clampf(0.18 + d * 1.5, 0.12, 1.0)
			return d
		"gaol":
			return _stone_d(n, p * Vector3(1.45, 1.4, 1.45)) * 0.8
		"vault":
			var d := _stone_d(n, p * Vector3(0.55, 0.5, 0.55))
			_last_dome = 0.6 + 0.4 * _last_dome
			return d * 0.7
	return _stone_d(n, p)


func _rough_walls(m: Material) -> void:
	var meshes: Array = []
	if _pre_done.has(lv):
		meshes = _pre_done[lv]
		_pre_done.erase(lv)
	else:
		meshes = _rough_compute(lx0, lx1, theme)
	for mesh in meshes:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = m
		root.add_child(mi)


## Deep-crypt thread: rough wall meshes for a level, made on a worker thread ahead of time so the
## stair down doesn't stall. build_level waits for its own.
var _jobs := {}            # levels being worked out on worker threads: n -> {"task", "cave", "meshes"}
var _wtheme := "barrow"    # the look _wall_d works to (set by whoever is computing)
var _pre_done := {}        # n -> meshes made ahead for a level not built yet


## Starts working out level n's walls on a worker thread. One floor at a time, unless now is set: the player
## is waiting for this one, so it neither queues behind another floor nor holds back from the processor.
## Always a high priority task: Godot gets the graphics card's quick versions of new materials ready in the low
## priority slots, of which a four-core PC has one or two. A floor in there kept them waiting for its whole
## making, and until they come everything new is drawn the slow way.
func prebuild(n: int, now := false) -> void:
	_tidy_jobs()
	if levels.has(n) or _pre_done.has(n) or _jobs.has(n) or (not now and not _jobs.is_empty()):
		return
	var infos: Array = wd.cr.get("level_info", [])
	if n < 1 or n > infos.size():
		return
	var li: Dictionary = infos[n - 1]
	var job := {"cave": CryptCave.new(), "meshes": [], "task": -1}
	_jobs[n] = job
	var x0 := int(li["x"])
	var x1 := int(li["x"]) + int(li["w"])
	var th := str(li.get("theme", "barrow"))
	if now:
		CryptCave.hurry_by(1)
	job["task"] = WorkerThreadPool.add_task(func():
		job["meshes"] = _rough_compute(x0, x1, th, job["cave"], now)
		if now:   # here and not in _tidy_jobs, which nobody calls once the player has quit to the title
			CryptCave.hurry_by(-1)
		, true)


## Moves finished work from _jobs to _pre_done, and with wait_n waits for that level's.
func _tidy_jobs(wait_n := 0) -> void:
	for n in _jobs.keys():
		if n == wait_n or WorkerThreadPool.is_task_completed(int(_jobs[n]["task"])):
			WorkerThreadPool.wait_for_task_completion(int(_jobs[n]["task"]))
			_pre_done[n] = _jobs[n]["meshes"]
			_jobs.erase(n)


## Whether level n can be shown without working out its walls first.
func ready(n: int) -> bool:
	_tidy_jobs()
	return levels.has(n) or _pre_done.has(n)


func prebuild_busy() -> bool:
	_tidy_jobs()
	return not _jobs.is_empty()


## How far along level n's walls are, 0 to 1.
func prebuild_progress(n: int) -> float:
	if ready(n):
		return 1.0
	return (_jobs[n]["cave"] as CryptCave).progress() if _jobs.has(n) else 0.0


func _rough_compute(x_from: int, x_to: int, th: String, shape: CryptCave = null, hurry := false) -> Array:
	if bool(wd.cr.get("caverns", true)):
		if shape == null:
			shape = CryptCave.new()
		shape.doors = _doors(x_from, x_to)
		return shape.compute(wd, x_from, x_to, th, y0, calm_points(x_from, x_to), hurry)
	_wtheme = th
	var out_meshes: Array = []
	var faces: Array = []
	var lines := {}
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for y in wd.CH:
		for x in range(x_from, x_to):
			if not wd.crypt_floor(x, y):
				continue
			var c: Vector3 = wd.ct(x, y)
			for d0 in dirs:
				var d: Vector2i = d0
				if wd.crypt_floor(x + d.x, y + d.y):
					continue
				var n := Vector3(-d.x, 0, -d.y)
				var mid := c + Vector3(d.x, 0, d.y) * (C * 0.5)
				var along := Vector3(absf(float(d.y)), 0, absf(float(d.x)))
				var a := mid - along * (C * 0.5)
				var b := mid + along * (C * 0.5)
				faces.append([n, a, b])
				for q in [a, b]:
					var key := Vector2i(roundi(q.x * 100.0), roundi(q.z * 100.0))
					if not lines.has(key):
						lines[key] = {}
					lines[key][Vector2i(roundi(n.x), roundi(n.z))] = n
	var yb := y0 - 0.25
	var yt := y0 + ch + 0.25
	var res := STONE_RES if th == "barrow" else (0.2 if th == "deep" else 0.18)
	var nv := int(ceil((yt - yb) / res))
	var nu := int(ceil(C / res))
	var chunks := {}
	for f in faces:
		var n: Vector3 = f[0]
		var a: Vector3 = f[1]
		var b: Vector3 = f[2]
		var ck := Vector2i(int(floor(a.x / 16.0)), int(floor(a.z / 16.0)))
		if not chunks.has(ck):
			var st0 := SurfaceTool.new()
			st0.begin(Mesh.PRIMITIVE_TRIANGLES)
			chunks[ck] = [st0, 0]
		var st: SurfaceTool = chunks[ck][0]
		var base: int = chunks[ck][1]
		var flip := (b - a).cross(Vector3.UP).dot(n) > 0.0
		for iv in nv + 1:
			var yy := lerpf(yb, yt, float(iv) / nv)
			for iu in nu + 1:
				var p := a.lerp(b, float(iu) / nu)
				p.y = yy
				var off := Vector3.ZERO
				var shade := 1.0
				if iu == 0 or iu == nu:
					var key := Vector2i(roundi(p.x * 100.0), roundi(p.z * 100.0))
					for nn in lines.get(key, {n: n}).values():
						off += nn * _wall_d(nn, p)
						shade = minf(shade, _last_dome)
				else:
					off = n * _wall_d(n, p)
					shade = _last_dome
				var edge := minf(yy - yb, yt - yy)
				off *= clampf(edge / 0.3, 0.0, 1.0)
				# Mortar gaps much darker than the stone faces, and the stone darkens toward
				# the floor where damp and grime collect.
				var v := (0.35 + 0.65 * clampf(shade, 0.0, 1.0)) * lerpf(0.6, 1.0, clampf((yy - y0) / 1.6, 0.0, 1.0))
				st.set_color(Color(v, v * 0.97, v * 0.94))
				st.add_vertex(p + off)
		for iv in nv:
			for iu in nu:
				var i0 := base + iv * (nu + 1) + iu
				var i1 := i0 + 1
				var i2 := i0 + nu + 1
				var i3 := i2 + 1
				if flip:
					st.add_index(i0); st.add_index(i2); st.add_index(i1)
					st.add_index(i1); st.add_index(i2); st.add_index(i3)
				else:
					st.add_index(i0); st.add_index(i1); st.add_index(i2)
					st.add_index(i1); st.add_index(i3); st.add_index(i2)
		chunks[ck][1] = base + (nv + 1) * (nu + 1)
	for ck in chunks:
		var st: SurfaceTool = chunks[ck][0]
		st.generate_normals()
		out_meshes.append(st.commit())
	return out_meshes


# ---------------- pillars, coffins, bones, throne ----------------
func _furniture() -> void:
	var cr: Dictionary = wd.cr
	var st_m: Material = _crypt_mat("crypt_wall", Color(0.55, 0.52, 0.5), "#4e4842")
	var bone: Material = wb.mat("#a89f88", "", 0.85)
	var loose: Array = []
	for pp in cr.get("pillars", []):
		# in the caverns, crypt_cave.gd draws pillars as columns of living rock
		if not _in(float(pp[0])) or bool(cr.get("caverns", true)):
			continue
		var p: Vector3 = wd.ct(float(pp[0]), float(pp[1]))
		if wb._prop("pillar", ch, p, 0.0) == null:
			wb.part(root, wb.cyl(0.62, 0.7, ch, 14), st_m, p + Vector3(0, ch * 0.5, 0))
			wb.part(root, wb.box(1.7, 0.4, 1.7), st_m, p + Vector3(0, 0.2, 0))
			wb.part(root, wb.box(1.7, 0.45, 1.7), st_m, p + Vector3(0, ch - 0.22, 0))
	for cp in cr.get("coffins", []):
		# "blocked" entries are tiles that can't be walked (barred cells, lava, big props): no coffin
		if not _in(float(cp[0])) or cp.size() > 3:
			continue
		var p: Vector3 = wd.ct(float(cp[0]), float(cp[1]))
		var ry := deg_to_rad(float(cp[2]) if cp.size() > 2 else 0.0)
		if decor.place("sarcophagus_open" if (int(cp[0]) + int(cp[1])) % 3 == 0 else "sarcophagus", p, ry, 0.9) == null and wb._prop("coffin", 1.0, p, ry) == null:
			var holder := Node3D.new()
			holder.position = p
			holder.rotation.y = ry
			root.add_child(holder)
			wb.part(holder, wb.box(1.1, 0.8, 2.1), st_m, Vector3(0, 0.4, 0))
			wb.part(holder, wb.box(1.25, 0.18, 2.25), st_m, Vector3(0, 0.88, 0), Vector3(0.0, 0.05, 0.0))
	for bp in cr.get("braziers", []):
		if _in(float(bp[0])):
			_brazier(wd.ct(float(bp[0]), float(bp[1])))
	for lp in cr.get("hanging_lamps", []):
		if _in(float(lp[0])):
			_hanging_lamp(wd.ct(float(lp[0]), float(lp[1])))
	# Heaps of bones: real skull-and-bone props where the pack has them, with loose bones round them.
	var rng := RandomNumberGenerator.new()
	rng.seed = 911 + lv
	for bp in cr.get("bones", []):
		if not _in(float(bp[0])):
			continue
		var p: Vector3 = wd.ct(float(bp[0]), float(bp[1]))
		p += Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5))
		var kind: String = ["bones_a", "bones_b", "bones_a", "bone_heap", "remains"][rng.randi() % 5]
		if decor.place(kind, p, rng.randf() * TAU) != null:
			continue
		if wb._prop("bones", 0.45, p, rng.randf() * TAU) == null:
			wb._prop("big_bone", 0.3, p, rng.randf() * TAU)
		for i in rng.randi_range(1, 3):
			var a := rng.randf() * TAU
			var d := rng.randf_range(0.35, 0.95)
			var ln := rng.randf_range(0.32, 0.5)
			var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.12, 0.12))
			loose.append(Transform3D(b.scaled(Vector3(ln, ln, ln)), p + Vector3(cos(a) * d, 0.035 * ln / 0.4, sin(a) * d)))
	wb._mm(_bone_mesh(), bone, loose, false)
	var tp: Array = cr.get("throne", [])
	if not tp.is_empty() and _in(float(tp[0])):
		ThroneRoom.build(self)
	BossDoors.build(self)


# ---------------- Nick's bloodied woman ----------------
## woman-3 from Nick's horror pack, rigged by the art thread on the UAL skeleton. She is set dressing,
## posed here by code: chained by the wrists to a wall in the Flayed Cells, and laid out on an
## embalming slab in the Embalming Room. Her daggers are hidden.
const CORPSE_SCN := "res://assets/crypt/corpse/bloodied_woman.glb"


func _corpses() -> void:
	var list: Array = wd.cr.get("corpses", [])
	if list.is_empty() or not ResourceLoader.exists(CORPSE_SCN):
		return
	var ps: PackedScene = load(CORPSE_SCN)
	if ps == null:
		return
	var st_m: Material = _crypt_mat("crypt_wall", Color(0.5, 0.48, 0.46), "#4a443e")
	var chain_m: Material = wb.mat("#3a3632", "", 0.55)
	for cc in list:
		var d: Dictionary = cc
		var at: Array = d["at"]
		if not _in(float(at[0])):
			continue
		var p: Vector3 = wd.ct(float(at[0]), float(at[1]))
		var ry := deg_to_rad(float(d.get("rot", 0.0)))
		var pose := str(d.get("pose", "slab"))
		var holder := Node3D.new()
		holder.position = p
		holder.rotation.y = ry
		root.add_child(holder)
		var body: Node3D = ps.instantiate()
		holder.add_child(body)
		var sk: Skeleton3D = null
		var hi := 1.9
		for n in body.find_children("*", "", true, false):
			if n is Skeleton3D:
				sk = n
			elif n is MeshInstance3D:
				var mi: MeshInstance3D = n
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if mi.name.to_lower().contains("dagger"):
					mi.visible = false
				else:
					hi = maxf(mi.get_aabb().end.y, 1.0)
		var sc := 1.72 / hi
		if sk == null:
			body.free()
			continue
		if pose == "hang":
			# Arms dragged up to the shackles, head and shoulders slumped forward, feet off the floor.
			_bend(sk, "upperarm_l", Vector3.BACK, 1.0, 68.0)
			_bend(sk, "upperarm_r", Vector3.BACK, -1.0, 68.0)
			_bend(sk, "lowerarm_l", Vector3.BACK, 1.0, 14.0)
			_bend(sk, "lowerarm_r", Vector3.BACK, -1.0, 14.0)
			_bend(sk, "spine_02", Vector3.RIGHT, 1.0, 6.0)
			_bend(sk, "neck_01", Vector3.RIGHT, 1.0, 32.0)
			_bend(sk, "thigh_l", Vector3.BACK, 1.0, -3.0)
			_bend(sk, "thigh_r", Vector3.BACK, -1.0, -3.0)
			# As far back as the rock lets her: it bulges and leans, so the closest of a few heights counts.
			var into := holder.basis.z
			var edge := p - into * C * 0.5
			var back := INF
			for h in [0.4, 0.9, 1.4, 1.9]:
				back = minf(back, (p - _on_wall(edge, into, h)).dot(into) - 0.3)
			body.transform = Transform3D(Basis().scaled(Vector3.ONE * sc), Vector3(0, 0.3, -back))
			for hn in ["hand_l", "hand_r"]:
				var bi := sk.find_bone(hn)
				if bi < 0:
					continue
				var hp: Vector3 = holder.to_local(sk.global_transform * sk.get_bone_global_pose(bi).origin)
				var top := holder.to_local(_on_wall(edge + holder.basis.x * hp.x, into, hp.y + 0.45))
				var mid := (hp + top) * 0.5
				var link: MeshInstance3D = wb.part(holder, wb.cyl(0.025, 0.025, hp.distance_to(top), 6), chain_m, mid)
				if link != null:
					link.look_at(holder.to_global(top), Vector3.FORWARD)
					link.rotate_object_local(Vector3.RIGHT, PI * 0.5)
				wb.part(holder, wb.box(0.16, 0.08, 0.12), chain_m, top)
			# A guttering candle-light at her feet, so she shows out of the dark as you come near.
			var cl := OmniLight3D.new()
			cl.light_color = Color("#ff9a4a")
			cl.light_energy = 2.0
			cl.omni_range = 4.5
			cl.position = Vector3(0.3, 0.5, -back + 0.9)
			holder.add_child(cl)
			_named_prop(["candle"], 0.3, holder.to_global(Vector3(0.3, 0.0, -back + 0.75)), 0.0)
		else:
			# Arms at her sides, laid on her back on a stone slab, head at the far end.
			_bend(sk, "upperarm_l", Vector3.BACK, 1.0, -76.0)
			_bend(sk, "upperarm_r", Vector3.BACK, -1.0, -76.0)
			_bend(sk, "neck_01", Vector3.RIGHT, 1.0, -8.0)
			var slab_h := 0.82
			holder.position += holder.basis.x * 0.4   # local +X is the wall behind the slab (rot 90)
			wb.part(holder, wb.box(0.95, slab_h, 2.15), st_m, Vector3(0, slab_h * 0.5, 0))
			wb.part(holder, wb.box(1.08, 0.1, 2.28), st_m, Vector3(0, slab_h + 0.05, 0))
			var lie := Basis(Vector3.RIGHT, -PI * 0.5).scaled(Vector3.ONE * sc)
			body.transform = Transform3D(lie, Vector3(0, slab_h + 0.12 + 0.2 * sc, 0.86))
		corpses.append({"node": holder, "pose": pose})


## Turn one bone (and everything below it) about an axis in skeleton space.
func _bend(sk: Skeleton3D, bone: String, axis: Vector3, sgn: float, deg: float) -> void:
	var i := sk.find_bone(bone)
	if i < 0:
		return
	var g: Transform3D = sk.get_bone_global_pose(i)
	g.basis = Basis(axis, deg_to_rad(deg * sgn)) * g.basis
	sk.set_bone_global_pose(i, g)


var _flames := {}
var _flame_shapes := {}
var _flame_shape_mats := {}


func _flame_mat(core: bool) -> Material:
	if _flames.has(core):
		return _flames[core]
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.96, 0.72, 1.0) if core else Color(1.0, 0.58, 0.16, 0.95))
	g.set_color(1, Color(1.0, 0.18, 0.02, 0.0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.62)
	t.fill_to = Vector2(0.5, 0.05)
	t.width = 64
	t.height = 96
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.albedo_texture = t
	m.albedo_color = Color(1, 1, 1, 1)
	m.no_depth_test = false
	_flames[core] = m
	return m


func _add_flame(parent: Node3D, pos: Vector3, sz: float = 1.0) -> Node3D:
	var f := Node3D.new()
	f.position = pos
	parent.add_child(f)
	for i in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = _flame_shape(i == 2)
		mi.material_override = _flame_shape_material(i == 2)
		mi.scale = Vector3(sz, sz, sz)
		if i == 1:
			mi.position = Vector3(-0.055 * sz, 0.06 * sz, 0.025 * sz)
			mi.scale *= Vector3(0.62, 0.72, 0.62)
		elif i == 2:
			mi.position = Vector3(0.015 * sz, 0.02 * sz, -0.015 * sz)
			mi.scale *= Vector3(0.42, 0.72, 0.42)
		mi.rotation.y = float(i) * 2.1
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.add_child(mi)
	for core in [false, true]:
		var glow := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.34, 0.62) if not core else Vector2(0.18, 0.38)
		quad.center_offset = Vector3(0, quad.size.y * 0.38, 0)
		glow.mesh = quad
		glow.material_override = _flame_mat(core)
		glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.add_child(glow)
	wb.flames.append(f)
	return f


func _flame_shape(core: bool) -> ArrayMesh:
	if _flame_shapes.has(core):
		return _flame_shapes[core]
	var heights := [0.0, 0.18, 0.38, 0.62, 0.84, 1.0]
	var radii := [0.105, 0.15, 0.13, 0.095, 0.052, 0.003]
	var palette := [
		Color("#c2380c"), Color("#f34b0c"), Color("#ff7811"),
		Color("#ff9e1d"), Color("#ffc743"), Color("#ffe28a")
	]
	if core:
		palette = [
			Color("#ff8b1c"), Color("#ffc12f"), Color("#ffe04b"),
			Color("#fff06c"), Color("#fff5a2"), Color("#fffbd7")
		]
	var segments := 8
	var verts := []
	var colors := []
	for ring in heights.size():
		var y: float = heights[ring]
		for side in segments:
			var angle := float(side) / float(segments) * TAU
			var wobble := 0.88 + 0.12 * sin(angle * 3.0 + y * 8.0)
			var bend := sin(y * 4.2 + (0.8 if core else 0.0)) * 0.035 * y
			verts.append(Vector3(cos(angle) * radii[ring] * wobble + bend, y, sin(angle) * radii[ring] * wobble))
			colors.append(palette[ring])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in range(heights.size() - 1):
		for side in segments:
			var next_side := (side + 1) % segments
			var a := ring * segments + side
			var b := ring * segments + next_side
			var c := (ring + 1) * segments + next_side
			var d := (ring + 1) * segments + side
			st.set_color(colors[a])
			st.add_vertex(verts[a])
			st.set_color(colors[d])
			st.add_vertex(verts[d])
			st.set_color(colors[c])
			st.add_vertex(verts[c])
			st.set_color(colors[a])
			st.add_vertex(verts[a])
			st.set_color(colors[c])
			st.add_vertex(verts[c])
			st.set_color(colors[b])
			st.add_vertex(verts[b])
	st.generate_normals()
	var mesh := st.commit()
	_flame_shapes[core] = mesh
	return mesh


func _flame_shape_material(core: bool) -> StandardMaterial3D:
	if _flame_shape_mats.has(core):
		return _flame_shape_mats[core]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.emission_enabled = true
	m.emission = Color("#ff9a32") if core else Color("#ff5214")
	m.emission_energy_multiplier = 1.8 if core else 1.35
	m.roughness = 1.0
	_flame_shape_mats[core] = m
	return m


func _ring(parent: Node3D, radius: float, thickness: float, pos: Vector3, material: Material) -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - thickness
	mesh.outer_radius = radius
	mesh.rings = 12
	mesh.ring_segments = 6
	wb.part(parent, mesh, material, pos, Vector3.ZERO, Vector3.ONE, false)


func _wall_sconce(pos: Vector3, yaw: float, parent: Node3D = null) -> void:
	var h := Node3D.new()
	h.position = pos
	h.rotation.y = yaw
	if parent == null:
		root.add_child(h)
	else:
		parent.add_child(h)
	var iron: Material = wb.mat("#282725", "", 0.58)
	var bronze: Material = wb.mat("#60452f", "", 0.68)
	var wood: Material = wb.mat("#49301f", "", 0.92)
	var wrap: Material = wb.mat("#35221b", "", 0.95)
	wb.part(h, wb.box(0.25, 0.42, 0.075), iron, Vector3(0, 0.02, -0.045))
	var rivet := SphereMesh.new()
	rivet.radius = 0.025
	rivet.height = 0.05
	rivet.radial_segments = 8
	rivet.rings = 4
	for x in [-0.08, 0.08]:
		for y in [-0.13, 0.17]:
			wb.part(h, rivet, bronze, Vector3(x, y, 0.0), Vector3.ZERO, Vector3.ONE, false)
	wb.part(h, wb.cyl(0.045, 0.065, 0.32, 8), iron, Vector3(0, -0.045, 0.14), Vector3(PI / 2.0, 0, 0))
	wb.part(h, wb.box(0.06, 0.25, 0.06), iron, Vector3(0, -0.14, 0.28), Vector3(deg_to_rad(-22.0), 0, 0))
	wb.part(h, wb.cyl(0.045, 0.06, 0.38, 8), wood, Vector3(0, 0.16, 0.31))
	wb.part(h, wb.cyl(0.11, 0.14, 0.12, 9), iron, Vector3(0, 0.36, 0.31))
	wb.part(h, wb.cyl(0.12, 0.11, 0.23, 9), wrap, Vector3(0, 0.47, 0.31))
	for i in 3:
		_ring(h, 0.105 - i * 0.005, 0.02, Vector3(0, 0.39 + i * 0.065, 0.31), bronze if i == 0 else wrap)
	_add_flame(h, Vector3(0, 0.58, 0.31), 0.58)


func _brazier_stand(pos: Vector3) -> Node3D:
	var h := Node3D.new()
	h.position = pos
	root.add_child(h)
	if props._set_in(h, "brazier", 1.0):
		return h
	var iron: Material = wb.mat("#282725", "", 0.58)
	var stone: Material = wb.mat("#4b4137", "", 0.95)
	var bronze: Material = wb.mat("#63442d", "", 0.68)
	wb.part(h, wb.cyl(0.38, 0.46, 0.18, 12), stone, Vector3(0, 0.10, 0))
	_ring(h, 0.39, 0.035, Vector3(0, 0.19, 0), bronze)
	wb.part(h, wb.cyl(0.11, 0.19, 0.76, 9), stone, Vector3(0, 0.56, 0))
	_ring(h, 0.19, 0.025, Vector3(0, 0.28, 0), iron)
	_ring(h, 0.12, 0.025, Vector3(0, 0.91, 0), bronze)
	wb.part(h, wb.cyl(0.45, 0.25, 0.28, 10), iron, Vector3(0, 1.04, 0))
	_ring(h, 0.43, 0.035, Vector3(0, 1.18, 0), bronze)
	for i in 6:
		var angle := float(i) * TAU / 6.0
		var support: BoxMesh = wb.box(0.055, 0.38, 0.055)
		wb.part(h, support, iron, Vector3(cos(angle) * 0.34, 1.02, sin(angle) * 0.34), Vector3(0, -angle, deg_to_rad(12.0)))
	var ember: StandardMaterial3D = wb.mat("#3a170a", "#ff4a12", 0.72)
	wb.part(h, wb.cyl(0.34, 0.34, 0.035, 10), ember, Vector3(0, 1.16, 0), Vector3.ZERO, Vector3.ONE, false)
	return h


## One long bone, 1 m from knob to knob along z: a thin shaft with a double knob at each end.
func _bone_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.06
	shaft.bottom_radius = 0.07
	shaft.height = 0.8
	shaft.radial_segments = 7
	shaft.rings = 1
	st.append_from(shaft, 0, Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO))
	var knob := SphereMesh.new()
	knob.radius = 0.085
	knob.height = 0.15
	knob.radial_segments = 8
	knob.rings = 4
	for zz in [-0.42, 0.42]:
		for xx in [-0.055, 0.055]:
			st.append_from(knob, 0, Transform3D(Basis(), Vector3(xx, 0.0, zz)))
	st.generate_normals()
	return st.commit()


## Waystones and story pieces for crypt.gd; their models are made with their level.
func _marks_data() -> void:
	for w0 in wd.cr.get("waystones", []):
		var w: Dictionary = w0
		var at: Array = w["at"]
		var to: Array = w["to"]
		waystones.append({"id": str(w["id"]), "name": str(w["name"]), "level": int(w["level"]),
			"pos": wd.ct(float(at[0]), float(at[1])), "to": wd.ct(float(to[0]), float(to[1])), "node": null})
	for l0 in wd.cr.get("lore", []):
		var l: Dictionary = l0
		var at: Array = l["at"]
		lore.append({"id": str(l["id"]), "title": str(l["title"]), "text": str(l["text"]), "kind": str(l.get("kind", "tablet")),
			"wall_art": l.get("wall_art"), "level": int(l["level"]), "pos": wd.ct(float(at[0]), float(at[1])), "node": null})


func _brazier(p: Vector3) -> void:
	var h := _brazier_stand(p)
	var f := _add_flame(h, Vector3(0, 1.18, 0), 1.25)
	var l := OmniLight3D.new()
	l.light_color = Color("#ff8a3a")
	var ll: Dictionary = wd.cr.get("light_loop", {})
	l.omni_range = float(ll.get("brazier_range", 10.0))
	l.light_energy = float(ll.get("brazier_energy", 1.9))
	l.set_meta("base_energy", l.light_energy)
	l.omni_attenuation = 1.2
	l.position = Vector3(0, 1.9, 0)
	h.add_child(l)
	wb.crypt_lights.append(l)
	# Deep-crypt thread, Dec 20: a brazier is a beacon the player lights (crypt.gd keeps which are lit).
	if not ll.is_empty():
		var tx: float = p.x / C - wd.CT0
		var tz: float = p.z / C - wd.CZ0
		beacons.append({"id": brazier_id(tx, tz), "level": lv, "pos": p, "flame": f, "light": l, "ember": _embers(h), "lit": true})


## A brazier's id in the deep save, from where it stands in crypt tiles (its middle).
func brazier_id(tx: float, tz: float) -> String:
	return "b%d_%d" % [roundi(tx * 2.0), roundi(tz * 2.0)]


## Nick, Dec 24: braziers were hard to find. A cold one keeps a bed of embers that glows through the
## dark, with a dim light of its own (not in crypt_lights, so main.gd never gives it shadows). Shown
## while the brazier is cold; crypt.gd swaps it for the flame when it is lit.
func _embers(h: Node3D) -> Node3D:
	var e := Node3D.new()
	e.name = "embers"
	e.visible = false
	h.add_child(e)
	var coal: StandardMaterial3D = wb.mat("#2a0f06", "#ff5a1a", 0.8)
	coal.emission_energy_multiplier = 2.4
	wb.part(e, wb.cyl(0.3, 0.3, 0.04, 12), coal, Vector3(0, 1.12, 0), Vector3.ZERO, Vector3.ONE, false)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(h.position.x * 7.0 + h.position.z * 13.0)
	for i in 7:
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.0, 0.22)
		var sz := rng.randf_range(0.06, 0.1)
		wb.part(e, wb.box(sz, sz * 0.7, sz), coal, Vector3(cos(a) * d, 1.15, sin(a) * d), Vector3(rng.randf(), rng.randf() * TAU, rng.randf()), Vector3.ONE, false)
	var l := OmniLight3D.new()
	l.light_color = Color("#ff4e1a")
	l.omni_range = 7.0
	l.light_energy = 1.8
	l.omni_attenuation = 1.6
	l.position = Vector3(0, 1.5, 0)
	e.add_child(l)
	# a soft red haze over the bowl that the crypt's black fog doesn't swallow, so it shows across a room
	var haze := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	haze.mesh = quad
	haze.material_override = _haze_mat()
	haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	haze.position = Vector3(0, 1.35, 0)
	e.add_child(haze)
	return e


var _haze: StandardMaterial3D


## The glow over a cold brazier's embers, one material for all of them.
func _haze_mat() -> StandardMaterial3D:
	if _haze == null:
		var g := Gradient.new()
		g.set_color(0, Color(1.0, 0.42, 0.12, 0.5))
		g.add_point(0.3, Color(1.0, 0.32, 0.08, 0.2))
		g.add_point(0.6, Color(1.0, 0.26, 0.05, 0.05))
		g.set_color(g.get_point_count() - 1, Color(1.0, 0.18, 0.02, 0.0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)   # out to the edge of the picture, so the glow has no straight sides
		t.fill_to = Vector2(0.5, 0.0)
		t.width = 64
		t.height = 96
		_haze = StandardMaterial3D.new()
		_haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_haze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_haze.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_haze.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		_haze.disable_fog = true
		_haze.albedo_texture = t
	return _haze


## A fire bowl hung on chains from the roof. Boss rooms (and Barrow Steps) are lit by these, never by
## braziers, so nothing there looks like a brazier to light. They are always lit, except while a boss
## puts the room's lights out (boss_fights.gd _lights).
func _hanging_lamp(p: Vector3) -> void:
	var h := Node3D.new()
	h.position = p
	root.add_child(h)
	var iron: Material = wb.mat("#262422", "", 0.55)
	var bronze: Material = wb.mat("#5e4029", "", 0.65)
	var bowl_y := 3.1
	wb.part(h, wb.cyl(0.5, 0.22, 0.34, 12), iron, Vector3(0, bowl_y, 0))
	_ring(h, 0.5, 0.035, Vector3(0, bowl_y + 0.17, 0), bronze)
	wb.part(h, wb.cyl(0.14, 0.05, 0.16, 8), iron, Vector3(0, bowl_y - 0.24, 0))
	var ember: StandardMaterial3D = wb.mat("#3a170a", "#ff4a12", 0.72)
	wb.part(h, wb.cyl(0.44, 0.44, 0.035, 12), ember, Vector3(0, bowl_y + 0.15, 0), Vector3.ZERO, Vector3.ONE, false)
	# three chains up to a ring, and one from the ring to the roof
	var top := ch - 0.1
	var ring_y := bowl_y + 1.3
	var links: Array = []
	for i in 3:
		var a := float(i) * TAU / 3.0
		links += _chain(p + Vector3(cos(a) * 0.46, bowl_y + 0.17, sin(a) * 0.46), p + Vector3(0, ring_y, 0))
	links += _chain(p + Vector3(0, ring_y, 0), p + Vector3(0, top, 0))
	wb._mm_one(wb.box(0.025, 0.13, 0.05), iron, links, false)
	_ring(h, 0.09, 0.025, Vector3(0, ring_y, 0), iron)
	var f := _add_flame(h, Vector3(0, bowl_y + 0.17, 0), 1.1)
	var l := OmniLight3D.new()
	l.light_color = Color("#ff9040")
	var ll: Dictionary = wd.cr.get("light_loop", {})
	l.omni_range = float(ll.get("brazier_range", 10.0))
	l.light_energy = float(ll.get("brazier_energy", 1.9))
	l.set_meta("base_energy", l.light_energy)
	l.omni_attenuation = 1.2
	l.position = Vector3(0, bowl_y - 0.6, 0)
	h.add_child(l)
	wb.crypt_lights.append(l)
	lamps.append({"level": lv, "pos": p, "flame": f, "light": l})


## The links of a chain from a to b, as transforms for a MultiMesh.
func _chain(a: Vector3, b: Vector3) -> Array:
	var d := b - a
	var n := maxi(2, int(d.length() / 0.12))
	var up := d.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var out: Array = []
	for i in n:
		var basis := Basis(side, up, side.cross(up))
		if i % 2 == 1:
			basis = basis * Basis(Vector3.UP, PI / 2.0)
		out.append(Transform3D(basis, a + d * ((float(i) + 0.5) / float(n))))
	return out


# ---------------- blood ----------------
## An irregular splat as an alpha texture: a noisy blob, or a long smear for "drag".
func _splat_tex(seed_n: int, stretch: bool) -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = seed_n
	n.frequency = 0.06
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			var dx := (x - 64.0) / 64.0
			var dy := (y - 64.0) / 64.0
			if stretch:
				dx *= 2.4
			var r := sqrt(dx * dx + dy * dy)
			var v := 1.0 - r + n.get_noise_2d(x, y) * 0.55
			# A few droplets round the edge.
			v = maxf(v, (n.get_noise_2d(x * 3.1, y * 3.1) - 0.55) * 4.0 * (1.0 - r * 0.6))
			# fade out before the edge of the picture, or the splat is cut off in a straight line
			var rim := maxf(absf(x - 63.5), absf(y - 63.5)) / 64.0
			var a := smoothstep(0.08, 0.2, v) * (1.0 - smoothstep(0.72, 0.95, rim))
			var dark := clampf(0.6 + v * 0.5, 0.0, 1.0)
			img.set_pixel(x, y, Color(dark, dark, dark, a))
	return ImageTexture.create_from_image(img)


func _gore() -> void:
	var gore: Array = wd.cr.get("gore", [])
	if gore.is_empty():
		return
	var mats := {}
	for kind in ["pool", "smear", "drag"]:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.3, 0.015, 0.01) if kind != "drag" else Color(0.22, 0.02, 0.01)
		m.albedo_texture = _splat_tex(17 + kind.length(), kind == "drag")
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		# Wet but not mirror-like: high specular picked up the sky's blue and read as pale water.
		m.roughness = 0.35 if kind == "pool" else 0.6
		m.metallic_specular = 0.3
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mats[kind] = m
	var groups := {"pool": [], "smear": [], "drag": []}
	for gg in gore:
		var g: Dictionary = gg
		var at: Array = g["at"]
		if not _in(float(at[0])):
			continue
		var p: Vector3 = wd.ct(float(at[0]), float(at[1]))
		var s := float(g.get("size", 1.0)) * C * 0.6
		var kind := str(g.get("kind", "pool"))
		var b := Basis(Vector3.UP, deg_to_rad(float(g.get("rot", 0.0)))).scaled(Vector3(s, 1.0, s))
		groups.get(kind, groups["pool"]).append(Transform3D(b, Vector3(p.x, p.y + 0.012 + groups[kind].size() * 0.0004, p.z)))
	var pm := PlaneMesh.new()
	pm.size = Vector2(1, 1)
	for kind in groups:
		wb._mm(pm, mats[kind], groups[kind], false)


# ---------------- stairs between the levels ----------------
## Every stair's trigger point and where it leads, for crypt.gd. "holder", "tag", "seal" and "open" (what shows only once the seal is gone) are
## filled in when the stair's level is built.
func _stairs_data() -> void:
	for ss in wd.cr.get("stairs", []):
		var s: Dictionary = ss
		var at: Array = s["at"]
		var wl: Array = s["wall"]
		var w := Vector3(float(wl[0]), 0, float(wl[1]))
		var c: Vector3 = wd.ct(float(at[0]), float(at[1]))
		var to: Array = s["to"]
		stairs.append({"id": str(s.get("id", "")), "dir": str(s.get("dir", "down")),
			"pos": c + w * 0.45, "to": wd.ct(float(to[0]), float(to[1])),
			"face": deg_to_rad(float(s.get("to_face_deg", 0.0))), "label": str(s.get("label", "")), "tag": null,
			"level": int(s.get("level", 0)), "sealed_by": str(s.get("sealed_by", "")),
			"sealed_text": str(s.get("sealed_text", "")), "seal": null, "open": null, "holder": null})


func _stair_entry(id: String) -> Dictionary:
	for s in stairs:
		if s["id"] == id:
			return s
	return {}


## Where the rock is left open for the stairs of the tiles x_from to x_to: [the doorway on the wall's face, into the rock].
func _doors(x_from: int, x_to: int) -> Array:
	var out: Array = []
	var e: Dictionary = wd.cr.get("entrance", {})
	var at_wall: Array = [[e["exit_tile"], e.get("exit_wall", [0, 1])]] if e.has("exit_tile") else []
	for s in wd.cr.get("stairs", []):
		at_wall.append([s["at"], s["wall"]])
	for q in at_wall:
		if float(q[0][0]) >= x_from and float(q[0][0]) < x_to:
			var into := Vector2(float(q[1][0]), float(q[1][1]))
			var c: Vector3 = wd.ct(float(q[0][0]), float(q[0][1]))
			out.append([Vector2(c.x, c.z) + into * C * 0.5, into])
	return out


const DOOR_CLEAR := 3.6      # metres round a doorway where nothing hangs on the wall or from the roof


## Whether p (world x, z) is so near a stair or the way out that something hung there would dangle in front of it.
func by_door(p: Vector2) -> bool:
	return _doors(lx0, lx1).any(func(d): return (d[0] as Vector2).distance_to(p) < DOOR_CLEAR)


## The torch on a stair going down, from the doorway (build_doors.py TORCH).
const DOOR_TORCH := Vector3(0.98, 1.15, -1.9)
const FIRELIGHT := Color("#ff9a50")
const SKYLIGHT := Color("#b9cdf2")
## What bars a stair until its boss falls, by the part of the crypt; anywhere else it is walled up.
const BARRED := {"gaol": "door_gate_down", "court": "door_gate_down", "deep": "door_seal_rocks"}


func _stairs() -> void:
	for ss in wd.cr.get("stairs", []):
		var s: Dictionary = ss
		if not _in(float(s["at"][0])):
			continue
		var down := str(s.get("dir", "down")) == "down"
		var holder := _doorway(s["at"], s["wall"], down)
		var e: Dictionary = _stair_entry(str(s.get("id", "")))
		e["holder"] = holder
		e["tag"] = _door_tag(holder, str(s.get("label", "")), 40, 10, Color("#e8dcc0"))
		(e["tag"] as Label3D).visible = false
		var way: Node3D = holder.get_node("way")
		if down:
			_add_flame(way, DOOR_TORCH, 0.5)
			_door_light(way, FIRELIGHT, DOOR_TORCH + Vector3(-0.35, 0.3, 0.2), 6.5, 2.6)
		else:
			_door_light(way, SKYLIGHT, Vector3(0, 3.6, -2.9), 6.5, 3.0)
		# enough to find the arch by, in the colour of what lies beyond
		_door_light(holder, FIRELIGHT if down else SKYLIGHT, Vector3(0, 2.6, 1.9), 5.5, 0.8)
		if str(s.get("sealed_by", "")) != "":
			e["seal"] = _door_seal(holder)
			if not BARRED.has(theme):
				e["open"] = way                 # nothing shows behind the stones, so its torch can rest
			elif BARRED[theme] == "door_gate_down":
				e["open"] = _door_part(holder, "door_gate_up", true)


## An arch in the wall named by wall_dir (toward the rock) beside a tile, and the stair behind it. The stair is in a
## child called "way". Local space: -z goes into the wall, +z into the room.
func _doorway(at: Array, wall_dir: Array, down: bool) -> Node3D:
	var w := Vector3(float(wall_dir[0]), 0, float(wall_dir[1]))
	var holder := Node3D.new()
	holder.position = wd.ct(float(at[0]), float(at[1])) + w * (C * 0.5)
	holder.rotation.y = atan2(-w.x, -w.z)
	root.add_child(holder)
	_door_part(holder, "door_arch", true)
	var way := Node3D.new()
	way.name = "way"
	holder.add_child(way)
	_door_part(way, "door_stair_down" if down else "door_stair_up", false)
	return holder


func _door_part(parent: Node3D, model: String, shadow: bool) -> MeshInstance3D:
	return wb.part(parent, decor.mesh(model, theme), null, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, shadow)


func _door_light(parent: Node3D, col: Color, pos: Vector3, reach: float, energy: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.omni_range = reach
	l.light_energy = energy
	l.set_meta("base_energy", energy)
	l.position = pos
	parent.add_child(l)
	if col == SKYLIGHT:
		return                # daylight doesn't flicker
	wb.crypt_lights.append(l)


func _door_seal(holder: Node3D) -> Node3D:
	var seal := Node3D.new()
	seal.name = "seal"
	holder.add_child(seal)
	_door_part(seal, BARRED.get(theme, "door_seal"), true)
	if not BARRED.has(theme):
		props._part(seal, decor.mesh("door_runes", theme), "rune" if theme == "vault" else "rune_blue", Vector3.ZERO, Vector3.ZERO, false)
	if theme == "barrow":
		_door_part(seal, "door_seal_bones", true)
	return seal


func _door_tag(holder: Node3D, text: String, size: int, outline: int, col: Color) -> Label3D:
	var tag := Label3D.new()
	tag.text = text
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = size
	tag.pixel_size = 0.006
	tag.outline_size = outline
	tag.modulate = col
	tag.no_depth_test = true
	tag.position = Vector3(0, 4.9, 0.8)
	holder.add_child(tag)
	return tag


# ---------------- the way out ----------------
## The arch at the entrance's exit_tile, its portcullis drawn up and daylight on the stair behind it.
## main._crypt_doors sends the player outside when they walk into it.
func _exit_gate() -> void:
	var e: Dictionary = wd.cr.get("entrance", {})
	if not e.has("exit_tile"):
		return
	var holder := _doorway(e["exit_tile"], e.get("exit_wall", [0, 1]), false)
	_door_part(holder, "door_gate_up", true)
	_door_light(holder, SKYLIGHT, Vector3(0, 3.6, -2.7), 7.5, 7.0)
	for sx in [-1.0, 1.0]:
		_wall_sconce(Vector3(sx * 1.8, 1.3, 0.6), 0.0, holder)
		_door_light(holder, Color("#ffad62"), Vector3(sx * 1.8, 2.1, 1.25), 4.5, 0.85)
	var tag := _door_tag(holder, str(e.get("exit_label", "The way out")).replace("Standing Stones", "Forgotten Sanctuary"),
		48, 16, Color("#fff1c8"))
	tag.visibility_range_end = 24.0


# ---------------- spike traps ----------------
func _traps() -> void:
	var grate: Material = wb.mat("#1e1b18", "", 0.5)
	for tt in wd.cr.get("traps", []):
		var t: Dictionary = tt
		var at: Array = t["at"]
		if not _in(float(at[0])):
			continue
		var p: Vector3 = wd.ct(float(at[0]), float(at[1]))
		if str(t.get("kind", "spikes")) == "fire":
			# A vent in the vault floor that breathes fire now and then.
			var jet: Node3D = props.fire_vent(p)
			traps.append({"node": jet, "pos": p, "tile": Vector2i(int(at[0]), int(at[1])), "kind": "fire",
				"damage": float(t.get("damage", 0.14)), "period": float(t.get("period", 4.0)),
				"phase": fposmod(float(at[0]) * 0.37 + float(at[1]) * 0.61, 1.0)})
			continue
		# A dark iron plate with holes shows where the trap is, for those who look.
		wb.part(root, wb.box(1.7, 0.04, 1.7), grate, p + Vector3(0, 0.01, 0), Vector3.ZERO, Vector3.ONE, false)
		var spikes := Node3D.new()
		spikes.position = p + Vector3(0, -0.9, 0)
		root.add_child(spikes)
		if not props._set_in(spikes, "trap_spikes", 1.0):
			var iron: Material = wb.mat("#4a4540", "", 0.35)
			for i in 4:
				for j in 4:
					wb.part(spikes, wb.cyl(0.0, 0.07, 0.7, 6), iron, Vector3(-0.6 + i * 0.4, 0.35, -0.6 + j * 0.4), Vector3.ZERO, Vector3.ONE, false)
		traps.append({"node": spikes, "pos": p, "tile": Vector2i(int(at[0]), int(at[1])), "kind": "spikes",
			"damage": float(t.get("damage", 0.12)), "period": float(t.get("period", 3.0)),
			"phase": fposmod(float(at[0]) * 0.37 + float(at[1]) * 0.61, 1.0)})


# ---------------- chests ----------------
## Every chest is listed from the start (crypt.gd keeps one state per chest); "node" comes with its level.
func _chests_data() -> void:
	for cc in wd.cr.get("chests", []):
		var c: Dictionary = cc if cc is Dictionary else {"at": cc, "table": "chest_1"}
		var at: Array = c["at"]
		var p: Vector3 = wd.ct(float(at[0]), float(at[1]))
		chests.append({"node": null, "pos": p, "table": str(c.get("table", "chest_1")), "big": bool(c.get("big", false)),
			"rot": deg_to_rad(float(c.get("rot", 0.0))), "level": wd.crypt_level(float(at[0])), "secret": str(c.get("secret", ""))})


func _chests() -> void:
	var i := -1
	for cc in wd.cr.get("chests", []):
		i += 1
		var c: Dictionary = cc if cc is Dictionary else {"at": cc, "table": "chest_1"}
		var at: Array = c["at"]
		if not _in(float(at[0])):
			continue
		var p: Vector3 = wd.ct(float(at[0]), float(at[1]))
		var big := bool(c.get("big", false))
		var ry := deg_to_rad(float(c.get("rot", 0.0)))
		var n: Node3D = _crypt_chest(p, ry, big, _chest_kind(str(c.get("secret", ""))))
		chests[i]["node"] = n


# Painted chests from assets/crypt/decor/chests.glb (art-src/crypt-decor/build_chests.py): one for each part
# of the crypt, a gilded one in a hidden room's treasure and a black one bound in bone for a cursed room.
const CHEST_H := 0.42        # the box's height to the lid, and its depth, at scale 1 (build_chests.py)
const CHEST_D := 0.72
const LID_OPEN := -1.85      # how far a lid swings back (radians), past upright


## Which chest stands here: "treasure" or "cursed" in a hidden room, otherwise this part of the crypt's own.
func _chest_kind(secret: String) -> String:
	if secret != "":
		for s in wd.secrets:
			if str(s["id"]) == secret:
				return "cursed" if str(s["kind"]) == "cursed" else "treasure"
	return theme


func _crypt_chest(pos: Vector3, ry: float, big: bool, kind := "") -> Node3D:
	var body: Mesh = decor.mesh("chest_" + kind, theme) if kind != "" else null
	var top: Mesh = decor.mesh("chest_" + kind + "_lid", theme) if kind != "" else null
	if body == null or top == null:
		return _box_chest(pos, ry, big)
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = ry
	root.add_child(holder)
	var sc := 1.15 if big else 1.0
	var box := MeshInstance3D.new()
	box.mesh = body
	box.scale = Vector3.ONE * sc
	holder.add_child(box)
	var coins := MeshInstance3D.new()      # seen from when the lid opens until the chest is emptied (crypt.gd _open_lid)
	coins.visible = false
	coins.mesh = decor.mesh("chest_coins", theme)
	coins.scale = box.scale
	coins.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(coins)
	holder.set_meta("coins", coins)
	# the lid turns about its hinge along the back of the box; crypt.gd's _open_lid swings it up
	var lid := Node3D.new()
	lid.position = Vector3(0, CHEST_H * sc, -CHEST_D * 0.5 * sc)
	holder.add_child(lid)
	var lm := MeshInstance3D.new()
	lm.mesh = top
	lm.scale = Vector3.ONE * sc
	lid.add_child(lm)
	holder.set_meta("lid", lid)
	return holder


# The old code-built chest, for when chests.glb is missing.
func _box_chest(pos: Vector3, ry: float, big: bool) -> Node3D:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = ry
	root.add_child(holder)

	var w := 1.34 if big else 1.12
	var d := 0.86 if big else 0.72
	var h := 0.68 if big else 0.58
	var wood: Material = wb.mat("#50351f", "", 0.72)
	var wood_dark: Material = wb.mat("#2d1d14", "", 0.78)
	var iron: Material = wb.mat("#5a5a58", "", 0.38)

	wb.part(holder, wb.box(w, h * 0.58, d), wood, Vector3(0, h * 0.29, 0))
	wb.part(holder, wb.box(w + 0.08, 0.10, d + 0.08), wood_dark, Vector3(0, h * 0.48, 0))
	for side in [-1.0, 1.0]:
		wb.part(holder, wb.box(0.09, h * 0.58, d + 0.04), iron, Vector3(side * w * 0.42, h * 0.29, 0))
	wb.part(holder, wb.box(w * 0.16, h * 0.12, d + 0.09), iron, Vector3(0, h * 0.30, 0))

	var lid := Node3D.new()
	lid.position = Vector3(0, h * 0.58, -d * 0.46)
	holder.add_child(lid)
	wb.part(lid, wb.box(w + 0.12, 0.18, d + 0.10), wood, Vector3(0, 0.09, d * 0.46))
	wb.part(lid, wb.box(w * 0.18, 0.20, d + 0.14), iron, Vector3(0, 0.10, d * 0.46))
	holder.set_meta("lid", lid)
	return holder


func crypt_barrel(pos: Vector3, ry: float, sc: float = 1.0) -> Node3D:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = ry
	holder.scale = Vector3.ONE * sc
	root.add_child(holder)
	var wood: Material = wb.mat("#4c351f", "", 0.78)
	var band: Material = wb.mat("#4a4945", "", 0.45)
	wb.part(holder, wb.cyl(0.34, 0.42, 0.78, 14), wood, Vector3(0, 0.39, 0))
	for yy in [0.12, 0.39, 0.66]:
		wb.part(holder, wb.cyl(0.43 if yy == 0.39 else 0.39, 0.43 if yy == 0.39 else 0.39, 0.055, 14), band, Vector3(0, yy, 0))
	wb.part(holder, wb.cyl(0.36, 0.36, 0.035, 14), wood, Vector3(0, 0.79, 0))
	for k in 8:
		var a := TAU * float(k) / 8.0
		wb.part(holder, wb.box(0.055, 0.68, 0.055), wood, Vector3(cos(a) * 0.365, 0.39, sin(a) * 0.365))
	return holder


# ---------------- wall chains, urns and wall lights ----------------
## Chains on some of the barrow's and the gaol's walls, by a fixed seed so they stay put.
## Whether tile x, y is so near a writing cut into the wall, or a lectern against it, that irons
## hung there would cross it.
func by_writing(x: int, y: int) -> bool:
	for l in wd.cr.get("lore", []):
		if (l.has("wall_art") or str(l.get("kind")) == "journal") and Vector2(x - float(l["at"][0]), y - float(l["at"][1])).length() < 2.2:
			return true
	return false


func _wall_chains() -> void:
	if theme in ["deep", "vault", "court"]:
		return
	var wcc: Dictionary = wb.assets.cfg.get("dungeon", {}).get("wall_chains", {})
	var rng := RandomNumberGenerator.new()
	rng.seed = 4177 + lv * 31
	for y in wd.CH:
		for x in range(lx0, lx1):
			if not wd.crypt_floor(x, y) or wd.cmap[y * wd.CW + x] == wd.RO:
				continue
			var wx := int(not wd.crypt_floor(x + 1, y)) - int(not wd.crypt_floor(x - 1, y))
			var wz := int(not wd.crypt_floor(x, y + 1)) - int(not wd.crypt_floor(x, y - 1))
			if (wx != 0) == (wz != 0) or rng.randf() >= float(wcc.get("chance", 0.0)):
				continue
			var n := Vector3(-wx, 0, -wz)
			var wp: Vector3 = wd.ct(x, y) - n * (C * 0.5 - 0.12)
			wp.y = y0 + float(wcc.get("height", 1.6))
			var irons := "wall_irons_a" if rng.randf() < 0.55 else "wall_irons_b"
			if by_door(Vector2(wp.x, wp.z)) or by_writing(x, y):
				continue
			var mi: Node3D = decor.place(irons, wp, atan2(n.x, n.z))
			if mi != null:
				mi.position = _on_wall(wp, n, 1.95 if theme == "gaol" else 2.1)
				continue
			mi = wb._prop("wall_chain", 0.9, wp, atan2(n.x, n.z))
			if mi != null:
				mi.position.y = wp.y


## The point on the cave's rock behind p, h metres up. n points out of the wall into the room.
func _on_wall(p: Vector3, n: Vector3, h: float) -> Vector3:
	var q := Vector2(p.x, p.z)
	var into := Vector2(n.x, n.z)
	if cave != null:
		q = cave.wall_at(q, into, h)
	return Vector3(q.x, y0 + h, q.y)


func _dressing() -> void:
	if wb.assets == null:
		return
	_wall_chains()
	for dd in wd.cr.get("decor", []):
		var d: Dictionary = dd
		var at: Array = d["at"]
		if not _in(float(at[0])):
			continue
		var p: Vector3 = wd.ct(float(at[0]), float(at[1]))
		p.y = y0 + float(d.get("y", 0.0))
		if d.has("y") and by_door(Vector2(p.x, p.z)):
			continue
		var urn: String = {"vase": "urn_a", "pot": "urn_b", "vase_small": "urn_c"}.get(str(d["kind"]), "")
		if str(d["kind"]) == "wall_chain":
			var a := deg_to_rad(float(d.get("rot", 0.0)))
			var irons: Node3D = decor.place("wall_irons_a" if (int(at[0]) + int(at[1])) % 2 == 0 else "wall_irons_b", p, a)
			if irons != null:
				irons.position = _on_wall(p, Vector3(sin(a), 0, cos(a)), 2.0)
				continue
		var n: Node3D = decor.place(urn, p, deg_to_rad(float(d.get("rot", 0.0))), 1.15) if urn != "" else null
		if n == null:
			n = wb._decor(str(d["kind"]), p, deg_to_rad(float(d.get("rot", 0.0))), float(d.get("scale", 1.0)), not d.has("y"))
		if n != null and bool(d.get("breakable", false)):
			urns.append({"node": n, "pos": p})
	_wall_lights()


## Wall torches and lanterns in the middle of each wall of a lit room. Unlit rooms stay dark.
func _wall_lights() -> void:
	# In the caverns the walls aren't flat for a sconce; the light comes from braziers you light.
	if bool(wd.cr.get("caverns", true)):
		return
	var wl: Dictionary = wd.cr.get("wall_lights", {})
	if wl.is_empty():
		return
	var kinds: Array = wl.get("kinds", ["wall_torch"])
	var h := float(wl.get("height", 2.2))
	var every := bool(wl.get("every_room", true))
	var n := 0
	for rr in wd.cr.get("rooms", []):
		var r: Dictionary = rr
		if int(r.get("level", 0)) != lv:
			continue
		if theme == "deep" or theme == "vault" or str(r.get("kind", "")) in ["cell", "block"]:
			continue
		if not every and not bool(r.get("lit", false)):
			continue
		var rx := int(r["x"])
		var ry0 := int(r["y"])
		var rw := int(r["w"])
		var rh := int(r["h"])
		var sides := [
			[Vector2i(rx + rw / 2, ry0), Vector2i(0, -1), 0.0],
			[Vector2i(rx + rw / 2, ry0 + rh - 1), Vector2i(0, 1), PI],
			[Vector2i(rx, ry0 + rh / 2), Vector2i(-1, 0), PI / 2.0],
			[Vector2i(rx + rw - 1, ry0 + rh / 2), Vector2i(1, 0), -PI / 2.0]]
		# Small lit rooms get two lights, big ones four.
		var max_n := 2 if rw * rh < 60 else 4
		var placed := 0
		for sd in sides:
			if placed >= max_n:
				break
			var t: Vector2i = sd[0]
			var st: Vector2i = sd[1]
			var ok := false
			var along := Vector2i(st.y, st.x)
			for off in [0, 2, -2, 3, -3]:
				var tt: Vector2i = t + along * int(off)
				var w: Vector2i = tt + st
				if wd.crypt_floor(tt.x, tt.y) and not wd.crypt_floor(w.x, w.y) \
						and not wd.crypt_floor(w.x + along.x, w.y + along.y) and not wd.crypt_floor(w.x - along.x, w.y - along.y):
					t = tt
					ok = true
					break
			if not ok:
				continue
			var c: Vector3 = wd.ct(float(t.x), float(t.y))
			var wallp := c + Vector3(st.x, 0, st.y) * (C * 0.5 - 0.02)
			wallp.y = y0 + h
			var face := Vector3(-st.x, 0, -st.y)
			var kind := str(kinds[n % kinds.size()])
			n += 1
			if kind == "wall_torch":
				_wall_sconce(wallp, atan2(face.x, face.z))
			elif wb._decor(kind, wallp, float(sd[2]), 1.0, false) == null:
				continue
			placed += 1
			var off2: Array = wl.get("light_at", {}).get(kind, [0.3, 0.42])
			var fp := wallp + face * float(off2[0]) + Vector3(0, float(off2[1]), 0)
			var l := OmniLight3D.new()
			l.light_color = Color(str(wl.get("color", "#ffa050")))
			l.omni_range = float(wl.get("range", 7.0))
			l.light_energy = float(wl.get("energy", 1.3))
			l.omni_attenuation = 1.3
			l.position = fp + face * 0.3
			root.add_child(l)
			wb.crypt_lights.append(l)
