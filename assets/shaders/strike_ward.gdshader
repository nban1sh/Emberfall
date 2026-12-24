shader_type spatial;
// Shields and iron bands of light that stand round somebody. UV2.x is 0 in the middle of the shape and 1
// at its rim, UV runs over it for the pattern.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://assets/shaders/spell_noise.gdshaderinc"

uniform vec4 col : source_color = vec4(0.6, 0.78, 1.0, 1.0);
uniform float on = 0.0;
uniform float hit = 0.0;
uniform float cover = 0.5;  // how much of what is behind it a shield hides

void fragment() {
	float rim = smoothstep(0.78, 0.9, UV2.x) * (1.0 - smoothstep(0.97, 1.0, UV2.x));
	float boss = 1.0 - smoothstep(0.02, 0.07, abs(UV2.x - 0.55));
	float sheen = smoothstep(0.55, 0.9, noise3(vec3(UV.x * 1.5, UV.y * 2.0 - TIME * 0.7, TIME * 0.15)));
	float a = 0.16 + rim * 0.75 + boss * 0.22 + sheen * 0.22 + hit * 0.35;
	a = clamp(a, 0.0, 0.95) * on;
	ALPHA = a * cover;
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = mix(col.rgb, vec3(1.0), clamp(rim * 0.45 + hit * 0.5, 0.0, 1.0)) * a * 1.1;
}
