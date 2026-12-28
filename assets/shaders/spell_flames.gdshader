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
	float n = noise3(vec3(UV.x * 3.5 + rnd * 9.0, UV.y * 2.4 + t, rnd * 7.0)) * 0.65 + noise3(vec3(UV.x * 8.0, UV.y * 5.5 + t * 1.8, rnd * 11.0)) * 0.35;
	float x = (UV.x - 0.5) * 2.0;
	x += (noise3(vec3(UV.y * 2.0 + t * 0.6, rnd * 13.0, 1.0)) - 0.5) * 1.1 * up;
	// wide and low at the foot, torn into tongues above
	float width = mix(0.72, 0.12, smoothstep(0.0, 0.8, up));
	float keep = (width - abs(x)) * 1.35 + (n - 0.5) * 1.9 * smoothstep(-0.1, 0.3, up) - up * 0.18 - (1.0 - live) * 0.9;
	keep *= 1.0 - smoothstep(0.75, 1.0, up);
	float body = smoothstep(0.0, 0.14, keep) * smoothstep(0.0, 0.22, up) * live * (1.0 - smoothstep(0.85, 1.0, abs(UV.x - 0.5) * 2.0));
	float heat = clamp(keep * 1.05 - up * 0.3, 0.0, 1.0);
	vec3 c = mix(vec3(0.42, 0.03, 0.005), mid.rgb, smoothstep(0.02, 0.26, heat));
	c = mix(c, hot.rgb, smoothstep(0.34, 0.8, heat));
	ALPHA = body * 0.85;
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = c * body * 1.1;
}
