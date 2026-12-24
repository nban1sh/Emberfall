extends RefCounted
## The woods' boulders and small stones, sculpted here and painted like the trees and grass.
## A lump is cut by a handful of flat faces with softly worn edges, so it reads as chipped stone from
## every side. Colours are painted per corner: dark in the grass, pale on worn edges. The shader adds
## brush strokes and moss, and brings the ground's own green up round the foot.

const BRUSH := "res://assets/textures/painted/plaster.png"
const SIDE := 8             # squares along each side of the cube the lump is pressed from

const SHADER := """
shader_type spatial;
render_mode diffuse_lambert_wrap;
uniform sampler2D brush : hint_default_white, filter_linear_mipmap, repeat_enable;
%s
varying vec3 wpos;
varying vec3 wnrm;
varying vec3 grass;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	grass = meadow_col(wpos.xz);
}
void fragment() {
	vec3 n = normalize(wnrm);
	vec3 an = abs(n);
	// Painted strokes, laid on whichever side the face looks to.
	vec2 uv = an.y > max(an.x, an.z) ? wpos.xz : (an.x > an.z ? wpos.zy : wpos.xy);
	vec2 dx = an.y > max(an.x, an.z) ? dFdx(wpos).xz : (an.x > an.z ? dFdx(wpos).zy : dFdx(wpos).xy);
	vec2 dy = an.y > max(an.x, an.z) ? dFdy(wpos).xz : (an.x > an.z ? dFdy(wpos).zy : dFdy(wpos).xy);
	vec3 b = textureGrad(brush, uv * 0.55, dx * 0.55, dy * 0.55).rgb;
	float stroke = (b.g - 0.5) * 2.0;
	vec3 col = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	col *= 1.0 + (b - 0.5) * 2.6;
	// Faces turned up catch a warm light, faces turned away go cool.
	col *= mix(vec3(0.86, 0.93, 1.06), vec3(1.08, 1.04, 0.95), smoothstep(-0.3, 0.8, n.y));
	// Moss on top, with a ragged brushed edge; COLOR.a says how much this stone has.
	float moss = smoothstep(0.50, 0.68, n.y + stroke * 1.1 + (COLOR.a - 0.5) * 0.7);
	col = mix(col, grass * (0.62 + stroke * 0.7), moss * 0.88);
	// UV.y is the height above the foot in metres: green light and damp creep up from the grass.
	col = mix(grass * 0.42, col, smoothstep(-0.05, 0.42, UV.y + stroke * 0.35));
	ALBEDO = col;
	ROUGHNESS = 0.95;
	SPECULAR = 0.12;
}
"""

## Each shape: seed, half its length, height and depth in metres, how many cuts, how much moss (0 to 1).
const BIG := [[5, Vector3(0.85, 0.80, 0.70), 11, 0.55], [23, Vector3(1.08, 0.88, 0.88), 14, 0.45], [41, Vector3(0.95, 0.62, 0.78), 10, 0.40]]
const SMALL := [[7, Vector3(0.27, 0.20, 0.21), 7, 0.4], [19, Vector3(0.24, 0.23, 0.22), 7, 0.6], [31, Vector3(0.30, 0.16, 0.22), 7, 0.5]]
const SUNK := 0.32          # how much of the height lies below the origin, in the ground


static func material(art, assets) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = SHADER % art.MEADOW
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("brush", load(BRUSH))
	art._set_meadow(m, assets)
	return m


## One stone, its origin at ground level. `spec` is a line of BIG or SMALL.
static func build(spec: Array, mat: Material) -> ArrayMesh:
	var half: Vector3 = spec[1]
	var side: int = SIDE if half.x > 0.5 else 5
	var rng := RandomNumberGenerator.new()
	rng.seed = int(spec[0])
	# The cuts: unit normals spread evenly round the lump, then jittered, each with its own depth.
	var cuts: Array = []
	var many: int = spec[2]
	for k in many:
		var y := 1.0 - 2.0 * (k + 0.5) / many
		var a := k * 2.39996 + rng.randf_range(-0.45, 0.45)
		var r := sqrt(1.0 - y * y)
		var d := Vector3(cos(a) * r, clampf(y + rng.randf_range(-0.15, 0.15), -1.0, 1.0), sin(a) * r).normalized()
		# None from below: an undercut foot would look balanced on the grass.
		cuts.append([d, rng.randf_range(0.74, 1.0) if d.y > -0.25 else 1.3])
	var wear := FastNoiseLite.new()
	wear.seed = int(spec[0])
	wear.frequency = 1.1
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for f in 6:
		var axis := [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD][f] as Vector3
		var s := Vector3(axis.y, axis.z, axis.x)
		var t := axis.cross(s)
		var base := v.size()
		for i in side + 1:
			for j in side + 1:
				# tan() evens out the squares once the cube is pressed into a ball
				var d := (axis + s * tan((i / float(side) * 2.0 - 1.0) * PI / 4.0) + t * tan((j / float(side) * 2.0 - 1.0) * PI / 4.0)).normalized()
				var p := _skin(d, cuts, wear)
				# The slope of the skin itself, so neighbouring faces of the cube agree.
				var e1 := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
				var e2 := d.cross(e1)
				var pa := _skin((d + e1 * 0.035).normalized(), cuts, wear) - _skin((d - e1 * 0.035).normalized(), cuts, wear)
				var pb := _skin((d + e2 * 0.035).normalized(), cuts, wear) - _skin((d - e2 * 0.035).normalized(), cuts, wear)
				var nr := (pa * half).cross(pb * half).normalized()
				if nr.dot(d) < 0.0:
					nr = -nr
				var q := p * half
				q.y += half.y * (1.0 - 2.0 * SUNK)
				# Edges: where two cuts lie equally close the stone is worn pale.
				var edge := _edge(d, cuts)
				var tone := 0.49 + 0.15 * edge + 0.05 * wear.get_noise_3dv(p * 2.0)
				var col := Color(tone * 1.0, tone * 0.985, tone * 0.95)
				v.append(q)
				n.append(nr)
				c.append(Color(col.r, col.g, col.b, float(spec[3])))
				uv.append(Vector2(0.0, q.y))
		for i in side:
			for j in side:
				var a := base + i * (side + 1) + j
				for tri in [[a, a + 1, a + side + 1], [a + 1, a + side + 2, a + side + 1]]:
					var front := (v[tri[2]] - v[tri[0]]).cross(v[tri[1]] - v[tri[0]])
					idx.append_array(tri if front.dot(n[tri[0]]) >= 0.0 else [tri[0], tri[2], tri[1]])
	var im := ImporterMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, mat)
	im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()


## How far the stone reaches in direction d: the nearest cut, blended softly into its neighbours.
static func _skin(d: Vector3, cuts: Array, wear: FastNoiseLite) -> Vector3:
	const SHARP := 26.0
	var sum := exp(-SHARP * 1.12)
	for k in cuts:
		var along := d.dot(k[0])
		if along > 0.15:
			sum += exp(-SHARP * float(k[1]) / along)
	var p := d * (-log(sum) / SHARP) * (1.0 + 0.05 * wear.get_noise_3dv(d * 1.6))
	# The foot spreads as it goes into the ground.
	var foot := 1.0 + 0.14 * smoothstep(0.15, -0.55, p.y)
	return Vector3(p.x * foot, p.y, p.z * foot)


## 1 on an edge between two cuts, 0 in the middle of a face.
static func _edge(d: Vector3, cuts: Array) -> float:
	var a := 9.0
	var b := 9.0
	for k in cuts:
		var along := d.dot(k[0])
		if along > 0.15:
			var r := float(k[1]) / along
			if r < a:
				b = a
				a = r
			elif r < b:
				b = r
	return 1.0 - smoothstep(0.0, 0.12, b - a)
