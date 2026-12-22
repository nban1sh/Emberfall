// The crypt bosses (scripts/boss_model.gd). Colour is painted on the vertices and its alpha is how much
// a spot glows; the fine grain comes from one tile with a kind of surface in each channel, laid over the
// body as it stands at rest, so it doesn't swim when the body moves (art-src/bosses/kit.py write_glb).
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
#include "res://assets/shaders/char_look.gdshaderinc"

uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform vec4 channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform float grain_scale = 3.0;      // tiles a metre
uniform float grain_depth = 0.006;    // how deep it looks, in metres
uniform float grain_shade : hint_range(0.0, 1.0) = 0.42;
uniform vec3 tint = vec3(1.0);
uniform float saturation = 1.0;
uniform float base_rough = 0.85;
uniform float rough_min = 0.0;
uniform float metal = 0.0;
uniform vec3 glow_color : source_color = vec3(1.0, 0.35, 0.08);
uniform float glow_energy = 2.2;
uniform float glow_beat = 0.25;       // how much the glow swells and sinks
uniform vec3 rim_color : source_color = vec3(0.6, 0.7, 0.9);
uniform float rim_energy = 1.1;      // light along its edges, so its shape shows in a dark crypt
uniform float fill = 0.14;             // keeps its dark side from going black
instance uniform float heat = 0.0;    // 0 to 1: the whole boss burns brighter (rage, or cracked open)

varying vec3 at;
varying vec3 share;

void vertex() {
	at = vec3(UV, UV2.x);
	share = vec3(UV2.y, CUSTOM0.xy);
}

void fragment() {
	vec3 w = share / max(share.x + share.y + share.z, 0.001);
	vec3 p = at * grain_scale;
	float h = dot(texture(grain, p.zy), channel) * w.x + dot(texture(grain, p.xz), channel) * w.y + dot(texture(grain, p.xy), channel) * w.z;
	// bump from the height's slope on screen (Mikkelsen), so no tangents are needed
	vec3 n = NORMAL;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, n);
	vec3 r2 = cross(n, dx);
	float det = dot(dx, r1);
	vec3 slope = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2) * grain_depth;
	float near = smoothstep(14.0, 5.0, -VERTEX.z);
	// A zero-length bumped normal (det 0 on a sliver triangle) would normalize to NaN (black on Low,
	// a white blob with glow on), so keep the plain normal there.
	vec3 bumped = abs(det) * n - slope * near;
	float blen = length(bumped);
	NORMAL = blen > 1e-6 ? bumped / blen : n;
	vec3 c = COLOR.rgb * tint * mix(1.0, h * 1.75, grain_shade);
	c = mix(vec3(dot(c, vec3(0.299, 0.587, 0.114))), c, saturation);
	float g = COLOR.a;
	ALBEDO = c * (1.0 - g * 0.6);
	ROUGHNESS = clamp(max(base_rough + (0.5 - h) * 0.35, rough_min), 0.05, 1.0);
	METALLIC = metal;
	float beat = 1.0 + glow_beat * sin(TIME * 2.3 + at.y * 4.0) + heat * 1.6;
	EMISSION = glow_color * g * glow_energy * beat + c * glow_color * heat * 0.5;
	float edge = pow(1.0 - clamp(abs(dot(n, normalize(VIEW))), 0.0, 1.0), 3.0);
	float above = 0.35 + 0.65 * clamp((INV_VIEW_MATRIX * vec4(n, 0.0)).y, 0.0, 1.0);
	EMISSION += rim_color * (c + 0.12) * edge * above * rim_energy + c * fill;
}
