## What lies about on the crypt's floors. The models are assets/crypt/decor/crypt_decor.glb (made by
## art-src/crypt-decor/build_decor.py); this file loads them, paints them for each part of the crypt and
## scatters them: things that belong against a wall, flat litter underfoot, things that hang from the
## roof. Where they go comes from the cave's own shape, so nothing floats off a wall or blocks a path.
## Everything is instanced and fades out of the draw list with distance, for old graphics cards.
extends RefCounted

const FILE := "res://assets/crypt/decor/crypt_decor.glb"
const SOURROOT := "res://assets/crypt/decor/sourroot.glb"      # the goblins' camp on floor 7 (art-src/sourroot/build_sourroot.py)
const COURT := "res://assets/crypt/decor/court_decor.glb"      # the Buried Court's candles and wax (art-src/court/build_wax.py)
const CHESTS := "res://assets/crypt/decor/chests.glb"          # the treasure chests (art-src/crypt-decor/build_chests.py)
const STORES := "res://assets/crypt/decor/stores.glb"          # barrels and crates (art-src/stores/build_stores.py), in place of the ones in FILE
const MASONRY := "res://assets/crypt/decor/crypt_masonry.glb"   # pillars, banners, rugs (art-src/crypt-decor/build_masonry.py)
const DOORS := "res://assets/crypt/decor/crypt_doors.glb"       # the stairs' doorways (art-src/crypt-decor/build_doors.py)
const ThroneRoom := preload("res://scripts/throne_room.gd")
const BossDoors := preload("res://scripts/boss_doors.gd")
const WAX_SHADER := preload("res://assets/shaders/crypt_wax.gdshader")
const PROPS_SHADER := preload("res://assets/shaders/crypt_props.gdshader")
const SURFACES := "res://assets/crypt/decor/crypt_decor_paint.png"   # painted wood, iron, bone... (paint_decor.py)
const CHUNK := 16.0

# Paint over the models for each part of the crypt: its stone, and what its air does to wood, iron and bone.
const PAINT := {
	"barrow": {"tint": Color(0.96, 0.94, 1.0), "other": Color(0.96, 0.92, 0.90)},
	"gaol": {"tint": Color(0.76, 0.88, 0.90), "other": Color(0.84, 0.90, 0.84)},
	"deep": {"tint": Color(0.78, 0.82, 0.95), "other": Color(0.90, 0.90, 0.90)},
	"vault": {"tint": Color(0.62, 0.52, 0.60), "other": Color(0.84, 0.74, 0.72)},
	"court": {"tint": Color(1.0, 0.96, 0.86), "other": Color(0.94, 0.88, 0.86)},
}

# Pillars and arches stand among walls that crypt_wall.gdshader darkens with grime and damp, so their stone is painted
# darker than the loose things about them, or they shine out. Tuned by eye, side by side, against WALLS in crypt_builder.gd.
const STONEWORK := {
	"barrow": Color(0.67, 0.64, 0.74),
	"gaol": Color(0.52, 0.62, 0.63),
	"deep": Color(0.50, 0.53, 0.64),
	"vault": Color(0.54, 0.41, 0.46),
	"court": Color(0.64, 0.58, 0.48),
}

# [model, how often, how far its middle stands off the rock (m), smallest and largest scale]
const WALL := {
	"barrow": [["rubble_a", 5, 0.9, 0.7, 1.1], ["rubble_b", 4, 0.9, 0.7, 1.0], ["rubble_c", 3, 0.8, 0.7, 1.1],
		["bones_a", 4, 0.9, 0.9, 1.1], ["bones_b", 3, 0.9, 0.9, 1.1], ["bone_heap", 3, 1.1, 0.8, 1.1], ["remains", 2, 1.2, 0.95, 1.05],
		["urn_a", 3, 0.75, 0.9, 1.2], ["urn_b", 3, 0.75, 0.9, 1.2], ["urn_c", 3, 0.7, 0.9, 1.2], ["urn_broken", 3, 0.9, 0.9, 1.1],
		["candles_a", 3, 0.8, 1.0, 1.3], ["candles_b", 3, 0.85, 1.0, 1.3], ["grave_goods", 2, 0.75, 1.1, 1.3],
		["candelabra", 1, 0.8, 1.0, 1.1],
		["coffin_wood", 2, 1.3, 1.0, 1.05], ["coffin_open", 2, 1.4, 1.0, 1.05], ["chair_broken", 1, 1.0, 0.95, 1.05]],
	"gaol": [["rubble_a", 3, 0.85, 0.6, 0.9], ["rubble_b", 2, 0.85, 0.6, 0.9], ["straw_b", 5, 0.95, 0.9, 1.3], ["bucket", 3, 0.6, 1.0, 1.2],
		["ball_chain", 3, 0.7, 0.9, 1.1], ["cot", 2, 0.85, 1.0, 1.05], ["barrel", 3, 0.7, 0.9, 1.0], ["barrel_broken", 2, 0.95, 0.9, 1.0],
		["crate", 2, 0.7, 0.9, 1.1], ["crates", 1, 0.95, 0.9, 1.0], ["sacks", 2, 0.75, 0.9, 1.1], ["bones_a", 3, 0.8, 0.8, 1.0],
		["remains", 3, 1.1, 0.95, 1.05], ["moss", 6, 0.5, 0.8, 1.4], ["candles_a", 2, 0.7, 1.0, 1.2],
		["chair", 2, 0.65, 0.95, 1.05], ["chair_broken", 2, 0.95, 0.95, 1.05], ["stool", 2, 0.6, 1.0, 1.1], ["bench", 2, 0.6, 1.0, 1.05]],
	"deep": [["flowstone_a", 4, 0.9, 0.8, 1.3], ["flowstone_b", 5, 0.9, 0.7, 1.2], ["flowstone_c", 2, 1.0, 0.9, 1.3],
		["boulder_a", 4, 0.9, 0.7, 1.2], ["boulder_b", 4, 1.0, 0.7, 1.2], ["boulder_c", 4, 0.85, 0.7, 1.2], ["rubble_a", 4, 0.9, 0.8, 1.2],
		["shrooms_a", 4, 0.8, 0.8, 1.5], ["shrooms_b", 5, 0.8, 0.8, 1.4], ["crystals", 2, 0.8, 0.8, 1.4], ["moss", 3, 0.6, 0.9, 1.5],
		["bones_b", 2, 0.9, 0.9, 1.1]],
	"vault": [["basalt_a", 5, 0.85, 0.8, 1.3], ["basalt_b", 6, 0.85, 0.8, 1.3], ["basalt_c", 2, 1.0, 0.9, 1.2],
		["obsidian_a", 4, 0.8, 0.9, 1.4], ["obsidian_b", 4, 0.8, 0.9, 1.4], ["vault_rubble", 6, 0.9, 0.7, 1.2], ["ember_rocks", 5, 0.95, 0.8, 1.2],
		["remains", 1, 1.1, 0.95, 1.05]],
	"court": [["candle_cluster_a", 6, 0.85, 0.8, 1.3], ["candle_cluster_b", 6, 0.8, 0.8, 1.3], ["candle_cluster_c", 3, 0.95, 0.8, 1.1], ["wax_pool_a", 3, 0.85, 0.8, 1.3],
		["wax_pool_b", 3, 0.75, 0.8, 1.4], ["wax_pool_c", 2, 1.05, 0.8, 1.1], ["rubble_wax_a", 3, 0.9, 0.8, 1.1], ["rubble_wax_b", 3, 0.95, 0.8, 1.1], ["wax_mound", 3, 1.0, 0.7, 1.2],
		["candelabra", 4, 0.8, 1.0, 1.15], ["remains", 2, 1.1, 0.95, 1.05], ["chair_broken", 2, 0.95, 0.95, 1.05]],
}
# Underfoot, all of it low enough to walk over.
const GROUND := {
	"barrow": [["pebbles_a", 5, 0.8, 1.3], ["pebbles_b", 5, 0.8, 1.3], ["slabs_a", 3, 0.8, 1.1], ["slabs_b", 3, 0.8, 1.1], ["bones_a", 1, 0.8, 1.0], ["skull", 1, 1.0, 1.1]],
	"gaol": [["straw_a", 5, 0.8, 1.3], ["pebbles_a", 3, 0.7, 1.1], ["slabs_a", 2, 0.8, 1.0], ["drain", 1, 0.9, 1.0], ["moss", 2, 0.7, 1.1], ["skull", 1, 1.0, 1.1]],
	"deep": [["pebbles_a", 6, 0.9, 1.7], ["pebbles_b", 6, 0.9, 1.7], ["moss", 2, 0.7, 1.2], ["bones_a", 1, 0.8, 1.0]],
	"court": [["candle_ends", 4, 0.8, 1.2], ["pebbles_b", 2, 0.8, 1.2], ["slabs_a", 1, 0.9, 1.1], ["bones_a", 1, 0.8, 1.0]],
	"vault": [["pebbles_a", 3, 0.8, 1.3], ["slabs_a", 3, 0.9, 1.2], ["slabs_b", 3, 0.9, 1.2], ["pebbles_b", 3, 0.8, 1.3]],
}
# From the roof: [model, how often, scale]
const HANG := {
	"barrow": [["roots_a", 1, 0.9, 1.5], ["roots_b", 1, 0.9, 1.5]],
	"gaol": [["chains_hang", 1, 0.9, 1.3]],
	"deep": [["stalactites_a", 2, 0.9, 1.9], ["stalactites_b", 3, 0.9, 1.7]],
	"vault": [["stalactites_b", 2, 1.0, 1.8], ["chains_hang", 1, 1.2, 1.6]],
	"court": [["wax_hang_a", 2, 1.0, 1.8], ["wax_hang_b", 2, 1.0, 1.8], ["banner_a", 3, 1.0, 1.4], ["banner_b", 2, 1.0, 1.4]],
}
# Built stonework (crypt_masonry.glb). pillars: what stands where the map has a lone pillar. along: what stands out
# of a straight wall, [model, how often], one every few tiles. Rugs and chandeliers go in rooms that are lit.
const BUILT := {
	"barrow": {"pillars": ["pillar_skulls"], "along": [["wall_pillar_plain", 3], ["wall_pillar_skulls", 2], ["wall_pillar_banner", 1]], "shelf": true, "rugs": true},
	"gaol": {"pillars": ["pillar_plain"], "along": [["wall_pillar_plain", 4], ["wall_pillar_banner", 1]], "shelf": false, "rugs": true},
	"vault": {"pillars": ["pillar_skulls", "pillar_banner"], "along": [["wall_pillar_plain", 2], ["wall_pillar_skulls", 1], ["wall_pillar_banner", 1]], "shelf": true, "rugs": true},
	"court": {"pillars": ["pillar_banner", "pillar_plain"], "along": [["wall_pillar_plain", 2], ["wall_pillar_banner", 2]], "shelf": false, "rugs": true},
}
const CHANDELIER_AT := 7.0   # metres over the floor, at the least
const SPACING := 4           # tiles from one wall pillar to the next
const WALL_EVERY := {"barrow": 0.62, "gaol": 0.62, "deep": 0.62, "vault": 0.62, "court": 0.46}       # share of wall-side spots that hold something
const GROUND_EVERY := {"barrow": 0.16, "gaol": 0.15, "deep": 0.18, "vault": 0.13, "court": 0.1}
const HANG_EVERY := {"barrow": 0.05, "gaol": 0.03, "deep": 0.1, "vault": 0.05, "court": 0.06}
# Models in the vault are cut from black stone, whatever they are elsewhere.
const VAULT_DARK := ["pebbles_a", "pebbles_b", "slabs_a", "slabs_b", "stalactites_a", "stalactites_b", "rubble_a", "rubble_b", "rubble_c"]

const HOMELY := ["boulder_a", "boulder_b", "boulder_c", "moss", "pebbles_a", "pebbles_b"]     # what may lie about in a safe camp

var cb                       # crypt_builder.gd
# Iron you can see between: the cut that opens stonework round the player (crypt_light.gdshaderinc) leaves it whole.
const SEE_PAST := ["cell_bars", "cell_bars_broken", "cell_side", "door_gate_up", "door_gate_down"]

var _raw := {}               # model name -> ArrayMesh as loaded
var _built := {"king_column": true, "king_door": true, "boss_door": true}   # the models that take the colours in STONEWORK
var _made := {}              # "theme/name" -> the mesh with that part's materials on it
var _mats := {}


func _load() -> void:
	if not _raw.is_empty() or not ResourceLoader.exists(FILE):
		return
	for f in [FILE, STORES, COURT, CHESTS, MASONRY, DOORS, SOURROOT, ThroneRoom.FILE]:
		if not ResourceLoader.exists(f):
			continue
		var sc: Node = (load(f) as PackedScene).instantiate()
		for n in sc.find_children("*", "MeshInstance3D", true, false):
			_raw[String(n.name)] = (n as MeshInstance3D).mesh
			if f in [MASONRY, DOORS]:
				_built[String(n.name)] = true
		sc.free()


func _mat(theme: String, dark: bool, built := false, see_past := false) -> ShaderMaterial:
	var key := theme + ("/built" if built else "/dark" if dark else "") + ("/see_past" if see_past else "")
	if _mats.has(key):
		return _mats[key]
	var p: Dictionary = PAINT.get(theme, PAINT["barrow"])
	var m := ShaderMaterial.new()
	m.shader = PROPS_SHADER
	var t: Color = p["tint"]
	if built:
		t = STONEWORK.get(theme, STONEWORK["barrow"])
	m.set_shader_parameter("tint", t.darkened(0.55) if dark else t)
	m.set_shader_parameter("other_tint", p["other"])
	m.set_shader_parameter("paint", load(SURFACES))
	m.set_shader_parameter("see_past", see_past)
	_mats[key] = m
	return m


func _wax() -> ShaderMaterial:
	if not _mats.has("wax"):
		var m := ShaderMaterial.new()
		m.shader = WAX_SHADER
		_mats["wax"] = m
	return _mats["wax"]


func _glow() -> StandardMaterial3D:
	if _mats.has("glow"):
		return _mats["glow"]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1.5, 1.5, 1.5)
	_mats["glow"] = m
	return m


## A model by name, painted for a part of the crypt, or null if the file is missing.
func mesh(name: String, theme: String) -> Mesh:
	_load()
	if not _raw.has(name):
		return null
	var key := theme + "/" + name
	if not _made.has(key):
		var m: ArrayMesh = (_raw[name] as ArrayMesh).duplicate()
		for s in m.get_surface_count():
			var src: Material = m.surface_get_material(s)
			var kind := src.resource_name if src != null else ""
			m.surface_set_material(s, _glow() if kind.begins_with("glow") else _wax() if kind.begins_with("wax") else _mat(theme, theme == "vault" and VAULT_DARK.has(name), _built.has(name), SEE_PAST.has(name)))
		_made[key] = m
	return _made[key]


## One model standing on its own (a coffin, a boulder, an urn to break), or null.
func place(name: String, pos: Vector3, ry: float, sc := 1.0) -> MeshInstance3D:
	var m := mesh(name, cb.theme)
	if m == null:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = pos
	mi.rotation.y = ry
	mi.scale = Vector3.ONE * sc
	cb.wb.root.add_child(mi)
	return mi


func _pick(list: Array, r: RandomNumberGenerator) -> Array:
	var tot := 0
	for e in list:
		tot += int(e[1])
	var k := r.randi_range(1, tot)
	for e in list:
		k -= int(e[1])
		if k <= 0:
			return e
	return list[0]


## Everything already standing on this floor that litter must keep clear of: [Vector2, metres].
func _kept_clear() -> Array:
	var wd = cb.wd
	var cr: Dictionary = wd.cr
	var out: Array = []
	var add := func(at: Array, r: float) -> void:
		if cb._in(float(at[0])):
			var p: Vector3 = wd.ct(float(at[0]), float(at[1]))
			out.append([Vector2(p.x, p.z), r])
	for s in cr.get("stairs", []):
		add.call(s["at"], 3.6)
	var e: Dictionary = cr.get("entrance", {})
	if e.has("exit_tile"):
		add.call(e["exit_tile"], 3.6)
	for k in ["chests", "lore", "waystones", "traps"]:
		for d in cr.get(k, []):
			add.call(d["at"], 3.0 if d is Dictionary and d.has("wall_art") else 2.0)   # nothing hangs over a writing
	for d in cr.get("corpses", []):
		add.call(d["at"], 2.0)
	for b in cr.get("braziers", []):
		add.call(b, 1.5)
	for p in cr.get("props", []):
		add.call(p["at"], 2.2 if str(p["kind"]) in ["tent", "chain_pit", "ember_heart", "model"] else 1.3)
		if str(p["kind"]).begins_with("bars"):       # the stone jambs at either end
			for s in [-1.0, 1.0]:
				add.call([float(p["at"][0]) + s * (float(p.get("w", 2)) + 0.5) * 0.5, p["at"][1]], 1.1)
	for d in cr.get("decor", []):
		if not d.has("y"):
			add.call(d["at"], 0.8)
	for b in cr.get("bones", []):
		add.call(b, 1.0)
	if not cr.get("throne", []).is_empty():
		for q in ThroneRoom.clear(cr["throne"]):
			add.call(q[0], q[1])
	for q in BossDoors.clear(cr.get("arenas", [])):
		add.call(q[0], q[1])
	# the way into a hidden room, and the ground in front of the wall that hides it
	for s in wd.secrets:
		var k: Array = s["neck"]
		var mid := [float(k[0]) + (float(k[2]) - 1.0) * 0.5, float(k[1]) + (float(k[3]) - 1.0) * 0.5]
		add.call(mid, 2.6)
		add.call([mid[0] - float(s["dir"][0]) * 1.5, mid[1] - float(s["dir"][1]) * 1.5], 2.2)
		add.call(s["chest"], 2.6)
	return out


func scatter(cave) -> void:
	_load()
	if _raw.is_empty() or cave == null:
		return
	var wd = cb.wd
	var C: float = cb.C
	var theme: String = cb.theme
	var r := RandomNumberGenerator.new()
	r.seed = 8800 + cb.lv * 53
	var clear := {}              # tile -> what is near it, so each spot checks a handful and not hundreds
	for q in _kept_clear():
		_note(clear, q[0], q[1])
	var out := {}                # model -> transforms
	if BUILT.has(theme):
		_masonry(cave, clear, out, r)
	for y in wd.CH:
		for x in range(cb.lx0, cb.lx1):
			if not wd.crypt_floor(x, y) or wd.cmap[y * wd.CW + x] == wd.RO:
				continue
			var c: Vector3 = wd.ct(x, y)
			var walled: bool = not (wd.crypt_floor(x - 1, y) and wd.crypt_floor(x + 1, y) and wd.crypt_floor(x, y - 1) and wd.crypt_floor(x, y + 1))
			var homely: bool = cave.homes.any(func(q): return Vector2(c.x, c.z).distance_to(q[0]) < float(q[1]) + 9.0)      # a camp is swept: no bones, crystals or dripstone
			for go in 2 if walled else 0:
				if r.randf() > float(WALL_EVERY[theme]):
					continue
				var e := _pick(WALL[theme], r)
				if homely and not HOMELY.has(str(e[0])):
					continue
				var p := Vector2(c.x + r.randf_range(-0.9, 0.9), c.z + r.randf_range(-0.9, 0.9))
				var sc := r.randf_range(float(e[3]), float(e[4]))
				var want := float(e[2]) * maxf(sc, 0.85) + 0.15 + float(cave.look["sweep"]) * 0.5   # clear of the ground banked against the rock
				# slide it along the cave's slope until it stands the right way off the rock
				var g := Vector2.ZERO
				for step in 3:
					g = (cave._field(p)[1] as Vector2).normalized()
					p += g * clampf(want - cave._dist_at(p), -0.8, 0.8)
				var off: float = cave._dist_at(p)
				if absf(off - want) < 0.35 and _open(p) and _free(clear, p, 0.55 * sc):
					# the model's front looks out into the room, give or take
					var a := atan2(g.x, g.y) + r.randf_range(-0.35, 0.35)
					_add(out, str(e[0]), p, 0.0, a, sc)
					_note(clear, p, 0.75 * sc)
			if r.randf() < float(GROUND_EVERY[theme]):
				var e2 := _pick(GROUND[theme], r)
				if homely and not HOMELY.has(str(e2[0])):
					continue
				var p2 := Vector2(c.x + r.randf_range(-1.0, 1.0), c.z + r.randf_range(-1.0, 1.0))
				if cave._dist_at(p2) > 1.0 and _open(p2) and _free(clear, p2, 0.4):
					_add(out, str(e2[0]), p2, 0.0, r.randf() * TAU, r.randf_range(float(e2[2]), float(e2[3])))
					_note(clear, p2, 0.8)
			if r.randf() < float(HANG_EVERY[theme]):
				var e3 := _pick(HANG[theme], r)
				var p3 := Vector2(c.x + r.randf_range(-1.0, 1.0), c.z + r.randf_range(-1.0, 1.0))
				if cave._dist_at(p3) > 1.2 and not cb.by_door(p3):
					_add(out, str(e3[0]), p3, cave.ceil_h(p3), r.randf() * TAU, r.randf_range(float(e3[2]), float(e3[3])))
	_cells(out, r)
	for name in out:
		_flush(str(name), out[name])


## Pillars where the map has them, half-pillars and shelves of skulls down the straight walls, and in lit rooms a rug
## and a chandelier. Everything comes from the map, so floors can be redrawn without touching this.
func _masonry(cave, clear: Dictionary, out: Dictionary, r: RandomNumberGenerator) -> void:
	var wd = cb.wd
	var b: Dictionary = BUILT[cb.theme]
	for i in cave.pillars.size():
		var at: Vector2 = cave.pillars[i]
		_add(out, str(b["pillars"][i % b["pillars"].size()]), at, 0.0, 0.0, 1.0)
		_note(clear, at, 1.5)
	for q in wd.cr.get("arenas", []):            # a boss's gate comes down here
		for g in q.get("gate", []):
			if cb._in(float(g[0])):
				var gp: Vector3 = wd.ct(float(g[0]), float(g[1]))
				_note(clear, Vector2(gp.x, gp.z), 2.0)
	for d in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
		var side := Vector2i(d.y, d.x)
		for y in wd.CH:
			for x in range(cb.lx0, cb.lx1):
				var step := posmod((x if d.x == 0 else y), SPACING)
				if step != 0 and not (step == 2 and b["shelf"]):
					continue
				var t := Vector2i(x, y)
				# straight wall for three tiles, and room to pass in front of it
				if not (_floor(t) and _floor(t + side) and _floor(t - side) and _floor(t - d) and _floor(t - d * 2)):
					continue
				if _floor(t + d) or _floor(t + d + side) or _floor(t + d - side):
					continue
				var c: Vector3 = wd.ct(x, y)
				var into := Vector2(-d.x, -d.y)
				var p: Vector2 = cave.wall_at(Vector2(c.x, c.z), into, 1.8)
				if p.distance_to(Vector2(c.x, c.z)) > 1.9 or not _free(clear, p, 0.9):
					continue
				if cave.calm.any(func(q): return (q as Vector2).distance_to(p) < 1.7):
					continue
				var a := atan2(into.x, into.y)
				if step == 2:
					if r.randf() < 0.3:
						_add(out, "skull_shelf", p + into * 0.05, 0.0, a, 1.0)
						_note(clear, p, 1.1)
					continue
				_add(out, str(_pick(b["along"], r)[0]), p, 0.0, a, 1.0)
				_note(clear, p, 1.2)
	for q in wd.cr.get("rooms", []):
		if int(q.get("level", 0)) != cb.lv or not bool(q.get("lit", false)) or str(q.get("kind", "")) == "boss":
			continue
		if minf(float(q["w"]), float(q["h"])) < 7.0:
			continue
		var m: Vector3 = wd.ct(float(q["x"]) + (float(q["w"]) - 1.0) * 0.5, float(q["y"]) + (float(q["h"]) - 1.0) * 0.5)
		var mid := Vector2(m.x, m.z)
		if cave._dist_at(mid) < 4.0:
			continue
		var high := maxf(cave.ceil_h(mid) + 0.1, CHANDELIER_AT + 3.7)     # the wheel clears the camera
		_add(out, "chandelier", mid, high, r.randf() * TAU, 1.15)
		_chandelier_light(mid, high - 3.9)
		var turn := 0.0 if float(q["h"]) >= float(q["w"]) else PI * 0.5
		var way := Vector2(sin(turn), cos(turn))
		for try_at in [0.0, 3.0, -3.0, 5.0, -5.0]:
			var at: Vector2 = mid + way * float(try_at)
			if [-3.0, -1.5, 0.0, 1.5, 3.0].all(func(k): return cave._dist_at(at + way * k) > 1.8 and _open(at + way * k) and _free(clear, at + way * k, 0.9)):
				_add(out, "rug_long", at, 0.0, turn + r.randf_range(-0.06, 0.06), 1.0)
				break


func _floor(t: Vector2i) -> bool:
	return cb.wd.crypt_floor(t.x, t.y)


func _chandelier_light(p: Vector2, h: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color("#ffb066")
	l.omni_range = 11.0
	l.omni_attenuation = 0.8
	l.light_energy = 1.7
	l.set_meta("base_energy", l.light_energy)
	l.position = Vector3(p.x, cb.y0 + h, p.y)
	cb.wb.root.add_child(l)
	cb.wb.crypt_lights.append(l)


## Every cell in the gaol was somebody's: straw to lie on, and what is left of them.
func _cells(out: Dictionary, r: RandomNumberGenerator) -> void:
	for q in cb.wd.cr.get("rooms", []):
		if int(q.get("level", 0)) != cb.lv or str(q.get("kind", "")) != "cell":
			continue
		var c: Vector3 = cb.wd.ct(float(q["x"]) + (float(q["w"]) - 1.0) * 0.5, float(q["y"]) + (float(q["h"]) - 1.0) * 0.5)
		var m := Vector2(c.x, c.z)
		var side := 1.0 if r.randf() < 0.5 else -1.0
		_add(out, "straw_b", m + Vector2(side * 0.9, r.randf_range(-0.6, 0.6)), 0.0, r.randf() * TAU, r.randf_range(1.0, 1.4))
		var k := r.randf()
		if k < 0.35:
			_add(out, "cot", m + Vector2(-side * 1.2, 0.0), 0.0, 0.0 if r.randf() < 0.5 else PI, 1.0)
		elif k < 0.75:
			_add(out, "remains", m + Vector2(side * 0.7, 0.0), 0.0, r.randf() * TAU, 1.0)
		if r.randf() < 0.6:
			_add(out, "ball_chain", m + Vector2(-side * 0.4, r.randf_range(-0.9, 0.9)), 0.0, r.randf() * TAU, 1.0)
		if r.randf() < 0.5:
			_add(out, "bucket", m + Vector2(side * 1.6, r.randf_range(-1.2, 1.2)), 0.0, r.randf() * TAU, 1.1)


## Is this spot on floor the player could stand on (not lava, a coffin or a barred cell)?
func _open(p: Vector2) -> bool:
	var wd = cb.wd
	var x := int(floor(p.x / cb.C)) - int(wd.CT0)
	var y := int(floor(p.y / cb.C)) - int(wd.CZ0)
	return not wd.crypt_floor(x, y) or wd.cmap[y * wd.CW + x] != wd.RO


func _note(clear: Dictionary, p: Vector2, rad: float) -> void:
	var k := Vector2i((p / 4.0).floor())
	if not clear.has(k):
		clear[k] = []
	clear[k].append([p, rad])


func _free(clear: Dictionary, p: Vector2, rad: float) -> bool:
	var k := Vector2i((p / 4.0).floor())
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			for q in clear.get(k + Vector2i(dx, dy), []):
				if (q[0] as Vector2).distance_to(p) < float(q[1]) + rad:
					return false
	return true


func _add(out: Dictionary, name: String, p: Vector2, h: float, a: float, sc: float) -> void:
	if not out.has(name):
		out[name] = []
	out[name].append(Transform3D(Basis(Vector3.UP, a).scaled(Vector3.ONE * sc), Vector3(p.x, cb.y0 - cb.wd.sink(p.x, p.y) + h, p.y)))


## Instances of one model, a batch for each 16 m of floor, dropped from view when too far to make out.
func _flush(name: String, xfs: Array) -> void:
	var m := mesh(name, cb.theme)
	if m == null:
		return
	var big := m.get_aabb().size[m.get_aabb().size.max_axis_index()]
	var tall := m.get_aabb().size.y
	var groups := {}
	for x0 in xfs:
		var k := Vector2i(int(floor(x0.origin.x / CHUNK)), int(floor(x0.origin.z / CHUNK)))
		if not groups.has(k):
			groups[k] = []
		groups[k].append(x0)
	for k in groups:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m
		mm.instance_count = groups[k].size()
		for i in groups[k].size():
			mm.set_instance_transform(i, groups[k][i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if tall > (0.9 if cb.theme == "court" else 0.35) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = reach(big) + CHUNK * 0.5
		cb.wb.root.add_child(mi)


## How far off a thing this size is still worth drawing.
static func reach(size_m: float) -> float:
	return 30.0 if size_m < 0.7 else (50.0 if size_m < 1.8 else 70.0)


## The same cut-off for everything built from single parts (bars, chains, tents, lanterns).
func trim(root: Node3D) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		if mi.mesh == null or mi.visibility_range_end > 0.0 or mi.has_meta("shell"):
			continue
		var s := mi.mesh.get_aabb().size * mi.scale
		mi.visibility_range_end = reach(s[s.max_axis_index()])
