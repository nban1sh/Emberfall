extends RefCounted
## The mendroot plant: pale roots twisted together above the soil, a ring of broad blue-green leaves and
## arching stalks of hanging bells that glow a faint blue. One mesh and one material, shared by every
## plant, so each costs a single draw. The bells burn brighter, and motes rise, while someone needs it.

## Vertex data: COLOR is the painted colour, its alpha how strongly that spot glows. UV is the leaf's
## across (-1 to 1) and along (0 to 1). UV2.x is the kind (below), UV2.y how far the wind moves it.
const SOLID := 0.0
const LEAF := 1.0
const MOTE := 2.0
const MOTE_SIZE := 0.011
const SEE := 90.0           # metres; past this the plant is a few pixels in the grass

const SHADER := """
shader_type spatial;
render_mode diffuse_lambert_wrap, cull_disabled;
uniform vec3 leaf_col : source_color = vec3(0.37, 0.69, 0.85);
uniform vec3 glow_col : source_color = vec3(0.78, 0.96, 1.0);
instance uniform float lit = 0.0;    // 0 to 1: someone has a use for this plant
varying float kind;
void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float seed = at.x * 0.37 + at.z * 0.61;
	kind = UV2.x;
	if (kind > 1.5) {
		// Motes drift up from the bells, swelling and fading as they go. Their normals point out
		// from the middle, so the middle can be found again.
		vec3 mid = VERTEX - NORMAL * %f;
		float t = fract(TIME * 0.16 + UV.x);
		mid.y += t * 0.55;
		mid.x += sin(TIME * 0.9 + UV.x * 40.0) * 0.06;
		mid.z += cos(TIME * 0.7 + UV.x * 29.0) * 0.06;
		VERTEX = mid + NORMAL * %f * sin(t * PI) * lit * (IN_SHADOW_PASS ? 0.0 : 1.0);
	} else {
		float a = TIME * 1.5 + seed + VERTEX.x * 2.0;
		VERTEX.x += sin(a) * UV2.y * 0.035;
		VERTEX.z += cos(a * 0.8 + VERTEX.z * 2.0) * UV2.y * 0.025;
	}
}
void fragment() {
	vec3 col = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	float glow = COLOR.a;
	float thin = 0.0;
	if (kind > 1.5) {
		col = glow_col;
	} else if (kind > 0.5) {
		float across = abs(UV.x);
		// Side veins sweep forward from the middle rib.
		float w = fract(UV.y * 7.0 - across * 1.3);
		float vein = smoothstep(0.16, 0.0, min(w, 1.0 - w)) * (1.0 - across * 0.8);
		float rib = smoothstep(0.13, 0.03, across) * (1.0 - UV.y * 0.6);
		col = mix(col, leaf_col * 0.42, smoothstep(0.45, 1.0, across) * 0.65 + UV.y * UV.y * 0.25);
		col *= 1.0 - 0.22 * smoothstep(0.3, 0.5, abs(w - 0.5));
		col = mix(col, leaf_col * 0.8, max(vein * 0.35, rib * 0.85));
		glow = max(rib * 0.22, vein * 0.08);
		thin = 1.0;
	}
	ALBEDO = col;
	ROUGHNESS = mix(0.85, 0.55, thin);
	SPECULAR = 0.25;
	BACKLIGHT = col * 0.5 * thin;
	EMISSION = mix(leaf_col, glow_col, glow) * glow * mix(0.3, 0.95, lit);
}
"""

static var _mesh: ArrayMesh = null

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _i := PackedInt32Array()


## The material for one kind of plant. `def` is its entry under "nodes" in data/quests.json.
static func material(def: Dictionary) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = SHADER % [MOTE_SIZE, MOTE_SIZE]
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("leaf_col", Color(str(def.get("leaf", "#5fb0d8"))))
	m.set_shader_parameter("glow_col", Color(str(def.get("glow", "#c8f4ff"))))
	return m


## One plant. Its turn and size come from where it stands, so no two neighbours match.
static func build(mat: Material, x: float, z: float) -> MeshInstance3D:
	if _mesh == null:
		_mesh = new()._grow()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2(x, z))
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	mi.material_override = mat
	mi.rotation.y = rng.randf() * TAU
	mi.scale = Vector3.ONE * rng.randf_range(1.0, 1.25)
	mi.visibility_range_end = SEE
	return mi


func _grow() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_roots(rng)
	# Broad outer leaves that arch over, and a few younger ones standing up inside them.
	for k in 7:
		_leaf(k * TAU / 7.0 + rng.randf_range(-0.18, 0.18), rng.randf_range(0.46, 0.58), 0.105, rng.randf_range(0.75, 0.95), 1.5)
	for k in 4:
		_leaf(k * TAU / 4.0 + 0.4 + rng.randf_range(-0.2, 0.2), rng.randf_range(0.34, 0.42), 0.07, 1.25, 0.8)
	_stalk(0.3, 0.80, 0.24, 4)
	_stalk(2.5, 0.68, 0.22, 3)
	_stalk(4.5, 0.60, 0.20, 3)
	for k in 7:
		_mote(Vector3(rng.randf_range(-0.22, 0.22), rng.randf_range(0.35, 0.6), rng.randf_range(-0.22, 0.22)), k / 7.0)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_COLOR] = _c
	a[Mesh.ARRAY_TEX_UV] = _uv
	a[Mesh.ARRAY_TEX_UV2] = _uv2
	a[Mesh.ARRAY_INDEX] = _i
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	# Room for the wind and the rising motes.
	m.custom_aabb = AABB(Vector3(-0.8, -0.15, -0.8), Vector3(1.6, 1.5, 1.6))
	return m


## Three roots wound round each other like a mended rope, and five more that arch out into the soil.
func _roots(rng: RandomNumberGenerator) -> void:
	var pale := Color("#c9b48e")
	var dark := Color("#6d5238")
	for k in 3:
		var pts: Array = []
		for s in 9:
			var t := s / 8.0
			var a := k * TAU / 3.0 + t * 4.2
			var r := lerpf(0.075, 0.03, t)
			pts.append(Vector3(cos(a) * r, lerpf(-0.06, 0.24, t), sin(a) * r))
		_tube(pts, 0.042, 0.018, 6, dark, pale, 0.0)
	for k in 5:
		var a := k * TAU / 5.0 + rng.randf_range(-0.25, 0.25)
		var reach := rng.randf_range(0.30, 0.46)
		var bend := rng.randf_range(-0.7, 0.7)
		var pts: Array = []
		for s in 9:
			var t := s / 8.0
			var d := Vector3(cos(a + bend * t), 0, sin(a + bend * t)) * (0.03 + reach * t)
			d.y = lerpf(0.085, 0.012, smoothstep(0.0, 0.45, t)) - 0.05 * smoothstep(0.7, 1.0, t) + 0.010 * sin(t * 12.0 + k)
			pts.append(d)
		_tube(pts, 0.040, 0.010, 6, pale, dark, 0.0)


func _leaf(turn: float, length: float, width: float, rise: float, droop: float) -> void:
	const ALONG := 9
	const ACROSS := 4
	var out := Vector3(cos(turn), 0, sin(turn))
	var side := Vector3(-out.z, 0, out.x)
	var base := _v.size()
	var at := out * 0.05 + Vector3(0, 0.08, 0)
	for s in ALONG + 1:
		var t := s / float(ALONG)
		var ang := rise - droop * t * t * 1.25
		var fwd := out * cos(ang) + Vector3.UP * sin(ang)
		var up := Vector3.UP * cos(ang) - out * sin(ang)
		# A narrow stem, widest just past the middle, then a drawn-out tip.
		var w := width * (0.12 + pow(sin(PI * pow(t, 0.8)), 0.85)) * (1.0 - smoothstep(0.9, 1.0, t) * 0.95)
		for q in ACROSS + 1:
			var u := q / float(ACROSS) * 2.0 - 1.0
			var fold := absf(u) * w * 0.45
			var wave := sin(t * 17.0 + turn * 3.0) * 0.012 * absf(u) * sin(PI * t)
			var p := at + side * u * w + up * (fold + wave)
			var nr := (up - side * signf(u) * 0.42).normalized()
			_vert(p, nr, Color("#1d4a45").lerp(Color("#2f6f5e"), t), Vector2(u, t), LEAF, t * t * 0.9)
		at += fwd * length / ALONG
	_grid(base, ALONG, ACROSS)


## A stalk that rises, bows over and carries its bells along the bowed end.
func _stalk(turn: float, height: float, lean: float, bells: int) -> void:
	var out := Vector3(cos(turn), 0, sin(turn))
	var pts: Array = []
	for s in 11:
		var t := s / 10.0
		pts.append(out * (0.02 + lean * pow(t, 2.2) * 1.25) + Vector3.UP * (0.12 + (height - 0.12) * sin(t * 1.85) / 1.0))
	_tube(pts, 0.013, 0.005, 5, Color("#2c5a50"), Color("#6fa9b4"), 1.0)
	var side := Vector3(-out.z, 0, out.x)
	for b in bells:
		var t := 1.0 - b * 0.13
		var f := t * 10.0
		var j := mini(int(f), 9)
		var top: Vector3 = pts[j].lerp(pts[j + 1], f - j)
		var hang := side * (0.0 if b == 0 else (0.032 if b % 2 == 1 else -0.032)) + out * 0.012
		var size := 0.040 + 0.007 * b
		_tube([top, top + hang * 0.7 + Vector3(0, 0.004, 0), top + hang + Vector3(0, -0.018, 0)], 0.004, 0.003, 4, Color("#6fa9b4"), Color("#6fa9b4"), t)
		_bell(top + hang + Vector3(0, -0.014, 0), size, t)


## A hanging bell with five petal tips that curl outward, brightest at the lip, and a small bright heart.
func _bell(top: Vector3, size: float, sway: float) -> void:
	const ROUND := 10
	var rings := [[0.0, 0.12], [0.18, 0.50], [0.65, 0.62], [1.15, 0.72], [1.5, 1.08]]
	var base := _v.size()
	for r in rings.size():
		var t := r / float(rings.size() - 1)
		for q in ROUND + 1:
			var a := q * TAU / ROUND
			var tip := (1.0 if q % 2 == 0 else -1.0) * t * t
			var d := Vector3(cos(a), 0, sin(a))
			var p := top + d * float(rings[r][1]) * size * (1.0 + 0.12 * tip) + Vector3.DOWN * size * (float(rings[r][0]) + 0.17 * tip)
			var nr := (d + Vector3.UP * lerpf(0.9, 0.25, t)).normalized()
			_vert(p, nr, Color("#2f5fa8").lerp(Color("#8cc8ea"), t), Vector2.ZERO, SOLID, sway, lerpf(0.12, 0.5, t * t))
	_grid(base, rings.size() - 1, ROUND)
	_gem(top + Vector3.DOWN * size * 1.15, size * 0.24, Color("#eafcff"), SOLID, 0.0, sway, 1.0)


func _mote(mid: Vector3, phase: float) -> void:
	_gem(mid, MOTE_SIZE, Color.WHITE, MOTE, phase, 0.0, 1.0)


func _gem(mid: Vector3, r: float, col: Color, kind: float, phase: float, sway: float, glow: float) -> void:
	var base := _v.size()
	for d in [Vector3.UP, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD, Vector3.DOWN]:
		_vert(mid + d * r, d, col, Vector2(phase, 0), kind, sway, glow)
	for q in 4:
		_tri(base, base + 1 + q, base + 1 + (q + 1) % 4)
		_tri(base + 5, base + 1 + q, base + 1 + (q + 1) % 4)


func _tube(pts: Array, r0: float, r1: float, sides: int, c0: Color, c1: Color, sway: float) -> void:
	var base := _v.size()
	var last := pts.size() - 1
	var first: Vector3 = (pts[1] - pts[0]).normalized()
	var a := first.cross(Vector3.RIGHT if absf(first.x) < 0.7 else Vector3.BACK)
	for s in pts.size():
		var t := s / float(last)
		var dir: Vector3 = (pts[mini(s + 1, last)] - pts[maxi(s - 1, 0)]).normalized()
		# Carried on from the last ring, so the tube never twists shut.
		a = (a - dir * a.dot(dir)).normalized()
		var b := dir.cross(a)
		for q in sides + 1:
			var g := q * TAU / sides
			var nr := a * cos(g) + b * sin(g)
			_vert(pts[s] + nr * lerpf(r0, r1, t), nr, c0.lerp(c1, t), Vector2.ZERO, SOLID, sway * t * t)
	_grid(base, last, sides)


func _vert(p: Vector3, nr: Vector3, col: Color, uv: Vector2, kind: float, sway: float, glow := 0.0) -> void:
	_v.append(p)
	_n.append(nr)
	_c.append(Color(col.r, col.g, col.b, glow))
	_uv.append(uv)
	_uv2.append(Vector2(kind, sway))


func _grid(base: int, rows: int, cols: int) -> void:
	for r in rows:
		for q in cols:
			var a := base + r * (cols + 1) + q
			_tri(a, a + 1, a + cols + 1)
			_tri(a + 1, a + cols + 2, a + cols + 1)


## Adds a triangle wound so that its front is the side its normals point to.
func _tri(a: int, b: int, c: int) -> void:
	var front := (_v[c] - _v[a]).cross(_v[b] - _v[a])
	var out := front.dot(_n[a] + _n[b] + _n[c]) >= 0.0
	_i.append_array([a, b, c] if out else [a, c, b])
