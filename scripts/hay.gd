extends RefCounted
## Hay bales, round and square: packed stalks tied with twine, soft edges and a few loose straws.
## Round ones lie along x and show the rolled-up spiral at both ends; square ones show pressed layers.
## Every bale shares one material, so static_merge.gd joins them with their neighbours.

const STRAW := "res://assets/textures/painted/straw.png"
const LAYER := 0.1          # metres between the creases on a bale's ends

## COLOR is the paint, its alpha 0 on the ends, where creases part the layers. UV is in metres, the
## stalks lying along x. `wpos` tells static_merge.gd this looks the same once joined.
const SHADER := """
shader_type spatial;
render_mode diffuse_lambert_wrap, cull_disabled;
uniform sampler2D straw : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ground_noise : hint_default_white, filter_linear_mipmap, repeat_enable;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 s = texture(straw, UV * 1.15).rgb * 2.0;
	vec3 col = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)) * mix(vec3(1.0), s * s, 0.8);
	float f = fract(UV.y / %.3f + (s.g - 1.0) * 0.25);
	float crease = smoothstep(0.22, 0.0, min(f, 1.0 - f)) * (1.0 - COLOR.a);
	col *= 1.0 - 0.55 * crease;
	col *= 0.85 + 0.3 * texture(ground_noise, wpos.xz * 0.35 + wpos.y * 0.2).g;
	ALBEDO = col;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	RIM = 0.12;
	RIM_TINT = 0.7;
}
"""

const GOLD := Color("#d8b45c")
const TWINE := Color("#7a5a30")

static var _mat: ShaderMaterial = null

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _uv := PackedVector2Array()
var _i := PackedInt32Array()
var _rng := RandomNumberGenerator.new()


static func material() -> ShaderMaterial:
	if _mat == null:
		var sh := Shader.new()
		sh.code = SHADER % LAYER
		_mat = ShaderMaterial.new()
		_mat.shader = sh
		_mat.set_shader_parameter("straw", load(STRAW))
		_mat.set_shader_parameter("ground_noise", load("res://assets/textures/ground_noise.png"))
	return _mat


## A rolled bale lying on its side along x, its middle at the origin.
static func round_bale(radius: float, length: float, seed_v: int = 1) -> ArrayMesh:
	var h = new()
	h._rng.seed = seed_v
	var outline: Array = []
	for k in 21:
		var a := k * TAU / 20.0 - PI / 2.0
		var d := Vector2(cos(a), sin(a))
		# It has settled a little under its own weight.
		outline.append([Vector2(d.x * radius, maxf(d.y * radius, -radius * 0.965)), d, a + PI / 2.0])
	h._loft(outline, length / 2.0, 0.07, [-0.6, -0.2, 0.2, 0.6], true)
	h._loose(outline, length / 2.0, 34)
	return h._mesh()


## A pressed bale, its longest side along x, its middle at the origin.
static func square_bale(size: Vector3, seed_v: int = 1) -> ArrayMesh:
	var h = new()
	h._rng.seed = seed_v
	const R := 0.07
	var outline: Array = []
	var hz := size.z / 2.0 - R
	var hy := size.y / 2.0 - R
	for q in 4:
		var mid := Vector2(hz if q == 0 or q == 3 else -hz, hy if q < 2 else -hy)
		for k in 3:
			var a := (q + k / 2.0) * PI / 2.0
			var d := Vector2(cos(a), sin(a))
			outline.append([mid + d * R, d, a])
	outline.append(outline[0])
	h._loft(outline, size.x / 2.0, 0.05, [-0.42, 0.42], false)
	h._loose(outline, size.x / 2.0, 22)
	return h._mesh()


## Loose straw strewn over the ground, size metres across, its middle at the origin: a lumpy bed with
## stalks lying every way on top and spilling a little over the edges.
static func bedding(size: Vector2, seed_v: int = 1) -> ArrayMesh:
	var h = new()
	var rng: RandomNumberGenerator = h._rng
	rng.seed = seed_v
	var bumps := FastNoiseLite.new()
	bumps.seed = seed_v
	bumps.frequency = 0.9
	var nx := int(size.x / 0.4)
	var nz := int(size.y / 0.4)
	for r in nz + 1:
		for q in nx + 1:
			var x := (float(q) / nx - 0.5) * size.x
			var z := (float(r) / nz - 0.5) * size.y
			var edge := q == 0 or r == 0 or q == nx or r == nz
			var n := bumps.get_noise_2d(x, z)
			var col := GOLD.darkened(0.3 - n * 0.25)
			h._vert(Vector3(x, -0.03 if edge else 0.03 + n * 0.03, z), Vector3.UP, Color(col.r, col.g, col.b, 1.0), Vector2(x, z))
	h._grid(0, nz, nx)
	for k in int(size.x * size.y * 22.0):
		var at := Vector3(rng.randf_range(-0.5, 0.5) * size.x, rng.randf_range(0.045, 0.085), rng.randf_range(-0.5, 0.5) * size.y)
		var turn := rng.randf() * TAU
		var way := Vector3(cos(turn), rng.randf_range(-0.08, 0.14), sin(turn)) * rng.randf_range(0.08, 0.2)
		var side := Vector3(-sin(turn), 0, cos(turn)) * 0.009
		var col := GOLD.darkened(0.2).lerp(GOLD.lightened(0.3), rng.randf())
		var base: int = h._v.size()
		for p in [at - way - side, at - way + side, at + way]:
			h._vert(p, Vector3.UP, Color(col.r, col.g, col.b, 1.0), Vector2(p.x, p.z))
		h._i.append_array([base, base + 1, base + 2])
	return h._mesh()


## Skins an outline (points in z and y, each with its normal and angle) along x from -half to half.
## `ties` are where the twine bites in, as parts of half; `rim` is how far the edges are rounded.
func _loft(outline: Array, half: float, rim: float, ties: Array, rolled: bool) -> void:
	# Rows along the bale: [x, how far drawn in, shade, twine]
	var rows: Array = [[-half, rim, 0.80, false], [-half + rim * 0.4, rim * 0.25, 0.95, false], [-half + rim * 1.4, 0.0, 1.0, false]]
	for t in ties:
		var x := float(t) * half
		rows.append_array([[x - 0.05, 0.0, 1.0, false], [x - 0.013, 0.022, 0.62, false], [x - 0.012, 0.012, 1.0, true],
			[x + 0.012, 0.012, 1.0, true], [x + 0.013, 0.022, 0.62, false], [x + 0.05, 0.0, 1.0, false]])
	rows.append_array([[half - rim * 1.4, 0.0, 1.0, false], [half - rim * 0.4, rim * 0.25, 0.95, false], [half, rim, 0.80, false]])
	var low := INF
	var high := -INF
	for o in outline:
		low = minf(low, o[0].y)
		high = maxf(high, o[0].y)
	var base := _v.size()
	var cols := outline.size()
	var bumps := FastNoiseLite.new()
	bumps.seed = _rng.seed
	bumps.frequency = 2.2
	for r in rows.size():
		var row: Array = rows[r]
		var a: Array = rows[maxi(r - 1, 0)]
		var b: Array = rows[mini(r + 1, rows.size() - 1)]
		var lean := (float(b[1]) - float(a[1])) / maxf(float(b[0]) - float(a[0]), 0.02)
		if r == 0 or r == rows.size() - 1:
			lean = signf(row[0]) * 1.2
		var along := 0.0
		for k in cols:
			var o: Array = outline[k]
			if k > 0:
				along += (o[0] as Vector2).distance_to(outline[k - 1][0])
			var p := Vector3(row[0], o[0].y, o[0].x)
			var d := Vector3(0, o[1].y, o[1].x)
			p += d * (bumps.get_noise_3dv(p) * 0.03 - float(row[1]))
			var shade := float(row[2]) * lerpf(0.72, 1.0, smoothstep(0.0, 0.45, (p.y - low) / (high - low)))
			var col: Color = (TWINE if row[3] else GOLD) * shade
			_vert(p, (d + Vector3.RIGHT * clampf(lean, -1.2, 1.2)).normalized(), Color(col.r, col.g, col.b, 1.0),
				Vector2(along, row[0]) if rolled else Vector2(row[0], along))
	_grid(base, rows.size() - 1, cols - 1)
	for s in [-1.0, 1.0]:
		_end(outline, s * half, rim, rolled, low, high)


func _end(outline: Array, x: float, rim: float, rolled: bool, low: float, high: float) -> void:
	var base := _v.size()
	var cols := outline.size()
	for r in 4:
		var s := [1.0, 0.72, 0.38, 0.02][r] as float
		for k in cols:
			var o: Array = outline[k]
			var q: Vector2 = (o[0] - o[1] * rim) * s
			var p := Vector3(x + signf(x) * 0.035 * (1.0 - s * s), q.y, q.x)
			var shade := 0.92 * lerpf(0.72, 1.0, smoothstep(0.0, 0.45, (p.y - low) / (high - low)))
			var turn := k / float(cols - 1)
			_vert(p, Vector3(signf(x), q.y * 0.4, q.x * 0.4).normalized(), Color(GOLD.r * shade, GOLD.g * shade, GOLD.b * shade, 0.0),
				Vector2(turn * 2.0, q.length() + turn * LAYER) if rolled else Vector2(q.x, q.y))
	_grid(base, 3, cols - 1)


## Straws that have worked loose: slim slivers that break up the outline.
func _loose(outline: Array, half: float, many: int) -> void:
	for k in many:
		var o: Array = outline[_rng.randi() % (outline.size() - 1)]
		var d := Vector3(0, o[1].y, o[1].x)
		if d.y < -0.5:
			continue
		var at := Vector3(_rng.randf_range(-0.92, 0.92) * half, o[0].y, o[0].x) - d * 0.01
		var way := (d * _rng.randf_range(0.25, 0.7) + Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.6, 0.3), _rng.randf_range(-0.5, 0.5))).normalized()
		var side := way.cross(d).normalized() * 0.006
		var tip := at + way * _rng.randf_range(0.06, 0.13)
		var base := _v.size()
		var col := GOLD.lightened(_rng.randf_range(0.0, 0.3))
		for p in [at - side, at + side, tip]:
			_vert(p, d, Color(col.r, col.g, col.b, 1.0), Vector2(0.3, 0.3))
		_i.append_array([base, base + 1, base + 2])


func _vert(p: Vector3, nr: Vector3, col: Color, uv: Vector2) -> void:
	_v.append(p)
	_n.append(nr)
	_c.append(col)
	_uv.append(uv)


func _grid(base: int, rows: int, cols: int) -> void:
	for r in rows:
		for q in cols:
			var a := base + r * (cols + 1) + q
			for t in [[a, a + 1, a + cols + 1], [a + 1, a + cols + 2, a + cols + 1]]:
				var front := (_v[t[2]] - _v[t[0]]).cross(_v[t[1]] - _v[t[0]])
				_i.append_array(t if front.dot(_n[t[0]] + _n[t[1]] + _n[t[2]]) >= 0.0 else [t[0], t[2], t[1]])


func _mesh() -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_COLOR] = _c
	a[Mesh.ARRAY_TEX_UV] = _uv
	a[Mesh.ARRAY_INDEX] = _i
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m
