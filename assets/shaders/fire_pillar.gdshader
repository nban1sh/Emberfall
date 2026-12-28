shader_type spatial;
// A pillar of fire on one standing card: it roars up, tears into tongues and ends in dark smoke.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://assets/shaders/spell_noise.gdshaderinc"
#include "res://assets/shaders/spell_card.gdshaderinc"

uniform float grow = 0.0;   // 0 to 1: how high it stands
uniform float die = 0.0;
uniform float seed = 0.0;

void vertex() {
	VERTEX = stand(VERTEX, MODEL_MATRIX, CAMERA_POSITION_WORLD);
}

void fragment() {
	float up = clamp(1.0 - UV.y, 0.0, 1.0) / max(grow, 0.05);
	float t = TIME * 3.4 + seed;
	float x = (UV.x - 0.5) * 2.0;
	x += (noise3(vec3(up * 2.2 - t * 0.7, seed, 1.0)) - 0.5) * 0.7 * up;
	float n = noise3(vec3(x * 2.4 + seed, up * 3.6 - t, seed)) * 0.6 + noise3(vec3(x * 6.5, up * 8.0 - t * 1.7, seed)) * 0.4;
	float w = mix(0.72, 0.34, smoothstep(0.0, 0.5, up)) * (1.0 - smoothstep(0.55, 1.05, up));
	float keep = (w - abs(x)) * 1.5 + (n - 0.5) * 1.25 - die * 1.5;
	float body = smoothstep(0.0, 0.1, keep) * smoothstep(0.0, 0.12, up);
	float heat = clamp(keep * 1.1 + (n - 0.5) * 0.7 - up * 0.45 - die * 0.8, 0.0, 1.0);
	vec3 c = mix(vec3(0.05, 0.012, 0.01), vec3(0.72, 0.07, 0.01), smoothstep(0.0, 0.1, heat));
	c = mix(c, vec3(1.0, 0.36, 0.05), smoothstep(0.08, 0.32, heat));
	c = mix(c, vec3(1.0, 0.8, 0.38), smoothstep(0.38, 0.8, heat));
	float a = body * mix(0.55, 0.95, smoothstep(0.0, 0.2, heat)) * (1.0 - smoothstep(0.75, 1.0, die));
	ALPHA = a * 0.92;
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = c * a * 1.2;
}
