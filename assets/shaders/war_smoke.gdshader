shader_type spatial;
// A torn puff of dust or smoke. For CPUParticles3D: INSTANCE_CUSTOM is angle, age (0..1) and a random number.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://assets/shaders/spell_noise.gdshaderinc"
varying float age;
varying float rnd;

void vertex() {
	age = INSTANCE_CUSTOM.y;
	rnd = INSTANCE_CUSTOM.z;
	float s = length(MODEL_MATRIX[0].xyz) * (0.55 + 0.75 * age);
	float c = cos(INSTANCE_CUSTOM.x) * s;
	float d = sin(INSTANCE_CUSTOM.x) * s;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * c + INV_VIEW_MATRIX[1] * d, INV_VIEW_MATRIX[1] * c - INV_VIEW_MATRIX[0] * d, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float n = noise3(vec3(p * 1.9, rnd * 40.0 + age)) * 0.65 + noise3(vec3(p * 4.6, rnd * 90.0)) * 0.35;
	float body = 1.0 - length(p) + (n - 0.5) * 0.9;
	float a = smoothstep(0.12 + age * 0.35, 0.55 + age * 0.4, body) * (1.0 - smoothstep(0.85, 1.0, length(p)));
	ALBEDO = COLOR.rgb * (0.55 + 0.75 * n - 0.2 * p.y * -1.0 * 0.5);
	ALPHA = a * COLOR.a;
}
