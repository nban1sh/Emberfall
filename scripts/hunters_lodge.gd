extends RefCounted
## Ranger Maeve's Hunter's Lodge in the northwest woods (building kind "cabin" in
## data/thornwatch_woods.json). A lived-in log cabin rather than a plank box: round logs with notched
## corners and chinking on a fieldstone footing, a steep shingled gable roof with moss and purlins
## poking out of the gables, a fieldstone chimney, and a porch you can step onto. Round it stand the
## things a hunter needs: hides stretched on frames, a drying rack of meat and fish, a smokehouse, a
## woodpile with a chopping block, a fire pit with a pot on a tripod, traps, barrels and a target.
##
## Everything is made from simple meshes and props already in assets/, so nothing new needs importing.
## Collision follows what is drawn: the building's tiles are softened and the walls, posts, rails and
## props get fitted shapes (world_builder._solid), so the porch and the yard stay walkable.

const LOG_SHADER := """
shader_type spatial;
render_mode diffuse_lambert_wrap;
uniform vec4 tint : source_color = vec4(0.5, 0.36, 0.24, 1.0);
uniform float rough = 0.92;
uniform bool cut_end = false;
varying vec3 lpos;
varying vec3 wpos;
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	lpos = VERTEX;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 col;
	if (cut_end) {
		// Sawn end: growth rings round the middle, darker bark at the rim, a few cracks.
		float r = length(lpos.xz) * 60.0;
		float ring = 0.5 + 0.5 * sin(r + vn(lpos.xz * 30.0) * 3.0);
		float crack = smoothstep(0.93, 0.99, vn(vec2(atan(lpos.z, lpos.x) * 3.0, 0.5)));
		col = tint.rgb * (0.82 + 0.22 * ring) * (1.0 - 0.45 * crack);
	} else {
		// Bark along the log: long streaks, bigger blotches and the odd knot.
		float streak = vn(vec2(UV.x * 52.0, UV.y * 5.0));
		float blotch = vn(vec2(UV.x * 7.0, UV.y * 1.6) + wpos.xz * 0.3);
		float knot = smoothstep(0.86, 0.94, vn(vec2(UV.x * 9.0, UV.y * 2.2) + 11.0));
		col = tint.rgb * (0.7 + 0.42 * streak) * (0.82 + 0.32 * blotch) * (1.0 - 0.4 * knot);
	}
	ALBEDO = max(col, vec3(0.0));
	ROUGHNESS = rough;
}
"""

var wb        # world_builder.gd
var wd        # world_data.gd
var C := 2.0
var root: Node3D
var rng := RandomNumberGenerator.new()

var logs: Array = []          # three bark tints
var log_end: Material
var chink: Material
var fieldstone: Material
var stone_dark: Material
var shingle: Material
var shingle_edge: Material
var plank: Material
var plank_2s: Material
var darkw: Material
var iron: Material
var bone: Material
var rope: Material
var moss: Material
var meat: Material
var fish: Material
var herb: Material
var glow: Material
var ash: Material
var hide_deer: Material
var hide_wolf: Material
var hide_bear: Material

var origin := Vector3.ZERO    # middle of the building's tiles, at the cabin's sill height
var _pelt_cache := {}


func setup(builder) -> void:
	wb = builder
	wd = builder.wd
	C = wd.C
	root = builder.root
	rng.seed = 4861
	var art = wb.art
	var sh := Shader.new()
	sh.code = LOG_SHADER
	for c in ["#7a5838", "#6b4c31", "#86623e"]:
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("tint", Color(c))
		logs.append(m)
	var em := ShaderMaterial.new()
	em.shader = sh
	em.set_shader_parameter("tint", Color("#b8946a"))
	em.set_shader_parameter("cut_end", true)
	log_end = em
	chink = art.paint("#8c8170", 5, 1.4, 0.95)
	fieldstone = art.paint("#7d776b", 4, 1.2, 0.92)
	stone_dark = art.paint("#5f5a52", 4, 1.4, 0.92)
	shingle = art.paint("#5e4c3c", 2, 1.0, 0.86)
	shingle_edge = art.paint("#4d3d30", 3, 2.0, 0.9)
	plank = art.paint("#7c5b3d", 3, 1.0, 0.9)
	plank_2s = art.paint_2s("#7c5b3d", 3, 1.0, 0.9)
	darkw = wb.darkw
	iron = wb.mat("#3a3936", "", 0.45)
	bone = wb.mat("#d6cab0", "", 0.7)
	rope = wb.mat("#a89067", "", 0.95)
	moss = art.paint("#4b5630", 5, 2.0, 1.0)
	meat = wb.mat("#6a2b20", "", 0.55)
	fish = wb.mat("#8c8676", "", 0.4)
	herb = wb.mat("#6b7440", "", 0.95)
	glow = wb.mat("#ffcf7a", "#8a5414")
	ash = wb.mat("#2b2724", "", 1.0)
	hide_deer = art.paint_2s("#a67c52", 5, 2.5, 0.95)
	hide_wolf = art.paint_2s("#7a756c", 5, 2.5, 0.95)
	hide_bear = art.paint_2s("#4a3424", 5, 2.5, 0.95)


## Builds the lodge for building b. Returns false if it can't (the caller then draws the old box).
func build(b: Dictionary) -> bool:
	var w := float(b["w"]) * C
	var dd := float(b["h"]) * C
	var cx := float(b["x"]) * C + w / 2.0
	var cz := float(b["y"]) * C + dd / 2.0
	# The cabin sits level on its footing at the highest ground under it; the porch steps down.
	var gmax := -INF
	var gmin := INF
	for ix in 11:
		for iz in 9:
			var g: float = wd.ground_y(cx - w / 2.0 + ix * w / 10.0, cz - dd / 2.0 + iz * dd / 8.0)
			gmax = maxf(gmax, g)
			gmin = minf(gmin, g)
	origin = Vector3(cx, gmax + 0.18, cz)
	# Its tiles stop blocking; what is drawn on them blocks instead.
	wb._soften_rect(int(b["x"]), int(b["y"]), int(b["x"]) + int(b["w"]) - 1, int(b["y"]) + int(b["h"]) - 1)
	var g := Node3D.new()
	g.name = "HuntersLodge"
	g.position = origin
	root.add_child(g)
	_cabin(g, gmin)
	_porch(g)
	_chimney(g, gmin)
	_woodpile(g)
	_yard()
	return true


# ---------------- helpers ----------------
## Ground height at a spot given relative to the cabin's middle, in the cabin's own frame.
func gy(lx: float, lz: float) -> float:
	return wd.ground_y(origin.x + lx, origin.z + lz) - origin.y


func part(p: Node3D, mesh: Mesh, m: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE, shadow: bool = true) -> MeshInstance3D:
	return wb.part(p, mesh, m, pos, rot, scl, shadow)


## A round piece (log, pole, bone) from a to b, radius ra at a and rb at b.
func rod(p: Node3D, a: Vector3, b: Vector3, ra: float, rb: float, m: Material, seg: int = 8, shadow: bool = true) -> MeshInstance3D:
	var d := b - a
	var ln := d.length()
	if ln < 0.001:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = wb.cyl(snappedf(rb, 0.005), snappedf(ra, 0.005), snappedf(ln, 0.01), seg)
	mi.material_override = m
	var y := d / ln
	var ref := Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT
	var x := ref.cross(y).normalized()
	var z := x.cross(y)
	mi.transform = Transform3D(Basis(x, y, z), (a + b) / 2.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(mi)
	return mi


## A log from a to b with sawn ends showing.
func log_piece(p: Node3D, a: Vector3, b: Vector3, r: float, ends: bool = true) -> void:
	var m: Material = logs[rng.randi() % logs.size()]
	var rr := r * rng.randf_range(0.92, 1.06)
	rod(p, a, b, rr, rr * 0.96, m, 10)
	if ends:
		var dir := (b - a).normalized()
		rod(p, a - dir * 0.012, a + dir * 0.004, rr * 0.9, rr * 0.9, log_end, 10, false)
		rod(p, b - dir * 0.004, b + dir * 0.012, rr * 0.86, rr * 0.86, log_end, 10, false)


## A prop from assets/, its base at pos (local to p) and h metres tall.
func prop(p: Node3D, file: String, pos: Vector3, ry: float = 0.0, h: float = 0.0) -> Node3D:
	if wb.assets == null:
		return null
	var path := "res://assets/" + file
	if not ResourceLoader.exists(path) and not FileAccess.file_exists(path):
		return null
	var r: Dictionary = wb.assets.static_mesh(path)
	if r.is_empty() or r.get("mesh", null) == null:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = r["mesh"]
	var bb: AABB = r.get("aabb", mi.mesh.get_aabb())
	var k := 1.0 if h <= 0.0 else h / maxf(bb.size.y, 0.001)
	if h > 0.0:
		k = minf(k, 2.5 * h / maxf(maxf(bb.size.x, bb.size.z), 0.001))
	mi.scale = Vector3(k, k, k)
	mi.rotation.y = ry
	var c := Vector3(bb.get_center().x, 0, bb.get_center().z) * k
	mi.position = pos - Vector3(0, bb.position.y * k, 0) - Basis(Vector3.UP, ry) * c
	p.add_child(mi)
	return mi


## A node standing on the ground at (lx, lz) of the cabin's frame, turned by yaw.
func spot(lx: float, lz: float, yaw: float = 0.0) -> Node3D:
	var n := Node3D.new()
	n.position = origin + Vector3(lx, gy(lx, lz), lz)
	n.rotation.y = yaw
	root.add_child(n)
	return n


# ---------------- the cabin ----------------
const R := 0.17              # wall log radius
const S := 0.30              # one course
const XW := 4.2              # side walls at x = +-XW
const ZF := 1.45             # front wall (south, door side)
const ZB := -3.55            # back wall
const OVER := 0.4            # logs run past the corners
const PITCH := 0.72          # roof slope, radians
const COURSES := 10


func _cabin(g: Node3D, gmin: float) -> void:
	var body := Node3D.new()
	body.name = "LodgeWalls"
	g.add_child(body)
	var zc := (ZF + ZB) / 2.0
	var hd := (ZF - ZB) / 2.0
	var top := R + (COURSES - 1) * S + R         # top of the front and back walls
	# Fieldstone footing, deep enough to reach the ground on the low side.
	var foot_lo := gmin - origin.y - 0.3
	var fh := -foot_lo
	part(g, wb.box(2.0 * XW + 0.7, fh, ZF - ZB + 0.7), fieldstone, Vector3(0, foot_lo + fh / 2.0 - 0.02, zc))
	# Chinking: the clay between the logs, set back so the round logs stand out.
	part(body, wb.box(2.0 * XW - 0.06, top - 0.05, ZF - ZB - 0.06), chink, Vector3(0, (top - 0.05) / 2.0, zc))
	# Openings in the walls: [wall, from, to, bottom, top] along the wall's length.
	var holes := {"front": [[-0.6, 0.6, 0.0, 2.05], [-2.9, -1.9, 0.9, 1.85], [1.9, 2.9, 0.9, 1.85]],
		"back": [[-0.5, 0.5, 1.0, 1.75]],
		"west": [[zc - 0.45, zc + 0.45, 1.0, 1.75]], "east": []}
	for k in COURSES:
		var y := R + k * S
		for wall in [["front", ZF], ["back", ZB]]:
			for seg in _cut(-XW - OVER, XW + OVER, y, holes[wall[0]]):
				log_piece(body, Vector3(seg.x, y, wall[1]), Vector3(seg.y, y, wall[1]), R)
	# Side walls are half a course up, so the corners interleave; above the eaves they make the gables.
	var ridge := top + hd * tan(PITCH)
	var k2 := 0
	while true:
		var y := R + S * 0.5 + k2 * S
		# Each log stops short of the roof above its ends (the corner overhangs and the gables).
		var half := minf(hd + OVER, (ridge - y - 0.26) / tan(PITCH))
		if half < 0.35:
			break
		for sx: float in [-1.0, 1.0]:
			var key := "west" if sx < 0.0 else "east"
			for seg in _cut(zc - half, zc + half, y, holes[key]):
				log_piece(body if y < top else g, Vector3(sx * XW, y, seg.x), Vector3(sx * XW, y, seg.y), R)
		k2 += 1
	# Door: plank boards with iron straps and a ring, in a dark wood frame.
	for sx: float in [-1.0, 1.0]:
		part(g, wb.box(0.16, 2.1, 0.42), darkw, Vector3(sx * 0.68, 1.05, ZF))
	part(g, wb.box(1.55, 0.2, 0.44), darkw, Vector3(0, 2.15, ZF))
	for i in 5:
		part(g, wb.box(0.235, 2.02, 0.06), plank, Vector3(-0.48 + i * 0.24, 1.02, ZF + 0.02), Vector3(0, 0, rng.randf_range(-0.01, 0.01)))
	for yy: float in [0.45, 1.6]:
		part(g, wb.box(1.05, 0.07, 0.02), iron, Vector3(-0.05, yy, ZF + 0.06))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.045
	ring.outer_radius = 0.065
	part(g, ring, iron, Vector3(0.36, 1.05, ZF + 0.08), Vector3(PI / 2.0, 0, 0))
	part(g, wb.box(0.36, 0.08, 0.36), stone_dark, Vector3(0, -0.04, ZF + 0.3))
	# Windows with a warm light inside, cross bars and open shutters.
	_window(g, Vector3(-2.4, 1.375, ZF), 0.0, 1.0)
	_window(g, Vector3(2.4, 1.375, ZF), 0.0, 1.0)
	_window(g, Vector3(0, 1.375, ZB), PI, 0.8)
	_window(g, Vector3(-XW, 1.375, zc), -PI / 2.0, 0.8)
	# Roof: two shingled slopes with relief rows, a ridge log, purlins out of the gables, barge boards.
	var len := 2.0 * (XW + OVER) + 1.0
	for side: float in [1.0, -1.0]:
		var pl := Node3D.new()
		pl.position = Vector3(0, ridge + 0.02, zc)
		pl.rotation = Vector3(PITCH, 0.0 if side > 0.0 else PI, 0)
		g.add_child(pl)
		var ln := (hd + 0.75) / cos(PITCH)
		part(pl, wb.box(len, 0.16, ln), shingle, Vector3(0, 0.08, ln / 2.0))
		var rows := int(ln / 0.34)
		for i in rows:
			part(pl, wb.box(len + 0.04, 0.045, 0.14), shingle_edge, Vector3(0, 0.175, 0.3 + i * 0.34), Vector3(-0.22, 0, 0), Vector3.ONE, false)
		for i in 4:
			var mx := rng.randf_range(-len / 2.0 + 0.8, len / 2.0 - 0.8)
			part(pl, wb.sph(0.5, 10, 5), moss, Vector3(mx, 0.165, ln * rng.randf_range(0.62, 0.95)), Vector3(0, rng.randf_range(-0.3, 0.3), 0), Vector3(rng.randf_range(0.7, 1.3), 0.05, rng.randf_range(0.3, 0.5)), false)
		for sx: float in [-1.0, 1.0]:
			part(pl, wb.box(0.06, 0.28, ln + 0.05), shingle_edge, Vector3(sx * (len / 2.0 + 0.02), 0.04, ln / 2.0))
		# purlin halfway down the slope, poking out of both gables
		var pz := zc + side * hd * 0.5
		var py := ridge - hd * 0.5 * tan(PITCH) - 0.17
		log_piece(g, Vector3(-len / 2.0 - 0.15, py, pz), Vector3(len / 2.0 + 0.15, py, pz), 0.13)
	log_piece(g, Vector3(-len / 2.0 - 0.25, ridge - 0.12, zc), Vector3(len / 2.0 + 0.25, ridge - 0.12, zc), 0.15)
	part(g, wb.box(len + 0.1, 0.12, 0.42), shingle_edge, Vector3(0, ridge + 0.2, zc))
	# Antlers on a plaque by the door, and a big rack high on the west gable.
	part(g, wb.box(0.36, 0.3, 0.05), darkw, Vector3(1.33, 1.68, ZF + 0.2))
	_skull_antlers(g, Vector3(1.33, 1.66, ZF + 0.27), 0.7, 0.0)
	_skull_antlers(g, Vector3(-XW - R - 0.08, ridge - 2.05, zc), 1.4, -PI / 2.0)
	# A wolf pelt nailed to the wall west of the door, traps and snares hung east of it.
	var pw := _pelt(g, hide_wolf, Vector3(-3.55, 1.45, ZF + 0.2), Vector2(0.95, 1.25))
	pw.rotation.z = 0.05
	for i in 3:
		var tx := 3.25 + i * 0.4
		part(g, wb.box(0.04, 0.04, 0.16), darkw, Vector3(tx, 2.05, ZF + 0.22))
		if i == 1:
			_bear_trap(g, Vector3(tx, 1.62, ZF + 0.26), Vector3(PI / 2.0, 0, 0), 0.8)
		else:
			var loop := TorusMesh.new()
			loop.inner_radius = 0.16
			loop.outer_radius = 0.18
			part(g, loop, rope, Vector3(tx, 1.82, ZF + 0.25), Vector3(PI / 2.0, 0, rng.randf_range(-0.2, 0.2)), Vector3(1, 1, 1.25), false)
	wb._solid(body, 1)


## Splits [a, b] round the holes that a log at height y crosses. Returns Vector2 spans.
func _cut(a: float, b: float, y: float, holes: Array) -> Array:
	var spans: Array = [Vector2(a, b)]
	for hl in holes:
		if y + R * 0.6 < float(hl[2]) or y - R * 0.6 > float(hl[3]):
			continue
		var out: Array = []
		for s in spans:
			var sp: Vector2 = s
			if hl[1] <= sp.x or hl[0] >= sp.y:
				out.append(sp)
				continue
			if hl[0] - sp.x > 0.15:
				out.append(Vector2(sp.x, hl[0]))
			if sp.y - hl[1] > 0.15:
				out.append(Vector2(hl[1], sp.y))
		spans = out
	return spans


func _window(g: Node3D, at: Vector3, yaw: float, wdt: float) -> void:
	var n := Node3D.new()
	n.position = at
	n.rotation.y = yaw
	g.add_child(n)
	var ht := 0.95
	part(n, wb.box(wdt - 0.08, ht - 0.08, 0.04), glow, Vector3(0, 0, -0.02), Vector3.ZERO, Vector3.ONE, false)
	for sy: float in [-1.0, 1.0]:
		part(n, wb.box(wdt + 0.16, 0.1, 0.4), darkw, Vector3(0, sy * (ht / 2.0 + 0.03), 0))
		part(n, wb.box(0.1, ht + 0.1, 0.4), darkw, Vector3(sy * (wdt / 2.0 + 0.03), 0, 0))
	part(n, wb.box(0.05, ht, 0.05), darkw, Vector3(0, 0, 0.02))
	part(n, wb.box(wdt, 0.05, 0.05), darkw, Vector3(0, 0, 0.02))
	part(n, wb.box(wdt + 0.3, 0.07, 0.3), darkw, Vector3(0, -ht / 2.0 - 0.1, 0.12))
	# Shutters, swung open against the wall.
	for sx: float in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.position = Vector3(sx * (wdt / 2.0 + 0.08), 0, 0.24)
		hinge.rotation.y = sx * -1.35
		n.add_child(hinge)
		for i in 3:
			part(hinge, wb.box(wdt / 6.0 - 0.01, ht, 0.04), plank_2s, Vector3(sx * (wdt / 12.0 + i * wdt / 6.0), 0, 0))
		part(hinge, wb.box(wdt / 2.0, 0.06, 0.03), darkw, Vector3(sx * wdt / 4.0, ht * 0.3, 0.03))
		part(hinge, wb.box(wdt / 2.0, 0.06, 0.03), darkw, Vector3(sx * wdt / 4.0, -ht * 0.3, 0.03))


# ---------------- porch ----------------
func _porch(g: Node3D) -> void:
	var z0 := ZF + R
	var z1 := 3.82
	var top := R + (COURSES - 1) * S + R
	# The deck sits just above the ground at the front, on a log sill and stone piers.
	var front_g := maxf(gy(-3.0, z1), maxf(gy(0.0, z1), gy(3.0, z1)))
	var deck := clampf(front_g + 0.14, -0.2, -0.04)
	var dk := Node3D.new()
	g.add_child(dk)
	for i in 21:
		var x := -4.0 + i * 0.4
		part(dk, wb.box(0.38, 0.06, z1 - z0), plank, Vector3(x, deck - 0.03, (z0 + z1) / 2.0), Vector3(0, 0, rng.randf_range(-0.012, 0.012)))
	log_piece(g, Vector3(-4.3, deck - 0.16, z1 - 0.12), Vector3(4.3, deck - 0.16, z1 - 0.12), 0.11)
	for x: float in [-4.0, -1.3, 1.3, 4.0]:
		var under := gy(x, z1 - 0.12)
		if deck - 0.2 > under:
			part(g, wb.box(0.36, deck - 0.2 - under + 0.3, 0.36), fieldstone, Vector3(x, (deck - 0.2 + under - 0.3) / 2.0, z1 - 0.12))
	var step_g := gy(0.0, z1 + 0.4)
	if deck - step_g > 0.22:
		log_piece(g, Vector3(-0.9, (deck + step_g) / 2.0 - 0.08, z1 + 0.32), Vector3(0.9, (deck + step_g) / 2.0 - 0.08, z1 + 0.32), 0.14)
	# Posts, a beam and knee braces holding a lean-to roof off the front wall.
	var beam_y := deck + 2.3
	for x: float in [-4.0, -1.3, 1.3, 4.0]:
		var post := rod(g, Vector3(x, deck, z1 - 0.15), Vector3(x, beam_y, z1 - 0.15), 0.12, 0.11, logs[1], 10)
		wb._solid(post, 0)
		for s: float in [-1.0, 1.0]:
			if (x < -3.9 and s < 0.0) or (x > 3.9 and s > 0.0):
				continue
			rod(g, Vector3(x, beam_y - 0.55, z1 - 0.15), Vector3(x + s * 0.5, beam_y - 0.05, z1 - 0.15), 0.05, 0.05, logs[0], 6)
	log_piece(g, Vector3(-4.45, beam_y + 0.08, z1 - 0.15), Vector3(4.45, beam_y + 0.08, z1 - 0.15), 0.13)
	var ry0 := top - 0.35
	var ry1 := beam_y + 0.22
	var run := z1 + 0.4 - z0
	var ang := atan2(ry0 - ry1, run)
	var pl := Node3D.new()
	pl.position = Vector3(0, ry0, z0)
	pl.rotation.x = ang
	g.add_child(pl)
	var ln := run / cos(ang)
	part(pl, wb.box(9.2, 0.12, ln), shingle, Vector3(0, 0.06, ln / 2.0))
	for i in int(ln / 0.34):
		part(pl, wb.box(9.24, 0.04, 0.12), shingle_edge, Vector3(0, 0.13, 0.25 + i * 0.34), Vector3(-0.2, 0, 0), Vector3.ONE, false)
	for i in 2:
		part(pl, wb.sph(0.4, 10, 5), moss, Vector3(rng.randf_range(-3.8, 3.8), 0.115, ln * rng.randf_range(0.6, 0.9)), Vector3.ZERO, Vector3(rng.randf_range(0.8, 1.3), 0.05, 0.45), false)
	# Rails on the two ends; the front stays open, so the porch can be walked onto anywhere.
	var rails := [[Vector3(-4.0, 0, z0 + 0.05), Vector3(-4.0, 0, z1 - 0.15)], [Vector3(4.0, 0, z0 + 0.05), Vector3(4.0, 0, z1 - 0.15)]]
	for rl in rails:
		var rn := Node3D.new()
		g.add_child(rn)
		var a: Vector3 = rl[0]
		var b: Vector3 = rl[1]
		rod(rn, a + Vector3(0, deck + 0.9, 0), b + Vector3(0, deck + 0.9, 0), 0.06, 0.06, logs[2], 8)
		rod(rn, a + Vector3(0, deck + 0.3, 0), b + Vector3(0, deck + 0.3, 0), 0.045, 0.045, logs[0], 6)
		var n := int(a.distance_to(b) / 0.32)
		for i in range(1, n):
			var p := a.lerp(b, float(i) / n)
			rod(rn, p + Vector3(0, deck, 0), p + Vector3(0, deck + 0.9, 0), 0.03, 0.03, logs[i % 3], 6)
		wb._solid(rn, 1)
	# On the porch: a bench, a lantern by the door, arrows, a bear pelt over the rail, a sign.
	var bench := prop(g, "props/farm/mdvl_props_public_bench_01.glb", Vector3(-2.4, deck, z0 + 0.45), 0.0, 0.85)
	if bench != null:
		wb._solid(bench, 1)
	prop(g, "props/stylized-armory/ArrowBag.001.fbx", Vector3(1.0, deck, z0 + 0.25), 0.3, 0.75)
	prop(g, "props/stylized-armory/Bucket.001.fbx", Vector3(3.5, deck, z0 + 0.35), 0.0, 0.4)
	# A bear skin rug in front of the door.
	var bp := _pelt(g, hide_bear, Vector3(0.0, deck + 0.012, (z0 + z1) / 2.0 + 0.05), Vector2(1.4, 1.6))
	bp.rotation = Vector3(-PI / 2.0, 0.08, 0)
	bp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lamp_at := Vector3(1.3, beam_y - 0.1, z1 - 0.4)
	rod(g, lamp_at + Vector3(0, -0.3, 0), lamp_at + Vector3(0, 0.15, 0), 0.008, 0.008, iron, 4, false)
	if prop(g, "props/stylized-armory/Lamp.001.fbx", lamp_at + Vector3(0, -0.62, 0), 0.0, 0.34) == null:
		part(g, wb.box(0.18, 0.28, 0.18), glow, lamp_at + Vector3(0, -0.45, 0))
	var ll := OmniLight3D.new()
	ll.light_color = Color("#ffb060")
	ll.omni_range = 7.0
	ll.light_energy = 0.0
	ll.position = origin + lamp_at + Vector3(0, -0.5, 0.0)
	root.add_child(ll)
	wb.torch_lights.append(ll)
	# Sign board under the beam beside the steps, with an antler mark burnt in.
	var sg := Node3D.new()
	sg.position = Vector3(-0.75, beam_y - 0.55, z1 - 0.15)
	g.add_child(sg)
	for sx: float in [-0.3, 0.3]:
		rod(sg, Vector3(sx, 0.2, 0), Vector3(sx, 0.47, 0), 0.008, 0.008, iron, 4, false)
	part(sg, wb.box(0.85, 0.36, 0.05), plank, Vector3(0, 0.02, 0))
	part(sg, wb.box(0.12, 0.16, 0.012), darkw, Vector3(0, -0.01, 0.03))
	for s: float in [-1.0, 1.0]:
		part(sg, wb.box(0.025, 0.2, 0.012), darkw, Vector3(s * 0.11, 0.07, 0.03), Vector3(0, 0, -s * 0.45))
		part(sg, wb.box(0.02, 0.1, 0.012), darkw, Vector3(s * 0.2, 0.1, 0.03), Vector3(0, 0, s * 0.9))


# ---------------- chimney ----------------
func _chimney(g: Node3D, gmin: float) -> void:
	var top := R + (COURSES - 1) * S + R
	var zc := (ZF + ZB) / 2.0
	var ridge := top + (ZF - ZB) / 2.0 * tan(PITCH)
	var x := XW + R + 0.55
	var base := gmin - origin.y - 0.2
	var ch := Node3D.new()
	g.add_child(ch)
	# A broad firebox up to the eaves, a step in, then a narrower stack past the ridge.
	part(ch, wb.box(1.2, top - base, 1.5), fieldstone, Vector3(x, (top + base) / 2.0, zc))
	part(ch, wb.box(1.3, 0.25, 1.6), stone_dark, Vector3(x, top - 0.1, zc), Vector3(0, 0, -0.25))
	part(ch, wb.box(0.85, ridge + 1.1 - top, 0.95), fieldstone, Vector3(x - 0.1, (ridge + 1.1 + top) / 2.0, zc))
	part(ch, wb.box(1.0, 0.16, 1.1), stone_dark, Vector3(x - 0.1, ridge + 1.15, zc))
	part(ch, wb.box(0.55, 0.06, 0.6), ash, Vector3(x - 0.1, ridge + 1.24, zc), Vector3.ZERO, Vector3.ONE, false)
	# Loose stones sticking out so the outline isn't a clean box.
	for i in 26:
		var yy := rng.randf_range(base + 0.5, ridge + 0.9)
		var wide := yy < top
		var hx := 0.6 if wide else 0.43
		var hz := 0.75 if wide else 0.48
		var face := rng.randi() % 3
		var p := Vector3(x + (hx if face == 0 else rng.randf_range(-hx, hx)) - (0.0 if wide else 0.1), yy, zc + (rng.randf_range(-hz, hz) if face == 0 else (hz if face == 1 else -hz)))
		part(ch, wb.box(rng.randf_range(0.2, 0.36), rng.randf_range(0.12, 0.2), rng.randf_range(0.18, 0.3)), fieldstone if i % 3 else stone_dark, p, Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2)))
	wb._solid(ch, 1)
	_smoke(origin + Vector3(x - 0.1, ridge + 1.3, zc), 0.9)


func _smoke(at: Vector3, size: float) -> void:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.gradient = Gradient.new()
	gt.gradient.set_color(0, Color(1, 1, 1, 1))
	gt.gradient.set_color(1, Color(1, 1, 1, 0))
	m.albedo_texture = gt
	q.material = m
	p.mesh = q
	p.amount = 14
	p.lifetime = 5.0
	p.preprocess = 5.0
	p.direction = Vector3(0.15, 1, 0.05)
	p.spread = 12.0
	p.gravity = Vector3(0.12, 0.05, 0.03)
	p.initial_velocity_min = 0.35
	p.initial_velocity_max = 0.6
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(1, 2.4))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.62, 0.6, 0.57, 0.0))
	ramp.add_point(0.15, Color(0.6, 0.58, 0.55, 0.32))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.7, 0.7, 0.68, 0.0))
	p.color_ramp = ramp
	p.visibility_range_end = 90.0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = at
	root.add_child(p)


# ---------------- woodpile ----------------
func _woodpile(g: Node3D) -> void:
	var x0 := -XW - R - 0.08
	var pile := Node3D.new()
	g.add_child(pile)
	var zs := -3.0
	var floor_y := gy(x0 - 0.4, -1.0)
	for row in 6:
		var n := 17 - (1 if row % 2 else 0)
		for i in n:
			var r := rng.randf_range(0.09, 0.12)
			var z := zs + 0.12 + (0.12 if row % 2 else 0.0) + i * 0.235
			var y := floor_y + 0.11 + row * 0.2
			var lenx := rng.randf_range(0.55, 0.66)
			var xo := rng.randf_range(-0.04, 0.04)
			log_piece(pile, Vector3(x0 - 0.05 + xo, y, z), Vector3(x0 - 0.05 - lenx + xo, y, z), r)
	# Lean-to roof of planks over the pile.
	var lr := Node3D.new()
	lr.position = Vector3(x0, floor_y + 1.95, zs + 2.0)
	lr.rotation.z = 0.32
	g.add_child(lr)
	for i in 12:
		part(lr, wb.box(1.15, 0.05, 0.38), plank, Vector3(-0.55, 0.0, -2.1 + i * 0.38), Vector3(0, 0, rng.randf_range(-0.03, 0.03)))
	for z: float in [zs - 0.05, zs + 4.05]:
		rod(g, Vector3(x0 - 0.95, floor_y, z), Vector3(x0 - 0.95, floor_y + 1.68, z), 0.06, 0.055, logs[0], 6)
	wb._solid(pile, 1)
	# Chopping block with an axe in it, chips and a few split logs.
	var cb := spot(-5.7, 2.6, 0.3)
	var stump := rod(cb, Vector3(0, -0.1, 0), Vector3(0, 0.55, 0), 0.36, 0.33, logs[2], 12)
	rod(cb, Vector3(0, 0.548, 0), Vector3(0, 0.562, 0), 0.31, 0.31, log_end, 12, false)
	wb._solid(stump, 0)
	var axe := Node3D.new()
	axe.position = Vector3(0.05, 0.58, 0.0)
	axe.rotation = Vector3(0.0, 0.4, 0.62)
	cb.add_child(axe)
	rod(axe, Vector3(0, 0, 0), Vector3(0, 0.78, 0), 0.024, 0.02, logs[2], 6)
	part(axe, wb.box(0.2, 0.12, 0.035), iron, Vector3(0.06, 0.04, 0))
	part(axe, wb.box(0.06, 0.15, 0.04), iron, Vector3(-0.02, 0.06, 0))
	for i in 10:
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.45, 1.1)
		part(cb, wb.box(0.09, 0.02, 0.05), plank, Vector3(cos(a) * d, gy(-5.7 + cos(a) * d, 2.6 + sin(a) * d) - gy(-5.7, 2.6) + 0.01, sin(a) * d), Vector3(0, rng.randf() * TAU, 0), Vector3.ONE, false)
	for i in 3:
		var a2 := 1.2 + i * 0.9
		var p := Vector3(cos(a2) * 0.75, 0.1, sin(a2) * 0.75)
		log_piece(cb, p, p + Vector3(cos(a2 + 1.4), 0, sin(a2 + 1.4)) * 0.55, 0.1)


# ---------------- the yard ----------------
func _yard() -> void:
	# Hides stretched on frames, south-west of the porch.
	_hide_frame(-6.2, 7.6, 0.45, hide_deer)
	_hide_frame(-4.1, 8.6, 0.2, hide_wolf)
	_drying_rack(8.3, 5.4, -0.6)
	_fire_pit(-1.6, 9.2)
	_smokehouse(8.9, -2.6, -0.25)
	# Barrels, crates and sacks east of the porch, a target further out for practice.
	var stores: Array = [["props/nick/barrel.glb", 5.5, 2.6, 0.2, 1.05], ["props/farm/mdvl_props_barrel_01.glb", 6.25, 3.1, 1.1, 1.0],
		["props/farm/mdvl_props_crate_01.glb", 5.7, 3.85, 0.3, 0.6], ["props/farm/mdvl_props_sack_01.glb", 6.5, 2.15, 0.9, 0.55],
		["props/farm/mdvl_props_rope_coil_01.glb", 5.95, 1.6, 0.0, 0.18], ["props/farm/mdvl_props_basket_01.glb", 7.3, -0.4, 0.4, 0.4],
		["props/stylized-armory/SFFS_Crab_Trap.fbx", 7.4, -4.4, 0.6, 0.55], ["props/farm/mdvl_props_water_trough_01.glb", -5.6, -4.6, 1.57, 0.55]]
	for s in stores:
		var at := spot(float(s[1]), float(s[2]))
		var pr := prop(at, String(s[0]), Vector3.ZERO, float(s[3]), float(s[4]))
		if pr != null and float(s[4]) > 0.45:
			wb._solid(pr, 0 if String(s[0]).contains("barrel") else 1)
	var tg := spot(13.6, 4.4, -PI / 2.0 + 0.3)
	var target := prop(tg, "props/stylized-armory/Target.fbx", Vector3.ZERO, 0.0, 1.6)
	if target != null:
		wb._solid(target, 1)
	# A bear trap set by the path, a wolf skull on a post.
	var bt := spot(3.4, 11.4, 0.7)
	_bear_trap(bt, Vector3(0, 0.03, 0), Vector3.ZERO, 1.0)
	var sp := spot(-8.4, 3.2)
	var post := rod(sp, Vector3(0, -0.2, 0), Vector3(0, 1.55, 0), 0.07, 0.06, logs[0], 6)
	wb._solid(post, 0)
	_skull_antlers(sp, Vector3(0, 1.6, 0.06), 0.8, 0.0)


func _hide_frame(lx: float, lz: float, yaw: float, hide: Material) -> void:
	var n := spot(lx, lz, yaw)
	var fr := Node3D.new()
	fr.rotation.x = -0.18
	n.add_child(fr)
	for sx: float in [-0.8, 0.8]:
		rod(fr, Vector3(sx, -0.25, 0), Vector3(sx + sx * 0.04, 2.1, 0), 0.055, 0.045, logs[rng.randi() % 3], 6)
	for yy: float in [0.35, 1.95]:
		rod(fr, Vector3(-0.95, yy, 0), Vector3(0.95, yy + 0.02, 0), 0.045, 0.045, logs[rng.randi() % 3], 6)
	var pelt := _pelt(fr, hide, Vector3(0, 1.15, 0.0), Vector2(1.2, 1.4))
	# Lacing from the hide's edge to the frame.
	var pts: Array = pelt.get_meta("outline")
	for i in range(0, pts.size(), 2):
		var p: Vector2 = pts[i]
		var a := Vector3(p.x * 1.2, 1.15 + p.y * 1.4, 0)
		var b := a
		if absf(a.x) > 0.36:
			b = Vector3(signf(a.x) * 0.8, a.y, 0)
		else:
			b = Vector3(a.x, 1.95 if a.y > 1.15 else 0.35, 0)
		rod(fr, a, b, 0.006, 0.006, rope, 4, false)
	wb._solid(n, 1)


func _drying_rack(lx: float, lz: float, yaw: float) -> void:
	var n := spot(lx, lz, yaw)
	for sx: float in [-1.3, 1.3]:
		for s: float in [-1.0, 1.0]:
			rod(n, Vector3(sx, -0.15, s * 0.42), Vector3(sx, 1.95, -s * 0.08), 0.045, 0.04, logs[rng.randi() % 3], 6)
	rod(n, Vector3(-1.55, 1.78, 0.0), Vector3(1.55, 1.78, 0.0), 0.04, 0.04, logs[2], 6)
	rod(n, Vector3(-1.5, 1.05, 0.18), Vector3(1.5, 1.05, 0.18), 0.035, 0.035, logs[1], 6)
	# Strips of meat on the top pole, fish and herb bundles lower down.
	for i in 11:
		var x := -1.15 + i * 0.23
		var hgt := rng.randf_range(0.38, 0.55)
		part(n, wb.box(0.07, hgt, 0.018), meat, Vector3(x, 1.75 - hgt / 2.0, 0.0), Vector3(rng.randf_range(-0.08, 0.08), rng.randf_range(-0.3, 0.3), rng.randf_range(-0.05, 0.05)))
	for i in 5:
		var x2 := -1.1 + i * 0.55
		rod(n, Vector3(x2, 1.04, 0.18), Vector3(x2, 0.94, 0.18), 0.006, 0.006, rope, 4, false)
		part(n, wb.sph(0.1, 8, 6), fish, Vector3(x2, 0.78, 0.18), Vector3(0, rng.randf_range(-0.3, 0.3), 0), Vector3(0.45, 1.6, 0.18))
		part(n, wb.box(0.12, 0.08, 0.01), fish, Vector3(x2, 0.6, 0.18), Vector3(0, 0, PI / 4.0))
	for x3: float in [-1.42, 1.42]:
		part(n, wb.cyl(0.02, 0.09, 0.3, 6), herb, Vector3(x3, 0.82, 0.18), Vector3(PI, 0, 0))
	wb._solid(n, 1)


func _fire_pit(lx: float, lz: float) -> void:
	var n := spot(lx, lz)
	for i in 11:
		var a := i * TAU / 11.0
		part(n, wb.sph(0.16, 7, 5), fieldstone if i % 2 else stone_dark, Vector3(cos(a) * 0.62, 0.06, sin(a) * 0.62), Vector3(0, rng.randf() * TAU, 0), Vector3(rng.randf_range(1.0, 1.4), 0.75, rng.randf_range(0.8, 1.1)))
	part(n, wb.cyl(0.55, 0.58, 0.04, 14), ash, Vector3(0, 0.0, 0), Vector3.ZERO, Vector3.ONE, false)
	for i in 4:
		var a2 := i * TAU / 4.0 + 0.4
		log_piece(n, Vector3(cos(a2) * 0.45, 0.05, sin(a2) * 0.45), Vector3(cos(a2) * 0.05, 0.3, sin(a2) * 0.05), 0.06)
	var em := StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.albedo_color = Color("#ff6a20")
	part(n, wb.cyl(0.3, 0.34, 0.05, 10), em, Vector3(0, 0.04, 0), Vector3.ZERO, Vector3.ONE, false)
	for i in 3:
		var a3 := i * TAU / 3.0
		var f: MeshInstance3D = wb.part(root, wb.cyl(0.0, 0.13, 0.45, 6), wb.flame_mat, n.position + Vector3(cos(a3) * 0.1, 0.32, sin(a3) * 0.1), Vector3.ZERO, Vector3.ONE, false)
		wb.flames.append(f)
	var l := OmniLight3D.new()
	l.light_color = Color("#ff9a40")
	l.omni_range = 9.0
	l.omni_attenuation = 0.8
	l.light_energy = 0.0
	l.position = n.position + Vector3(0, 0.8, 0)
	root.add_child(l)
	wb.torch_lights.append(l)
	# Tripod with a hanging pot.
	for i in 3:
		var a4 := i * TAU / 3.0 + 0.3
		rod(n, Vector3(cos(a4) * 0.85, -0.05, sin(a4) * 0.85), Vector3(0, 1.65, 0), 0.035, 0.03, logs[i], 6)
	rod(n, Vector3(0, 1.62, 0), Vector3(0, 0.95, 0), 0.01, 0.01, iron, 4, false)
	if prop(n, "props/stylized-armory/Cauldron.002.fbx", Vector3(0, 0.62, 0), 0.0, 0.36) == null:
		part(n, wb.sph(0.2, 10, 6), iron, Vector3(0, 0.82, 0))
	# Log seats round the fire.
	for i in 3:
		var a5 := 1.9 + i * 1.5
		var c := Vector3(cos(a5) * 1.7, 0.16, sin(a5) * 1.7)
		var t := Vector3(-sin(a5), 0, cos(a5)) * 0.7
		log_piece(n, c - t, c + t, 0.2)


func _smokehouse(lx: float, lz: float, yaw: float) -> void:
	var n := spot(lx, lz, yaw)
	var sw := 1.8
	var sh := 2.1
	part(n, wb.box(sw + 0.3, 0.6, sw + 0.3), fieldstone, Vector3(0, -0.1, 0))
	var walls := Node3D.new()
	n.add_child(walls)
	part(walls, wb.box(sw, sh, sw), plank, Vector3(0, 0.2 + sh / 2.0, 0))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			rod(walls, Vector3(sx * sw / 2.0, 0.15, sz * sw / 2.0), Vector3(sx * sw / 2.0, 0.3 + sh, sz * sw / 2.0), 0.09, 0.08, logs[1], 8)
	# Battens round the walls, soot under the eaves, a plank door with a latch, an ember glow in a vent.
	var soot: Material = wb.mat("#3a3029", "", 1.0)
	for s in 4:
		var a := s * PI / 2.0
		var face := Basis(Vector3.UP, a) * Vector3(0, 0, sw / 2.0 + 0.012)
		part(n, wb.box(sw - 0.1, 0.16, 0.012), soot, face + Vector3(0, 0.2 + sh - 0.08, 0), Vector3(0, a, 0), Vector3.ONE, false)
		for yy: float in [0.55, 1.75]:
			part(n, wb.box(sw - 0.12, 0.09, 0.04), darkw, face * 1.01 + Vector3(0, yy, 0), Vector3(0, a, 0))
	part(n, wb.box(0.8, 1.6, 0.06), plank, Vector3(0, 1.0, sw / 2.0 + 0.04))
	for yy2: float in [0.5, 1.5]:
		part(n, wb.box(0.82, 0.07, 0.03), darkw, Vector3(0, yy2, sw / 2.0 + 0.08))
	part(n, wb.box(0.2, 0.05, 0.04), iron, Vector3(0.25, 1.05, sw / 2.0 + 0.05))
	var em := StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.albedo_color = Color("#d8501c")
	part(n, wb.box(0.5, 0.08, 0.02), em, Vector3(-sw / 2.0 - 0.005, 0.35, 0.3), Vector3(0, PI / 2.0, 0), Vector3.ONE, false)
	# A small gable roof with a smoke gap along the ridge.
	for side: float in [1.0, -1.0]:
		var pl := Node3D.new()
		pl.position = Vector3(0, 0.2 + sh + 0.75, side * 0.12)
		pl.rotation = Vector3(0.75, 0.0 if side > 0.0 else PI, 0)
		n.add_child(pl)
		part(pl, wb.box(sw + 0.5, 0.1, 1.45), shingle, Vector3(0, 0.05, 0.72))
		for i in 4:
			part(pl, wb.box(sw + 0.52, 0.035, 0.1), shingle_edge, Vector3(0, 0.11, 0.25 + i * 0.33), Vector3(-0.2, 0, 0), Vector3.ONE, false)
	for sz: float in [-1.0, 1.0]:
		var gp := PackedVector2Array([Vector2(-sw / 2.0, 0), Vector2(sw / 2.0, 0), Vector2(0, 0.8)])
		var mi := MeshInstance3D.new()
		mi.mesh = wb._flat(gp)
		mi.material_override = plank_2s
		mi.position = Vector3(0, 0.2 + sh, sz * (sw / 2.0 + 0.005))
		n.add_child(mi)
	_skull_antlers(n, Vector3(0, 2.55, sw / 2.0 + 0.08), 0.75, 0.0)
	prop(n, "props/farm/mdvl_props_sack_01.glb", Vector3(-sw / 2.0 - 0.5, 0.0, 0.6), 0.5, 0.5)
	wb._solid(walls, 1)
	_smoke(n.position + Vector3(0, 0.2 + sh + 0.95, 0), 0.7)


# ---------------- small things ----------------
## A deer skull with a full rack of antlers, facing +z.
func _skull_antlers(p: Node3D, at: Vector3, sc: float, yaw: float) -> void:
	var n := Node3D.new()
	n.position = at
	n.rotation.y = yaw
	n.scale = Vector3.ONE * sc
	p.add_child(n)
	part(n, wb.sph(0.1, 10, 7), bone, Vector3(0, 0, 0.06), Vector3(-0.5, 0, 0), Vector3(0.85, 0.8, 1.6))
	part(n, wb.sph(0.07, 8, 6), bone, Vector3(0, -0.08, 0.17), Vector3(-0.5, 0, 0), Vector3(0.7, 0.6, 1.3))
	for sx: float in [-1.0, 1.0]:
		part(n, wb.sph(0.025, 6, 4), ash, Vector3(sx * 0.055, 0.02, 0.12), Vector3.ZERO, Vector3.ONE, false)
		var pts := [Vector3(sx * 0.06, 0.06, 0.0), Vector3(sx * 0.24, 0.22, -0.05), Vector3(sx * 0.38, 0.42, 0.0),
			Vector3(sx * 0.42, 0.64, 0.08), Vector3(sx * 0.36, 0.82, 0.14)]
		for i in pts.size() - 1:
			var ra := 0.034 - i * 0.006
			rod(n, pts[i], pts[i + 1], ra, ra - 0.006, bone, 6, false)
		rod(n, pts[1], pts[1] + Vector3(sx * 0.02, 0.1, 0.17), 0.018, 0.006, bone, 5, false)
		rod(n, pts[2], pts[2] + Vector3(-sx * 0.04, 0.2, 0.08), 0.018, 0.006, bone, 5, false)
		rod(n, pts[3], pts[3] + Vector3(sx * 0.1, 0.17, -0.04), 0.015, 0.005, bone, 5, false)


## A steel jaw trap: base plate, two toothed jaws and a chain.
func _bear_trap(p: Node3D, at: Vector3, rot: Vector3, sc: float) -> void:
	var n := Node3D.new()
	n.position = at
	n.rotation = rot
	n.scale = Vector3.ONE * sc
	p.add_child(n)
	part(n, wb.cyl(0.07, 0.07, 0.02, 10), iron, Vector3.ZERO)
	part(n, wb.box(0.62, 0.025, 0.06), iron, Vector3(0, 0.01, 0))
	for side: float in [-1.0, 1.0]:
		var seg := 7
		for i in seg:
			var a0 := PI * float(i) / seg
			var a1 := PI * float(i + 1) / seg
			var r := 0.24
			var q0 := Vector3(cos(a0) * r, 0.03, side * sin(a0) * r)
			var q1 := Vector3(cos(a1) * r, 0.03, side * sin(a1) * r)
			rod(n, q0, q1, 0.012, 0.012, iron, 5, false)
			var mid := (q0 + q1) / 2.0
			part(n, wb.cyl(0.0, 0.016, 0.06, 4), iron, mid + Vector3(0, 0.035, 0) - mid.normalized() * 0.01, Vector3.ZERO, Vector3.ONE, false)
	for i in 5:
		var tor := TorusMesh.new()
		tor.inner_radius = 0.012
		tor.outer_radius = 0.022
		part(n, tor, iron, Vector3(0.33 + i * 0.035, 0.012, 0), Vector3(0, 0, PI / 2.0 if i % 2 else 0.0), Vector3.ONE, false)


## A flat pelt (head, four legs, tail) as a two-sided mesh facing +z, size in metres.
func _pelt(p: Node3D, m: Material, at: Vector3, size: Vector2) -> MeshInstance3D:
	var half := [Vector2(0.0, 0.5), Vector2(0.07, 0.45), Vector2(0.1, 0.36), Vector2(0.2, 0.31), Vector2(0.44, 0.4),
		Vector2(0.45, 0.33), Vector2(0.27, 0.19), Vector2(0.31, 0.02), Vector2(0.28, -0.15), Vector2(0.46, -0.3),
		Vector2(0.42, -0.38), Vector2(0.2, -0.3), Vector2(0.07, -0.36), Vector2(0.03, -0.5)]
	var outline: Array = []
	for v in half:
		outline.append(v)
	for i in range(half.size() - 2, 0, -1):
		outline.append(Vector2(-half[i].x, half[i].y))
	if not _pelt_cache.has(size):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in outline.size():
			var a: Vector2 = outline[i]
			var b: Vector2 = outline[(i + 1) % outline.size()]
			for q in [Vector2.ZERO, a, b]:
				st.set_normal(Vector3(0, 0, 1))
				st.add_vertex(Vector3(q.x * size.x, q.y * size.y, 0))
		_pelt_cache[size] = st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = _pelt_cache[size]
	mi.material_override = m
	mi.position = at
	mi.set_meta("outline", outline)
	p.add_child(mi)
	return mi
