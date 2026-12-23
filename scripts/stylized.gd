extends RefCounted
## Stylized "painted" look: shaders and procedural meshes for terrain, trees, grass, rocks and buildings.
## Soft wrap lighting, painted colour variation and rounded shapes instead of flat blocks.
## Real glTF art can replace any mesh here later; the shaders work with any mesh that has vertex colours.

const NOISE := """
float hash12(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
vec2 hash22(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973)); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.xx + p3.yz) * p3.zy); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) { float a = 0.5; float s = 0.0; for (int i = 0; i < 4; i++) { s += a * vnoise(p); p = p * 2.03 + vec2(1.7, 9.2); a *= 0.5; } return s / 0.9375; }
vec3 voronoi(vec2 p) {
	vec2 n = floor(p); vec2 f = fract(p); float f1 = 8.0; float f2 = 8.0; float id = 0.0;
	for (int j = -1; j <= 1; j++) { for (int i = -1; i <= 1; i++) {
		vec2 g = vec2(float(i), float(j)); vec2 r = g + hash22(n + g) - f; float d = dot(r, r);
		if (d < f1) { f2 = f1; f1 = d; id = hash12(n + g); } else if (d < f2) { f2 = d; }
	} }
	return vec3(sqrt(f2) - sqrt(f1), id, sqrt(f1));
}
"""

const TERRAIN_SHADER := """
shader_type spatial;
render_mode diffuse_lambert_wrap;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
%s
void fragment() {
	vec3 base = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	vec2 p = wpos.xz;
	float n1 = fbm(p * 0.04);
	float n2 = fbm(p * 0.3 + 7.0);
	float n3 = vnoise(p * 2.4) * 0.6 + vnoise(p * 6.0 + 3.0) * 0.4;
	float green = clamp((base.g - max(base.r, base.b)) * 14.0, 0.0, 1.0);
	vec3 g = base * (0.72 + 0.56 * n1);
	g = mix(g, g * vec3(1.3, 1.15, 0.55), smoothstep(0.55, 0.8, n1) * 0.7);
	g = mix(g, g * vec3(0.7, 0.88, 0.85), smoothstep(0.5, 0.78, n2) * 0.6);
	g *= 0.86 + 0.28 * n3;
	vec3 other = base * (0.82 + 0.3 * n2) * (0.88 + 0.24 * n3);
	vec3 col = mix(other, g, green);
	vec3 pv = voronoi(p * 1.7);
	float peb = smoothstep(0.3, 0.16, pv.z) * step(0.7, pv.y) * UV.x;
	col = mix(col, col * 1.35 + vec3(0.02), peb * 0.7);
	float cob = 1.0 - COLOR.a;
	vec3 cv = voronoi(p * 2.4);
	vec3 st = base * (0.8 + 0.36 * cv.y) * (0.88 + 0.2 * n3);
	st *= mix(0.78, 1.0, smoothstep(0.05, 0.25, cv.x));
	st = mix(base * 0.42, st, smoothstep(0.025, 0.08, cv.x));
	col = mix(col, st, cob);
	ALBEDO = col;
	ROUGHNESS = 0.95;
	SPECULAR = 0.12;
}
"""

## The meadow's colours, shared by the ground and the grass blades so that a blade's foot is exactly
## the colour of the ground it stands on: broad patches from deep to sunlit green with some straw gold,
## and gusts of wind that cross the fields as soft bands of light. ground_noise.png holds the patches.
const MEADOW := """
uniform sampler2D ground_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 deep_col : source_color = vec3(0.27, 0.45, 0.16);
uniform vec3 fresh_col : source_color = vec3(0.45, 0.62, 0.22);
uniform vec3 gold_col : source_color = vec3(0.66, 0.66, 0.30);
vec3 meadow_col(vec2 p) {
	vec2 a = textureLod(ground_noise, p / 170.0, 0.0).rg;
	float b = textureLod(ground_noise, vec2(p.y, -p.x) / 53.0 + 0.31, 0.0).g;
	vec3 c = mix(deep_col, fresh_col, smoothstep(0.25, 0.72, a.r * 0.65 + b * 0.35));
	return mix(c, gold_col, smoothstep(0.52, 0.85, a.g * 0.7 + b * 0.3) * 0.65);
}
float gust(vec2 p) {
	return smoothstep(0.5, 0.85, textureLod(ground_noise, p / 95.0 - vec2(0.040, 0.026) * TIME, 0.0).b);
}
"""

## The outdoor ground: brushed meadow and trodden earth (assets/textures/meadow and dirt, painted by
## art-src/ground/paint_ground.py), and the castle's cobbles. The vertex colour carries the zone's own
## colour, alpha 0 is cobble, UV.x is path. The meadow and dirt textures hold only variation round mid
## grey. Costs 5 texture reads on grass and earth; the cobble's reads are skipped where there is none.
const TERRAIN_TEX_SHADER := """
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;
uniform sampler2D meadow_a : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_a : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_n : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_wall = false;
uniform bool has_wall_n = false;
uniform float meadow_size = 4.0;
uniform float dirt_size = 4.0;
uniform float wall_size = 2.0;
uniform float meadow_strength = 1.0;
uniform float dirt_strength = 1.0;
uniform vec3 path_col : source_color = vec3(0.62, 0.50, 0.34);
// The plain grass tile's colour (TCOL[0] in world_builder.gd), linear: other tiles are tinted against it.
const vec3 GRASS_BASE = vec3(0.0872, 0.2684, 0.0259);
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
%s
%s
void fragment() {
	vec3 base = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	vec2 p = wpos.xz;
	float path = UV.x;
	float cob = 1.0 - COLOR.a;
	vec3 md = texture(meadow_a, p / meadow_size).rgb;
	vec3 dd = texture(dirt_a, p / dirt_size).rgb;
	// Where grass gives way to earth: a ragged edge that follows the brush strokes, not a smooth fade.
	float rag = (md.g - 0.5) * 1.6 + (dd.g - 0.5) * 0.6;
	float w = path - rag * 0.5;
	float green = clamp((base.g - max(base.r, base.b)) * 14.0, 0.0, 1.0);
	float gw = min(1.0 - smoothstep(0.42, 0.56, w), smoothstep(0.02, 0.3, green + rag * 0.25));
	vec3 g = meadow_col(p) * clamp(base / GRASS_BASE, vec3(0.4), vec3(1.4));
	g *= 1.0 + (md - 0.5) * 2.0 * meadow_strength;
	g *= 1.0 + 0.16 * gust(p);
	vec3 soil = mix(base, path_col * (0.88 + 0.2 * path), smoothstep(0.0, 0.3, path));
	soil *= 1.0 + (dd - 0.5) * 2.0 * dirt_strength;
	// Earth lies a little in the shade of the grass at its edge.
	soil *= mix(0.72, 1.0, smoothstep(0.42, 0.8, w + (1.0 - green) * 0.2));
	vec3 col = mix(soil, g, gw);
	if (cob > 0.004) {
		vec3 st;
		if (has_wall) {
			vec2 uv = p / wall_size;
			vec2 dx = dFdx(uv);
			vec2 dy = dFdy(uv);
			vec3 wt = textureGrad(wall_a, uv, dx, dy).rgb;
			vec3 wa = textureLod(wall_a, uv, 12.0).rgb;
			st = base * 1.6 * (wt / max(wa, vec3(0.03))) * 0.75 + wt * 0.25;
			if (has_wall_n) {
				vec3 n = textureGrad(wall_n, uv, dx, dy).rgb * 2.0 - 1.0;
				NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(n.x, 0.0, -n.y, 0.0)).xyz * cob);
			}
		} else {
			vec3 cv = voronoi(p * 2.4);
			st = base * (0.8 + 0.36 * cv.y);
			st = mix(base * 0.42, st, smoothstep(0.025, 0.08, cv.x));
		}
		col = mix(col, st, cob);
	}
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
"""

## pattern: 0 plain, 1 stone bricks, 2 roof shingles, 3 wood planks, 4 cobbles, 5 plaster
const PAINT_SHADER := """
shader_type spatial;
render_mode diffuse_lambert_wrap;
uniform vec4 albedo : source_color = vec4(1.0);
uniform int pattern = 0;
uniform float scale = 1.0;
uniform float rough = 0.9;
uniform bool use_vc = false;
varying vec3 wpos;
varying vec3 wnrm;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
%s
void fragment() {
	vec3 base = albedo.rgb;
	if (use_vc) { base *= pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)); }
	vec3 an = abs(wnrm);
	bool top = an.y > an.x && an.y > an.z;
	vec2 uv = top ? wpos.xz : (an.x > an.z ? vec2(wpos.z, wpos.y) : vec2(wpos.x, wpos.y));
	uv *= scale;
	float grime = fbm(wpos.xz * 0.25 + vec2(wpos.y * 0.3));
	float fine = vnoise(uv * 4.0);
	vec3 col = base * (0.9 + 0.2 * fine);
	if (pattern == 1) {
		vec2 b = uv * vec2(0.55, 1.6);
		b.x += 0.5 * mod(floor(b.y), 2.0);
		vec2 f = fract(b);
		float h = hash12(floor(b));
		float edge = min(min(f.x, 1.0 - f.x) * 2.9, min(f.y, 1.0 - f.y));
		col = base * (0.74 + 0.46 * h) * (0.84 + 0.3 * fine);
		col *= mix(0.78, 1.0, smoothstep(0.06, 0.3, edge));
		col = mix(base * 0.45, col, smoothstep(0.03, 0.08, edge));
	} else if (pattern == 2) {
		float sl = max(0.2, length(wnrm.xz));
		vec2 b = vec2(an.x > an.z ? wpos.z : wpos.x, wpos.y / sl) * scale * vec2(2.2, 3.0);
		b.x += 0.5 * mod(floor(b.y), 2.0);
		vec2 f = fract(b);
		float h = hash12(floor(b));
		col = base * (0.78 + 0.4 * h) * mix(1.15, 0.62, f.y);
		col = mix(col * 0.55, col, smoothstep(0.0, 0.08, min(f.x, 1.0 - f.x)));
		col = mix(col * 0.6, col, smoothstep(0.0, 0.08, f.y));
	} else if (pattern == 3) {
		vec2 b = uv * vec2(2.6, 0.4);
		b.y += hash12(vec2(floor(b.x), 3.0));
		vec2 f = fract(b);
		float h = hash12(floor(b));
		float grain = vnoise(vec2(uv.x * 40.0, uv.y * 3.0));
		col = base * (0.75 + 0.4 * h) * (0.82 + 0.3 * grain);
		col = mix(col * 0.45, col, smoothstep(0.0, 0.07, min(f.x, 1.0 - f.x)));
		col = mix(col * 0.6, col, smoothstep(0.0, 0.03, min(f.y, 1.0 - f.y)));
	} else if (pattern == 4) {
		vec3 v = voronoi(uv * 2.4);
		col = base * (0.8 + 0.36 * v.y) * (0.88 + 0.2 * fine);
		col *= mix(0.8, 1.0, smoothstep(0.04, 0.22, v.x));
		col = mix(base * 0.5, col, smoothstep(0.02, 0.06, v.x));
	} else if (pattern == 5) {
		col = base * (0.86 + 0.22 * fbm(uv * 0.9)) * (0.95 + 0.1 * fine);
	}
	col *= 0.84 + 0.26 * grime;
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.25;
	RIM = 0.12;
	RIM_TINT = 0.6;
}
"""

## Trees, bushes and flowers. Vertex colour carries the painted colours; UV.x is 1 on leaves, 0 on bark.
## INSTANCE_CUSTOM.rgb tints the leaves of each instance.
const FOLIAGE_SHADER := """
shader_type spatial;
render_mode diffuse_lambert_wrap, cull_disabled;
uniform float sway = 0.05;
varying vec3 tint;
varying vec3 wpos;
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float k = sway * max(VERTEX.y - 1.0, 0.0) * UV.x;
	VERTEX.x += sin(TIME * 1.3 + wp.x * 0.21 + wp.z * 0.13) * k;
	VERTEX.z += cos(TIME * 1.05 + wp.z * 0.19 + wp.x * 0.07) * k * 0.7;
	tint = INSTANCE_CUSTOM.rgb;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
%s
void fragment() {
	// Fade out leaves close to the camera so the view never gets stuck inside a tree.
	float cd = length(VERTEX);
	if (cd < 7.0) {
		ivec2 q = ivec2(mod(FRAGCOORD.xy, 4.0));
		int bi = q.x + q.y * 4;
		float bayer[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
		if ((bayer[bi] + 0.5) / 16.0 > (cd - 2.0) / 5.0) { discard; }
	}
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	c *= mix(vec3(1.0), tint, UV.x);
	float s = vnoise(wpos.xz * 2.6 + vec2(wpos.y * 2.1)) * 0.6 + vnoise(wpos.xz * 7.0 - vec2(wpos.y * 5.0)) * 0.4;
	c *= mix(0.92 + 0.16 * vnoise(wpos.xz * 9.0 + wpos.y), 0.78 + 0.42 * s, UV.x);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.08;
	BACKLIGHT = c * 0.55 * UV.x;
	RIM = 0.25 * UV.x;
	RIM_TINT = 0.7;
}
"""

## Grass blades. UV.y runs 0 at the root to 1 at the tip, UV.x is a random number per blade.
## INSTANCE_CUSTOM.rgb is the ground's own tint under the clump. A blade starts as the ground's colour
## and lightens to a sunlit tip; gusts bend it and brighten it as they pass, and it leans away from the
## player's feet. Clumps sink into the ground near the draw distance (fade_far, set by the graphics
## preset) instead of popping out. All the work is per corner, so covering the screen with it is cheap.
const GRASS_SHADER := """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled, skip_vertex_transform;
uniform vec3 tip_col : source_color = vec3(0.78, 0.86, 0.42);
uniform float tip_mix = 0.5;
uniform float root_shade = 0.8;
uniform float fade_far = 80.0;
uniform vec3 pusher = vec3(0.0, -1000.0, 0.0);
varying vec3 tint;
%s
void vertex() {
	float h = UV.y;
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float k = 1.0 - smoothstep(fade_far * 0.7, fade_far, distance(root, CAMERA_POSITION_WORLD));
	wp.y = mix(root.y - 0.08, wp.y, k);
	float g = gust(root.xz);
	float bend = h * h;
	float flutter = sin(TIME * 2.3 + wp.x * 0.7 + wp.z * 0.5 + UV.x * 5.0);
	wp.xz += vec2(0.84, 0.54) * (0.03 * flutter * (0.6 + g) + 0.17 * g) * bend;
	wp.y -= 0.06 * g * bend;
	vec2 away = wp.xz - pusher.xz;
	float near = (1.0 - smoothstep(0.25, 0.95, length(away))) * step(abs(wp.y - pusher.y), 1.5);
	wp.xz += normalize(away + vec2(0.001)) * near * 0.32 * h;
	wp.y -= near * 0.22 * h;
	vec3 c = meadow_col(root.xz) * INSTANCE_CUSTOM.rgb;
	vec3 tip = mix(c * 1.35, tip_col, tip_mix * (0.45 + 0.4 * UV.x + 0.35 * g));
	tint = mix(c * root_shade, tip, h * (0.55 + 0.45 * h)) * (1.0 + 0.16 * g);
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	// Lit like the flat ground, so a field reads as one soft surface instead of a thousand spikes.
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}
void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
"""

const GROUND_NOISE := "res://assets/textures/ground_noise.png"

var _shaders := {}


func _shader(key: String, code: String) -> Shader:
	if not _shaders.has(key):
		var s := Shader.new()
		s.code = code
		_shaders[key] = s
	return _shaders[key]


func terrain_mat(assets = null) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	if assets == null or not (assets.has_tex("ground") and assets.has_tex("dirt")):
		m.shader = _shader("terrain", TERRAIN_SHADER % NOISE)
		return m
	m.shader = _shader("terrain_tex", TERRAIN_TEX_SHADER % [NOISE, MEADOW])
	var gc: Dictionary = assets.tex_cfg("ground")
	var dc: Dictionary = assets.tex_cfg("dirt")
	m.set_shader_parameter("meadow_a", assets.textures["ground"]["albedo"])
	m.set_shader_parameter("dirt_a", assets.textures["dirt"]["albedo"])
	m.set_shader_parameter("meadow_size", float(gc.get("size_m", 4.0)))
	m.set_shader_parameter("dirt_size", float(dc.get("size_m", 4.0)))
	m.set_shader_parameter("meadow_strength", float(gc.get("strength", 1.0)))
	m.set_shader_parameter("dirt_strength", float(dc.get("strength", 1.0)))
	m.set_shader_parameter("path_col", Color(str(dc.get("path_col", "#9e8057"))))
	if assets.has_tex("wall"):
		var t: Dictionary = assets.textures["wall"]
		m.set_shader_parameter("wall_a", t["albedo"])
		m.set_shader_parameter("has_wall", true)
		if t.has("normal"):
			m.set_shader_parameter("wall_n", t["normal"])
			m.set_shader_parameter("has_wall_n", true)
		m.set_shader_parameter("wall_size", float(assets.tex_cfg("wall").get("size_m", 2.0)))
	_set_meadow(m, assets)
	return m


## The colours and noise the ground and the grass share (data/art.json, nature > grass_colors).
func _set_meadow(m: ShaderMaterial, assets) -> void:
	if ResourceLoader.exists(GROUND_NOISE):
		m.set_shader_parameter("ground_noise", load(GROUND_NOISE))
	var gc: Dictionary = assets.cfg.get("nature", {}).get("grass_colors", {}) if assets != null else {}
	for k in ["deep_col", "fresh_col", "gold_col", "tip_col"]:
		if gc.has(k):
			m.set_shader_parameter(k, Color(str(gc[k])))
	for k2 in ["tip_mix", "root_shade"]:
		if gc.has(k2):
			m.set_shader_parameter(k2, float(gc[k2]))


func paint(col: String, pattern: int = 0, scale: float = 1.0, rough: float = 0.9, use_vc: bool = false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("paint", PAINT_SHADER % NOISE)
	m.set_shader_parameter("albedo", Color(col))
	m.set_shader_parameter("pattern", pattern)
	m.set_shader_parameter("scale", scale)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("use_vc", use_vc)
	return m


## Same as paint(), drawn on both sides, for flat one-sided shapes such as barn gable ends.
func paint_2s(col: String, pattern: int = 0, scale: float = 1.0, rough: float = 0.9) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("paint2s", (PAINT_SHADER % NOISE).replace("render_mode diffuse_lambert_wrap;", "render_mode diffuse_lambert_wrap, cull_disabled;"))
	m.set_shader_parameter("albedo", Color(col))
	m.set_shader_parameter("pattern", pattern)
	m.set_shader_parameter("scale", scale)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("use_vc", false)
	return m


func foliage_mat(sway: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("foliage", FOLIAGE_SHADER % NOISE)
	m.set_shader_parameter("sway", sway)
	return m


func grass_mat(assets = null) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("grass", GRASS_SHADER % MEADOW)
	_set_meadow(m, assets)
	return m


# ---------------- mesh building ----------------
var _st: SurfaceTool
var _pend: Array = []


func _begin() -> void:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_pend.clear()


## Collects vertices three at a time and flips any triangle wound the wrong way,
## so the face the normals point out of is the front face (Godot uses clockwise fronts).
func _v(p: Vector3, n: Vector3, c: Color, uv: Vector2) -> void:
	_pend.append([p, n, c, uv])
	if _pend.size() < 3:
		return
	var a: Array = _pend[0]
	var b: Array = _pend[1]
	var d: Array = _pend[2]
	var g: Vector3 = ((b[0] as Vector3) - (a[0] as Vector3)).cross((d[0] as Vector3) - (a[0] as Vector3))
	var order := [a, b, d]
	if g.dot((a[1] as Vector3) + (b[1] as Vector3) + (d[1] as Vector3)) > 0.0:
		order = [a, d, b]
	for q in order:
		_st.set_normal(q[1])
		_st.set_color(q[2])
		_st.set_uv(q[3])
		_st.add_vertex(q[0])
	_pend.clear()


func _end() -> ArrayMesh:
	return _st.commit()


## Icosphere vertices and faces, subdivided `sub` times, unit radius.
func _ico(sub: int) -> Array:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var vs: Array = [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	for i in vs.size():
		vs[i] = (vs[i] as Vector3).normalized()
	var fs: Array = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	for s in sub:
		var cache := {}
		var nf: Array = []
		for f in fs:
			var m: Array = []
			for e in [[f[0], f[1]], [f[1], f[2]], [f[2], f[0]]]:
				var key := "%d_%d" % [mini(e[0], e[1]), maxi(e[0], e[1])]
				if not cache.has(key):
					vs.append(((vs[e[0]] as Vector3) + (vs[e[1]] as Vector3)).normalized())
					cache[key] = vs.size() - 1
				m.append(cache[key])
			nf.append([f[0], m[0], m[2]])
			nf.append([f[1], m[1], m[0]])
			nf.append([f[2], m[2], m[1]])
			nf.append([m[0], m[1], m[2]])
		fs = nf
	return [vs, fs]


## A lumpy blob of leaves. Normals bend toward `center` so a canopy shades as one soft mass.
func _leaf_blob(c: Vector3, r: Vector3, center: Vector3, top_y: float, bot_y: float, leaf: Color, noise: FastNoiseLite, sub: int = 1) -> void:
	var ico := _ico(sub)
	var vs: Array = ico[0]
	var fs: Array = ico[1]
	var pts: Array = []
	var ns: Array = []
	var cs: Array = []
	for v in vs:
		var d: Vector3 = v
		var lump := 1.0 + noise.get_noise_3dv(c + d * 2.0) * 0.35
		var p := c + Vector3(d.x * r.x, d.y * r.y, d.z * r.z) * lump
		pts.append(p)
		ns.append((d * 0.45 + (p - center).normalized() * 0.55).normalized())
		var hk := clampf((p.y - bot_y) / maxf(0.01, top_y - bot_y), 0.0, 1.0)
		var shade := lerpf(0.5, 1.12, hk) * (0.88 + 0.12 * d.y)
		var hue := leaf.lerp(Color(leaf.r * 1.25, leaf.g * 1.12, leaf.b * 0.6), clampf(hk - 0.55, 0.0, 1.0) * 0.9)
		cs.append(Color(hue.r * shade, hue.g * shade, hue.b * shade))
	for f in fs:
		for i in [0, 2, 1]:
			_v(pts[f[i]], ns[f[i]], cs[f[i]], Vector2(1, 0))


func _trunk(base: Vector3, h: float, r: float, bark: Color, lean: Vector2, seg: int = 7, flare: float = 1.7) -> void:
	var rings := [[0.0, flare], [0.18, 1.1], [0.55, 0.85], [1.0, 0.6]]
	var prev: Array = []
	for ri in rings.size():
		var k: float = rings[ri][0]
		var rr: float = r * float(rings[ri][1])
		var c := base + Vector3(lean.x * k * k, h * k, lean.y * k * k)
		var ring: Array = []
		for s in seg + 1:
			var a := TAU * float(s) / float(seg)
			var root_bump := 1.0 + (0.35 * maxf(0.0, cos(a * 3.0)) if ri == 0 else 0.0)
			var d := Vector3(cos(a), 0, sin(a))
			var stripe := 0.82 + 0.18 * sin(a * 5.0 + k * 9.0)
			ring.append([c + d * rr * root_bump, d, Color(bark.r * stripe, bark.g * stripe, bark.b * stripe)])
		if ri > 0:
			for s in seg:
				var a0: Array = prev[s]
				var a1: Array = prev[s + 1]
				var b0: Array = ring[s]
				var b1: Array = ring[s + 1]
				for q in [a0, b0, a1, a1, b0, b1]:
					_v(q[0], q[1], q[2], Vector2(0, 0))
		prev = ring


func broadleaf(seed_v: int, birch: bool) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var noise := FastNoiseLite.new()
	noise.seed = seed_v
	noise.frequency = 0.6
	_begin()
	var h := 2.6 if not birch else 3.0
	var lean := Vector2(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3))
	var bark := Color("#5b4030") if not birch else Color("#e8e2d6")
	_trunk(Vector3.ZERO, h + 0.6, 0.2 if not birch else 0.15, bark, lean)
	if birch:
		# dark birch marks
		for i in 5:
			var y := rng.randf_range(0.5, h)
			var a := rng.randf() * TAU
			var p := Vector3(cos(a) * 0.13 + lean.x * pow(y / (h + 0.6), 2.0), y, sin(a) * 0.13 + lean.y * pow(y / (h + 0.6), 2.0))
			var n := Vector3(cos(a), 0, sin(a))
			var t := n.cross(Vector3.UP) * 0.06
			var dk := Color("#2b2620")
			for q in [p - t, p + t + Vector3(0, 0.03, 0), p + t, p - t, p - t + Vector3(0, 0.03, 0), p + t + Vector3(0, 0.03, 0)]:
				_v(q + n * 0.01, n, dk, Vector2(0, 0))
	var leaf: Color = Color("#4f8a2a") if not birch else Color("#86ad3a")
	leaf = leaf.lerp(Color("#6f9a24"), rng.randf() * 0.5)
	var cy := h + (1.5 if not birch else 1.7)
	var center := Vector3(lean.x, cy, lean.y)
	var rad := 1.9 if not birch else 1.3
	var top := cy + rad * (1.0 if not birch else 1.5)
	var bot := cy - rad * 0.9
	_leaf_blob(center, Vector3(rad, rad * (0.85 if not birch else 1.25), rad), center, top, bot, leaf, noise, 2)
	var n_lumps := 6 if not birch else 4
	for i in n_lumps:
		var a := TAU * float(i) / float(n_lumps) + rng.randf() * 0.6
		var up := rng.randf_range(-0.5, 0.7)
		var d := Vector3(cos(a), up * 0.6, sin(a)).normalized()
		var lr := rad * rng.randf_range(0.5, 0.68)
		var c := center + Vector3(d.x * rad * 0.85, d.y * rad * 0.7, d.z * rad * 0.85)
		_leaf_blob(c, Vector3(lr, lr * (0.85 if not birch else 1.2), lr), center, top, bot, leaf, noise, 1)
	return _end()


func conifer(seed_v: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	_begin()
	var h := rng.randf_range(5.5, 6.8)
	_trunk(Vector3.ZERO, h * 0.5, 0.2, Color("#4e3626"), Vector2.ZERO, 6, 1.5)
	var leaf := Color("#2f6a3c").lerp(Color("#3d7a32"), rng.randf())
	var tiers := 5
	for t in tiers:
		var k := float(t) / float(tiers - 1)
		var y_bot := lerpf(1.0, h * 0.78, k)
		var y_top := y_bot + lerpf(2.2, 1.5, k)
		var rr := lerpf(2.3, 0.7, k)
		var n := 13
		var top_p := Vector3(0, y_top, 0)
		var outer: Array = []
		for i in n + 1:
			var a := TAU * float(i % n) / float(n) + float(t) * 0.7
			var jag := 1.0 if i % 2 == 0 else 0.72
			var r2 := rr * jag * rng.randf_range(0.9, 1.08) if i < n else 0.0
			outer.append(Vector3(cos(a), 0, sin(a)) * r2 + Vector3(0, y_bot - (0.35 if i % 2 == 0 else 0.0) * rr * 0.4, 0))
		outer[n] = outer[0]
		var inner_y := y_bot + 0.35
		var dark := Color(leaf.r * 0.45, leaf.g * 0.5, leaf.b * 0.5)
		var tipc := Color(leaf.r * 1.25, leaf.g * 1.2, leaf.b * 0.9)
		var midc := leaf
		for i in n:
			var p0: Vector3 = outer[i]
			var p1: Vector3 = outer[i + 1]
			var n0 := (p0 - Vector3(0, y_bot + rr * 0.5, 0)).normalized()
			var n1 := (p1 - Vector3(0, y_bot + rr * 0.5, 0)).normalized()
			_v(top_p, Vector3.UP, tipc, Vector2(1, 0))
			_v(p1, (n1 + Vector3.UP * 0.6).normalized(), midc, Vector2(1, 0))
			_v(p0, (n0 + Vector3.UP * 0.6).normalized(), midc, Vector2(1, 0))
			var ic := Vector3(0, inner_y, 0)
			_v(ic, Vector3.DOWN, dark, Vector2(1, 0))
			_v(p0, (n0 - Vector3.UP * 0.3).normalized(), dark.lerp(midc, 0.5), Vector2(1, 0))
			_v(p1, (n1 - Vector3.UP * 0.3).normalized(), dark.lerp(midc, 0.5), Vector2(1, 0))
	return _end()


func bush(seed_v: int, flowering: bool = false) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var noise := FastNoiseLite.new()
	noise.seed = seed_v
	noise.frequency = 0.9
	_begin()
	var leaf := Color("#3f7a2a").lerp(Color("#5a8a2a"), rng.randf())
	var center := Vector3(0, 0.45, 0)
	for i in 4:
		var a := TAU * float(i) / 4.0 + rng.randf()
		var c := Vector3(cos(a) * 0.35, 0.45 + rng.randf_range(-0.05, 0.2), sin(a) * 0.35) if i > 0 else Vector3(0, 0.6, 0)
		var r := rng.randf_range(0.45, 0.6)
		_leaf_blob(c, Vector3(r, r * 0.8, r), center, 1.2, 0.0, leaf, noise, 1)
	if flowering:
		var fc := Color("#f2d0e8")
		for i in 7:
			var a2 := rng.randf() * TAU
			var p := Vector3(cos(a2) * 0.55, rng.randf_range(0.55, 0.95), sin(a2) * 0.55)
			var nn := (p - center).normalized()
			var t := nn.cross(Vector3.UP).normalized() * 0.07
			var u := nn.cross(t).normalized() * 0.07
			for q in [p - t, p + u, p + t, p + t, p - u, p - t]:
				_v(q + nn * 0.05, nn, fc, Vector2(0, 0))
	return _end()


func rock(seed_v: int) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_v
	noise.frequency = 0.8
	var ico := _ico(2)
	var vs: Array = ico[0]
	var fs: Array = ico[1]
	var pts: Array = []
	for v in vs:
		var d: Vector3 = v
		var l := 1.0 + noise.get_noise_3dv(d * 1.5) * 0.45
		var p := d * l
		p.y = p.y * 0.7 if p.y > 0 else p.y * 0.35
		pts.append(p)
	_begin()
	for f in fs:
		var a: Vector3 = pts[f[0]]
		var b: Vector3 = pts[f[2]]
		var c: Vector3 = pts[f[1]]
		var fn := (b - a).cross(c - a).normalized()
		for p in [a, b, c]:
			var sn := ((p as Vector3).normalized() * 0.4 + fn * 0.6).normalized()
			var moss := smoothstep(0.55, 0.85, sn.y) * (0.6 + 0.4 * noise.get_noise_3dv(p * 3.0))
			var g := 0.42 + 0.12 * noise.get_noise_3dv(p * 4.0) + 0.1 * sn.y
			var col := Color(g, g * 0.97, g * 0.92).lerp(Color("#5a7a2c"), clampf(moss, 0.0, 1.0))
			_v(p, sn, col, Vector2(0, 0))
	return _end()


## A clump of curved, tapering grass blades about 0.6 m across and knee high. Three triangles a blade
## up close; a built-in far version draws each blade as one triangle.
func grass_clump(seed_v: int, blades: int = 32, radius: float = 0.55) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var uv := PackedVector2Array()
	var full := PackedInt32Array()
	var far := PackedInt32Array()
	for i in blades:
		# sunflower spread: even cover, no bald middle
		var a := float(i) * 2.39996 + rng.randf() * 0.7
		var off := Vector3(cos(a), 0, sin(a)) * radius * sqrt((float(i) + 0.5) / float(blades))
		var face := rng.randf() * TAU
		var side := Vector3(cos(face), 0, sin(face))
		var h := rng.randf_range(0.32, 0.62)
		var lean := Vector3(-sin(face), 0, cos(face)) * h * rng.randf_range(0.2, 0.55)
		var w := rng.randf_range(0.016, 0.029)
		var b := vs.size()
		vs.append_array(PackedVector3Array([off - side * w, off + side * w,
			off + lean * 0.28 + Vector3(0, h * 0.55, 0) - side * w * 0.8, off + lean * 0.28 + Vector3(0, h * 0.55, 0) + side * w * 0.8,
			off + lean + Vector3(0, h, 0)]))
		var rb := rng.randf()
		for k in [0.0, 0.0, 0.55, 0.55, 1.0]:
			ns.append(Vector3.UP)
			uv.append(Vector2(rb, k))
		full.append_array(PackedInt32Array([b, b + 1, b + 3, b, b + 3, b + 2, b + 2, b + 3, b + 4]))
		far.append_array(PackedInt32Array([b, b + 1, b + 4]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = full
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {0.02: far})
	return m


## A few wildflowers on stems. Petals are tinted per instance.
func flower_clump(seed_v: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	_begin()
	var stem_c := Color("#4a7a2a")
	for i in 4:
		var a := rng.randf() * TAU
		var base := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.0, 0.25)
		var h := rng.randf_range(0.3, 0.5)
		var top := base + Vector3(rng.randf_range(-0.05, 0.05), h, rng.randf_range(-0.05, 0.05))
		var sd := Vector3(0.015, 0, 0)
		for q in [base - sd, base + sd, top + sd, base - sd, top + sd, top - sd]:
			_v(q, Vector3(0, 0, 1), stem_c, Vector2(0, 0))
		for p in 5:
			var pa := TAU * float(p) / 5.0 + a
			var d := Vector3(cos(pa), 0.25, sin(pa)) * 0.09
			var t := Vector3(-sin(pa), 0, cos(pa)) * 0.04
			for q in [top, top + d + t, top + d * 1.4, top, top + d * 1.4, top + d - t]:
				_v(q, Vector3.UP, Color.WHITE, Vector2(1, 0))
		var cc := Color("#f4d44a")
		var up := Vector3(0, 0.03, 0)
		for q in [top + up + Vector3(-0.025, 0, 0), top + up + Vector3(0.025, 0, 0), top + up + Vector3(0, 0, 0.03)]:
			_v(q, Vector3.UP, cc, Vector2(0, 0))
	return _end()
