shader_type spatial;
// Tongues of haze that rise round a warrior: an open tube, torn from the top down.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://assets/shaders/spell_noise.gdshaderinc"

uniform vec4 col : source_color = vec4(0.75, 0.05, 0.03, 1.0);
uniform vec4 deep : source_color = vec4(0.12, 0.0, 0.01, 1.0);
uniform float on = 0.0;
uniform float hit = 0.0;
uniform float cover = 0.6;   // how much of what is behind it the haze hides
varying vec3 at;

void vertex() {
	at = vec3(VERTEX.x, VERTEX.y + 0.5, VERTEX.z);
	VERTEX.xz *= mix(1.1, 0.72, at.y);
	NORMAL = normalize(vec3(VERTEX.x, 0.0, VERTEX.z));
}

void fragment() {
	float h = at.y;
	float face = abs(dot(normalize(NORMAL), VIEW));
	vec3 q = vec3(at.x * 2.6, h * 2.6 - TIME * 1.5, at.z * 2.6);
	float n = noise3(q) * 0.62 + noise3(q * vec3(2.3, 1.7, 2.3) + 7.0) * 0.38;
	float keep = n - h * 0.55 * (1.3 - 0.4 * hit) + 0.08 * on;
	float body = smoothstep(0.28, 0.5, keep);
	float lip = body * (1.0 - smoothstep(0.42, 0.6, keep));
	float a = body * smoothstep(0.0, 0.1, h) * (1.0 - smoothstep(0.8, 1.0, h)) * smoothstep(0.1, 0.75, face) * on;
	a *= 0.6 + 0.3 * hit;
	vec3 c = mix(deep.rgb, col.rgb, clamp(lip * 0.9 + (1.0 - h) * 0.25 + hit * 0.5, 0.0, 1.0));
	ALPHA = a * cover;
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = c * a * 1.3;
}
