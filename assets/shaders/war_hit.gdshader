shader_type spatial;
// Where a warrior's blow lands, on one card that faces the viewer: splinters of light thrown outward, and
// across them the cut itself (cut 1), or for a blunt blow a torn ring of force (cut 0).
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
#include "res://assets/shaders/spell_noise.gdshaderinc"

uniform vec4 col : source_color = vec4(1.0, 0.45, 0.12, 1.0);
uniform float k = 0.0;     // 0 just hit, 1 gone
uniform float cut = 1.0;
uniform float tilt = 0.7;  // of the cut, in radians
uniform float seed = 0.0;

void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float ct = cos(tilt);
	float st = sin(tilt);
	p = vec2(p.x * ct - p.y * st, p.x * st + p.y * ct);
	float r = length(p);
	float left = 1.0 - k;
	// splinters: narrow wedges, longest along the cut
	float turn = (atan(p.y, p.x) / TAU + 0.5) * 17.0;
	float id = floor(turn);
	float rnd = hash3(vec3(id, seed, 3.0));
	float far = (0.35 + 0.6 * rnd) * mix(1.0, 0.45 + 0.65 * abs(p.x) / max(r, 0.001), cut);
	float off = abs(fract(turn) - 0.5 + (rnd - 0.5) * 0.5) * r * 0.37;
	float from = far * k * 0.9;
	float to = far * (0.35 + 0.65 * sqrt(k));
	float along = clamp((r - from) / max(to - from, 0.01), 0.0, 1.0);
	float w = 0.028 * (1.0 - along) * left;
	float splinter = (1.0 - smoothstep(w * 0.5, w + 0.006, off)) * step(from, r) * step(r, to) * step(0.25, rnd);
	// the cut: a long thin leaf that opens at once and closes slowly
	float open = smoothstep(0.0, 0.12, k);
	float long_ = 0.95 * (0.5 + 0.5 * open);
	float leaf = 0.085 * left * left * (1.0 - pow(min(abs(p.x) / long_, 1.0), 1.5));
	float ragged = leaf * (0.75 + 0.5 * noise3(vec3(p.x * 14.0, seed, 1.0)));
	float gash = (1.0 - smoothstep(ragged * 0.75, ragged + 0.012, abs(p.y))) * step(abs(p.x), long_) * cut;
	float inside = (1.0 - smoothstep(0.0, max(ragged * 0.8, 0.001), abs(p.y))) * gash;
	// the ring: torn, thin and quick
	float n = noise3(vec3(p / max(r, 0.001) * 3.5, seed + k));
	float at = 0.15 + 0.75 * sqrt(k);
	float torn = 0.07 * left * smoothstep(0.35, 0.75, n);
	float hoop = (1.0 - smoothstep(torn * 0.4, torn + 0.01, abs(r - at + (n - 0.5) * 0.1))) * step(0.004, torn) * (1.0 - cut);
	float core = (1.0 - smoothstep(0.0, 0.24 * left * left + 0.01, r)) * mix(1.0, 0.4, cut);
	float glow = exp(-r * 5.0) * left * left * 0.45;
	float solid = clamp(max(max(splinter, gash), max(hoop, core)), 0.0, 1.0);
	float hot = clamp(max(max(inside, core), splinter * (1.0 - along) * left), 0.0, 1.0);
	vec3 c = mix(mix(col.rgb * 0.6, col.rgb, left), vec3(1.0, 0.94, 0.84), hot * 0.85);
	float a = solid * (1.0 - smoothstep(0.75, 1.0, k));
	ALPHA = a * 0.8;
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = c * a * 1.1 + col.rgb * glow * (1.0 - a);
}
