extends RefCounted
## Builds the 3D scene for a zone from WorldData: terrain, water, vegetation, the fort and landmarks.
## Everything is procedural placeholder art. Real glTF models can replace any piece later.

const Boulders := preload("res://scripts/boulders.gd")
const Hay := preload("res://scripts/hay.gd")
const WD = preload("res://scripts/world_data.gd")
const Art = preload("res://scripts/stylized.gd")
const CryptBuilder = preload("res://scripts/crypt_builder.gd")
const FarTrees = preload("res://scripts/far_trees.gd")
const StoneBlocks = preload("res://scripts/stone_blocks.gd")
const CHUNK := 40.0
const CHUNK_SMALL := 20.0
const TERRAIN_CHUNK := 32   # tiles
const GRASS_MIN := 1.5       # grass clumps on a thin meadow tile
const GRASS_MAX := 5.0       # and on a deep one
const SMALL_KINDS := ["grass", "flower", "reed", "lily", "fern", "mushroom", "pebble", "pathrock", "clover", "smallrock", "petal", "twig", "litter"]
const OFFS := [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]
const TCOL := [
	Color(0.33, 0.55, 0.19), Color(0.58, 0.46, 0.3), Color(0.3, 0.36, 0.3), Color(0.25, 0.43, 0.15),
	Color(0.45, 0.43, 0.4), Color(0.5, 0.47, 0.41), Color(0.5, 0.38, 0.25), Color(0.5, 0.45, 0.38),
	Color(0.66, 0.6, 0.42), Color(0.34, 0.45, 0.24), Color(0.56, 0.5, 0.42)]

## The ground of the Forgotten Sanctuary, to go with its plum stone: the cobbles, and the grass round them.
const COURT_COL := Color(0.41, 0.39, 0.47)
const GLOOM_FLOWERS := [Color("#a98be0"), Color("#8a6fd0"), Color("#c9b6ee")]
const GLOOM_GRASS := Color(0.27, 0.46, 0.21)

const FOLIAGE_SHADER := """
shader_type spatial;
uniform float sway = 0.05;
uniform float roughness_value = 0.85;
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float k = sway * (VERTEX.y + 1.0);
	VERTEX.x += sin(TIME * 1.4 + wp.x * 0.21 + wp.z * 0.13) * k;
	VERTEX.z += cos(TIME * 1.1 + wp.z * 0.19 + wp.x * 0.07) * k * 0.7;
}
void fragment() {
	ALBEDO = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	ROUGHNESS = roughness_value;
	SPECULAR = 0.2;
}
"""

const WATER_SHADER := """
shader_type spatial;
render_mode blend_mix, cull_disabled;
// Deep blue-green water: darker looking straight down, lighter and more reflective at a glance,
// with soft moving ripples. Kept fairly rough so the bright sky can't turn the pond white
// (build thread, update 10 look pass).
uniform vec4 water_color : source_color = vec4(0.22, 0.5, 0.64, 0.8);
uniform vec4 deep_color : source_color = vec4(0.05, 0.2, 0.26, 0.93);
uniform vec4 shallow_color : source_color = vec4(0.16, 0.42, 0.48, 0.8);
void fragment() {
	vec3 wpos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 p = wpos.xz;
	float t = TIME;
	vec3 n = normalize(vec3(
		sin(p.x * 0.9 + t * 1.3) * 0.05 + sin(p.y * 1.7 - t * 1.1) * 0.03 + sin((p.x + p.y) * 3.1 + t * 2.0) * 0.015,
		1.0,
		cos(p.y * 0.8 + t * 1.1) * 0.05 + cos(p.x * 1.4 + t * 0.7) * 0.03 + cos((p.x - p.y) * 2.7 - t * 1.7) * 0.015));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = mix(deep_color.rgb, shallow_color.rgb, fres * 0.6);
	ALPHA = mix(deep_color.a, 0.97, fres);
	ROUGHNESS = 0.32;
	SPECULAR = 0.16;
}
"""

var wd
var root: Node3D
var W := 150
var H := 150
var C := 2.0
var veg_nodes: Array = []
var far_trees: FarTrees        # only while the woods are planted
var flames: Array = []
var torch_lights: Array = []
var mills: Array = []
var flags: Array = []
var stalled: Array = []     # the horses in the stable

var _mats := {}
var _meshes := {}
var art
var foliage_mat: ShaderMaterial
var grass_mat: ShaderMaterial
var _ground_cols := PackedColorArray()   # the terrain's corner colours, read by the grass
var plain_vc: StandardMaterial3D
var stone: Material
var stone_d: Material
var roof_b: Material
var roof_r: Material
var plaster: Material
var planks: Material
var wood: Material
var darkw: Material
var gold: StandardMaterial3D
var banner_mat: StandardMaterial3D
var flame_mat: StandardMaterial3D
var veg_meshes := {}
var assets = null            # art_assets.gd: real textures and models when present
var veg_real := {}           # kind -> {"scale": float, "lift": float} for real glTF meshes
var crypt_lights: Array = []    # always lit, flicker with the flames
var kb = null                   # keep_builder.gd: the keep hall and the furniture inside fort buildings
var fort = null                 # fort_square.gd: walls, towers, square and town houses of Fort Aldmere
var crypt_build = null          # crypt_builder.gd after build(): chests, traps, urns and stairs for crypt.gd


func build(world, parent: Node3D) -> void:
	wd = world
	root = parent
	W = wd.W
	H = wd.H
	C = wd.C
	if wd.has_crypt():
		crypt_build = CryptBuilder.new()
		crypt_build.prepare(self)
	_make_shared()
	_terrain()
	_water()
	_vegetation()
	kb = preload("res://scripts/keep_builder.gd").new()
	fort = preload("res://scripts/fort_square.gd").new()
	fort.setup(self)
	kb.setup(self)
	fort.build_walls()
	_buildings()
	fort.build_square()
	_courtyard()
	_landmarks()
	_goblin_camp()
	_farm()
	_mountains()
	build_crypt()


var crypt_nodes: Array = []   # what build_crypt() put in the world, beside the floors crypt_build.levels holds


## The crypt itself is built by crypt_builder.gd (crypt thread).
func build_crypt() -> void:
	if not wd.has_crypt():
		return
	var had := root.get_child_count()
	var old = crypt_build
	if old == null or not old.levels.is_empty():   # not the one build() has just prepared
		crypt_build = CryptBuilder.new()
	if old != null and old != crypt_build:
		crypt_build.first_shell = old.first_shell
		old.props = null   # they point back at old, which would keep it in memory for good
		old.decor = null
	crypt_build.build(self)
	crypt_nodes = root.get_children().slice(had)


## Puts the outdoor world back as it was when it was built, ready for another character: whatever play
## added goes, and so does the crypt with its opened chests, broken urns and lit braziers (build_crypt()
## makes a new one). scenery: the nodes that stay.
func clear_play(scenery: Dictionary) -> void:
	for n in root.get_children():
		if not scenery.has(n):
			n.free()
	for list in [flames, torch_lights, crypt_lights, mills, flags]:
		for i in range(list.size() - 1, -1, -1):
			if not is_instance_valid(list[i]):
				list.remove_at(i)
	for l in torch_lights + crypt_lights:
		(l as OmniLight3D).shadow_enabled = false   # main.gd _torch_shadows gives it to the nearest few
	for it in fort.insides:
		it["node"].visible = false
	grass_mat.set_shader_parameter("pusher", Vector3(0, -1000, 0))


# ---------------- materials and meshes ----------------
func mat(col: String, emissive: String = "", rough: float = 0.9) -> StandardMaterial3D:
	var k := col + "|" + emissive + str(rough)
	if _mats.has(k):
		return _mats[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col)
	m.roughness = rough
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	m.rim_enabled = true
	m.rim = 0.15
	m.rim_tint = 0.6
	if emissive != "":
		m.emission_enabled = true
		m.emission = Color(emissive)
	_mats[k] = m
	return m


func tex_mat(col: String, freq: float, uv_scale: float, low: float = 0.72) -> StandardMaterial3D:
	var n := FastNoiseLite.new()
	n.frequency = freq
	n.fractal_octaves = 3
	var g := Gradient.new()
	g.set_color(0, Color(low, low, low))
	g.set_color(1, Color(1, 1, 1))
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.noise = n
	t.color_ramp = g
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col)
	m.albedo_texture = t
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	m.roughness = 0.95
	return m


func box(w: float, h: float, dd: float) -> BoxMesh:
	var k := "b%.3f_%.3f_%.3f" % [w, h, dd]
	if not _meshes.has(k):
		var m := BoxMesh.new()
		m.size = Vector3(w, h, dd)
		_meshes[k] = m
	return _meshes[k]


func cyl(rt: float, rb: float, h: float, seg: int = 16) -> CylinderMesh:
	var k := "c%.3f_%.3f_%.3f_%d" % [rt, rb, h, seg]
	if not _meshes.has(k):
		var m := CylinderMesh.new()
		m.top_radius = rt
		m.bottom_radius = rb
		m.height = h
		m.radial_segments = seg
		m.rings = 1
		_meshes[k] = m
	return _meshes[k]


func sph(r: float, seg: int = 12, rings: int = 8) -> SphereMesh:
	var k := "s%.3f_%d_%d" % [r, seg, rings]
	if not _meshes.has(k):
		var m := SphereMesh.new()
		m.radius = r
		m.height = r * 2.0
		m.radial_segments = seg
		m.rings = rings
		_meshes[k] = m
	return _meshes[k]


func part(parent: Node3D, mesh: Mesh, m: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func hsl(h: float, s: float, l: float) -> Color:
	var v := l + s * minf(l, 1.0 - l)
	var sv := 0.0 if v == 0.0 else 2.0 * (1.0 - l / v)
	return Color.from_hsv(fposmod(h, 1.0), sv, v)


func _bs(sx: float, sy: float, sz: float, ry: float = 0.0, rx: float = 0.0, rz: float = 0.0) -> Basis:
	return Basis.from_euler(Vector3(rx, ry, rz)) * Basis.from_scale(Vector3(sx, sy, sz))


func _make_shared() -> void:
	art = Art.new()
	foliage_mat = art.foliage_mat(0.04)
	grass_mat = art.grass_mat(assets)
	plain_vc = StandardMaterial3D.new()
	plain_vc.vertex_color_use_as_albedo = true
	plain_vc.vertex_color_is_srgb = true
	plain_vc.roughness = 0.95
	plain_vc.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	stone = art.paint("#7a6b56", 1, 1.0, 0.92)
	stone_d = art.paint("#5e5346", 1, 1.0, 0.92)
	roof_b = art.paint("#2f4f92", 2, 1.0, 0.75)
	roof_r = art.paint("#b4553a", 2, 1.0, 0.8)
	plaster = art.paint("#c2b08e", 5, 1.0, 0.95)
	planks = art.paint("#9a7550", 3, 1.0, 0.9)
	wood = art.paint("#5a3c26", 3, 2.0, 0.9)
	darkw = art.paint("#3a271a", 3, 2.0, 0.9)
	gold = mat("#c9a34a", "", 0.4)
	flame_mat = StandardMaterial3D.new()
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.albedo_color = Color("#ffb24a")
	banner_mat = StandardMaterial3D.new()
	banner_mat.albedo_texture = _banner_texture()
	banner_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	banner_mat.roughness = 0.9
	banner_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP

	veg_meshes = {"rock": art.rock(3), "rock1": art.rock(11), "rock2": art.rock(29),
		"grass": art.grass_clump(1), "flower": art.flower_clump(2),
		"reed": cyl(0.02, 0.035, 0.9, 5), "lily": cyl(0.5, 0.5, 0.04, 8), "crenel": box(0.7, 0.7, 0.7)}
	for i in 3:
		veg_meshes["oak%d" % i] = art.broadleaf(100 + i * 17, false)
		veg_meshes["pine%d" % i] = art.conifer(200 + i * 31)
	for i in 2:
		veg_meshes["birch%d" % i] = art.broadleaf(300 + i * 13, true)
		veg_meshes["bush%d" % i] = art.bush(400 + i * 7, i == 1)
	if assets != null:
		_use_real_art()


func _use_real_art() -> void:
	if assets.has_tex("keep_wall"):
		stone = assets.surface_mat("keep_wall", Color("#cfb896"))
		stone_d = assets.surface_mat("keep_wall", Color("#a18d72"))
	var sets: Dictionary = assets.nature_sets()
	var plan := {"oak0": ["oak", 0], "oak1": ["oak", 1], "oak2": ["oak", 2],
		"pine0": ["pine", 0], "pine1": ["pine", 1], "pine2": ["pine", 2],
		"birch0": ["birch", 0], "birch1": ["birch", 1],
		"bush0": ["bush", 0], "bush1": ["flowerbush", 0],
		"rock": ["rock", 0], "rock1": ["rock", 1], "rock2": ["rock", 2],
		"flower": ["flower", 0]}
	var fallback := {"birch": "oak", "flowerbush": "bush"}
	for kind in plan:
		var grp: String = plan[kind][0]
		if not sets.has(grp) and fallback.has(grp):
			grp = fallback[grp]
		if not sets.has(grp):
			continue
		var arr: Array = sets[grp]
		var r: Dictionary = arr[int(plan[kind][1]) % arr.size()]
		var old: Mesh = veg_meshes[kind]
		var want := old.get_aabb().size.y
		var bb: AABB = r["aabb"]
		var sc := want / maxf(bb.size.y, 0.01)
		var kspec: Dictionary = assets.cfg.get("nature", {}).get("kinds", {}).get(grp, {})
		sc *= float(kspec.get("size", 1.0))
		veg_meshes[kind] = r["mesh"]
		veg_real[kind] = {"scale": sc, "lift": -bb.position.y * sc}
	# Extra kinds from the nature kit that have no code-made stand-in: kept at the model's own size
	# (times "size" in art.json), several variants each (fern0, fern1 ...).
	for grp in ["fern", "mushroom", "pebble", "pathrock", "clover", "petal", "deadtree", "oak", "pine", "birch"]:
		if not sets.has(grp):
			continue
		var arr2: Array = sets[grp]
		var ks: Dictionary = assets.cfg.get("nature", {}).get("kinds", {}).get(grp, {})
		var start := 3 if grp in ["oak", "pine"] else (2 if grp == "birch" else 0)
		for i in range(start, arr2.size()):
			var r2: Dictionary = arr2[i]
			var key := "%s%d" % [grp, i]
			var bb2: AABB = r2["aabb"]
			var sc2 := float(ks.get("size", 1.0))
			if grp in ["oak", "pine", "birch"] and veg_real.has(grp + "0"):
				# Same height as the first variant of its kind.
				var r0: Dictionary = arr2[0]
				sc2 = float(veg_real[grp + "0"]["scale"]) * (r0["aabb"] as AABB).size.y / maxf(bb2.size.y, 0.01)
			veg_meshes[key] = r2["mesh"]
			veg_real[key] = {"scale": sc2, "lift": -bb2.position.y * sc2}
	_use_boulders()
	veg_meshes["twig0"] = _twig_mesh(5)
	veg_meshes["twig1"] = _twig_mesh(23)
	veg_meshes["litter0"] = _litter_mesh(7, false)
	veg_meshes["litter1"] = _litter_mesh(19, true)


## The boulders, and the small stones round tree feet and fires (scripts/boulders.gd).
func _use_boulders() -> void:
	var m := Boulders.material(art, assets)
	for i in 3:
		var big: String = ["rock", "rock1", "rock2"][i]
		veg_meshes[big] = Boulders.build(Boulders.BIG[i], m)
		veg_real[big] = {"scale": 1.0, "lift": 0.0}
		veg_meshes["smallrock%d" % i] = Boulders.build(Boulders.SMALL[i], m)
		veg_real["smallrock%d" % i] = {"scale": 0.85, "lift": 0.0}


func _banner_texture() -> ImageTexture:
	var img := Image.create(32, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color("#24427e"))
	var gc := Color("#c9a34a")
	img.fill_rect(Rect2i(0, 0, 32, 4), gc)
	for y in range(54, 64):
		var cut := int((y - 54) * 1.6)
		img.fill_rect(Rect2i(0, y, 16 - cut, 1), gc)
		img.fill_rect(Rect2i(16 + cut, y, 16 - cut, 1), gc)
	# simple star emblem
	for y in range(16, 40):
		var w := 12 - absi(y - 28)
		if w > 0:
			img.fill_rect(Rect2i(16 - w / 2, y, w, 1), gc)
	img.fill_rect(Rect2i(6, 27, 20, 2), gc)
	img.fill_rect(Rect2i(14, 26, 4, 4), Color("#24427e"))
	return ImageTexture.create_from_image(img)


# ---------------- terrain and water ----------------
func _terrain() -> void:
	var VW: int = wd.VW
	var n := (W + 1) * (H + 1)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	verts.resize(n)
	norms.resize(n)
	cols.resize(n)
	uvs.resize(n)
	var vh: PackedFloat32Array = wd.vh
	for j in range(H + 1):
		for i in range(W + 1):
			var k := j * VW + i
			verts[k] = Vector3(i * C, vh[k], j * C)
			var hl := vh[j * VW + maxi(i - 1, 0)]
			var hr := vh[j * VW + mini(i + 1, W)]
			var hu := vh[maxi(j - 1, 0) * VW + i]
			var hd := vh[mini(j + 1, H) * VW + i]
			norms[k] = Vector3(hl - hr, 2.0 * C, hu - hd).normalized()
			var r := 0.0
			var g := 0.0
			var b := 0.0
			var cob := 0.0
			var path := 0.0
			for o in OFFS:
				var x := clampi(i + o.x, 0, W - 1)
				var y := clampi(j + o.y, 0, H - 1)
				var t: int = wd.gt(x, y)
				var tc: Color = TCOL[t]
				# The sanctuary's court: slate among the ruins, taken back by a dark, cool grass.
				var gloom: float = wd.gloom(x, y) if t == WD.CY or t == WD.G or t == WD.TR else 0.0
				var wild: float = wd.overgrown(x + 0.5, y + 0.5) if gloom > 0.0 and t == WD.CY else -1.0
				if wild >= 0.0:
					wild = smoothstep(0.35, 0.7, wild)
					tc = COURT_COL.lerp(GLOOM_GRASS, wild)
					cob += 0.25 * (1.0 - wild)
				elif gloom > 0.0 and t != WD.CY:
					tc = tc.lerp(GLOOM_GRASS, gloom)
				if wild >= 0.0:
					pass
				elif t == WD.ST or t == WD.CY or t == WD.BR:
					cob += 0.25
				elif t == WD.PA or t == WD.DI:
					path += 0.25
				var mul := 1.0
				if t == WD.G or t == WD.TR:
					mul = 0.86 + wd.vn(x * 0.1, y * 0.1) * 0.28
				r += tc.r * mul
				g += tc.g * mul
				b += tc.b * mul
			var jt: float = 0.92 + wd.hash2(i * 7, j * 13) * 0.16
			cols[k] = Color(r / 4.0 * jt, g / 4.0 * jt, b / 4.0 * jt, 1.0 - cob)
			uvs[k] = Vector2(path, 0.0)
	_ground_cols = cols
	# Drawn in 64 m squares, so the view, the sun's shadow and each torch's shadow only draw the ground
	# they can see. As one mesh, all 138,000 triangles were drawn again for every side of every torch.
	var m: ShaderMaterial = art.terrain_mat(assets)
	var holder := Node3D.new()
	holder.name = "Terrain"
	root.add_child(holder)
	for cj in range(0, H, TERRAIN_CHUNK):
		for ci in range(0, W, TERRAIN_CHUNK):
			var j1 := mini(cj + TERRAIN_CHUNK, H)
			var i1 := mini(ci + TERRAIN_CHUNK, W)
			var cv := PackedVector3Array()
			var cn := PackedVector3Array()
			var cc := PackedColorArray()
			var cu := PackedVector2Array()
			var idx := PackedInt32Array()
			var cw := i1 - ci + 1
			for j in range(cj, j1 + 1):
				var k0 := j * VW + ci
				cv.append_array(verts.slice(k0, k0 + cw))
				cn.append_array(norms.slice(k0, k0 + cw))
				cc.append_array(cols.slice(k0, k0 + cw))
				cu.append_array(uvs.slice(k0, k0 + cw))
				if j == j1:
					break
				for i in cw - 1:
					if wd.stair_hole.has_point(Vector2i(ci + i, j)):
						continue
					var a := (j - cj) * cw + i
					var b2 := a + 1
					var c := a + cw
					var dd := c + 1
					idx.append_array(PackedInt32Array([a, b2, c, b2, dd, c]))
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = cv
			arr[Mesh.ARRAY_NORMAL] = cn
			arr[Mesh.ARRAY_COLOR] = cc
			arr[Mesh.ARRAY_TEX_UV] = cu
			arr[Mesh.ARRAY_INDEX] = idx
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			var mi := MeshInstance3D.new()
			mi.mesh = am
			mi.material_override = m
			holder.add_child(mi)


func _water() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(W * C, H * C)
	var sh := Shader.new()
	sh.code = WATER_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(W * C / 2.0, WD.WATER_Y, H * C / 2.0)
	mi.name = "Water"
	root.add_child(mi)


# ---------------- vegetation (instanced, chunked for culling) ----------------
func _add(b: Dictionary, kind: String, pos: Vector3, bas: Basis, col: Color, custom: Color = Color(1, 1, 1, 1)) -> void:
	var cs := CHUNK_SMALL if SMALL_KINDS.has(kind.rstrip("0123456789")) else CHUNK
	var key := "%s|%d|%d" % [kind, int(pos.x / cs), int(pos.z / cs)]
	if not b.has(key):
		b[key] = [kind, [], [], []]
	b[key][1].append(Transform3D(bas, pos))
	b[key][2].append(col)
	b[key][3].append(custom)


func _vegetation() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 77
	var gr := RandomNumberGenerator.new()
	gr.seed = 1977
	var glade_r := RandomNumberGenerator.new()   # the meadow in the glades: its own, for the same reason
	glade_r.seed = 1224
	var bk := {}
	var skip := {}
	for s in wd.stones:
		skip[s] = true
	for p in wd.d["shrine"]["arches"]:
		skip[Vector2i(int(p[0]), int(p[1]))] = true
	for p in wd.d["camp"]["logs"]:
		skip[Vector2i(int(p[0]), int(p[1]))] = true
	var ws: Dictionary = wd.d["waystone"]
	skip[Vector2i(int(ws["at"][0]), int(ws["at"][1]))] = true
	var flower_cols := [Color("#f2e46b"), Color("#f4f0fa"), Color("#d96bd0"), Color("#ff8a5a"), Color("#8ab8ff")]
	# No bushes where the woodcutter swings his axe.
	var axe_room := Rect2()
	var chop: Array = wd.d.get("farm", {}).get("woodcutting", [])
	if chop.size() == 3:
		axe_room = Rect2(float(chop[0]) - 2.5, float(chop[1]) - 2.5, 5.0, 5.0)
	for y in H:
		for x in W:
			var t: int = wd.gt(x, y)
			# A tree taken out for a glade still draws its random numbers, into a bin nobody plants.
			var gone: bool = wd.thinned.has(Vector2i(x, y))
			var all := bk
			if gone:
				t = WD.TR
				bk = {}
			var wx := x * C + C / 2.0 + (r.randf() - 0.5)
			var wz := y * C + C / 2.0 + (r.randf() - 0.5)
			if t == WD.TR and not wd.tree_wall(x, y):
				var tp: Vector2 = wd.tree_pos(x, y)
				wx = tp.x
				wz = tp.y
				# ferns and mushrooms round the foot of the tree
				for u in 3:
					var ua := r.randf() * TAU
					var ud := 0.9 + r.randf() * 1.0
					var ux := wx + cos(ua) * ud
					var uz := wz + sin(ua) * ud
					var pick := r.randf()
					var uk := ("fern%d" % (r.randi() % 5)) if pick < 0.5 else (("mushroom%d" % (r.randi() % 2)) if pick < 0.56 else (("smallrock%d" % (r.randi() % 3)) if pick < 0.65 else "grass"))
					if uk == "grass":
						r.randi()   # (was the grass model's number; keeps the trees that follow as they were)
					var ub := _bs(0.8 + r.randf() * 0.5, 0.8 + r.randf() * 0.5, 0.8 + r.randf() * 0.5, r.randf() * TAU)
					_addk(bk, uk, Vector3(ux, wd.ground_y(ux, uz) - 0.03, uz), ub, _ground_tint(ux, uz) if uk == "grass" else Color(1, 1, 1, 1))
				# fallen twigs and leaves under the tree (own random numbers, so the trees stay as they were)
				for u2 in 2:
					if gr.randf() < 0.55:
						var la := gr.randf() * TAU
						var ld := 0.6 + gr.randf() * 2.2
						var lx := wx + cos(la) * ld
						var lz := wz + sin(la) * ld
						var lk := ("litter%d" % (gr.randi() % 2)) if gr.randf() < 0.6 else ("twig%d" % (gr.randi() % 2))
						var ls := 0.8 + gr.randf() * 0.6
						_addk(bk, lk, Vector3(lx, wd.ground_y(lx, lz) + 0.01, lz), _bs(ls, ls, ls, gr.randf() * TAU))
			if t == WD.TR:
				r.randf()   # (was the size; sizes now come from wd.tree_size so collision matches)
				var k := r.randf()
				var v := r.randf()
				var gy: float = wd.ground_y(wx, wz) - 0.1
				var ts: Vector3 = wd.tree_size(x, y) if not wd.tree_wall(x, y) else Vector3(0.85 + v * 0.5, (0.85 + v * 0.5) * (0.9 + v * 0.25), 0.0)
				var bas := _bs(ts.x, ts.y, ts.x, r.randf() * TAU)
				var tint := Color.from_hsv(0.0, 0.0, 1.0)
				tint = Color(0.85 + v * 0.3, 0.9 + v * 0.2, 0.85 + r.randf() * 0.25)
				var nv: int = r.randi() % 5
				# Round the sanctuary the trees go crimson, dark or dead. (Its own random numbers.)
				if ts.z <= 0.5 and wd.gloom(x, y) > wd.hash2(x * 5 + 3, y * 11 + 1) and k >= 0.42:
					var pick2: float = wd.hash2(x * 17, y * 3 + 9)
					k = 0.9 if pick2 < 0.55 else (0.2 if pick2 < 0.8 or not veg_meshes.has("deadtree0") else 0.01)
				if ts.z > 0.5:
					# A giant redwood-style pine: deep, dark green, sunk a little deeper.
					_add(bk, _have("pine", nv, 3), Vector3(wx, gy - 0.15, wz), bas, Color.WHITE, Color(0.62 + v * 0.1, 0.78 + v * 0.1, 0.62))
				elif k < 0.03 and veg_meshes.has("deadtree0"):
					_add(bk, "deadtree%d" % (nv % 5), Vector3(wx, gy, wz), bas, Color.WHITE, tint)
				elif k < 0.42:
					_add(bk, _have("pine", nv, 3), Vector3(wx, gy, wz), bas, Color.WHITE, tint)
				elif k < 0.85:
					_add(bk, _have("oak", nv, 3), Vector3(wx, gy, wz), bas, Color.WHITE, tint)
				else:
					_add(bk, _have("birch", nv, 2), Vector3(wx, gy, wz), bas, Color.WHITE, tint)
			elif t == WD.RO and not skip.has(Vector2i(x, y)):
				var a := 0.8 + r.randf() * 0.8
				var v2 := r.randf()
				var rk: String = ["rock", "rock1", "rock2"][r.randi() % 3]
				var rb := _lie(wx, wz, a) * Basis.from_euler(Vector3(0, v2 * TAU, 0)) * Basis.from_scale(Vector3(a * 1.1, a, a))
				var ro := Vector3(wx, _seat(wx, wz, a), wz)
				_add(bk, rk, ro, rb, Color(0.9 + v2 * 0.2, 0.9 + v2 * 0.2, 0.9 + v2 * 0.2))
				if not wd.tree_wall(x, y):
					# The boulder blocks where it is drawn, not as a whole tile.
					var rreal: Dictionary = veg_real.get(rk, {})
					var rxf := Transform3D(rb, ro)
					if not rreal.is_empty():
						rxf = Transform3D(rb * Basis.from_scale(Vector3.ONE * float(rreal["scale"])), ro + Vector3(0, float(rreal["lift"]) * rb.y.length(), 0))
					var rpts := PackedVector2Array()
					_band_mesh(veg_meshes[rk], rxf, Vector2(wx, wz), rpts)
					wd.soften(x, y)
					_fit(rpts, 3, v2 * TAU, wd.low_top(wx, wz, (rxf * veg_meshes[rk].get_aabb()).end.y))
			elif t == WD.PA:
				if r.randf() < 0.35:
					var px := x * C + r.randf() * C
					var pz := y * C + r.randf() * C
					_addk(bk, "pathrock%d" % (r.randi() % 5), Vector3(px, wd.ground_y(px, pz) - 0.04, pz), _bs(1, 1, 1, r.randf() * TAU))
				if r.randf() < 0.25:
					var px2 := x * C + r.randf() * C
					var pz2 := y * C + r.randf() * C
					_addk(bk, "pebble%d" % (r.randi() % 5), Vector3(px2, wd.ground_y(px2, pz2) - 0.02, pz2), _bs(0.8, 0.8, 0.8, r.randf() * TAU))
			elif t == WD.G:
				if r.randf() < 0.1:
					var a2 := 0.7 + r.randf() * 0.6
					var v3 := r.randf()
					var bush := "bush%d" % (1 if r.randf() < 0.25 else 0)
					if not axe_room.has_point(Vector2(x, y)):
						_add(bk, bush, Vector3(wx, wd.ground_y(wx, wz) - 0.05, wz), _bs(a2, a2 * 0.9, a2, v3 * TAU), Color.WHITE, Color(0.9 + v3 * 0.2, 0.95 + v3 * 0.1, 0.9))
				_skip_old_meadow(r)
				_meadow_tile(bk, gr, x, y, flower_cols)
			elif t == WD.CY:
				# Grass and small growth coming up through the sanctuary's paving.
				var wild: float = wd.overgrown(x + 0.5, y + 0.5)
				if wild > 0.3:
					_meadow_tile(bk, glade_r, x, y, GLOOM_FLOWERS, smoothstep(0.3, 0.75, wild))
			if gone:
				bk = all
				_meadow_tile(bk, glade_r, x, y, flower_cols)
	far_trees = FarTrees.new()
	_flush(bk)
	for n in far_trees.build(root):
		veg_nodes.append({"node": n, "kind": "fartree", "xf": []})
	far_trees = null


## Draws the same random numbers the old meadow code did, so the trees after this tile keep the
## kinds and tints they had before update 10 (the new ground cover uses its own random numbers).
func _skip_old_meadow(r: RandomNumberGenerator) -> void:
	for kk in 4:
		if r.randf() < 0.7:
			for i in 4: r.randf()
	for kk2 in 3:
		var q := r.randf()
		for i in 3: r.randf()
		if q < 0.58:
			r.randi()
			r.randf()
	if r.randf() < 0.1:
		r.randf()


## The ground's own tint at a spot, as the ground shader works it out: its corner colours measured
## against the plain grass tile. Grass blades take it so that they match the earth they grow from.
func _ground_tint(x: float, z: float) -> Color:
	var fx := clampf(x / C, 0.0, W - 0.001)
	var fz := clampf(z / C, 0.0, H - 0.001)
	var i := int(fx)
	var j := int(fz)
	var k: int = j * int(wd.VW) + i
	var VW: int = wd.VW
	var c := _ground_cols[k].lerp(_ground_cols[k + 1], fx - i).lerp(_ground_cols[k + VW].lerp(_ground_cols[k + VW + 1], fx - i), fz - j)
	var g: Color = TCOL[0]
	if wd.gt(i, j) == WD.CY:      # grass between the sanctuary's stones is not the colour of the stone
		c = GLOOM_GRASS
	return Color(clampf(pow(c.r / g.r, 2.2), 0.4, 1.4), clampf(pow(c.g / g.g, 2.2), 0.4, 1.4), clampf(pow(c.b / g.b, 2.2), 0.4, 1.4), 1.0)


## One grass tile's ground cover. A patch noise makes deep meadow in some places and short, thin
## cover with clover and pebbles in others. Clumps are spread over the quarters of the tile, so the
## meadow is even without looking planted. Flowers come in same-colour drifts. share: how much of the
## usual grass grows here.
func _meadow_tile(bk: Dictionary, gr: RandomNumberGenerator, x: int, y: int, flower_cols: Array, share: float = 1.0) -> void:
	var n: float = wd.vn(x * 0.17 + 3.1, y * 0.17 + 7.7)
	var m: float = wd.vn(x * 0.6 + 1.3, y * 0.6 - 2.9)
	var dens := clampf(n * 1.5 - 0.25 + (m - 0.5) * 0.35, 0.0, 1.0)
	var cnt := int(round(GRASS_MIN + dens * (GRASS_MAX - GRASS_MIN) + gr.randf() - 0.5) * share)
	var quarter := gr.randi() % 4
	for j in cnt:
		var qk: int = [0, 3, 1, 2][(quarter + j) % 4]
		var gx := (x + 0.5 * (qk % 2) + gr.randf() * 0.5) * C
		var gz := (y + 0.5 * (qk / 2) + gr.randf() * 0.5) * C
		var s := 0.85 + gr.randf() * 0.35
		var tall := 0.55 + dens * 0.55 + gr.randf() * 0.3
		_add(bk, "grass", Vector3(gx, wd.ground_y(gx, gz) - 0.03, gz), _bs(s, tall, s, gr.randf() * TAU), Color.WHITE, _ground_tint(gx, gz))
	var px := x * C + gr.randf() * C
	var pz := y * C + gr.randf() * C
	var q := gr.randf()
	if dens < 0.35:
		if q < 0.4:
			var cs := 0.7 + gr.randf() * 0.5
			_addk(bk, "clover%d" % (gr.randi() % 2), Vector3(px, wd.ground_y(px, pz) - 0.02, pz), _bs(cs, cs, cs, gr.randf() * TAU))
		elif q < 0.5:
			_addk(bk, "pebble%d" % (gr.randi() % 5), Vector3(px, wd.ground_y(px, pz) - 0.02, pz), _bs(0.7, 0.7, 0.7, gr.randf() * TAU))
	elif q < 0.05:
		_addk(bk, "fern%d" % (gr.randi() % 5), Vector3(px, wd.ground_y(px, pz) - 0.03, pz), _bs(0.8, 0.8, 0.8, gr.randf() * TAU))
	# flowers: drifts of one colour where a second noise is high, the odd stray elsewhere
	var fnz: float = wd.vn(x * 0.21 + 11.0, y * 0.21 - 5.0)
	var fcount := (1 + gr.randi() % 3) if fnz > 0.7 else (1 if gr.randf() < 0.03 else 0)
	var fcol: Color = flower_cols[int(wd.vn(x * 0.05 + 40.0, y * 0.05) * 9.0) % flower_cols.size()]
	for fi in fcount:
		var fx := x * C + gr.randf() * C
		var fz := y * C + gr.randf() * C
		_add(bk, "flower", Vector3(fx, wd.ground_y(fx, fz) - 0.02, fz), _bs(0.8 + gr.randf() * 0.4, 0.8 + gr.randf() * 0.4, 0.8 + gr.randf() * 0.4, gr.randf() * TAU), Color.WHITE, fcol.srgb_to_linear())
	if fcount > 0 and gr.randf() < 0.35 and veg_meshes.has("petal0"):
		_addk(bk, "petal%d" % (gr.randi() % 5), Vector3(px, wd.ground_y(px, pz) + 0.005, pz), _bs(1, 1, 1, gr.randf() * TAU))


## A few thin fallen sticks lying on the ground, made in code (vertex coloured bark).
func _twig_mesh(seed_v: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var a := rng.randf() * TAU
		var p0 := Vector3(rng.randf_range(-0.2, 0.2), 0.02, rng.randf_range(-0.2, 0.2))
		var dir := Vector3(cos(a), 0.0, sin(a))
		var ln := rng.randf_range(0.35, 0.7)
		var rad := rng.randf_range(0.012, 0.022)
		var col := Color(0.36, 0.26, 0.17).lerp(Color(0.52, 0.42, 0.3), rng.randf())
		_stick(st, p0, p0 + dir * ln + Vector3(0, 0.01, 0), rad, col)
		# one side shoot
		var bp := p0 + dir * ln * rng.randf_range(0.3, 0.6)
		var bd := dir.rotated(Vector3.UP, rng.randf_range(0.5, 0.9) * (1.0 if rng.randf() < 0.5 else -1.0))
		_stick(st, bp, bp + bd * ln * 0.35, rad * 0.6, col)
	st.generate_normals()
	return st.commit()


func _stick(st: SurfaceTool, a: Vector3, b: Vector3, r: float, col: Color) -> void:
	var d := (b - a).normalized()
	var u := d.cross(Vector3.UP).normalized()
	var v := u.cross(d).normalized()
	var ring := 5
	for k in ring:
		var t0 := TAU * float(k) / ring
		var t1 := TAU * float(k + 1) / ring
		var o0 := (u * cos(t0) + v * sin(t0)) * r
		var o1 := (u * cos(t1) + v * sin(t1)) * r
		st.set_color(col)
		for q in [a + o0, b + o0 * 0.6, b + o1 * 0.6, a + o0, b + o1 * 0.6, a + o1]:
			st.add_vertex(q)


## A small scatter of fallen leaves lying flat, browns and dull greens (autumn = reds and golds).
func _litter_mesh(seed_v: int, autumn: bool) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := [Color(0.45, 0.33, 0.18), Color(0.55, 0.42, 0.22), Color(0.4, 0.42, 0.2), Color(0.6, 0.5, 0.28)]
	if autumn:
		cols = [Color(0.72, 0.36, 0.14), Color(0.8, 0.55, 0.18), Color(0.6, 0.25, 0.12), Color(0.55, 0.42, 0.2)]
	for i in 9:
		var c := Vector3(rng.randf_range(-0.45, 0.45), 0.012 + i * 0.002, rng.randf_range(-0.45, 0.45))
		var a := rng.randf() * TAU
		var f := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.06, 0.1)
		var sd := Vector3(-sin(a), 0, cos(a)) * rng.randf_range(0.03, 0.05)
		var tilt := Vector3(0, rng.randf_range(-0.01, 0.015), 0)
		var col: Color = cols[rng.randi() % cols.size()]
		st.set_color(col)
		for q in [c - f, c + sd, c + f + tilt, c - f, c + f + tilt, c - sd]:
			st.set_normal(Vector3.UP)
			st.add_vertex(q)
	return st.commit()


## The turn that lays a boulder of size a along the slope it stands on, so no side hangs in the air.
func _lie(x: float, z: float, a: float) -> Basis:
	var up := Vector3(wd.ground_y(x - a, z) - wd.ground_y(x + a, z), 2.0 * a, wd.ground_y(x, z - a) - wd.ground_y(x, z + a)).normalized()
	return Basis(Quaternion(Vector3.UP, up))


## The height to stand it at: on the slope _lie() found, or lower where the ground dips under its rim.
func _seat(x: float, z: float, a: float) -> float:
	var y: float = wd.ground_y(x, z)
	var sx: float = (wd.ground_y(x + a, z) - wd.ground_y(x - a, z)) / (2.0 * a)
	var sz: float = (wd.ground_y(x, z + a) - wd.ground_y(x, z - a)) / (2.0 * a)
	var dip := 0.0
	for k in 8:
		var d := Vector2.from_angle(k * PI / 4.0) * a
		dip = maxf(dip, y + sx * d.x + sz * d.y - wd.ground_y(x + d.x, z + d.y))
	return y - dip


## Adds a nature-kit piece only when that kind was loaded (the kit is optional).
func _addk(bk: Dictionary, kind: String, pos: Vector3, bas: Basis, custom: Color = Color(1, 1, 1, 1)) -> void:
	if veg_meshes.has(kind):
		_add(bk, kind, pos, bas, Color.WHITE, custom)


## A tree kind with variant n when it was loaded, else one of the first few.
func _have(grp: String, n: int, base_n: int) -> String:
	var k := "%s%d" % [grp, n]
	return k if veg_meshes.has(k) else "%s%d" % [grp, n % base_n]


func _flush(bk: Dictionary) -> void:
	for key in bk:
		var e: Array = bk[key]
		var kind: String = e[0]
		var xf: Array = e[1]
		var cs: Array = e[2]
		var cu: Array = e[3]
		var custom := not (kind.begins_with("rock") or kind.begins_with("smallrock") or kind == "reed" or kind == "lily" or kind == "crenel" or kind.begins_with("twig") or kind.begins_with("litter"))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = custom
		mm.mesh = veg_meshes[kind]
		mm.instance_count = xf.size()
		var center := Vector3.ZERO
		var real: Dictionary = veg_real.get(kind, {})
		if not real.is_empty():
			var rs: float = real["scale"]
			var lift: float = real["lift"]
			for i in xf.size():
				var t0: Transform3D = xf[i]
				xf[i] = Transform3D(t0.basis * Basis.from_scale(Vector3.ONE * rs), t0.origin + Vector3(0, lift * t0.basis.y.length(), 0))
		for t in xf:
			center += t.origin
		center /= float(maxi(1, xf.size()))
		for i in xf.size():
			var t2: Transform3D = xf[i]
			mm.set_instance_transform(i, Transform3D(t2.basis, t2.origin - center))
			mm.set_instance_color(i, cs[i])
			if custom:
				mm.set_instance_custom_data(i, cu[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.position = center
		var small: bool = SMALL_KINDS.has(kind.rstrip("0123456789"))
		if not real.is_empty():
			pass  # real meshes keep their own materials
		elif kind == "grass":
			mmi.material_override = grass_mat
		elif kind == "crenel":
			mmi.material_override = stone
		elif custom:
			mmi.material_override = foliage_mat
		else:
			mmi.material_override = plain_vc
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if small else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root.add_child(mmi)
		if far_trees != null:
			far_trees.add(mmi, kind, xf, Vector2i(int(center.x / CHUNK), int(center.z / CHUNK)))
		# world transforms kept for tests (headless runs can't read a MultiMesh back)
		veg_nodes.append({"node": mmi, "kind": kind, "xf": xf if kind.begins_with("rock") else []})


# ---------------- small props ----------------
func banner(x: float, y: float, z: float, ry: float, s: float = 1.0) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(1.2 * s, 2.4 * s)
	return part(root, q, banner_mat, Vector3(x, y, z), Vector3(0, ry, 0))


func flag_pole(x: float, z: float, h: float = 7.0) -> void:
	var gy: float = wd.ground_y(x, z)
	part(root, cyl(0.08, 0.1, h, 6), wood, Vector3(x, gy + h / 2.0, z))
	var f := banner(x + 0.65, gy + h - 1.4, z, 0.0)
	flags.append(f)


func torch(x: float, y: float, z: float, with_light: bool) -> void:
	part(root, box(0.12, 0.6, 0.12), darkw, Vector3(x, y, z), Vector3.ZERO, Vector3.ONE, false)
	var f := part(root, cyl(0.0, 0.14, 0.35, 6), flame_mat, Vector3(x, y + 0.45, z), Vector3.ZERO, Vector3.ONE, false)
	flames.append(f)
	if with_light:
		var l := OmniLight3D.new()
		l.light_color = Color("#ffa040")
		l.omni_range = 18.0
		l.omni_attenuation = 0.75
		l.light_energy = 0.0
		l.position = Vector3(x, y + 0.8, z)
		root.add_child(l)
		torch_lights.append(l)


func tw(x: float, y: float) -> Vector3:
	return wd.tw(x, y)


# ---------------- Fort Aldmere ----------------
## The south gate: a stone gatehouse filling the gap between the two small towers, with a round
## arch over the road, a raised portcullis tucked up inside the arch, crenels on top, banners
## and torches on its face. Everything sits on wall tiles, so the road through stays clear.
func _gatehouse(gx: float, gz: float, base: float, wh: float, gl: float, gr: float) -> void:
	var gy: float = wd.fort_y
	var top := base + wh + 1.5
	var dep := 3.8
	var half_open := 3.0          # the road through is 6 m wide (tiles 74 to 76)
	var spring := gy + 1.7        # where the arch starts to curve
	var R := half_open
	# Piers either side of the arch, out to the wall ends.
	var lw := (gx - half_open) - (gl + 0.6)
	var rw := (gr - 0.6) - (gx + half_open)
	part(root, box(lw, top - base, dep), stone, Vector3(gl + 0.6 + lw / 2.0, base + (top - base) / 2.0, gz))
	part(root, box(rw, top - base, dep), stone, Vector3(gx + half_open + rw / 2.0, base + (top - base) / 2.0, gz))
	# Collide on the drawn piers, not the wall tiles, which stick out past them beside the towers and
	# stop short of them beside the road.
	var row := int(floor(gz / C))
	_soften_rect(int(floor(gl / C)), row - 1, int(floor((gx - half_open) / C)) - 1, row + 1)
	_soften_rect(int(floor((gx + half_open) / C)), row - 1, int(floor(gr / C)), row + 1)
	wd.add_shape(1, gl + 0.6 + lw / 2.0, gz, lw / 2.0, dep / 2.0)
	wd.add_shape(1, gx + half_open + rw / 2.0, gz, rw / 2.0, dep / 2.0)
	# Wall above the arch crown, and the corners between the curve and the piers.
	var crown := spring + R
	part(root, box(half_open * 2.0, top - crown, dep), stone, Vector3(gx, crown + (top - crown) / 2.0, gz))
	var strips := 14
	for i in strips:
		var x0 := -R + (2.0 * R) * float(i) / strips
		var x1 := x0 + (2.0 * R) / strips
		var xm := maxf(absf(x0), absf(x1))
		var y_in := spring + sqrt(maxf(0.0, R * R - xm * xm))
		if crown - y_in > 0.02:
			part(root, box(x1 - x0 + 0.02, crown - y_in + 0.02, dep), stone, Vector3(gx + (x0 + x1) / 2.0, (y_in + crown) / 2.0, gz))
	# Arch stones round the opening, standing a little proud of both faces.
	var ring := 15
	for i in ring + 1:
		var a := PI * float(i) / ring
		var px := gx + cos(a) * (R + 0.25)
		var py := spring + sin(a) * (R + 0.25)
		part(root, box(0.62, 0.5, dep + 0.3), stone_d, Vector3(px, py, gz), Vector3(0, 0, a - PI / 2.0))
	# Plinths and a keystone.
	for sx in [-1.0, 1.0]:
		part(root, box(0.8, 0.4, dep + 0.3), stone_d, Vector3(gx + sx * (R + 0.25), spring - 0.1, gz))
	part(root, box(0.8, 0.9, dep + 0.5), stone_d, Vector3(gx, crown + 0.35, gz))
	# The portcullis, raised: its spiked lower edge shows just inside the arch.
	var iron := mat("#2b2b2e", "", 0.5)
	var pz := gz + 0.6
	for i in range(-5, 6):
		var bx := gx + i * 0.5
		var dx := absf(bx - gx)
		if dx > R - 0.25:
			continue
		var y_b := spring + sqrt(maxf(0.0, R * R - dx * dx)) - 0.55
		part(root, box(0.09, crown + 1.0 - y_b, 0.09), iron, Vector3(bx, (y_b + crown + 1.0) / 2.0, pz))
		part(root, cyl(0.0, 0.07, 0.22, 4), iron, Vector3(bx, y_b - 0.1, pz), Vector3(PI, 0, 0))
	part(root, box(2.0 * R - 0.4, 0.09, 0.12), iron, Vector3(gx, crown - 0.15, pz))
	# Crenels along the gatehouse top, front and back.
	var cren := {}
	var n := int((gr - gl) / 1.6)
	for i in range(n + 1):
		var cx := lerpf(gl + 0.4, gr - 0.4, float(i) / maxf(1.0, n))
		for o in [-dep / 2.0 + 0.2, dep / 2.0 - 0.2]:
			_add(cren, "crenel", Vector3(cx, top + 0.35, gz + o), Basis(), Color("#9a958b"))
	_flush(cren)
	# Banners hang flat on the piers' outer faces; torches by the arch.
	banner(gx - half_open - lw / 2.0, gy + 4.6, gz + dep / 2.0 + 0.03, 0.0, 0.9)
	banner(gx + half_open + rw / 2.0, gy + 4.6, gz + dep / 2.0 + 0.03, 0.0, 0.9)
	torch(gx - R - 0.75, gy + 2.3, gz + dep / 2.0 + 0.2, true)
	torch(gx + R + 0.75, gy + 2.3, gz + dep / 2.0 + 0.2, true)


func _bmin(b: Dictionary) -> float:
	var m := 1e9
	for y in range(int(b["y"]), int(b["y"]) + int(b["h"])):
		for x in range(int(b["x"]), int(b["x"]) + int(b["w"])):
			m = minf(m, wd.cell_h[y * W + x])
	return m


func _buildings() -> void:
	for b in wd.d["buildings"]:
		var kind: String = b["kind"]
		if kind == "barn":
			_red_barn(b)
			continue
		if kind == "keep" and bool(b.get("interior", false)) and _kit_mesh("Wall_UnevenBrick_Straight") != null:
			kb.keep_hall(b)
			continue
		if kind == "cabin":
			# Ranger Maeve's Hunter's Lodge: a full log cabin and yard (hunters_lodge.gd).
			var lodge = preload("res://scripts/hunters_lodge.gd").new()
			lodge.setup(self)
			if lodge.build(b):
				continue
		if kind in ["farmhouse", "barracks", "chapel", "smithy", "bank"] and _kit_building(b, kind):
			if kind == "smithy":
				_smithy_yard(b)
			elif kind == "bank":
				fort.bank(b, _bmin(b) + 0.02)
			continue
		var w := float(b["w"]) * C
		var dd := float(b["h"]) * C
		var cx := float(b["x"]) * C + w / 2.0
		var cz := float(b["y"]) * C + dd / 2.0
		var gy := _bmin(b) - 0.4
		var g := Node3D.new()
		g.position = Vector3(cx, gy, cz)
		root.add_child(g)
		if kind == "keep":
			part(g, box(w - 0.4, 12.0, dd - 0.4), stone, Vector3(0, 6, 0))
			var cr := {}
			for i in int(w / 1.6):
				for sz in [-1.0, 1.0]:
					_add(cr, "crenel", Vector3(cx - w / 2.0 + 0.9 + i * 1.6, gy + 12.4, cz + sz * (dd / 2.0 - 0.6)), Basis(), Color("#9a958b"))
			_flush(cr)
			part(g, cyl(2.4, 2.6, 17.0, 28), stone, Vector3(w / 2.0 - 2.4, 8.5, -dd / 2.0 + 2.4))
			part(g, cyl(0.0, 3.0, 4.5, 28), roof_b, Vector3(w / 2.0 - 2.4, 19.2, -dd / 2.0 + 2.4))
			part(g, cyl(0.07, 0.07, 4.0, 5), wood, Vector3(w / 2.0 - 2.4, 23.0, -dd / 2.0 + 2.4))
			flags.append(banner(cx + w / 2.0 - 2.4 + 0.9, gy + 23.4, cz - dd / 2.0 + 2.4, 0.0, 0.9))
			part(g, box(3.0, 4.0, 0.4), darkw, Vector3(0, 2, dd / 2.0 - 0.1))
			part(g, box(3.6, 0.5, 0.6), stone_d, Vector3(0, 4.2, dd / 2.0))
			for sx in [-1.0, 1.0]:
				banner(cx + sx * 3.4, gy + 5.5, cz + dd / 2.0 + 0.02, 0.0, 1.2)
			for i in 5:
				part(g, box(0.6, 1.2, 0.1), mat("#e8c070", "#6a4a10"), Vector3(-w / 2.0 + 2.0 + i * (w - 4.0) / 4.0, 8.0, dd / 2.0 - 0.15), Vector3.ZERO, Vector3.ONE, false)
			torch(cx - 2.2, gy + 3.0, cz + dd / 2.0 + 0.3, true)
			torch(cx + 2.2, gy + 3.0, cz + dd / 2.0 + 0.3, false)
		elif kind == "stable":
			var wall_height := 2.8
			var eave_y := 3.25
			var ridge_y := 5.4
			var half_run := w / 2.0 + 0.4
			var roof_angle := atan2(ridge_y - eave_y, half_run)
			var roof_length := Vector2(half_run, ridge_y - eave_y).length()
			var stable_floor: Material = art.paint("#8b7047", 3, 2.0, 0.95)
			part(g, box(w - 0.4, 0.1, dd - 0.4), stable_floor, Vector3(0, 0.45, 0), Vector3.ZERO, Vector3.ONE, false)
			for sx in [-1.0, 1.0]:
				part(g, box(0.18, wall_height + 0.12, dd), planks, Vector3(sx * (w / 2.0 - 0.09), 0.46 + wall_height / 2.0, 0))
			part(g, box(w, wall_height + 0.12, 0.18), planks, Vector3(0, 0.46 + wall_height / 2.0, -dd / 2.0 + 0.09))
			# the boarded gable, from the back wall up to the underside of the roof
			var gable := PrismMesh.new()
			gable.size = Vector3(w, 2.02, 0.18)
			part(g, gable, planks, Vector3(0, 0.52 + wall_height + 1.01, -dd / 2.0 + 0.09))
			for sz in [-1.0, 0.0, 1.0]:
				for sx in [-1.0, 1.0]:
					part(g, box(0.24, 3.7, 0.24), wood, Vector3(sx * (w / 2.0 - 0.12), 2.25, sz * (dd / 2.0 - 0.12)))
			_stalls(g, w, dd, wood)
			part(g, box(0.28, 0.26, dd + 0.8), wood, Vector3(0, ridge_y - 0.08, 0))
			for sx in [-1.0, 1.0]:
				part(g, box(roof_length, 0.24, dd + 0.9), roof_r,
					Vector3(sx * half_run / 2.0, (ridge_y + eave_y) / 2.0, 0),
					Vector3(0, 0, -sx * roof_angle))
				part(g, box(0.2, 0.22, dd + 0.9), wood,
					Vector3(sx * (w / 2.0 + 0.2), eave_y, 0))
				part(g, Hay.square_bale(Vector3(1.15, 0.7, 0.8), 3 + int(sx)), Hay.material(), Vector3(sx * 3.35, 0.75, -dd / 2.0 + 1.4))
				wd.add_shape(1, cx + sx * 3.35, cz - dd / 2.0 + 1.4, 0.575, 0.4, 0.0, gy + 1.1)
			for i in 2:
				var sx := -1.0 if i == 0 else 1.0
				var horse: Dictionary = assets.make_animal("horse", {"variant": i, "scale": 0.88}) if assets != null else {}
				if not horse.is_empty():
					var horse_root: Node3D = horse["root"]
					horse_root.name = "StableHorse_%d" % (i + 1)
					horse_root.position = Vector3(sx * 2.45, 0.5, -1.6)
					g.add_child(horse_root)
					stalled.append(horse_root)
					wd.add_shape(1, cx + sx * 2.45, cz - 1.6, 0.35, 1.0)
		else:
			var wallh := 4.0 if kind == "mill" else (4.8 if kind == "barn" else 3.2)
			var log_wall := kind == "cabin" or kind == "mill" or kind == "barn"
			var wm: Material = planks if log_wall else (stone_d if kind == "smithy" else plaster)
			part(g, box(w - 0.2, wallh, dd - 0.2), wm, Vector3(0, wallh / 2.0, 0))
			if not log_wall:
				for sx in [-1.0, 1.0]:
					for sz in [-1.0, 1.0]:
						part(g, box(0.28, wallh, 0.28), wood, Vector3(sx * (w / 2.0 - 0.15), wallh / 2.0, sz * (dd / 2.0 - 0.15)))
			var rr := maxf(w, dd) * 0.72
			var roof_m: Material = roof_b if (kind == "chapel" or kind == "barracks") else roof_r
			part(g, cyl(0.0, rr, 3.4 if kind == "chapel" else 2.6, 4), roof_m, Vector3(0, wallh + 1.3, 0), Vector3(0, PI / 4.0, 0), Vector3((w + 0.8) / (rr * 1.414), 1, (dd + 0.8) / (rr * 1.414)))
			var door := Vector3(0, dd / 2.0, 0)
			if kind == "barracks" or kind == "chapel":
				door = Vector3(w / 2.0, 0, PI / 2.0)
			elif kind == "smithy" or kind == "mill":
				door = Vector3(-w / 2.0, 0, -PI / 2.0)
			if kind == "barn":
				part(g, box(3.2, 3.4, 0.14), darkw, Vector3(0, 1.7, dd / 2.0))
				for sx2 in [-1.0, 1.0]:
					part(g, box(2.0, 0.18, 0.06), wood, Vector3(sx2 * 0.8, 1.7, dd / 2.0 + 0.09), Vector3(0, 0, sx2 * 1.0))
				part(g, box(1.2, 1.0, 0.12), darkw, Vector3(0, wallh + 0.6, dd / 2.0 + 0.3))
			else:
				part(g, box(1.1, 2.0, 0.12), darkw, Vector3(door.x, 1.0, door.y), Vector3(0, door.z, 0))
			var winm := mat("#ffd98a", "#5a3a10")
			for s in [-1.0, 1.0]:
				var wp := Vector3(s * w * 0.3, 1.9, dd / 2.0)
				if door.z != 0.0:
					wp = Vector3(door.x, 1.9, s * dd * 0.3)
				part(g, box(0.7, 0.6, 0.1), winm, wp, Vector3(0, door.z, 0), Vector3.ONE, false)
			if kind == "smithy":
				part(g, box(0.9, 2.8, 0.9), mat("#5a5550"), Vector3(w / 2.0 - 0.8, wallh + 1.6, -dd / 2.0 + 0.8))
				part(g, box(0.8, 0.6, 0.4), mat("#333333"), Vector3(-w / 2.0 - 1.4, 0.8, 0))
				part(g, box(1.4, 1.0, 1.4), mat("#5a5550"), Vector3(-w / 2.0 - 1.4, 0.5, 1.8))
				var em := StandardMaterial3D.new()
				em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				em.albedo_color = Color("#ff7a2a")
				part(g, box(0.9, 0.2, 0.9), em, Vector3(-w / 2.0 - 1.4, 1.05, 1.8), Vector3.ZERO, Vector3.ONE, false)
			if kind == "chapel":
				part(g, box(1.6, 7.0, 1.6), plaster, Vector3(-w / 2.0 + 1.0, 3.5, -dd / 2.0 + 1.0))
				part(g, cyl(0.0, 1.3, 2.8, 4), roof_b, Vector3(-w / 2.0 + 1.0, 8.4, -dd / 2.0 + 1.0), Vector3(0, PI / 4.0, 0))
			if kind == "cabin":
				for s in [-1.0, 1.0]:
					part(g, box(0.08, 0.8, 0.08), mat("#d8c8a8"), Vector3(s * 0.4, wallh - 0.3, dd / 2.0 + 0.1), Vector3(0, 0, s * 0.6))
			if kind == "mill":
				# A stone footing that runs into the ground, so the mill sits on the slope (Nick, Dec 18).
				part(g, box(w + 0.6, 3.2, dd + 0.6), stone_d, Vector3(0, -1.3, 0))
				# The wheel hangs on an axle from the wall to a stone pier, clear of the door.
				var wz := -dd / 2.0 + 2.65
				var wheel := Node3D.new()
				wheel.position = Vector3(-w / 2.0 - 0.75, 2.3, wz)
				g.add_child(wheel)
				for i in 8:
					part(wheel, box(0.3, 4.2, 0.22), wood, Vector3.ZERO, Vector3(i * PI / 8.0, 0, 0))
				for i in 16:
					var ang := i * TAU / 16.0
					part(wheel, box(0.5, 0.12, 0.85), wood, Vector3(0, cos(ang) * 1.95, sin(ang) * 1.95), Vector3(-ang, 0, 0))
				part(wheel, cyl(0.35, 0.35, 0.5, 10), darkw, Vector3.ZERO, Vector3(0, 0, PI / 2.0))
				mills.append(wheel)
				part(g, cyl(0.16, 0.16, 1.9, 8), darkw, Vector3(-w / 2.0 - 0.85, 2.3, wz), Vector3(0, 0, PI / 2.0))
				part(g, box(0.7, 4.0, 0.9), stone_d, Vector3(-w / 2.0 - 1.55, 0.3, wz))


## Aldmere Farmstead: rail fences on the pen and coop, ploughed rows with crops, hay bales and a
## water trough. The fence tiles themselves are set in world_data.gd.
func _farm() -> void:
	var fm: Dictionary = wd.d.get("farm", {})
	if fm.is_empty():
		return
	var wood_m: Material = mat("#7a5a3a")
	for key in ["pen", "coop"]:
		var r: Dictionary = fm[key]
		var gate: Array = r["gate"]
		# The fences block along their rails, not as 2 m bands of tiles.
		_soften_rect(int(r["x0"]), int(r["y0"]), int(r["x1"]), int(r["y0"]))
		_soften_rect(int(r["x0"]), int(r["y1"]), int(r["x1"]), int(r["y1"]))
		_soften_rect(int(r["x0"]), int(r["y0"]), int(r["x0"]), int(r["y1"]))
		_soften_rect(int(r["x1"]), int(r["y0"]), int(r["x1"]), int(r["y1"]))
		var pts: Array = []
		for x in range(int(r["x0"]), int(r["x1"])):
			pts.append([Vector2(x, r["y0"]), Vector2(x + 1, r["y0"])])
			if not (x == int(gate[0]) and int(r["y1"]) == int(gate[1])) and not (x + 1 == int(gate[0]) and int(r["y1"]) == int(gate[1])):
				pts.append([Vector2(x, r["y1"]), Vector2(x + 1, r["y1"])])
		for y in range(int(r["y0"]), int(r["y1"])):
			pts.append([Vector2(r["x0"], y), Vector2(r["x0"], y + 1)])
			pts.append([Vector2(r["x1"], y), Vector2(r["x1"], y + 1)])
		var low: bool = key == "coop"
		if _farm_mesh("fence_wood") != null:
			for seg in pts:
				var a2 := tw(seg[0].x + 0.5, seg[0].y + 0.5)
				var b2 := tw(seg[1].x + 0.5, seg[1].y + 0.5)
				var dv := b2 - a2
				var yaw2 := atan2(-dv.z, dv.x)
				for k2 in 2:
					var p2 := a2.lerp(b2, k2 * 0.5)
					_solid(_farm_prop("fence_wood", Vector3(p2.x, wd.ground_y(p2.x, p2.z), p2.z), yaw2, 0.0, Vector3(C / 2.0, 1.0, 1.0)))
			for c in [Vector2(r["x1"], r["y1"]), Vector2(r["gate"][0], r["gate"][1]), Vector2(float(r["gate"][0]) + 1.0, r["gate"][1])]:
				var q2 := tw(c.x + 0.5, c.y + 0.5)
				_solid(_farm_prop("fence_wood_end", Vector3(q2.x, wd.ground_y(q2.x, q2.z), q2.z), 0.0))
			pts = []
		for seg in pts:
			var a := tw(seg[0].x + 0.5, seg[0].y + 0.5)
			var b := tw(seg[1].x + 0.5, seg[1].y + 0.5)
			var mid := (a + b) / 2.0
			var ln := a.distance_to(b)
			var yaw := atan2(b.x - a.x, b.z - a.z)
			_solid(part(root, box(0.16, 1.3 if not low else 1.0, 0.16), wood_m, Vector3(a.x, a.y + 0.55, a.z)))
			for ry in ([0.45, 0.95] if not low else [0.3, 0.6, 0.85]):
				var rail := part(root, box(0.08, 0.12, ln), wood_m, Vector3(mid.x, (a.y + b.y) / 2.0 + ry, mid.z), Vector3(0, yaw, 0))
				if ry > 0.5:
					_solid(rail)
		# corner posts on the far ends
		for c in ([] if _farm_mesh("fence_wood") != null else  [Vector2(r["x1"], r["y1"]), Vector2(r["x1"], r["y0"]), Vector2(r["x0"], r["y1"])]):
			var q := tw(c.x + 0.5, c.y + 0.5)
			_solid(part(root, box(0.16, 1.3 if not low else 1.0, 0.16), wood_m, Vector3(q.x, q.y + 0.55, q.z)))
		if low:
			var cp := tw(float(r["x0"]) + 1.5, float(r["y0"]) + 1.5)
			_solid(part(root, box(2.2, 1.4, 1.6), planks, Vector3(cp.x, cp.y + 0.7, cp.z)))
			part(root, box(2.6, 0.15, 2.0), roof_r, Vector3(cp.x, cp.y + 1.5, cp.z), Vector3(0.25, 0, 0))
	# Ploughed field: dark brown dug-soil ridges with furrows between and rows of young
	# leafy crops on them, as in Nick's field picture (Dec 17: the farmland should be
	# brown, dug dirt).
	var fd: Dictionary = fm["field"]
	var soil: Material = tex_mat("#4e3524", 14.0, 0.6, 0.7)
	if assets != null and assets.has_tex("path"):
		soil = assets.surface_mat("path", Color("#8a6446"))
	var crop := mat("#5f8a32")
	var bk := {}
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 77
	var plant := ""
	for k in ["fern1", "fern0", "clover1", "clover0"]:
		if veg_meshes.has(k):
			plant = k
			break
	var x0 := float(fd["x0"])
	var x1 := float(fd["x1"]) + 1.0
	var y := float(fd["y0"]) + 0.3
	var row := 0
	while y < float(fd["y1"]) + 0.9:
		var a := tw(x0, y)
		var b := tw(x1, y)
		# A rounded ridge: flattened cylinders lying along the row, one per metre or so of field,
		# each sitting on the ground under it so none floats where the field slopes.
		var nseg := maxi(1, int(ceil((b.x - a.x) / 2.0)))
		var sl := (b.x - a.x) / nseg
		for si in nseg:
			var sx := a.x + sl * (si + 0.5)
			var sgy: float = wd.ground_y(sx, a.z)
			var sgy2: float = minf(wd.ground_y(sx - sl / 2.0, a.z), wd.ground_y(sx + sl / 2.0, a.z))
			part(root, cyl(0.42, 0.42, sl + 0.06, 10), soil, Vector3(sx, minf(sgy, sgy2 + 0.05) - 0.04, a.z), Vector3(0, 0, PI / 2.0), Vector3(0.5, 1.0, 1.0))
		# Patches left bare near the far end, as if still being planted.
		var bare_from := x1 - rng2.randf_range(0.0, 4.0)
		var x := x0 + 0.35
		while x < bare_from - 0.3:
			var p := tw(x, y)
			if plant != "":
				var sc := rng2.randf_range(0.6, 0.95) if plant.begins_with("fern") else rng2.randf_range(0.9, 1.2)
				_add(bk, plant, Vector3(p.x, p.y + 0.14, p.z), Basis(Vector3.UP, rng2.randf() * TAU).scaled(Vector3.ONE * sc), Color(0.9, 1.2, 0.7))
			else:
				part(root, cyl(0.03, 0.05, 0.25, 5), crop, Vector3(p.x, p.y + 0.35, p.z))
			x += rng2.randf_range(0.24, 0.34)
		y += 0.5
		row += 1
	_flush(bk)
	# The dead tree Pell Ashby is felling: [tile x, tile y, the way he faces in degrees], as in npcs.json.
	var wc: Array = fm.get("woodcutting", [])
	if wc.size() == 3:
		var stand := tw(float(wc[0]), float(wc[1]))
		stand.y = wd.ground_y(stand.x, stand.z)
		preload("res://scripts/woodcutting.gd").new().build(self, stand, deg_to_rad(float(wc[2])))
	# Hay bales and a trough
	if fm.has("windmill"):
		_soften_rect(int(fm["windmill"][0]) - 1, int(fm["windmill"][1]) - 1, int(fm["windmill"][0]) + 1, int(fm["windmill"][1]) + 1)
		_windmill(fm["windmill"])
	if fm.has("well"):
		wd.soften(int(fm["well"][0]), int(fm["well"][1]))
		_well(fm["well"])
	for h in fm.get("hay", []):
		var q := tw(float(h[0]) + 0.5, float(h[1]) + 0.5)
		wd.soften(int(h[0]), int(h[1]))
		_solid(part(root, Hay.round_bale(0.75, 1.3), Hay.material(), Vector3(q.x, q.y + 0.70, q.z), Vector3(0, deg_to_rad(float(h[2])), 0)))
	var tr: Array = fm.get("trough", [])
	# Clutter from the prop pack: [name, tile x, tile y, turn in degrees]
	var placed_trough := false
	for c in fm.get("props", []):
		var q3 := tw(float(c[1]) + 0.5, float(c[2]) + 0.5)
		var fp := _farm_prop(str(c[0]), Vector3(q3.x, wd.ground_y(q3.x, q3.z), q3.z), deg_to_rad(float(c[3])))
		_solid(fp)
		if fp != null and str(c[0]) == "water_trough":
			placed_trough = true
	if tr.size() == 2 and not placed_trough:
		var q := tw(float(tr[0]) + 0.5, float(tr[1]) + 0.5)
		_solid(part(root, box(2.4, 0.6, 0.8), wood_m, Vector3(q.x, q.y + 0.3, q.z)))
		part(root, box(2.2, 0.05, 0.6), mat("#4a6a7a", "", 0.2), Vector3(q.x, q.y + 0.58, q.z), Vector3.ZERO, Vector3.ONE, false)


## A farm prop from assets/props/farm (mdvl_props_<name>_01.glb), at its own size in metres.
func _farm_mesh(nm: String):
	if assets == null:
		return null
	var path := "res://assets/props/farm/mdvl_props_" + nm + "_01.glb"
	if not ResourceLoader.exists(path):
		return null
	var r: Dictionary = assets.static_mesh(path)
	return r.get("mesh", null)


## A flat shape (points in x, y) as a two-sided mesh, for gable ends.
func _flat(pts: PackedVector2Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1, pts.size() - 1):
		for q in [pts[0], pts[i], pts[i + 1]]:
			st.set_normal(Vector3(0, 0, 1))
			st.add_vertex(Vector3(q.x, q.y, 0))
	return st.commit()


## A white X-braced panel (barn door, loft door or window) facing +z, centred on pos.
func _x_panel(g: Node3D, pos: Vector3, wd2: float, ht: float, ry: float, fill: Material, trim: Material) -> void:
	var p := Node3D.new()
	p.position = pos
	p.rotation.y = ry
	g.add_child(p)
	part(p, box(wd2, ht, 0.08), fill, Vector3.ZERO)
	var t := 0.16
	for sy in [-1.0, 1.0]:
		part(p, box(wd2 + t, t, 0.14), trim, Vector3(0, sy * ht / 2.0, 0.04))
		part(p, box(t, ht + t, 0.14), trim, Vector3(sy * wd2 / 2.0, 0, 0.04))
	var diag := sqrt(wd2 * wd2 + ht * ht)
	var ang := atan2(ht, wd2)
	for sa in [-1.0, 1.0]:
		part(p, box(diag - 0.1, t * 0.9, 0.1), trim, Vector3(0, 0, 0.06), Vector3(0, 0, sa * ang))


## A red gambrel-roofed barn with white trim and X-braced doors, as in Nick's farm picture.
func _red_barn(b: Dictionary) -> void:
	var w := float(b["w"]) * C
	var dd := float(b["h"]) * C
	var cx := float(b["x"]) * C + w / 2.0
	var cz := float(b["y"]) * C + dd / 2.0
	var g := Node3D.new()
	g.position = Vector3(cx, _bmin(b) - 0.2, cz)
	root.add_child(g)
	# Painted board siding, trim and shingles rather than flat colour.
	var red: Material = art.paint("#9c2420", 3, 1.0, 0.85)
	var red2: Material = art.paint_2s("#9c2420", 3, 1.0, 0.85)
	var white: Material = art.paint("#ece6da", 3, 2.0, 0.7)
	var shingle: Material = art.paint("#55504c", 2, 1.0, 0.85)
	var dark := mat("#2a1d16")
	var wh := 4.4
	part(g, box(w + 0.4, 0.6, dd + 0.4), stone_d, Vector3(0, 0.0, 0))
	part(g, box(w, wh, dd), red, Vector3(0, wh / 2.0, 0))
	# White corner posts and a band under the eaves.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			part(g, box(0.3, wh, 0.3), white, Vector3(sx * w / 2.0, wh / 2.0, sz * dd / 2.0))
	for sz in [-1.0, 1.0]:
		part(g, box(w + 0.3, 0.25, 0.3), white, Vector3(0, wh, sz * dd / 2.0))
	for sx in [-1.0, 1.0]:
		part(g, box(0.3, 0.25, dd + 0.3), white, Vector3(sx * w / 2.0, wh, 0))
	# Gambrel roof: steep lower slopes, shallow upper ones, ridge along z.
	var ov := 0.5
	var p0 := Vector2(w / 2.0 + ov, wh - 0.35)
	var p1 := Vector2(w * 0.3, wh + 2.5)
	var p2 := Vector2(0.0, wh + 3.6)
	for sx in [-1.0, 1.0]:
		for seg in [[p0, p1], [p1, p2]]:
			var a: Vector2 = seg[0]
			var c: Vector2 = seg[1]
			var mid := (a + c) / 2.0
			var ln := a.distance_to(c) + 0.12
			var ang := atan2(c.y - a.y, c.x - a.x)
			part(g, box(ln, 0.22, dd + 2.0 * ov), shingle, Vector3(sx * mid.x, mid.y, 0), Vector3(0, 0, sx * ang if sx > 0 else -ang + PI))
	# Red gable ends with white edging.
	var gp := PackedVector2Array([Vector2(-w / 2.0, wh), Vector2(w / 2.0, wh), Vector2(w * 0.3 - 0.15, wh + 2.4), Vector2(0, wh + 3.45), Vector2(-w * 0.3 + 0.15, wh + 2.4)])
	for sz in [-1.0, 1.0]:
		var mi := MeshInstance3D.new()
		mi.mesh = _flat(gp)
		mi.material_override = red2
		mi.position = Vector3(0, 0, sz * (dd / 2.0 + 0.01))
		g.add_child(mi)
		# Loft door with an X.
		_x_panel(g, Vector3(0, wh + 1.3, sz * (dd / 2.0 + 0.05)), 1.4, 1.5, 0.0 if sz > 0 else PI, red2, white)
	# Big X-braced double door on the south face, open dark doorway behind it.
	part(g, box(3.6, 3.4, 0.1), dark, Vector3(0, 1.7, dd / 2.0 + 0.02))
	for sx in [-1.0, 1.0]:
		_x_panel(g, Vector3(sx * 0.9, 1.7, dd / 2.0 + 0.08), 1.75, 3.3, 0.0, red2, white)
	part(g, box(4.0, 0.25, 0.2), white, Vector3(0, 3.5, dd / 2.0 + 0.08))
	# X windows along both long sides.
	for sx in [-1.0, 1.0]:
		for k in [-1.0, 1.0]:
			_x_panel(g, Vector3(sx * (w / 2.0 + 0.05), 2.3, k * dd * 0.27), 1.2, 1.2, sx * PI / 2.0, red2, white)
	# Hay stacked by the door, as in the picture.
	for i in 3:
		_solid(part(g, Hay.square_bale(Vector3(1.2, 0.6, 0.8), i), Hay.material(), Vector3(w / 2.0 + 1.4, 0.3 + i * 0.6, dd / 2.0 - 1.0 - 0.1 * i)))
		_solid(part(g, Hay.square_bale(Vector3(1.2, 0.6, 0.8), 10 + i), Hay.material(), Vector3(w / 2.0 + 1.4, 0.3 + i * 0.6, dd / 2.0 - 1.9)))
	var nkids := g.get_child_count()
	_kit_put(g, "Prop_Wagon", Vector3(-w / 2.0 - 2.0, 0.2, dd / 2.0 - 1.5), -0.2)
	if g.get_child_count() > nkids:
		_solid(g.get_child(nkids))


## A stone windmill with four turning sails facing the farm (south).
func _windmill(t: Array) -> void:
	var p := tw(float(t[0]), float(t[1]))
	var g := Node3D.new()
	g.position = Vector3(p.x, wd.ground_y(p.x, p.z) - 0.2, p.z)
	root.add_child(g)
	var wall: Material = stone if stone != null else tex_mat("#cfc6b4", 6.0, 0.3, 0.8)
	part(g, cyl(1.7, 2.4, 8.0, 10), wall, Vector3(0, 4.0, 0))
	part(g, cyl(0.0, 2.2, 2.6, 10), art.paint("#55504c", 2, 1.0, 0.85), Vector3(0, 9.3, 0))
	part(g, box(1.1, 2.0, 0.2), art.paint("#4a3020", 3, 1.0, 0.85), Vector3(0, 1.0, 2.25))
	part(g, box(0.7, 0.9, 0.15), mat("#2a1d16"), Vector3(0, 5.2, 1.95))
	var pivot := Node3D.new()
	pivot.position = Vector3(0, 7.6, 2.0)
	pivot.rotation.y = PI / 2.0
	g.add_child(pivot)
	var wheel := Node3D.new()
	pivot.add_child(wheel)
	var wood: Material = art.paint("#6a4a2e", 3, 2.0, 0.9)
	var sail: Material = art.paint_2s("#e2d8c0", 5, 2.0, 0.95)
	part(wheel, cyl(0.25, 0.25, 0.6, 10), wood, Vector3.ZERO, Vector3(0, 0, PI / 2.0))
	for i in 4:
		var arm := Node3D.new()
		arm.rotation.x = i * PI / 2.0
		wheel.add_child(arm)
		part(arm, box(0.12, 4.8, 0.16), wood, Vector3(-0.3, 2.5, 0))
		part(arm, box(0.06, 3.8, 1.0), sail, Vector3(-0.32, 2.9, 0.62))
	mills.append(wheel)
	_solid(g.get_child(0), 0)
	_solid(g.get_child(0), 0)


## A small stone well with a pitched roof.
func _well(t: Array) -> void:
	var p := tw(float(t[0]), float(t[1]))
	var g := Node3D.new()
	g.position = Vector3(p.x, wd.ground_y(p.x, p.z), p.z)
	root.add_child(g)
	_solid(part(g, cyl(0.85, 0.9, 0.9, 14), stone if stone != null else tex_mat("#b9b2a4", 6.0, 0.3, 0.8), Vector3(0, 0.45, 0)), 0)
	part(g, cyl(0.62, 0.62, 0.05, 14), mat("#1c2a33"), Vector3(0, 0.78, 0))
	var wood: Material = art.paint("#6a4a2e", 3, 4.0, 0.9)
	for sx in [-1.0, 1.0]:
		part(g, box(0.14, 1.9, 0.14), wood, Vector3(sx * 0.8, 1.3, 0))
	part(g, cyl(0.07, 0.07, 1.7, 8), wood, Vector3(0, 1.6, 0), Vector3(0, 0, PI / 2.0))
	var rf: Material = art.paint_2s("#5a6a78", 2, 1.0, 0.85)
	for sx in [-1.0, 1.0]:
		part(g, box(1.25, 0.08, 1.6), rf, Vector3(sx * 0.5, 2.45, 0), Vector3(0, 0, -sx * 0.6))


const KIT := "res://assets/buildings/village/"


## One piece of the Quaternius Medieval Village kit, or null when the kit isn't there.
func _kit_mesh(nm: String):
	var path := KIT + nm + ".gltf"
	if assets == null:
		return null
	if not ResourceLoader.exists(path) and not FileAccess.file_exists(path):
		return null
	var m = assets.static_mesh(path).get("mesh", null)
	if m != null and (nm.begins_with("Window_") or nm.begins_with("Door_")):
		return _no_glass(m)
	return m


var _unglazed := {}


## A kit window or door without its pane. The pane is nine tenths clear, and one see-through surface
## keeps the whole piece from being joined with its neighbours (static_merge.gd).
func _no_glass(m: Mesh) -> Mesh:
	if not _unglazed.has(m):
		var out := ArrayMesh.new()
		for i in m.get_surface_count():
			var sm := m.surface_get_material(i)
			if sm is BaseMaterial3D and (sm as BaseMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
				continue
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, m.surface_get_arrays(i))
			out.surface_set_material(out.get_surface_count() - 1, sm)
		_unglazed[m] = out if out.get_surface_count() > 0 else m
	return _unglazed[m]


func _kit_put(g: Node3D, nm: String, pos: Vector3, ry: float = 0.0, scl: Vector3 = Vector3.ONE, shadow: bool = true) -> void:
	var m = _kit_mesh(nm)
	if m == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = pos
	mi.rotation.y = ry
	mi.scale = scl
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(mi)


## A house built from the village kit's 2 m wall pieces: timber and plaster or brick walls with
## round-topped doors and windows (glazed frames and open shutters), a round-tile roof with brick
## gables, and a chimney. The door faces the courtyard (barracks and chapel east, smithy west).
## The ridge runs along the longer side, and the roof piece nearest in size is stretched to fit.
## False when the kit is missing, so the plain procedural building is made instead.
func _kit_building(b: Dictionary, kind: String) -> bool:
	if _kit_mesh("Wall_Plaster_Straight") == null:
		return false
	var w := float(b["w"]) * C
	var dd := float(b["h"]) * C
	var cx := float(b["x"]) * C + w / 2.0
	var cz := float(b["y"]) * C + dd / 2.0
	var inside := bool(b.get("interior", false))
	var gy := _bmin(b) + (0.02 if inside else 0.15)
	# Local +z is the door side.
	var face := 0.0
	if kind in ["barracks", "chapel"]:
		face = PI / 2.0
	elif kind == "smithy":
		face = -PI / 2.0
	var lw := dd if face != 0.0 else w
	var ld := w if face != 0.0 else dd
	var nw := int(round(lw / C))
	var nh := int(round(ld / C))
	var g := Node3D.new()
	g.position = Vector3(cx, gy, cz)
	g.rotation.y = face
	root.add_child(g)
	# Stone footing so the walls never float on a slope, and a dark inside behind the windows.
	part(g, box(lw + 0.5, 1.0, ld + 0.5), stone_d, Vector3(0, -0.45, 0))
	var barn := kind == "barn"
	var brick := barn or kind in ["chapel", "smithy", "bank"]
	var all_brick := kind in ["chapel", "bank"]
	var rows := 1 if (kind == "smithy" and not inside) else 2
	var wall_h := 3.12
	if not inside:
		part(g, box(lw - 0.5, rows * wall_h - 0.1, ld - 0.5), mat("#16110c"), Vector3(0, rows * wall_h / 2.0, 0), Vector3.ZERO, Vector3.ONE, false)
	var door_i := int(nw / 2.0)
	# The fort's stone buildings get a skin of chunky blocks; other places keep the kit's rubble.
	var blocks = StoneBlocks.new(int(cx + cz)) if inside and brick else null
	var holes: Array = [[], [], [], []]
	for row in rows:
		var y := row * wall_h
		var lower := row == 0
		var plain := "Wall_UnevenBrick_Straight" if (brick and (lower or all_brick)) else ("Wall_Plaster_Straight" if lower else "Wall_Plaster_WoodGrid")
		var win := "Wall_Plaster_Window_Wide_Round"
		if all_brick:
			win = "Wall_UnevenBrick_Window_Thin_Round"
		elif brick and lower:
			win = "Wall_UnevenBrick_Window_Wide_Round"
		elif not lower:
			win = "Wall_Plaster_Window_Thin_Round"
		var door := "Wall_UnevenBrick_Door_Round" if brick else "Wall_Plaster_Door_Round"
		# Front and back run along local x; the ends along local z.
		for side in 4:
			var n := nw if side < 2 else nh
			for i in n:
				var t := -float(n) * C / 2.0 + C * (float(i) + 0.5)
				var pos: Vector3
				var ry := 0.0
				if side == 0:
					pos = Vector3(t, y, ld / 2.0)
				elif side == 1:
					pos = Vector3(-t, y, -ld / 2.0)
					ry = PI
				elif side == 2:
					pos = Vector3(lw / 2.0, y, -t)
					ry = PI / 2.0
				else:
					pos = Vector3(-lw / 2.0, y, t)
					ry = -PI / 2.0
				var nm := plain
				if side == 0 and lower and i == door_i:
					nm = door
				elif (i % 2 == 1) != (n % 2 == 0) and not (barn and lower and side == 0) and not (kind == "smithy" and side == 0) \
						and not (kind == "bank" and lower and side != 0):   # (nobody climbs in at the back)
					nm = win
				_kit_put(g, nm, pos, ry)
				if nm != plain:
					holes[side].append(StoneBlocks.hole("door" if nm == door else ("thin" if win.contains("Thin") else "wide"), t, y))
				if nm == door:
					# A walk-in building's door stands open, swung into the room.
					_kit_put(g, "Door_1_Round", pos + Basis(Vector3.UP, ry) * Vector3(-0.56, 0.0, -0.12), ry + (1.4 if inside else 0.0))
				elif nm == win:
					_kit_put(g, "Window_Thin_Round1" if win.contains("Thin") else "Window_Wide_Round1", pos, ry)
					if win.contains("Wide") and kind != "smithy":
						_kit_put(g, "WindowShutters_Wide_Round_Open", pos, ry)
		var corner := "Corner_Exterior_Brick" if (brick and (lower or all_brick)) else "Corner_Exterior_Wood"
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				if corner == "Corner_Exterior_Brick" and blocks != null:
					continue
				elif corner == "Corner_Exterior_Brick":
					fort.quoin(g.transform * Vector3(sx * lw / 2.0, y, sz * ld / 2.0), face, wall_h, false, Vector2(-sx, -sz))
				else:
					_kit_put(g, corner, Vector3(sx * lw / 2.0, y, sz * ld / 2.0), 0.0)
	var top := rows * wall_h
	if blocks != null:
		blocks.storeys(Transform3D.IDENTITY, lw, ld, 0, rows if all_brick else 1, holes)
	# Roof: across is the short side, the ridge the long one.
	var across := minf(lw, ld)
	var along := maxf(lw, ld)
	var best := [6, 8]
	var bd := 1e9
	for rs in [[6, 8], [8, 10], [8, 12], [8, 14]]:
		if _kit_mesh("Roof_RoundTiles_%dx%d" % [rs[0], rs[1]]) == null:
			continue
		var dv := absf(log(across / float(rs[0]))) + absf(log(along / float(rs[1])))
		if dv < bd:
			bd = dv
			best = rs
	var sa := across / float(best[0])
	var sl := along / float(best[1])
	var rry := 0.0 if ld >= lw else PI / 2.0
	_kit_put(g, "Roof_RoundTiles_%dx%d" % [best[0], best[1]], Vector3(0, top, 0), rry, Vector3(sa, sa, sl), false)
	var small: bool = best[0] == 6
	fort.roof_shade(g.transform * Transform3D(Basis(Vector3.UP, rry), Vector3(0, top, 0)),
		Vector2((4.12 if small else 4.98) * sa, (float(best[1]) / 2.0 + 0.85) * sl), (4.7 if small else 5.8) * sa)
	var gable := "Roof_Front_Brick%d" % best[0]
	var ge := Basis(Vector3.UP, rry) * Vector3(0, 0, along / 2.0)
	_kit_put(g, gable, Vector3(0, top, 0) + ge, rry, Vector3(sa, sa, 1.0))
	_kit_put(g, gable, Vector3(0, top, 0) - ge, rry + PI, Vector3(sa, sa, 1.0))
	if barn:
		_kit_put(g, "Prop_Wagon", Vector3(lw / 2.0 + 2.2, 0.0, ld / 2.0 - 1.0), 0.3)
	elif kind == "smithy":
		_kit_put(g, "Prop_Chimney2", Vector3(-lw / 2.0 + 1.4, top + 0.4, -ld / 2.0 + 1.6))
	else:
		_kit_put(g, "Prop_Chimney", Vector3(lw / 2.0 - 1.4, top + 1.2, -ld / 2.0 + 2.0))
	if kind == "chapel":
		# A brick bell tower at the back corner, open at the top, with its own little roof.
		var tp := Vector3(-lw / 2.0 + 1.0, 0, -ld / 2.0 + 1.0)
		for row in 4:
			var y2 := row * wall_h
			var nm2 := "Wall_UnevenBrick_Window_Thin_Round" if row == 3 else "Wall_UnevenBrick_Straight"
			for k in 4:
				var ry2 := k * PI / 2.0
				_kit_put(g, nm2, tp + Vector3(0, y2, 0) + Basis(Vector3.UP, ry2) * Vector3(0, 0, 1.0), ry2)
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					if blocks == null:
						fort.quoin(g.transform * (tp + Vector3(sx, y2, sz)), face, wall_h, false, Vector2(-sx, -sz))
		_kit_put(g, "Roof_RoundTiles_4x4", tp + Vector3(0, 4 * wall_h, 0), 0.0, Vector3(0.55, 0.7, 0.55))
		_kit_put(g, "Roof_Front_Brick4", tp + Vector3(0, 4 * wall_h, 1.1), 0.0, Vector3(0.55, 0.7, 1.0))
		_kit_put(g, "Roof_Front_Brick4", tp + Vector3(0, 4 * wall_h, -1.1), PI, Vector3(0.55, 0.7, 1.0))
		var bell := mat("#b08a3a", "", 0.35)
		part(g, cyl(0.25, 0.45, 0.6, 12), bell, tp + Vector3(0, 3 * wall_h + 1.6, 0))
		if blocks != null:
			# Its two lower storeys share the building's corner, whose stones are laid already.
			var slits: Array = []
			for side in 4:
				slits.append([StoneBlocks.hole("thin", 0.0, 3 * wall_h)])
			blocks.storeys(Transform3D(Basis(), tp), 2.0, 2.0, 2, 4, slits)
			for c in [Vector2(1, -1), Vector2(-1, 1)]:
				blocks.corner(Transform3D(Basis(), tp + Vector3(c.x, 0, c.y)), -0.1, 2 * wall_h, -c)
	if blocks != null:
		blocks.done(g)
	if inside and kb != null:
		kb.furnish(b, kind, g, lw, ld, top, -float(nw) * C / 2.0 + C * (float(door_i) + 0.5))
	return true


## The stable's two stalls: a boarded partition from the back wall to the front rails, and rails that
## run from post to post with no gap. The rails and hay are low enough to jump, so nobody is shut in;
## the partition and the horses are not.
func _stalls(g: Node3D, w: float, dd: float, wood_m: Material) -> void:
	var rail_z := dd / 2.0 - 1.65
	var back := -dd / 2.0 + 0.18
	var at := g.position
	part(g, box(0.16, 1.35, rail_z - back), wood_m, Vector3(0, 1.1, (rail_z + back) / 2.0))
	wd.add_shape(1, at.x, at.z + (rail_z + back) / 2.0, 0.08, (rail_z - back) / 2.0)
	part(g, box(0.24, 1.5, 0.24), wood_m, Vector3(0, 1.2, rail_z))
	wd.add_shape(1, at.x, at.z + rail_z, 0.12, 0.12)
	var x0 := 0.08
	var x1 := w / 2.0 - 0.18
	for sx in [-1.0, 1.0]:
		part(g, box(0.18, 1.0, 0.24), wood_m, Vector3(sx * (x1 - 0.09), 0.95, rail_z))
		for y in [0.7, 0.97, 1.24]:
			part(g, box(x1 - x0, 0.13, 0.12), wood_m, Vector3(sx * (x0 + x1) / 2.0, y, rail_z))
		for t in [0.33, 0.67]:
			part(g, box(0.13, 0.85, 0.06), wood_m, Vector3(sx * lerpf(x0, x1, t), 0.9, rail_z + 0.08))
		wd.add_shape(1, at.x + sx * (x0 + x1) / 2.0, at.z + rail_z, (x1 - x0) / 2.0, 0.1, 0.0, at.y + 1.31)


## A prop model from assets (any glTF or FBX), sat on the ground and sized to h metres tall (0 keeps it).
func _sprop(file: String, pos: Vector3, ry: float = 0.0, h: float = 0.0) -> Node3D:
	if assets == null:
		return null
	var path := "res://assets/" + file
	if not ResourceLoader.exists(path) and not FileAccess.file_exists(path):
		return null
	var r: Dictionary = assets.static_mesh(path)
	if r.is_empty() or r.get("mesh", null) == null:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = r["mesh"]
	var bb: AABB = r.get("aabb", mi.mesh.get_aabb())
	var k := 1.0 if h <= 0.0 else h / maxf(bb.size.y, 0.001)
	# A flat piece (a lid, a plank) must never blow up into a huge slab: keep its width near h.
	if h > 0.0:
		k = minf(k, 2.5 * h / maxf(maxf(bb.size.x, bb.size.z), 0.001))
	mi.scale = Vector3(k, k, k)
	mi.rotation.y = ry
	mi.position = pos - Vector3(0, bb.position.y * k, 0)
	root.add_child(mi)
	return mi


## The smithy's outdoor forge: a stone hearth with glowing coals south of the door, an anvil and a
## quench barrel north of it. The way in between them stays clear (tests/fort_walk_check.gd).
func _smithy_yard(b: Dictionary) -> void:
	var x := float(b["x"]) * C - 1.6
	var z: float = float(wd.door_of(b)["z"]) - 1.0     # the hearth and the anvil stand either side of the door
	var gy := _bmin(b) + 0.15
	var hz := z + 3.3
	_solid(part(root, box(1.6, 1.0, 1.6), stone_d, Vector3(x, gy + 0.5, hz)))
	var em := StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.albedo_color = Color("#ff7a2a")
	part(root, box(1.1, 0.06, 1.1), em, Vector3(x, gy + 1.0, hz), Vector3.ZERO, Vector3.ONE, false)
	# A raised stone lip round the coal bed, and a few dark lumps of charcoal on top.
	for e in [Vector3(0, 0, 0.72), Vector3(0, 0, -0.72), Vector3(0.72, 0, 0), Vector3(-0.72, 0, 0)]:
		var along_x: bool = absf(e.z) > 0.0
		part(root, box(1.6 if along_x else 0.16, 0.22, 0.16 if along_x else 1.28), stone_d, Vector3(x + e.x, gy + 1.1, hz + e.z))
	var coal := mat("#2a1a14", "", 0.9)
	var crng := RandomNumberGenerator.new()
	crng.seed = 77
	for i in 9:
		part(root, box(0.16, 0.08, 0.14), coal, Vector3(x + crng.randf_range(-0.42, 0.42), gy + 1.06, hz + crng.randf_range(-0.42, 0.42)), Vector3(crng.randf(), crng.randf() * TAU, 0))
	var hl := OmniLight3D.new()
	hl.light_color = Color("#ff8a3a")
	hl.light_energy = 1.6
	hl.omni_range = 4.5
	hl.position = Vector3(x, gy + 1.5, hz)
	root.add_child(hl)
	var anvil: Node3D = _sprop("props/stylized-armory/Stylized_Anvil_001.fbx", Vector3(x, gy, z - 0.8), 0.4, 0.8)
	if anvil == null:
		anvil = part(root, box(0.8, 0.8, 0.4), mat("#333333"), Vector3(x, gy + 0.4, z - 0.8))
	_solid(anvil)
	_solid(_sprop("props/stylized-armory/Barrel.001.fbx", Vector3(x - 0.4, gy, z - 1.9), 0.0, 1.0), 0)


# ---------------- collision that matches what is drawn ----------------
# Outdoor pieces block where they are drawn at body height (knee to head): the builder fits a
# circle, box or ellipse to each piece and hands it to world_data. Lower pieces (crop ridges,
# path stones) stay walkable.
const BAND_LO := 0.45
const BAND_HI := 1.7
var _faces_cache := {}


## Where a node sits in the world, without needing it to be in the scene tree yet.
func _xf(n: Node3D) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p != null and p is Node3D:
		t = (p as Node3D).transform * t
		p = p.get_parent()
	return t


func _faces(mesh: Mesh) -> PackedVector3Array:
	if not _faces_cache.has(mesh):
		_faces_cache[mesh] = mesh.get_faces()
	return _faces_cache[mesh]


## Adds to out the x/z points where the mesh's surfaces lie at body height above ground at base.
func _band_mesh(mesh: Mesh, xf: Transform3D, base: Vector2, out: PackedVector2Array) -> void:
	if mesh == null:
		return
	var g0: float = wd.floor_y(base.x, base.y)
	var f := _faces(mesh)
	for i in range(0, f.size() - 2, 3):
		var a0: Vector3 = xf * f[i]
		var a1: Vector3 = xf * f[i + 1]
		var a2: Vector3 = xf * f[i + 2]
		# body height above the ground right under this bit (the ground slopes under big pieces)
		var cx := (a0.x + a1.x + a2.x) / 3.0
		var cz := (a0.z + a1.z + a2.z) / 3.0
		var g: float = wd.floor_y(cx, cz) if Vector2(cx - base.x, cz - base.y).length() > 1.0 else g0
		var lo := g + BAND_LO
		var hi := g + BAND_HI
		if maxf(a0.y, maxf(a1.y, a2.y)) < lo or minf(a0.y, minf(a1.y, a2.y)) > hi:
			continue
		for e in [[a0, a1], [a1, a2], [a2, a0]]:
			var a: Vector3 = e[0]
			var b: Vector3 = e[1]
			if a.y >= lo and a.y <= hi:
				out.append(Vector2(a.x, a.z))
			for lvl in [lo, hi]:
				if (a.y - lvl) * (b.y - lvl) < 0.0:
					var t: float = (lvl - a.y) / (b.y - a.y)
					out.append(Vector2(lerpf(a.x, b.x, t), lerpf(a.z, b.z, t)))


## All mesh pieces under n (n included) at body height.
func _band_node(n: Node, base: Vector2, out: PackedVector2Array) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and (n as MeshInstance3D).visible:
		_band_mesh((n as MeshInstance3D).mesh, _xf(n as Node3D), base, out)
	for c in n.get_children():
		_band_node(c, base, out)


## Fits one shape to points: 0 circle (most of the points inside), 1 box or 2 ellipse turned by yaw,
## 3 a rough ellipse for boulders (most of the outline inside). top: see world_data.add_shape.
func _fit(pts: PackedVector2Array, mode: int, yaw: float = 0.0, top: float = INF) -> void:
	if pts.size() < 3:
		return
	var cs := cos(yaw)
	var sn := sin(yaw)
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for p in pts:
		var l := Vector2(p.x * cs - p.y * sn, p.x * sn + p.y * cs)
		mn = mn.min(l)
		mx = mx.max(l)
	var lc := (mn + mx) / 2.0
	# back from the turned frame to the world
	var c := Vector2(lc.x * cs + lc.y * sn, -lc.x * sn + lc.y * cs)
	if mode == 3:
		# a rough rock: an ellipse that most of its outline fits inside
		var xs := PackedFloat32Array()
		var zs := PackedFloat32Array()
		for p in pts:
			var d := p - c
			xs.append(absf(d.x * cs - d.y * sn))
			zs.append(absf(d.x * sn + d.y * cs))
		xs.sort()
		zs.sort()
		wd.add_shape(2, c.x, c.y, xs[int(xs.size() * 0.93)], zs[int(zs.size() * 0.93)], yaw, top)
	elif mode == 0:
		var ds := PackedFloat32Array()
		for p in pts:
			ds.append(p.distance_to(c))
		ds.sort()
		wd.add_shape(0, c.x, c.y, ds[int(ds.size() * 0.8)], 0.0, 0.0, top)
	else:
		wd.add_shape(mode, c.x, c.y, (mx.x - mn.x) / 2.0, (mx.y - mn.y) / 2.0, yaw, top)


## The yaw of a node as Node3D.rotation.y would give it.
func _yaw_of(n: Node3D) -> float:
	var b := _xf(n).basis
	return atan2(-b.x.z, b.x.x)


## Makes a drawn node solid: a box (mode 1), circle (0) or ellipse (2) fitted to what it shows
## at body height. If it is low enough, the player can jump onto and over it.
func _solid(n: Node3D, mode: int = 1) -> void:
	if n == null:
		return
	var o := _xf(n).origin
	var pts := PackedVector2Array()
	_band_node(n, Vector2(o.x, o.z), pts)
	_fit(pts, mode, _yaw_of(n) if mode != 0 else 0.0, wd.low_top(o.x, o.z, _top_of(n)))


## The highest point, in the world, of all that is drawn under n (n included).
func _top_of(n: Node) -> float:
	var top := -INF
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and (n as MeshInstance3D).visible:
		top = (_xf(n as Node3D) * (n as MeshInstance3D).get_aabb()).end.y
	for c in n.get_children():
		top = maxf(top, _top_of(c))
	return top


const CELL := 0.25


## Makes a hollow or irregular piece (an archway, an alcove, a broken wall) solid only where it is
## drawn at body height: marks 0.25 m cells and joins them into boxes, so its openings stay open.
func _solid_cells(mi: MeshInstance3D) -> void:
	var xf := _xf(mi)
	var cells := {}
	var f := _faces(mi.mesh)
	for i in range(0, f.size() - 2, 3):
		var t := [xf * f[i], xf * f[i + 1], xf * f[i + 2]]
		var g: float = wd.floor_y((t[0].x + t[1].x + t[2].x) / 3.0, (t[0].z + t[1].z + t[2].z) / 3.0)
		var lo := g + BAND_LO
		var hi := g + BAND_HI
		if maxf(t[0].y, maxf(t[1].y, t[2].y)) < lo or minf(t[0].y, minf(t[1].y, t[2].y)) > hi:
			continue
		var cuts := [[], []]      # where the triangle crosses the bottom and top of the band
		for e in 3:
			var a: Vector3 = t[e]
			var b: Vector3 = t[(e + 1) % 3]
			var from := 0.0
			var to := 1.0
			if absf(b.y - a.y) > 1e-6:
				var k0 := (lo - a.y) / (b.y - a.y)
				var k1 := (hi - a.y) / (b.y - a.y)
				if k0 >= 0.0 and k0 <= 1.0:
					cuts[0].append(a.lerp(b, k0))
				if k1 >= 0.0 and k1 <= 1.0:
					cuts[1].append(a.lerp(b, k1))
				from = maxf(0.0, minf(k0, k1))
				to = minf(1.0, maxf(k0, k1))
			elif a.y < lo or a.y > hi:
				continue
			if from <= to:
				_mark_cells(cells, a.lerp(b, from), a.lerp(b, to))
		for c in cuts:
			if c.size() >= 2:
				_mark_cells(cells, c[0], c[1])
	# Join the cells into rows, then equal rows into taller boxes.
	var keys := cells.keys()
	keys.sort_custom(func(p, q): return p.y < q.y or (p.y == q.y and p.x < q.x))
	var open := {}                # Vector2i(first, last column) -> first row, for the row above
	var row := {}
	var at := 0
	while at < keys.size():
		var y: int = keys[at].y
		row = {}
		while at < keys.size() and keys[at].y == y:
			var x0: int = keys[at].x
			var x1 := x0
			at += 1
			# close gaps of up to two cells: nobody fits through, and it fills thin hollows
			while at < keys.size() and keys[at].y == y and keys[at].x - x1 <= 3:
				x1 = keys[at].x
				at += 1
			row[Vector2i(x0, x1)] = y
		for span in open:
			if row.has(span):
				row[span] = open[span]
			else:
				_cell_box(span, open[span], y - 1)
		open = row
		if at >= keys.size() or keys[at].y != y + 1:
			for span in open:
				_cell_box(span, open[span], y)
			open = {}


func _mark_cells(cells: Dictionary, a: Vector3, b: Vector3) -> void:
	var n := maxi(1, int(ceil(Vector2(b.x - a.x, b.z - a.z).length() / (CELL * 0.5))))
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		cells[Vector2i(int(floor(p.x / CELL)), int(floor(p.z / CELL)))] = true


func _cell_box(span: Vector2i, y0: int, y1: int) -> void:
	wd.add_shape(1, (span.x + span.y + 1) * CELL / 2.0, (y0 + y1 + 1) * CELL / 2.0,
		(span.y - span.x + 1) * CELL / 2.0, (y1 - y0 + 1) * CELL / 2.0)


## Tiles whose blocking now comes from the shapes drawn on them.
func _soften_rect(x0: int, y0: int, x1: int, y1: int) -> void:
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			wd.soften(x, y)


func _farm_prop(nm: String, pos: Vector3, ry: float, h: float = 0.0, scl: Vector3 = Vector3.ONE) -> Node3D:
	var m = _farm_mesh(nm)
	if m == null:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = pos
	mi.rotation.y = ry
	mi.scale = scl
	root.add_child(mi)
	return mi


## A straw training dummy the size of a grown man (1.8 m to the top of its helmet): a stuffed sacking
## body roped to a post with a cross-pole for arms, a sack head and an iron kettle hat. at is the
## ground under it, yaw the way it faces; every second one carries a round practice shield.
func _training_dummy(at: Vector3, yaw: float, n: int) -> void:
	var g := Node3D.new()
	g.position = at
	g.rotation.y = yaw
	root.add_child(g)
	var post: Material = art.paint("#6b4a2e", 3, 2.0, 0.9)
	var sack := mat("#8e744a", "", 0.95)
	var straw := mat("#b48c3c", "", 0.95)
	var rope := mat("#6e5636", "", 0.95)
	var iron := mat("#6c7076", "", 0.45)
	for a in [0.0, PI / 2.0]:
		part(g, box(0.9, 0.1, 0.12), post, Vector3(0, 0.05, 0), Vector3(0, a, 0))
	part(g, cyl(0.055, 0.065, 1.5, 10), post, Vector3(0, 0.75, 0))
	# body: chest, belly and a skirt of loose straw
	part(g, sph(0.5, 18, 12), sack, Vector3(0, 1.24, 0), Vector3.ZERO, Vector3(0.44, 0.46, 0.3))
	part(g, sph(0.5, 18, 12), sack, Vector3(0, 1.0, 0), Vector3.ZERO, Vector3(0.36, 0.42, 0.27))
	part(g, cyl(0.15, 0.22, 0.24, 14), straw, Vector3(0, 0.76, 0), Vector3.ZERO, Vector3(1, 1, 0.8))
	part(g, cyl(0.176, 0.176, 0.035, 16), rope, Vector3(0, 0.88, 0), Vector3.ZERO, Vector3(1, 1, 0.78), false)
	part(g, cyl(0.196, 0.196, 0.035, 16), rope, Vector3(0, 1.1, 0), Vector3.ZERO, Vector3(1, 1, 0.74), false)
	# arms on a cross-pole, straw at the wrists
	part(g, cyl(0.03, 0.03, 1.36, 8), post, Vector3(0, 1.36, 0), Vector3(0, 0, PI / 2.0))
	for sx in [-1.0, 1.0]:
		part(g, cyl(0.055, 0.085, 0.4, 12), sack, Vector3(sx * 0.35, 1.36, 0), Vector3(0, 0, -sx * PI / 2.0))
		part(g, cyl(0.085, 0.05, 0.12, 10), straw, Vector3(sx * 0.6, 1.36, 0), Vector3(0, 0, -sx * PI / 2.0))
	# a painted mark to aim at
	part(g, cyl(0.085, 0.085, 0.02, 16), mat("#e6dcc0"), Vector3(0, 1.24, 0.147), Vector3(PI / 2.0, 0, 0), Vector3.ONE, false)
	part(g, cyl(0.045, 0.045, 0.02, 14), mat("#a5302a"), Vector3(0, 1.24, 0.152), Vector3(PI / 2.0, 0, 0), Vector3.ONE, false)
	# head and kettle hat
	part(g, cyl(0.06, 0.075, 0.1, 10), rope, Vector3(0, 1.48, 0))
	part(g, sph(0.5, 16, 10), sack, Vector3(0, 1.62, 0), Vector3.ZERO, Vector3(0.21, 0.27, 0.22))
	var bowl := SphereMesh.new()
	bowl.radius = 0.13
	bowl.height = 0.13
	bowl.is_hemisphere = true
	bowl.radial_segments = 18
	bowl.rings = 6
	part(g, bowl, iron, Vector3(0, 1.67, 0))
	part(g, cyl(0.13, 0.195, 0.035, 18), iron, Vector3(0, 1.665, 0))
	if n % 2 == 1:
		part(g, cyl(0.27, 0.27, 0.035, 20), post, Vector3(0.45, 1.24, 0.11), Vector3(PI / 2.0, 0, 0))
		part(g, sph(0.07, 12, 8), iron, Vector3(0.45, 1.24, 0.13), Vector3.ZERO, Vector3(1, 1, 0.6))
	wd.add_shape(2, at.x, at.z, 0.6, 0.3, yaw)


func _courtyard() -> void:
	var cy: Dictionary = wd.d["courtyard"]
	for i in cy["dummies"].size():
		_training_dummy(tw(cy["dummies"][i][0], cy["dummies"][i][1]), PI / 2.0 + [0.0, 0.25, -0.2][i % 3], i)
	var cr := RandomNumberGenerator.new()
	cr.seed = 5
	var crate_files := ["props/stylized-armory/Box.001.fbx", "props/stylized-armory/Barrel.001.fbx", "props/farm/mdvl_props_crate_01.glb", "props/farm/mdvl_props_barrel_01.glb"]
	var ci := 0
	for cpos in cy["crates"]:
		var q3 := tw(cpos[0], cpos[1])
		var f: String = crate_files[ci % crate_files.size()]
		var crate: Node3D = _sprop(f, Vector3(q3.x, q3.y, q3.z), cr.randf() * TAU, 1.0)
		if crate == null:
			crate = part(root, box(1.2, 1.2, 1.2), mat("#7a5a3a"), Vector3(q3.x, q3.y + 0.6, q3.z), Vector3(0, cr.randf(), 0))
		wd.soften(int(cpos[0]), int(cpos[1]))
		_solid(crate, 0 if f.to_lower().contains("barrel") else 1)
		ci += 1
	for fp in cy["flagpoles"]:
		var q4 := tw(fp[0], fp[1])
		flag_pole(q4.x, q4.z, 8.0)
	for tp in cy["torches"]:
		var q5 := tw(tp[0], tp[1])
		torch(q5.x, q5.y + 1.6, q5.z, true)
	# lived-in yard props (starting-zone thread): [file, tile x, tile y, yaw deg, height, blocks]
	for ex in cy.get("extras", []):
		if str(ex[0]) == "":
			continue   # a blocking-only tile (e.g. the far ends of the wagon)
		var ex_x: float = float(ex[1]) * 2.0 + 1.0
		var ex_z: float = float(ex[2]) * 2.0 + 1.0
		var extra: Node3D = _sprop(str(ex[0]), Vector3(ex_x, wd.ground_y(ex_x, ex_z), ex_z), deg_to_rad(float(ex[3])), float(ex[4]))
		if extra != null and ex.size() > 5 and int(ex[5]) == 1:
			wd.soften(int(round(float(ex[1]))), int(round(float(ex[2]))))
			_solid(extra)


# ---------------- landmarks ----------------
## The goblin camp in the southeast woods: hide tents round a smoking fire pit, a spit,
## sharpened stakes and junk (green-area thread).
func _goblin_camp() -> void:
	if not wd.d.has("goblin_camp"):
		return
	var gc: Dictionary = wd.d["goblin_camp"]
	var c := tw(float(gc["x"]), float(gc["y"]))
	for t in gc.get("tents", []):
		var q := tw(float(t[0]), float(t[1]))
		_camp_tent(q, atan2(c.x - q.x, c.z - q.z), "#6b5a40", "#4e4232")
	# fire pit: a ring of stones, charred logs, embers and a spit (one solid shape round it all)
	var pit := Node3D.new()
	pit.position = c
	root.add_child(pit)
	for i in 9:
		var a := float(i) / 9.0 * TAU
		part(pit, veg_meshes["smallrock%d" % (i % 3)], null, Vector3(cos(a) * 0.85, 0.02, sin(a) * 0.85), Vector3(0, a + i, 0), Vector3.ONE * 0.9)
	var char_m: Material = art.paint("#2a2018", 3, 3.0, 0.95)
	for i in 3:
		part(pit, cyl(0.09, 0.09, 1.2, 6), char_m, Vector3(0, 0.12, 0), Vector3(0, i * 1.05, PI / 2.0))
	var ember := StandardMaterial3D.new()
	ember.albedo_color = Color("#ff6a1a")
	ember.emission_enabled = true
	ember.emission = Color("#ff4a10")
	ember.emission_energy_multiplier = 2.5
	part(pit, sph(0.35, 10, 6), ember, Vector3(0, 0.05, 0), Vector3.ZERO, Vector3(1.0, 0.25, 1.0), false)
	var lt := OmniLight3D.new()
	lt.light_color = Color("#ff8a3a")
	lt.light_energy = 1.6
	lt.omni_range = 7.0
	lt.position = Vector3(0, 0.8, 0)
	pit.add_child(lt)
	var wood: Material = art.paint("#5a3e26", 3, 4.0, 0.9)
	for sx in [-1.0, 1.0]:
		part(pit, box(0.06, 1.2, 0.06), wood, Vector3(sx * 0.75, 0.5, 0), Vector3(0, 0, -sx * 0.35))
	part(pit, cyl(0.03, 0.03, 1.8, 5), wood, Vector3(0, 1.02, 0), Vector3(0, 0, PI / 2.0))
	_solid(pit, 0)
	# sharpened stakes leaning outward round the clearing, gaps left to walk through
	var r := float(gc["r"]) * C * 0.82
	for i in 14:
		if i % 4 == 0:
			continue
		var a := float(i) / 14.0 * TAU + 0.2
		var sp := Vector3(c.x + cos(a) * r, 0.0, c.z + sin(a) * r)
		sp.y = wd.ground_y(sp.x, sp.z)
		_solid(part(root, cyl(0.0, 0.11, 1.7, 5), wood, sp + Vector3(0, 0.7, 0), Vector3(sin(a) * -0.45, 0, cos(a) * 0.45)), 0)
	# loot heaps: a crate and a pile of bones
	var cr := tw(float(gc["x"]) + 2.5, float(gc["y"]) - 2.0)
	_solid(part(root, box(0.8, 0.6, 0.6), art.paint("#6a4a2e", 3, 2.0, 0.9), cr + Vector3(0, 0.3, 0), Vector3(0, 0.4, 0)))
	var bone := mat("#d8d0bc")
	for i in 5:
		part(root, cyl(0.03, 0.03, 0.45, 5), bone, cr + Vector3(-1.4 + i * 0.12, 0.05, 0.6 - i * 0.1), Vector3(PI / 2.0, i * 0.9, 0))


const GREY_ROCK := Color(0.92, 1.12, 1.45)   # turns the brown rock photo a weathered grey


## A canvas A-frame tent: ridge pole, two end poles, sagging canvas and a dark doorway (green-area thread).
func _camp_tent(at: Vector3, yaw: float, cloth: String = "#8a7858", cloth2: String = "#6e6248") -> void:
	var g := Node3D.new()
	g.position = at
	g.rotation.y = yaw
	root.add_child(g)
	var canvas := tex_mat(cloth, 9.0, 0.6, 0.6)
	canvas.cull_mode = BaseMaterial3D.CULL_DISABLED
	var patch := tex_mat(cloth2, 9.0, 0.6, 0.65)
	patch.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pole: Material = art.paint("#5a3e26", 3, 4.0, 0.9)
	var pm := PrismMesh.new()
	pm.size = Vector3(2.8, 2.1, 3.0)
	part(g, pm, canvas, Vector3(0, 1.05, 0))
	part(g, cyl(0.05, 0.05, 3.5, 6), pole, Vector3(0, 2.12, 0), Vector3(PI / 2.0, 0, 0))
	for sz in [-1.0, 1.0]:
		part(g, cyl(0.05, 0.05, 2.15, 6), pole, Vector3(0, 1.07, sz * 1.55))
	# a couple of sewn-on patches and a darker hem so the canvas reads as cloth
	part(g, box(0.02, 0.6, 0.7), patch, Vector3(0.78, 0.95, -0.5), Vector3(0, 0, -0.59))
	part(g, box(0.02, 0.5, 0.5), patch, Vector3(-0.92, 0.7, 0.6), Vector3(0, 0, 0.59))
	for sx in [-1.0, 1.0]:
		part(g, box(0.06, 0.12, 3.02), patch, Vector3(sx * 1.37, 0.06, 0))
	# doorway: a dark triangle just inside the front end
	var dm := PrismMesh.new()
	dm.size = Vector3(1.1, 1.3, 0.02)
	part(g, dm, mat("#1e1812"), Vector3(0, 0.65, 1.51))
	# guy ropes as thin stakes
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			part(g, box(0.05, 0.35, 0.05), pole, Vector3(sx * 1.9, 0.1, sz * 1.2), Vector3(0, 0, sx * 0.3))
	_solid(g)   # one shape round canvas, poles and doorway


## A stone material from the real textures (green-area thread), or a flat colour without them.
func _stone_mat(key: String, flat: String, tint: Color) -> Material:
	if assets != null and assets.has_tex(key):
		var m = assets.surface_mat(key, tint)
		if m != null:
			return m
	return mat(flat)


## A beam from a to b.
func _beam(g: Node3D, a: Vector3, b: Vector3, w: float, h: float, m: Material, shadow: bool = true) -> MeshInstance3D:
	var v := b - a
	var mi := part(g, box(w, h, 1.0), m, (a + b) / 2.0, Vector3.ZERO, Vector3.ONE, shadow)
	mi.basis = Basis.looking_at(v, Vector3.UP if absf(v.normalized().y) < 0.99 else Vector3.RIGHT) * Basis.from_scale(Vector3(1, 1, v.length()))
	return mi


## The Ranger's Watchtower with the ramp that winds up it. Its shape comes from watchtower.gd, so what
## is drawn is what you walk on.
func _watchtower() -> void:
	var t = wd.tower
	var g := Node3D.new()
	g.position = Vector3(t.mid.x, t.base_y, t.mid.y)
	root.add_child(g)
	var top: float = t.DECK_H
	var a: float = t.IN
	var b: float = t.OUT
	# four legs, which carry the roof too, tied together on the way up
	var leg := 2.98
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_solid(part(g, box(0.34, t.EAVES + 0.2, 0.34), wood, Vector3(sx * leg, t.EAVES / 2.0, sz * leg)))
	for hh in [3.6, 6.4, 9.2, top - 0.35]:
		for s in [-1.0, 1.0]:
			part(g, box(leg * 2.0, 0.22, 0.2), darkw, Vector3(0, hh, s * leg))
			part(g, box(0.2, 0.22, leg * 2.0), darkw, Vector3(s * leg, hh, 0))
	for k in 2:
		var y0 := 3.6 + k * 2.8
		for s in [-1.0, 1.0]:
			_beam(g, Vector3(-leg, y0, s * leg), Vector3(leg, y0 + 2.8, s * leg), 0.14, 0.16, darkw)
			_beam(g, Vector3(s * leg, y0, leg), Vector3(s * leg, y0 + 2.8, -leg), 0.14, 0.16, darkw)
	# the floors: flights, landings and the deck
	for i in range(1, t.floors.size()):
		var r: Rect2 = t.floors[i][0]
		var c := r.get_center()
		var y: float = t._h(i, c)
		if not i in t.FLIGHTS:
			part(g, box(r.size.x, 0.16, r.size.y), planks, Vector3(c.x, y - 0.08, c.y))
			continue
		var along := Vector2(float(t.floors[i][2]), float(t.floors[i][3])).normalized()
		var half := along * absf(along.dot(r.size)) / 2.0
		var lo := Vector3(c.x - half.x, t._h(i, c - half), c.y - half.y)
		var hi := Vector3(c.x + half.x, t._h(i, c + half), c.y + half.y)
		var under := Vector3(0, 0.09, 0)
		_beam(g, lo - under, hi - under, b - a, 0.16, planks)
		# a thin strip of wood every step, for grip
		var n := int(lo.distance_to(hi) / 0.75)
		var side := Vector3(along.y, 0, -along.x) * ((b - a) / 2.0 - 0.12)
		for k in range(1, n):
			var p := lo.lerp(hi, float(k) / n)
			_beam(g, p - side, p + side, 0.09, 0.07, darkw, false)
		for s in [-1.0, 1.0]:
			var e: Vector3 = side * s - Vector3(0, 0.28, 0)
			_beam(g, lo + e, hi + e, 0.14, 0.24, darkw)
	# posts under the outer corners, the top landing and the middle of each long flight, each held to the tower
	var m := (a + b) / 2.0
	for q in [[b, b, a, a], [-b, b, -a, a], [-b, -b, -a, -a], [a, -b, a, -a], [t.TOP_X, -b, t.TOP_X, -a], [b, 0.0, a, 0.0], [0.0, b, 0.0, a], [-b, 0.0, -a, 0.0], [-m + 2.0, -b, -m + 2.0, -a]]:
		var at := Vector2(q[0], q[1]) * 0.985
		var h: float = t._h(t.piece(at), at) - 0.16
		_solid(part(g, box(0.26, h, 0.26), wood, Vector3(at.x, h / 2.0, at.y)))
		wd.obs[-1][7] = t.base_y + h   # it ends under the ramp, so whoever jumps off the ramp clears it
		_beam(g, Vector3(at.x, h - 0.3, at.y), Vector3(q[2], h - 0.3, q[3]), 0.18, 0.2, darkw)
	# boards close off the low end, where nobody fits under it
	var z1: float = t.FOOT_Z + t.HEADROOM / t.SLOPE
	var boards := 10
	for k in boards:
		var w: float = (z1 - t.FOOT_Z) / boards
		var z: float = t.FOOT_Z + (k + 0.5) * w
		var h: float = t._h(1, Vector2(m, z)) - 0.14
		if h > 0.05:
			for x in [a + 0.08, b - 0.08]:
				part(g, box(0.07, h, w - 0.03), planks, Vector3(x, h / 2.0, z))
	part(g, box(b - a - 0.1, t.HEADROOM - 0.2, 0.07), planks, Vector3(m, t.HEADROOM / 2.0 - 0.1, z1))
	# railings
	for s in t.rails:
		var p0: Vector2 = s[0]
		var p1: Vector2 = s[1]
		var inward := (p0 + p1) / 2.0 * 0.004
		var h0: float = t.rail_foot(p0, p1)
		var h1: float = t.rail_foot(p1, p0)
		var v0 := Vector3(p0.x - inward.x, h0, p0.y - inward.y)
		var v1 := Vector3(p1.x - inward.x, h1, p1.y - inward.y)
		for up in [0.55, 1.05]:
			_beam(g, v0 + Vector3(0, up, 0), v1 + Vector3(0, up, 0), 0.1, 0.1, wood, up > 1.0)
		var n := maxi(1, roundi(v0.distance_to(v1) / 1.8))
		for k in n + 1:
			var p := v0.lerp(v1, float(k) / n)
			part(g, box(0.12, 1.15, 0.12), wood, p + Vector3(0, 0.5, 0), Vector3.ZERO, Vector3.ONE, false)
	# roof and flag
	# four flat slopes, so the tiles lie straight, with a boarded underside and an edge beam
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var ro: float = t.ROOF
	for k in 4:
		var turn := Basis(Vector3.UP, k * PI / 2.0)
		for v in [Vector3(-ro, 0, ro), Vector3(0, t.ROOF_H, 0), Vector3(ro, 0, ro)]:
			st.add_vertex(turn * v)
	st.generate_normals()
	st.index()
	part(g, st.commit(), roof_r, Vector3(0, t.EAVES, 0))
	part(g, box(ro * 2.0 - 0.1, 0.06, ro * 2.0 - 0.1), planks, Vector3(0, t.EAVES + 0.04, 0), Vector3.ZERO, Vector3.ONE, false)
	for s in [-1.0, 1.0]:
		part(g, box(ro * 2.0, 0.16, 0.12), darkw, Vector3(0, t.EAVES, s * (ro - 0.06)))
		part(g, box(0.12, 0.16, ro * 2.0 - 0.24), darkw, Vector3(s * (ro - 0.06), t.EAVES, 0))
	part(g, cyl(0.05, 0.05, 3.0, 4), wood, Vector3(0, t.EAVES + t.ROOF_H + 1.1, 0))
	flags.append(banner(t.mid.x + 0.6, t.base_y + t.EAVES + t.ROOF_H + 2.0, t.mid.y, 0.0, 0.6))


func _landmarks() -> void:
	var d: Dictionary = wd.d
	# Mossbrook Bridge
	var bd: Array = d["bridge"]["deck_center"]
	var bp := tw(bd[0], bd[1])
	var by := WD.BRIDGE_Y
	part(root, box(13, 0.5, 4.2), stone, Vector3(bp.x, by - 0.25, bp.z), Vector3(0, -0.07, 0))
	for s in [-1.0, 1.0]:
		_solid(part(root, box(13, 0.7, 0.35), stone_d, Vector3(bp.x, by + 0.35, bp.z + s * 2.0), Vector3(0, -0.07, 0)))
	var arch := CylinderMesh.new()
	arch.top_radius = 2.2
	arch.bottom_radius = 2.2
	arch.height = 4.0
	arch.radial_segments = 16
	part(root, arch, stone_d, Vector3(bp.x, by - 1.9, bp.z), Vector3(PI / 2.0, 0, 0), Vector3(1, 1, 0.55))

	# Ranger's Watchtower
	_watchtower()

	# Woodcutters' Camp
	var cp: Dictionary = d["camp"]
	var cpos := tw(cp["x"], cp["y"])
	var logm: Material = art.paint("#7a5434", 3, 3.0, 0.95)
	for p in cp["logs"]:
		wd.soften(int(p[0]), int(p[1]))
	for lg in [[float(cp["x"]) - 2.5, float(cp["y"]) - 3.0], [float(cp["x"]) + 3.5, float(cp["y"]) + 3.0]]:
		var q := tw(lg[0], lg[1])
		for i in 5:
			_solid(part(root, cyl(0.35, 0.35, 3.6, 8), logm, Vector3(q.x, q.y + 0.35 + int(i / 3) * 0.6, q.z - 0.75 + (i % 3) * 0.7 + (0.35 if i > 2 else 0.0)), Vector3(0, 0, PI / 2.0)))
	for i in 3:
		part(root, box(1.2, 0.2, 0.2), darkw, Vector3(cpos.x, cpos.y + 0.1, cpos.z), Vector3(0, i * 1.05, 0))
	_camp_tent(Vector3(cpos.x + 4.0, cpos.y, cpos.z - 3.0), atan2(-4.0, 3.0))
	_solid(part(root, cyl(0.5, 0.55, 0.6, 9), art.paint("#6a4a30", 3, 3.0, 0.95), Vector3(cpos.x - 3.0, cpos.y + 0.3, cpos.z + 2.0)), 0)
	part(root, box(0.06, 0.9, 0.06), wood, Vector3(cpos.x - 3.0, cpos.y + 0.95, cpos.z + 2.0), Vector3(0, 0, 0.4))

	# Forgotten Shrine
	var sh: Dictionary = d["shrine"]
	var sc := tw(sh["x"], sh["y"])
	var am := _stone_mat("wall", "#9a968c", Color("#a8b096"))
	for a in sh["arches"]:
		var q2 := tw(a[0], a[1])
		wd.soften(int(a[0]), int(a[1]))
		_solid(part(root, cyl(0.42, 0.5, 4.5, 8), am, Vector3(q2.x, q2.y + 2.1, q2.z)))
		_solid(part(root, box(1.15, 0.3, 1.15), am, Vector3(q2.x, q2.y + 0.1, q2.z)))
		part(root, box(1.05, 0.25, 1.05), am, Vector3(q2.x, q2.y + 4.25, q2.z))
	var a0: Array = sh["arches"][0]
	var a2: Array = sh["arches"][2]
	part(root, box(13, 1, 1), am, Vector3(sc.x, sc.y + 4.8, tw(0, a0[1]).z))
	_solid(part(root, box(9, 1, 1), _stone_mat("wall", "#8a867c", Color("#8e9680")), Vector3(sc.x - 2.0, sc.y + 3.2, tw(0, a2[1]).z), Vector3(0, 0, 0.32)))   # its low end hangs at head height
	# The altar, with a stone bowl for its flame (shrine.gd) and what is left of old candles.
	var altar := _stone_mat("wall", "#a8a498", Color("#c2bcaa"))
	var slab := _stone_mat("rock", "#8a8a86", GREY_ROCK)
	_solid(part(root, box(2.5, 0.3, 1.9), slab, Vector3(sc.x, sc.y + 0.1, sc.z)))
	_solid(part(root, box(1.8, 0.75, 1.2), altar, Vector3(sc.x, sc.y + 0.6, sc.z)))
	_solid(part(root, box(2.15, 0.16, 1.55), slab, Vector3(sc.x, sc.y + 1.05, sc.z)))
	var rim := TorusMesh.new()
	rim.inner_radius = 0.33
	rim.outer_radius = 0.45
	rim.rings = 20
	rim.ring_segments = 8
	part(root, cyl(0.42, 0.22, 0.3, 20), am, Vector3(sc.x, sc.y + 1.27, sc.z))
	part(root, rim, am, Vector3(sc.x, sc.y + 1.42, sc.z), Vector3.ZERO, Vector3.ONE, false)
	part(root, cyl(0.36, 0.36, 0.03, 16), mat("#17120e"), Vector3(sc.x, sc.y + 1.42, sc.z), Vector3.ZERO, Vector3.ONE, false)
	var wax := mat("#a8987a", "", 0.7)
	for q in [[-0.82, 0.42, 0.2], [-0.7, 0.56, 0.11], [-0.88, -0.3, 0.14], [0.78, 0.5, 0.16], [0.9, 0.34, 0.09], [0.8, -0.45, 0.22]]:
		part(root, cyl(0.034, 0.038, q[2], 10), wax, Vector3(sc.x + q[0], sc.y + 1.13 + q[2] * 0.5, sc.z + q[1]), Vector3.ZERO, Vector3.ONE, false)

	# The Kingsroad's waystone and the fort's: only what blocks the way. crypt.gd puts up the stones.
	var ws: Dictionary = d["waystone"]
	var wp := tw(ws["at"][0], ws["at"][1])
	wd.soften(int(ws["at"][0]), int(ws["at"][1]))
	_soften_rect(int(ws["fence_x0"]), int(ws["fence_y"]), int(ws["fence_x1"]), int(ws["fence_y"]))
	wd.add_shape(0, wp.x, wp.z, 0.62, 0.0)
	if wd.cr.has("fort_waystone"):
		var fw: Array = wd.cr["fort_waystone"]["at"]
		var fp := tw(float(fw[0]), float(fw[1]))
		wd.add_shape(0, fp.x, fp.z, 0.62, 0.0)
	var fq := tw((float(ws["fence_x0"]) + float(ws["fence_x1"])) / 2.0, float(ws["fence_y"]) - 1.0)
	_solid(part(root, box(0.25, 1.4, 0.25), wood, Vector3(fq.x - 2.5, fq.y + 0.7, fq.z)))
	_solid(part(root, box(0.25, 1.4, 0.25), wood, Vector3(fq.x + 2.5, fq.y + 0.7, fq.z)))
	_solid(part(root, box(5.3, 0.25, 0.25), wood, Vector3(fq.x, fq.y + 1.2, fq.z)))
	part(root, box(5.3, 0.25, 0.25), wood, Vector3(fq.x, fq.y + 0.6, fq.z))
	flag_pole(wp.x - 1.8, wp.z - 1.2, 5.0)

	# Stillwater Pond reeds and lily pads
	var rr := RandomNumberGenerator.new()
	rr.seed = 3
	var pb := {}
	var pond: Dictionary = d["ponds"][0]
	var px: float = pond["x"]
	var py: float = pond["y"]
	for k in 160:
		var an := rr.randf() * TAU
		var rx := (px + cos(an) * (9.2 + rr.randf() * 1.5)) * C
		var rz := (py + sin(an) * (6.8 + rr.randf() * 1.4)) * C
		var v := rr.randf()
		_add(pb, "reed", Vector3(rx, wd.ground_y(rx, rz) + 0.4, rz), Basis.from_euler(Vector3((v - 0.5) * 0.3, 0, (v - 0.5) * 0.3)), hsl(0.2, 0.4, 0.35))
	for k in 26:
		var an2 := rr.randf() * TAU
		var rad := rr.randf() * 6.0
		var v2 := rr.randf()
		_add(pb, "lily", Vector3((px + cos(an2) * rad) * C, WD.WATER_Y + 0.03, (py + sin(an2) * rad * 0.7) * C), Basis.from_scale(Vector3.ONE * (0.6 + v2 * 0.6)), hsl(0.28, 0.5, 0.3))
	_flush(pb)


func _barrow_ruins(sr: Dictionary) -> void:
	var center_x: float = float(sr["x"])
	var center_y: float = float(sr["y"])
	var center := tw(center_x, center_y)
	var ruin_stone: Material = _stone_mat("wall", "#77776f", Color("#a7a28f"))
	var wall_stone: Material = _stone_mat("rock", "#686960", Color("#969486"))
	var paving: Material = _stone_mat("rock", "#77766d", Color("#999486"))
	var rune_mat: Material = mat("#66c9c1", "#2f8982", 0.55)
	var rows := [-5.0, 1.0, 7.0, 13.0]

	for s in wd.stones:
		var sp := tw(float(s.x), float(s.y))
		var ht: float = 3.4 + ((int(s.x) * 7 + int(s.y)) % 3) * 0.6
		var yaw := atan2(sp.x - center.x, sp.z - center.z) + 0.26
		var glyph := Node3D.new()
		glyph.position = Vector3(sp.x, sp.y - 0.3, sp.z)
		glyph.rotation.y = yaw + PI
		root.add_child(glyph)
		var mark_y := ht * 0.55
		part(glyph, box(0.06, 1.3, 0.035), rune_mat, Vector3(0, mark_y, -0.46), Vector3.ZERO, Vector3.ONE, false)
		part(glyph, box(0.34, 0.055, 0.035), rune_mat, Vector3(0, mark_y + 0.28, -0.46), Vector3(0, 0, 0.4), Vector3.ONE, false)
		part(glyph, box(0.28, 0.055, 0.035), rune_mat, Vector3(0, mark_y - 0.22, -0.46), Vector3(0, 0, -0.45), Vector3.ONE, false)

	for i in 16:
		var a := float(i) / 16.0 * TAU
		var p := tw(center_x + cos(a) * 2.7, center_y + sin(a) * 2.7)
		var slab_mat: Material = paving if i % 3 != 0 else wall_stone
		part(root, box(2.0, 0.16, 1.15), slab_mat, p + Vector3(0, 0.08, 0),
			Vector3(0, a + PI * 0.5, 0), Vector3.ONE, false)

	var entrance: Dictionary = wd.cr["entrance"]
	var outside: Array = entrance["outside_tile"]
	var path_yaw := atan2(float(outside[0]) - center_x, float(outside[1]) - center_y)
	for step in range(1, 7):
		var t := float(step) / 6.0
		var tile_x := lerpf(center_x, float(outside[0]), t)
		var tile_y := lerpf(center_y, float(outside[1]), t)
		var p := tw(tile_x, tile_y)
		var width := 3.4 if step < 4 else 2.25
		var path_mat: Material = paving if step % 2 == 0 else wall_stone
		part(root, box(width, 0.16, 1.65), path_mat, p + Vector3(0, 0.08, 0),
			Vector3(0, path_yaw, 0), Vector3.ONE, false)

	for side in [-1, 1]:
		var sx := float(side)
		for row in rows.size():
			var tile_y := center_y + float(rows[row])
			var p := tw(center_x + sx * 8.0, tile_y)
			wd.soften(roundi(center_x + sx * 8.0), roundi(tile_y))
			var height_index := (row + (1 if side > 0 else 0)) % 3
			var shaft_h: float = [5.2, 4.7, 5.8][height_index]
			var lean := 0.035 * sx
			if side > 0 and row == 3:
				lean = -0.13
			var shaft := part(root, cyl(0.58, 0.82, shaft_h, 8), ruin_stone,
				Vector3(p.x, p.y + shaft_h * 0.5, p.z), Vector3(0, 0, lean))
			_solid(shaft, 0)
			part(root, box(1.75, 0.35, 1.75), wall_stone, Vector3(p.x, p.y + 0.18, p.z))
			if not (side > 0 and row == 3):
				part(root, box(1.55, 0.4, 1.55), wall_stone, Vector3(p.x, p.y + shaft_h + 0.18, p.z))

			if side > 0 and row == 3:
				var fallen := part(root, cyl(0.4, 0.45, 3.7, 8), ruin_stone,
					Vector3(p.x - 1.2, p.y + 0.42, p.z + 0.7), Vector3(PI * 0.5, 0, 0.1))
				_solid(fallen, 0)

		for segment in range(rows.size() - 1):
			var tile_y := center_y + (float(rows[segment]) + float(rows[segment + 1])) * 0.5
			var p := tw(center_x + sx * 8.0, tile_y)
			var wall_h := 1.35 if segment != 1 else 0.75
			var fragment := part(root, box(0.55, wall_h, 4.4), wall_stone,
				Vector3(p.x, p.y + wall_h * 0.5, p.z), Vector3(0, 0, sx * 0.035))
			_solid(fragment)

	var rubble_offsets := [
		Vector2(-10.0, -2.0), Vector2(10.0, -1.0),
		Vector2(-10.5, 5.0), Vector2(10.5, 6.5),
		Vector2(-10.0, 11.0), Vector2(10.0, 12.0)
	]
	for i in rubble_offsets.size():
		var offset: Vector2 = rubble_offsets[i]
		var p := tw(center_x + offset.x, center_y + offset.y)
		wd.soften(roundi(center_x + offset.x), roundi(center_y + offset.y))
		var rubble := part(root, box(1.5, 0.8, 1.1), wall_stone, p + Vector3(0, 0.4, 0),
			Vector3(0.04 * float(i % 2), float(i) * 0.31, 0.08 * float((i + 1) % 2)))
		_solid(rubble)


# ---------------- Barrow of the Stones ----------------
func _barrow_mound() -> void:
	var e: Dictionary = wd.cr["entrance"]
	var mnd: Array = e["mound"]
	var c: Vector3 = tw(float(mnd[0]), float(mnd[1]))
	var earth: Material = mat("#4f6a32")
	if assets != null and assets.has_tex("ground"):
		earth = assets.surface_mat("ground", Color("#8fae4c"))
	var mound := part(root, sph(1.0, 24, 12), earth, c + Vector3(0, -1.25, 0), Vector3.ZERO, Vector3(float(mnd[2]) * C * 0.95, 2.8, float(mnd[3]) * C * 0.95))
	# The mound blocks where its slope rises past knee height, not at its tile edge.
	for ty in range(int(floor(float(mnd[1]) - float(mnd[3]))), int(ceil(float(mnd[1]) + float(mnd[3]))) + 1):
		for tx in range(int(floor(float(mnd[0]) - float(mnd[2]))), int(ceil(float(mnd[0]) + float(mnd[2]))) + 1):
			var ex: float = (tx - float(mnd[0])) / float(mnd[2])
			var ey: float = (ty - float(mnd[1])) / float(mnd[3])
			if ex * ex + ey * ey <= 1.0 and wd.gt(tx, ty) == WD.WL:
				wd.soften(tx, ty)
	_solid(mound, 2)
	var dtile: Array = e["door_tile"]
	var d: Vector3 = tw(float(dtile[0]), float(dtile[1]))
	var gy: float = wd.ground_y(d.x, d.z - 1.0)
	var z0 := d.z - 1.1
	var st_m: Material = stone if stone != null else mat("#8a857b")
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = Color("#050404")
	# a short passage of standing slabs with a capstone, sunk into the mound
	part(root, box(2.0, 2.9, 3.0), dark, Vector3(d.x, gy + 1.3, z0 - 1.0), Vector3.ZERO, Vector3.ONE, false)
	for sx in [-1.0, 1.0]:
		_solid(part(root, box(0.8, 3.4, 3.4), st_m, Vector3(d.x + sx * 1.45, gy + 1.5, z0 - 0.9), Vector3(0, 0, sx * 0.04)))
	part(root, box(4.2, 0.9, 3.8), st_m, Vector3(d.x, gy + 3.4, z0 - 0.9), Vector3(0.03, 0, 0))
	part(root, box(3.0, 0.25, 1.2), st_m, Vector3(d.x, gy + 0.05, z0 + 0.6))
	if assets != null:
		var gate: Node3D = assets.crypt_gate_node(Vector2(1.9, 2.7))
		gate.position = Vector3(d.x, gy, z0 + 0.82)
		root.add_child(gate)
	var gate_light := OmniLight3D.new()
	gate_light.light_color = Color("#ffd18c")
	gate_light.light_energy = 1.4
	gate_light.omni_range = 5.5
	gate_light.position = Vector3(d.x, gy + 1.5, z0 + 0.68)
	root.add_child(gate_light)


func _barrow_sconces() -> void:
	var e: Dictionary = wd.cr["entrance"]
	var dtile: Array = e["door_tile"]
	var d: Vector3 = tw(float(dtile[0]), float(dtile[1]))
	var gy: float = wd.ground_y(d.x, d.z - 1.0)
	var z0 := d.z - 1.1
	for sx in [-1.0, 1.0]:
		crypt_build._wall_sconce(Vector3(d.x + sx * 1.45, gy + 1.9, z0 + 0.88), 0.0)
		var light := OmniLight3D.new()
		light.light_color = Color("#ffad62")
		light.omni_range = 6.0
		light.light_energy = 0.0
		light.position = Vector3(d.x + sx * 1.45, gy + 2.72, z0 + 1.25)
		root.add_child(light)
		torch_lights.append(light)


## Instanced copies of one mesh, split into 16 m chunks so every chunk gets its nearby torch lights
## (the Compatibility renderer lights each object with at most 8 lights).
func _mm(mesh: Mesh, m: Material, xfs: Array, shadow: bool) -> void:
	var groups := {}
	for x0 in xfs:
		var xf: Transform3D = x0
		var k := Vector2i(int(floor(xf.origin.x / 16.0)), int(floor(xf.origin.z / 16.0)))
		if not groups.has(k):
			groups[k] = []
		groups[k].append(xf)
	for k in groups:
		_mm_one(mesh, m, groups[k], shadow)


func _mm_one(mesh: Mesh, m: Material, xfs: Array, shadow: bool) -> void:
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


## A real prop from assets/dungeon sized to a height in metres, or null.
func _prop(kind: String, h: float, pos: Vector3, ry: float) -> Node3D:
	if assets == null:
		return null
	var r: Dictionary = assets.prop(kind)
	if r.is_empty():
		return null
	var bb: AABB = r["aabb"]
	var sc := h / maxf(bb.size.y, 0.01)
	var mi := MeshInstance3D.new()
	mi.mesh = r["mesh"]
	mi.scale = Vector3.ONE * sc
	mi.position = pos + Vector3(0, -bb.position.y * sc, 0)
	mi.rotation.y = ry
	root.add_child(mi)
	return mi


## A real prop at its own size (the Quaternius kit is in metres), or null when it is missing.
func _decor(kind: String, pos: Vector3, ry: float, sc: float = 1.0, ground: bool = true) -> Node3D:
	if assets == null:
		return null
	var r: Dictionary = assets.prop(kind)
	if r.is_empty():
		return null
	var bb: AABB = r["aabb"]
	var mi := MeshInstance3D.new()
	mi.mesh = r["mesh"]
	mi.scale = Vector3.ONE * sc
	mi.position = pos + (Vector3(0, -bb.position.y * sc, 0) if ground else Vector3.ZERO)
	mi.rotation.y = ry
	root.add_child(mi)
	return mi


# ---------------- mountains beyond the map ----------------
## A ring of rocky, grass-footed mountains outside the playable map, so the forest edge has a
## skyline behind it. They sit on a flat ground skirt, have no collision and cast no shadows.
func _mountains() -> void:
	var mw := W * C
	var mh := H * C
	var g := Node3D.new()
	g.name = "Mountains"
	root.add_child(g)
	# Ground skirt round the map, a little below its edge, so the mountains don't float on sky.
	var sk := StandardMaterial3D.new()
	sk.albedo_color = Color("#3d5230")
	sk.roughness = 1.0
	var pad := 320.0
	for r in [Rect2(-pad, -pad, mw + pad * 2.0, pad), Rect2(-pad, mh, mw + pad * 2.0, pad), Rect2(-pad, 0, pad, mh), Rect2(mw, 0, pad, mh)]:
		var pm := PlaneMesh.new()
		pm.size = r.size + Vector2(4, 4)
		var mi := MeshInstance3D.new()
		mi.mesh = pm
		mi.material_override = sk
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(r.position.x + r.size.x / 2.0, -1.2, r.position.y + r.size.y / 2.0)
		g.add_child(mi)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	var rng := RandomNumberGenerator.new()
	rng.seed = 7041
	var noise := FastNoiseLite.new()
	noise.seed = 91
	noise.frequency = 0.035
	noise.fractal_octaves = 4
	# Walk the outline of the map and drop a mountain every so often, in two staggered rows.
	var per := 2.0 * (mw + mh)
	var d := 0.0
	var row := 0
	while d < per:
		var px: float
		var pz: float
		var nx: float
		var nz: float
		if d < mw:
			px = d; pz = 0.0; nx = 0.0; nz = -1.0
		elif d < mw + mh:
			px = mw; pz = d - mw; nx = 1.0; nz = 0.0
		elif d < 2.0 * mw + mh:
			px = mw - (d - mw - mh); pz = mh; nx = 0.0; nz = 1.0
		else:
			px = 0.0; pz = mh - (d - 2.0 * mw - mh); nx = -1.0; nz = 0.0
		var hgt := rng.randf_range(90.0, 130.0) + (85.0 if row % 2 == 1 else 0.0)
		var rad := hgt * rng.randf_range(0.75, 0.95)
		# Keep the foot of each mountain outside the map, so no slope runs into the playable area.
		var far := rad * 1.2 + 20.0 + rng.randf_range(0.0, 20.0) + (50.0 if row % 2 == 1 else 0.0)
		var mi := MeshInstance3D.new()
		mi.mesh = _mountain_mesh(rad, hgt, noise, rng.randf() * 1000.0)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(px + nx * far + rng.randf_range(-15, 15), -1.5, pz + nz * far + rng.randf_range(-15, 15))
		mi.rotation.y = rng.randf() * TAU
		g.add_child(mi)
		d += rng.randf_range(55.0, 85.0)
		row += 1


## One mountain: a radial grid lifted into a rough peak, coloured by height and steepness
## (grass at the foot, bare rock above, pale stone on the tallest tops).
func _mountain_mesh(rad: float, hgt: float, noise: FastNoiseLite, off: float) -> ArrayMesh:
	var RINGS := 14
	var SEG := 36
	var pts: Array = []
	for ri in range(RINGS + 1):
		var row: Array = []
		var t := float(ri) / RINGS
		for si in range(SEG):
			var a := TAU * si / SEG
			var dir := Vector2(cos(a), sin(a))
			var rr := rad * t * (1.0 + 0.25 * noise.get_noise_2d(off + a * 30.0, off))
			var base := pow(1.0 - t, 1.35)
			var rough := noise.get_noise_2d(off + dir.x * rr, off + dir.y * rr)
			var y := hgt * base * (1.0 + 0.35 * rough) + (1.0 - t) * t * hgt * 0.25 * noise.get_noise_2d(off * 2.0 + a * 12.0, rr)
			if ri == RINGS:
				y = 0.0
			row.append(Vector3(dir.x * rr, maxf(y, 0.0), dir.y * rr))
		pts.append(row)
	var top := Vector3(0, hgt * (1.0 + 0.2 * noise.get_noise_2d(off, off)), 0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tall := hgt > 150.0
	var tri := func(a: Vector3, b: Vector3, c: Vector3) -> void:
		var nrm := (c - a).cross(b - a).normalized()
		for v in [a, b, c]:
			var f := clampf(v.y / maxf(hgt, 1.0), 0.0, 1.0)
			var col := Color("#4b6634").lerp(Color("#6b665c"), smoothstep(0.08, 0.32, f + (1.0 - nrm.y) * 0.25))
			col = col.lerp(Color("#8c877d"), smoothstep(0.45, 0.8, f))
			if tall:
				col = col.lerp(Color("#d6d9dc"), smoothstep(0.78, 0.92, f) * clampf(nrm.y * 1.4, 0.0, 1.0))
			st.set_color(col)
			st.set_normal(nrm)
			st.add_vertex(v)
	for si in range(SEG):
		var s2 := (si + 1) % SEG
		tri.call(top, pts[1][si], pts[1][s2])
		for ri in range(1, RINGS):
			var a: Vector3 = pts[ri][si]
			var b: Vector3 = pts[ri][s2]
			var c: Vector3 = pts[ri + 1][si]
			var e: Vector3 = pts[ri + 1][s2]
			tri.call(a, c, e)
			tri.call(a, e, b)
	return st.commit()
