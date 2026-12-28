shader_type spatial;
// A tear in the air that opens and closes on one standing card: night inside it, a ragged violet edge round it.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://assets/shaders/spell_noise.gdshaderinc"
#include "res://assets/shaders/spell_card.gdshaderinc"

uniform vec4 col : source_color = vec4(0.62, 0.36, 1.0, 1.0);
uniform float k = 0.0;      // 0 shut, about 0.3 wide open, 1 shut again
uniform float seed = 0.0;

void vertex() {
	VERTEX = stand(VERTEX, MODEL_MATRIX, CAMERA_POSITION_WORLD);
}

void fragment() {
	float up = clamp(1.0 - UV.y, 0.0, 1.0);
	float x = (UV.x - 0.5) * 2.0;
	float n = noise3(vec3(up * 7.0, seed, k * 3.0)) - 0.5;
	x += n * 0.35 + (noise3(vec3(up * 22.0, seed, 5.0)) - 0.5) * 0.1;
	float open = smoothstep(0.0, 0.22, k) * (1.0 - smoothstep(0.35, 1.0, k));
	float w = 0.62 * open * pow(max(sin(up * 3.14159), 0.0), 0.8);
	float d = abs(x) - w;
	float inside = (1.0 - smoothstep(-0.03, 0.0, d)) * step(0.01, w);
	float lip = (1.0 - smoothstep(0.0, 0.05 + 0.05 * open, abs(d))) * smoothstep(0.0, 0.08, up) * smoothstep(1.0, 0.9, up) * smoothstep(1.0, 0.75, k);
	float swirl = noise3(vec3(x * 5.0 + TIME, up * 6.0 - TIME * 2.0, seed)) * 0.6 + noise3(vec3(x * 14.0, up * 15.0 - TIME * 3.0, seed)) * 0.4;
	vec3 night = mix(vec3(0.02, 0.0, 0.05), col.rgb * 0.7, smoothstep(0.45, 0.85, swirl) + smoothstep(-0.25, 0.0, d) * 0.5);
	float glow = exp(-max(d, 0.0) * 7.0) * 0.35 * open * smoothstep(0.0, 0.2, up) * smoothstep(1.0, 0.8, up) * (1.0 - smoothstep(0.8, 1.0, abs(UV.x - 0.5) * 2.0));
	float a = max(inside * 0.9, lip);
	ALPHA = a;
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = mix(night, mix(col.rgb, vec3(1.0, 0.95, 1.0), 0.6 * lip), lip) * a * 1.15 + col.rgb * glow * (1.0 - a);
}
