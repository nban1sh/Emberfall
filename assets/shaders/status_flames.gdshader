shader_type spatial;
// Tongues of flame coming off a burning body, all of them everywhere one MultiMesh of cards that
// turn toward the viewer. INSTANCE_CUSTOM: x when the flame started, y how long it lasts, z a random number.
// COLOR.xz is how fast the body was moving, so that the flames stream behind a runner but stay on them.
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://assets/shaders/spell_noise.gdshaderinc"

uniform vec4 hot : source_color = vec4(1.0, 0.86, 0.42, 1.0);
uniform vec4 mid : source_color = vec4(1.0, 0.36, 0.05, 1.0);
uniform float now = 0.0;
varying float rnd;
varying float age;

void vertex() {
	rnd = INSTANCE_CUSTOM.z;
	age = (now - INSTANCE_CUSTOM.x) / max(INSTANCE_CUSTOM.y, 0.01);
	float live = age < 0.0 || age >= 1.0 ? 0.0 : smoothstep(0.0, 0.25, age) * (1.0 - 0.45 * age);
	vec3 pos = MODEL_MATRIX[3].xyz + vec3(COLOR.x, 0.0, COLOR.z) * clamp(age, 0.0, 1.0) * INSTANCE_CUSTOM.y * 0.85;
	vec2 z = CAMERA_POSITION_WORLD.xz - pos.xz;
	z = length(z) > 1e-4 ? normalize(z) : vec2(0.0, 1.0);
	float s = length(MODEL_MATRIX[1].xyz);
	vec3 w = pos + vec3(z.y * VERTEX.x, VERTEX.y + age * 0.45, -z.x * VERTEX.x) * vec3(live, 1.0, live) * s;
	w.y = mix(pos.y, w.y, step(1e-4, live));
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}

void fragment() {
	float up = clamp(1.0 - UV.y, 0.0, 1.0);
	float n = noise3(vec3(UV.x * 3.0 + rnd * 9.0, UV.y * 2.2 + now * 3.0 + rnd * 40.0, rnd * 7.0));
	float x = (UV.x - 0.5) * 2.0 + (n - 0.5) * 1.1 * up;
	float width = 0.8 * sqrt(clamp(up * 4.0, 0.0, 1.0)) * mix(1.0, 0.12, up);
	float body = 1.0 - smoothstep(width * 0.1, width + 0.001, abs(x));
	body *= 1.0 - smoothstep(0.4, 1.0, up + (n - 0.5) * 0.7 + age * 0.35);
	body *= smoothstep(0.0, 0.18, up) * (1.0 - age * age);
	float core = body * body * (1.0 - up * 1.2);
	ALPHA = body * 0.7;
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = mix(mix(vec3(0.75, 0.09, 0.01), mid.rgb, smoothstep(0.1, 0.6, body)), hot.rgb, clamp(core * 0.95 - 0.25, 0.0, 1.0)) * body;
}
