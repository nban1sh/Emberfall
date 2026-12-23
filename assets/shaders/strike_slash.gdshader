shader_type spatial;
// The path of a blade through the air: a crescent that a bright edge runs along and that thins out
// behind it. UV.x runs along the swing (0..1), UV.y from the hand (0) to the tip (1).
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://assets/shaders/spell_noise.gdshaderinc"

uniform vec4 col : source_color = vec4(1.0, 0.85, 0.55, 1.0);
uniform float head = 0.0;    // where the blade is now; past 1 it has gone and the rest fades
uniform float trail = 0.75;  // how much of the swing hangs in the air behind it
uniform float back = 0.0;    // 1 swings the other way
uniform float round = 0.0;   // 1 for a full circle, which has no thin ends

void fragment() {
	float x = mix(UV.x, 1.0 - UV.x, back);
	float behind = head - x;
	float on = smoothstep(0.0, 0.03, behind) * (1.0 - smoothstep(0.0, trail, behind));
	float wide = mix(sin(clamp(x, 0.0, 1.0) * 3.14159), 1.0, round);
	float y = clamp((UV.y - (1.0 - wide)) / max(wide, 0.05), 0.0, 1.0);
	float streak = noise3(vec3(x * 3.0, UV.y * 16.0, 1.7));
	float body = y * y * (0.35 + 0.75 * streak) * (1.0 - smoothstep(0.93, 1.0, UV.y));
	float edge = smoothstep(0.8, 0.95, UV.y) * (1.0 - smoothstep(0.93, 1.0, UV.y)) * step(0.02, wide);
	float a = clamp((body * 1.1 + edge * 0.8) * on * smoothstep(0.0, 0.2, wide), 0.0, 1.0);
	float white = clamp(edge * 0.55 + (1.0 - smoothstep(0.0, 0.12, behind)) * 0.45, 0.0, 0.8);
	ALPHA = a * 0.7;
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = mix(col.rgb, vec3(1.0), white) * a * 1.15;
}
