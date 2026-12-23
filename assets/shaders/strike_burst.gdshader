shader_type spatial;
// Where a blow lands: rays and a ring thrown outward on one card that faces the viewer.
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
#include "res://assets/shaders/spell_noise.gdshaderinc"

uniform vec4 col : source_color = vec4(1.0, 0.8, 0.4, 1.0);
uniform float k = 0.0;     // 0 just hit, 1 gone
uniform float ring = 0.0;  // how strong the ring is next to the rays
uniform float seed = 0.0;

void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	vec2 d = r > 1e-4 ? p / r : vec2(1.0, 0.0);
	float n = noise3(vec3(d * 4.5, seed));
	float reach = (0.35 + 0.75 * n * n) * (0.45 + 0.75 * k);
	float ray = smoothstep(0.52, 0.8, n) * (1.0 - smoothstep(reach * 0.5, reach, r)) * smoothstep(k * 0.7 - 0.12, k * 0.7 + 0.1, r);
	float core = 1.0 - smoothstep(0.0, 0.3 * (1.0 - k) + 0.02, r);
	float at = 0.2 + 0.7 * k;
	float hoop = (smoothstep(at - 0.3, at, r) * 0.7 + 0.3 * n) * smoothstep(at - 0.3, at, r) * (1.0 - smoothstep(at, at + 0.05, r)) * ring;
	float a = clamp(ray + core + hoop, 0.0, 1.0) * (1.0 - k * k);
	ALPHA = a * 0.5;
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = mix(col.rgb, vec3(1.0), clamp(core + ray * 0.4 * (1.0 - k), 0.0, 1.0)) * a * 1.15;
}
