shader_type spatial;
// The path of a warrior's blade: a thin hot edge with torn streaks behind it that burn out and end in smoke.
// UV.x runs along the swing (0..1), UV.y from the hand (0) to the tip (1).
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://assets/shaders/spell_noise.gdshaderinc"

uniform vec4 col : source_color = vec4(1.0, 0.42, 0.1, 1.0);
uniform float head = 0.0;    // where the blade is now; past 1 it has gone and the rest burns out
uniform float trail = 0.9;   // how much of the swing hangs in the air behind it
uniform float back = 0.0;    // 1 swings the other way
uniform float round = 0.0;   // 1 for a full circle, which has no thin ends
uniform float seed = 0.0;

void fragment() {
	float x = mix(UV.x, 1.0 - UV.x, back);
	float behind = head - x;
	float age = clamp(behind / trail, 0.0, 1.0);
	float wide = mix(pow(sin(clamp(x, 0.0, 1.0) * 3.14159), 0.8), 1.0, round);
	float y = clamp((UV.y - (1.0 - wide)) / max(wide, 0.05), 0.0, 1.0);
	// long scratches that follow the blade, coarse and fine
	float n = noise3(vec3(x * 5.0 + seed, UV.y * 13.0, seed)) * 0.6 + noise3(vec3(x * 11.0, UV.y * 42.0, seed + 4.0)) * 0.4;
	float keep = y * 0.95 + n * 0.7 - age * age * 1.15;
	float body = smoothstep(0.55, 0.8, keep) * (1.0 - smoothstep(0.955, 0.975, UV.y + (n - 0.5) * 0.03));
	float edge = smoothstep(0.915, 0.945, UV.y) * (1.0 - smoothstep(0.955, 0.975, UV.y)) * smoothstep(0.75, 0.35, age + n * 0.35);
	float on = smoothstep(0.0, 0.02, behind - (1.0 - y) * 0.07) * step(behind, trail) * smoothstep(0.02, 0.25, wide);
	float heat = clamp(1.05 - age * 1.35 - (1.0 - y) * 0.8 + (n - 0.5) * 0.7, 0.0, 1.0);
	vec3 c = mix(vec3(0.035, 0.025, 0.025), col.rgb * 0.55, smoothstep(0.02, 0.3, heat));
	c = mix(c, col.rgb, smoothstep(0.3, 0.6, heat));
	c = mix(c, vec3(1.0, 0.93, 0.82), smoothstep(0.75, 1.0, heat) * 0.7);
	c = mix(c, mix(col.rgb, vec3(1.0, 0.95, 0.88), 0.75), edge);
	float a = clamp(max(body * mix(0.3, 0.85, smoothstep(0.0, 0.45, heat)), edge), 0.0, 1.0) * on;
	ALPHA = a * 0.9;
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = c * a * 1.1;
}
