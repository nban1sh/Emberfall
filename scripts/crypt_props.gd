## Models for the deep crypt levels (4 to 12): cell bars, cages, racks, cistern water, cave rock,
## mushrooms, goblin camps, webs, mine timbers, the vault's obelisks, lava and ember light, plus the
## waystones, story pieces and stair seals on every level. Owned by the deep-crypt thread (Dec 19).
## crypt_builder.gd calls build_level(n) while it builds level n, with wb.root set to that level's node.
extends RefCounted

const WallWriting := preload("res://scripts/wall_writing.gd")
const CryptCave = preload("res://scripts/crypt_cave.gd")
const WATER_SHADER := preload("res://assets/shaders/crypt_water.gdshader")

var cb                      # crypt_builder.gd
var _m := {}                # cached materials
var _rocks: Array = []      # meshes from assets/nature-extra/rocks-made
var _web_tex: ImageTexture
const WEB_REACH := 4.0      # how far a web looks for rock to hang on
var _crack_tex: ImageTexture
var _lava_mat: ShaderMaterial
var rng := RandomNumberGenerator.new()

const ROCKS := "res://assets/nature-extra/rocks-made/rocks_grey.glb"


func _wb():
	return cb.wb


func _wd():
	return cb.wd


func _root() -> Node3D:
	return cb.wb.root


func build_level(n: int) -> void:
	rng.seed = 5150 + n * 17
	var wd = _wd()
	for p0 in wd.cr.get("props", []):
		var p: Dictionary = p0
		if int(p.get("level", 0)) != n:
			continue
		var at: Array = p["at"]
		var pos: Vector3 = wd.ct(float(at[0]), float(at[1]))
		_prop(str(p["kind"]), pos, deg_to_rad(float(p.get("rot", 0.0))), float(p.get("scale", 1.0)), p)
	for w0 in wd.cr.get("water", []):
		if int(w0.get("level", 0)) == n:
			_water(w0)
	var lava: Array = []
	for t in wd.cr.get("lava", []):
		if wd.crypt_level(float(t[0])) == n:
			lava.append(t)
	if not lava.is_empty():
		_lava(lava)
	for w in cb.waystones:
		if int(w["level"]) == n:
			w["node"] = _waystone(w["pos"])
	for l in cb.lore:
		if int(l["level"]) == n:
			l["node"] = _wall_lore(l) if l["wall_art"] != null and cb.cave != null else _lore_mark(l["pos"], str(l["kind"]))
			if str(l["kind"]) == "journal":
				l["pos"] = l["node"].position


# ---------------- materials ----------------
func _mat(key: String) -> Material:
	if _m.has(key):
		return _m[key]
	var wb = _wb()
	var m: Material
	match key:
		"iron":
			var s := StandardMaterial3D.new()
			s.albedo_color = Color("#2b2723")
			s.metallic = 0.55
			s.roughness = 0.55
			m = s
		"rust":
			var s := StandardMaterial3D.new()
			s.albedo_color = Color("#4a3426")
			s.metallic = 0.35
			s.roughness = 0.8
			m = s
		"wood":
			m = wb.mat("#4a3524", "", 0.85)
		"darkwood":
			m = wb.mat("#2e2218", "", 0.9)
		"hide":
			var s := StandardMaterial3D.new()
			s.albedo_color = Color("#6e5238")
			s.roughness = 0.95
			s.cull_mode = BaseMaterial3D.CULL_DISABLED
			m = s
		"rag":
			var s := StandardMaterial3D.new()
			s.albedo_color = Color("#5a2a20")
			s.roughness = 1.0
			s.cull_mode = BaseMaterial3D.CULL_DISABLED
			m = s
		"bone":
			m = wb.mat("#b4a98f", "", 0.8)
		"rope":
			m = wb.mat("#7a6648", "", 1.0)
		"rock":
			m = cb.theme_mat("stone2", Color(0.52, 0.49, 0.46), 2.5)
		"rock_dark":
			m = cb.theme_mat("stone2", Color(0.34, 0.32, 0.3), 2.5)
		"brick":
			# the same stained masonry as the walls these stand between
			var wm: Material = cb._wall_mat() if cb.theme == "gaol" else null
			if wm != null:
				m = wm.duplicate()
				(m as ShaderMaterial).shader = _cut_wall()
				(m as ShaderMaterial).set_shader_parameter("broken", 0.0)
				# the cells' long flat faces take the fires full on and turn brown: less red than the cave's own walls
				(m as ShaderMaterial).set_shader_parameter("wall_tint", CELL_TINT)
			else:
				m = cb.theme_mat("bricks2", Color(0.45, 0.47, 0.44), 2.2)
		"blackstone":
			m = cb.theme_mat("stone4", Color(0.13, 0.11, 0.11), 2.0)
		"cap":
			var s := StandardMaterial3D.new()
			s.albedo_color = Color("#1a5a54")
			s.emission_enabled = true
			s.emission = Color("#18b8a4")
			s.emission_energy_multiplier = 0.9
			s.roughness = 0.6
			m = s
		"stem":
			m = wb.mat("#c8c0a8", "", 0.8)
		"egg":
			var s := StandardMaterial3D.new()
			s.albedo_color = Color("#d8d2bc")
			s.roughness = 0.35
			s.subsurf_scatter_enabled = false
			m = s
		"ember":
			var s := StandardMaterial3D.new()
			s.albedo_color = Color("#2a0c04")
			s.emission_enabled = true
			s.emission = Color("#ff5a14")
			s.emission_energy_multiplier = 3.0
			m = s
		"ember_core":
			var s := StandardMaterial3D.new()
			s.albedo_color = Color("#ff7a2a")
			s.emission_enabled = true
			s.emission = Color("#ff3a0a")
			s.emission_energy_multiplier = 5.0
			s.roughness = 0.2
			m = s
		"rune":
			var s := StandardMaterial3D.new()
			s.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			s.albedo_color = Color("#ff7a2a")
			m = s
		"rune_blue":
			var s := StandardMaterial3D.new()
			s.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			s.albedo_color = Color("#7fb4ff")
			m = s
		"rune_gold":
			var s := StandardMaterial3D.new()
			s.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			s.albedo_color = Color("#ffd690")
			m = s
		"waystone_core":
			var s := StandardMaterial3D.new()
			s.albedo_color = Color("#9fcaff")
			s.emission_enabled = true
			s.emission = Color("#4c91ff")
			s.emission_energy_multiplier = 2.4
			s.roughness = 0.3
			m = s
		"waystone_gold":
			var s := StandardMaterial3D.new()
			s.albedo_color = Color("#b58d50")
			s.metallic = 0.55
			s.roughness = 0.5
			m = s
		_:
			m = wb.mat("#808080")
	_m[key] = m
	return m


func _part(parent: Node3D, mesh: Mesh, mk: String, pos: Vector3, rot := Vector3.ZERO, shadow := true) -> MeshInstance3D:
	return _wb().part(parent, mesh, _mat(mk), pos, rot, Vector3.ONE, shadow)


func _holder(pos: Vector3, ry: float, sc := 1.0) -> Node3D:
	var h := Node3D.new()
	h.position = pos
	h.rotation.y = ry
	h.scale = Vector3.ONE * sc
	_root().add_child(h)
	return h


func _light(parent: Node3D, pos: Vector3, col: String, rng_m: float, energy: float, flicker := true) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = Color(col)
	l.omni_range = rng_m
	l.light_energy = energy
	l.omni_attenuation = 1.3
	l.position = pos
	parent.add_child(l)
	if flicker:
		# main.gd flickers every crypt light round its "base_energy" (update 11 lighting)
		l.set_meta("base_energy", energy)
		_wb().crypt_lights.append(l)
	return l


func _flame(parent: Node3D, pos: Vector3, sz := 1.0) -> Node3D:
	var f := Node3D.new()
	f.position = pos
	parent.add_child(f)
	for k in 2:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = (Vector2(0.75, 1.0) if k == 0 else Vector2(0.38, 0.6)) * sz
		qm.center_offset = Vector3(0, qm.size.y * 0.42, 0)
		q.mesh = qm
		q.material_override = cb._flame_mat(k == 1)
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.add_child(q)
	_wb().flames.append(f)
	return f


# ---------------- one prop ----------------
func _prop(kind: String, pos: Vector3, ry: float, sc: float, d: Dictionary) -> void:
	var wb = _wb()
	var C: float = cb.C
	match kind:
		"model":
			# a big piece from crypt_decor.gd on a tile of its own (barrow.json "model" names it)
			cb.decor.place(str(d["model"]), pos, ry, sc)
		"bars", "bars_broken":
			_bars(pos, ry, d["at"], int(d.get("w", 2)), kind == "bars_broken")
		"cage":
			_cage(pos, ry, bool(d.get("hang", false)))
		"rack":
			_rack(pos, ry)
		"brazier":
			cb._brazier(pos)
		"ember_bowl":
			_ember_bowl(pos)
		"stalagmite":
			_stalagmite(pos, ry, sc, false)
		"stalactite":
			_stalagmite(pos, ry, sc, true)
		"rock":
			_rock(pos, ry, sc)
		"mushrooms":
			_mushrooms(pos, ry, sc)
		"glow":
			var h := _holder(pos, 0.0)
			_light(h, Vector3(0, 1.2, 0), str(d.get("color", "#4fd8c8")), float(d.get("range", 10.0)), float(d.get("energy", 1.1)), false)
		"tent":
			_tent(pos, ry)
		"campfire":
			_campfire(pos, sc)
		"crate", "barrel":
			if cb.decor.place(kind, pos, ry) != null:
				pass
			elif kind == "barrel":
				cb.crypt_barrel(pos, ry)
			elif wb._prop(kind, 0.8, pos, ry) == null:
				_part(_holder(pos, ry), wb.box(0.8, 0.8, 0.8), "wood", Vector3(0, 0.4, 0))
		"sack_pile":
			if cb.decor.place("sacks", pos, ry) != null:
				return
			var h := _holder(pos, ry)
			for k in 3:
				var s := SphereMesh.new()
				s.radius = 0.32
				s.height = 0.5
				_part(h, s, "hide", Vector3((k - 1) * 0.42, 0.24, rng.randf_range(-0.15, 0.15)))
		"web":
			_web(pos, ry)
		"egg_sac":
			_eggs(pos, ry)
		"timber":
			_timber(pos, ry, float(d.get("half", 0.95)))
		"pick_pile":
			_picks(pos)
		"broken_wall":
			_broken_wall(pos)
		"ledge":
			_ledge(pos, float(d["wide"]), float(d["high"]))
		"totem":
			_totem(pos, ry)
		"ember_altar":
			_ember_altar(pos)
		"obelisk":
			_obelisk(pos, sc)
		"altar":
			_altar(pos)
		"ember_crack":
			_crack(pos, ry)
		"ember_heart":
			_ember_heart(pos)
		"chain_pit":
			_chain_pit(pos)


# ---------------- the gaol ----------------
const CELL_TINT := Color(0.63, 0.855, 0.87)   # the gaol's walls are (0.72, 0.88, 0.88) in crypt_builder.gd


## Iron bars filling a cell's front, in a frame of cut stone: a header up to the ceiling and a jamb at
## each end. The cave's outline is smoothed, so a wall ends in a rounded nose some way short of the bars;
## the jambs stand in the rock tiles beside them and square it off, so nothing shows between the two.
## at: the middle of the front in crypt tiles, on the line between the cell and the hall; w: tiles wide.
func _bars(pos: Vector3, ry: float, at: Array, w: int, broken: bool) -> void:
	var wb = _wb()
	var width: float = w * cb.C
	var h := _holder(pos, ry)
	var bh := BARS_H
	var iron: Mesh = cb.decor.mesh("cell_bars_broken" if broken else "cell_bars", cb.theme)
	_bars_frame(h, pos, at, w, broken)
	if iron != null:
		var mi := MeshInstance3D.new()
		mi.mesh = iron                  # made 6 m wide
		mi.scale = Vector3(width / 6.0, 1, 1)
		h.add_child(mi)
		return
	var n := int(width / 0.17)
	for i in n + 1:
		var x := -width * 0.5 + i * width / n
		if broken and absf(x) < width * 0.28:
			continue
		_part(h, wb.cyl(0.028, 0.028, bh, 6), "iron", Vector3(x, bh * 0.5, 0), Vector3.ZERO, false)
	for yy in [0.12, 1.15, bh - 0.05]:
		_part(h, wb.box(width, 0.07, 0.07), "iron", Vector3(0, yy, 0), Vector3.ZERO, false)
	if broken:
		# the door torn half off its hinges, hanging open into the corridor
		var door := Node3D.new()
		door.position = Vector3(-width * 0.28, 0, 0)
		door.rotation.y = deg_to_rad(-70.0 if rng.randf() < 0.5 else -110.0)
		h.add_child(door)
		var dw := width * 0.56
		for i in 5:
			_part(door, wb.cyl(0.026, 0.026, 2.5, 6), "rust", Vector3(dw * (0.1 + i * 0.2), 1.35, 0), Vector3.ZERO, false)
		for yy in [0.2, 1.3, 2.55]:
			_part(door, wb.box(dw, 0.06, 0.06), "rust", Vector3(dw * 0.5, yy, 0), Vector3.ZERO, false)
		door.rotation.z = deg_to_rad(4.0)


## The walls' own shader, cut away where the stone would hide the player, as pillars are (crypt_light.gdshaderinc).
## A cell's front is built in the open floor, so the camera can end up behind it. The cave's walls don't need
## the cut, and without it they are cheaper to draw.
static var _cut_sh: Shader

static func _cut_wall() -> Shader:
	if _cut_sh == null:
		_cut_sh = Shader.new()
		_cut_sh.code = (load("res://assets/shaders/crypt_wall.gdshader") as Shader).code.replace("void fragment() {", """void fragment() {
	if (!IN_SHADOW_PASS && in_the_way(VERTEX, (VIEW_MATRIX * vec4(crypt_player, 1.0)).xyz, wpos.y - crypt_player.y, FRAGCOORD.xy)) {
		discard;
	}""")
	return _cut_sh


const BARS_H := 3.2          # the bars' height, where the stone header begins
const JAMB := 1.0            # how far a jamb reaches into the rock beside the bars: half a tile, so two cells' jambs meet
const JAMB_OUT := 0.3        # and how far it stands out into the hall
const JAMB_IN := 1.3         # and back along the cell's side, past the wall's rounded end


## The stone round a cell's front, as one mesh. Where the map has opened the ground beside a barred cell,
## bars run back along that side too. An opened cell's header carries on to meet the next one's.
func _bars_frame(h: Node3D, pos: Vector3, at: Array, w: int, broken: bool) -> void:
	var wd = _wd()
	var c: float = cb.C
	var half := w * c * 0.5
	var back := bars_back(wd, at)
	var row := int(floor(float(at[1]))) if back < 0 else int(ceil(float(at[1])))
	var roof := _roof_over(pos, half + JAMB) - pos.y
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var left := -half
	var right := half
	for s in [-1, 1]:
		var tx := int(round(float(at[0]) + s * (w + 1) * 0.5))
		var reach := half + JAMB
		if not wd.crypt_floor(tx, row):
			# z runs from the hall to the cell
			_stone(st, Vector3(s * (half - 0.12), 0, -back * JAMB_OUT), Vector3(s * reach, roof, back * JAMB_IN))
		elif not broken:
			var line: float = s * (half - 0.2)
			reach = half + 0.1      # the bars turn the corner at a post
			_stone(st, Vector3(s * (half - 0.5), 0, -back * JAMB_OUT), Vector3(s * reach, roof, back * 0.3))
			var n := 0
			while n < w and wd.crypt_floor(tx, row + back * n):
				_side_bars(h, Vector3(line, 0, back * (n + 0.5) * c))
				n += 1
			var end := n * c
			_stone(st, Vector3(line - 0.2, BARS_H, 0), Vector3(line + 0.2, roof, back * (end + 0.5)))
			# where they end against the corner of a wall
			_stone(st, Vector3(s * (half - 0.5), 0, back * (end - 0.2)), Vector3(s * (half + JAMB), roof, back * (end + JAMB)))
		if s < 0:
			left = -reach
		else:
			right = reach
	# a hair thinner than the jambs stand out, so no two faces lie in one plane
	_stone(st, Vector3(left, BARS_H, -JAMB_OUT + 0.01), Vector3(right, roof - 0.02, JAMB_OUT - 0.01))
	_part(h, st.commit(), "brick", Vector3.ZERO)


## Which way the cell lies from its bars: -1 up the map, 1 down it.
static func bars_back(wd, at: Array) -> int:
	for q in wd.cr.get("rooms", []):
		if str(q.get("kind", "")) == "cell" and float(at[0]) > float(q["x"]) - 0.5 and float(at[0]) < float(q["x"]) + float(q["w"]) - 0.5:
			if is_equal_approx(float(q["y"]) + float(q["h"]) - 0.5, float(at[1])):
				return -1
			if is_equal_approx(float(q["y"]) - 0.5, float(at[1])):
				return 1
	return 1


## Just above the highest the ceiling gets near a cell's front.
func _roof_over(pos: Vector3, reach: float) -> float:
	var top: float = cb.ch
	if cb.cave != null:
		for i in range(-4, 5):
			for z in [-1.5, 0.0, 1.5]:
				top = maxf(top, cb.cave.ceil_h(Vector2(pos.x + reach * i / 4.0, pos.z + z)))
	return pos.y + top + 0.3


func _side_bars(h: Node3D, pos: Vector3) -> void:
	var m: Mesh = cb.decor.mesh("cell_side", cb.theme)
	if m == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = pos
	mi.rotation.y = PI * 0.5
	h.add_child(mi)


## A block of masonry between two corners, shaded as the cave shades its own walls (crypt_cave.gd): darker toward
## the foot and up into the dark. Left white it comes out half as bright again, and browner than the walls beside it.
func _stone(st: SurfaceTool, a: Vector3, b: Vector3) -> void:
	var box := BoxMesh.new()
	box.size = (b - a).abs()
	box.subdivide_height = int(box.size.y / 0.5)     # the shading is per corner: cut it often enough up the height
	var arr := box.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var wall_h := float(CryptCave.LOOKS["gaol"]["wall_h"])
	for i in arr[Mesh.ARRAY_INDEX]:
		var v: Vector3 = verts[i] + (a + b) * 0.5
		var shade := 0.8 * lerpf(0.65, 1.0, clampf(v.y / 1.5, 0.0, 1.0)) * lerpf(1.0, 0.7, clampf((v.y - wall_h + 1.0) / 3.0, 0.0, 1.0))
		st.set_color(Color(shade, shade * 0.97, shade * 0.93))
		st.set_normal(norms[i])
		st.add_vertex(v)


## A round iron cage, standing or hung from a chain, with bones inside.
func _cage(pos: Vector3, ry: float, hang: bool) -> void:
	# the model hangs from its origin on a chain, or stands on it
	if cb.decor.place("cage_hang" if hang else "cage", pos + Vector3(0, 6.3 if hang else 0.0, 0), ry) != null:
		if hang:
			_chain_up(pos, 6.3)
		return
	var wb = _wb()
	var base_y := 2.0 if hang else 0.0
	var h := _holder(pos + Vector3(0, base_y, 0), ry)
	var r := 0.55
	var ht := 1.7
	for i in 10:
		var a := i / 10.0 * TAU
		_part(h, wb.cyl(0.022, 0.022, ht, 5), "iron", Vector3(cos(a) * r, ht * 0.5, sin(a) * r), Vector3.ZERO, false)
	for yy in [0.03, ht]:
		var t := TorusMesh.new()
		t.inner_radius = r - 0.03
		t.outer_radius = r + 0.03
		t.rings = 16
		t.ring_segments = 6
		_part(h, t, "iron", Vector3(0, yy, 0), Vector3.ZERO, false)
	_part(h, wb.cyl(0.0, r + 0.05, 0.35, 10), "iron", Vector3(0, ht + 0.17, 0))
	# a curled-up skeleton
	var bone: Mesh = cb._bone_mesh()
	for k in 5:
		var mi := MeshInstance3D.new()
		mi.mesh = bone
		mi.material_override = _mat("bone")
		mi.scale = Vector3.ONE * rng.randf_range(0.3, 0.45)
		mi.position = Vector3(rng.randf_range(-0.25, 0.25), 0.1 + k * 0.03, rng.randf_range(-0.25, 0.25))
		mi.rotation = Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, 0)
		h.add_child(mi)
	var sk := SphereMesh.new()
	sk.radius = 0.11
	sk.height = 0.2
	_part(h, sk, "bone", Vector3(0.1, 0.16, 0.05))
	if hang:
		var top: float = cb.ch - base_y
		_part(h, wb.cyl(0.02, 0.02, top - ht, 5), "iron", Vector3(0, ht + (top - ht) * 0.5, 0), Vector3.ZERO, false)


## Chain from height h to the cave's roof.
func _chain_up(pos: Vector3, h: float) -> void:
	var roof: float = cb.cave.ceil_h(Vector2(pos.x, pos.z)) if cb.cave != null else cb.ch
	while h < roof:
		cb.decor.place("chain_run", pos + Vector3(0, h, 0), 0.0)
		h += 2.6


## A stretching rack: a heavy table with rollers at both ends and rope.
func _rack(pos: Vector3, ry: float) -> void:
	if cb.decor.place("rack", pos, ry) != null:
		return
	var wb = _wb()
	var h := _holder(pos, ry)
	for sx in [-0.95, 0.95]:
		for sz in [-0.4, 0.4]:
			_part(h, wb.box(0.14, 0.85, 0.14), "darkwood", Vector3(sx, 0.42, sz))
		_part(h, wb.cyl(0.09, 0.09, 1.0, 10), "darkwood", Vector3(sx, 0.92, 0), Vector3(PI * 0.5, 0, 0))
	_part(h, wb.box(2.1, 0.12, 0.95), "wood", Vector3(0, 0.82, 0))
	for sz in [-0.2, 0.2]:
		_part(h, wb.cyl(0.015, 0.015, 1.7, 4), "rope", Vector3(0, 0.95, sz), Vector3(0, 0, PI * 0.5), false)
	var dm: Node3D = wb._prop("bones", 0.3, pos + Vector3(0, 0.88, 0), ry)


## The Chain Pit's middle: a round iron grate over a red-lit drop, chains hanging from the dark above.
func _chain_pit(pos: Vector3) -> void:
	if cb.decor.place("chain_pit", pos, 0.0) != null:
		var glow := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 2.4
		disc.bottom_radius = 2.4
		disc.height = 0.02
		disc.radial_segments = 24
		var red := StandardMaterial3D.new()
		red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		red.albedo_color = Color("#3a0a04")
		glow.mesh = disc
		glow.material_override = red
		glow.position = pos + Vector3(0, 0.03, 0)
		glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_root().add_child(glow)
		for k in 6:
			var a := k / 6.0 * TAU
			var at := pos + Vector3(cos(a) * 3.2, 0, sin(a) * 3.2)
			var top := rng.randf_range(5.9, 6.9)
			cb.decor.place("chain_hook", at + Vector3(0, top, 0), rng.randf() * TAU)
			_chain_up(at, top)
		_light(_holder(pos, 0.0), Vector3(0, 0.6, 0), "#ff3a14", 9.0, 1.8, false)
		return
	var wb = _wb()
	var h := _holder(pos, 0.0)
	var t := TorusMesh.new()
	t.inner_radius = 2.3
	t.outer_radius = 2.8
	t.rings = 24
	_part(h, t, "brick", Vector3(0, 0.12, 0))
	var hole := CylinderMesh.new()
	hole.top_radius = 2.35
	hole.bottom_radius = 2.35
	hole.height = 0.04
	hole.radial_segments = 24
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color("#120302")
	hm.emission_enabled = true
	hm.emission = Color("#5a0e04")
	hm.emission_energy_multiplier = 1.2
	wb.part(h, hole, hm, Vector3(0, 0.02, 0), Vector3.ZERO, Vector3.ONE, false)
	for i in 9:
		_part(h, wb.box(4.6, 0.08, 0.1), "iron", Vector3(0, 0.08, -2.0 + i * 0.5), Vector3.ZERO, false)
	for i in 9:
		_part(h, wb.box(0.1, 0.08, 4.6), "iron", Vector3(-2.0 + i * 0.5, 0.09, 0), Vector3.ZERO, false)
	for k in 6:
		var a := k / 6.0 * TAU
		var len := rng.randf_range(2.5, 4.0)
		var cp := Vector3(cos(a) * 3.2, cb.ch - len * 0.5, sin(a) * 3.2)
		_part(h, wb.cyl(0.035, 0.035, len, 5), "iron", cp, Vector3.ZERO, false)
		var hook := TorusMesh.new()
		hook.inner_radius = 0.08
		hook.outer_radius = 0.13
		_part(h, hook, "iron", cp - Vector3(0, len * 0.5 + 0.1, 0), Vector3(PI * 0.5, 0, 0), false)
	_light(h, Vector3(0, 0.6, 0), "#ff3a14", 9.0, 1.8, false)


func _water(w: Dictionary) -> void:
	var rect: Array = w["rect"]
	var wd = _wd()
	var half: Vector2 = Vector2(float(rect[2]), float(rect[3])) * cb.C * 0.5
	var mid: Vector2 = Vector2(wd.CT0 + float(rect[0]), wd.CZ0 + float(rect[1])) * cb.C + half
	var basin := w.has("sink")
	# On a flat floor it reaches a little past its tiles: under the uneven walls, and out where the shore breaks up.
	if not basin:
		half += Vector2.ONE * 1.2
	# A fine enough grid to carry how deep the water is (in UV.x, 0 at the shore), which the shader fades it by.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var nx := ceili(half.x * 2.0)
	var nz := ceili(half.y * 2.0)
	for j in nz + 1:
		for i in nx + 1:
			var p: Vector2 = Vector2(float(i) / nx * 2.0 - 1.0, float(j) / nz * 2.0 - 1.0) * half
			var deep := minf(half.x - absf(p.x), half.y - absf(p.y))
			if basin:
				deep = (wd.sink(mid.x + p.x, mid.y + p.y) - wd.BASIN_BRIM) * 6.0
			st.set_uv(Vector2(deep, 0.0))
			st.add_vertex(Vector3(p.x, 0.0, p.y))
	for j in nz:
		for i in nx:
			var a := j * (nx + 1) + i
			for k in [a, a + 1, a + nx + 2, a, a + nx + 2, a + nx + 1]:
				st.add_index(k)
	var m := ShaderMaterial.new()
	m.shader = WATER_SHADER
	m.set_shader_parameter("noise_tex", cb._floor_noise)
	m.set_shader_parameter("wander", 0.0 if basin else 1.0)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.position = Vector3(mid.x, cb.y0 + (-wd.BASIN_BRIM if basin else 0.05), mid.y)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root().add_child(mi)
	# a cold green glow off the water
	var h := _holder(mi.position, 0.0)
	_light(h, Vector3(0, 1.0, 0), "#5aa890", 12.0, 0.6, false)


# ---------------- the caves ----------------
func _stalagmite(pos: Vector3, ry: float, sc: float, hanging: bool) -> void:
	var wb = _wb()
	if hanging:
		var top: float = cb.cave.ceil_h(Vector2(pos.x, pos.z)) if cb.cave != null else cb.ch
		if cb.decor.place("stalactites_a" if rng.randf() < 0.6 else "stalactites_b", pos + Vector3(0, top, 0), ry, sc * rng.randf_range(1.2, 1.9)) != null:
			return
	elif cb.decor.place(["flowstone_a", "flowstone_b", "flowstone_c"][rng.randi() % 3], pos, ry, sc * rng.randf_range(1.0, 1.35)) != null:
		return
	var h := _holder(pos, ry, sc)
	var n := 1 + rng.randi_range(0, 2)
	for k in n:
		var hh := rng.randf_range(1.0, 2.6) * (1.0 if k == 0 else 0.55)
		var r := rng.randf_range(0.22, 0.42) * (1.0 if k == 0 else 0.7)
		var off := Vector3(rng.randf_range(-0.35, 0.35), 0, rng.randf_range(-0.35, 0.35)) if k > 0 else Vector3.ZERO
		var cm := CylinderMesh.new()
		cm.top_radius = 0.02 if not hanging else r
		cm.bottom_radius = r if not hanging else 0.02
		cm.height = hh
		cm.radial_segments = 7
		cm.rings = 3
		var y: float = hh * 0.5 if not hanging else cb.ch / sc - hh * 0.5
		var mi := _part(h, cm, "rock", off + Vector3(0, y, 0), Vector3(rng.randf_range(-0.08, 0.08), 0, rng.randf_range(-0.08, 0.08)))
	if not hanging:
		var base := SphereMesh.new()
		base.radius = 0.55
		base.height = 0.5
		_part(h, base, "rock", Vector3(0, 0.05, 0))


func _rock_meshes() -> void:
	if not _rocks.is_empty() or not ResourceLoader.exists(ROCKS):
		return
	var ps: PackedScene = load(ROCKS)
	if ps == null:
		return
	var sc: Node = ps.instantiate()
	for n in sc.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		if mi.name.begins_with("cliff"):
			continue
		_rocks.append({"mesh": mi.mesh, "name": String(mi.name)})
	sc.free()


func _rock(pos: Vector3, ry: float, sc: float) -> void:
	if cb.decor.place(["boulder_a", "boulder_b", "boulder_c"][rng.randi() % 3], pos, ry, sc * rng.randf_range(1.0, 1.4)) != null:
		return
	_rock_meshes()
	if _rocks.is_empty():
		var s := SphereMesh.new()
		s.radius = 0.6 * sc
		s.height = 0.9 * sc
		_part(_holder(pos, ry), s, "rock", Vector3(0, 0.3 * sc, 0))
		return
	var r: Dictionary = _rocks[rng.randi() % _rocks.size()]
	var mi := MeshInstance3D.new()
	mi.mesh = r["mesh"]
	var aabb: AABB = mi.mesh.get_aabb()
	var fit := 1.4 / maxf(maxf(aabb.size.x, aabb.size.z), 0.1)   # about one tile across at scale 1
	mi.scale = Vector3.ONE * fit * sc
	mi.position = pos
	mi.rotation.y = ry
	_root().add_child(mi)


func _mushrooms(pos: Vector3, ry: float, sc: float) -> void:
	var wb = _wb()
	if cb.decor.place("shrooms_a" if rng.randf() < 0.5 else "shrooms_b", pos, ry, sc * rng.randf_range(1.2, 1.9)) != null:
		return
	var h := _holder(pos, ry, sc)
	for k in rng.randi_range(3, 6):
		var hh := rng.randf_range(0.15, 0.55)
		var off := Vector3(rng.randf_range(-0.35, 0.35), 0, rng.randf_range(-0.35, 0.35))
		_part(h, wb.cyl(0.025, 0.04, hh, 6), "stem", off + Vector3(0, hh * 0.5, 0), Vector3.ZERO, false)
		var cap := SphereMesh.new()
		cap.radius = rng.randf_range(0.08, 0.2)
		cap.height = cap.radius * 0.9
		cap.is_hemisphere = true
		_part(h, cap, "cap", off + Vector3(0, hh, 0), Vector3.ZERO, false)


## A goblin hide tent: a stitched A-frame of hides over poles, a dark doorway, a skull on a stake.
func _tent(pos: Vector3, ry: float) -> void:
	var wb = _wb()
	if cb.decor.place("tent", pos, ry) != null:
		return
	var h := _holder(pos, ry)
	if not _m.has("tenthide"):
		var c: StandardMaterial3D = wb.tex_mat("#5e4a34", 9.0, 0.6, 0.6)
		c.cull_mode = BaseMaterial3D.CULL_DISABLED
		_m["tenthide"] = c
		var c2: StandardMaterial3D = wb.tex_mat("#43362a", 9.0, 0.6, 0.65)
		c2.cull_mode = BaseMaterial3D.CULL_DISABLED
		_m["tenthide2"] = c2
	var pm := PrismMesh.new()
	pm.size = Vector3(2.6, 1.9, 2.8)
	wb.part(h, pm, _m["tenthide"], Vector3(0, 0.95, 0))
	_part(h, wb.cyl(0.05, 0.05, 3.3, 6), "darkwood", Vector3(0, 1.92, 0), Vector3(PI / 2.0, 0, 0))
	for sz in [-1.0, 1.0]:
		_part(h, wb.cyl(0.05, 0.05, 2.0, 6), "darkwood", Vector3(0, 1.0, sz * 1.45))
	wb.part(h, wb.box(0.02, 0.6, 0.7), _m["tenthide2"], Vector3(0.72, 0.85, -0.5), Vector3(0, 0, -0.6))
	wb.part(h, wb.box(0.02, 0.5, 0.5), _m["tenthide2"], Vector3(-0.85, 0.65, 0.6), Vector3(0, 0, 0.6))
	var dm := PrismMesh.new()
	dm.size = Vector3(1.0, 1.2, 0.02)
	wb.part(h, dm, wb.mat("#120e0a"), Vector3(0, 0.6, 1.41))
	_part(h, wb.cyl(0.03, 0.03, 1.3, 5), "darkwood", Vector3(1.7, 0.65, 1.4))
	var sk := SphereMesh.new()
	sk.radius = 0.12
	sk.height = 0.22
	_part(h, sk, "bone", Vector3(1.7, 1.35, 1.4))


## flame: how tall the fire burns; a low one goes under a pot.
func _campfire(pos: Vector3, flame := 1.0) -> void:
	if cb.decor.place("campfire", pos, rng.randf() * TAU) != null:
		var fire := _holder(pos, 0.0)
		_flame(fire, Vector3(0, 0.15, 0), 1.3 * flame)
		_light(fire, Vector3(0, 1.3, 0), "#ff8a3a", 11.0, 2.2)
		return
	var wb = _wb()
	var h := _holder(pos, rng.randf() * TAU)
	for k in 8:
		var a := k / 8.0 * TAU
		var s := SphereMesh.new()
		s.radius = 0.16
		s.height = 0.22
		_part(h, s, "rock_dark", Vector3(cos(a) * 0.55, 0.06, sin(a) * 0.55))
	for k in 4:
		_part(h, wb.cyl(0.06, 0.07, 0.9, 6), "darkwood", Vector3(0, 0.12, 0), Vector3(PI * 0.5 - 0.35, k * PI * 0.5, 0))
	var e := SphereMesh.new()
	e.radius = 0.3
	e.height = 0.12
	_part(h, e, "ember", Vector3(0, 0.05, 0), Vector3.ZERO, false)
	_flame(h, Vector3(0, 0.15, 0), 1.3)
	_light(h, Vector3(0, 1.3, 0), "#ff8a3a", 11.0, 2.2)


func _web_texture() -> ImageTexture:
	if _web_tex != null:
		return _web_tex
	var n := 256
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var c := Vector2(n * 0.5, n * 0.5)
	var spokes := 14
	for i in spokes:
		var a := i / float(spokes) * TAU + sin(i * 2.3) * 0.08
		for t in range(0, int(n * 0.5)):
			var p := c + Vector2(cos(a), sin(a)) * t
			if p.x >= 0 and p.y >= 0 and p.x < n and p.y < n:
				img.set_pixelv(Vector2i(p), Color(1, 1, 1, 0.75))
	for ring in range(10, int(n * 0.5), 9):
		for k in 720:
			var a := k / 720.0 * TAU
			var r := ring + sin(a * spokes) * 2.5
			var p := c + Vector2(cos(a), sin(a)) * r
			if p.x >= 0 and p.y >= 0 and p.x < n and p.y < n:
				img.set_pixelv(Vector2i(p), Color(1, 1, 1, 0.55))
	img.generate_mipmaps()
	_web_tex = ImageTexture.create_from_image(img)
	return _web_tex


func _web(pos: Vector3, ry: float, flat := false) -> void:
	var m := StandardMaterial3D.new()
	if _m.has("web"):
		m = _m["web"]
	else:
		m.albedo_texture = _web_texture()
		m.albedo_color = Color(0.85, 0.85, 0.82, 0.7)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_m["web"] = m
	var q := QuadMesh.new()
	q.size = Vector2(2.6, 2.6)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Spun on the rock if there is some close by, or else spread over the floor: never hung on nothing.
	var up := rng.randf_range(1.45, 2.0)
	var lean := rng.randf_range(-0.12, 0.12)
	var roll := rng.randf_range(-0.3, 0.3)
	var rock := Vector3.ZERO if flat else _rock_by(pos, WEB_REACH)
	if rock == Vector3.ZERO:
		mi.position = Vector3(pos.x, cb.y0 + 0.04, pos.z)
		mi.rotation = Vector3(-PI * 0.5, ry + roll * 8.0, 0)
	else:
		var away := Vector2(-rock.x, -rock.z).normalized()
		mi.position = Vector3(pos.x, cb.y0 + up, pos.z) + rock + Vector3(away.x, 0, away.y) * 0.12
		mi.rotation = Vector3(lean, atan2(away.x, away.y), roll)
	_root().add_child(mi)


## From pos to the nearest rock no further than `reach`, level with the floor; zero if there is none so close.
func _rock_by(pos: Vector3, reach: float) -> Vector3:
	if cb.cave == null:
		return Vector3.ZERO
	var p := Vector2(pos.x, pos.z)
	for step in range(1, int(reach / 0.2) + 1):
		for k in 24:
			var d := Vector2.from_angle(k * TAU / 24.0) * (step * 0.2)
			if cb.cave._field(p + d)[0] <= 0.0:
				return Vector3(d.x, 0.0, d.y)
	return Vector3.ZERO


func _eggs(pos: Vector3, ry: float) -> void:
	var h := _holder(pos, ry)
	for k in rng.randi_range(4, 8):
		var s := SphereMesh.new()
		s.radius = rng.randf_range(0.12, 0.22)
		s.height = s.radius * 2.3
		s.radial_segments = 16
		s.rings = 8
		_part(h, s, "egg", Vector3(rng.randf_range(-0.4, 0.4), s.radius, rng.randf_range(-0.4, 0.4)), Vector3(rng.randf_range(-0.4, 0.4), 0, 0))
	_web(pos, ry, true)


## Mine timbers: two posts and a beam across the tunnel.
func _timber(pos: Vector3, ry: float, span: float) -> void:
	var reach: float = cb.C * span
	if cb.decor.mesh("mine_post", cb.theme) != null:
		var turn := ry + PI * 0.5
		var side := Vector3(cos(turn), 0, -sin(turn))
		for sx in [-1.0, 1.0]:
			cb.decor.place("mine_post", pos + side * sx * reach, turn)
			if sx < 0.0 or rng.randf() < 0.5:
				cb.decor.place("mine_brace", pos + side * sx * reach + Vector3(0, 3.35, 0), turn if sx < 0.0 else turn + PI)
		var over: MeshInstance3D = cb.decor.place("mine_beam", pos + Vector3(0, 3.6, 0), turn)
		over.scale = Vector3(reach * 2.0 + 0.7, 1, 1)
		return
	var wb = _wb()
	var h := _holder(pos, ry + PI * 0.5)
	var half: float = cb.C * span
	for sx in [-1.0, 1.0]:
		_part(h, wb.box(0.24, 3.4, 0.24), "darkwood", Vector3(sx * half, 1.7, 0))
	_part(h, wb.box(half * 2.0 + 0.5, 0.28, 0.3), "darkwood", Vector3(0, 3.45, 0))
	_part(h, wb.box(0.12, 1.0, 0.12), "darkwood", Vector3(-half + 0.35, 2.95, 0), Vector3(0, 0, -0.8))
	if rng.randf() < 0.5:
		_part(h, wb.box(0.12, 1.0, 0.12), "darkwood", Vector3(half - 0.35, 2.95, 0), Vector3(0, 0, 0.8))


func _picks(pos: Vector3) -> void:
	if cb.decor.place("picks", pos, rng.randf() * TAU) != null:
		return
	var wb = _wb()
	var h := _holder(pos, rng.randf() * TAU)
	for k in 3:
		var hn := Node3D.new()
		hn.position = Vector3((k - 1) * 0.3, 0.05, 0)
		hn.rotation = Vector3(PI * 0.5, rng.randf() * TAU, 0)
		h.add_child(hn)
		_part(hn, wb.cyl(0.025, 0.025, 1.0, 5), "wood", Vector3.ZERO)
		_part(hn, wb.box(0.55, 0.06, 0.06), "iron", Vector3(0, 0.48, 0), Vector3(0, 0, 0.15))
	if cb.decor.place("crate", pos + Vector3(0.9, 0, 0.3), 0.4) == null:
		wb._prop("crate", 0.7, pos + Vector3(0.9, 0, 0.3), 0.4)


## Fallen masonry where the gaol's lowest wall broke into the caves.
func _broken_wall(pos: Vector3) -> void:
	if cb.decor.place("wall_fall", pos, rng.randf() * TAU) != null:
		return
	var wb = _wb()
	var h := _holder(pos, rng.randf() * TAU)
	for k in 9:
		var b: Mesh = wb.box(rng.randf_range(0.4, 0.8), rng.randf_range(0.25, 0.4), rng.randf_range(0.3, 0.5))
		_part(h, b, "brick", Vector3(rng.randf_range(-1.0, 1.0), 0.15 + (k % 3) * 0.22, rng.randf_range(-0.8, 0.8)),
			Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5)))
	_part(h, wb.box(1.6, 1.4, 0.45), "brick", Vector3(0.2, 0.7, -0.9), Vector3(0.0, 0.2, 0.12))


## A shelf of rough masonry against the wall behind it, one tile deep, wide and high in metres. Its
## tiles are "blocked" entries of barrow.json "coffins"; Gutmaw jumps up on it (bosses.json "ledge").
func _ledge(pos: Vector3, wide: float, high: float) -> void:
	var wb = _wb()
	var h := _holder(pos, 0.0)
	var st := SurfaceTool.new()
	var put := func(size: Vector3, at: Vector3, turn: float) -> void:
		st.append_from(wb.box(size.x, size.y, size.z), 0, Transform3D(Basis(Vector3.UP, turn), at))
	put.call(Vector3(wide, high - 0.25, 2.2), Vector3(0, (high - 0.25) * 0.5, -0.35), 0.0)   # the core, into the wall
	var rows := 3
	var tall := (high - 0.25) / rows
	for y in rows:   # big stones in its face, no two alike
		var x := -wide * 0.5 - 0.1
		while x < wide * 0.5 - 0.3:
			var w := minf(rng.randf_range(0.9, 1.6), wide * 0.5 + 0.1 - x)
			put.call(Vector3(w - 0.05, tall - 0.05, 0.4), Vector3(x + w * 0.5, tall * (y + 0.5), 0.72 + rng.randf_range(0.0, 0.12)), rng.randf_range(-0.03, 0.03))
			x += w
	var x := -wide * 0.5 - 0.2
	while x < wide * 0.5 - 0.3:   # flagstones on top, over the edge a little
		var w := minf(rng.randf_range(1.3, 2.1), wide * 0.5 + 0.2 - x)
		put.call(Vector3(w - 0.04, 0.27, 2.4 + rng.randf_range(0.0, 0.15)), Vector3(x + w * 0.5, high - 0.135, -0.2), 0.0)
		x += w
	_part(h, st.commit(), "brick", Vector3.ZERO)
	_light(h, Vector3(0, high + 1.4, 1.8), "#ffb060", 9.0, 3.0)   # or he is lost in the dark up there
	for b in [[-0.42, 0.45, "bones_a"], [0.4, 0.3, "bone_heap"], [0.24, 0.55, "skull"]]:   # what he left up there
		cb.decor.place(b[2], pos + Vector3(wide * float(b[0]), high, float(b[1])), rng.randf() * TAU)


func _totem(pos: Vector3, ry: float) -> void:
	if cb.decor.place("totem", pos, ry) != null:
		return
	var wb = _wb()
	var h := _holder(pos, ry)
	_part(h, wb.cyl(0.06, 0.08, 2.4, 6), "darkwood", Vector3(0, 1.2, 0))
	_part(h, wb.box(0.9, 0.07, 0.07), "darkwood", Vector3(0, 1.9, 0))
	var sk := SphereMesh.new()
	sk.radius = 0.14
	sk.height = 0.26
	_part(h, sk, "bone", Vector3(0, 2.5, 0))
	for sx in [-0.42, 0.42]:
		var q := QuadMesh.new()
		q.size = Vector2(0.16, 0.6)
		_part(h, q, "rag", Vector3(sx, 1.58, 0.02), Vector3.ZERO, false)
	var e := SphereMesh.new()
	e.radius = 0.05
	e.height = 0.1
	for sx in [-0.05, 0.05]:
		_part(h, e, "ember_core", Vector3(sx, 2.52, 0.12), Vector3.ZERO, false)


func _ember_altar(pos: Vector3) -> void:
	if cb.decor.place("ember_altar", pos, facing(pos)) != null:
		_light(_holder(pos, 0.0), Vector3(0, 2.0, 0.6), "#ff4a1a", 14.0, 2.6)
		return
	var wb = _wb()
	var h := _holder(pos, 0.0)
	_part(h, wb.box(2.4, 0.9, 1.4), "rock_dark", Vector3(0, 0.45, 0))
	_part(h, wb.box(2.6, 0.12, 1.6), "rock_dark", Vector3(0, 0.95, 0))
	# the shard in its cradle of bones
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = 0.22
	cm.height = 0.9
	cm.radial_segments = 5
	var shard := _part(h, cm, "ember_core", Vector3(0, 1.45, 0), Vector3(0.15, 0, 0.1), false)
	var cm2 := cm.duplicate()
	cm2.height = 0.5
	_part(h, cm2, "ember_core", Vector3(0, 0.85, 0), Vector3(PI, 0, 0), false)
	var bone: Mesh = cb._bone_mesh()
	for k in 7:
		var mi := MeshInstance3D.new()
		mi.mesh = bone
		mi.material_override = _mat("bone")
		mi.scale = Vector3.ONE * 0.4
		var a := k / 7.0 * TAU
		mi.position = Vector3(cos(a) * 0.35, 1.08, sin(a) * 0.35)
		mi.rotation = Vector3(0.6, a, 0)
		h.add_child(mi)
	_light(h, Vector3(0, 2.0, 0.6), "#ff4a1a", 14.0, 2.6)


# ---------------- the vault ----------------
func _ember_bowl(pos: Vector3) -> void:
	if cb.decor.place("ember_bowl", pos, rng.randf() * TAU) != null:
		var fire := _holder(pos, 0.0)
		_flame(fire, Vector3(0, 1.12, 0), 1.2)
		_light(fire, Vector3(0, 2.0, 0), "#ff5a20", 10.0, 2.0)
		return
	var wb = _wb()
	var h := _holder(pos, 0.0)
	_part(h, wb.cyl(0.18, 0.3, 0.9, 8), "blackstone", Vector3(0, 0.45, 0))
	_part(h, wb.cyl(0.55, 0.3, 0.35, 10), "blackstone", Vector3(0, 1.05, 0))
	var e: Mesh = wb.cyl(0.48, 0.48, 0.05, 10)
	_part(h, e, "ember", Vector3(0, 1.2, 0), Vector3.ZERO, false)
	_flame(h, Vector3(0, 1.2, 0), 1.2)
	_light(h, Vector3(0, 2.0, 0), "#ff5a20", 10.0, 2.0)


func _obelisk(pos: Vector3, sc: float) -> void:
	if cb.decor.place("obelisk", pos, PI * 0.5 * rng.randi_range(0, 3), sc) != null:
		return
	var wb = _wb()
	var h := _holder(pos, PI * 0.25, sc)
	var cm := CylinderMesh.new()
	cm.top_radius = 0.28
	cm.bottom_radius = 0.5
	cm.height = 3.6
	cm.radial_segments = 4
	cm.rings = 1
	_part(h, cm, "blackstone", Vector3(0, 1.8, 0))
	var tip := CylinderMesh.new()
	tip.top_radius = 0.0
	tip.bottom_radius = 0.28
	tip.height = 0.6
	tip.radial_segments = 4
	_part(h, tip, "blackstone", Vector3(0, 3.9, 0))
	_part(h, wb.box(1.2, 0.3, 1.2), "blackstone", Vector3(0, 0.15, 0), Vector3(0, PI * 0.25, 0))
	# glowing runes cut down each face
	for k in 4:
		var a := k * PI * 0.5 + PI * 0.25
		var n := Vector3(cos(a), 0, sin(a))
		for j in 5:
			var y := 0.7 + j * 0.55
			var r := lerpf(0.5, 0.28, y / 3.6) * 0.72 + 0.005
			var q := _part(h, wb.box(0.12 + 0.06 * (j % 2), 0.05, 0.01), "rune", n * r + Vector3(0, y, 0), Vector3(0, -a + PI * 0.5, 0), false)


func _altar(pos: Vector3) -> void:
	if cb.decor.place("altar", pos, facing(pos)) != null:
		_light(_holder(pos, 0.0), Vector3(0, 1.6, 0), "#ff4a1a", 6.0, 1.0)
		return
	var wb = _wb()
	var h := _holder(pos, 0.0)
	_part(h, wb.box(2.0, 1.0, 1.2), "blackstone", Vector3(0, 0.5, 0))
	_part(h, wb.box(1.6, 0.04, 0.12), "rune", Vector3(0, 1.01, 0), Vector3.ZERO, false)
	_part(h, wb.box(0.12, 0.04, 0.9), "rune", Vector3(0, 1.01, 0), Vector3.ZERO, false)
	var dm: Node3D = _wb()._prop("bones", 0.3, pos + Vector3(0.5, 1.0, 0), 0.5)
	_light(h, Vector3(0, 1.6, 0), "#ff4a1a", 6.0, 1.0)


func _crack_texture() -> ImageTexture:
	if _crack_tex != null:
		return _crack_tex
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var r := RandomNumberGenerator.new()
	r.seed = 33
	for k in 5:
		var p := Vector2(n * 0.5, n * 0.5)
		var a := r.randf() * TAU
		for s in 70:
			a += r.randf_range(-0.5, 0.5)
			p += Vector2(cos(a), sin(a)) * 1.0
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var q := Vector2i(p) + Vector2i(dx, dy)
					if q.x >= 0 and q.y >= 0 and q.x < n and q.y < n:
						var v := 1.0 - s / 70.0 * 0.6
						img.set_pixelv(q, Color(1.0, 0.45, 0.1, v * (1.0 if dx == 0 and dy == 0 else 0.45)))
	img.generate_mipmaps()
	_crack_tex = ImageTexture.create_from_image(img)
	return _crack_tex


func _crack(pos: Vector3, ry: float) -> void:
	var m: StandardMaterial3D
	if _m.has("crack"):
		m = _m["crack"]
	else:
		m = StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_texture = _crack_texture()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = Color(1.4, 1.0, 0.8)
		_m["crack"] = m
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.4, 2.4)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(pos.x, cb.y0 + 0.015, pos.z)
	mi.rotation.y = ry
	_root().add_child(mi)


func _ember_heart(pos: Vector3) -> void:
	if cb.decor.place("ember_heart", pos, 0.0) != null:
		_light(_holder(pos, 0.0), Vector3(0, 3.0, 2.0), "#ff3a0a", 24.0, 3.5)
		return
	var wb = _wb()
	var h := _holder(pos, 0.0)
	_part(h, wb.cyl(1.6, 2.2, 1.0, 8), "blackstone", Vector3(0, 0.5, 0))
	for k in 7:
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = rng.randf_range(0.25, 0.5)
		cm.height = rng.randf_range(1.2, 2.8) * (1.6 if k == 0 else 1.0)
		cm.radial_segments = 5
		var a := k / 7.0 * TAU
		var off := Vector3.ZERO if k == 0 else Vector3(cos(a) * 0.7, 0, sin(a) * 0.7)
		_part(h, cm, "ember_core", off + Vector3(0, 1.0 + cm.height * 0.45, 0), Vector3(off.z * 0.4, 0, -off.x * 0.4), false)
	_light(h, Vector3(0, 3.0, 2.0), "#ff3a0a", 24.0, 3.5)


## Lava: glowing, slowly moving rock on the blocked tiles, with a few lights along it.
func _lava(tiles: Array) -> void:
	var wd = _wd()
	var wb = _wb()
	if _lava_mat == null:
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	// UV.x is how far in from the pool's edge this is: a ragged bank of black rock, not a straight cut.
	float in_from = UV.x + (texture(noise_tex, wpos.xz * 0.23).r - 0.5) * 1.1;
	if (in_from < 0.0) { discard; }
	float open_lava = smoothstep(0.3, 0.55, in_from);
	vec2 uv = wpos.xz * 0.08;
	float a = texture(noise_tex, uv + vec2(TIME * 0.01, TIME * 0.006)).r;
	float b = texture(noise_tex, uv * 1.9 - vec2(TIME * 0.008, -TIME * 0.012)).r;
	float h = a * 0.6 + b * 0.4;
	float hot = smoothstep(0.45, 0.75, h);
	vec3 crust = vec3(0.06, 0.03, 0.02);
	vec3 glow = mix(vec3(1.0, 0.25, 0.02), vec3(1.0, 0.75, 0.25), smoothstep(0.7, 0.95, h));
	float lip = smoothstep(0.2, 0.35, in_from) * (1.0 - open_lava);
	ALBEDO = mix(crust, glow * 0.4, hot * open_lava);
	EMISSION = (glow * hot * 3.0 + vec3(0.25, 0.04, 0.0) * (1.0 - hot)) * open_lava + vec3(0.9, 0.2, 0.01) * lip;
	ROUGHNESS = mix(0.95, 0.4, hot * open_lava);
}
"""
		var nt := NoiseTexture2D.new()
		nt.seamless = true
		nt.width = 256
		nt.height = 256
		var fn := FastNoiseLite.new()
		fn.frequency = 0.012
		fn.fractal_octaves = 4
		nt.noise = fn
		_lava_mat = ShaderMaterial.new()
		_lava_mat.shader = sh
		_lava_mat.set_shader_parameter("noise_tex", nt)
	# In 16 m pieces, like the rest of the floor, so only the pieces in view are drawn.
	var near := {}
	var wet := {}
	for t in tiles:
		var p: Vector3 = wd.ct(float(t[0]), float(t[1]))
		var k := Vector2i(floori(p.x / 16.0), floori(p.z / 16.0))
		if not near.has(k):
			near[k] = []
		near[k].append(Vector2i(int(t[0]), int(t[1])))
		wet[Vector2i(int(t[0]), int(t[1]))] = true
	for k in near:
		var mid := Vector3((k.x + 0.5) * 16.0, cb.y0 + 0.06, (k.y + 0.5) * 16.0)
		var mi := MeshInstance3D.new()
		mi.mesh = _lava_mesh(near[k], wet, mid)
		mi.material_override = _lava_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = mid
		_root().add_child(mi)
	# one light for each clump of lava, not each tile
	var done := {}
	for t in tiles:
		var k := Vector2i(int(t[0]) / 6, int(t[1]) / 6)
		if done.has(k):
			continue
		done[k] = true
		var h := _holder(wd.ct(float(t[0]), float(t[1])), 0.0)
		_light(h, Vector3(0, 1.4, 0), "#ff5a14", 9.0, 1.6, false)


## A sheet over some lava tiles, finely cut, each point knowing how far it is from dry floor (`wet`: all of it).
func _lava_mesh(tiles: Array, wet: Dictionary, origin: Vector3) -> ArrayMesh:
	var wd = _wd()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	const CUTS := 4
	for k in tiles:
		var mid: Vector3 = wd.ct(float(k.x), float(k.y))
		var pts: Array = []
		for j in CUTS + 1:
			for i in CUTS + 1:
				var at := Vector2(float(i), float(j)) / CUTS - Vector2(0.5, 0.5)    # in tiles, from the middle
				var deep := 1.0
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						if not wet.has(k + Vector2i(dx, dy)):
							var gap := Vector2(maxf(absf(at.x - dx) - 0.5, 0.0), maxf(absf(at.y - dy) - 0.5, 0.0))
							deep = minf(deep, gap.length())
				pts.append([Vector3(mid.x + at.x * cb.C - origin.x, 0.0, mid.z + at.y * cb.C - origin.z), deep * cb.C])
		for j in CUTS:
			for i in CUTS:
				var a := j * (CUTS + 1) + i
				for n in [a, a + 1, a + CUTS + 2, a, a + CUTS + 2, a + CUTS + 1]:
					st.set_uv(Vector2(pts[n][1], 0.0))
					st.add_vertex(pts[n][0])
	return st.commit()


## A floor vent that breathes fire; crypt.gd scales its "flame" child up and down.
func fire_vent(p: Vector3) -> Node3D:
	var wb = _wb()
	var h := _holder(p, 0.0)
	_part(h, wb.box(1.6, 0.05, 1.6), "blackstone", Vector3(0, 0.02, 0), Vector3.ZERO, false)
	for k in 4:
		_part(h, wb.box(1.2, 0.06, 0.08), "ember", Vector3(0, 0.03, -0.45 + k * 0.3), Vector3.ZERO, false)
	var fl := Node3D.new()
	fl.name = "flame"
	h.add_child(fl)
	for k in 3:
		var f := _flame(fl, Vector3((k - 1) * 0.35, 0.0, 0.0), 1.8)
	fl.scale = Vector3(1, 0.05, 1)
	var l := _light(h, Vector3(0, 1.5, 0), "#ff6a1a", 7.0, 0.0, false)
	l.name = "light"
	return h


# ---------------- marks on every level ----------------
## Which way a thing at pos should look: away from the nearest rock, or toward +z out in the open.
func facing(pos: Vector3) -> float:
	if cb.cave == null:
		return 0.0
	var p := Vector2(pos.x, pos.z)
	if cb.cave._dist_at(p) > 6.0:
		return 0.0
	var best := Vector2.ZERO               # the way that runs clear of rock for longest
	var far := -1.0
	for k in 16:
		var d := Vector2.from_angle(k * TAU / 16.0)
		var clear := 0.0
		while clear < 12.0 and cb.cave._field(p + d * (clear + 0.5))[0] > 0.0:
			clear += 0.5
		if clear > far + 0.01:
			far = clear
			best = d
	return atan2(best.x, best.y)


## A model from crypt_decor.gd as part of a holder; false if the file is missing.
func _set_in(h: Node3D, name: String, sc: float) -> bool:
	var m: Mesh = cb.decor.mesh(name, cb.theme)
	if m == null:
		return false
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.scale = Vector3.ONE * sc
	h.add_child(mi)
	return true


func _waystone(pos: Vector3) -> Node3D:
	return waystone_at(_root(), pos)


## How far the middle of a waystone's side is from its axis, at a height.
func _way_side(y: float) -> float:
	return lerpf(0.42, 0.28, (y - 0.25) / 2.4) * cos(PI / 8.0)


func _hoop(inner: float, outer: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = 24
	t.ring_segments = 6
	return t


## A waystone under any parent; crypt.gd puts two outdoors.
func waystone_at(parent: Node3D, pos: Vector3, footing := 0.0) -> Node3D:
	var wb = _wb()
	var h := Node3D.new()
	h.position = pos
	parent.add_child(h)
	var m: Material = cb.theme_mat("stone4", Color(0.35, 0.36, 0.42), 2.0)
	var foot: Material = cb.theme_mat("stone4", Color(0.22, 0.23, 0.29), 2.0)
	if footing > 0.0:   # on a slope the plinth goes down to the lowest ground under it
		wb.part(h, wb.cyl(0.9, 0.96, footing, 8), foot, Vector3(0, -footing / 2.0, 0))
	wb.part(h, wb.cyl(0.78, 0.9, 0.18, 8), foot, Vector3(0, 0.09, 0))
	wb.part(h, wb.cyl(0.62, 0.76, 0.15, 8), m, Vector3(0, 0.24, 0))
	# the pillar has eight sides and is turned so that one looks each way; its marks lie on those sides
	wb.part(h, wb.cyl(0.28, 0.42, 2.4, 8), m, Vector3(0, 1.45, 0), Vector3(0, PI / 8.0, 0))
	_part(h, _hoop(0.56, 0.61), "waystone_gold", Vector3(0, 0.33, 0), Vector3.ZERO, false)
	_part(h, _hoop(0.325, 0.385), "rune_blue", Vector3(0, 2.05, 0), Vector3.ZERO, false)
	_part(h, _hoop(0.36, 0.41), "waystone_gold", Vector3(0, 1.12, 0), Vector3.ZERO, false)
	var core := SphereMesh.new()
	core.radius = 0.1
	core.height = 0.4
	core.radial_segments = 8
	core.rings = 5
	for k in 4:
		var turn := Basis(Vector3.UP, k / 4.0 * TAU)
		var lean := Vector3(-atan(0.14 / 2.4), k / 4.0 * TAU, 0)   # the sides lean in toward the top
		_part(h, core, "waystone_core", turn * Vector3(0, 1.6, _way_side(1.6)), lean, false).scale = Vector3(0.8, 1.0, 0.4)
		_part(h, wb.box(0.05, 0.3, 0.03), "rune_blue", turn * Vector3(0, 0.72, _way_side(0.72)), lean, false)
	_light(h, Vector3(0, 1.8, 0.55), "#7fb4ff", 8.0, 2.0, false)
	var tag := Label3D.new()
	tag.text = "Waystone"
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 40
	tag.pixel_size = 0.006
	tag.outline_size = 10
	tag.modulate = Color("#bcd4ff")
	tag.no_depth_test = true
	tag.position = Vector3(0, 3.1, 0)
	tag.visible = false
	tag.name = "tag"
	h.add_child(tag)
	return h


## A story piece: a standing tablet, a carved stone or a journal on a little stand, with a soft
## gold glow so it can be found in the dark.
func _lore_mark(pos: Vector3, kind: String) -> Node3D:
	var wb = _wb()
	var h := _lectern_spot(pos) if kind == "journal" and cb.cave != null else _holder(pos, facing(pos))
	match kind:
		"journal":
			if not _set_in(h, "lectern", 1.1):
				_part(h, wb.box(0.5, 0.75, 0.4), "darkwood", Vector3(0, 0.37, 0))
				_part(h, wb.box(0.55, 0.05, 0.42), "wood", Vector3(0, 0.78, 0), Vector3(-0.3, 0, 0))
		"carving":
			var runestone := _set_in(h, "carving_stone", 1.0)
			if not runestone and wb.assets != null:
				var r: Dictionary = wb.assets.static_mesh("res://assets/props/stylized-armory/SFNP_Runestone_001.fbx")
				if not r.is_empty():
					var bb: AABB = r["aabb"]
					var sc := 1.9 / maxf(bb.size.y, 0.01)
					var mi := MeshInstance3D.new()
					mi.mesh = r["mesh"]
					mi.scale = Vector3.ONE * sc
					mi.position = Vector3(0, -bb.position.y * sc, 0)
					mi.rotation.y = deg_to_rad(-8.0)
					h.add_child(mi)
					runestone = true
			if not runestone:
				var m: Material = cb.theme_mat("stone2", Color(0.45, 0.43, 0.4), 2.0)
				var slab := CylinderMesh.new()
				slab.top_radius = 0.48
				slab.bottom_radius = 0.58
				slab.height = 1.8
				slab.radial_segments = 7
				wb.part(h, slab, m, Vector3(0, 0.9, 0), Vector3(0, 0.08, deg_to_rad(-2.0)))
				wb.part(h, wb.cyl(0.68, 0.72, 0.18, 7), m, Vector3(0, 0.09, 0))
				_part(h, wb.box(0.42, 0.045, 0.018), "rune_gold", Vector3(0, 1.32, 0.48), Vector3(0, 0.08, deg_to_rad(-18.0)), false)
				_part(h, wb.box(0.48, 0.045, 0.018), "rune_gold", Vector3(0, 1.12, 0.50), Vector3(0, 0.08, deg_to_rad(8.0)), false)
				_part(h, wb.box(0.32, 0.045, 0.018), "rune_gold", Vector3(0, 0.92, 0.52), Vector3(0, 0.08, deg_to_rad(-12.0)), false)
		_:
			if not _set_in(h, "tablet", 1.0):
				var m: Material = cb.theme_mat("stone4", Color(0.3, 0.29, 0.28), 2.0)
				wb.part(h, wb.box(1.0, 1.5, 0.25), m, Vector3(0, 0.75, 0), Vector3(-0.08, 0, 0))
				for j in 5:
					_part(h, wb.box(0.65, 0.03, 0.02), "rune_gold", Vector3(0, 1.25 - j * 0.18, 0.15), Vector3(-0.08, 0, 0), false)
	_light(h, Vector3(0, 1.4, 0.7), "#ffd690", 4.0, 1.0, false)
	_lore_tag(h, Vector3(0, 2.2, 0))
	return h


## The nearest rock to a spot, as [a point on its edge, the way out into the open].
func _nearest_rock(from: Vector2) -> Array:
	var toward := Vector2.ZERO
	var near := INF
	for k in 32:
		var d := Vector2.from_angle(k * TAU / 32.0)
		var r := 0.0
		while r < 14.0 and cb.cave._field(from + d * r)[0] > 0.0:
			r += 0.1
		if r < near - 0.001:
			near = r
			toward = d
	# face the marks the way the rock itself faces there, not along the ray that found it
	var hit := from + toward * near
	var grad: Vector2 = cb.cave._field(hit)[1]
	return [hit, grad.normalized() if grad.length() > 1e-5 else -toward]


## A lectern's place: its back to the nearest rock and the reader's side into the open, wherever
## in the room barrow.json put it. "behind" and "ahead" are kept for tests/lectern_check.gd.
func _lectern_spot(pos: Vector3) -> Node3D:
	var rock := _nearest_rock(Vector2(pos.x, pos.z))
	var hit: Vector2 = rock[0]
	var out: Vector2 = rock[1]
	# the rock leans and bulges: stand clear of it both at the foot and at the desk
	var back := -INF
	for y in [0.15, 0.6, 1.1]:
		back = maxf(back, (cb.cave.wall_at(hit + out * 0.3, out, y) - hit).dot(out))
	var at := hit + out * (back + 0.34)
	var h := _holder(Vector3(at.x, pos.y, at.y), atan2(out.x, out.y))
	var ahead := 0.0
	while ahead < 4.0 and cb.cave._field(at + out * (ahead + 0.25))[0] > 0.0:
		ahead += 0.25
	h.set_meta("behind", (at - hit).dot(out))
	h.set_meta("ahead", ahead)
	return h


## A writing scratched into the nearest rock. The entry's place moves to just in front of it,
## so reading, the name tag and walking over work as they do for a standing piece.
func _wall_lore(l: Dictionary) -> Node3D:
	var rock := _nearest_rock(Vector2(l["pos"].x, l["pos"].z))
	var out: Vector2 = rock[1]
	var face: Vector2 = cb.cave.wall_at(rock[0] + out * 0.3, out, 1.35)
	var h := _holder(Vector3(face.x, l["pos"].y, face.y), atan2(out.x, out.y))
	var dec := WallWriting.decal(l["wall_art"])
	dec.basis = Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)
	dec.position = Vector3(0, 1.35, 0)
	h.add_child(dec)
	_light(h, Vector3(0, 2.1, 0.9), "#ffd690", 3.0, 0.7, false)
	_lore_tag(h, Vector3(0, 2.25, 0.35))
	var stand := face + out * 0.6
	l["pos"] = Vector3(stand.x, l["pos"].y, stand.y)
	return h


func _lore_tag(h: Node3D, at: Vector3) -> void:
	var tag := Label3D.new()
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 36
	tag.pixel_size = 0.006
	tag.outline_size = 10
	tag.modulate = Color("#ffe2a8")
	tag.no_depth_test = true
	tag.position = at
	tag.visible = false
	tag.name = "tag"
	h.add_child(tag)
