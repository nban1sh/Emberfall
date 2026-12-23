shader_type spatial;
// Tongues of flame standing on the ground, one MultiMesh of cards that turn toward the viewer.
// INSTANCE_CUSTOM: x when the flame starts (0..1), y a random number.
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://assets/shaders/spell_noise.gdshaderinc"

uniform vec4 hot : source_color = vec4(1.0, 0.86, 0.42, 1.0);
uniform vec4 mid : source_color = vec4(1.0, 0.36, 0.05, 1.0);
uniform float front = 1.0;
uniform float die = 0.0;
varying float rnd;
varying float live;

void vertex() {
	rnd = INSTANCE_CUSTOM.y;
	live = clamp((front - INSTANCE_CUSTOM.x) * 6.0, 0.0, 1.0) * clamp(1.25 + rnd * 0.5 - die * 1.8, 0.0, 1.0);
	vec3 pos = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - pos;
	vec2 z = vec2(to.x, to.z);
	z = length(z) > 1e-4 ? normalize(z) : vec2(0.0, 1.0);
	float s = length(MODEL_MATRIX[1].xyz);
	vec3 w = pos + vec3(z.y * VERTEX.x, VERTEX.y * live, -z.x * VERTEX.x) * s;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}

void fragment() {
	float up = clamp(1.0 - UV.y, 0.0, 1.0);
	float t = TIME * 2.6 + rnd * 40.0;
	float n = noise3(vec3(UV.x * 3.5 + rnd * 9.0, UV.y * 2.4 + t, rnd * 7.0));
	float x = (UV.x - 0.5) * 2.0 + (n - 0.5) * 1.1 * up;
	float width = 0.8 * sqrt(clamp(up * 5.0, 0.0, 1.0)) * mix(1.0, 0.15, up);
	float body = 1.0 - smoothstep(width * 0.15, width + 0.001, abs(x));
	body *= 1.0 - smoothstep(0.45, 1.0, up + (n - 0.5) * 0.7);
	body *= smoothstep(0.0, 0.06, up) * live;
	float core = body * body * (1.0 - up * 1.2);
	ALPHA = body * 0.8;
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = mix(mix(vec3(0.75, 0.09, 0.01), mid.rgb, smoothstep(0.1, 0.6, body)), hot.rgb, clamp(core * 0.95 - 0.25, 0.0, 1.0)) * body * 1.05;
}
