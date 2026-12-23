shader_type spatial;
// A pillar of light: strong at the foot, thinning out upward, streaked along its height.
// UV.y runs from 0 at the top to 1 at the foot. "fall" brings it down from above.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://assets/shaders/spell_noise.gdshaderinc"

uniform vec4 col : source_color = vec4(1.0, 0.85, 0.45, 1.0);
uniform float fall = 1.0;
uniform float fade = 0.0;
uniform float solid = 0.35;  // how much it hides what is behind it
uniform float rise = 1.0;  // which way the streaks run: 1 up, -1 down

void fragment() {
	float up = clamp(1.0 - UV.y, 0.0, 1.0);
	float face = abs(dot(normalize(NORMAL), VIEW));
	float ang = UV.x * TAU;
	float n = noise3(vec3(sin(ang) * 3.0, up * 2.5 - TIME * 3.0 * rise, cos(ang) * 3.0));
	float body = smoothstep(0.0, 0.9, face) * (0.35 + 0.9 * n);
	body *= (1.0 - smoothstep(0.35, 1.0, up)) * smoothstep(0.0, 0.1, up);
	body *= smoothstep(1.0 - fall - 0.1, 1.0 - fall + 0.05, up);
	float a = clamp(body * (1.0 - fade), 0.0, 1.0);
	ALPHA = a * solid;
	PREMUL_ALPHA_FACTOR = 1.0;
	ALBEDO = mix(col.rgb, vec3(1.0), 0.45 * n * face * (1.0 - solid)) * a * 1.1;
}
